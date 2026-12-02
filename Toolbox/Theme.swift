import SwiftUI

// ============================================================
// 设计令牌 v2 —— 照改版稿重做
//  · 主色：薄荷绿（深色亮、浅色沉）
//  · 底：深色是墨绿黑渐变，浅色是薄荷白渐变
//  · 卡片：大圆角 20–26，一层细描边，不加厚阴影
//  · 文字：主 / 次 / 弱三档，全部语义色
// ============================================================

enum Theme {

    // MARK: - 强调色

    /// 主强调色。深色亮薄荷、浅色沉绿
    static let accent = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.44, green: 0.92, blue: 0.72, alpha: 1)   // #70EBB8
            : UIColor(red: 0.04, green: 0.62, blue: 0.46, alpha: 1)   // #0A9E75
    })

    /// 压在强调色上的文字色
    static let onAccent = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark ? UIColor.black : UIColor.white
    })

    /// 强调色的柔光底（选中态、进度槽）
    static let accentSoft = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor(red: 0.44, green: 0.92, blue: 0.72, alpha: 0.14)
            : UIColor(red: 0.04, green: 0.62, blue: 0.46, alpha: 0.12)
    })

    // MARK: - 间距 / 圆角

    static let pageMargin: CGFloat = 18
    static let cardGap: CGFloat = 12
    static let rowHeight: CGFloat = 52
    static let tabBarBottom: CGFloat = 14
    static let sectionGap: CGFloat = 24

    static let radiusCard: CGFloat = 22
    static let radiusRow: CGFloat = 16
    static let radiusBig: CGFloat = 26

    // MARK: - 背景

    /// 页面底色（纯色兜底）
    static var page: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.02, green: 0.05, blue: 0.04, alpha: 1)
                : UIColor(red: 0.94, green: 0.98, blue: 0.97, alpha: 1)
        })
    }

    /// 背景渐变上端
    static var bgTop: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.05, green: 0.11, blue: 0.09, alpha: 1)
                : UIColor(red: 0.88, green: 0.96, blue: 0.95, alpha: 1)
        })
    }

    /// 背景渐变下端
    static var bgBottom: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.01, green: 0.03, blue: 0.02, alpha: 1)
                : UIColor(red: 0.97, green: 0.99, blue: 0.99, alpha: 1)
        })
    }

    // MARK: - 卡片

    /// 主卡
    static var surface1: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.06, green: 0.10, blue: 0.09, alpha: 1)   // #101A17
                : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.78)
        })
    }

    /// 次卡
    static var surface2: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.09, green: 0.14, blue: 0.13, alpha: 1)
                : UIColor(red: 1.0, green: 1.0, blue: 1.0, alpha: 0.62)
        })
    }

    /// 沉底：输入框、进度槽
    static var surfaceSunken: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.04, green: 0.07, blue: 0.06, alpha: 1)
                : UIColor(red: 0.90, green: 0.95, blue: 0.94, alpha: 1)
        })
    }

    /// 卡片描边
    static var cardStroke: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(white: 1.0, alpha: 0.09)
                : UIColor(white: 0.0, alpha: 0.06)
        })
    }

    /// 分隔线
    static var hairline: Color { cardStroke }

    // MARK: - 文字

    static var textPrimary: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.95, green: 0.98, blue: 0.97, alpha: 1)
                : UIColor(red: 0.04, green: 0.09, blue: 0.07, alpha: 1)
        })
    }

    static var textSecondary: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.62, green: 0.70, blue: 0.68, alpha: 1)
                : UIColor(red: 0.36, green: 0.44, blue: 0.42, alpha: 1)
        })
    }

    static var textTertiary: Color {
        Color(uiColor: UIColor { t in
            t.userInterfaceStyle == .dark
                ? UIColor(red: 0.43, green: 0.51, blue: 0.49, alpha: 1)
                : UIColor(red: 0.55, green: 0.62, blue: 0.60, alpha: 1)
        })
    }

    static var groupTitle: Color { textSecondary }
}

// ============================================================
// 背景：渐变 + 顶部柔光
// ============================================================

struct AppBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Theme.bgTop, Theme.bgBottom],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Theme.accent.opacity(0.13), .clear],
                           center: UnitPoint(x: 0.82, y: -0.05),
                           startRadius: 8, endRadius: 380)
            RadialGradient(colors: [Theme.accent.opacity(0.07), .clear],
                           center: UnitPoint(x: 0.05, y: 0.28),
                           startRadius: 8, endRadius: 300)
        }
        .ignoresSafeArea()
    }
}

// ============================================================
// 卡片
// ============================================================

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    var radius: CGFloat = Theme.radiusCard
    var fill: Color = Theme.surface1
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(fill)
            .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
    }
}

/// 兼容旧代码的实色卡片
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
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
    }
}

// ============================================================
// 小标题
// ============================================================

struct SectionLabel: View {
    let text: String
    var trailing: String? = nil

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text(text)
                .font(.footnote)
                .fontWeight(.medium)
                .foregroundStyle(Theme.textSecondary)
            Spacer(minLength: 0)
            if let trailing {
                Text(trailing)
                    .font(.footnote)
                    .foregroundStyle(Theme.textTertiary)
            }
        }
    }
}

/// 兼容旧代码
struct GroupHeader: View {
    let title: String
    var trailing: String? = nil

    var body: some View {
        SectionLabel(text: title, trailing: trailing)
    }
}

// ============================================================
// 胶囊
// ============================================================

struct Pill: View {
    let text: String
    var filled: Bool = false

    var body: some View {
        Text(text)
            .font(.caption2)
            .fontWeight(.medium)
            .foregroundStyle(filled ? Theme.onAccent : Theme.textSecondary)
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(filled ? Theme.accent : Theme.accentSoft)
            .clipShape(Capsule())
    }
}

/// 可点的胶囊（工坊分组、常用工具）
struct ChipButton: View {
    let text: String
    var sub: String? = nil
    var selected: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Text(text)
                    .font(.footnote)
                    .fontWeight(selected ? .semibold : .regular)
                    .foregroundStyle(selected ? Theme.onAccent : Theme.textPrimary)
                if let sub {
                    Text(sub)
                        .font(.caption2)
                        .foregroundStyle(selected ? Theme.onAccent.opacity(0.75) : Theme.textTertiary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(selected ? Theme.accent : Theme.surface1)
            .overlay(
                Capsule().stroke(selected ? Color.clear : Theme.cardStroke, lineWidth: 1)
            )
            .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// ============================================================
// 按钮
// ============================================================

struct PrimaryButton: View {
    let title: String
    var disabled: Bool = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline)
                .fontWeight(.semibold)
                .foregroundStyle(disabled ? Theme.textTertiary : Theme.onAccent)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 15)
                .background(disabled ? Theme.surfaceSunken : Theme.accent)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// 次级按钮
struct GhostButton: View {
    let title: String
    var icon: String? = nil
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let icon {
                    Image(systemName: icon).font(.system(size: 13, weight: .semibold))
                }
                Text(title).font(.subheadline).fontWeight(.medium)
            }
            .foregroundStyle(Theme.textPrimary)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 14)
            .background(Theme.surface2)
            .overlay(
                RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous)
                    .stroke(Theme.cardStroke, lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

// ============================================================
// 工具图标
// ============================================================

struct ToolIcon: View {
    let symbol: String
    let tint: Color
    var size: CGFloat = 30

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.48, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: size * 0.32, style: .continuous))
    }
}

/// 按工具 id 跳转；找不到就原样显示，不会出现点了没反应的死链
struct ToolLink<Label: View>: View {
    let id: String
    @ViewBuilder var label: Label

    var body: some View {
        if let tool = ToolRegistry.tool(id) {
            NavigationLink(value: tool) { label }
        } else {
            label
        }
    }
}

// ============================================================
// 流式布局：胶囊自动换行
// ============================================================

struct FlowLayout: Layout {
    var spacing: CGFloat = 8
    var rowSpacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var rowWidth: CGFloat = 0
        var rowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if rowWidth > 0, rowWidth + spacing + size.width > maxWidth {
                totalHeight += rowHeight + rowSpacing
                rowWidth = size.width
                rowHeight = size.height
            } else {
                rowWidth += (rowWidth > 0 ? spacing : 0) + size.width
                rowHeight = max(rowHeight, size.height)
            }
        }
        totalHeight += rowHeight
        return CGSize(width: maxWidth == .infinity ? rowWidth : maxWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for sub in subviews {
            let size = sub.sizeThatFits(.unspecified)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + rowSpacing
                rowHeight = 0
            }
            sub.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
