import SwiftUI
import UIKit

// ============================================================
// 设置（改版稿里的弹层）
// 顶上离线引擎卡 → 个性化 → 技术与开源
// ============================================================

enum AppAppearance: String, CaseIterable, Identifiable {
    case system, dark, light
    var id: String { rawValue }
    var title: String {
        switch self {
        case .system: return "跟随系统"
        case .dark:   return "深色"
        case .light:  return "浅色"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .dark:   return .dark
        case .light:  return .light
        }
    }
}

struct SettingsView: View {
    @EnvironmentObject private var state: UserState
    @Environment(\.dismiss) private var dismiss
    @AppStorage("toolbox.appearance") private var appearanceRaw = AppAppearance.system.rawValue
    @State private var sandboxSize = "—"
    @State private var showPinPicker = false
    @State private var info: InfoSheet?

    private var appearance: AppAppearance {
        AppAppearance(rawValue: appearanceRaw) ?? .system
    }

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        engineCard
                        personalization
                        tech
                        Text("换算、文本、图片与转码均在本机完成，仅链接下载联网解析。")
                            .font(.caption2)
                            .foregroundStyle(Theme.textTertiary)
                            .frame(maxWidth: .infinity, alignment: .center)
                            .padding(.top, 4)
                    }
                    .padding(.horizontal, Theme.pageMargin)
                    .padding(.top, 4)
                    .padding(.bottom, 30)
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Tool.self) { ToolDetailView(tool: $0) }
            .navigationDestination(for: UUID.self) { VideoJobDetailView(jobID: $0) }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("完成") { dismiss() }
                        .fontWeight(.semibold)
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .presentationDragIndicator(.visible)
        .sheet(isPresented: $showPinPicker) { PinPickerSheet() }
        .sheet(item: $info) { sheet in
            InfoSheetView(sheet: sheet)
        }
        .task { sandboxSize = SandboxInfo.sizeText() }
    }

    // MARK: 离线引擎

    private var engineCard: some View {
        Card(padding: 16) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "shield.lefthalf.filled")
                        .font(.system(size: 22, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                    Text("100% 本地离线引擎")
                        .font(.headline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer(minLength: 6)
                    Text("v\(versionShort) · \(versionBuild)")
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Theme.surfaceSunken)
                        .clipShape(Capsule())
                }

                HStack(spacing: 8) {
                    Pill(text: "零注册登录")
                    Pill(text: "仅写入相册")
                    Pill(text: "无广告")
                }

                Rectangle()
                    .fill(Theme.hairline)
                    .frame(height: 1)

                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("本地沙盒目录 · \(sandboxSize)")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer(minLength: 6)
                    Button {
                        openFilesApp()
                    } label: {
                        Text("在「文件」中打开")
                            .font(.footnote)
                            .fontWeight(.medium)
                            .foregroundStyle(Theme.accent)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 个性化

    private var personalization: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("个性化")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .padding(.leading, 4)

            Card(padding: 0) {
                VStack(spacing: 0) {
                    HStack {
                        Text("外观模式")
                            .font(.subheadline)
                            .foregroundStyle(Theme.textPrimary)
                        Spacer()
                        appearancePicker
                    }
                    .padding(.horizontal, 16)
                    .frame(height: 56)

                    divider

                    row(title: "首页钉选微件",
                        value: state.pinnedTool?.name ?? "番茄钟") {
                        showPinPicker = true
                    }

                    divider

                    NavigationLink {
                        FavoritesView()
                    } label: {
                        rowLabel(title: "我的收藏",
                                 value: "\(state.favoriteTools.count) 个工具")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var appearancePicker: some View {
        HStack(spacing: 0) {
            ForEach(AppAppearance.allCases) { mode in
                let on = appearance == mode
                Button {
                    appearanceRaw = mode.rawValue
                } label: {
                    Text(mode.title)
                        .font(.caption)
                        .fontWeight(on ? .semibold : .regular)
                        .foregroundStyle(on ? Theme.onAccent : Theme.textSecondary)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(on ? Theme.accent : Color.clear)
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .background(Theme.surfaceSunken)
        .clipShape(Capsule())
    }

    // MARK: 技术与开源

    private var tech: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("技术与开源")
                .font(.footnote)
                .foregroundStyle(Theme.textSecondary)
                .padding(.leading, 4)

            Card(padding: 0) {
                VStack(spacing: 0) {
                    Button {
                        info = .shareExtension
                    } label: {
                        rowLabel(title: "文件分享扩展说明", value: "")
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        info = .ffmpeg
                    } label: {
                        rowLabel(title: "转码引擎", value: "ffmpeg-kit 1.7.0 (LGPL-3.0)")
                    }
                    .buttonStyle(.plain)

                    divider

                    Button {
                        info = .about
                    } label: {
                        rowLabel(title: "关于与开源授权", value: "")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 组件

    private var divider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(height: 1)
            .padding(.leading, 16)
    }

    private func row(title: String, value: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            rowLabel(title: title, value: value)
        }
        .buttonStyle(.plain)
    }

    private func rowLabel(title: String, value: String) -> some View {
        HStack(spacing: 8) {
            Text(title)
                .font(.subheadline)
                .foregroundStyle(Theme.textPrimary)
            Spacer(minLength: 8)
            if !value.isEmpty {
                Text(value)
                    .font(.footnote)
                    .foregroundStyle(Theme.textSecondary)
                    .lineLimit(1)
            }
            Image(systemName: "chevron.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(Theme.textTertiary)
        }
        .padding(.horizontal, 16)
        .frame(height: 56)
        .contentShape(Rectangle())
    }

    private var versionShort: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
    }
    private var versionBuild: String {
        Bundle.main.infoDictionary?["CFBundleVersion"] as? String ?? "1"
    }

    private func openFilesApp() {
        guard let url = URL(string: "shareddocuments://") else { return }
        UIApplication.shared.open(url)
    }
}

// ============================================================
// 说明弹层
// ============================================================

enum InfoSheet: String, Identifiable {
    case shareExtension, ffmpeg, about
    var id: String { rawValue }
    var title: String {
        switch self {
        case .shareExtension: return "文件分享扩展"
        case .ffmpeg:         return "转码引擎"
        case .about:          return "关于与开源授权"
        }
    }
    var body: String {
        switch self {
        case .shareExtension:
            return "在相册、文件或别的 App 里选中视频，点分享，选「百宝箱」，不打开 App 也能直接转。扩展里会显示进度和完成按钮，转完的文件落在同一个沙盒目录。"
        case .ffmpeg:
            return "视频重编、MP3 编码、GIF 生成走 ffmpeg-kit 1.7.0，按 LGPL-3.0 授权使用，完整许可文本见安装包的 LGPL-3.0.txt。换壳与抽帧用系统 AVFoundation，不额外压一遍。"
        case .about:
            return "百宝箱是一款纯本地工具集：不注册、不登录、不收集数据。换算、文本、随机、时间、图片全部本机计算；只有链接下载需要联网去对方站点取文件。"
        }
    }
}

struct InfoSheetView: View {
    let sheet: InfoSheet
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ZStack {
                AppBackground()
                ScrollView {
                    Text(sheet.body)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                        .lineSpacing(5)
                        .padding(Theme.pageMargin)
                }
            }
            .navigationTitle(sheet.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("好") { dismiss() }
                        .foregroundStyle(Theme.accent)
                }
            }
        }
        .presentationDetents([.medium])
        .presentationDragIndicator(.visible)
    }
}

// ============================================================
// 沙盒目录信息
// ============================================================

enum SandboxInfo {
    static func sizeText() -> String {
        let fm = FileManager.default
        guard let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first else { return "—" }
        let keys: [URLResourceKey] = [.fileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey]
        var total: Int64 = 0
        if let en = fm.enumerator(at: docs, includingPropertiesForKeys: keys) {
            for case let url as URL in en {
                let v = try? url.resourceValues(forKeys: Set(keys))
                if v?.isDirectory == true { continue }
                total += Int64(v?.fileAllocatedSize ?? v?.fileSize ?? 0)
            }
        }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: total)
    }
}

// ============================================================
// 收藏（从设置进来）
// ============================================================

struct FavoritesView: View {
    @EnvironmentObject private var state: UserState

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 10) {
                    if state.favoriteTools.isEmpty {
                        Card {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("还没有收藏")
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.textPrimary)
                                Text("在工具页点右上角星标，长按首页工具也能加。")
                                    .font(.caption)
                                    .foregroundStyle(Theme.textSecondary)
                            }
                        }
                    } else {
                        ForEach(state.favoriteTools) { tool in
                            NavigationLink(value: tool) {
                                Card(padding: 12) {
                                    HStack(spacing: 11) {
                                        ToolIcon(symbol: tool.icon, tint: tool.tint, size: 36)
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
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(.horizontal, Theme.pageMargin)
                .padding(.vertical, 12)
            }
        }
        .navigationTitle("我的收藏")
        .navigationBarTitleDisplayMode(.inline)
    }
}
