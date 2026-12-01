import Foundation
import AVFoundation
import Photos
import UIKit

// ============================================================
// 实况照片引擎：视频里挑一刻 → 抽静帧 JPEG + 裁 3 秒 MOV →
// 用 PHAssetCreationRequest 的 photo + pairedVideo 配成一张实况照片
// ============================================================

enum LivePhotoError: LocalizedError {
    case tooShort
    case frameFailed
    case exportFailed(String)
    case photoDenied
    case saveFailed(String)

    var errorDescription: String? {
        switch self {
        case .tooShort:
            return "这个视频太短了，凑不满三秒"
        case .frameFailed:
            return "这一帧抽不出来，换个时间点试试"
        case .exportFailed(let m):
            return "裁片段失败：\(m)"
        case .photoDenied:
            return "没拿到相册写入权限，去「设置 → 秒转 → 照片」打开"
        case .saveFailed(let m):
            return "存进相册失败：\(m)"
        }
    }
}

struct LivePhotoResult {
    let jpegURL: URL
    let movURL: URL
    /// 实况照片覆盖的秒数
    let covered: Double
}

enum LivePhotoEngine {

    // MARK: - 生成资源

    /// - Parameter moment: 想要的那一刻（秒），以它为中心前后各 1.5 秒
    static func build(from source: URL, moment: Double) async throws -> LivePhotoResult {
        let asset = AVURLAsset(url: source, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
        let duration = try await asset.load(.duration)
        let total = CMTimeGetSeconds(duration)
        guard total.isFinite, total > 1.0 else { throw LivePhotoError.tooShort }

        // 3 秒窗口，尽量把 moment 放中间，越界就贴边
        var start = moment - 1.5
        if start < 0 { start = 0 }
        if start > total - 3.0 { start = max(0, total - 3.0) }
        let length = min(3.0, total - start)

        let dir = outputDir()
        let stamp = Int(Date().timeIntervalSince1970)
        let jpegURL = dir.appendingPathComponent("live-\(stamp).jpg")
        let movURL = dir.appendingPathComponent("live-\(stamp).mov")

        // 1) 抽静帧
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.maximumSize = CGSize(width: 2400, height: 2400)
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.1, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.1, preferredTimescale: 600)

        let pickTime = CMTime(seconds: min(max(moment, 0), max(total - 0.05, 0)),
                              preferredTimescale: 600)
        let cgImage: CGImage
        do {
            let pair = try await generator.image(at: pickTime)
            cgImage = pair.image
        } catch {
            throw LivePhotoError.frameFailed
        }
        guard let jpeg = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.92) else {
            throw LivePhotoError.frameFailed
        }
        try jpeg.write(to: jpegURL, options: .atomic)

        // 2) 裁 3 秒 MOV（实况照片的视频段）
        guard let session = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetHighestQuality) else {
            throw LivePhotoError.exportFailed("导出器起不来")
        }
        session.outputURL = movURL
        session.outputFileType = .mov
        session.timeRange = CMTimeRange(
            start: CMTime(seconds: start, preferredTimescale: 600),
            duration: CMTime(seconds: length, preferredTimescale: 600)
        )
        session.shouldOptimizeForNetworkUse = false

        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            session.exportAsynchronously {
                switch session.status {
                case .completed:
                    cont.resume()
                case .cancelled:
                    cont.resume(throwing: LivePhotoError.exportFailed("被取消了"))
                default:
                    cont.resume(throwing: LivePhotoError.exportFailed(
                        session.error?.localizedDescription ?? "未知错误"))
                }
            }
        }

        return LivePhotoResult(jpegURL: jpegURL, movURL: movURL, covered: length)
    }

    // MARK: - 存进相册（这一步才真正变成实况照片）

    static func saveToPhotos(_ result: LivePhotoResult) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else { throw LivePhotoError.photoDenied }

        do {
            try await PHPhotoLibrary.shared().performChanges {
                let request = PHAssetCreationRequest.forAsset()
                let options = PHAssetResourceCreationOptions()
                options.shouldMoveFile = false
                request.addResource(with: .photo, fileURL: result.jpegURL, options: options)
                request.addResource(with: .pairedVideo, fileURL: result.movURL, options: options)
            }
        } catch {
            throw LivePhotoError.saveFailed(error.localizedDescription)
        }
    }

    // MARK: - 一步到位

    static func make(from source: URL, moment: Double) async throws -> LivePhotoResult {
        let result = try await build(from: source, moment: moment)
        try await saveToPhotos(result)
        return result
    }

    static func outputDir() -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("LivePhoto", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
