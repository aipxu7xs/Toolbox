import SwiftUI
import UIKit

// ============================================================
// 文本工坊：一个编辑器 + 一排操作，选中几个一起处理
// 行号带滚动同步，直接写在 UITextView 旁边
// ============================================================

enum TextOp: String, CaseIterable, Identifiable, Hashable {
    case trim, dedupe, sort, numberPad, lineNo, casing, reverse, regex

    var id: String { rawValue }

    var title: String {
        switch self {
        case .trim:      return "清理空行空格"
        case .dedupe:    return "行去重"
        case .sort:      return "行排序"
        case .numberPad: return "加序号"
        case .lineNo:    return "加行号"
        case .casing:    return "大小写"
        case .reverse:   return "反转文本"
        case .regex:     return "正则替换"
        }
    }

    var symbol: String {
        switch self {
        case .trim:      return "scissors"
        case .dedupe:    return "line.3.horizontal.decrease"
        case .sort:      return "arrow.up.arrow.down"
        case .numberPad: return "list.number"
        case .lineNo:    return "text.line.first.and.arrowtriangle.forward"
        case .casing:    return "textformat"
        case .reverse:   return "arrow.left.arrow.right"
        case .regex:     return "asterisk"
        }
    }
}

struct TextWorkshopView: View {
    @State private var text = ""
    @State private var selection: [TextOp] = []
    @State private var undoStack: [String] = []
    @State private var pattern = ""
    @State private var replacement = ""
    @State private var casing: CaseMode = .upper
    @State private var showHelp = false
    @State private var toast = ""

    private var lines: [String] { text.components(separatedBy: .newlines) }

    private var charCount: Int {
        text.filter { !$0.isWhitespace && !$0.isNewline }.count
    }
    private var cjkCount: Int {
        text.unicodeScalars.filter { (0x4E00...0x9FFF).contains($0.value) }.count
    }
    private var wordCount: Int {
        text.split { $0.isWhitespace || $0.isNewline || $0.isPunctuation }.count
    }

    var body: some View {
        ZStack {
            AppBackground()
            VStack(spacing: 0) {
                statsBar
                ScrollView {
                    VStack(alignment: .leading, spacing: 12) {
                        editorCard
                        opChips
                        if selection.contains(.regex) {
                            regexFields
                        }
                        if showHelp {
                            helpCard
                        }
                    }
                    .padding(.horizontal, Theme.pageMargin)
                    .padding(.top, 10)
                    .padding(.bottom, 16)
                }
                .scrollDismissesKeyboard(.interactively)
                bottomBar
            }
        }
        .navigationTitle("文本工坊")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        UIPasteboard.general.string = text
                        toast = "已复制"
                    } label: { Label("复制全文", systemImage: "doc.on.doc") }
                    Button {
                        if let s = UIPasteboard.general.string { text = s }
                    } label: { Label("粘贴替换", systemImage: "doc.on.clipboard") }
                    Button(role: .destructive) {
                        undo()
                    } label: { Label("撤销上一步", systemImage: "arrow.uturn.backward") }
                    Button(role: .destructive) {
                        text = ""
                        selection = []
                    } label: { Label("清空", systemImage: "trash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
        .onChange(of: toast) { _, value in
            guard !value.isEmpty else { return }
            Task {
                try? await Task.sleep(nanoseconds: 1_400_000_000)
                await MainActor.run { toast = "" }
            }
        }
    }

    // MARK: 统计条

    private var statsBar: some View {
        HStack(spacing: 0) {
            stat("\(charCount.formatted())", "字")
            statDivider
            stat("\(cjkCount.formatted())", "中文")
            statDivider
            stat("\(max(lines.count - (text.hasSuffix("\n") ? 1 : 0), 0).formatted())", "行")
            statDivider
            stat("\(wordCount.formatted())", "词")
        }
        .padding(.vertical, 10)
        .background(Theme.surface1)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
        .padding(.horizontal, Theme.pageMargin)
        .padding(.top, 6)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value)
                .font(.system(size: 15, weight: .semibold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.system(size: 10))
                .foregroundStyle(Theme.textTertiary)
        }
        .frame(maxWidth: .infinity)
    }

    private var statDivider: some View {
        Rectangle()
            .fill(Theme.hairline)
            .frame(width: 1, height: 22)
    }

    // MARK: 编辑器

    private var editorCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                Spacer()
                smallAction("粘贴") {
                    if let s = UIPasteboard.general.string { pushUndo(); text = s }
                }
                smallAction("复制") {
                    UIPasteboard.general.string = text
                    toast = "已复制"
                }
                smallAction("撤销") { undo() }
            }

            NumberedEditor(text: $text, placeholder: "把要处理的文字贴进来")
                .frame(minHeight: 380)
        }
        .padding(12)
        .background(Theme.surface1)
        .overlay(
            RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        .overlay(alignment: .top) {
            if !toast.isEmpty {
                Text(toast)
                    .font(.caption)
                    .foregroundStyle(Theme.onAccent)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Theme.accent)
                    .clipShape(Capsule())
                    .offset(y: -14)
            }
        }
    }

    private func smallAction(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.surfaceSunken)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    // MARK: 操作胶囊

    private var opChips: some View {
        FlowLayout(spacing: 8, rowSpacing: 8) {
            ForEach(TextOp.allCases) { op in
                if op == .casing {
                    Menu {
                        ForEach(CaseMode.allCases) { mode in
                            Button(mode.title) {
                                casing = mode
                                toggle(op)
                            }
                        }
                    } label: {
                        chipLabel(op, on: selection.contains(op))
                    }
                } else {
                    Button {
                        toggle(op)
                    } label: {
                        chipLabel(op, on: selection.contains(op))
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private func chipLabel(_ op: TextOp, on: Bool) -> some View {
        Text(op.title)
            .font(.footnote)
            .fontWeight(on ? .semibold : .regular)
            .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(on ? Theme.accent : Theme.surface1)
            .overlay(Capsule().stroke(on ? Color.clear : Theme.cardStroke, lineWidth: 1))
            .clipShape(Capsule())
    }

    private var regexFields: some View {
        VStack(spacing: 8) {
            field("匹配", text: $pattern, placeholder: "\\s+")
            field("替换成", text: $replacement, placeholder: "留空即删除")
        }
    }

    private func field(_ label: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 10) {
            Text(label)
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .frame(width: 48, alignment: .leading)
            TextField(placeholder, text: text)
                .font(.system(size: 13, design: .monospaced))
                .foregroundStyle(Theme.textPrimary)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
        }
        .padding(.horizontal, 12)
        .frame(height: 42)
        .background(Theme.surface1)
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(Theme.cardStroke, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var helpCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 6) {
                Text("怎么用")
                    .font(.footnote).fontWeight(.medium)
                    .foregroundStyle(Theme.textPrimary)
                Text("点几个操作，按你点的顺序依次执行；点「应用处理」才生效，不满意点撤销。全程在本机算，不联网、不上传。")
                    .font(.caption)
                    .foregroundStyle(Theme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: 底部

    private var bottomBar: some View {
        HStack(spacing: 10) {
            Button {
                selection = []
                showHelp.toggle()
            } label: {
                HStack(spacing: 6) {
                    Text(selection.isEmpty ? "选择处理方式" : "已选择 \(selection.count) 个处理")
                        .font(.footnote)
                        .foregroundStyle(Theme.textSecondary)
                    Image(systemName: "chevron.up")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(Theme.textTertiary)
                }
                .padding(.horizontal, 16)
                .frame(height: 50)
                .background(Theme.surface1)
                .overlay(Capsule().stroke(Theme.cardStroke, lineWidth: 1))
                .clipShape(Capsule())
            }
            .buttonStyle(.plain)

            Button {
                apply()
            } label: {
                Text("应用处理")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(selection.isEmpty ? Theme.textTertiary : Theme.onAccent)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(selection.isEmpty ? Theme.surfaceSunken : Theme.accent)
                    .clipShape(Capsule())
            }
            .buttonStyle(.plain)
            .disabled(selection.isEmpty)
        }
        .padding(.horizontal, Theme.pageMargin)
        .padding(.bottom, 8)
    }

    // MARK: 逻辑

    private func toggle(_ op: TextOp) {
        if let i = selection.firstIndex(of: op) {
            selection.remove(at: i)
        } else {
            selection.append(op)
        }
    }

    private func pushUndo() {
        undoStack.append(text)
        if undoStack.count > 30 { undoStack.removeFirst() }
    }

    private func undo() {
        guard let last = undoStack.popLast() else { return }
        text = last
    }

    private func apply() {
        guard !selection.isEmpty else { return }
        pushUndo()
        var result = text
        for op in selection {
            result = transform(result, op)
        }
        text = result
    }

    private func transform(_ input: String, _ op: TextOp) -> String {
        let lines = input.components(separatedBy: .newlines)
        switch op {
        case .trim:
            let cleaned = lines.map {
                $0.trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            }
            return cleaned.filter { !$0.isEmpty }.joined(separator: "\n")

        case .dedupe:
            var seen = Set<String>()
            return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")

        case .sort:
            return lines.sorted { $0.localizedStandardCompare($1) == .orderedAscending }
                .joined(separator: "\n")

        case .numberPad:
            let width = max(2, String(lines.count).count)
            return lines.enumerated().map {
                "\(String(format: "%0\(width)d", $0.offset + 1)). \($0.element)"
            }.joined(separator: "\n")

        case .lineNo:
            return lines.enumerated().map { "\($0.offset + 1). \($0.element)" }
                .joined(separator: "\n")

        case .casing:
            return casing.apply(input)

        case .reverse:
            return lines.map { String($0.reversed()) }.joined(separator: "\n")

        case .regex:
            guard !pattern.isEmpty,
                  let re = try? NSRegularExpression(pattern: pattern) else { return input }
            let range = NSRange(input.startIndex..<input.endIndex, in: input)
            return re.stringByReplacingMatches(in: input, range: range, withTemplate: replacement)
        }
    }
}

enum CaseMode: String, CaseIterable, Identifiable {
    case upper, lower, capitalized, sentence
    var id: String { rawValue }
    var title: String {
        switch self {
        case .upper:       return "全大写"
        case .lower:       return "全小写"
        case .capitalized: return "每词首字母大写"
        case .sentence:    return "每句首字母大写"
        }
    }
    func apply(_ text: String) -> String {
        switch self {
        case .upper:       return text.uppercased()
        case .lower:       return text.lowercased()
        case .capitalized: return text.capitalized
        case .sentence:
            return text.components(separatedBy: .newlines).map { line -> String in
                guard let first = line.first else { return line }
                return String(first).uppercased() + line.dropFirst()
            }.joined(separator: "\n")
        }
    }
}

// ============================================================
// 带行号的编辑框（UITextView + 左侧行号栏，共用一个滚动手势）
// ============================================================

struct NumberedEditor: UIViewRepresentable {
    @Binding var text: String
    var placeholder: String = ""

    func makeCoordinator() -> Coordinator {
        Coordinator(text: $text, placeholder: placeholder)
    }

    func makeUIView(context: Context) -> UIView {
        let container = UIView()
        container.backgroundColor = .clear

        let gutter = LineGutterView()
        gutter.translatesAutoresizingMaskIntoConstraints = false
        gutter.backgroundColor = .clear
        gutter.clipsToBounds = true
        container.addSubview(gutter)

        let tv = UITextView()
        tv.translatesAutoresizingMaskIntoConstraints = false
        tv.backgroundColor = .clear
        tv.font = UIFont(name: "Menlo", size: 13)
        tv.textColor = UIColor(Theme.textPrimary)
        tv.tintColor = UIColor(Theme.accent)
        tv.textContainerInset = UIEdgeInsets(top: 4, left: 0, bottom: 12, right: 0)
        tv.textContainer.lineFragmentPadding = 0
        tv.isScrollEnabled = true
        tv.keyboardDismissMode = .interactive
        tv.delegate = context.coordinator
        tv.text = text
        container.addSubview(tv)

        let hint = UILabel()
        hint.translatesAutoresizingMaskIntoConstraints = false
        hint.text = placeholder
        hint.font = UIFont.systemFont(ofSize: 13)
        hint.textColor = UIColor(Theme.textTertiary)
        hint.numberOfLines = 0
        hint.isHidden = !text.isEmpty
        container.addSubview(hint)

        NSLayoutConstraint.activate([
            gutter.leadingAnchor.constraint(equalTo: container.leadingAnchor),
            gutter.topAnchor.constraint(equalTo: container.topAnchor),
            gutter.bottomAnchor.constraint(equalTo: container.bottomAnchor),
            gutter.widthAnchor.constraint(equalToConstant: 30),

            tv.leadingAnchor.constraint(equalTo: container.leadingAnchor, constant: 36),
            tv.trailingAnchor.constraint(equalTo: container.trailingAnchor),
            tv.topAnchor.constraint(equalTo: container.topAnchor),
            tv.bottomAnchor.constraint(equalTo: container.bottomAnchor),

            hint.leadingAnchor.constraint(equalTo: tv.leadingAnchor),
            hint.topAnchor.constraint(equalTo: container.topAnchor, constant: 6),
            hint.trailingAnchor.constraint(equalTo: tv.trailingAnchor)
        ])

        context.coordinator.textView = tv
        context.coordinator.gutter = gutter
        context.coordinator.hint = hint
        DispatchQueue.main.async { context.coordinator.refresh() }
        return container
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        guard let tv = context.coordinator.textView else { return }
        if tv.text != text {
            tv.text = text
            context.coordinator.refresh()
        }
        context.coordinator.hint?.isHidden = !text.isEmpty
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var textView: UITextView?
        var gutter: LineGutterView?
        var hint: UILabel?
        private let binding: Binding<String>

        init(text: Binding<String>, placeholder: String) {
            self.binding = text
            super.init()
        }

        func textViewDidChange(_ textView: UITextView) {
            binding.wrappedValue = textView.text
            hint?.isHidden = !textView.text.isEmpty
            refresh()
        }

        func scrollViewDidScroll(_ scrollView: UIScrollView) {
            gutter?.offset = scrollView.contentOffset.y
            gutter?.setNeedsDisplay()
        }

        /// 每段第一行的绝对 y，交给行号栏自己按滚动偏移画
        func refresh() {
            guard let tv = textView, let gutter else { return }
            let ns = tv.text as NSString
            let lm = tv.layoutManager
            var positions: [CGFloat] = []

            if ns.length > 0 {
                var index = 0
                while index < ns.length {
                    let para = ns.paragraphRange(for: NSRange(location: index, length: 0))
                    let charIndex = min(para.location, ns.length - 1)
                    let glyph = lm.glyphIndexForCharacter(at: charIndex)
                    let safeGlyph = min(glyph, max(lm.numberOfGlyphs - 1, 0))
                    let rect = lm.lineFragmentRect(forGlyphAt: safeGlyph, effectiveRange: nil)
                    positions.append(rect.minY + tv.textContainerInset.top)
                    let next = para.location + para.length
                    if next <= index { break }
                    index = next
                }
            } else {
                positions = [tv.textContainerInset.top]
            }

            gutter.positions = positions
            gutter.offset = tv.contentOffset.y
            gutter.setNeedsDisplay()
        }
    }
}

final class LineGutterView: UIView {
    var positions: [CGFloat] = []
    var offset: CGFloat = 0

    override func draw(_ rect: CGRect) {
        guard !positions.isEmpty else { return }
        let attrs: [NSAttributedString.Key: Any] = [
            .font: UIFont(name: "Menlo", size: 11) ?? UIFont.systemFont(ofSize: 11),
            .foregroundColor: UIColor(Theme.textTertiary)
        ]
        for (i, y) in positions.enumerated() {
            let drawY = y - offset
            guard drawY > -20, drawY < bounds.height + 20 else { continue }
            let label = String(format: "%02d", i + 1) as NSString
            let size = label.size(withAttributes: attrs)
            label.draw(at: CGPoint(x: 26 - size.width, y: drawY), withAttributes: attrs)
        }
    }
}
