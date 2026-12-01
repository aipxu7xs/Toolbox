import Foundation
import Compression

// ============================================================
// 压缩包解压引擎：自己解析 ZIP（中央目录 + deflate），不依赖第三方库
// 支持：store / deflate，目录结构，UTF-8 与 GBK 文件名
// ============================================================

enum ArchiveError: LocalizedError {
    case notAZip
    case zip64Unsupported
    case encrypted
    case unsupportedMethod(Int)
    case corrupt(String)
    case writeFailed(String)

    var errorDescription: String? {
        switch self {
        case .notAZip:
            return "这不是一个 ZIP 文件（RAR / 7z 暂时解不开）"
        case .zip64Unsupported:
            return "这个包是 ZIP64 格式，体积超大，暂时不支持"
        case .encrypted:
            return "这个包设了密码，本机解不开"
        case .unsupportedMethod(let m):
            return "这个包用了不常见的压缩算法（\(m)），解不开"
        case .corrupt(let m):
            return "文件结构坏了：\(m)"
        case .writeFailed(let m):
            return "写文件失败：\(m)"
        }
    }
}

struct ArchiveEntry {
    let path: String
    let isDirectory: Bool
    let compressedSize: Int
    let uncompressedSize: Int
    let method: Int
    let localHeaderOffset: Int
}

struct ArchiveResult {
    let directory: URL
    let fileCount: Int
    let totalBytes: Int64
    let entries: [URL]
}

enum ArchiveEngine {

    // MARK: - 入口

    static func extract(zip url: URL, progress: ((Double) -> Void)? = nil) throws -> ArchiveResult {
        let data = try Data(contentsOf: url, options: .mappedIfSafe)
        let entries = try readCentralDirectory(data)
        guard !entries.isEmpty else { throw ArchiveError.corrupt("没有找到任何文件") }

        let baseName = url.deletingPathExtension().lastPathComponent
        let root = outputDir().appendingPathComponent(safeName(baseName), isDirectory: true)
        try? FileManager.default.removeItem(at: root)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)

        var written: [URL] = []
        var total: Int64 = 0
        let files = entries.filter { !$0.isDirectory }

        for (i, entry) in files.enumerated() {
            let dest = try safeDestination(root: root, path: entry.path)
            try FileManager.default.createDirectory(at: dest.deletingLastPathComponent(),
                                                    withIntermediateDirectories: true)
            let payload = try extractPayload(of: entry, from: data)
            try payload.write(to: dest, options: .atomic)
            written.append(dest)
            total += Int64(payload.count)
            progress?(Double(i + 1) / Double(max(files.count, 1)))
        }

        // 空目录也建出来
        for entry in entries where entry.isDirectory {
            if let d = try? safeDestination(root: root, path: entry.path) {
                try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
            }
        }

        return ArchiveResult(directory: root, fileCount: written.count, totalBytes: total, entries: written)
    }

    // MARK: - 中央目录

    private static func readCentralDirectory(_ data: Data) throws -> [ArchiveEntry] {
        guard data.count > 22 else { throw ArchiveError.notAZip }

        // EOCD 签名 0x06054b50，从尾部往前找（注释最长 65535）
        let maxBack = min(data.count, 65557)
        var eocd = -1
        var i = data.count - 22
        let lowerBound = data.count - maxBack
        while i >= max(0, lowerBound) {
            if data[i] == 0x50, data[i + 1] == 0x4B, data[i + 2] == 0x05, data[i + 3] == 0x06 {
                eocd = i
                break
            }
            i -= 1
        }
        guard eocd >= 0 else { throw ArchiveError.notAZip }

        let count = Int(readU16(data, eocd + 10))
        let cdOffset = Int(readU32(data, eocd + 16))
        guard cdOffset > 0, cdOffset < data.count else { throw ArchiveError.corrupt("中央目录位置不对") }

        var entries: [ArchiveEntry] = []
        var p = cdOffset
        for _ in 0..<count {
            guard p + 46 <= data.count,
                  data[p] == 0x50, data[p + 1] == 0x4B, data[p + 2] == 0x01, data[p + 3] == 0x02 else {
                throw ArchiveError.corrupt("中央目录条目读不下去")
            }
            let flags = Int(readU16(data, p + 8))
            let method = Int(readU16(data, p + 10))
            let compSize = Int(readU32(data, p + 20))
            let rawSize = Int(readU32(data, p + 24))
            let nameLen = Int(readU16(data, p + 28))
            let extraLen = Int(readU16(data, p + 30))
            let commentLen = Int(readU16(data, p + 32))
            let localOffset = Int(readU32(data, p + 42))

            guard p + 46 + nameLen <= data.count else { throw ArchiveError.corrupt("文件名越界") }
            let nameData = data.subdata(in: (p + 46)..<(p + 46 + nameLen))
            var name = decodeName(nameData, utf8Flag: (flags & 0x800) != 0)

            if compSize == 0xFFFF_FFFF || rawSize == 0xFFFF_FFFF || localOffset == 0xFFFF_FFFF {
                throw ArchiveError.zip64Unsupported
            }
            if (flags & 0x1) != 0 { throw ArchiveError.encrypted }

            name = name.replacingOccurrences(of: "\\", with: "/")
            let isDir = name.hasSuffix("/") || name.hasSuffix("\\")
            if !name.isEmpty {
                entries.append(ArchiveEntry(path: name,
                                            isDirectory: isDir,
                                            compressedSize: compSize,
                                            uncompressedSize: rawSize,
                                            method: method,
                                            localHeaderOffset: localOffset))
            }
            p += 46 + nameLen + extraLen + commentLen
        }
        return entries
    }

    // MARK: - 单个条目数据

    private static func extractPayload(of entry: ArchiveEntry, from data: Data) throws -> Data {
        let lh = entry.localHeaderOffset
        guard lh + 30 <= data.count,
              data[lh] == 0x50, data[lh + 1] == 0x4B, data[lh + 2] == 0x03, data[lh + 3] == 0x04 else {
            throw ArchiveError.corrupt("本地文件头找不到：\(entry.path)")
        }
        let nameLen = Int(readU16(data, lh + 26))
        let extraLen = Int(readU16(data, lh + 28))
        let start = lh + 30 + nameLen + extraLen
        let end = start + entry.compressedSize
        guard end <= data.count else { throw ArchiveError.corrupt("数据被截断：\(entry.path)") }
        let raw = data.subdata(in: start..<end)

        switch entry.method {
        case 0:
            return raw
        case 8:
            return try inflate(raw, expected: entry.uncompressedSize, name: entry.path)
        default:
            throw ArchiveError.unsupportedMethod(entry.method)
        }
    }

    /// ZIP 的 deflate 是裸 deflate，正好对应 COMPRESSION_ZLIB
    private static func inflate(_ data: Data, expected: Int, name: String) throws -> Data {
        if expected == 0 { return Data() }
        var out = [UInt8](repeating: 0, count: expected)
        let produced = data.withUnsafeBytes { (src: UnsafeRawBufferPointer) -> Int in
            guard let base = src.bindMemory(to: UInt8.self).baseAddress else { return 0 }
            return compression_decode_buffer(&out, expected, base, data.count, nil, COMPRESSION_ZLIB)
        }
        guard produced > 0 else { throw ArchiveError.corrupt("解压失败：\(name)") }
        return Data(out.prefix(produced))
    }

    // MARK: - 工具

    private static func readU16(_ d: Data, _ o: Int) -> UInt16 {
        guard o + 1 < d.count else { return 0 }
        return UInt16(d[o]) | (UInt16(d[o + 1]) << 8)
    }

    private static func readU32(_ d: Data, _ o: Int) -> UInt32 {
        guard o + 3 < d.count else { return 0 }
        return UInt32(d[o]) | (UInt32(d[o + 1]) << 8) | (UInt32(d[o + 2]) << 16) | (UInt32(d[o + 3]) << 24)
    }

    private static func decodeName(_ data: Data, utf8Flag: Bool) -> String {
        if utf8Flag, let s = String(data: data, encoding: .utf8) { return s }
        if let s = String(data: data, encoding: .utf8) { return s }
        // 国产压缩包常见 GBK 文件名
        let gbk = CFStringConvertEncodingToNSStringEncoding(CFStringEncoding(CFStringEncodings.GB_18030_2000.rawValue))
        if let s = String(data: data, encoding: String.Encoding(rawValue: gbk)) { return s }
        return String(decoding: data, as: UTF8.self)
    }

    private static func safeName(_ s: String) -> String {
        let t = s.replacingOccurrences(of: "/", with: "-").trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "解压结果" : t
    }

    /// 防目录穿越：解出来的东西必须落在 root 里面
    private static func safeDestination(root: URL, path: String) throws -> URL {
        let parts = path.split(separator: "/").filter { $0 != "." && $0 != ".." }
        guard !parts.isEmpty else { throw ArchiveError.corrupt("空路径") }
        var url = root
        for p in parts { url.appendPathComponent(String(p)) }
        let rootPath = root.standardizedFileURL.path
        let destPath = url.standardizedFileURL.path
        guard destPath.hasPrefix(rootPath) else { throw ArchiveError.corrupt("路径越界：\(path)") }
        return url
    }

    static func outputDir() -> URL {
        let dir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Unzipped", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }
}
