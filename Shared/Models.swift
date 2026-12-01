import Foundation

// MARK: - 媒体信息

/// 一条视频流
public struct VideoStream: Identifiable, Sendable {
    public var id: Int { index }
    public let index: Int
    public let codec: String
    public let width: Int
    public let height: Int

    public init(index: Int, codec: String, width: Int, height: Int) {
        self.index = index
        self.codec = codec
        self.width = width
        self.height = height
    }
}

/// 一条音频流
public struct AudioStream: Identifiable, Sendable {
    public var id: Int { index }
    public let index: Int
    public let codec: String
    public let language: String?
    public let channels: Int?

    public init(index: Int, codec: String, language: String?, channels: Int?) {
        self.index = index
        self.codec = codec
        self.language = language
        self.channels = channels
    }

    /// 列表里显示的一行文字，例如 "AAC · eng · 2 声道"
    public var displayName: String {
        var parts = [codec.uppercased()]
        if let language, !language.isEmpty { parts.append(language) }
        if let channels { parts.append("\(channels) 声道") }
        return parts.joined(separator: " · ")
    }
}

/// 一条字幕流。v1 不保留字幕，只用它来提示用户。
public struct SubtitleStream: Identifiable, Sendable {
    public var id: Int { index }
    public let index: Int
    public let codec: String
    public let language: String?
    public let isBitmap: Bool

    public init(index: Int, codec: String, language: String?, isBitmap: Bool) {
        self.index = index
        self.codec = codec
        self.language = language
        self.isBitmap = isBitmap
    }
}

/// probe 一个视频文件得到的信息
public struct MediaInfo: Sendable {
    public let fileName: String
    /// 时长（秒），未知为 0
    public let duration: Double
    /// 文件大小（字节）
    public let size: Int64
    public let formatName: String
    public let videoStreams: [VideoStream]
    public let audioStreams: [AudioStream]
    public let subtitleStreams: [SubtitleStream]
    public let hasBitmapSubtitle: Bool

    public init(
        fileName: String,
        duration: Double,
        size: Int64,
        formatName: String,
        videoStreams: [VideoStream],
        audioStreams: [AudioStream],
        subtitleStreams: [SubtitleStream]
    ) {
        self.fileName = fileName
        self.duration = duration
        self.size = size
        self.formatName = formatName
        self.videoStreams = videoStreams
        self.audioStreams = audioStreams
        self.subtitleStreams = subtitleStreams
        self.hasBitmapSubtitle = subtitleStreams.contains { $0.isBitmap }
    }

    public var primaryVideo: VideoStream? { videoStreams.first }

    public var resolutionText: String {
        guard let video = primaryVideo, video.width > 0, video.height > 0 else {
            return "未知分辨率"
        }
        return "\(video.width)×\(video.height)"
    }

    public var durationText: String {
        guard duration > 0 else { return "未知时长" }
        let total = Int(duration.rounded())
        let hours = total / 3600
        let minutes = (total % 3600) / 60
        let seconds = total % 60
        if hours > 0 {
            return String(format: "%d:%02d:%02d", hours, minutes, seconds)
        }
        return String(format: "%d:%02d", minutes, seconds)
    }

    public var sizeText: String {
        guard size > 0 else { return "未知大小" }
        let formatter = ByteCountFormatter()
        formatter.countStyle = .file
        return formatter.string(fromByteCount: size)
    }
}

// MARK: - 转换模式

public enum ConversionMode: String, CaseIterable, Sendable {
    case remux
    case audioOnly
    case fullReencode

    /// 列表徽标上的短词
    public var label: String {
        switch self {
        case .remux: return "换壳"
        case .audioOnly: return "音频重编"
        case .fullReencode: return "全量重编"
        }
    }

    /// 给用户看的一句话说明
    public var description: String {
        switch self {
        case .remux: return "只换容器，画面和声音原样保留，速度最快"
        case .audioOnly: return "画面原样复制，只把声音转成通用格式"
        case .fullReencode: return "画面和声音都重新编码，需要多花一点时间"
        }
    }
}

// MARK: - 错误

public enum ConversionError: LocalizedError, Sendable, Equatable {
    case unreadableFile
    case noVideoStream
    case unsupportedAudio
    case outputValidationFailed
    case cancelled
    case diskFull
    case photoAccessDenied
    case unknown

    public var errorDescription: String? {
        switch self {
        case .unreadableFile: return "文件损坏或无法识别，换个文件再试"
        case .noVideoStream: return "这个文件里没有视频流"
        case .unsupportedAudio: return "这条音轨的格式不支持转换"
        case .outputValidationFailed: return "输出文件校验没通过，转换结果不可用"
        case .cancelled: return "转换已取消"
        case .diskFull: return "磁盘空间不足，请清理后再试"
        case .photoAccessDenied: return "没有写入相册的权限，请在系统设置里允许"
        case .unknown: return "转换失败，原因未知"
        }
    }
}

// MARK: - 转换任务

public enum JobState: String, Sendable {
    case importing
    case pending
    case running
    case done
    case failed
    case cancelled

    public var label: String {
        switch self {
        case .importing: return "导入中"
        case .pending: return "等待"
        case .running: return "转换中"
        case .done: return "已完成"
        case .failed: return "失败"
        case .cancelled: return "已取消"
        }
    }
}

public struct ConversionJob: Identifiable, Sendable {
    public let id: UUID
    /// 导入完成前为 nil，落盘后赋值。probe 和转换只在非 nil 时进行。
    public var sourceURL: URL?
    public var fileName: String
    public var mediaInfo: MediaInfo?
    public var mode: ConversionMode
    /// 选中的音频流的 ffprobe 流序号（全局序号），没有音频时为 nil
    public var audioTrackIndex: Int?
    /// 0...1
    public var progress: Double
    public var state: JobState
    public var outputURL: URL?
    public var errorMessage: String?

    public init(
        sourceURL: URL?,
        fileName: String? = nil,
        mediaInfo: MediaInfo? = nil,
        mode: ConversionMode = .remux,
        audioTrackIndex: Int? = nil,
        state: JobState = .pending
    ) {
        self.id = UUID()
        self.sourceURL = sourceURL
        self.fileName = fileName ?? sourceURL?.lastPathComponent ?? "未命名视频"
        self.mediaInfo = mediaInfo
        self.mode = mode
        self.audioTrackIndex = audioTrackIndex
        self.progress = 0
        self.state = state
        self.outputURL = nil
        self.errorMessage = nil
    }
}
