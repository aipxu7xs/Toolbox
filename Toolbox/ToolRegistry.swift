import SwiftUI

// ============================================================
// 工具注册表
// 每个工具都带：名字、分类、图标、主色、别名、拼音首字母
// —— 别名和拼音是设计稿点名要的「搜索一等公民」
// ============================================================

enum ToolCategory: String, CaseIterable, Identifiable, Hashable {
    case media, image, text, dev, convert, random, time, device

    var id: String { rawValue }

    var title: String {
        switch self {
        case .media: return "文件处理"
        case .image: return "图片"
        case .text: return "文本"
        case .dev: return "开发"
        case .convert: return "换算"
        case .random: return "随机"
        case .time: return "时间"
        case .device: return "设备"
        }
    }

    var symbol: String {
        switch self {
        case .media: return "folder"
        case .image: return "photo"
        case .text: return "text.alignleft"
        case .dev: return "chevron.left.forwardslash.chevron.right"
        case .convert: return "arrow.left.arrow.right"
        case .random: return "dice"
        case .time: return "clock"
        case .device: return "iphone"
        }
    }
}

struct Tool: Identifiable, Hashable {
    let id: String
    let name: String
    let category: ToolCategory
    let icon: String
    let tint: Color
    let aliases: [String]
    /// 拼音首字母，例如「抛硬币」= pyb
    let pinyin: String
    let summary: String

    static func == (lhs: Tool, rhs: Tool) -> Bool { lhs.id == rhs.id }
    func hash(into hasher: inout Hasher) { hasher.combine(id) }
}

// 图标配色只从这几个里取，不给每个分类单独配色
private enum Tint {
    static let blue = Color(red: 0.16, green: 0.47, blue: 0.94)
    static let teal = Color(red: 0.10, green: 0.60, blue: 0.56)
    static let orange = Color(red: 0.90, green: 0.51, blue: 0.13)
    static let pink = Color(red: 0.85, green: 0.28, blue: 0.48)
    static let purple = Color(red: 0.48, green: 0.36, blue: 0.86)
    static let green = Color(red: 0.24, green: 0.62, blue: 0.30)
    static let gray = Color(red: 0.42, green: 0.45, blue: 0.50)
}

enum ToolRegistry {

    static let all: [Tool] = media + image + text + dev + convert + random + time + device

    static func tool(_ id: String) -> Tool? { all.first { $0.id == id } }

    static func tools(in category: ToolCategory) -> [Tool] {
        all.filter { $0.category == category }
    }

    static var count: Int { all.count }

    // MARK: - 搜索

    /// 结果按「前缀命中 → 包含命中 → 别名命中」排序，首条高亮
    static func search(_ raw: String) -> [Tool] {
        let q = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return [] }
        var scored: [(Tool, Int)] = []
        for t in all {
            var score = 0
            if t.name.lowercased().hasPrefix(q) { score = 100 }
            else if t.name.lowercased().contains(q) { score = 80 }
            if t.pinyin.hasPrefix(q) { score = max(score, 95) }
            else if t.pinyin.contains(q) { score = max(score, 70) }
            for a in t.aliases {
                let al = a.lowercased()
                if al == q { score = max(score, 110) }
                else if al.hasPrefix(q) { score = max(score, 90) }
                else if al.contains(q) { score = max(score, 60) }
            }
            if score == 0, t.summary.lowercased().contains(q) { score = 40 }
            if score > 0 { scored.append((t, score)) }
        }
        return scored.sorted { a, b in
            if a.1 != b.1 { return a.1 > b.1 }
            return a.0.name < b.0.name
        }.map { $0.0 }
    }

    // MARK: - 数据

    private static let media: [Tool] = [
        Tool(id: "video-mp4", name: "视频转 MP4", category: .media, icon: "film",
             tint: Tint.blue, aliases: ["mp4", "video", "zhuanhuan"], pinyin: "spzmp4",
             summary: "MOV / MKV / AVI / FLV / TS / WEBM 全换成能播的 MP4"),
        Tool(id: "audio-extract", name: "提取音频", category: .media, icon: "music.note",
             tint: Tint.pink, aliases: ["mp3", "audio", "yinpin"], pinyin: "tqyp",
             summary: "视频里的声音抽出来，存成 MP3 / M4A / WAV"),
        Tool(id: "video-gif", name: "视频转 GIF", category: .media, icon: "square.on.square",
             tint: Tint.orange, aliases: ["gif", "dongtu"], pinyin: "spzgif",
             summary: "挑一段做成表情包，四档大小、三档帧率"),
        Tool(id: "ringtone", name: "做铃声", category: .media, icon: "bell",
             tint: Tint.orange, aliases: ["ringtone", "lingsheng"], pinyin: "zls",
             summary: "截 30 秒以内，首尾自动淡入淡出"),
        Tool(id: "livephoto", name: "视频转实况照片", category: .media, icon: "circle.dotted",
             tint: Tint.purple, aliases: ["live", "shikuang"], pinyin: "spzshzp",
             summary: "挑一刻，前后各一秒半，存进相册按住会动"),
        Tool(id: "link-download", name: "链接下载", category: .media, icon: "link",
             tint: Tint.teal, aliases: ["url", "download", "xiazai", "douyin"], pinyin: "lxxz",
             summary: "粘贴分享链接，自动解析无水印原片"),
        Tool(id: "unzip", name: "解压缩", category: .media, icon: "archivebox",
             tint: Tint.gray, aliases: ["zip", "rar", "jieya"], pinyin: "yjz",
             summary: "ZIP 解开，中文文件名不乱码"),
        Tool(id: "pdf-make", name: "图片合成 PDF", category: .media, icon: "doc.on.doc",
             tint: Tint.pink, aliases: ["pdf", "hebing"], pinyin: "tpchcpdf",
             summary: "多张照片合成一份 A4 PDF"),
        Tool(id: "image-jpeg", name: "转 JPEG", category: .media, icon: "photo",
             tint: Tint.green, aliases: ["heic", "jpg"], pinyin: "zjpeg",
             summary: "iPhone 的 HEIC 转成谁都能开的 JPEG")
    ]

    private static let image: [Tool] = [
        Tool(id: "image-compress", name: "图片压缩", category: .image, icon: "arrow.down.right.and.arrow.up.left",
             tint: Tint.green, aliases: ["compress", "yasuo"], pinyin: "tpys",
             summary: "按质量压，体积下来画质还在"),
        Tool(id: "image-resize", name: "图片改尺寸", category: .image, icon: "arrow.up.left.and.arrow.down.right",
             tint: Tint.green, aliases: ["resize", "chicun"], pinyin: "tpgcc",
             summary: "按宽高缩放，也可以按比例"),
        Tool(id: "qr-generate", name: "二维码生成", category: .image, icon: "qrcode",
             tint: Tint.purple, aliases: ["qr", "ewm"], pinyin: "ewmsc",
             summary: "文字、链接都行，生成后可存相册"),
        Tool(id: "qr-scan", name: "二维码识别", category: .image, icon: "qrcode.viewfinder",
             tint: Tint.purple, aliases: ["scan", "saoma"], pinyin: "ewmsb",
             summary: "从相册里挑一张，把码里的东西读出来"),
        Tool(id: "color-picker", name: "取色器", category: .image, icon: "eyedropper",
             tint: Tint.pink, aliases: ["color", "quse"], pinyin: "qsq",
             summary: "调一个颜色，给出 HEX / RGB / HSL")
    ]

    private static let text: [Tool] = [
        Tool(id: "text-count", name: "字数统计", category: .text, icon: "textformat.abc",
             tint: Tint.gray, aliases: ["count", "zishu"], pinyin: "zstj",
             summary: "字数、行数、词数、中文字数分别算"),
        Tool(id: "text-case", name: "大小写转换", category: .text, icon: "textformat",
             tint: Tint.gray, aliases: ["case", "daxie"], pinyin: "dxzh",
             summary: "全大写 / 全小写 / 首字母大写 / 句首大写"),
        Tool(id: "text-dedupe", name: "行去重", category: .text, icon: "line.3.horizontal.decrease",
             tint: Tint.gray, aliases: ["dedupe", "quchong"], pinyin: "xqc",
             summary: "重复的整行只留一条，顺序不变"),
        Tool(id: "text-sort", name: "行排序", category: .text, icon: "arrow.up.arrow.down",
             tint: Tint.gray, aliases: ["sort", "paixu"], pinyin: "xpx",
             summary: "升序 / 降序 / 按长度 / 打乱"),
        Tool(id: "text-reverse", name: "反转文本", category: .text, icon: "arrow.left.arrow.right",
             tint: Tint.gray, aliases: ["reverse", "fanzhuan"], pinyin: "fzwb",
             summary: "整段倒过来，或者每行单独倒"),
        Tool(id: "text-lineno", name: "加行号", category: .text, icon: "list.number",
             tint: Tint.gray, aliases: ["lineno", "hanghao"], pinyin: "jhh",
             summary: "每行前面挂个序号，方便对稿"),
        Tool(id: "text-trim", name: "清理空行空格", category: .text, icon: "scissors",
             tint: Tint.gray, aliases: ["trim", "konghang"], pinyin: "qlkhkg",
             summary: "去掉多余空行、首尾空格、连续空格"),
        Tool(id: "regex-replace", name: "正则替换", category: .text, icon: "asterisk",
             tint: Tint.gray, aliases: ["regex", "zhengze"], pinyin: "zcth",
             summary: "写个正则，批量替换掉")
    ]

    private static let dev: [Tool] = [
        Tool(id: "base64", name: "Base64 编解码", category: .dev, icon: "chevron.left.slash.chevron.right",
             tint: Tint.blue, aliases: ["base64", "b64"], pinyin: "base64",
             summary: "文本和 Base64 互转，支持 URL 安全字符集"),
        Tool(id: "url-codec", name: "URL 编解码", category: .dev, icon: "link.badge.plus",
             tint: Tint.blue, aliases: ["url", "urlencode"], pinyin: "urlbm",
             summary: "百分号编码和解码，中文链接不乱"),
        Tool(id: "hash", name: "哈希计算", category: .dev, icon: "number",
             tint: Tint.blue, aliases: ["md5", "sha", "hash"], pinyin: "hxjs",
             summary: "MD5 / SHA1 / SHA256 / SHA512 一次全给"),
        Tool(id: "uuid", name: "UUID 生成", category: .dev, icon: "barcode",
             tint: Tint.blue, aliases: ["uuid", "guid"], pinyin: "uuid",
             summary: "一次生成多条，大小写可选"),
        Tool(id: "json-format", name: "JSON 格式化", category: .dev, icon: "curlybraces",
             tint: Tint.blue, aliases: ["json"], pinyin: "json",
             summary: "压成一行或展开成缩进，顺便校验"),
        Tool(id: "base-convert", name: "进制转换", category: .dev, icon: "number.square",
             tint: Tint.blue, aliases: ["hex", "bin", "jinzhi"], pinyin: "jzzh",
             summary: "二 / 八 / 十 / 十六进制互转"),
        Tool(id: "html-escape", name: "HTML 转义", category: .dev, icon: "chevron.left.forwardslash.chevron.right",
             tint: Tint.blue, aliases: ["html", "escape"], pinyin: "htmlzy",
             summary: "把 & < > 这些换成实体，或者反过来"),
        Tool(id: "timestamp", name: "时间戳转换", category: .dev, icon: "clock.badge.checkmark",
             tint: Tint.blue, aliases: ["timestamp", "unix"], pinyin: "sjjzh",
             summary: "秒 / 毫秒和具体时间互转")
    ]

    private static let convert: [Tool] = [
        Tool(id: "conv-length", name: "长度换算", category: .convert, icon: "ruler",
             tint: Tint.teal, aliases: ["length", "changdu"], pinyin: "cdhs",
             summary: "米 / 千米 / 英里 / 英尺 / 英寸 / 尺"),
        Tool(id: "conv-weight", name: "重量换算", category: .convert, icon: "scalemass",
             tint: Tint.teal, aliases: ["weight", "zhongliang"], pinyin: "zlhs",
             summary: "克 / 千克 / 斤 / 磅 / 盎司"),
        Tool(id: "conv-area", name: "面积换算", category: .convert, icon: "square.dashed",
             tint: Tint.teal, aliases: ["area", "mianji"], pinyin: "mjhs",
             summary: "平方米 / 亩 / 公顷 / 平方英尺"),
        Tool(id: "conv-volume", name: "体积换算", category: .convert, icon: "cube",
             tint: Tint.teal, aliases: ["volume", "tiji"], pinyin: "tjhs",
             summary: "毫升 / 升 / 立方米 / 加仑"),
        Tool(id: "conv-speed", name: "速度换算", category: .convert, icon: "speedometer",
             tint: Tint.teal, aliases: ["speed", "sudu"], pinyin: "sdhs",
             summary: "时速 / 米每秒 / 节 / 马赫"),
        Tool(id: "conv-temperature", name: "温度换算", category: .convert, icon: "thermometer",
             tint: Tint.teal, aliases: ["temperature", "wendu"], pinyin: "wdhs",
             summary: "摄氏 / 华氏 / 开尔文"),
        Tool(id: "conv-storage", name: "存储换算", category: .convert, icon: "externaldrive",
             tint: Tint.teal, aliases: ["storage", "cunchu"], pinyin: "cchs",
             summary: "B / KB / MB / GB / TB，分 1024 和 1000"),
        Tool(id: "conv-time", name: "时间换算", category: .convert, icon: "hourglass",
             tint: Tint.teal, aliases: ["duration", "shijian"], pinyin: "sjhs",
             summary: "秒 / 分 / 时 / 天 / 周 / 年")
    ]

    private static let random: [Tool] = [
        Tool(id: "rnd-number", name: "随机数", category: .random, icon: "number.circle",
             tint: Tint.purple, aliases: ["random", "suijishu"], pinyin: "sjs",
             summary: "给定范围随机取，可一次取多个且不重复"),
        Tool(id: "rnd-password", name: "随机密码", category: .random, icon: "key",
             tint: Tint.purple, aliases: ["password", "mima"], pinyin: "sjmm",
             summary: "长度和字符集自己定，避开易混字符"),
        Tool(id: "rnd-coin", name: "抛硬币", category: .random, icon: "circle.circle",
             tint: Tint.purple, aliases: ["coin", "toss", "pyb", "yingbi"], pinyin: "pyb",
             summary: "正面还是反面，一按就出"),
        Tool(id: "rnd-dice", name: "掷骰子", category: .random, icon: "dice",
             tint: Tint.purple, aliases: ["dice", "touzi"], pinyin: "zzz",
             summary: "几颗、几面随你设"),
        Tool(id: "rnd-pick", name: "抽签", category: .random, icon: "hand.point.up",
             tint: Tint.purple, aliases: ["pick", "chouqian"], pinyin: "cq",
             summary: "填几个选项，随机挑一个出来"),
        Tool(id: "rnd-color", name: "随机颜色", category: .random, icon: "paintpalette",
             tint: Tint.purple, aliases: ["color", "yanse"], pinyin: "sjys",
             summary: "随便摇一个色，附带 HEX 和 RGB")
    ]

    private static let time: [Tool] = [
        Tool(id: "date-diff", name: "日期相差", category: .time, icon: "calendar",
             tint: Tint.orange, aliases: ["datediff", "xiangcha"], pinyin: "rqxc",
             summary: "两个日子差多少天，含不含今天可选"),
        Tool(id: "countdown", name: "倒计时", category: .time, icon: "timer",
             tint: Tint.orange, aliases: ["countdown", "daojishi"], pinyin: "djs",
             summary: "设个时长开始走，到点响一声"),
        Tool(id: "pomodoro", name: "番茄钟", category: .time, icon: "circle.dashed",
             tint: Tint.orange, aliases: ["pomodoro", "fanqie"], pinyin: "fqz",
             summary: "25 分钟专注 + 5 分钟休息，自动轮"),
        Tool(id: "worldclock", name: "世界时钟", category: .time, icon: "globe",
             tint: Tint.orange, aliases: ["worldclock", "shijieshizhong"], pinyin: "sjsz",
             summary: "几个常用城市现在几点")
    ]

    private static let device: [Tool] = [
        Tool(id: "device-info", name: "设备信息", category: .device, icon: "iphone",
             tint: Tint.gray, aliases: ["device", "shebei"], pinyin: "sbxx",
             summary: "机型、系统版本、存储余量、内存"),
        Tool(id: "screen-info", name: "屏幕参数", category: .device, icon: "rectangle.on.rectangle",
             tint: Tint.gray, aliases: ["screen", "pingmu"], pinyin: "pmcs",
             summary: "分辨率、像素密度、刷新率、安全区")
    ]
}
