import Foundation
import AVFoundation
import Photos
import UIKit
import ImageIO
import UniformTypeIdentifiers
import ffmpegkit

// ============================================================
// 功能引擎：10 个功能各自的执行管线
// 设计原则：能用系统框架的就不用 FFmpeg（稳），必须用的地方才用 FFmpeg。
// ============================================================

public enum FeatureError: LocalizedError {
    case noInput
    case unsupportedFormat
    case exportFailed(String)
    case cancelled
    case noTextFound

    public var errorDescription: String? {
        switch self {
        case .noInput: return "先选一个文件"
        case .unsupportedFormat: return "这个格式不支持，换一个试试"
        case .exportFailed(let m): return "处理失败：\(m)"
        case .cancelled: return "已取消"
        case .noTextFound: return "没认出字，换张清楚点的照片试试"
        }
    }
}

public enum AudioFormat: String, CaseIterable, Sendable {
    case m4a, wav, alac, mp3

    public var label: String {
        switch self {
        case .m4a: return "M4A"
        case .wav: return "WAV"
        case .alac: return "ALAC · 无损"
        case .mp3: return "MP3"
        }
    }

    public var ext: String { rawValue }

    /// 系统原生导出用的格式；mp3 系统不支持，走 FFmpeg
    public var needsFFmpeg: Bool { self == .mp3 }
}

public enum GifSize: String, CaseIterable, Sendable {
    case small, medium, large, huge
    public var label: String {
        switch self {
        case .small: return "小 · 省流量"
        case .medium: return "中 · 发聊天够用"
        case .large: return "大 · 够清楚"
        case .huge: return "最大 · 体积也最大"
        }
    }
    public var width: Int {
        switch self { case .small: return 240; case .medium: return 320; case .large: return 480; case .huge: return 640 }
    }
}

public enum GifFPS: Int, CaseIterable, Sendable {
    case smooth = 20, standard = 12, light = 8
    public var label: String {
        switch self { case .smooth: return "流畅 · 20 帧"; case .standard: return "标准 · 12 帧"; case .light: return "省体积 · 8 帧" }
    }
}

public final class FeatureEngine: @unchecked Sendable {
    public static let shared = FeatureEngine()
    private init() {}

    // MARK: - 输出目录

    private func outputDir() -> URL {
        let dir = FileManager.default.temporaryDirectory
            .appendingPathComponent("Remux/Output", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    private func uniqueURL(_ base: String, ext: String) -> URL {
        let dir = outputDir()
        var candidate = dir.appendingPathComponent(base).appendingPathExtension(ext)
        var i = 1
        while FileManager.default.fileExists(atPath: candidate.path) {
            candidate = dir.appendingPathComponent("\(base)-\(i)").appendingPathExtension(ext)
            i += 1
        }
        return candidate
    }

    // MARK: - 1. 提取音频 / 音频格式互转

    /// format: m4a/wav/alac 走 AVFoundation；mp3 走 FFmpeg libmp3lame。
    public func convertAudio(
        source: URL,
        format: AudioFormat,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        guard FileManager.default.fileExists(atPath: source.path) else { throw FeatureError.noInput }

        if format.needsFFmpeg {
            return try await convertAudioFFmpeg(source: source, progress: progress)
        }

        // 系统预设只覆盖 m4a；wav/alac 用 AVAssetReaderWriter 写 PCM。
        if format == .m4a {
            return try await exportM4A(source: source, progress: progress)
        }
        return try await exportPCM(source: source, format: format, progress: progress)
    }

    private func exportM4A(source: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> URL {
        let asset = AVAsset(url: source)
        guard try await asset.loadTracks(withMediaType: .audio).first != nil else {
            throw FeatureError.unsupportedFormat
        }
        let output = uniqueURL(source.deletingPathExtension().lastPathComponent, ext: "m4a")
        guard let exporter = AVAssetExportSession(asset: asset, presetName: AVAssetExportPresetAppleM4A) else {
            throw FeatureError.exportFailed("导出器创建失败")
        }
        exporter.outputURL = output
        exporter.outputFileType = .m4a
        exporter.exportAsynchronously {}
        try await waitForExporter(exporter, progress: progress)
        return output
    }

    private func exportPCM(
        source: URL,
        format: AudioFormat,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let asset = AVAsset(url: source)
        guard let track = try await asset.loadTracks(withMediaType: .audio).first else {
            throw FeatureError.unsupportedFormat
        }
        let settings: [String: Any] = format == .alac
            ? [AVFormatIDKey: kAudioFormatAppleLossless, AVNumberOfChannelsKey: 2, AVSampleRateKey: 44100]
            : [AVFormatIDKey: kAudioFormatLinearPCM, AVNumberOfChannelsKey: 2,
               AVSampleRateKey: 44100, AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false]
        let reader = try AVAssetReader(asset: asset)
        let outputSettings: [String: Any] = settings
        reader.add(AVAssetReaderTrackOutput(track: track, outputSettings: outputSettings))

        let ext = format.ext
        let output = uniqueURL(source.deletingPathExtension().lastPathComponent, ext: ext)
        let writer = try AVAssetWriter(outputURL: output, fileType: format == .alac ? .m4a : .wav)
        let writerSettings: [String: Any] = format == .alac
            ? [AVFormatIDKey: kAudioFormatAppleLossless, AVNumberOfChannelsKey: 2,
               AVSampleRateKey: 44100, AVEncoderBitDepthHintKey: 16]
            : settings
        writer.add(AVAssetWriterInput(mediaType: .audio, outputSettings: writerSettings))

        guard let readerOutput = reader.outputs.first, let writerInput = writer.inputs.first else {
            throw FeatureError.exportFailed("音频管线创建失败")
        }
        reader.startReading()
        writer.startWriting()
        writer.startSession(atSourceTime: .zero)

        await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
            writerInput.requestMediaDataWhenReady(on: DispatchQueue(label: "audio.write")) {
                while writerInput.isReadyForMoreMediaData {
                    if let buffer = readerOutput.copyNextSampleBuffer() {
                        writerInput.append(buffer)
                    } else {
                        writerInput.markAsFinished()
                        cont.resume()
                        break
                    }
                }
            }
        }
        await writer.finishWriting()
        guard writer.status == .completed else {
            throw FeatureError.exportFailed(writer.error?.localizedDescription ?? "写入失败")
        }
        progress(1)
        return output
    }

    private func waitForExporter(_ exporter: AVAssetExportSession, progress: @escaping @Sendable (Double) -> Void) async throws {
        while exporter.status == .waiting || exporter.status == .exporting {
            progress(Double(exporter.progress))
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard exporter.status == .completed else {
            throw FeatureError.exportFailed(exporter.error?.localizedDescription ?? "未知错误")
        }
        progress(1)
    }

    private func convertAudioFFmpeg(
        source: URL,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let output = uniqueURL(source.deletingPathExtension().lastPathComponent, ext: "mp3")
        let args = ["-y", "-i", source.path, "-vn", "-c:a", "libmp3lame", "-q:a", "2", output.path]
        let session = try await withCheckedThrowingContinuation { (c: CheckedContinuation<FFmpegSession, Error>) in
            FFmpegKit.executeWithArgumentsAsync(args, withCompleteCallback: { c.resume(returning: $0) },
                withLogCallback: nil, withStatisticsCallback: { _ in progress(0.5) })
        }
        guard ReturnCode.isSuccess(session.getReturnCode()) else {
            try? FileManager.default.removeItem(at: output)
            throw FeatureError.exportFailed("当前构建不支持 MP3 编码，请改用 M4A")
        }
        progress(1)
        return output
    }

    // MARK: - 2. 视频转 GIF（FFmpeg 调色板）

    public func makeGIF(
        source: URL,
        start: Double,
        duration: Double,
        size: GifSize,
        fps: GifFPS,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let output = uniqueURL(source.deletingPathExtension().lastPathComponent, ext: "gif")
        let palette = uniqueURL("palette-\(UUID().uuidString.prefix(6))", ext: "png")
        let vf = "fps=\(fps.rawValue),scale=\(size.width):-1:flags=lanczos"
        let ss = start > 0 ? ["-ss", String(start)] : []
        let t = duration > 0 ? ["-t", String(duration)] : []

        let args1 = ["-y"] + ss + ["-i", source.path] + t +
            ["-vf", "\(vf),palettegen=max_colors=256", "-frames:v", "1", palette.path]
        let s1 = try await withCheckedThrowingContinuation { (c: CheckedContinuation<FFmpegSession, Error>) in
            FFmpegKit.executeWithArgumentsAsync(args1, withCompleteCallback: { c.resume(returning: $0) },
                withLogCallback: nil, withStatisticsCallback: nil)
        }
        guard ReturnCode.isSuccess(s1.getReturnCode()) else {
            throw FeatureError.exportFailed("生成调色板失败")
        }

        let args2 = ["-y"] + ss + ["-i", source.path, "-i", palette.path] + t +
            ["-lavfi", "\(vf)[x];[x][1:v]paletteuse=dither=bayer", "-loop", "0", output.path]
        let s2 = try await withCheckedThrowingContinuation { (c: CheckedContinuation<FFmpegSession, Error>) in
            FFmpegKit.executeWithArgumentsAsync(args2, withCompleteCallback: { c.resume(returning: $0) },
                withLogCallback: nil, withStatisticsCallback: { _ in progress(0.6) })
        }
        try? FileManager.default.removeItem(at: palette)
        guard ReturnCode.isSuccess(s2.getReturnCode()) else {
            try? FileManager.default.removeItem(at: output)
            throw FeatureError.exportFailed("生成 GIF 失败")
        }
        progress(1)
        return output
    }

    // MARK: - 3. 做铃声（AVFoundation 导出 m4a）

    public func makeRingtone(
        source: URL,
        start: Double,
        duration: Double,
        progress: @escaping @Sendable (Double) -> Void
    ) async throws -> URL {
        let asset = AVAsset(url: source)
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard audioTracks.first != nil else { throw FeatureError.unsupportedFormat }

        let output = uniqueURL("\(source.deletingPathExtension().lastPathComponent)-铃声", ext: "m4a")
        var composites: [AVMutableCompositionTrack] = []
        let composition = AVMutableComposition()
        let mix = AVMutableAudioMix()

        for track in audioTracks {
            guard let compositionTrack = composition.addMutableTrack(
                withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid
            ) else { continue }
            let timeRange = CMTimeRange(
                start: CMTime(seconds: start, preferredTimescale: 600),
                duration: CMTime(seconds: min(duration, 30), preferredTimescale: 600)
            )
            try? compositionTrack.insertTimeRange(timeRange, of: track, at: .zero)
            composites.append(compositionTrack)

            let params = AVMutableAudioMixInputParameters(track: compositionTrack)
            params.setVolumeRamp(fromStartVolume: 0, toEndVolume: 1,
                                 timeRange: CMTimeRange(start: .zero, duration: CMTime(seconds: 0.8, preferredTimescale: 600)))
            let total = CMTime(seconds: min(duration, 30), preferredTimescale: 600)
            params.setVolumeRamp(fromStartVolume: 1, toEndVolume: 0,
                                 timeRange: CMTimeRange(start: CMTimeSubtract(total, CMTime(seconds: 0.8, preferredTimescale: 600)), duration: CMTime(seconds: 0.8, preferredTimescale: 600)))
            mix.inputParameters.append(params)
        }
        guard !composites.isEmpty else { throw FeatureError.exportFailed("截取失败") }

        guard let exporter = AVAssetExportSession(asset: composition, presetName: AVAssetExportPresetAppleM4A) else {
            throw FeatureError.exportFailed("导出器创建失败")
        }
        exporter.outputURL = output
        exporter.outputFileType = .m4a
        exporter.audioMix = mix
        exporter.exportAsynchronously {
            progress(Double(exporter.progress))
        }
        // 等待完成
        while exporter.status == .waiting || exporter.status == .exporting {
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        guard exporter.status == .completed else {
            throw FeatureError.exportFailed(exporter.error?.localizedDescription ?? "未知错误")
        }
        progress(1)
        return output
    }

    // MARK: - 4. 照片转 PDF

    public func makePDF(from images: [UIImage]) async throws -> URL {
        guard !images.isEmpty else { throw FeatureError.noInput }
        let output = uniqueURL("合成-\(dateStamp())", ext: "pdf")
        let renderer = UIGraphicsPDFRenderer(bounds: CGRect(x: 0, y: 0, width: 595, height: 842))
        let data = renderer.pdfData { context in
            for image in images {
                context.beginPage()
                let maxW: CGFloat = 595 - 40
                let maxH: CGFloat = 842 - 40
                let scale = min(maxW / image.size.width, maxH / image.size.height)
                let w = image.size.width * scale
                let h = image.size.height * scale
                let x = (595 - w) / 2
                let y = (842 - h) / 2
                image.draw(in: CGRect(x: x, y: y, width: w, height: h))
            }
        }
        try data.write(to: output)
        return output
    }

    // MARK: - 5. HEIC / 照片转 JPEG

    public func convertToJPEG(images: [UIImage]) async throws -> [URL] {
        guard !images.isEmpty else { throw FeatureError.noInput }
        var urls: [URL] = []
        for (i, image) in images.enumerated() {
            let output = uniqueURL("\(dateStamp())-\(i+1)", ext: "jpg")
            guard let data = image.jpegData(compressionQuality: 0.92) else {
                throw FeatureError.exportFailed("JPEG 编码失败")
            }
            try data.write(to: output)
            urls.append(output)
        }
        return urls
    }

    // MARK: - 工具

    private func dateStamp() -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd-HHmmss"
        return f.string(from: Date())
    }
}
