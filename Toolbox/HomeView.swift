import SwiftUI

// ============================================================
// 首页：搜索是第一元素（Raycast），最近使用一行（Linear 的钉住逻辑），
// 分类胶囊 + 四列宫格，一屏尽量看全，不再靠长清单硬滚
// ============================================================

struct HomeView: View {
    @EnvironmentObject private var state: UserState
    @State private var query = ""
    @State private var selectedCategory: ToolCategory?
    @FocusState private var searchFocused: Bool

    private let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                greeting
                SearchField(text: $query, focused: $searchFocused)

                if query.isEmpty {
                    categoryChips
                    if selectedCategory == nil {
                        recentSection
                    }
                    toolsGrid
                } else {
                    resultsSection
                }
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: 抬头

    private var greeting: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(timeGreeting())
                .font(.title2)
                .fontWeight(.bold)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 6)
            Text("\(ToolRegistry.count) 个")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .monospacedDigit()
        }
        .padding(.top, 4)
    }

    // MARK: 分类胶囊

    private var categoryChips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                chip(nil, title: "全部", count: ToolRegistry.count)
                ForEach(ToolCategory.allCases) { cat in
                    chip(cat, title: cat.title, count: ToolRegistry.tools(in: cat).count)
                }
            }
            .padding(.vertical, 2)
        }
        .scrollClipDisabled()
    }

    private func chip(_ cat: ToolCategory?, title: String, count: Int) -> some View {
        let on = selectedCategory == cat
        return Button {
            withAnimation(.easeOut(duration: 0.16)) { selectedCategory = cat }
        } label: {
            HStack(spacing: 5) {
                Text(title)
                    .font(.footnote)
                    .fontWeight(on ? .semibold : .regular)
                Text("\(count)")
                    .font(.caption2)
                    .foregroundStyle(on ? Color.white.opacity(0.7) : Theme.textTertiary)
                    .monospacedDigit()
            }
            .foregroundStyle(on ? Color.white : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(on ? Theme.accent : Theme.surface1)
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 宫格

    private var toolsGrid: some View {
        let tools = selectedCategory.map { ToolRegistry.tools(in: $0) } ?? ToolRegistry.all
        return VStack(alignment: .leading, spacing: 10) {
            GroupHeader(title: selectedCategory?.title ?? "全部工具", trailing: "\(tools.count)")
            LazyVGrid(columns: gridColumns, spacing: 10) {
                ForEach(tools) { tool in
                    NavigationLink(value: tool) {
                        ToolTile(tool: tool)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button {
                            state.pin(tool.id)
                        } label: {
                            Label("钉到底部栏", systemImage: "pin")
                        }
                        Button {
                            state.toggleFavorite(tool.id)
                        } label: {
                            Label(state.isFavorite(tool.id) ? "取消收藏" : "加入收藏",
                                  systemImage: state.isFavorite(tool.id) ? "star.slash" : "star")
                        }
                    }
                }
            }
        }
    }

    // MARK: 最近使用

    @ViewBuilder
    private var recentSection: some View {
        if !state.recentTools.isEmpty {
            VStack(alignment: .leading, spacing: 12) {
                GroupHeader(title: "最近使用", trailing: "长按可钉到底部栏")
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(state.recentTools) { tool in
                            NavigationLink(value: tool) {
                                VStack(spacing: 8) {
                                    ToolIcon(symbol: tool.icon, tint: tool.tint, size: 48)
                                    Text(tool.name)
                                        .font(.caption2)
                                        .foregroundStyle(Theme.textSecondary)
                                        .lineLimit(1)
                                }
                                .frame(width: 74)
                            }
                            .buttonStyle(.plain)
                            .contextMenu {
                                Button {
                                    state.pin(tool.id)
                                } label: {
                                    Label("钉到底部栏", systemImage: "pin")
                                }
                                Button {
                                    state.toggleFavorite(tool.id)
                                } label: {
                                    Label(state.isFavorite(tool.id) ? "取消收藏" : "加入收藏",
                                          systemImage: state.isFavorite(tool.id) ? "star.slash" : "star")
                                }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                }
                .scrollClipDisabled()
            }
        }
    }

    // MARK: 搜索结果

    private var resultsSection: some View {
        let results = ToolRegistry.search(query)
        return VStack(alignment: .leading, spacing: 10) {
            GroupHeader(title: results.isEmpty ? "没找到" : "结果", trailing: "\(results.count)")
            if results.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("换成别的叫法试试")
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    Text("支持拼音首字母：抛硬币打 pyb、Base64 打 b64 都能命中。")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(results.enumerated()), id: \.element.id) { index, tool in
                        NavigationLink(value: tool) {
                            ToolRow(tool: tool, showsCategory: true, highlighted: index == 0)
                        }
                        .buttonStyle(.plain)
                        if index != results.count - 1 {
                            Rectangle()
                                .fill(Theme.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, 46)
                        }
                    }
                }
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
                .onSubmit {
                    if let first = results.first {
                        state.noteUse(first.id)
                    }
                }
            }
        }
    }

    private func timeGreeting() -> String {
        let h = Calendar.current.component(.hour, from: Date())
        switch h {
        case 5..<11: return "早上好，今天用哪个？"
        case 11..<14: return "中午好，用哪个工具？"
        case 14..<18: return "下午好，来点有用的"
        default: return "晚上好，今天用哪个？"
        }
    }
}

// ============================================================
// 搜索框
// ============================================================

struct SearchField: View {
    @Binding var text: String
    var focused: FocusState<Bool>.Binding

    var body: some View {
        HStack(spacing: 9) {
            Image(systemName: "magnifyingglass")
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(Theme.textTertiary)
            TextField("搜工具：试试 pdf、硬币、汇率…", text: $text)
                .font(.subheadline)
                .focused(focused)
                .submitLabel(.go)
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
        .padding(.horizontal, 13)
        .frame(height: 46)
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(focused.wrappedValue ? Theme.accent.opacity(0.5) : Color.clear, lineWidth: 1.5)
        )
    }
}

// ============================================================
// 工具行：图标 + 名称 +（分类）
// 行高 ≥ 52，跟 Things 一样舍得给间距
// ============================================================

struct ToolRow: View {
    let tool: Tool
    var showsCategory: Bool = false
    var highlighted: Bool = false

    var body: some View {
        HStack(spacing: 12) {
            ToolIcon(symbol: tool.icon, tint: tool.tint, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(tool.name)
                    .font(.subheadline)
                    .fontWeight(highlighted ? .semibold : .regular)
                    .foregroundStyle(Theme.textPrimary)
                if showsCategory {
                    Text(tool.category.title)
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
            Spacer(minLength: 8)
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary.opacity(0.7))
        }
        .padding(.horizontal, 12)
        .frame(minHeight: Theme.rowHeight)
        .contentShape(Rectangle())
        .background(highlighted ? Theme.accent.opacity(0.08) : Color.clear)
    }
}

// ============================================================
// 工具格子：四列宫格，一屏尽量多塞
// ============================================================

struct ToolTile: View {
    let tool: Tool

    var body: some View {
        VStack(spacing: 6) {
            ToolIcon(symbol: tool.icon, tint: tool.tint, size: 44)
            Text(tool.name)
                .font(.caption2)
                .foregroundStyle(Theme.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        .contentShape(Rectangle())
    }
}

// ============================================================
// 分类页
// ============================================================

struct CategoriesView: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.sectionGap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("分类")
                        .font(.largeTitle).fontWeight(.bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(ToolCategory.allCases.count) 个大类 · \(ToolRegistry.count) 个工具")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)

                VStack(spacing: 0) {
                    ForEach(Array(ToolCategory.allCases.enumerated()), id: \.element.id) { index, cat in
                        NavigationLink(value: cat) {
                            HStack(spacing: 12) {
                                Image(systemName: cat.symbol)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(Theme.textSecondary)
                                    .frame(width: 28)
                                Text(cat.title)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Text("\(ToolRegistry.tools(in: cat).count)")
                                    .font(.footnote)
                                    .foregroundStyle(Theme.textTertiary)
                                    .monospacedDigit()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: Theme.rowHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        if index != ToolCategory.allCases.count - 1 {
                            Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 54)
                        }
                    }
                }
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
    }
}

struct CategoryDetailView: View {
    let category: ToolCategory

    var body: some View {
        let tools = ToolRegistry.tools(in: category)
        return ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(category.title)
                        .font(.largeTitle).fontWeight(.bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(tools.count) 个工具")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)

                VStack(spacing: 0) {
                    ForEach(Array(tools.enumerated()), id: \.element.id) { index, tool in
                        NavigationLink(value: tool) {
                            ToolRow(tool: tool)
                        }
                        .buttonStyle(.plain)
                        if index != tools.count - 1 {
                            Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 46)
                        }
                    }
                }
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .background(Theme.page)
        .navigationTitle(category.title)
        .navigationBarTitleDisplayMode(.inline)
    }
}

// ============================================================
// 收藏
// ============================================================

struct FavoritesView: View {
    @EnvironmentObject private var state: UserState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("收藏")
                        .font(.largeTitle).fontWeight(.bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("\(state.favoriteTools.count) 个")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)

                if state.favoriteTools.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("还没有收藏")
                            .font(.subheadline).foregroundStyle(Theme.textPrimary)
                        Text("在工具页点右上角星标，或者长按首页的工具加进来。")
                            .font(.footnote).foregroundStyle(Theme.textSecondary)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(state.favoriteTools.enumerated()), id: \.element.id) { index, tool in
                            NavigationLink(value: tool) {
                                ToolRow(tool: tool, showsCategory: true)
                            }
                            .buttonStyle(.plain)
                            if index != state.favoriteTools.count - 1 {
                                Rectangle().fill(Theme.hairline).frame(height: 0.5).padding(.leading, 46)
                            }
                        }
                    }
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
                }
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .background(Theme.page)
    }
}

// ============================================================
// 我的
// ============================================================

struct ProfileView: View {
    @EnvironmentObject private var state: UserState
    @State private var confirmClear = false
    @State private var message = ""

    private var versionText: String {
        let v = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
        let b = Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
        return "\(v) (\(b))"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Theme.sectionGap) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("我的")
                        .font(.largeTitle).fontWeight(.bold)
                        .foregroundStyle(Theme.textPrimary)
                    Text("版本 \(versionText)")
                        .font(.footnote).foregroundStyle(Theme.textSecondary)
                }
                .padding(.top, 6)

                VStack(alignment: .leading, spacing: 10) {
                    GroupHeader(title: "使用情况")
                    HStack(spacing: 10) {
                        statCard("工具", "\(ToolRegistry.count)")
                        statCard("收藏", "\(state.favoriteTools.count)")
                        statCard("最近", "\(state.recentTools.count)")
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    GroupHeader(title: "数据")
                    VStack(spacing: 0) {
                        Button {
                            confirmClear = true
                        } label: {
                            HStack {
                                Text("清空最近使用与收藏")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                                Spacer()
                                Image(systemName: "chevron.right")
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundStyle(Theme.textTertiary.opacity(0.7))
                            }
                            .padding(.horizontal, 14)
                            .frame(minHeight: Theme.rowHeight)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))

                    if !message.isEmpty {
                        Text(message)
                            .font(.footnote)
                            .foregroundStyle(Theme.textSecondary)
                    }
                }

                VStack(alignment: .leading, spacing: 10) {
                    GroupHeader(title: "关于")
                    SolidCard(level: 1) {
                        VStack(alignment: .leading, spacing: 10) {
                            aboutLine("cpu", "全部离线", "换算、文本、随机、时间这些工具纯本机计算，不联网。")
                            aboutLine("wifi", "只有下载和网页类要联网", "解析分享链接时需要访问对方网站，其余全程离线。")
                            aboutLine("photo", "相册只申请添加权限", "存图和存视频时才用，不读你的相册内容。")
                            aboutLine("waveform.path", "FFmpeg", "视频、音频、GIF 相关工具用 FFmpeg 实现，授权见安装包内 LGPL-3.0.txt。")
                        }
                    }
                }
            }
            .padding(.horizontal, Theme.pageMargin)
            .padding(.top, 8)
            .padding(.bottom, 110)
        }
        .background(Theme.page)
        .toolbar(.hidden, for: .navigationBar)
        .confirmationDialog("清空？", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("清空", role: .destructive) {
                state.pin(nil)
                UserDefaults.standard.removeObject(forKey: "toolbox.recents")
                UserDefaults.standard.removeObject(forKey: "toolbox.favorites")
                message = "清空了，重启 App 后生效"
            }
            Button("算了", role: .cancel) {}
        } message: {
            Text("最近使用和收藏会一起清掉，工具本身不受影响。")
        }
    }

    private func statCard(_ title: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value)
                .font(.title3).fontWeight(.semibold)
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
    }

    private func aboutLine(_ icon: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.system(size: 13, weight: .medium))
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 20)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.footnote).fontWeight(.medium)
                    .foregroundStyle(Theme.textPrimary)
                Text(body)
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
