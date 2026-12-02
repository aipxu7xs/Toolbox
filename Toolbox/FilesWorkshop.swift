import SwiftUI
import PhotosUI
import UIKit

// ============================================================
// 文件与图片工坊
// 上面是图片批处理（真压、真算体积），中间 ZIP，下面二维码和取色器
// ============================================================

struct FilesWorkshopView: View {
    @State private var pickerItems: [PhotosPickerItem] = []
    @State private var images: [UIImage] = []
    @State private var quality: Double = 0.8
    @State private var originalBytes: Int = 0
    @State private var compressedBytes: Int = 0
    @State private var busy = false
    @State private var message = ""
    @State private var color: Color = Color(red: 0.19, green: 0.82, blue: 0.60)

    private var ratioText: String {
        guard originalBytes > 0, compressedBytes > 0 else { return "选几张照片试试" }
        let saved = 1 - Double(compressedBytes) / Double(originalBytes)
        return "\(sizeText(originalBytes)) → \(sizeText(compressedBytes))　(-\(Int(saved * 100))%)"
    }

    var body: some View {
        ZStack {
            AppBackground()
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    sandboxPill
                    batchCard
                    zipCard
                    HStack(alignment: .top, spacing: Theme.cardGap) {
                        qrCard
                        colorCard
                    }
                }
                .padding(.horizontal, Theme.pageMargin)
                .padding(.top, 8)
                .padding(.bottom, 40)
            }
        }
        .navigationTitle("文件与图片")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItems) { _, newItems in
            guard !newItems.isEmpty else { return }
            pickerItems = []
            Task { await load(newItems) }
        }
    }

    private var sandboxPill: some View {
        HStack {
            Text("沙盒目录可见")
                .font(.caption)
                .foregroundStyle(Theme.textSecondary)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Theme.accentSoft)
                .clipShape(Capsule())
            Spacer()
        }
    }

    // MARK: 图片批处理

    private var batchCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("图片批处理工坊")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.textPrimary)
                        Text(ratioText)
                            .font(.caption)
                            .foregroundStyle(Theme.textSecondary)
                            .monospacedDigit()
                    }
                    Spacer(minLength: 8)
                    PhotosPicker(selection: $pickerItems,
                                 maxSelectionCount: 20,
                                 matching: .images) {
                        Text(images.isEmpty ? "选照片" : "换一批")
                            .font(.caption)
                            .fontWeight(.medium)
                            .foregroundStyle(Theme.onAccent)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Theme.accent)
                            .clipShape(Capsule())
                    }
                }

                if let first = images.first {
                    HStack(spacing: 10) {
                        Image(uiImage: first)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 66, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                        Image(systemName: "arrow.right")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(Theme.textTertiary)
                        Image(uiImage: first)
                            .resizable()
                            .scaledToFill()
                            .frame(width: 66, height: 46)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .opacity(0.65)
                            .overlay(
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .stroke(Theme.accent.opacity(0.5), lineWidth: 1)
                            )
                        Spacer(minLength: 0)
                        if images.count > 1 {
                            Text("共 \(images.count) 张")
                                .font(.caption2)
                                .foregroundStyle(Theme.textTertiary)
                        }
                    }
                }

                HStack(spacing: 10) {
                    Text("质量 \(Int(quality * 100))%")
                        .font(.caption)
                        .foregroundStyle(Theme.textSecondary)
                        .frame(width: 62, alignment: .leading)
                        .monospacedDigit()
                    Slider(value: $quality, in: 0.2...0.95, step: 0.05, onEditingChanged: { _ in
                        recompute()
                    })
                    .tint(Theme.accent)
                }

                FlowLayout(spacing: 8, rowSpacing: 8) {
                    Button {
                        compressAll()
                    } label: {
                        chipLabel("立即压缩", on: !images.isEmpty)
                    }
                    .buttonStyle(.plain)
                    .disabled(images.isEmpty || busy)

                    ToolLink(id: "image-resize") {
                        chipLabel("改尺寸", on: false)
                    }
                    .buttonStyle(.plain)

                    ToolLink(id: "image-jpeg") {
                        chipLabel("转 JPEG（≤20）", on: false)
                    }
                    .buttonStyle(.plain)

                    ToolLink(id: "pdf-make") {
                        chipLabel("合成 PDF", on: false)
                    }
                    .buttonStyle(.plain)
                }

                if !message.isEmpty {
                    Text(message)
                        .font(.caption2)
                        .foregroundStyle(Theme.textSecondary)
                }
            }
        }
    }

    private func chipLabel(_ title: String, on: Bool) -> some View {
        Text(title)
            .font(.footnote)
            .foregroundStyle(on ? Theme.onAccent : Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(on ? Theme.accent : Theme.surfaceSunken)
            .clipShape(Capsule())
    }

    // MARK: ZIP

    private var zipCard: some View {
        ToolLink(id: "unzip") {
            Card {
                HStack(spacing: 12) {
                    Image(systemName: "doc.zipper")
                        .font(.system(size: 20, weight: .semibold))
                        .foregroundStyle(Theme.accent)
                        .frame(width: 40, height: 40)
                        .background(Theme.accentSoft)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    VStack(alignment: .leading, spacing: 3) {
                        Text("ZIP 解压缩")
                            .font(.subheadline)
                            .fontWeight(.semibold)
                            .foregroundStyle(Theme.textPrimary)
                        Text("中文 GB18030 防乱码 · 路径穿越防护")
                            .font(.caption2)
                            .foregroundStyle(Theme.textSecondary)
                    }
                    Spacer(minLength: 6)
                    Text("选 ZIP")
                        .font(.caption)
                        .fontWeight(.medium)
                        .foregroundStyle(Theme.onAccent)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Theme.accent)
                        .clipShape(Capsule())
                }
            }
        }
        .buttonStyle(.plain)
    }

    // MARK: 二维码

    private var qrCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("二维码")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.textPrimary)
                HStack(spacing: 10) {
                    qrMini
                    Spacer(minLength: 0)
                }
                HStack(spacing: 8) {
                    ToolLink(id: "qr-generate") {
                        smallChip("生成")
                    }
                    .buttonStyle(.plain)
                    ToolLink(id: "qr-scan") {
                        smallChip("识别")
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var qrMini: some View {
        Image(systemName: "qrcode")
            .font(.system(size: 52, weight: .regular))
            .foregroundStyle(Theme.accent)
            .frame(width: 76, height: 76)
            .background(Theme.accentSoft)
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    // MARK: 取色器

    private var colorCard: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("取色器")
                    .font(.subheadline)
                    .fontWeight(.semibold)
                    .foregroundStyle(Theme.textPrimary)
                ColorPicker("", selection: $color, supportsOpacity: false)
                    .labelsHidden()
                    .frame(maxWidth: .infinity, alignment: .center)
                VStack(alignment: .leading, spacing: 2) {
                    Text(hexText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(Theme.textPrimary)
                    Text("RGB \(rgbText)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(Theme.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
        }
    }

    private func smallChip(_ title: String) -> some View {
        Text(title)
            .font(.caption)
            .foregroundStyle(Theme.textPrimary)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .background(Theme.surfaceSunken)
            .clipShape(Capsule())
    }

    // MARK: 逻辑

    private var hexText: String {
        let c = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return String(format: "#%02X%02X%02X", Int(r * 255), Int(g * 255), Int(b * 255))
    }

    private var rgbText: String {
        let c = UIColor(color)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        return "\(Int(r * 255)), \(Int(g * 255)), \(Int(b * 255))"
    }

    private func sizeText(_ bytes: Int) -> String {
        let f = ByteCountFormatter()
        f.countStyle = .file
        return f.string(fromByteCount: Int64(bytes))
    }

    private func load(_ items: [PhotosPickerItem]) async {
        var loaded: [UIImage] = []
        var original = 0
        for item in items {
            if let data = try? await item.loadTransferable(type: Data.self),
               let img = UIImage(data: data) {
                loaded.append(img)
                original += data.count
            }
        }
        let q = quality
        let compressed = loaded.reduce(0) { sum, img in
            sum + (img.jpegData(compressionQuality: q)?.count ?? 0)
        }
        await MainActor.run {
            images = loaded
            originalBytes = original
            compressedBytes = compressed
            message = loaded.isEmpty ? "这些照片读不出来，换一批试试" : ""
        }
    }

    private func recompute() {
        guard !images.isEmpty else { return }
        let q = quality
        compressedBytes = images.reduce(0) { sum, img in
            sum + (img.jpegData(compressionQuality: q)?.count ?? 0)
        }
    }

    private func compressAll() {
        guard !images.isEmpty else { return }
        busy = true
        let q = quality
        let list = images
        Task {
            var total = 0
            var saved = 0
            let fm = FileManager.default
            let dir = fm.urls(for: .documentDirectory, in: .userDomainMask)[0]
            for (i, img) in list.enumerated() {
                guard let data = img.jpegData(compressionQuality: q) else { continue }
                let url = dir.appendingPathComponent("compressed-\(Int(Date().timeIntervalSince1970))-\(i + 1).jpg")
                try? data.write(to: url)
                total += data.count
                saved += 1
            }
            await MainActor.run {
                busy = false
                compressedBytes = total
                message = saved > 0
                    ? "已压缩 \(saved) 张，\(sizeText(total))，存在「文件」的百宝箱目录里"
                    : "压缩失败，换一张图试试"
            }
        }
    }
}
