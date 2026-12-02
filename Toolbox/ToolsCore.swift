import SwiftUI
import CryptoKit
import CoreImage.CIFilterBuiltins
import Photos
import AudioToolbox

// ============================================================
// 纯本机工具：文本 / 开发 / 换算 / 随机 / 时间 / 设备 / 图片
// 全部不联网
// ============================================================

// MARK: - 到点提醒：响一声 + 震一下

enum ToolAlert {
    static func fire() {
        AudioServicesPlaySystemSound(1005)
        AudioServicesPlaySystemSound(kSystemSoundID_Vibrate)
    }
}

// MARK: - 字数统计

struct CountTool: View {
    @State private var text = ""

    private var cjkCount: Int {
        text.unicodeScalars.filter { (0x4E00...0x9FFF).contains(Int($0.value)) }.count
    }
    private var wordCount: Int {
        text.split { $0.isWhitespace || $0.isPunctuation }.count
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "原文", text: $text, placeholder: "把要数的文字贴进来")
            SolidCard(level: 1) {
                VStack(spacing: 0) {
                    DetailRow(label: "总字数", value: "\(text.count)")
                    Divider().overlay(Theme.hairline)
                    DetailRow(label: "中文字", value: "\(cjkCount)")
                    Divider().overlay(Theme.hairline)
                    DetailRow(label: "行数", value: "\(text.isEmpty ? 0 : text.components(separatedBy: .newlines).count)")
                    Divider().overlay(Theme.hairline)
                    DetailRow(label: "词数（按空格）", value: "\(wordCount)")
                }
            }
        }
    }
}

// MARK: - 大小写

struct CaseTool: View {
    @State private var text = ""
    @State private var mode = 0
    private let modes = ["全大写", "全小写", "首字母大写", "句首大写"]

    private var output: String {
        switch mode {
        case 0: return text.uppercased()
        case 1: return text.lowercased()
        case 2: return text.capitalized
        default: return text.prefix(1).uppercased() + text.dropFirst()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "原文", text: $text, minHeight: 110)
            ChipPicker(options: modes, selection: $mode)
            ResultBlock(title: "结果", text: output, mono: false)
        }
    }
}

// MARK: - 行处理（去重 / 排序 / 反转 / 行号 / 清理）

enum LineMode {
    case dedupe, sort, reverse, lineNo, trim

    var options: [String] {
        switch self {
        case .dedupe: return ["保留首次出现"]
        case .sort: return ["升序", "降序", "按长度", "打乱"]
        case .reverse: return ["整段倒序", "每行倒序"]
        case .lineNo: return ["从 1 开始", "从 0 开始"]
        case .trim: return ["清空行 + 首尾空格"]
        }
    }
}

struct LineCleanTool: View {
    let mode: LineMode
    @State private var text = ""
    @State private var option = 0

    private var lines: [String] {
        text.components(separatedBy: .newlines)
    }

    private var output: String {
        switch mode {
        case .dedupe:
            var seen = Set<String>()
            return lines.filter { seen.insert($0).inserted }.joined(separator: "\n")
        case .sort:
            switch option {
            case 0: return lines.sorted().joined(separator: "\n")
            case 1: return lines.sorted(by: >).joined(separator: "\n")
            case 2: return lines.sorted { $0.count < $1.count }.joined(separator: "\n")
            default: return lines.shuffled().joined(separator: "\n")
            }
        case .reverse:
            if option == 0 { return String(text.reversed()) }
            return lines.map { String($0.reversed()) }.joined(separator: "\n")
        case .lineNo:
            let start = option
            return lines.enumerated().map { "\($0.offset + start). \($0.element)" }.joined(separator: "\n")
        case .trim:
            let cleaned = lines.map {
                $0.trimmingCharacters(in: .whitespaces)
                    .replacingOccurrences(of: "  +", with: " ", options: .regularExpression)
            }
            return cleaned.filter { !$0.isEmpty }.joined(separator: "\n")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "原文", text: $text, minHeight: 130, placeholder: "一行一条")
            if mode.options.count > 1 {
                ChipPicker(options: mode.options, selection: $option)
            }
            ResultBlock(title: "结果", text: output, mono: false)
        }
    }
}

// MARK: - 正则替换

struct RegexTool: View {
    @State private var text = ""
    @State private var pattern = ""
    @State private var replacement = ""
    @State private var errorText = ""

    private var output: String {
        guard !pattern.isEmpty else { return text }
        guard let re = try? NSRegularExpression(pattern: pattern) else { return text }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return re.stringByReplacingMatches(in: text, range: range, withTemplate: replacement)
    }

    private var patternValid: Bool {
        pattern.isEmpty || (try? NSRegularExpression(pattern: pattern)) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "原文", text: $text, minHeight: 110)
            HStack(spacing: 10) {
                LabeledField(title: "正则", text: $pattern, placeholder: "\\d+")
                LabeledField(title: "换成", text: $replacement, placeholder: "#")
            }
            if !patternValid {
                Text("正则写错了，先修一下")
                    .font(.caption).foregroundStyle(Color.orange)
            }
            ResultBlock(title: "结果", text: output, mono: false)
        }
    }
}

// MARK: - 编码（Base64 / URL / HTML）

enum CodecMode {
    case base64, url, html

    var encodeTitle: String {
        switch self {
        case .base64: return "编码成 Base64"
        case .url: return "URL 编码"
        case .html: return "HTML 转义"
        }
    }
    var decodeTitle: String {
        switch self {
        case .base64: return "Base64 解回文本"
        case .url: return "URL 解码"
        case .html: return "还原实体"
        }
    }
}

struct CodecTool: View {
    let mode: CodecMode
    @State private var text = ""
    @State private var decoded = false

    private var output: String {
        switch mode {
        case .base64:
            if decoded {
                if let d = Data(base64Encoded: text, options: .ignoreUnknownCharacters),
                   let s = String(data: d, encoding: .utf8) { return s }
                return "（解不出来，确认是合法 Base64）"
            }
            return Data(text.utf8).base64EncodedString()

        case .url:
            if decoded {
                return text.removingPercentEncoding ?? text
            }
            return text.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? text

        case .html:
            if decoded {
                return text
                    .replacingOccurrences(of: "&amp;", with: "&")
                    .replacingOccurrences(of: "&lt;", with: "<")
                    .replacingOccurrences(of: "&gt;", with: ">")
                    .replacingOccurrences(of: "&quot;", with: "\"")
                    .replacingOccurrences(of: "&#39;", with: "'")
            }
            return text
                .replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
                .replacingOccurrences(of: "\"", with: "&quot;")
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: decoded ? "要解的" : "原文", text: $text, minHeight: 120)
            HStack(spacing: 10) {
                Button {
                    decoded = false
                } label: {
                    Text(mode.encodeTitle)
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(decoded ? Theme.surface1 : Theme.accent)
                        .foregroundStyle(decoded ? Theme.textSecondary : Theme.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    decoded = true
                } label: {
                    Text(mode.decodeTitle)
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(decoded ? Theme.accent : Theme.surface1)
                        .foregroundStyle(decoded ? Theme.onAccent : Theme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            ResultBlock(title: "结果", text: output)
        }
    }
}

// MARK: - 哈希

struct HashTool: View {
    @State private var text = ""

    private var md5: String {
        Insecure.MD5.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private var sha1: String {
        Insecure.SHA1.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private var sha256: String {
        SHA256.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }
    private var sha512: String {
        SHA512.hash(data: Data(text.utf8)).map { String(format: "%02x", $0) }.joined()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "原文", text: $text, minHeight: 100)
            VStack(spacing: 12) {
                ResultBlock(title: "MD5", text: text.isEmpty ? "" : md5)
                ResultBlock(title: "SHA1", text: text.isEmpty ? "" : sha1)
                ResultBlock(title: "SHA256", text: text.isEmpty ? "" : sha256)
                ResultBlock(title: "SHA512", text: text.isEmpty ? "" : sha512)
            }
        }
    }
}

// MARK: - UUID

struct UUIDTool: View {
    @State private var count = 5
    @State private var upper = false
    @State private var list: [String] = []

    private func generate() {
        list = (0..<count).map { _ in
            let s = UUID().uuidString
            return upper ? s : s.lowercased()
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Stepper("数量 \(count)", value: $count, in: 1...50)
                    .font(.footnote)
                Toggle("大写", isOn: $upper)
                    .font(.footnote)
                    .tint(Theme.accent)
            }
            PrimaryButton(title: "生成") { generate() }
            if !list.isEmpty {
                ResultBlock(title: "结果", text: list.joined(separator: "\n"))
            }
        }
        .onAppear { if list.isEmpty { generate() } }
    }
}

// MARK: - JSON

struct JSONTool: View {
    @State private var text = ""
    @State private var expanded = true
    @State private var errorText: String?

    private var output: String {
        guard let data = text.data(using: .utf8), !text.isEmpty else { return "" }
        guard let obj = try? JSONSerialization.jsonObject(with: data) else { return "" }
        let opts: JSONSerialization.WritingOptions = expanded
            ? [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
            : [.withoutEscapingSlashes]
        guard let out = try? JSONSerialization.data(withJSONObject: obj, options: opts) else { return "" }
        return String(data: out, encoding: .utf8) ?? ""
    }

    private var valid: Bool {
        guard let data = text.data(using: .utf8), !text.isEmpty else { return true }
        return (try? JSONSerialization.jsonObject(with: data)) != nil
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "JSON", text: $text, minHeight: 150, placeholder: "{\"a\":1}")
            HStack(spacing: 10) {
                Button {
                    expanded = true
                } label: {
                    Text("展开")
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(expanded ? Theme.accent : Theme.surface1)
                        .foregroundStyle(expanded ? Theme.onAccent : Theme.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                Button {
                    expanded = false
                } label: {
                    Text("压一行")
                        .font(.footnote).fontWeight(.medium)
                        .frame(maxWidth: .infinity).padding(.vertical, 11)
                        .background(expanded ? Theme.surface1 : Theme.accent)
                        .foregroundStyle(expanded ? Theme.textSecondary : Theme.onAccent)
                        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            if !valid {
                Text("这段不是合法 JSON")
                    .font(.caption).foregroundStyle(Color.orange)
            } else {
                ResultBlock(title: "结果", text: output)
            }
        }
    }
}

// MARK: - 进制

struct BaseConvertTool: View {
    @State private var text = "255"

    private var value: Int? {
        Int(text.trimmingCharacters(in: .whitespaces))
    }

    private var rows: [(String, String)] {
        guard let v = value else { return [] }
        return [
            ("十进制", String(v)),
            ("二进制", String(v, radix: 2)),
            ("八进制", String(v, radix: 8)),
            ("十六进制", String(v, radix: 16).uppercased())
        ]
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Text("十进制数")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                Spacer()
            }
            TextField("255", text: $text)
                .keyboardType(.numberPad)
                .font(.system(.title3, design: .monospaced))
                .padding(12)
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))

            VStack(spacing: 0) {
                ForEach(Array(rows.enumerated()), id: \.offset) { index, row in
                    DetailRow(label: row.0, value: row.1)
                    if index != rows.count - 1 {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        }
    }
}

// MARK: - 时间戳

struct TimestampTool: View {
    @State private var text = ""
    @State private var now = Date()

    private var parsed: Date? {
        guard let v = Double(text.trimmingCharacters(in: .whitespaces)) else { return nil }
        // 13 位按毫秒算
        let seconds = v > 1_000_000_000_000 ? v / 1000 : v
        return Date(timeIntervalSince1970: seconds)
    }

    private var stampText: String {
        "\(Int(now.timeIntervalSince1970))  /  \(Int(now.timeIntervalSince1970 * 1000))"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ResultBlock(title: "现在", text: stampText)

            VStack(alignment: .leading, spacing: 8) {
                Text("粘一个时间戳进来")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                TextField("1735689600", text: $text)
                    .keyboardType(.numberPad)
                    .font(.system(.subheadline, design: .monospaced))
                    .padding(12)
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
            }

            if let date = parsed {
                SolidCard(level: 1) {
                    VStack(spacing: 0) {
                        DetailRow(label: "本地时间", value: Self.fmt.string(from: date))
                        Divider().overlay(Theme.hairline)
                        DetailRow(label: "UTC", value: Self.utc.string(from: date))
                    }
                }
            }
        }
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { d in
            now = d
        }
    }

    private static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return f
    }()

    private static let utc: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd HH:mm:ss"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()
}

// MARK: - 换算

enum UnitKind {
    case length, weight, area, volume, speed, temperature, storage, time

    var units: [(String, Double)] {
        switch self {
        case .length:
            return [("米", 1), ("千米", 1000), ("厘米", 0.01), ("毫米", 0.001),
                    ("英里", 1609.344), ("英尺", 0.3048), ("英寸", 0.0254),
                    ("码", 0.9144), ("市尺", 1.0 / 3.0)]
        case .weight:
            return [("千克", 1), ("克", 0.001), ("吨", 1000), ("斤", 0.5),
                    ("两", 0.05), ("磅", 0.45359237), ("盎司", 0.028349523125)]
        case .area:
            return [("平方米", 1), ("平方千米", 1_000_000), ("公顷", 10_000),
                    ("亩", 666.6666666667), ("平方英尺", 0.09290304), ("平方厘米", 0.0001)]
        case .volume:
            return [("升", 1), ("毫升", 0.001), ("立方米", 1000),
                    ("加仑（美）", 3.785411784), ("品脱（美）", 0.473176473)]
        case .speed:
            return [("米/秒", 1), ("千米/时", 1 / 3.6), ("英里/时", 0.44704),
                    ("节", 0.5144444444), ("马赫", 343)]
        case .temperature:
            return [("摄氏度", 1), ("华氏度", 1), ("开尔文", 1)]
        case .storage:
            return [("字节", 1), ("KB", 1024), ("MB", 1_048_576),
                    ("GB", 1_073_741_824), ("TB", 1_099_511_627_776)]
        case .time:
            return [("秒", 1), ("分钟", 60), ("小时", 3600), ("天", 86_400),
                    ("周", 604_800), ("年", 31_557_600)]
        }
    }
}

struct UnitTool: View {
    let kind: UnitKind
    @State private var input = "1"
    @State private var fromIndex = 0

    private var value: Double { Double(input) ?? 0 }
    private var units: [(String, Double)] { kind.units }

    private func convert(_ targetFactor: Double, index: Int) -> Double {
        if case .temperature = kind {
            let celsius: Double
            switch fromIndex {
            case 0: celsius = value
            case 1: celsius = (value - 32) * 5 / 9
            default: celsius = value - 273.15
            }
            switch index {
            case 0: return celsius
            case 1: return celsius * 9 / 5 + 32
            default: return celsius + 273.15
            }
        }
        let base = value * units[fromIndex].1
        return base / targetFactor
    }

    private func format(_ v: Double) -> String {
        if v == 0 { return "0" }
        if abs(v) >= 1_000_000 || abs(v) < 0.001 {
            return String(format: "%.6g", v)
        }
        return String(format: "%.4f", v).trimmingCharacters(in: CharacterSet(charactersIn: "0"))
            .trimmingCharacters(in: CharacterSet(charactersIn: "."))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                TextField("数值", text: $input)
                    .keyboardType(.decimalPad)
                    .font(.system(.title3, design: .monospaced))
                    .padding(12)
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
                Menu {
                    ForEach(Array(units.enumerated()), id: \.offset) { index, unit in
                        Button(unit.0) { fromIndex = index }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Text(units[fromIndex].0)
                            .font(.subheadline).fontWeight(.medium)
                        Image(systemName: "chevron.down")
                            .font(.system(size: 11, weight: .semibold))
                    }
                    .foregroundStyle(Theme.accent)
                    .padding(.horizontal, 14)
                    .frame(height: 46)
                    .background(Theme.surface1)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusRow, style: .continuous))
                }
            }

            VStack(spacing: 0) {
                ForEach(Array(units.enumerated()), id: \.offset) { index, unit in
                    HStack {
                        Text(unit.0)
                            .font(.footnote)
                            .foregroundStyle(index == fromIndex ? Theme.textTertiary : Theme.textSecondary)
                        Spacer()
                        Text(format(convert(unit.1, index: index)))
                            .font(.system(.subheadline, design: .monospaced))
                            .foregroundStyle(index == fromIndex ? Theme.textTertiary : Theme.textPrimary)
                            .textSelection(.enabled)
                    }
                    .padding(.horizontal, 14)
                    .frame(minHeight: 44)
                    if index != units.count - 1 {
                        Divider().overlay(Theme.hairline)
                    }
                }
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        }
    }
}

// MARK: - 随机数

struct RandomNumberTool: View {
    @State private var minText = "1"
    @State private var maxText = "100"
    @State private var count = 1
    @State private var unique = true
    @State private var result: [Int] = []

    private func roll() {
        let lo = Int(minText) ?? 1
        let hi = Int(maxText) ?? 100
        let low = Swift.min(lo, hi)
        let high = Swift.max(lo, hi)
        let span = high - low + 1
        if unique && span < count {
            result = Array(low...high).shuffled()
            return
        }
        var out: [Int] = []
        var used = Set<Int>()
        while out.count < count {
            let v = Int.random(in: low...high)
            if unique {
                if used.contains(v) { continue }
                used.insert(v)
            }
            out.append(v)
        }
        result = out
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                LabeledField(title: "最小", text: $minText, placeholder: "1")
                LabeledField(title: "最大", text: $maxText, placeholder: "100")
            }
            HStack(spacing: 10) {
                Stepper("取 \(count) 个", value: $count, in: 1...20)
                    .font(.footnote)
                Toggle("不重复", isOn: $unique)
                    .font(.footnote)
                    .tint(Theme.accent)
            }
            PrimaryButton(title: "摇一个") { roll() }
            if !result.isEmpty {
                ResultBlock(title: "结果", text: result.map(String.init).joined(separator: "  "))
            }
        }
    }
}

// MARK: - 密码

struct PasswordTool: View {
    @State private var length: Double = 16
    @State private var useUpper = true
    @State private var useLower = true
    @State private var useDigit = true
    @State private var useSymbol = true
    @State private var result = ""

    private func generate() {
        var pool = ""
        if useLower { pool += "abcdefghijkmnopqrstuvwxyz" }
        if useUpper { pool += "ABCDEFGHJKLMNPQRSTUVWXYZ" }
        if useDigit { pool += "23456789" }
        if useSymbol { pool += "!@#$%^&*-_=+?" }
        if pool.isEmpty { pool = "abcdefghijkmnopqrstuvwxyz" }
        result = String((0..<Int(length)).map { _ in pool.randomElement()! })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text("长度 \(Int(length))")
                    .font(.footnote).foregroundStyle(Theme.textSecondary)
                Slider(value: $length, in: 6...48, step: 1).tint(Theme.accent)
            }
            SolidCard(level: 1) {
                VStack(spacing: 8) {
                    Toggle("小写字母", isOn: $useLower).tint(Theme.accent)
                    Toggle("大写字母", isOn: $useUpper).tint(Theme.accent)
                    Toggle("数字", isOn: $useDigit).tint(Theme.accent)
                    Toggle("符号", isOn: $useSymbol).tint(Theme.accent)
                }
                .font(.footnote)
            }
            PrimaryButton(title: "来一个") { generate() }
            if !result.isEmpty {
                ResultBlock(title: "密码", text: result)
            }
        }
        .onAppear { if result.isEmpty { generate() } }
    }
}

// MARK: - 抛硬币 / 骰子 / 抽签

struct CoinTool: View {
    @State private var result = "点一下试试"
    @State private var flipping = false

    var body: some View {
        VStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(Theme.surface1)
                    .frame(width: 150, height: 150)
                Text(result)
                    .font(.system(size: result.count > 3 ? 14 : 30, weight: .semibold))
                    .foregroundStyle(Theme.textPrimary)
                    .multilineTextAlignment(.center)
                    .padding(12)
            }
            PrimaryButton(title: "抛") {
                result = Bool.random() ? "正面" : "反面"
            }
        }
        .frame(maxWidth: .infinity)
    }
}

struct DiceTool: View {
    @State private var sides = 6
    @State private var count = 1
    @State private var result: [Int] = []

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 10) {
                Stepper("\(count) 颗", value: $count, in: 1...6).font(.footnote)
                Spacer()
                Menu {
                    ForEach([4, 6, 8, 10, 12, 20], id: \.self) { s in
                        Button("\(s) 面") { sides = s }
                    }
                } label: {
                    Text("\(sides) 面")
                        .font(.footnote).foregroundStyle(Theme.accent)
                }
            }
            PrimaryButton(title: "掷") {
                result = (0..<count).map { _ in Int.random(in: 1...sides) }
            }
            if !result.isEmpty {
                ResultBlock(title: "点数",
                            text: result.map(String.init).joined(separator: "  ") +
                                  "   合计 \(result.reduce(0, +))")
            }
        }
    }
}

struct PickTool: View {
    @State private var text = ""
    @State private var result = ""

    private var options: [String] {
        text.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "选项（一行一个）", text: $text, minHeight: 130,
                       placeholder: "火锅\n烧烤\n拉面")
            PrimaryButton(title: "抽一个", disabled: options.isEmpty) {
                result = options.randomElement() ?? ""
            }
            if !result.isEmpty {
                SolidCard(level: 1) {
                    Text(result)
                        .font(.title3).fontWeight(.semibold)
                        .foregroundStyle(Theme.textPrimary)
                        .frame(maxWidth: .infinity)
                }
            }
        }
    }
}

struct RandomColorTool: View {
    @State private var color = Color(red: 0.3, green: 0.6, blue: 0.9)

    private var rgbText: String {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "RGB(%d, %d, %d)", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    private var hexText: String {
        let ui = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        ui.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(color)
                .frame(height: 140)
            VStack(spacing: 0) {
                DetailRow(label: "HEX", value: hexText)
                Divider().overlay(Theme.hairline)
                DetailRow(label: "RGB", value: rgbText)
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))

            PrimaryButton(title: "再摇一个") {
                color = Color(red: .random(in: 0...1),
                              green: .random(in: 0...1),
                              blue: .random(in: 0...1))
            }
        }
    }
}

// MARK: - 日期相差

struct DateDiffTool: View {
    @State private var from = Date()
    @State private var to = Date().addingTimeInterval(86_400)

    private var days: Int {
        Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: from),
                                        to: Calendar.current.startOfDay(for: to)).day ?? 0
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            SolidCard(level: 1) {
                VStack(spacing: 10) {
                    DatePicker("开始", selection: $from, displayedComponents: .date)
                        .font(.footnote)
                    DatePicker("结束", selection: $to, displayedComponents: .date)
                        .font(.footnote)
                }
            }
            SolidCard(level: 1) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(abs(days))")
                        .font(.system(size: 44, weight: .bold))
                        .foregroundStyle(Theme.accent)
                        .monospacedDigit()
                    Text("天")
                        .font(.title3)
                        .foregroundStyle(Theme.textSecondary)
                    Spacer()
                    Text(days >= 0 ? "往后" : "往前")
                        .font(.footnote)
                        .foregroundStyle(Theme.textTertiary)
                }
            }
        }
    }
}

// MARK: - 倒计时

struct CountdownTool: View {
    @State private var total: Double = 300
    @State private var remaining: Double = 300
    @State private var running = false

    private var display: String {
        let s = Int(remaining.rounded())
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var body: some View {
        VStack(spacing: 20) {
            Text(display)
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()

            HStack(spacing: 10) {
                ForEach([60.0, 300.0, 600.0, 1800.0], id: \.self) { preset in
                    Button {
                        total = preset
                        remaining = preset
                        running = false
                    } label: {
                        Text("\(Int(preset / 60)) 分")
                            .font(.footnote)
                            .foregroundStyle(Int(total) == Int(preset) ? Theme.accent : Theme.textSecondary)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(Theme.surface1)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }

            PrimaryButton(title: running ? "暂停" : "开始") {
                running.toggle()
            }
            Button("重置") {
                remaining = total
                running = false
            }
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            guard running, remaining > 0 else { return }
            remaining = max(0, remaining - 0.1)
            if remaining == 0 {
                running = false
                ToolAlert.fire()
            }
        }
    }
}

// MARK: - 番茄钟

struct PomodoroTool: View {
    @State private var remaining: Double = 25 * 60
    @State private var running = false
    @State private var isBreak = false
    @State private var round = 1

    private var display: String {
        let s = Int(remaining.rounded())
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    var body: some View {
        VStack(spacing: 18) {
            Text(isBreak ? "休息" : "专注")
                .font(.footnote)
                .foregroundStyle(isBreak ? Theme.textSecondary : Theme.accent)
            Text(display)
                .font(.system(size: 64, weight: .bold, design: .rounded))
                .foregroundStyle(Theme.textPrimary)
                .monospacedDigit()
            Text("第 \(round) 轮")
                .font(.caption)
                .foregroundStyle(Theme.textTertiary)
            PrimaryButton(title: running ? "暂停" : "开始") { running.toggle() }
            Button("重置这一轮") {
                remaining = isBreak ? 5 * 60 : 25 * 60
                running = false
            }
            .font(.footnote)
            .foregroundStyle(Theme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .onReceive(Timer.publish(every: 0.1, on: .main, in: .common).autoconnect()) { _ in
            guard running, remaining > 0 else { return }
            remaining = max(0, remaining - 0.1)
            if remaining == 0 {
                if isBreak {
                    round += 1
                }
                isBreak.toggle()
                remaining = isBreak ? 5 * 60 : 25 * 60
                running = false
                ToolAlert.fire()
            }
        }
    }
}

// MARK: - 世界时钟

struct WorldClockTool: View {
    @State private var now = Date()

    private let cities: [(String, String)] = [
        ("北京", "Asia/Shanghai"),
        ("东京", "Asia/Tokyo"),
        ("新加坡", "Asia/Singapore"),
        ("迪拜", "Asia/Dubai"),
        ("伦敦", "Europe/London"),
        ("巴黎", "Europe/Paris"),
        ("纽约", "America/New_York"),
        ("洛杉矶", "America/Los_Angeles")
    ]

    private func timeText(_ tz: String) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm"
        f.timeZone = TimeZone(identifier: tz)
        return f.string(from: now)
    }

    private func dayDiff(_ tz: String) -> String {
        guard let zone = TimeZone(identifier: tz) else { return "" }
        let localOffset = TimeZone.current.secondsFromGMT(for: now)
        let diff = (zone.secondsFromGMT(for: now) - localOffset) / 3600
        if diff == 0 { return "同时区" }
        return diff > 0 ? "+\(diff) 小时" : "\(diff) 小时"
    }

    var body: some View {
        VStack(spacing: 0) {
            ForEach(Array(cities.enumerated()), id: \.offset) { index, city in
                HStack {
                    Text(city.0)
                        .font(.subheadline)
                        .foregroundStyle(Theme.textPrimary)
                    Spacer()
                    Text(dayDiff(city.1))
                        .font(.caption2)
                        .foregroundStyle(Theme.textTertiary)
                    Text(timeText(city.1))
                        .font(.system(.subheadline, design: .monospaced))
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 58, alignment: .trailing)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: 48)
                if index != cities.count - 1 {
                    Divider().overlay(Theme.hairline)
                }
            }
        }
        .background(Theme.surface1)
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        .onReceive(Timer.publish(every: 1, on: .main, in: .common).autoconnect()) { d in
            now = d
        }
    }
}

// MARK: - 设备信息

struct DeviceInfoTool: View {
    private var diskFree: String {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let v = try? url.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
              let free = v.volumeAvailableCapacityForImportantUsage else { return "未知" }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: free)
    }

    private var diskTotal: String {
        let url = URL(fileURLWithPath: NSHomeDirectory())
        guard let v = try? url.resourceValues(forKeys: [.volumeTotalCapacityKey]),
              let total = v.volumeTotalCapacity else { return "未知" }
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: Int64(total))
    }

    var body: some View {
        SolidCard(level: 1) {
            VStack(spacing: 0) {
                DetailRow(label: "机型", value: UIDevice.current.model)
                Divider().overlay(Theme.hairline)
                DetailRow(label: "系统", value: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion)")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "名称", value: UIDevice.current.name)
                Divider().overlay(Theme.hairline)
                DetailRow(label: "处理器核心", value: "\(ProcessInfo.processInfo.processorCount)")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "物理内存", value: "\(ProcessInfo.processInfo.physicalMemory / 1_073_741_824) GB")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "可用空间", value: diskFree)
                Divider().overlay(Theme.hairline)
                DetailRow(label: "总空间", value: diskTotal)
            }
        }
    }
}

// MARK: - 屏幕参数

struct ScreenInfoTool: View {
    var body: some View {
        SolidCard(level: 1) {
            VStack(spacing: 0) {
                DetailRow(label: "逻辑尺寸",
                          value: "\(Int(UIScreen.main.bounds.width)) × \(Int(UIScreen.main.bounds.height)) pt")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "物理像素",
                          value: "\(Int(UIScreen.main.nativeBounds.width)) × \(Int(UIScreen.main.nativeBounds.height))")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "像素密度", value: "\(Int(UIScreen.main.scale))x")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "最大刷新率", value: "\(UIScreen.main.maximumFramesPerSecond) Hz")
                Divider().overlay(Theme.hairline)
                DetailRow(label: "亮度", value: String(format: "%.2f", UIScreen.main.brightness))
            }
        }
    }
}

// MARK: - 取色器

struct ColorPickerTool: View {
    @State private var color = Color(red: 0.16, green: 0.47, blue: 0.94)

    private func components() -> (Int, Int, Int) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        return (Int(r * 255), Int(g * 255), Int(b * 255))
    }

    private var hexText: String {
        let c = components()
        return String(format: "#%02X%02X%02X", c.0, c.1, c.2)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(color)
                .frame(height: 130)
            ColorPicker("调颜色", selection: $color, supportsOpacity: false)
                .font(.footnote)
            VStack(spacing: 0) {
                DetailRow(label: "HEX", value: hexText)
                Divider().overlay(Theme.hairline)
                DetailRow(label: "RGB", value: "\(components().0), \(components().1), \(components().2)")
            }
            .background(Theme.surface1)
            .clipShape(RoundedRectangle(cornerRadius: Theme.radiusCard, style: .continuous))
        }
    }
}

// MARK: - 二维码生成

struct QRGenerateTool: View {
    @State private var text = "https://"
    @State private var image: UIImage?
    @State private var saved = false

    private func generate() {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage else { return }
        let scaled = output.transformed(by: CGAffineTransform(scaleX: 10, y: 10))
        let context = CIContext()
        guard let cg = context.createCGImage(scaled, from: scaled.extent) else { return }
        image = UIImage(cgImage: cg)
        saved = false
    }

    private func save() {
        guard let image = image else { return }
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            guard status == .authorized || status == .limited else { return }
            PHPhotoLibrary.shared().performChanges({
                PHAssetChangeRequest.creationRequestForAsset(from: image)
            }, completionHandler: { ok, _ in
                if ok { DispatchQueue.main.async { saved = true } }
            })
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            ToolEditor(title: "内容", text: $text, minHeight: 90, placeholder: "网址或一段文字")
            PrimaryButton(title: "生成", disabled: text.isEmpty) { generate() }
            if let image = image {
                VStack(spacing: 12) {
                    Image(uiImage: image)
                        .interpolation(.none)
                        .resizable()
                        .scaledToFit()
                        .frame(maxWidth: 240)
                        .padding(12)
                        .background(Color.white)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    PrimaryButton(title: saved ? "已存进相册" : "存到相册") { save() }
                }
                .frame(maxWidth: .infinity)
            }
        }
    }
}

// ============================================================
// 小零件
// ============================================================

struct LabeledField: View {
    let title: String
    @Binding var text: String
    var placeholder: String = ""

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.caption2)
                .foregroundStyle(Theme.textSecondary)
            TextField(placeholder, text: $text)
                .font(.system(.subheadline, design: .monospaced))
                .padding(.horizontal, 12)
                .frame(height: 42)
                .background(Theme.surface1)
                .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
    }
}

struct ChipPicker: View {
    let options: [String]
    @Binding var selection: Int

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(Array(options.enumerated()), id: \.offset) { index, title in
                    Button {
                        selection = index
                    } label: {
                        Text(title)
                            .font(.footnote)
                            .fontWeight(selection == index ? .semibold : .regular)
                            .foregroundStyle(selection == index ? Theme.onAccent : Theme.textSecondary)
                            .padding(.horizontal, 13)
                            .padding(.vertical, 8)
                            .background(selection == index ? Theme.accent : Theme.surface1)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }
}
