import SwiftUI

// ============================================================
// 设计令牌
// 规矩来自设计稿：
//  · 玻璃只许三处：底部 Tab Bar、弹窗、悬浮操作条
//  · 正文永远黑白灰，彩色只给工具图标和分组标题
//  · 全 App 一个强调色
//  · 边距 16–20，卡距 ≥12，列表行高 ≥52
//  · 跟随系统深浅
// ============================================================

enum Theme {

    // 唯一强调色：分组标题、选中态、焦点环
    static let accent = Color(red: 0.16, green: 0.47, blue: 0.94)

    // 间距
    static let pageMargin: CGFloat = 18
    static let cardGap: CGFloat = 12
    static let rowHeight: CGFloat = 52
    static let tabBarBottom: CGFloat = 14
    static let sectionGap: CGFloat = 26

    // 圆角
    static let radiusCard: CGFloat = 14
    static let radiusRow: CGFloat = 12

    // MARK: - 语义表面（跟随系统）

    /// 页面底色
    static var page: Color { Color(uiColor: .systemGroupedBackground) }

    /// 主卡：最亮那一层
    static var surface1: Color { Color(uiColor: .secondarySystemGroupedBackground) }

    /// 次卡：双列小卡
    static var surface2: Color { Color(uiColor: .tertiarySystemGroupedBackground) }

    /// 最沉那一层：长条卡 / 输入框
    static var surfaceSunken: Color {
        Color(uiColor: UIColor { trait in
            trait.userInterfaceStyle == .dark
                ? UIColor(white: 0.11, alpha: 1)
                : UIColor(white: 0.94, alpha: 1)
        })
    }

    /// 分隔细线
    static var hairline: Color { Color(uiColor: .separator).opacity(0.55) }

    /// 分组小标题
    static var groupTitle: Color { accent }

    /// 正文 / 次要 / 更次要
    static var textPrimary: Color { Color(uiColor: .label) }
    static var textSecondary: Color { Color(uiColor: .secondaryLabel) }
    static var textTertiary: Color { Color(uiColor: .tertiaryLabel) }
}

// MARK: - 分组小标题：彩色小字 + 一条细线（Things 式）

struct GroupHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(title)
                .font(.footnote)
                .fontWeight(.semibold)
                .foregroundStyle(Theme.groupTitle)
            Rectangle()
                .fill(Theme.hairline)
                .frame(height: 1)
            if let trailing = trailing {
                Text(trailing)
                    .font(.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
        .padding(.bottom, 2)
    }
}

// MARK: - 实色卡片

struct SolidCard<Content: View>: View {
    var level: Int = 1
    @ViewBuilder var content: Content

    private var fill: Color {
        switch level {
        case 1: return Theme.surface1
        case 2: return Theme.surface2
        default: return Theme.surfaceSunken
        }
    }

    var body: some View {
        content
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
    }
}

// MARK: - 胶囊标签

struct Pill: View {
    let text: String
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(filled ? Color.white : Theme.textSecondary)
            .padding(.horizontal, 9)
            .padding(.vertical, 5)
            .background(filled ? Theme.accent : Theme.surfaceSunken)
            .clipShape(Capsule())
    }
}

// MARK: - 主按钮（实色，不用玻璃 —— 玻璃只留给三处）

struct PrimaryButton: View {
    let title: String
    var disabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 14)
                .background(disabled ? Theme.surfaceSunken : Theme.accent)
                .foregroundStyle(disabled ? Theme.textTertiary : Color.white)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

// MARK: - 工具图标（彩色只出现在这里）

struct ToolIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.52, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.14))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
    }
}
