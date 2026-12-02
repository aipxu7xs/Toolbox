import SwiftUI
import PhotosUI
import UniformTypeIdentifiers

// ============================================================
// 视频转码：秒转那套完整流程，并进百宝箱
// 选片 → 导入中 → 识别 → 开始之前（换壳 / 重编）→ 转换中 → 完成 / 失败
// 排版照设计稿：浏览用清单，详情一屏一件事
// ============================================================

struct VideoConvertToolView: View {
    @EnvironmentObject private var converter: ConversionStore
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var showImporter = false
    @State private var staging = false

    private var activeJobs: [ConversionJob] {
        converter.jobs.filter {
            $0.state == .importing || $0.state == .pending || $0.state == .running
        }
    }
    private var doneJobs: [ConversionJob] {
        converter.jobs.filter { $0.state == .done }
    }
    private var stoppedJobs: [ConversionJob] {
        converter.jobs.filter { $0.state == .failed || $0.state == .cancelled }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            pickCard

            if converter.jobs.isEmpty {
                emptyCard
            } else {
                if !activeJobs.isEmpty {
                    jobSection(title: "进行中", jobs: activeJobs)
                }
                if !doneJobs.isEmpty {
                    jobSection(title: "已完成", jobs: doneJobs)
                }
                if !stoppedJobs.isEmpty {
                    jobSection(title: "没转成", jobs: stoppedJobs)
                }
            }
        }
        .fileImporter(isPresented: $showImporter,
                      allowedContentTypes: [.movie, .video, .mpeg4Movie, .quickTimeMovie],
                      allowsMultipleSelection: true,
                      onCompletion: handleFiles)
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            let batch = newItems
            pickerItems = []
            Task { await stage(batch) }
        }
    }

    // MARK: 选片

    private var pickCard: some View {
        VStack(spacing: 10) {
            PhotosPicker(selection: $pickerItems, maxSelectionCount: 10, matching: .videos) {
                HStack(spacing: 10) {
                    Image(systemName: "bolt.fill")
                    Text("从相册选视频").fontWeight(.semibold)
                    Spacer()
                    Image(systemName: "arrow.right")
                }
                .font(.subheadline)
                .foregroundStyle(Theme.onAccent)
                .padding(.horizontal, 14)
                .padding(.vertical, 14)
                .frame(maxWidth: .infinity)
                .background(Theme.accent)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }

            Button {
                showImporter = true
            } label: {
                HStack(spacing: 10) {
                    Image(systemName: "folder")
                    Text("从「文件」选").fontWeight(.medium)
                    Spacer()
                }
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
                .padding(.horizontal, 14)
                .padding(.vertical, 13)
                .frame(maxWidth: .infinity)
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            .buttonStyle(.plain)

            if staging {
                HStack(spacing: 8) {
                    ProgressView().tint(Theme.accent)
                    Text("正在读文件…").font(.caption).foregroundStyle(Theme.textSecondary)
                    Spacer()
                }
            }
        }
    }

    private var emptyCard: some View {
        SolidCard(level: 1) {
            VStack(alignment: .leading, spacing: 6) {
                Text("还没选片")
                    .font(.subheadline).fontWeight(.medium)
                    .foregroundStyle(Theme.textPrimary)
                Text("MOV、MKV、AVI、FLV、TS、WEBM 都能换成 MP4。选完先识别格式，再让你决定怎么转。")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func jobSection(title: String, jobs: [ConversionJob]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            GroupHeader(title: title, trailing: "\(jobs.count)")
            VStack(spacing: 0) {
                ForEach(Array(jobs.enumerated()), id: \.element.id) { index, job in
                    NavigationLink(value: job.id) {
                        JobRow(job: job)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        if job.state == .done, let url = converter.shareURL(job: job) {
                            ShareLink(item: url) {
                                Label("分享", systemImage: "square.and.arrow.up")
                            }
                        }
                        if job.state == .running {
                            Button(role: .destructive) {
                                converter.cancel(job: job)
                            } label: {
                                Label("取消转换", systemImage: "stop.circle")
                            }
                        }
                        Button(role: .destructive) {
                            converter.remove(job: job)
                        } label: {
                            Label("删掉", systemImage: "trash")
                        }
                    }
                    if index != jobs.count - 1 {
                        Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 52)
                    }
                }
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        }
    }

    // MARK: 导入

    private func stage(_ items: [PhotosPickerItem]) async {
        await MainActor.run { staging = true }
        for item in items {
            let jobID = await MainActor.run { converter.addImportingJob() }
            do {
                guard let picked = try await item.loadTransferable(type: PickedVideo.self) else {
                    throw ConversionError.unreadableFile
                }
                await MainActor.run { converter.completeImport(jobID: jobID, url: picked.url) }
            } catch {
                let msg = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run { converter.failImport(jobID: jobID, message: "导入失败：\(msg)") }
            }
        }
        await MainActor.run { staging = false }
    }

    private func handleFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result, !urls.isEmpty else { return }
        staging = true
        Task {
            for url in urls {
                let scoped = url.startAccessingSecurityScopedResource()
                let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
                let dst = FileManager.default.temporaryDirectory
                    .appendingPathComponent("in-\(UUID().uuidString.prefix(8)).\(ext)")
                do {
                    try FileManager.default.copyItem(at: url, to: dst)
                } catch {
                    if scoped { url.stopAccessingSecurityScopedResource() }
                    continue
                }
                if scoped { url.stopAccessingSecurityScopedResource() }
                let jobID = await MainActor.run { converter.addImportingJob() }
                await MainActor.run { converter.completeImport(jobID: jobID, url: dst) }
            }
            await MainActor.run { staging = false }
        }
    }
}

// ============================================================
// 任务行：文件名 + 状态，行高 52
// ============================================================

struct JobRow: View {
    let job: ConversionJob

    private var subtitle: String {
        if let msg = job.errorMessage, !msg.isEmpty { return msg }
        if let info = job.mediaInfo {
            return "\(job.state.label) · \(info.resolutionText) · \(info.durationText)"
        }
        return job.state.label
    }

    private var iconName: String {
        switch job.state {
        case .importing: return "arrow.down.circle"
        case .pending:   return "clock"
        case .running:   return "arrow.triangle.2.circlepath"
        case .done:      return "checkmark.circle.fill"
        case .failed:    return "exclamationmark.triangle.fill"
        case .cancelled: return "stop.circle"
        }
    }

    private var iconColor: Color {
        switch job.state {
        case .done: return Theme.accent
        case .failed: return Color.orange
        case .running: return Theme.accent
        default: return Theme.textTertiary
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: iconName)
                .font(.system(size: 17, weight: .medium))
                .foregroundStyle(iconColor)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 3) {
                Text(job.fileName)
                    .font(.subheadline)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 8)

            if job.state == .running {
                Text("\(Int(job.progress * 100))%")
                    .font(.footnote)
                    .foregroundStyle(Theme.accent)
                    .monospacedDigit()
            } else if job.state == .done {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
            } else {
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
            }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: Theme.rowHeight)
        .contentShape(Rectangle())
    }
}

// ============================================================
// 任务详情：一屏一件事
// ============================================================

struct VideoJobDetailView: View {
    let jobID: UUID
    @EnvironmentObject private var converter: ConversionStore
    @Environment(\.dismiss) private var dismiss

    private var job: ConversionJob? {
        converter.jobs.first { $0.id == jobID }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if let job = job {
                    header(job)
                    content(job)
                } else {
                    Text("这个任务已经删了")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 6)
            .padding(.bottom, 120)
        }
        .background(Theme.page)
        .navigationTitle(job?.fileName ?? "任务")
        .navigationBarTitleDisplayMode(.inline)
    }

    // MARK: 抬头

    private func header(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(job.state.label)
                .font(.caption2)
                .fontWeight(.semibold)
                .foregroundStyle(job.state == .failed ? Color.orange : Theme.accent)
            Text(job.fileName)
                .font(.title3)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(3)
            if let info = job.mediaInfo {
                Text("\(info.resolutionText) · \(info.durationText) · \(info.sizeText)")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
        }
    }

    // MARK: 分支

    @ViewBuilder
    private func content(_ job: ConversionJob) -> some View {
        switch job.state {
        case .importing:
            statusCard(icon: "arrow.down.circle",
                       title: "正在读文件",
                       detail: "从相册里把视频拷进沙盒，大文件会慢一点。")

        case .pending:
            if job.mediaInfo != nil {
                decideView(job)
            } else if job.sourceURL != nil {
                statusCard(icon: "waveform.path.ecg",
                           title: "正在识别格式",
                           detail: "在本地读容器和编码信息，不用联网。")
            } else {
                statusCard(icon: "exclamationmark.triangle",
                           title: "文件没就位",
                           detail: "退回上一页重新选一次。")
            }

        case .running:
            runningView(job)

        case .done:
            doneView(job)

        case .failed:
            failedView(job)

        case .cancelled:
            cancelledView(job)
        }
    }

    // MARK: 开始之前

    private func decideView(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            GroupHeader(title: "开始之前")
            VStack(spacing: 10) {
                modeOption(job, mode: .remux,
                           title: "换壳 · 几秒就好",
                           detail: "只换容器不重压，画质一点不变。绝大多数情况选这个。")
                modeOption(job, mode: .fullReencode,
                           title: "重编 · 要等一会儿",
                           detail: "逐帧重新压缩，兼容性最好，画质会略降一点。")
            }

            if let info = job.mediaInfo {
                GroupHeader(title: "这个文件")
                SolidCard(level: 1) {
                    VStack(spacing: 0) {
                        DetailRow(label: "容器", value: info.formatName.isEmpty ? "未知" : info.formatName)
                        Divider().overlay(Theme.hairline)
                        DetailRow(label: "画面", value: info.resolutionText)
                        Divider().overlay(Theme.hairline)
                        DetailRow(label: "声音", value: info.audioStreams.first?.displayName ?? "没有音轨")
                        if !info.subtitleStreams.isEmpty {
                            Divider().overlay(Theme.hairline)
                            DetailRow(label: "字幕", value: "\(info.subtitleStreams.count) 条 · 不保留")
                        }
                    }
                }
            }

            PrimaryButton(title: "开始转换") {
                converter.start(job: job)
            }

            Button {
                converter.remove(job: job)
                dismiss()
            } label: {
                Text("不要这个文件")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    private func modeOption(_ job: ConversionJob, mode: ConversionMode,
                            title: String, detail: String) -> some View {
        let on = job.mode == mode
        return Button {
            converter.setMode(job: job, mode: mode)
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: on ? "largecircle.fill.circle" : "circle")
                    .font(.system(size: 18))
                    .foregroundStyle(on ? Theme.accent : Theme.textTertiary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline)
                        .fontWeight(on ? .semibold : .regular)
                        .foregroundStyle(Theme.textPrimary)
                    Text(detail)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface1)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                    .stroke(on ? Theme.accent.opacity(0.6) : Color.clear, lineWidth: 1.5)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: 转换中

    private func runningView(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SolidCard(level: 1) {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(job.mode == .remux ? "正在换壳" : "正在逐帧重编")
                            .font(.subheadline).fontWeight(.medium)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        Text("\(Int(job.progress * 100))%")
                            .font(.subheadline)
                            .foregroundStyle(Theme.accent)
                            .monospacedDigit()
                    }
                    ProgressView(value: job.progress).tint(Theme.accent)
                    Text("可以退出这个页面，转换会继续。")
                        .font(.caption2).foregroundStyle(Theme.textTertiary)
                }
            }
            Button {
                converter.cancel(job: job)
            } label: {
                Text("取消转换")
                    .font(.subheadline)
                    .foregroundStyle(Color.orange)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 13)
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 完成

    private func doneView(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SolidCard(level: 1) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 10) {
                        Image(systemName: "checkmark.circle.fill")
                            .font(.system(size: 22))
                            .foregroundStyle(Theme.accent)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("转好了")
                                .font(.subheadline).fontWeight(.medium)
                                .foregroundStyle(Theme.textPrimary)
                            if let out = job.outputURL {
                                Text(out.lastPathComponent)
                                    .font(.caption2).foregroundStyle(Theme.textSecondary)
                                    .lineLimit(1)
                            }
                        }
                        Spacer()
                    }
                }
            }

            if let url = job.outputURL {
                HStack(spacing: 10) {
                    Button {
                        Task { try? await converter.saveToPhotos(job: job) }
                    } label: {
                        Text("存到相册")
                            .font(.subheadline).fontWeight(.medium)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(Theme.accent).foregroundStyle(Theme.onAccent)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
                    }
                    .buttonStyle(.plain)

                    ShareLink(item: url) {
                        Text("分享")
                            .font(.subheadline).fontWeight(.medium)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(Theme.surface1).foregroundStyle(Theme.textPrimary)
                            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
                    }
                }
            }

            Button {
                converter.remove(job: job)
                dismiss()
            } label: {
                Text("删掉这个任务")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 失败

    private func failedView(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            SolidCard(level: 1) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("没转成")
                        .font(.subheadline).fontWeight(.medium)
                        .foregroundStyle(Theme.textPrimary)
                    Text(job.errorMessage ?? "未知错误")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if job.sourceURL != nil {
                PrimaryButton(title: "重新识别") {
                    converter.reprobe(job: job)
                }
            }

            Button {
                converter.remove(job: job)
                dismiss()
            } label: {
                Text("删掉这个任务")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: 已取消

    private func cancelledView(_ job: ConversionJob) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            statusCard(icon: "stop.circle",
                       title: "已取消",
                       detail: "源文件还在，想转可以重新来一次。")
            if job.sourceURL != nil {
                PrimaryButton(title: "重来一次") {
                    converter.start(job: job)
                }
            }
        }
    }

    private func statusCard(icon: String, title: String, detail: String) -> some View {
        SolidCard(level: 1) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 18))
                    .foregroundStyle(Theme.textTertiary)
                VStack(alignment: .leading, spacing: 4) {
                    Text(title)
                        .font(.subheadline).fontWeight(.medium)
                        .foregroundStyle(Theme.textPrimary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }
}
