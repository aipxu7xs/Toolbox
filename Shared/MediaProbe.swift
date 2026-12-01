import Foundation
import AVFoundation
import ffmpegkit

/// 用 FFprobe 读取视频文件信息的工具。
/// FFprobe 失败时回退到 AVFoundation，保证相册/文件 App 来源的视频都能拿到媒体信息。
public enum MediaProbe {

    /// 图形字幕编码：这类字幕是图片不是文字，v1 不处理，只用来提示用户
    private static let bitmapSubtitleCodecs: Set<String> = [
        "pgs", "dvdsub", "hdmv_pgs_subtitle", "dvb_subtitle", "xsub"
    ]

    /// 读取一个视频文件的信息。先试 FFprobe，失败回退 AVFoundation。
    /// 拿不到信息或没有视频流时 throw。
    public static func probe(url: URL) throws -> MediaInfo {
        do {
            return try probeWithFFprobe(url: url)
        } catch {
            return try probeWithAVFoundation(url: url)
        }
    }

    // MARK: - FFprobe 主路径

    private static func probeWithFFprobe(url: URL) throws -> MediaInfo {
        let session = FFprobeKit.getMediaInformation(url.path)
        guard let information = session.getMediaInformation() else {
            throw ConversionError.unreadableFile
        }

        var videoStreams: [VideoStream] = []
        var audioStreams: [AudioStream] = []
        var subtitleStreams: [SubtitleStream] = []

        for stream in information.getStreams() {
            guard let type = stream.getType(), let codec = stream.getCodec() else { continue }
            let index = stream.getIndex()?.intValue ?? 0
            switch type {
            case "video":
                videoStreams.append(VideoStream(
                    index: index,
                    codec: codec,
                    width: stream.getWidth()?.intValue ?? 0,
                    height: stream.getHeight()?.intValue ?? 0
                ))
            case "audio":
                let language = stream.getTags()?["language"] as? String
                let channels = (stream.getProperty("channels") as? NSNumber)?.intValue
                audioStreams.append(AudioStream(
                    index: index,
                    codec: codec,
                    language: language,
                    channels: channels
                ))
            case "subtitle":
                let language = stream.getTags()?["language"] as? String
                let isBitmap = bitmapSubtitleCodecs.contains(codec.lowercased())
                subtitleStreams.append(SubtitleStream(
                    index: index,
                    codec: codec,
                    language: language,
                    isBitmap: isBitmap
                ))
            default:
                break
            }
        }

        guard !videoStreams.isEmpty else { throw ConversionError.noVideoStream }

        let duration = Double(information.getDuration() ?? "") ?? 0
        let size = fileSize(of: url) ?? Int64(information.getSize() ?? "") ?? 0

        return MediaInfo(
            fileName: url.lastPathComponent,
            duration: duration,
            size: size,
            formatName: information.getFormat() ?? "",
            videoStreams: videoStreams,
            audioStreams: audioStreams,
            subtitleStreams: subtitleStreams
        )
    }

    // MARK: - AVFoundation 回退路径

    /// FFprobe 不可用时用系统 AVAsset 读取。同步读取 duration/tracks 在 iOS 上可靠，
    /// 对相册来源的视频（含 HEVC、Instagram 转存）兼容性好。
    private static func probeWithAVFoundation(url: URL) throws -> MediaInfo {
        let asset = AVAsset(url: url)
        guard asset.isPlayable || asset.tracks.count > 0 else {
            throw ConversionError.unreadableFile
        }

        let duration = CMTimeGetSeconds(asset.duration)
        let videoTracks = asset.tracks(withMediaType: .video)
        guard let firstVideo = videoTracks.first else {
            throw ConversionError.noVideoStream
        }

        let naturalSize = firstVideo.naturalSize
        let videoCodec = codecHint(for: firstVideo, preferred: "h264")

        let videoStreams = videoTracks.enumerated().map { index, track in
            let size = track.naturalSize
            return VideoStream(
                index: index,
                codec: codecHint(for: track, preferred: videoCodec),
                width: Int(size.width),
                height: Int(size.height)
            )
        }

        let audioTracks = asset.tracks(withMediaType: .audio)
        let audioStreams = audioTracks.enumerated().map { index, track in
            AudioStream(
                index: videoTracks.count + index,
                codec: codecHint(for: track, preferred: "aac"),
                language: languageCode(for: track),
                channels: channelCount(for: track)
            )
        }

        return MediaInfo(
            fileName: url.lastPathComponent,
            duration: duration,
            size: fileSize(of: url) ?? 0,
            formatName: "AVFoundation",
            videoStreams: videoStreams,
            audioStreams: audioStreams,
            subtitleStreams: []
        )
    }

    /// 从 CMFormatDescription 里读 FourCC，映射成 FFmpeg 编码名。
    /// 读不到就返回 preferred 兜底，避免 mode 判定为全量重编。
    private static func codecHint(for track: AVAssetTrack, preferred: String) -> String {
        guard let description = track.formatDescriptions.first else { return preferred }
        let formatDescription = description as! CMFormatDescription
        let codecType = CMFormatDescriptionGetMediaSubType(formatDescription)
        switch codecType {
        case kCMVideoCodecType_H264: return "h264"
        case kCMVideoCodecType_HEVC: return "hevc"
        case kAudioFormatMPEG4AAC: return "aac"
        case kAudioFormatLinearPCM: return "pcm_s16le"
        default: return preferred
        }
    }

    private static func languageCode(for track: AVAssetTrack) -> String? {
        guard let tag = track.languageCode else { return nil }
        return tag == "und" ? nil : tag
    }

    private static func channelCount(for track: AVAssetTrack) -> Int? {
        guard let description = track.formatDescriptions.first else { return nil }
        let formatDescription = description as! CMFormatDescription
        guard let audioDescription = CMAudioFormatDescriptionGetStreamBasicDescription(formatDescription) else {
            return nil
        }
        return Int(audioDescription.pointee.mChannelsPerFrame)
    }

    // MARK: - 通用工具

    private static func fileSize(of url: URL) -> Int64? {
        guard let attributes = try? FileManager.default.attributesOfItem(atPath: url.path),
              let size = attributes[.size] as? NSNumber else { return nil }
        return size.int64Value
    }

    /// 能直接装进 MP4 的视频编码
    public static func isCompatibleVideoCodec(_ codec: String) -> Bool {
        ["h264", "hevc", "h265"].contains(codec.lowercased())
    }

    /// 能直接装进 MP4 的音频编码
    public static func isCompatibleAudioCodec(_ codec: String) -> Bool {
        codec.lowercased() == "aac"
    }
}
