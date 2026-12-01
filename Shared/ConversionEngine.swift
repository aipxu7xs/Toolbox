import Foundation
import ffmpegkit

/// 转换引擎：决定转换模式、拼 FFmpeg 参数、跑转换、校验输出。
///
/// 注意：`audioTrackIndex` 是 ffprobe 的全局流序号，而 `-map 0:a:N` 里的 N 是
/// 音频流在音频流里的序号，两者不一样。buildArguments 内部会把全局序号换算成
/// 音频流序号再拼参数。
public final class ConversionEngine: @unchecked Sendable {

    private let stateLock = NSLock()
    private var activeSessions: [UUID: FFmpegSession] = [:]
    private var cancelledJobIDs: Set<UUID> = []

    public init() {}

    // MARK: - 模式判定

    public static func decideMode(info: MediaInfo, audioTrackIndex: Int?) -> ConversionMode {
        let videoCodec = info.videoStreams.first?.codec ?? ""
        guard MediaProbe.isCompatibleVideoCodec(videoCodec) else {
            return .fullReencode
        }
        let selectedAudio = info.audioStreams.first(where: { $0.index == audioTrackIndex })
            ?? info.audioStreams.first
        if let audio = selectedAudio, !MediaProbe.isCompatibleAudioCodec(audio.codec) {
            return .audioOnly
        }
        return .remux
    }

    // MARK: - 参数拼接

    public static func buildArguments(
        source: URL,
        output: URL,
        info: MediaInfo,
        mode: ConversionMode,
        audioTrackIndex: Int?
    ) -> [String] {
        var args: [String] = ["-y", "-i", source.path]

        let hasVideo = !info.videoStreams.isEmpty
        let selectedAudio = info.audioStreams.first(where: { $0.index == audioTrackIndex })
            ?? info.audioStreams.first
        // 音频流在音频流里的序号（0 起），供 -map 0:a:N 使用
        let audioPosition = selectedAudio.flatMap { audio in
            info.audioStreams.firstIndex(where: { $0.index == audio.index })
        }

        switch mode {
        case .remux:
            if hasVideo { args += ["-map", "0:v:0"] }
            if let position = audioPosition { args += ["-map", "0:a:\(position)"] }
            args += ["-c", "copy"]
        case .audioOnly:
            if hasVideo { args += ["-map", "0:v:0"] }
            if let position = audioPosition {
                args += ["-map", "0:a:\(position)", "-c:v", "copy", "-c:a", "aac", "-b:a", "160k"]
            } else {
                args += ["-c:v", "copy"]
            }
        case .fullReencode:
            if hasVideo { args += ["-map", "0:v:0"] }
            if let position = audioPosition { args += ["-map", "0:a:\(position)"] }
            args += ["-c:v", "h264_videotoolbox", "-b:v", "8M"]
            if audioPosition != nil { args += ["-c:a", "aac", "-b:a", "160k"] }
        }

        // 字幕轨一律不 map，v1 不保留字幕
        args += ["-movflags", "+faststart", output.path]
        return args
    }

    // MARK: - 输出路径

    /// 原文件名去扩展名 + ".mp4"，放在临时目录下的 Remux 子目录。同名文件已存在时加序号。
    public static func outputURL(for sourceURL: URL) -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Remux", isDirectory: true)
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        var candidate = directory.appendingPathComponent(baseName).appendingPathExtension("mp4")
        var counter = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            counter += 1
            candidate = directory
                .appendingPathComponent("\(baseName)-\(counter)")
                .appendingPathExtension("mp4")
        }
        return candidate
    }

    // MARK: - 转换

    /// 跑一次转换，返回输出文件 URL。进度通过 progress 回调（0...1）。
    public func convert(
        job: ConversionJob,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard let sourceURL = job.sourceURL else {
            throw ConversionError.unreadableFile
        }
        let info: MediaInfo
        if let existing = job.mediaInfo {
            info = existing
        } else {
            info = try MediaProbe.probe(url: sourceURL)
        }

        let output = Self.outputURL(for: sourceURL)
        try checkDiskSpace(sourceSize: info.size)

        let arguments = Self.buildArguments(
            source: sourceURL,
            output: output,
            info: info,
            mode: job.mode,
            audioTrackIndex: job.audioTrackIndex
        )
        let duration = info.duration

        let session = try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<FFmpegSession, Error>) in
                let ffmpegSession = FFmpegKit.executeWithArgumentsAsync(
                    arguments,
                    withCompleteCallback: { session in
                        continuation.resume(returning: session)
                    },
                    withLogCallback: nil,
                    withStatisticsCallback: { statistics in
                        if duration > 0 {
                            let value = min(1.0, max(0.0, statistics.getTime() / 1000.0 / duration))
                            progress(value)
                        } else {
                            progress(0.5)
                        }
                    }
                )
                self.registerSession(ffmpegSession, for: job.id)
                // cancel() 在 session 建好之前就被调过时，立刻取消
                if self.isCancellationRequested(for: job.id) {
                    ffmpegSession.cancel()
                }
            }
        } onCancel: {
            self.cancel(jobID: job.id)
        }
        unregisterSession(for: job.id)

        if ReturnCode.isCancel(session.getReturnCode()) {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.cancelled
        }
        guard ReturnCode.isSuccess(session.getReturnCode()) else {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.unknown
        }

        try validateOutput(output, originalDuration: duration)
        progress(1.0)
        return output
    }

    /// 取消当前正在跑的全部转换
    public func cancel() {
        stateLock.lock()
        let sessions = Array(activeSessions.values)
        stateLock.unlock()
        for session in sessions { session.cancel() }
    }

    /// 取消指定任务的转换
    public func cancel(jobID: UUID) {
        stateLock.lock()
        cancelledJobIDs.insert(jobID)
        let session = activeSessions[jobID]
        stateLock.unlock()
        session?.cancel()
    }

    // MARK: - 校验与检查

    /// 重新 probe 输出文件：必须有视频流；原片时长已知时，时长差不能超过 1 秒。
    /// 校验不过就删掉输出文件并 throw。
    private func validateOutput(_ output: URL, originalDuration: Double) throws {
        let outputInfo: MediaInfo
        do {
            outputInfo = try MediaProbe.probe(url: output)
        } catch {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.outputValidationFailed
        }
        guard !outputInfo.videoStreams.isEmpty else {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.outputValidationFailed
        }
        if originalDuration > 0, abs(outputInfo.duration - originalDuration) > 1.0 {
            try? FileManager.default.removeItem(at: output)
            throw ConversionError.outputValidationFailed
        }
    }

    /// 开始前看一眼剩余空间：不够放一份原片大小的文件就直接报错。
    private func checkDiskSpace(sourceSize: Int64) throws {
        let tempDirectory = FileManager.default.temporaryDirectory
        guard let values = try? tempDirectory.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let free = values.volumeAvailableCapacityForImportantUsage else { return }
        let needed = max(sourceSize, 100 * 1024 * 1024)
        if Int64(free) < needed {
            throw ConversionError.diskFull
        }
    }

    // MARK: - 会话登记

    private func registerSession(_ session: FFmpegSession, for jobID: UUID) {
        stateLock.lock()
        defer { stateLock.unlock() }
        activeSessions[jobID] = session
    }

    private func unregisterSession(for jobID: UUID) {
        stateLock.lock()
        defer { stateLock.unlock() }
        activeSessions.removeValue(forKey: jobID)
        cancelledJobIDs.remove(jobID)
    }

    private func isCancellationRequested(for jobID: UUID) -> Bool {
        stateLock.lock()
        defer { stateLock.unlock() }
        return cancelledJobIDs.contains(jobID)
    }
}
