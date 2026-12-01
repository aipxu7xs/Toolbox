import SwiftUI

// ============================================================
// 用户状态：最近使用 / 收藏 / 钉住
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

    func clearAll() {
        recents = []
        favorites = []
        pinned = nil
        d.removeObject(forKey: kRecent)
        d.removeObject(forKey: kFav)
        d.removeObject(forKey: kPin)
    }

    var recentTools: [Tool] { recents.compactMap { ToolRegistry.tool($0) } }
    var favoriteTools: [Tool] { favorites.compactMap { ToolRegistry.tool($0) } }
    var pinnedTool: Tool? { pinned.flatMap { ToolRegistry.tool($0) } }
}

// ============================================================
// 根视图：首页 + 导航栈 + 全局环境
// ============================================================

struct RootView: View {
    @StateObject private var state = UserState()
    @StateObject private var converter = ConversionStore()
    @StateObject private var timer = TimerStore()
    @State private var path = NavigationPath()
    @AppStorage("toolbox.appearance") private var appearanceRaw = AppAppearance.system.rawValue

    var body: some View {
        NavigationStack(path: $path) {
            HomeView()
                .navigationDestination(for: Tool.self) { ToolDetailView(tool: $0) }
                .navigationDestination(for: Workshop.self) { WorkshopView(workshop: $0) }
                .navigationDestination(for: UUID.self) { VideoJobDetailView(jobID: $0) }
        }
        .environmentObject(state)
        .environmentObject(converter)
        .environmentObject(timer)
        .tint(Theme.accent)
        .preferredColorScheme((AppAppearance(rawValue: appearanceRaw) ?? .system).scheme)
    }
}

// ============================================================
// 钉选选择器
// ============================================================

struct PinPickerSheet: View {
    @EnvironmentObject private var state: UserState
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        ForEach(Workshop.allCases) { w in
                            VStack(alignment: .leading, spacing: 8) {
                                SectionLabel(text: w.title, trailing: "\(w.tools.count)")
                                FlowLayout(spacing: 8, rowSpacing: 8) {
                                    ForEach(w.tools) { tool in
                                        ChipButton(text: tool.name,
                                                   selected: state.pinned == tool.id) {
                                            state.pin(state.pinned == tool.id ? nil : tool.id)
                                            dismiss()
                                        }
                                    }
                                }
                            }
                            .padding(.bottom, 6)
                        }
                    }
                    .padding(.horizontal, Theme.pageMargin)
                    .padding(.vertical, 10)
                }
            }
            .navigationTitle("钉到底部微件")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
        }
    }
}
