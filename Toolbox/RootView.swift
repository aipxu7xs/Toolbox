import SwiftUI

// ============================================================
// 用户状态：最近使用 / 收藏 / 钉住
// 设计稿：底部栏中间位给用户钉，长按任意工具即可更换
// ============================================================

@MainActor
final class UserState: ObservableObject {
    @Published private(set) var recents: [String] = []
    @Published private(set) var favorites: [String] = []
    @Published private(set) var pinned: String?

    private let d = UserDefaults.standard
    private let kRecent = "toolbox.recents"
    private let kFav = "toolbox.favorites"
    private let kPin = "toolbox.pinned"

    init() {
        recents = d.stringArray(forKey: kRecent) ?? []
        favorites = d.stringArray(forKey: kFav) ?? []
        pinned = d.string(forKey: kPin)
    }

    func noteUse(_ id: String) {
        var list = recents.filter { $0 != id }
        list.insert(id, at: 0)
        if list.count > 8 { list = Array(list.prefix(8)) }
        recents = list
        d.set(list, forKey: kRecent)
    }

    func isFavorite(_ id: String) -> Bool { favorites.contains(id) }

    func toggleFavorite(_ id: String) {
        if let i = favorites.firstIndex(of: id) {
            favorites.remove(at: i)
        } else {
            favorites.append(id)
        }
        d.set(favorites, forKey: kFav)
    }

    func pin(_ id: String?) {
        pinned = id
        if let id = id { d.set(id, forKey: kPin) } else { d.removeObject(forKey: kPin) }
    }

    var recentTools: [Tool] { recents.compactMap { ToolRegistry.tool($0) } }
    var favoriteTools: [Tool] { favorites.compactMap { ToolRegistry.tool($0) } }
    var pinnedTool: Tool? { pinned.flatMap { ToolRegistry.tool($0) } }
}

// ============================================================
// 根视图：五个档位，底部浮动玻璃胶囊
// 玻璃只出现在这里（三处之一）
// ============================================================

enum HomeTab: Int, CaseIterable {
    case home, categories, favorites, profile

    var title: String {
        switch self {
        case .home: return "首页"
        case .categories: return "分类"
        case .favorites: return "收藏"
        case .profile: return "我的"
        }
    }

    var symbol: String {
        switch self {
        case .home: return "house"
        case .categories: return "square.grid.2x2"
        case .favorites: return "star"
        case .profile: return "person"
        }
    }
}

struct RootView: View {
    @StateObject private var state = UserState()
    @StateObject private var converter = ConversionStore()
    @State private var tab: HomeTab = .home
    @State private var path = NavigationPath()
    @State private var pinPicker = false

    var body: some View {
        ZStack(alignment: .bottom) {
            NavigationStack(path: $path) {
                Group {
                    switch tab {
                    case .home: HomeView()
                    case .categories: CategoriesView()
                    case .favorites: FavoritesView()
                    case .profile: ProfileView()
                    }
                }
                .navigationDestination(for: Tool.self) { tool in
                    ToolDetailView(tool: tool)
                }
                .navigationDestination(for: ToolCategory.self) { cat in
                    CategoryDetailView(category: cat)
                }
                .navigationDestination(for: UUID.self) { jobID in
                    VideoJobDetailView(jobID: jobID)
                }
            }
            .environmentObject(state)
            .environmentObject(converter)

            FloatingTabBar(
                tab: $tab,
                pinned: state.pinnedTool,
                onPinnedTap: { tool in path.append(tool) },
                onPinnedEdit: { pinPicker = true }
            )
        }
        .tint(Theme.accent)
        .sheet(isPresented: $pinPicker) {
            PinPickerSheet()
                .environmentObject(state)
        }
        .onChange(of: tab) { _, _ in
            path = NavigationPath()
        }
    }
}

// ============================================================
// 底部浮动胶囊玻璃栏
// 距屏幕底 12–16pt，中间一位给钉住的工具
// ============================================================

struct FloatingTabBar: View {
    @Binding var tab: HomeTab
    let pinned: Tool?
    let onPinnedTap: (Tool) -> Void
    let onPinnedEdit: () -> Void

    var body: some View {
        HStack(spacing: 4) {
            tabButton(.home)
            tabButton(.categories)

            pinSlot

            tabButton(.favorites)
            tabButton(.profile)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 7)
        .background(
            Capsule(style: .continuous)
                .fill(.ultraThinMaterial)
        )
        .overlay(
            Capsule(style: .continuous)
                .stroke(Theme.hairline, lineWidth: 1)
        )
        .shadow(color: Color.black.opacity(0.14), radius: 18, y: 8)
        .padding(.bottom, Theme.tabBarBottom)
    }

    private func tabButton(_ item: HomeTab) -> some View {
        let on = tab == item
        return Button {
            tab = item
        } label: {
            VStack(spacing: 3) {
                Image(systemName: on ? item.symbol + ".fill" : item.symbol)
                    .font(.system(size: 17, weight: on ? .semibold : .regular))
                Text(item.title)
                    .font(.system(size: 9, weight: on ? .semibold : .regular))
            }
            .foregroundStyle(on ? Theme.accent : Theme.textSecondary)
            .frame(maxWidth: .infinity)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private var pinSlot: some View {
        Button {
            if let tool = pinned { onPinnedTap(tool) } else { onPinnedEdit() }
        } label: {
            ZStack {
                Circle()
                    .fill(pinned == nil ? Theme.accent : Theme.accent.opacity(0.16))
                    .frame(width: 46, height: 46)
                if let tool = pinned {
                    Image(systemName: tool.icon)
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                } else {
                    Image(systemName: "plus")
                        .font(.system(size: 19, weight: .semibold))
                        .foregroundStyle(Color.white)
                }
            }
            .frame(width: 52)
        }
        .buttonStyle(.plain)
        .simultaneousGesture(
            LongPressGesture(minimumDuration: 0.45).onEnded { _ in
                onPinnedEdit()
            }
        )
        .accessibilityLabel(pinned == nil ? "选一个工具钉在这里" : "打开钉住的工具")
    }
}

// ============================================================
// 钉住选择器
// ============================================================

struct PinPickerSheet: View {
    @EnvironmentObject private var state: UserState
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var results: [Tool] {
        query.isEmpty ? ToolRegistry.all : ToolRegistry.search(query)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        state.pin(nil)
                        dismiss()
                    } label: {
                        HStack(spacing: 12) {
                            Image(systemName: "xmark.circle")
                                .foregroundStyle(Theme.textSecondary)
                                .frame(width: 24)
                            Text("留空（显示 ＋）").foregroundStyle(Theme.textPrimary)
                            Spacer()
                            if state.pinned == nil {
                                Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                            }
                        }
                    }
                }
                Section {
                    ForEach(results) { tool in
                        Button {
                            state.pin(tool.id)
                            dismiss()
                        } label: {
                            HStack(spacing: 12) {
                                ToolIcon(symbol: tool.icon, tint: tool.tint, size: 26)
                                Text(tool.name).foregroundStyle(Theme.textPrimary)
                                Spacer()
                                if state.pinned == tool.id {
                                    Image(systemName: "checkmark").foregroundStyle(Theme.accent)
                                }
                            }
                        }
                    }
                } header: {
                    Text("选一个钉到底部中间")
                }
            }
            .searchable(text: $query, prompt: "搜工具")
            .navigationTitle("钉住的工具")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                }
            }
        }
    }
}
