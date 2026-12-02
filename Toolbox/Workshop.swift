import SwiftUI

// ============================================================
// 工坊：把 8 个分类收成 6 个入口
// 改版稿里首页只露「工坊」，具体工具进工坊后用一行胶囊切换
// ============================================================

enum Workshop: String, CaseIterable, Identifiable, Hashable {
    case media
    case files
    case convert
    case text
    case dev
    case random
    case timeDevice

    var id: String { rawValue }

    var title: String {
        switch self {
        case .media:      return "视频与媒体引擎"
        case .files:      return "文件与图片"
        case .convert:    return "全能换算"
        case .text:       return "文本工坊"
        case .dev:        return "开发套件"
        case .random:     return "随机实验室"
        case .timeDevice: return "时间与设备"
        }
    }

    /// 胶囊上的「8而1」后缀
    var sub: String {
        switch self {
        case .convert:    return "8合1"
        case .text:       return "· 8"
        case .dev:        return "· 8"
        case .random:     return "· 6"
        case .timeDevice: return "· 6"
        default:          return ""
        }
    }

    var symbol: String {
        switch self {
        case .media:      return "film.stack"
        case .files:      return "folder"
        case .convert:    return "arrow.left.arrow.right"
        case .text:       return "text.alignleft"
        case .dev:        return "chevron.left.forwardslash.chevron.right"
        case .random:     return "dice"
        case .timeDevice: return "clock"
        }
    }

    var tools: [Tool] {
        switch self {
        case .media:
            return ToolRegistry.tools(in: .media).filter { $0.id != "unzip" && $0.id != "pdf-make" && $0.id != "image-jpeg" }
        case .files:
            return ToolRegistry.tools(in: .image)
                + ToolRegistry.all.filter { ["unzip", "pdf-make", "image-jpeg"].contains($0.id) }
        case .convert:    return ToolRegistry.tools(in: .convert)
        case .text:       return ToolRegistry.tools(in: .text)
        case .dev:        return ToolRegistry.tools(in: .dev)
        case .random:     return ToolRegistry.tools(in: .random)
        case .timeDevice: return ToolRegistry.tools(in: .time) + ToolRegistry.tools(in: .device)
        }
    }

    /// 首页只露这五个胶囊（视频/文件是上面的大卡）
    static var chips: [Workshop] { [.convert, .text, .dev, .random, .timeDevice] }
}

// ============================================================
// 工坊页：胶囊切换 + 工具卡片列表
// ============================================================

struct WorkshopView: View {
    let workshop: Workshop

    var body: some View {
        switch workshop {
        case .text:  TextWorkshopView()
        case .files: FilesWorkshopView()
        case .media: MediaWorkshopView()
        default:     genericList
        }
    }

    private var genericList: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    chipRow
                    VStack(spacing: 10) {
                        ForEach(workshop.tools) { tool in
                            NavigationLink(value: tool) {
                                toolCard(tool)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, 6)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle(workshop.title)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var chipRow: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Workshop.allCases) { w in
                    NavigationLink(value: w) {
                        Text(w.title)
                            .font(.footnote)
                            .fontWeight(w == workshop ? .semibold : .regular)
                            .foregroundStyle(w == workshop ? Theme.onAccent : Theme.textSecondary)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 9)
                            .background(w == workshop ? Theme.accent : Theme.surface1)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private func toolCard(_ tool: Tool) -> some View {
        Card(padding: 14) {
            HStack(spacing: 12) {
                ToolIcon(symbol: tool.icon, tint: tool.tint, size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(tool.name)
                        .font(.subheadline)
                        .fontWeight(.medium)
                        .foregroundStyle(Theme.textPrimary)
                    Text(tool.summary)
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 6)
                Image(systemName: "chevron.right")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

// ============================================================
// 全部工具（加号进这里）
// ============================================================

struct AllToolsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [Tool] {
        query.isEmpty ? ToolRegistry.all : ToolRegistry.search(query)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        SearchField(text: $query)

                        ForEach(Workshop.allCases) { w in
                            let tools = w.tools.filter { results.contains($0) }
                            if !tools.isEmpty {
                                VStack(alignment: .leading, spacing: 8) {
                                    SectionLabel(text: w.title, trailing: "\(tools.count)")
                                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 2),
                                              spacing: 10) {
                                        ForEach(tools) { tool in
                                            NavigationLink(value: tool) {
                                                miniTile(tool)
                                            }
                                            .buttonStyle(.plain)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding(.horizontal, Theme.pageMargin)
                    .padding(.top, 6)
                    .padding(.bottom, 40)
                }
            }
            .navigationHighlight()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
            .navigationDestination(for: Tool.self) { ToolDetailView(tool: $0) }
            .navigationDestination(for: UUID.self) { VideoJobDetailView(jobID: $0) }
        }
    }

    private func miniTile(_ tool: Tool) -> some View {
        Card(padding: 12) {
            HStack(spacing: 9) {
                ToolIcon(symbol: tool.icon, tint: tool.tint, size: 34)
                Text(tool.name)
                    .font(.footnote)
                    .foregroundStyle(Theme.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
            }
        }
    }
}

extension View {
    /// 透明导航栏，让渐变背景透上来
    func navigationHighlight() -> some View {
        self.toolbarBackground(.hidden, for: .navigationBar)
    }
}
