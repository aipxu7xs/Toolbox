import SwiftUI
import UIKit
import UniformTypeIdentifiers

// ============================================================
// 首页（改版稿）
// 顶栏 → 转码进度 → 链接横幅 → 组件卡 → 工坊胶囊 → 常用工具 → 浮动搜索条
// ============================================================

struct HomeView: View {
    @EnvironmentObject private var state: UserState
    @EnvironmentObject private var converter: ConversionStore
    @EnvironmentObject private var timer: TimerStore

    @State private var query = ""
    @State private var showAll = false
    @State private var showSettings = false
    @State private var clipboardLink = false

    private var runningJob: ConversionJob? {
        converter.jobs.first { $0.state == .running }
    }

    var body: some View {
        ZStack(alignment: .bottom) {
            AppBackground()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    header
                    if let job = runningJob {
                        transcodePill(job)
                    }
                    if clipboardLink && query.isEmpty {
                        linkBanner
                    }
                    if query.isEmpty {
                        widgetRow
                        workshopSection
                        quickTools
                    } else {
                        searchResults
                    }
                }
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, 4)
                .padding(.bottom, 110)
            }
            .scrollDismissesKeyboard(.interactively)

            dock
        }
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showAll) { AllToolsSheet() }
        .sheet(isPresented: $showSettings) { SettingsView() }
        .task {
            clipboardLink = await ClipboardProbe.hasLink()
        }
    }

    // MARK: 顶栏

    private var header: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text("百宝箱")
                    .font(.system(size: 34, weight: .bold))
                    .foregroundStyle(Theme.textPrimary)
                Text("本地工具箱")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
            }
            Spacer()
            Button {
                showSettings = true
            } label: {
                Image(systemName: "circle.hexagongrid")
                    .font(.system(size: 17, weight: .medium))
                    .foregroundStyle(Theme.textPrimary)
                    .frame(width: 44, height: 44)
                    .background(Theme.surface1)
                    .overlay(Circle().stroke(Theme.cardStroke, lineWidth: 1))
                    .clipShape(Circle())
            }
            .buttonStyle(.plain)
        }
        .padding(.top, 6)
    }

    // MARK: 转码进度

    private func transcodePill(_ job: ConversionJob) -> some View {
        NavigationLink(value: job.id) {
            HStack(spacing: 10) {
                ZStack {
                    Circle()
                        .stroke(Theme.accent.opacity(0.22), lineWidth: 2.5)
                    Circle()
                        .trim(from: 0, to: max(0.06, job.progress))
                        .stroke(Theme.accent, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 18, height: 18)

                Text(job.mode == .remux ? "换壳转码" : "重编转码")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                Text("· \(Int(job.progress * 100))%")
                    .font(.footnote)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.textPrimary)
                    .monospacedDigit()
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Theme.surface1)
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 链接横幅

    private var linkBanner: some View {
        Group {
            if let linkTool = ToolRegistry.tool("link-download") {
                NavigationLink(value: linkTool) {
                    bannerLabel
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var bannerLabel: some View {
        HStack(spacing: 10) {
            Image(systemName: "link")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Theme.textPrimary)
            Text("检测到链接 · 一键无水印解析")
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 6)
            Image(systemName: "arrow.right")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(Theme.surface1)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
    }

    // MARK: 组件区

    private var widgetRow: some View {
        HStack(alignment: .top, spacing: Theme.cardGap) {
            mediaWidget
            VStack(spacing: Theme.cardGap) {
                filesWidget
                timerWidget
            }
            .frame(width: 150)
        }
    }

    private var mediaWidget: some View {
        NavigationLink(value: Workshop.media) {
            Card(padding: 16) {
                VStack(alignment: .leading, spacing: 0) {
                    Text("视频与媒体引擎")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.textPrimary)

                    Spacer(minLength: 12)

                    LensOrb()
                        .frame(width: 96, height: 96)
                        .frame(maxWidth: .infinity)

                    Spacer(minLength: 12)

                    Text("换壳 · 重编 · GIF · 实况 · 铃声")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
                .frame(maxWidth: .infinity, minHeight: 190, alignment: .topLeading)
            }
        }
        .buttonStyle(.plain)
    }

    private var filesWidget: some View {
        NavigationLink(value: Workshop.files) {
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("文件与图片")
                        .font(.subheadline)
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Text("解压 ZIP · PDF · 压缩 · 转 JPG")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private var timerWidget: some View {
        Button {
            if timer.running { timer.pause() } else { timer.start() }
        } label: {
            Card(padding: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 4) {
                        Text(pinnedTitle)
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 0)
                        Image(systemName: timer.isBreak ? "cup.and.saucer.fill" : "timer")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.accent)
                    }
                    HStack(alignment: .center, spacing: 4) {
                        Text(timer.display)
                            .font(.system(size: 25, weight: .bold, design: .rounded))
                            .foregroundStyle(Theme.textPrimary)
                            .monospacedDigit()
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: timer.running ? "pause.fill" : "play.fill")
                            .font(.system(size: 11, weight: .bold))
                            .foregroundStyle(Theme.onAccent)
                            .frame(width: 27, height: 27)
                            .background(Theme.accent)
                            .clipShape(Circle())
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .buttonStyle(.plain)
    }

    private var pinnedTitle: String {
        guard let tool = state.pinnedTool, tool.id != "pomodoro" else { return "钉选 · 番茄钟" }
        return "钉选 · \(tool.name)"
    }

    // MARK: 工坊

    private var workshopSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("工坊与工具")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)

            FlowLayout(spacing: 8, rowSpacing: 8) {
                ForEach(Workshop.chips) { w in
                    NavigationLink(value: w) {
                        HStack(spacing: 5) {
                            Text(w.title)
                                .font(.footnote)
                                .foregroundStyle(Theme.textPrimary)
                            Text(w.sub)
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Theme.surface1)
                        .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var quickTools: some View {
        FlowLayout(spacing: 8, rowSpacing: 8) {
            ForEach(quickList) { tool in
                NavigationLink(value: tool) {
                    Text(tool.name)
                        .font(.footnote)
                        .foregroundStyle(Theme.textPrimary)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        .background(Theme.surface1)
                        .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
    }

    private var quickList: [Tool] {
        if !state.recentTools.isEmpty { return Array(state.recentTools.prefix(4)) }
        return ["base64", "text-count", "rnd-coin", "timestamp"].compactMap { ToolRegistry.tool($0) }
    }

    // MARK: 搜索结果

    private var searchResults: some View {
        let results = ToolRegistry.search(query)
        return VStack(alignment: .leading, spacing: 10) {
            SectionLabel(text: results.isEmpty ? "没找到" : "结果", trailing: "\(results.count)")
            if results.isEmpty {
                Card {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("换成别的叫法试试")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Text("支持拼音首字母：抛硬币打 pyb、Base64 打 b64。")
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }
            } else {
                VStack(spacing: 8) {
                    ForEach(results) { tool in
                        NavigationLink(value: tool) {
                            resultRow(tool)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
        }
    }

    private func resultRow(_ tool: Tool) -> some View {
        Card(padding: 12) {
            HStack(spacing: 11) {
                ToolIcon(symbol: tool.icon, tint: tool.tint, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tool.name)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    Text(tool.category.title)
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }

    // MARK: 底部浮动条

    private var dock: some View {
        HStack(spacing: 10) {
            HStack(spacing: 9) {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(Theme.textTertiary)
                TextField("搜拼音如 b64、或算 100km", text: $query)
                    .font(.footnote)
                    .foregroundStyle(Theme.textPrimary)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                if !query.isEmpty {
                    Button {
                        query = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(Theme.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 16)
            .frame(height: 52)
            .background(.ultraThinMaterial)
            .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
            .clipShape(Capsule())

            Button {
                showAll = true
            } label: {
                ZStack {
                    Circle()
                        .fill(Theme.accent.opacity(0.14))
                        .overlay(Circle().stroke(Theme.accent.opacity(0.35), lineWidth: 1))
                    Image(systemName: "plus")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                }
                .frame(width: 54, height: 54)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, Theme.pageMargin)
        .padding(.bottom, 6)
    }
}

// ============================================================
// 镜头球：视频引擎那张大卡的图形
// ============================================================

private struct LensOrb: View {
    var body: some View {
        ZStack {
            Circle()
                .fill(
                    RadialGradient(colors: [Color.white.opacity(0.96),
                                            Color(white: 0.74),
                                            Color(white: 0.44)],
                                   center: UnitPoint(x: 0.36, y: 0.30),
                                   startRadius: 2, endRadius: 62)
                )
                .shadow(color: Color.black.opacity(0.22), radius: 10, y: 6)

            Circle()
                .stroke(Color.black.opacity(0.16), lineWidth: 1)
                .padding(9)

            Circle()
                .fill(
                    RadialGradient(colors: [Color(white: 0.64),
                                            Color(white: 0.30),
                                            Color(white: 0.10)],
                                   center: UnitPoint(x: 0.42, y: 0.38),
                                   startRadius: 1, endRadius: 44)
                )
                .padding(15)

            Ellipse()
                .fill(Color.white.opacity(0.6))
                .frame(width: 18, height: 10)
                .offset(x: -13, y: -16)
                .blur(radius: 1.6)
        }
    }
}

// ============================================================
// 搜索框（工坊页、全部工具页复用）
// ============================================================

struct SearchField: View {
    @Binding var text: String
    @FocusState private var focused: Bool

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            TextField("搜工具：pdf、硬币、汇率…", text: $text)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .focused($focused)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundStyle(Theme.textTertiary)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 14)
        .frame(height: 46)
        .background(Theme.surface1)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(focused ? Theme.accent.opacity(0.6) : Theme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// ============================================================
// 剪贴板探测：只问有没有链接，不读内容（避免弹粘贴提示）
// ============================================================

enum ClipboardProbe {
    static func hasLink() async -> Bool {
        await withCheckedContinuation { (cont: CheckedContinuation<Bool, Never>) in
            UIPasteboard.general.detectPatterns(for: [.probableWebURL]) { result in
                if case .success(let found) = result {
                    cont.resume(returning: found.contains(.probableWebURL))
                } else {
                    cont.resume(returning: false)
                }
            }
        }
    }
}
