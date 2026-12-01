import SwiftUI
import PhotosUI
import UniformTypeIdentifiers
import Photos
import AVFoundation
import CoreImage

// ============================================================
// 媒体类工具：要动文件、动 FFmpeg 的那批
// ============================================================

struct MediaToolBody: View {
    let tool: Tool

    var body: some View {
        switch tool.id {
        case "video-mp4":     VideoConvertToolView()
        case "audio-extract": AudioExtractToolView()
        case "video-gif":     GifToolView()
        case "ringtone":      RingtoneToolView()
        case "livephoto":     LivePhotoToolView()
        case "link-download": LinkDownloadToolView()
        case "unzip":         UnzipToolView()
        case "pdf-make":      ImageToPDFToolView()
        case "image-jpeg":    ImageConvertToolView()
        case "image-compress": ImageCompressToolView()
        case "image-resize":  ImageResizeToolView()
        case "qr-scan":       QRScanToolView()
        default:
            SolidCard(level: 1) {
                Text("这个工具还在做，先玩别的。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }
}

// MARK: - 同用零件

/// 相册视频导入（复制到沙盒，ASCII 文件名，避免 probe 挂）
struct PickedVideo: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .movie) { received in
            let name = "in-\(UUID().uuidString.prefix(8)).mov"
            let dst = FileManager.default.temporaryDirectory.appendingPathComponent(name)
            try? FileManager.default.removeItem(at: dst)
            try? FileManager.default.copyItem(at: received.file, to: dst)
            return PickedVideo(url: dst)
        }
    }
}

struct ProgressBlock: View {
    let value: Double
    var caption: String = "处理中"

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ProgressView(value: value).tint(Theme.accent)
            HStack {
                Text(caption).font(.caption2).foregroundStyle(Theme.textSecondary)
                Spacer()
                Text("\(Int(value * 100))%")
                    .font(.caption2).foregroundStyle(Theme.textTertiary).monospacedDigit()
            }
        }
        .padding(12)
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
    }
}

/// 结果：文件名 + 分享 / 存相册
struct OutputBlock: View {
    let url: URL
    var isVideo: Bool = true
    @State private var saved = false

    private var sizeText: String {
        let attrs = try? FileManager.default.attributesOfItem(atPath: url.path)
        guard let n = attrs?[.size] as? Int64 else { return "" }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: n)
    }

    var body: some View {
        SolidCard(level: 1) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(Theme.accent)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(url.lastPathComponent)
                            .font(.footnote).lineLimit(1)
                            .foregroundStyle(Theme.textPrimary)
                        Text(sizeText)
                            .font(.caption2).foregroundStyle(Theme.textSecondary)
                    }
                    Spacer()
                }
                HStack(spacing: 10) {
                    Button {
                        save()
                    } label: {
                        Text(saved ? "已存相册" : "存相册")
                            .font(.footnote).fontWeight(.medium)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Theme.accent)
                            .foregroundStyle(Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(saved)

                    ShareLink(item: url) {
                        Text("分享")
                            .font(.footnote).fontWeight(.medium)
                            .frame(maxWidth: .infinity).padding(.vertical, 10)
                            .background(Theme.surfaceSunken)
                            .foregroundStyle(Theme.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                }
            }
        }
    }

    private func save() {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges({
                if isVideo {
                    PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: url)
                } else if let data = try? Data(contentsOf: url), let img = UIImage(data: data) {
                    PHAssetChangeRequest.creationRequestForAsset(from: img)
                }
            }, completionHandler: { ok, _ in
                if ok { DispatchQueue.main.async { saved = true } }
            })
        }
    }
}

// ============================================================
// 视频转 MP4
// ============================================================

struct VideoConvertToolView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showImporter = false
    @State private var source: URL?
    @State private var info: MediaInfo?
    @State private var working = false
    @State private var progress: Double = 0
    @State private var output: URL?
    @State private var message = ""
    @State private var isError = false
    private let engine = ConversionEngine()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .videos) {
                pickLabel("从相册选视频", filled: source == nil)
            }
            Button {
                showImporter = true
            } label: {
                pickLabel("从文件选", filled: false)
            }
            .buttonStyle(.plain)

            if let info = info {
                SolidCard(level: 1) {
                    VStack(spacing: 0) {
                        DetailRow(label: "格式", value: info.formatName.isEmpty ? "未知" : info.formatName)
                        Divider().overlay(Theme.hairline)
                        DetailRow(label: "分辨率", value: info.resolutionText)
                        Divider().overlay(Theme.hairline)
                        DetailRow(label: "时长", value: info.durationText)
                    }
                }
            }
            if working { ProgressBlock(value: progress, caption: "换壳中") }
            if let output = output { OutputBlock(url: output) }
            if !message.isEmpty {
                Text(message)
                    .font(.caption)
                    .foregroundStyle(isError ? Color.orange : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if source != nil && !working && output == nil {
                PrimaryButton(title: "转成 MP4") { start() }
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.movie, .video],
                      allowsMultipleSelection: false,
                      onCompletion: handleImport)
        .onChange(of: pickerItems) { _, newItems in
            guard let item = newItems.first else { return }
            pickerItems = []
            Task { await loadFromPicker(item) }
        }
    }

    private func pickLabel(_ title: String, filled: Bool) -> some View {
        Text(title)
            .font(.subheadline)
            .fontWeight(filled ? .semibold : .regular)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(filled ? Theme.accent : Theme.surface1)
            .foregroundStyle(filled ? Color.white : Theme.textPrimary)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
    }

    private func loadFromPicker(_ item: PhotosPickerItem) async {
        do {
            guard let picked = try await item.loadTransferable(type: PickedVideo.self) else {
                throw ConversionError.unreadableFile
            }
            await MainActor.run {
                source = picked.url
                output = nil
                message = ""
            }
            let probed = try MediaProbe.probe(url: picked.url)
            await MainActor.run { info = probed }
        } catch {
            await MainActor.run {
                isError = true
                message = "读不出这个视频：\(error.localizedDescription)"
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("in-\(UUID().uuidString.prefix(8)).\(url.pathExtension)")
        try? FileManager.default.copyItem(at: url, to: dst)
        source = dst
        output = nil
        message = ""
        if let probed = try? MediaProbe.probe(url: dst) { info = probed }
    }

    private func start() {
        guard let source = source else { return }
        working = true
        progress = 0
        isError = false
        message = ""
        Task {
            do {
                var job = ConversionJob(sourceURL: source, mediaInfo: info)
                if let info = info {
                    job.mode = ConversionEngine.decideMode(info: info,
                                                           audioTrackIndex: info.audioStreams.first?.index)
                } else {
                    job.mode = .remux
                }
                let out = try await engine.convert(job: job) { value in
                    Task { @MainActor in progress = value }
                }
                await MainActor.run {
                    output = out
                    working = false
                    progress = 1
                }
            } catch {
                await MainActor.run {
                    working = false
                    isError = true
                    message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// ============================================================
// 提取音频
// ============================================================

struct AudioExtractToolView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showImporter = false
    @State private var source: URL?
    @State private var format: AudioFormat = .m4a
    @State private var working = false
    @State private var progress: Double = 0
    @State private var output: URL?
    @State private var message = ""
    @State private var isError = false
    private let engine = FeatureEngine.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .videos) {
                Text(source == nil ? "从相册选视频" : "换一个")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            Button {
                showImporter = true
            } label: {
                Text("从文件选")
                    .font(.subheadline)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.surface1).foregroundStyle(Theme.textPrimary)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            .buttonStyle(.plain)

            if source != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("存成什么格式")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                    ChipPicker(options: AudioFormat.allCases.map { $0.label },
                               selection: Binding(
                                get: { AudioFormat.allCases.firstIndex(of: format) ?? 0 },
                                set: { format = AudioFormat.allCases[$0] }))
                }
            }
            if working { ProgressBlock(value: progress, caption: "抽音频中") }
            if let output = output { OutputBlock(url: output, isVideo: false) }
            if !message.isEmpty {
                Text(message).font(.caption)
                    .foregroundStyle(isError ? Color.orange : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if source != nil && !working && output == nil {
                PrimaryButton(title: "提取") { start() }
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.movie, .video, .audio],
                      allowsMultipleSelection: false,
                      onCompletion: handleImport)
        .onChange(of: pickerItems) { _, newItems in
            guard let item = newItems.first else { return }
            pickerItems = []
            Task {
                if let picked = try? await item.loadTransferable(type: PickedVideo.self) {
                    await MainActor.run {
                        source = picked.url
                        output = nil
                        message = ""
                    }
                }
            }
        }
    }

    private func handleImport(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, let url = urls.first else { return }
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        let dst = FileManager.default.temporaryDirectory
            .appendingPathComponent("in-\(UUID().uuidString.prefix(8)).\(url.pathExtension)")
        try? FileManager.default.copyItem(at: url, to: dst)
        source = dst
        output = nil
        message = ""
    }

    private func start() {
        guard let source = source else { return }
        working = true
        progress = 0
        isError = false
        message = ""
        Task {
            do {
                let out = try await engine.convertAudio(source: source, format: format) { value in
                    Task { @MainActor in progress = value }
                }
                await MainActor.run {
                    output = out
                    working = false
                    progress = 1
                }
            } catch {
                await MainActor.run {
                    working = false
                    isError = true
                    message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// ============================================================
// 视频转 GIF
// ============================================================

struct GifToolView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var source: URL?
    @State private var duration: Double = 0
    @State private var startAt: Double = 0
    @State private var length: Double = 3
    @State private var size: GifSize = .medium
    @State private var fps: GifFPS = .medium
    @State private var working = false
    @State private var progress: Double = 0
    @State private var output: URL?
    @State private var message = ""
    @State private var isError = false
    private let engine = FeatureEngine.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .videos) {
                Text(source == nil ? "从相册选视频" : "换一个")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }

            if source != nil {
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Text("起点 \(String(format: "%.1f", startAt)) 秒")
                            .font(.footnote).foregroundStyle(Theme.textSecondary)
                        Spacer()
                        Text("取 \(String(format: "%.1f", length)) 秒")
                            .font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                    Slider(value: $startAt, in: 0...max(duration - 0.5, 0.5)).tint(Theme.accent)
                    HStack {
                        Text("长度").font(.caption2).foregroundStyle(Theme.textTertiary)
                        Slider(value: $length, in: 0.5...min(10, max(duration, 0.6))).tint(Theme.accent)
                    }
                    Text("大小").font(.footnote).foregroundStyle(Theme.textSecondary)
                    ChipPicker(options: GifSize.allCases.map { $0.label },
                               selection: Binding(
                                get: { GifSize.allCases.firstIndex(of: size) ?? 1 },
                                set: { size = GifSize.allCases[$0] }))
                    Text("帧率").font(.footnote).foregroundStyle(Theme.textSecondary)
                    ChipPicker(options: GifFPS.allCases.map { "\($0.rawValue) fps" },
                               selection: Binding(
                                get: { GifFPS.allCases.firstIndex(of: fps) ?? 1 },
                                set: { fps = GifFPS.allCases[$0] }))
                }
            }
            if working { ProgressBlock(value: progress, caption: "生成 GIF 中") }
            if let output = output { OutputBlock(url: output, isVideo: false) }
            if !message.isEmpty {
                Text(message).font(.caption)
                    .foregroundStyle(isError ? Color.orange : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if source != nil && !working && output == nil {
                PrimaryButton(title: "生成 GIF") { start() }
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard let item = newItems.first else { return }
            pickerItems = []
            Task {
                if let picked = try? await item.loadTransferable(type: PickedVideo.self) {
                    let probed = try? MediaProbe.probe(url: picked.url)
                    await MainActor.run {
                        source = picked.url
                        duration = probed?.duration ?? 10
                        startAt = 0
                        length = min(3, max(duration, 0.5))
                        output = nil
                        message = ""
                    }
                }
            }
        }
    }

    private func start() {
        guard let source = source else { return }
        working = true
        progress = 0
        isError = false
        message = ""
        Task {
            do {
                let out = try await engine.makeGIF(source: source,
                                                   start: startAt,
                                                   duration: length,
                                                   size: size,
                                                   fps: fps) { value in
                    Task { @MainActor in progress = value }
                }
                await MainActor.run { output = out; working = false; progress = 1 }
            } catch {
                await MainActor.run {
                    working = false
                    isError = true
                    message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// ============================================================
// 做铃声
// ============================================================

struct RingtoneToolView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var source: URL?
    @State private var duration: Double = 0
    @State private var startAt: Double = 0
    @State private var working = false
    @State private var progress: Double = 0
    @State private var output: URL?
    @State private var message = ""
    @State private var isError = false
    private let engine = FeatureEngine.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .videos) {
                Text(source == nil ? "从相册选视频 / 音频" : "换一个")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if source != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("起点 \(String(format: "%.1f", startAt)) 秒 · 最长 30 秒")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                    Slider(value: $startAt, in: 0...max(duration - 1, 1)).tint(Theme.accent)
                    Text("首尾自动淡入淡出，存进相册后可以去「声音与触感」里设成铃声。")
                        .font(.caption2).foregroundStyle(Theme.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if working { ProgressBlock(value: progress, caption: "做铃声中") }
            if let output = output { OutputBlock(url: output, isVideo: false) }
            if !message.isEmpty {
                Text(message).font(.caption)
                    .foregroundStyle(isError ? Color.orange : Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if source != nil && !working && output == nil {
                PrimaryButton(title: "做铃声") { start() }
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard let item = newItems.first else { return }
            pickerItems = []
            Task {
                if let picked = try? await item.loadTransferable(type: PickedVideo.self) {
                    let probed = try? MediaProbe.probe(url: picked.url)
                    await MainActor.run {
                        source = picked.url
                        duration = probed?.duration ?? 30
                        startAt = 0
                        output = nil
                        message = ""
                    }
                }
            }
        }
    }

    private func start() {
        guard let source = source else { return }
        working = true
        progress = 0
        isError = false
        message = ""
        let length = min(30, max(duration - startAt, 1))
        Task {
            do {
                let out = try await engine.makeRingtone(source: source,
                                                        start: startAt,
                                                        duration: length) { value in
                    Task { @MainActor in progress = value }
                }
                await MainActor.run { output = out; working = false; progress = 1 }
            } catch {
                await MainActor.run {
                    working = false
                    isError = true
                    message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// ============================================================
// 实况照片
// ============================================================

struct LivePhotoToolView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var source: URL?
    @State private var duration: Double = 0
    @State private var moment: Double = 0
    @State private var working = false
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 1, matching: .videos) {
                Text(source == nil ? "从相册选视频" : "换一个")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if source != nil {
                VStack(alignment: .leading, spacing: 8) {
                    Text("挑一刻：第 \(String(format: "%.1f", moment)) 秒")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                    Slider(value: $moment, in: 0...max(duration, 1)).tint(Theme.accent)
                    Text("这一刻前后各一秒半，凑成三秒，做好直接进相册。")
                        .font(.caption2).foregroundStyle(Theme.textTertiary)
                }
            }
            if working {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.accent)
                    Text("抽帧、裁片段中").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            if !message.isEmpty {
                Text(message).font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if source != nil && !working {
                PrimaryButton(title: "做成实况照片") { start() }
            }
        }
        .onChange(of: pickerItems) { _, newItems in
            guard let item = newItems.first else { return }
            pickerItems = []
            Task {
                if let picked = try? await item.loadTransferable(type: PickedVideo.self) {
                    let probed = try? MediaProbe.probe(url: picked.url)
                    await MainActor.run {
                        source = picked.url
                        duration = probed?.duration ?? 10
                        moment = min(1.5, duration / 2)
                        message = ""
                    }
                }
            }
        }
    }

    private func start() {
        guard let source = source else { return }
        working = true
        message = "正在处理…"
        Task {
            do {
                _ = try await LivePhotoEngine.make(from: source, moment: moment)
                await MainActor.run {
                    working = false
                    message = "存进相册了，打开「照片」按住这张就会动。"
                }
            } catch {
                await MainActor.run {
                    working = false
                    message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                }
            }
        }
    }
}

// ============================================================
// 图片合成 PDF / 转 JPEG / 压缩 / 改尺寸 / 二维码识别
// ============================================================

struct ImageToPDFToolView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var working = false
    @State private var output: URL?
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $items, maxSelectionCount: 20, matching: .images) {
                Text(images.isEmpty ? "从相册选照片" : "已选 \(images.count) 张 · 再选")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if working {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.accent)
                    Text("合成中").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            if let output = output { OutputBlock(url: output, isVideo: false) }
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if !images.isEmpty && !working && output == nil {
                PrimaryButton(title: "合成 PDF") {
                    working = true
                    Task {
                        do {
                            let out = try await FeatureEngine.shared.makePDF(from: images)
                            await MainActor.run { output = out; working = false }
                        } catch {
                            await MainActor.run { working = false; message = error.localizedDescription }
                        }
                    }
                }
            }
        }
        .onChange(of: items) { _, newItems in
            Task {
                var loaded: [UIImage] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        loaded.append(img)
                    }
                }
                await MainActor.run {
                    images = loaded
                    output = nil
                }
            }
        }
    }
}

struct ImageConvertToolView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var outputs: [URL] = []
    @State private var working = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $items, maxSelectionCount: 20, matching: .images) {
                Text(outputs.isEmpty ? "从相册选照片" : "再转一批")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if working {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.accent)
                    Text("转换中").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            ForEach(outputs, id: \.self) { url in
                OutputBlock(url: url, isVideo: false)
            }
        }
        .onChange(of: items) { _, newItems in
            guard !newItems.isEmpty else { return }
            working = true
            Task {
                var imgs: [UIImage] = []
                for item in newItems {
                    if let data = try? await item.loadTransferable(type: Data.self),
                       let img = UIImage(data: data) {
                        imgs.append(img)
                    }
                }
                let urls = (try? await FeatureEngine.shared.convertToJPEG(images: imgs)) ?? []
                await MainActor.run {
                    outputs = urls
                    working = false
                }
            }
        }
    }
}

struct ImageCompressToolView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var quality: Double = 0.7
    @State private var result: UIImage?
    @State private var output: URL?
    @State private var originalSize = 0
    @State private var message = ""

    private func newSizeText() -> String {
        guard let url = output,
              let n = (try? FileManager.default.attributesOfItem(atPath: url.path))?[.size] as? Int64 else {
            return ""
        }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: n)
    }

    private var originalText: String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: Int64(originalSize))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $items, maxSelectionCount: 1, matching: .images) {
                Text(result == nil ? "从相册选照片" : "换一张")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if result != nil {
                HStack {
                    Text("质量 \(Int(quality * 100))%")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                    Slider(value: $quality, in: 0.2...0.95).tint(Theme.accent)
                }
                HStack {
                    Text("原图 \(originalText)")
                        .font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text("压缩后 \(newSizeText())")
                        .font(.caption).foregroundStyle(Theme.accent)
                }
                PrimaryButton(title: "按这个质量压") { compress() }
            }
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
            if let output = output {
                OutputBlock(url: output, isVideo: false)
            }
        }
        .onChange(of: items) { _, newItems in
            guard let item = newItems.first else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run {
                        result = img
                        originalSize = data.count
                        output = nil
                        message = ""
                    }
                    compress()
                }
            }
        }
    }

    private func compress() {
        guard let img = result, let data = img.jpegData(compressionQuality: quality) else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("compressed-\(UUID().uuidString.prefix(6)).jpg")
        try? data.write(to: url)
        output = url
    }
}

struct ImageResizeToolView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var targetWidth: Double = 1080
    @State private var result: UIImage?
    @State private var output: URL?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $items, maxSelectionCount: 1, matching: .images) {
                Text(result == nil ? "从相册选照片" : "换一张")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if let img = result {
                Text("原图 \(Int(img.size.width)) × \(Int(img.size.height))")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                HStack {
                    Text("宽 \(Int(targetWidth))").font(.footnote).foregroundStyle(Theme.textSecondary)
                    Slider(value: $targetWidth, in: 100...4000, step: 10).tint(Theme.accent)
                }
                PrimaryButton(title: "缩放") { resize() }
            }
            if let output = output {
                OutputBlock(url: output, isVideo: false)
            }
        }
        .onChange(of: items) { _, newItems in
            guard let item = newItems.first else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self),
                   let img = UIImage(data: data) {
                    await MainActor.run {
                        result = img
                        targetWidth = img.size.width
                        output = nil
                    }
                }
            }
        }
    }

    private func resize() {
        guard let img = result else { return }
        let scale = targetWidth / img.size.width
        let size = CGSize(width: targetWidth, height: img.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let scaled = renderer.image { _ in img.draw(in: CGRect(origin: .zero, size: size)) }
        guard let data = scaled.jpegData(compressionQuality: 0.92) else { return }
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("resized-\(UUID().uuidString.prefix(6)).jpg")
        try? data.write(to: url)
        output = url
    }
}

struct QRScanToolView: View {
    @State private var items: [PhotosPickerItem] = []
    @State private var text = ""
    @State private var message = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PhotosPicker(selection: $items, maxSelectionCount: 1, matching: .images) {
                Text("从相册选带码的图")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            if !text.isEmpty {
                ResultBlock(title: "读出来的是", text: text, mono: false)
            }
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .onChange(of: items) { _, newItems in
            guard let item = newItems.first else { return }
            Task {
                guard let data = try? await item.loadTransferable(type: Data.self),
                      let img = UIImage(data: data),
                      let cg = img.cgImage else { return }
                let detector = CIDetector(ofType: CIDetectorTypeQRCode,
                                          context: nil,
                                          options: [CIDetectorAccuracy: CIDetectorAccuracyHigh])
                let features = detector?.features(in: CIImage(cgImage: cg)) ?? []
                let value = (features.first as? CIQRCodeFeature)?.messageString ?? ""
                await MainActor.run {
                    text = value
                    message = value.isEmpty ? "这张图里没找到二维码" : ""
                }
            }
        }
    }
}

// ============================================================
// 链接下载
// ============================================================

@MainActor
final class LinkModel: ObservableObject {
    enum Phase { case idle, parsing, ready, downloading, done, failed }

    @Published var input = ""
    @Published var phase: Phase = .idle
    @Published var parsed: ParsedMedia?
    @Published var selected: MediaCandidate?
    @Published var progress: Double = 0
    @Published var errorText: String?
    @Published var output: URL?

    private let downloader = LinkFileDownloader()
    private var task: Task<Void, Never>?

    func useClipboard() {
        if let s = UIPasteboard.general.string, let u = LinkExtractor.url(from: s) {
            input = u.absoluteString
        } else if let u = UIPasteboard.general.url {
            input = u.absoluteString
        }
    }

    func parse() {
        guard let url = LinkExtractor.url(from: input) else {
            errorText = LinkError.invalidURL.errorDescription
            phase = .failed
            return
        }
        phase = .parsing
        errorText = nil
        parsed = nil
        output = nil
        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let result = try await LinkResolverRegistry.resolve(url)
                self.parsed = result
                self.selected = result.candidates.first
                self.phase = .ready
            } catch {
                self.errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed
            }
        }
    }

    func download() {
        guard let media = parsed, let candidate = selected else { return }
        phase = .downloading
        progress = 0
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Downloads", isDirectory: true)
        let ext = candidate.url.pathExtension.isEmpty ? "mp4" : candidate.url.pathExtension
        var name = media.title.replacingOccurrences(of: "/", with: "-")
        if name.count > 40 { name = String(name.prefix(40)) }
        let dest = dir.appendingPathComponent("\(name)-\(Int(Date().timeIntervalSince1970)).\(ext)")

        task?.cancel()
        task = Task { [weak self] in
            guard let self else { return }
            do {
                let file = try await self.downloader.download(candidate, to: dest) { p in
                    Task { @MainActor in self.progress = p }
                }
                self.output = file
                self.phase = .done
    } catch {
                self.errorText = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                self.phase = .failed
            }
        }
    }
}

struct LinkDownloadToolView: View {
    @StateObject private var model = LinkModel()

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Image(systemName: "link")
                    .foregroundStyle(Theme.accent)
                TextField("贴一个分享链接", text: $model.input, axis: .vertical)
                    .lineLimit(1...3)
                    .font(.subheadline)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            }
            .padding(12)
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))

            HStack(spacing: 10) {
                Button {
                    model.useClipboard()
                } label: {
                    Text("从剪贴板")
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(Theme.surface1).foregroundStyle(Theme.textPrimary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                Button {
                    model.parse()
                } label: {
                    Text(model.phase == .parsing ? "解析中…" : "解析")
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(model.input.isEmpty ? Theme.surfaceSunken : Theme.accent)
                        .foregroundStyle(model.input.isEmpty ? Theme.textTertiary : Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(model.input.isEmpty || model.phase == .parsing)
            }

            if let media = model.parsed {
                SolidCard(level: 1) {
                    VStack(alignment: .leading, spacing: 10) {
                        Text(media.platform.displayName)
                            .font(.caption2).fontWeight(.semibold)
                            .foregroundStyle(Theme.accent)
                        Text(media.title)
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(Theme.textPrimary)
                            .lineLimit(3)
                        if media.candidates.count > 1 {
                            ChipPicker(options: media.candidates.map { $0.quality },
                                       selection: Binding(
                                        get: { media.candidates.firstIndex(where: { $0.id == model.selected?.id }) ?? 0 },
                                        set: { model.selected = media.candidates[$0] }))
                        }
                        if let note = media.note {
                            Text(note)
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }

            if model.phase == .downloading {
                ProgressBlock(value: model.progress, caption: "下载中")
            }
            if let output = model.output {
                OutputBlock(url: output, isVideo: true)
            }
            if let error = model.errorText {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(Color.orange)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if model.phase == .ready || model.phase == .downloading {
                PrimaryButton(title: "下载", disabled: model.selected == nil || model.phase == .downloading) {
                    model.download()
                }
            }
        }
    }
}

// ============================================================
// 解压缩
// ============================================================

struct UnzipToolView: View {
    @State private var showImporter = false
    @State private var working = false
    @State private var message = ""
    @State private var result: ArchiveResult?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                showImporter = true
            } label: {
                Text("从文件选压缩包")
                    .font(.subheadline).fontWeight(.semibold)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(Theme.accent).foregroundStyle(Color.white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            .buttonStyle(.plain)

            Text("ZIP 能解，中文文件名不乱码；RAR / 7z 是另外的算法，暂时解不开。")
                .font(.caption2).foregroundStyle(Theme.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            if working {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.accent)
                    Text("解压中").font(.caption).foregroundStyle(Theme.textSecondary)
                }
            }
            if let r = result {
                SolidCard(level: 1) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("解出 \(r.fileCount) 个文件")
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(Theme.textPrimary)
                        Text("在「文件」App → 我的 iPhone → Toolbox → Unzipped/\(r.directory.lastPathComponent)")
                            .font(.caption2).foregroundStyle(Theme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        ForEach(r.entries.prefix(6), id: \.self) { url in
                            Text(url.lastPathComponent)
                                .font(.caption2)
                                .foregroundStyle(Theme.textSecondary)
                                .lineLimit(1)
                        }
                    }
                }
            }
            if !message.isEmpty {
                Text(message).font(.caption).foregroundStyle(Theme.textSecondary)
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.zip, .archive],
                      allowsMultipleSelection: false) { result in
            guard case .success(let urls) = result, let url = urls.first else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let dst = FileManager.default.temporaryDirectory
                .appendingPathComponent("in-\(UUID().uuidString.prefix(8)).zip")
            try? FileManager.default.copyItem(at: url, to: dst)
            working = true
            message = ""
            Task {
                do {
                    let r = try await Task.detached(priority: .userInitiated) {
                        try ArchiveEngine.extract(zip: dst)
                    }.value
                    await MainActor.run {
                        result = r
                        working = false
                    }
                } catch {
                    await MainActor.run {
                        working = false
                        message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                    }
                }
            }
        }
    }
}
