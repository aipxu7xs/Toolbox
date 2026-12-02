import SwiftUI

// ============================================================
// 工具详情：一屏只讲一件事
// 顶部只放标题和一句说明；参数收进底部抽屉；说明默认折叠
// ============================================================

struct ToolDetailView: View {
    let tool: Tool
    @EnvironmentObject private var state: UserState
    @State private var showParams = false
    @State private var showNotes = false

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    ToolBody(tool: tool)
                    notesBlock
                }
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, 6)
                .padding(.bottom, 120)
            }
        }
        .navigationTitle(tool.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        state.toggleFavorite(tool.id)
                    } label: {
                        Label(state.isFavorite(tool.id) ? "取消收藏" : "加入收藏",
                              systemImage: state.isFavorite(tool.id) ? "star.slash" : "star")
                    }
                    Button {
                        state.pin(tool.id)
                    } label: {
                        Label("钉到底部栏", systemImage: "pin")
                    }
                } label: {
                    Image(systemName: state.isFavorite(tool.id) ? "star.fill" : "star")
                        .foregroundStyle(state.isFavorite(tool.id) ? Theme.accent : Theme.textSecondary)
                }
            }
        }
        .onAppear {
            state.noteUse(tool.id)
        }
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ToolIcon(symbol: tool.icon, tint: tool.tint, size: 46)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tool.name)
                        .font(.title3).fontWeight(.semibold)
                        .foregroundStyle(Theme.textPrimary)
                    Text(tool.category.title)
                        .font(.caption)
                        .foregroundStyle(Theme.textTertiary)
                }
                Spacer()
            }
            Text(tool.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var notesBlock: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.easeInOut(duration: 0.18)) { showNotes.toggle() }
            } label: {
                HStack {
                    Text("说明")
                        .font(.footnote).fontWeight(.medium)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Image(systemName: showNotes ? "chevron.up" : "chevron.down")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 14)
                .frame(height: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if showNotes {
                Text("这个工具全程在本机跑，不上传任何数据。处理结果只留在沙盒里，你可以随时分享或在「我的」里清掉。")
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 14)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
    }
}

// ============================================================
// 工具本体分发
// ============================================================

struct ToolBody: View {
    let tool: Tool

    var body: some View {
        switch tool.id {
        // ---------- 文本 ----------
        case "text-count":      CountTool()
        case "text-case":       CaseTool()
        case "text-dedupe":     LineCleanTool(mode: .dedupe)
        case "text-sort":       LineCleanTool(mode: .sort)
        case "text-reverse":    LineCleanTool(mode: .reverse)
        case "text-lineno":     LineCleanTool(mode: .lineNo)
        case "text-trim":       LineCleanTool(mode: .trim)
        case "regex-replace":   RegexTool()

        // ---------- 开发 ----------
        case "base64":          CodecTool(mode: .base64)
        case "url-codec":       CodecTool(mode: .url)
        case "html-escape":     CodecTool(mode: .html)
        case "hash":            HashTool()
        case "uuid":            UUIDTool()
        case "json-format":     JSONTool()
        case "base-convert":    BaseConvertTool()
        case "timestamp":       TimestampTool()

        // ---------- 换算 ----------
        case "conv-length":      UnitTool(kind: .length)
        case "conv-weight":      UnitTool(kind: .weight)
        case "conv-area":        UnitTool(kind: .area)
        case "conv-volume":      UnitTool(kind: .volume)
        case "conv-speed":       UnitTool(kind: .speed)
        case "conv-temperature": UnitTool(kind: .temperature)
        case "conv-storage":     UnitTool(kind: .storage)
        case "conv-time":        UnitTool(kind: .time)

        // ---------- 随机 ----------
        case "rnd-number":   RandomNumberTool()
        case "rnd-password": PasswordTool()
        case "rnd-coin":     CoinTool()
        case "rnd-dice":     DiceTool()
        case "rnd-pick":     PickTool()
        case "rnd-color":    RandomColorTool()

        // ---------- 时间 ----------
        case "date-diff":  DateDiffTool()
        case "countdown":  CountdownTool()
        case "pomodoro":   PomodoroTool()
        case "worldclock": WorldClockTool()

        // ---------- 设备 ----------
        case "device-info": DeviceInfoTool()
        case "screen-info": ScreenInfoTool()

        // ---------- 图片 ----------
        case "color-picker":  ColorPickerTool()
        case "qr-generate":   QRGenerateTool()

        // ---------- 媒体（要引擎的） ----------
        default: MediaToolBody(tool: tool)
        }
    }
}

// ============================================================
// 通用零件
// ============================================================

/// 多行输入框
struct ToolEditor: View {
    let title: String
    @Binding var text: String
    var minHeight: CGFloat = 150
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.footnote).fontWeight(.medium)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                if !text.isEmpty {
                    Text("\(text.count) 字")
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                        .monospacedDigit()
                }
            }
            ZStack(alignment: .topLeading) {
                if text.isEmpty && !placeholder.isEmpty {
                    Text(placeholder)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textTertiary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                }
                TextEditor(text: $text)
                    .font(.system(.subheadline, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 6)
                    .frame(minHeight: minHeight)
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
        }
    }
}

/// 只读结果块
struct ResultBlock: View {
    let title: String
    let text: String
    var mono: Bool = true

    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(title)
                    .font(.footnote).fontWeight(.medium)
                    .foregroundStyle(Theme.textSecondary)
                Spacer()
                Button {
                    UIPasteboard.general.string = text
                    copied = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { copied = false }
                } label: {
                    Label(copied ? "已复制" : "复制", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.caption2)
                        .foregroundStyle(Theme.accent)
                }
                .buttonStyle(.plain)
            }
            Text(text.isEmpty ? "—" : text)
                .font(mono ? .system(.subheadline, design: .monospaced) : .subheadline)
                .foregroundStyle(Theme.textPrimary)
                .textSelection(.enabled)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

/// 一行「标签 + 值」
struct DetailRow: View {
    let label: String
    let value: String

    var body: some View {
        HStack {
            Text(label)
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
            Spacer()
            Text(value)
                .font(.footnote)
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
        .padding(.horizontal, 14)
        .frame(minHeight: 44)
    }
}
