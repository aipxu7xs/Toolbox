import Foundation
import Photos
import SwiftUI

/// 转换任务的状态中心。UI 只读 jobs，所有改动都走这里。
@MainActor
public final class ConversionStore: ObservableObject {

    @Published public private(set) var jobs: [ConversionJob] = []

    private let engine = ConversionEngine()
    private var runningJobIDs: Set<UUID> = []

    public init() {}

    // MARK: - 添加

    /// 选片后立即建一个"导入中"占位任务，界面马上能看到反馈。
    /// 返回 task ID，落盘成功后调 completeImport，失败调 failImport。
    public func addImportingJob(fileName: String = "正在读取视频…") -> UUID {
        let job = ConversionJob(sourceURL: nil, fileName: fileName, state: .importing)
        jobs.append(job)
        return job.id
    }

    /// 文件已落盘：补上 sourceURL 并开始 probe。
    public func completeImport(jobID: UUID, url: URL) {
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        guard jobs[index].state == .importing else {
            try? FileManager.default.removeItem(at: url)
            return
        }
        jobs[index].sourceURL = url
        // 相册导入用的是 ASCII 安全文件名，保留占位任务里的原始显示名（如 @bacon_she_reel...）
        if jobs[index].fileName == "正在读取视频…" || jobs[index].fileName.isEmpty {
            jobs[index].fileName = url.lastPathComponent
        }
        jobs[index].state = .pending
        probeAndFill(jobID: jobID, url: url)
    }

    /// 导入失败：把占位任务标记为失败，错误显示在任务行上。
    public func failImport(jobID: UUID, message: String) {
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        jobs[index].state = .failed
        jobs[index].errorMessage = message
    }

    /// 对每个 URL 先在后台线程 probe，再回主线程更新。probe 失败的任务也会加入列表，带上错误信息。
    public func addFiles(_ urls: [URL]) {
        for url in urls {
            let job = ConversionJob(sourceURL: url)
            jobs.append(job)
            probeAndFill(jobID: job.id, url: url)
        }
    }

    private func probeAndFill(jobID: UUID, url: URL) {
        Task.detached(priority: .userInitiated) {
            let result: Result<MediaInfo, Error>
            do {
                result = .success(try MediaProbe.probe(url: url))
            } catch {
                result = .failure(error)
            }
            await MainActor.run {
                guard let index = self.jobs.firstIndex(where: { $0.id == jobID }) else { return }
                // 用户可能已经在 probe 完成前取消了任务，那就不动状态
                guard self.jobs[index].state == .pending else { return }
                switch result {
                case .success(let info):
                    self.jobs[index].mediaInfo = info
                    self.jobs[index].audioTrackIndex = info.audioStreams.first?.index
                    self.jobs[index].mode = ConversionEngine.decideMode(
                        info: info,
                        audioTrackIndex: self.jobs[index].audioTrackIndex
                    )
                case .failure(let error):
                    self.jobs[index].state = .failed
                    self.jobs[index].errorMessage = error.localizedDescription
                }
            }
        }
    }

    /// 失败后重试识别：重新跑 probe，成功则回到待转换并填好信息。
    public func reprobe(job: ConversionJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }),
              let url = jobs[index].sourceURL else { return }
        jobs[index].state = .pending
        jobs[index].errorMessage = nil
        jobs[index].mediaInfo = nil
        probeAndFill(jobID: job.id, url: url)
    }

    // MARK: - 音轨

    /// 用户换了音轨后，模式按新音轨重新定。
    public func updateAudioTrack(job: ConversionJob, audioTrackIndex: Int?) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }),
              let info = jobs[index].mediaInfo else { return }
        jobs[index].audioTrackIndex = audioTrackIndex
        jobs[index].mode = ConversionEngine.decideMode(info: info, audioTrackIndex: audioTrackIndex)
    }

    /// 手动指定转换模式（「开始之前」那一页让用户自己拍板）
    public func setMode(job: ConversionJob, mode: ConversionMode) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        guard jobs[index].state == .pending || jobs[index].state == .failed
                || jobs[index].state == .cancelled else { return }
        jobs[index].mode = mode
    }

    // MARK: - 开始 / 取消 / 删除

    public func start(job: ConversionJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        guard jobs[index].state != .running else { return }
        guard let sourceURL = jobs[index].sourceURL else { return }
        jobs[index].state = .running
        jobs[index].progress = 0
        jobs[index].errorMessage = nil
        jobs[index].outputURL = nil

        let jobID = job.id
        var snapshot = jobs[index]
        snapshot.sourceURL = sourceURL
        runningJobIDs.insert(jobID)

        Task {
            do {
                let output = try await self.engine.convert(job: snapshot, progress: { [weak self] value in
                    Task { @MainActor in
                        self?.setProgress(jobID: jobID, progress: value)
                    }
                })
                self.finish(jobID: jobID, outputURL: output)
            } catch {
                self.fail(jobID: jobID, error: error)
            }
        }
    }

    public func cancel(job: ConversionJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        if runningJobIDs.contains(job.id) {
            engine.cancel(jobID: job.id)
        }
        if jobs[index].state == .running || jobs[index].state == .pending || jobs[index].state == .importing {
            jobs[index].state = .cancelled
        }
    }

    /// 删任务时同时删掉临时输出文件
    public func remove(job: ConversionJob) {
        guard let index = jobs.firstIndex(where: { $0.id == job.id }) else { return }
        let removed = jobs.remove(at: index)
        if runningJobIDs.contains(job.id) {
            engine.cancel(jobID: job.id)
            runningJobIDs.remove(job.id)
        }
        if let output = removed.outputURL {
            try? FileManager.default.removeItem(at: output)
        }
    }

    // MARK: - 存入相册 / 分享

    public func saveToPhotos(job: ConversionJob) async throws {
        guard let outputURL = job.outputURL,
              FileManager.default.fileExists(atPath: outputURL.path) else {
            throw ConversionError.outputValidationFailed
        }
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ConversionError.photoAccessDenied
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ConversionError.unknown)
                }
            })
        }
    }

    /// 返回输出文件 URL，供分享使用；没有可分享的文件时返回 nil
    public func shareURL(job: ConversionJob) -> URL? {
        guard let outputURL = job.outputURL,
              FileManager.default.fileExists(atPath: outputURL.path) else { return nil }
        return outputURL
    }

    // MARK: - 内部更新

    private func setProgress(jobID: UUID, progress: Double) {
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        jobs[index].progress = progress
    }

    private func finish(jobID: UUID, outputURL: URL) {
        runningJobIDs.remove(jobID)
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        jobs[index].state = .done
        jobs[index].progress = 1
        jobs[index].outputURL = outputURL

        // 设置里开了「转完自动存相册」就直接写进相册，省得再点一次
        if UserDefaults.standard.bool(forKey: "autoSaveToPhotos") {
            let finished = jobs[index]
            Task { [weak self] in
                try? await self?.saveToPhotos(job: finished)
            }
        }
    }

    private func fail(jobID: UUID, error: Error) {
        runningJobIDs.remove(jobID)
        guard let index = jobs.firstIndex(where: { $0.id == jobID }) else { return }
        if let conversionError = error as? ConversionError, conversionError == .cancelled {
            jobs[index].state = .cancelled
        } else {
            jobs[index].state = .failed
        }
        jobs[index].errorMessage = error.localizedDescription
    }
}
