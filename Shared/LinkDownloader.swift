import Foundation
import UIKit

// ============================================================
// 链接解析下载引擎
// 流程：剪贴板/粘贴链接 → 识别平台 → 解析页面 → 取无水印直链 → 下载
// 参考 OmniDownloader 的思路，全部逻辑在本机跑，不经过任何自有服务器
// ============================================================

// MARK: - 平台

enum MediaPlatform: String {
    case douyin, kuaishou, xiaohongshu, bilibili
    case tiktok, youtube, twitter, instagram
    case direct, web

    var displayName: String {
        switch self {
        case .douyin: return "抖音"
        case .kuaishou: return "快手"
        case .xiaohongshu: return "小红书"
        case .bilibili: return "哔哩哔哩"
        case .tiktok: return "TikTok"
        case .youtube: return "YouTube"
        case .twitter: return "X"
        case .instagram: return "Instagram"
        case .direct: return "直链"
        case .web: return "网页"
        }
    }

    var symbol: String {
        switch self {
        case .douyin: return "music.note.tv"
        case .kuaishou: return "bolt.horizontal.circle"
        case .xiaohongshu: return "book.closed"
        case .bilibili: return "play.tv"
        case .tiktok: return "waveform"
        case .youtube: return "play.rectangle"
        case .twitter: return "xmark"
        case .instagram: return "camera"
        case .direct: return "link"
        case .web: return "globe"
        }
    }
}

enum MediaKind {
    case video, audio, image, file
}

// MARK: - 解析产物

struct MediaCandidate: Identifiable {
    let id = UUID()
    let url: URL
    let quality: String
    let kind: MediaKind
    let watermarkFree: Bool
    let headers: [String: String]
    let sizeHint: Int64?
}

struct ParsedMedia {
    var platform: MediaPlatform
    var title: String
    var author: String?
    var cover: URL?
    var candidates: [MediaCandidate]
    var note: String?
}

// MARK: - 错误

enum LinkError: LocalizedError {
    case invalidURL
    case emptyInput
    case platformUnsupported(String)
    case resolveFailed(String)
    case noMediaFound
    case http(Int)
    case network(String)
    case cancelled

    var errorDescription: String? {
        switch self {
        case .invalidURL:
            return "这段文字里没找到能打开的链接"
        case .emptyInput:
            return "先粘贴一个分享链接进来"
        case .platformUnsupported(let name):
            return "\(name) 的视频地址带签名，本机解不开"
        case .resolveFailed(let msg):
            return msg
        case .noMediaFound:
            return "页面打开了，但没找到能下载的视频地址"
        case .http(let code):
            return "对方服务器返回 \(code)，可能是链接过期或需要登录"
        case .network(let msg):
            return "网络不通：\(msg)"
        case .cancelled:
            return "已取消"
        }
    }
}

// MARK: - 正则小工具

enum LinkRegex {
    static func first(_ pattern: String, in text: String, group: Int = 1) -> String? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return nil }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let m = re.firstMatch(in: text, options: [], range: range),
              group < m.numberOfRanges,
              let r = Range(m.range(at: group), in: text) else { return nil }
        return String(text[r])
    }

    static func all(_ pattern: String, in text: String, group: Int = 1) -> [String] {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return re.matches(in: text, options: [], range: range).compactMap { m in
            guard group < m.numberOfRanges, let r = Range(m.range(at: group), in: text) else { return nil }
            return String(text[r])
        }
    }

    /// 把 JSON 里转义过的 URL 还原成正常字符串
    static func unescape(_ raw: String) -> String {
        var s = raw
        s = s.replacingOccurrences(of: "\\u002F", with: "/")
        s = s.replacingOccurrences(of: "\\u002f", with: "/")
        s = s.replacingOccurrences(of: "\\u0026", with: "&")
        s = s.replacingOccurrences(of: "\\u003D", with: "=")
        s = s.replacingOccurrences(of: "\\u003d", with: "=")
        s = s.replacingOccurrences(of: "\\u003F", with: "?")
        s = s.replacingOccurrences(of: "\\/", with: "/")
        return s
    }
}

// MARK: - HTTP 基础

enum LinkHTTP {
    static let mobileUA = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"
    static let desktopUA = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/122.0.0.0 Safari/537.36"

    static func request(_ url: URL, headers: [String: String] = [:], method: String = "GET", range: String? = nil) -> URLRequest {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 25)
        req.httpMethod = method
        var h: [String: String] = ["User-Agent": mobileUA, "Accept-Language": "zh-CN,zh;q=0.9,en;q=0.8"]
        for (k, v) in headers { h[k] = v }
        if let range = range { h["Range"] = range }
        for (k, v) in h { req.setValue(v, forHTTPHeaderField: k) }
        return req
    }

    /// 取最终跳转地址（短链展开）
    static func expand(_ url: URL, headers: [String: String] = [:]) async throws -> URL {
        var req = request(url, headers: headers)
        req.setValue("bytes=0-2048", forHTTPHeaderField: "Range")
        do {
            let (_, resp) = try await URLSession.shared.data(for: req)
            if let http = resp as? HTTPURLResponse, http.statusCode >= 400 {
                // 短链服务有时不认 Range，退回普通请求再试一次
                let (_, resp2) = try await URLSession.shared.data(for: request(url, headers: headers))
                if let h2 = resp2 as? HTTPURLResponse, h2.statusCode >= 400 { throw LinkError.http(h2.statusCode) }
                return resp2.url ?? url
            }
            return resp.url ?? url
        } catch let e as LinkError {
            throw e
        } catch {
            throw LinkError.network(error.localizedDescription)
        }
    }

    static func string(_ url: URL, headers: [String: String] = [:]) async throws -> String {
        let (data, resp) = try await URLSession.shared.data(for: request(url, headers: headers))
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { throw LinkError.http(http.statusCode) }
        if let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .isoLatin1) { return s }
        throw LinkError.resolveFailed("页面内容读不出来")
    }

    static func json(_ url: URL, headers: [String: String] = [:]) async throws -> [String: Any] {
        var h = headers
        h["Accept"] = "application/json, text/plain, */*"
        let (data, resp) = try await URLSession.shared.data(for: request(url, headers: h))
        if let http = resp as? HTTPURLResponse, http.statusCode >= 400 { throw LinkError.http(http.statusCode) }
        guard let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw LinkError.resolveFailed("对方返回的不是有效 JSON")
        }
        return obj
    }

    /// 读一下文件大小（拿不到就算了）
    static func size(of url: URL, headers: [String: String] = [:]) async -> Int64? {
        var req = request(url, headers: headers, method: "HEAD")
        req.timeoutInterval = 12
        guard let (_, resp) = try? await URLSession.shared.data(for: req),
              let http = resp as? HTTPURLResponse,
              let len = http.value(forHTTPHeaderField: "Content-Length"),
              let n = Int64(len), n > 0 else { return nil }
        return n
    }
}

// MARK: - 解析器协议

protocol LinkResolver {
    var platform: MediaPlatform { get }
    func canHandle(_ url: URL) -> Bool
    func resolve(_ url: URL) async throws -> ParsedMedia
}

private func host(_ url: URL) -> String {
    (url.host ?? "").lowercased()
}

private func cleanTitle(_ raw: String?, fallback: String) -> String {
    guard var t = raw, !t.isEmpty else { return fallback }
    t = LinkRegex.unescape(t)
    t = t.replacingOccurrences(of: "\\n", with: " ")
    t = t.replacingOccurrences(of: "  ", with: " ")
    t = t.trimmingCharacters(in: .whitespacesAndNewlines)
    if t.count > 60 { t = String(t.prefix(60)) + "…" }
    return t.isEmpty ? fallback : t
}

/// 从 HTML 里把所有像视频 CDN 的地址抓出来（多平台通用兜底）
private func scrapeVideoURLs(in html: String) -> [String] {
    var found: [String] = []
    let patterns = [
        "\"play_addr\"\\s*:\\s*\\{[^}]*?\"url_list\"\\s*:\\s*\\[\\s*\"([^\"]+)\"",
        "\"playAddr\"\\s*:\\s*\"([^\"]+)\"",
        "\"srcNoMark\"\\s*:\\s*\"([^\"]+)\"",
        "\"masterUrl\"\\s*:\\s*\"([^\"]+)\"",
        "\"backupUrls\"\\s*:\\s*\\[\\s*\"([^\"]+)\"",
        "\"photoUrl\"\\s*:\\s*\"([^\"]+)\"",
        "\"urlDefault\"\\s*:\\s*\"([^\"]+)\"",
        "\"video_url\"\\s*:\\s*\"([^\"]+)\"",
        "og:video(?::url)?\"\\s+content=\"([^\"]+)\"",
        "<video[^>]+src=\"([^\"]+)\"",
        "(https?://[^\"'\\s\\\\]+\\.m3u8[^\"'\\s\\\\]*)",
        "(https?://[^\"'\\s\\\\]+\\.mp4[^\"'\\s\\\\]*)"
    ]
    for p in patterns {
        for m in LinkRegex.all(p, in: html) {
            let u = LinkRegex.unescape(m)
            if u.hasPrefix("http"), !found.contains(u) { found.append(u) }
        }
    }
    return found
}

// MARK: - 直链

struct DirectResolver: LinkResolver {
    let platform = MediaPlatform.direct

    static let exts: Set<String> = [
        "mp4", "mov", "m4v", "mkv", "webm", "avi", "ts", "flv", "3gp",
        "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus",
        "gif", "jpg", "jpeg", "png", "heic", "webp",
        "zip", "rar", "7z", "pdf", "txt"
    ]

    func canHandle(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return DirectResolver.exts.contains(ext)
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let ext = url.pathExtension.lowercased()
        let kind: MediaKind
        switch ext {
        case "mp3", "m4a", "aac", "wav", "flac", "ogg", "opus": kind = .audio
        case "gif", "jpg", "jpeg", "png", "heic", "webp": kind = .image
        case "zip", "rar", "7z", "pdf", "txt": kind = .file
        default: kind = .video
        }
        let name = url.lastPathComponent.removingPercentEncoding ?? url.lastPathComponent
        let size = await LinkHTTP.size(of: url)
        return ParsedMedia(
            platform: .direct,
            title: name.isEmpty ? "链接文件.\(ext)" : name,
            author: host(url),
            cover: kind == .image ? url : nil,
            candidates: [MediaCandidate(url: url, quality: ext.uppercased(), kind: kind,
                                        watermarkFree: true, headers: [:], sizeHint: size)],
            note: nil
        )
    }
}

// MARK: - 抖音

struct DouyinResolver: LinkResolver {
    let platform = MediaPlatform.douyin

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("douyin.com") || h.contains("iesdouyin.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let final = try await LinkHTTP.expand(url, headers: ["User-Agent": LinkHTTP.mobileUA])
        let abs = final.absoluteString

        var awemeID = LinkRegex.first("(?:video|note|slides|share/video)/(\\d{6,})", in: abs)
            ?? LinkRegex.first("modal_id=(\\d{6,})", in: abs)
            ?? LinkRegex.first("item_ids=(\\d{6,})", in: abs)
        if awemeID == nil {
            awemeID = LinkRegex.first("(\\d{15,})", in: abs)
        }
        guard let vid = awemeID else { throw LinkError.noMediaFound }

        var title: String?
        var author: String?
        var cover: URL?
        var rawURLs: [String] = []

        // 策略一：iteminfo 接口（不需要登录时能直接拿到 play_addr）
        let api = URL(string: "https://www.iesdouyin.com/web/api/v2/aweme/iteminfo/?item_ids=\(vid)&aid=1128")!
        if let j = try? await LinkHTTP.json(api, headers: ["Referer": "https://www.douyin.com/", "User-Agent": LinkHTTP.mobileUA]),
           let list = j["item_list"] as? [[String: Any]], let item = list.first {
            title = item["desc"] as? String
            if let a = item["author"] as? [String: Any] { author = a["nickname"] as? String }
            if let v = item["video"] as? [String: Any] {
                if let c = v["cover"] as? [String: Any], let l = c["url_list"] as? [String], let f = l.first {
                    cover = URL(string: LinkRegex.unescape(f))
                }
                if let pa = v["play_addr"] as? [String: Any], let l = pa["url_list"] as? [String] {
                    rawURLs.append(contentsOf: l)
                }
            }
        }

        // 策略二：直接解析分享页 HTML
        if rawURLs.isEmpty, let html = try? await LinkHTTP.string(final, headers: ["User-Agent": LinkHTTP.mobileUA]) {
            if title == nil { title = LinkRegex.first("\"desc\"\\s*:\\s*\"([^\"]+)\"", in: html) }
            if author == nil { author = LinkRegex.first("\"nickname\"\\s*:\\s*\"([^\"]+)\"", in: html) }
            if cover == nil, let c = LinkRegex.first("\"cover\"\\s*:\\s*\\{[^}]*?\"url_list\"\\s*:\\s*\\[\\s*\"([^\"]+)\"", in: html) {
                cover = URL(string: LinkRegex.unescape(c))
            }
            rawURLs.append(contentsOf: scrapeVideoURLs(in: html))
        }

        // 去水印：把 playwm 换回 play，并挑 vod 域名
        var candidates: [MediaCandidate] = []
        for raw in rawURLs {
            var s = LinkRegex.unescape(raw)
            let wm = s.contains("playwm") || s.contains("/watermark")
            s = s.replacingOccurrences(of: "playwm", with: "play")
            guard let u = URL(string: s), !candidates.contains(where: { $0.url == u }) else { continue }
            candidates.append(MediaCandidate(
                url: u,
                quality: wm ? "无水印" : "原画",
                kind: .video,
                watermarkFree: true,
                headers: ["Referer": "https://www.douyin.com/", "User-Agent": LinkHTTP.mobileUA],
                sizeHint: nil
            ))
        }

        guard !candidates.isEmpty else {
            throw LinkError.resolveFailed("抖音这个链接解析不出视频地址，多半是分享链接过期了，重新复制一次试试")
        }
        candidates.sort { $0.quality < $1.quality }

        return ParsedMedia(platform: .douyin,
                           title: cleanTitle(title, fallback: "抖音视频 \(vid.prefix(6))"),
                           author: author, cover: cover, candidates: candidates, note: nil)
    }
}

// MARK: - 快手

struct KuaishouResolver: LinkResolver {
    let platform = MediaPlatform.kuaishou

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("kuaishou.com") || h.contains("gifshow.com") || h.contains("chenzhongtech.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let final = try await LinkHTTP.expand(url, headers: ["User-Agent": LinkHTTP.mobileUA])
        let html = try await LinkHTTP.string(final, headers: ["User-Agent": LinkHTTP.mobileUA])

        let title = LinkRegex.first("\"caption\"\\s*:\\s*\"([^\"]+)\"", in: html)
        let author = LinkRegex.first("\"userName\"\\s*:\\s*\"([^\"]+)\"", in: html)
        let coverRaw = LinkRegex.first("\"coverUrl\"\\s*:\\s*\"([^\"]+)\"", in: html)
            ?? LinkRegex.first("\"poster\"\\s*:\\s*\"([^\"]+)\"", in: html)

        var urls = LinkRegex.all("\"srcNoMark\"\\s*:\\s*\"([^\"]+)\"", in: html).map { LinkRegex.unescape($0) }
        urls.append(contentsOf: scrapeVideoURLs(in: html).filter { $0.contains(".mp4") })

        var seen = Set<String>()
        let candidates = urls.compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw) else { return nil }
            seen.insert(raw)
            return MediaCandidate(url: u, quality: "无水印", kind: .video, watermarkFree: true,
                                  headers: ["Referer": "https://www.kuaishou.com/", "User-Agent": LinkHTTP.mobileUA],
                                  sizeHint: nil)
        }
        guard !candidates.isEmpty else { throw LinkError.noMediaFound }

        return ParsedMedia(platform: .kuaishou,
                           title: cleanTitle(title, fallback: "快手视频"),
                           author: author,
                           cover: coverRaw.flatMap { URL(string: LinkRegex.unescape($0)) },
                           candidates: candidates, note: nil)
    }
}

// MARK: - 小红书

struct XiaohongshuResolver: LinkResolver {
    let platform = MediaPlatform.xiaohongshu

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("xiaohongshu.com") || h.contains("xhslink.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let final = try await LinkHTTP.expand(url, headers: ["User-Agent": LinkHTTP.mobileUA])
        let html = try await LinkHTTP.string(final, headers: ["User-Agent": LinkHTTP.mobileUA])

        let title = LinkRegex.first("\"title\"\\s*:\\s*\"([^\"]+)\"", in: html)
            ?? LinkRegex.first("og:title\"\\s+content=\"([^\"]+)\"", in: html)
        let author = LinkRegex.first("\"nickname\"\\s*:\\s*\"([^\"]+)\"", in: html)
        let coverRaw = LinkRegex.first("og:image\"\\s+content=\"([^\"]+)\"", in: html)

        var urls: [String] = []
        urls.append(contentsOf: LinkRegex.all("\"masterUrl\"\\s*:\\s*\"([^\"]+)\"", in: html).map { LinkRegex.unescape($0) })
        urls.append(contentsOf: LinkRegex.all("\"backupUrls\"\\s*:\\s*\\[\\s*\"([^\"]+)\"", in: html).map { LinkRegex.unescape($0) })

        var seen = Set<String>()
        let candidates = urls.compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw) else { return nil }
            seen.insert(raw)
            let isImage = ["jpg", "jpeg", "png", "webp", "heic"].contains(u.pathExtension.lowercased())
            return MediaCandidate(url: u, quality: isImage ? "原图" : "无水印",
                                  kind: isImage ? .image : .video, watermarkFree: true,
                                  headers: ["Referer": "https://www.xiaohongshu.com/", "User-Agent": LinkHTTP.mobileUA],
                                  sizeHint: nil)
        }
        guard !candidates.isEmpty else {
            throw LinkError.resolveFailed("小红书这份笔记解析不出直链，可能需要登录才能看")
        }

        return ParsedMedia(platform: .xiaohongshu,
                           title: cleanTitle(title, fallback: "小红书笔记"),
                           author: author,
                           cover: coverRaw.flatMap { URL(string: LinkRegex.unescape($0)) },
                           candidates: candidates, note: nil)
    }
}

// MARK: - 哔哩哔哩（DASH 分离音视频，后面会自动找音轨）

struct BilibiliResolver: LinkResolver {
    let platform = MediaPlatform.bilibili

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("bilibili.com") || h.contains("b23.tv")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let final = try await LinkHTTP.expand(url, headers: ["User-Agent": LinkHTTP.desktopUA])
        let abs = final.absoluteString
        guard let bvid = LinkRegex.first("(BV[0-9A-Za-z]{10})", in: abs) else {
            throw LinkError.resolveFailed("这不是一个视频页链接（可能是番剧或动态）")
        }

        let ref: [String: String] = ["Referer": "https://www.bilibili.com/", "User-Agent": LinkHTTP.desktopUA]
        let viewURL = URL(string: "https://api.bilibili.com/x/web-interface/view?bvid=\(bvid)")!
        let view = try await LinkHTTP.json(viewURL, headers: ref)
        guard (view["code"] as? Int) == 0, let data = view["data"] as? [String: Any] else {
            let msg = (view["message"] as? String) ?? "接口返回异常"
            throw LinkError.resolveFailed("B 站接口：\(msg)")
        }

        let title = data["title"] as? String
        let author = (data["owner"] as? [String: Any])?["name"] as? String
        let coverRaw = data["pic"] as? String
        var cid = data["cid"] as? Int
        if cid == nil, let pages = data["pages"] as? [[String: Any]], let first = pages.first {
            cid = first["cid"] as? Int
        }
        guard let cidValue = cid else { throw LinkError.noMediaFound }

        let playURL = URL(string: "https://api.bilibili.com/x/player/playurl?bvid=\(bvid)&cid=\(cidValue)&qn=120&fnval=4048&fourk=1")!
        let play = try await LinkHTTP.json(playURL, headers: ref)
        guard (play["code"] as? Int) == 0, let pdata = play["data"] as? [String: Any] else {
            throw LinkError.resolveFailed("B 站播放地址获取失败，登录态不够（大会员内容拿不到）")
        }

        var candidates: [MediaCandidate] = []

        if let dash = pdata["dash"] as? [String: Any] {
            if let videos = dash["video"] as? [[String: Any]] {
                let sorted = videos.sorted { a, b in
                    let ha = (a["height"] as? Int) ?? 0
                    let hb = (b["height"] as? Int) ?? 0
                    if ha != hb { return ha > hb }
                    return ((a["bandwidth"] as? Int) ?? 0) > ((b["bandwidth"] as? Int) ?? 0)
                }
                var seenH = Set<Int>()
                for v in sorted {
                    guard let h = v["height"] as? Int, !seenH.contains(h) else { continue }
                    let raw = (v["baseUrl"] as? String) ?? (v["base_url"] as? String)
                    guard let raw = raw, let u = URL(string: raw) else { continue }
                    seenH.insert(h)
                    candidates.append(MediaCandidate(url: u, quality: "\(h)P", kind: .video,
                                                     watermarkFree: true, headers: ref, sizeHint: nil))
                }
            }
            if let audios = dash["audio"] as? [[String: Any]] {
                let best = audios.max { ((($0["bandwidth"] as? Int) ?? 0)) < ((($1["bandwidth"] as? Int) ?? 0)) }
                if let raw = (best?["baseUrl"] as? String) ?? (best?["base_url"] as? String), let u = URL(string: raw) {
                    candidates.append(MediaCandidate(url: u, quality: "音轨", kind: .audio,
                                                     watermarkFree: true, headers: ref, sizeHint: nil))
                }
            }
        }

        if candidates.isEmpty, let durl = pdata["durl"] as? [[String: Any]] {
            for (i, d) in durl.enumerated() {
                guard let raw = d["url"] as? String, let u = URL(string: raw) else { continue }
                candidates.append(MediaCandidate(url: u, quality: durl.count > 1 ? "分段 \(i + 1)" : "MP4",
                                                 kind: .video, watermarkFree: true, headers: ref, sizeHint: nil))
            }
        }

        guard !candidates.isEmpty else { throw LinkError.noMediaFound }

        return ParsedMedia(platform: .bilibili,
                           title: cleanTitle(title, fallback: "B 站视频 \(bvid)"),
                           author: author,
                           cover: coverRaw.flatMap { URL(string: $0) },
                           candidates: candidates,
                           note: "B 站是音视频分开的，下载时会把音轨一起拿下来，再用转码功能合成")
    }
}

// MARK: - TikTok

struct TikTokResolver: LinkResolver {
    let platform = MediaPlatform.tiktok

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("tiktok.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let final = try await LinkHTTP.expand(url, headers: ["User-Agent": LinkHTTP.mobileUA])

        var title: String?
        var author: String?
        var cover: URL?
        let oembed = URL(string: "https://www.tiktok.com/oembed?url=\(final.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? "")")!
        if let j = try? await LinkHTTP.json(oembed) {
            title = j["title"] as? String
            author = j["author_name"] as? String
            if let t = j["thumbnail_url"] as? String { cover = URL(string: t) }
        }

        var urls: [String] = []
        if let html = try? await LinkHTTP.string(final, headers: ["User-Agent": LinkHTTP.mobileUA]) {
            urls.append(contentsOf: LinkRegex.all("\"playAddr\"\\s*:\\s*\"([^\"]+)\"", in: html).map { LinkRegex.unescape($0) })
            urls.append(contentsOf: scrapeVideoURLs(in: html).filter { $0.contains("tiktok") || $0.contains(".mp4") })
        }

        var seen = Set<String>()
        let candidates = urls.compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw), u.absoluteString.contains("http") else { return nil }
            seen.insert(raw)
            return MediaCandidate(url: u, quality: "无水印", kind: .video, watermarkFree: true,
                                  headers: ["Referer": "https://www.tiktok.com/", "User-Agent": LinkHTTP.mobileUA],
                                  sizeHint: nil)
        }
        guard !candidates.isEmpty else {
            throw LinkError.resolveFailed("TikTok 这个链接取不到直链，可能被地区限制了")
        }

        return ParsedMedia(platform: .tiktok,
                           title: cleanTitle(title, fallback: "TikTok 视频"),
                           author: author, cover: cover, candidates: candidates, note: nil)
    }
}

// MARK: - X（走公开的 vxtwitter 转述接口）

struct TwitterResolver: LinkResolver {
    let platform = MediaPlatform.twitter

    func canHandle(_ url: URL) -> Bool {
        let h = host(url)
        return h.contains("twitter.com") || h == "x.com" || h.hasSuffix(".x.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        guard let id = LinkRegex.first("/status(?:es)?/(\\d+)", in: url.absoluteString) else {
            throw LinkError.noMediaFound
        }
        var title: String?
        var author: String?
        var urls: [String] = []

        for apiHost in ["api.vxtwitter.com", "api.fxtwitter.com"] {
            let api = URL(string: "https://\(apiHost)/i/status/\(id)")!
            guard let j = try? await LinkHTTP.json(api) else { continue }
            let root = (j["tweet"] as? [String: Any]) ?? j
            title = (root["text"] as? String) ?? title
            author = (root["user_name"] as? String) ?? ((root["user"] as? [String: Any])?["screen_name"] as? String) ?? author
            if let media = root["media_extended"] as? [[String: Any]] {
                for m in media {
                    if let u = m["url"] as? String { urls.append(u) }
                }
            }
            if let media = root["media"] as? [String: Any],
               let vids = media["videos"] as? [[String: Any]] {
                for v in vids { if let u = v["url"] as? String { urls.append(u) } }
            }
            if !urls.isEmpty { break }
        }

        var seen = Set<String>()
        let candidates = urls.compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw) else { return nil }
            seen.insert(raw)
            let isVideo = ["mp4", "mov", "m3u8"].contains(u.pathExtension.lowercased()) || raw.contains("video")
            return MediaCandidate(url: u, quality: isVideo ? "原画" : "原图",
                                  kind: isVideo ? .video : .image, watermarkFree: true,
                                  headers: ["Referer": "https://x.com/"], sizeHint: nil)
        }
        guard !candidates.isEmpty else {
            throw LinkError.resolveFailed("这条推文里没有媒体，或者接口暂时不可用")
        }

        return ParsedMedia(platform: .twitter,
                           title: cleanTitle(title, fallback: "X 媒体 \(id)"),
                           author: author.map { "@\($0)" },
                           cover: nil, candidates: candidates, note: nil)
    }
}

// MARK: - Instagram（尽力而为：只抓公开页的 og:video）

struct InstagramResolver: LinkResolver {
    let platform = MediaPlatform.instagram

    func canHandle(_ url: URL) -> Bool {
        host(url).contains("instagram.com")
    }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let html = try await LinkHTTP.string(url, headers: ["User-Agent": LinkHTTP.desktopUA])
        let title = LinkRegex.first("og:title\"\\s+content=\"([^\"]+)\"", in: html)
        let coverRaw = LinkRegex.first("og:image\"\\s+content=\"([^\"]+)\"", in: html)
        let urls = scrapeVideoURLs(in: html)

        var seen = Set<String>()
        let candidates = urls.compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw) else { return nil }
            seen.insert(raw)
            return MediaCandidate(url: u, quality: "原画", kind: .video, watermarkFree: true,
                                  headers: ["Referer": "https://www.instagram.com/", "User-Agent": LinkHTTP.desktopUA],
                                  sizeHint: nil)
        }
        guard !candidates.isEmpty else {
            throw LinkError.resolveFailed("Instagram 不登录取不到直链，这个功能先只对公开帖有效")
        }

        return ParsedMedia(platform: .instagram,
                           title: cleanTitle(title, fallback: "Instagram 视频"),
                           author: nil,
                           cover: coverRaw.flatMap { URL(string: LinkRegex.unescape($0)) },
                           candidates: candidates, note: nil)
    }
}

// MARK: - 通用网页兜底

struct WebResolver: LinkResolver {
    let platform = MediaPlatform.web

    func canHandle(_ url: URL) -> Bool { true }

    func resolve(_ url: URL) async throws -> ParsedMedia {
        let html = try await LinkHTTP.string(url, headers: ["User-Agent": LinkHTTP.mobileUA])
        let title = LinkRegex.first("og:title\"\\s+content=\"([^\"]+)\"", in: html)
            ?? LinkRegex.first("<title[^>]*>([^<]+)</title>", in: html)
        let coverRaw = LinkRegex.first("og:image\"\\s+content=\"([^\"]+)\"", in: html)

        var seen = Set<String>()
        let candidates = scrapeVideoURLs(in: html).compactMap { raw -> MediaCandidate? in
            guard let u = URL(string: raw), !seen.contains(raw) else { return nil }
            seen.insert(raw)
            let isHLS = raw.contains(".m3u8")
            return MediaCandidate(url: u, quality: isHLS ? "HLS 流" : "原画",
                                  kind: .video, watermarkFree: true,
                                  headers: ["Referer": url.absoluteString, "User-Agent": LinkHTTP.mobileUA],
                                  sizeHint: nil)
        }
        guard !candidates.isEmpty else { throw LinkError.noMediaFound }

        return ParsedMedia(platform: .web,
                           title: cleanTitle(title, fallback: host(url)),
                           author: host(url),
                           cover: coverRaw.flatMap { URL(string: LinkRegex.unescape($0)) },
                           candidates: candidates, note: nil)
    }
}

// MARK: - 平台调度

enum LinkResolverRegistry {
    static let resolvers: [LinkResolver] = [
        DirectResolver(),
        DouyinResolver(),
        KuaishouResolver(),
        XiaohongshuResolver(),
        BilibiliResolver(),
        TikTokResolver(),
        TwitterResolver(),
        InstagramResolver()
    ]

    static func resolve(_ url: URL) async throws -> ParsedMedia {
        // 1) 先看是不是直链
        if let direct = resolvers.first(where: { $0.canHandle(url) && $0.platform == .direct }) {
            return try await direct.resolve(url)
        }
        // 2) 平台解析
        if let r = resolvers.first(where: { $0.platform != .direct && $0.canHandle(url) }) {
            return try await r.resolve(url)
        }
        // 3) 通用兜底
        return try await WebResolver().resolve(url)
    }
}

// MARK: - 从一段文字里抠链接

enum LinkExtractor {
    static func url(from text: String) -> URL? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        guard let raw = LinkRegex.first("https?://[^\\s\"'<>，。、）】\\]]+", in: trimmed) else { return nil }
        return URL(string: raw)
    }

    @MainActor
    static func fromClipboard() -> URL? {
        let pb = UIPasteboard.general
        if pb.hasURLs, let u = pb.url, u.scheme?.hasPrefix("http") == true { return u }
        guard pb.hasStrings, let s = pb.string else { return nil }
        return url(from: s)
    }
}

// MARK: - 下载器

final class LinkFileDownloader: NSObject, URLSessionDownloadDelegate, @unchecked Sendable {

    private var continuation: CheckedContinuation<URL, Error>?
    private var session: URLSession?
    private var progressHandler: ((Double) -> Void)?
    private var destination: URL?
    private var moveError: Error?

    func download(_ candidate: MediaCandidate,
                  to destination: URL,
                  progress: @escaping (Double) -> Void) async throws -> URL {
        self.destination = destination
        self.progressHandler = progress

        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 3600
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        let s = URLSession(configuration: config, delegate: self, delegateQueue: queue)
        self.session = s

        var req = LinkHTTP.request(candidate.url, headers: candidate.headers)
        req.setValue("", forHTTPHeaderField: "Accept-Encoding")

        return try await withCheckedThrowingContinuation { (cont: CheckedContinuation<URL, Error>) in
            self.continuation = cont
            let task = s.downloadTask(with: req)
            task.resume()
        }
    }

    func cancel() {
        session?.invalidateAndCancel()
        continuation?.resume(throwing: LinkError.cancelled)
        continuation = nil
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didWriteData bytesWritten: Int64, totalBytesWritten: Int64,
                    totalBytesExpectedToWrite: Int64) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let p = Double(totalBytesWritten) / Double(totalBytesExpectedToWrite)
        progressHandler?(min(max(p, 0), 1))
    }

    func urlSession(_ session: URLSession, downloadTask: URLSessionDownloadTask,
                    didFinishDownloadingTo location: URL) {
        guard let dest = destination else { return }
        do {
            if let http = downloadTask.response as? HTTPURLResponse, http.statusCode >= 400 {
                moveError = LinkError.http(http.statusCode)
                return
            }
            try? FileManager.default.removeItem(at: dest)
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: location, to: dest)
        } catch {
            moveError = LinkError.resolveFailed("存文件失败：\(error.localizedDescription)")
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        session.finishTasksAndInvalidate()
        let cont = continuation
        continuation = nil

        if let e = moveError {
            cont?.resume(throwing: e)
            return
        }
        if let error = error {
            let ns = error as NSError
            if ns.code == NSURLErrorCancelled {
                cont?.resume(throwing: LinkError.cancelled)
            } else {
                cont?.resume(throwing: LinkError.network(error.localizedDescription))
            }
            return
        }
        if let dest = destination, FileManager.default.fileExists(atPath: dest.path) {
            cont?.resume(returning: dest)
        } else {
            cont?.resume(throwing: LinkError.resolveFailed("下载完成但没找到文件"))
        }
    }
}
