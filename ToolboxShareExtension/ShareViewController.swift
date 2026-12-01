import Photos
import UIKit
import UniformTypeIdentifiers

/// 分享扩展：从其他 App 分享一个视频进来，自动按默认模式转换，完成后存入相册。
/// 只处理第一个文件；多个文件时只转第一个并在界面上说明。
/// 注意：扩展里不能用 UIApplication.shared，这里只用 extensionContext。
final class ShareViewController: UIViewController {

    private let statusLabel = UILabel()
    private let progressView = UIProgressView(progressViewStyle: .default)
    private let doneButton = UIButton(type: .system)
    private let cancelButton = UIButton(type: .system)
    private let engine = ConversionEngine()

    override func viewDidLoad() {
        super.viewDidLoad()
        setupUI()
        startConversion()
    }

    // MARK: - 界面

    private func setupUI() {
        view.backgroundColor = .systemBackground

        statusLabel.text = "正在准备…"
        statusLabel.numberOfLines = 0
        statusLabel.textAlignment = .center

        progressView.progress = 0

        doneButton.setTitle("完成", for: .normal)
        doneButton.addTarget(self, action: #selector(doneTapped), for: .touchUpInside)
        doneButton.isHidden = true

        cancelButton.setTitle("取消", for: .normal)
        cancelButton.addTarget(self, action: #selector(cancelTapped), for: .touchUpInside)

        let stack = UIStackView(arrangedSubviews: [statusLabel, progressView, doneButton, cancelButton])
        stack.axis = .vertical
        stack.spacing = 16
        stack.alignment = .center
        stack.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(stack)
        NSLayoutConstraint.activate([
            stack.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 24),
            stack.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -24),
            stack.centerYAnchor.constraint(equalTo: view.centerYAnchor)
        ])
        statusLabel.widthAnchor.constraint(equalTo: stack.widthAnchor).isActive = true
    }

    @objc private func doneTapped() {
        extensionContext?.completeRequest(returningItems: nil)
    }

    @objc private func cancelTapped() {
        engine.cancel()
        extensionContext?.cancelRequest(withError: NSError(
            domain: "Remux",
            code: -1,
            userInfo: [NSLocalizedDescriptionKey: "已取消"]
        ))
    }

    // MARK: - 取分享来的文件

    private func startConversion() {
        let providers = extensionContext?.inputItems
            .compactMap { $0 as? NSExtensionItem }
            .flatMap { $0.attachments ?? [] } ?? []
        guard let provider = providers.first else {
            showResult("没有收到可转换的视频")
            return
        }
        if providers.count > 1 {
            statusLabel.text = "收到多个文件，只转换第一个"
        }
        loadVideoURL(from: provider)
    }

    private func loadVideoURL(from provider: NSItemProvider) {
        let movieType = UTType.movie.identifier
        if provider.hasItemConformingToTypeIdentifier(movieType) {
            provider.loadItem(forTypeIdentifier: movieType, options: nil) { [weak self] item, error in
                self?.handleLoadedItem(item, error: error)
            }
        } else if provider.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) {
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { [weak self] item, error in
                self?.handleLoadedItem(item, error: error)
            }
        } else {
            showResult("这个文件不是视频，无法转换")
        }
    }

    private func handleLoadedItem(_ item: NSSecureCoding?, error: Error?) {
        if let error {
            showResult(error.localizedDescription)
            return
        }
        guard let url = item as? URL else {
            showResult("读取视频文件失败")
            return
        }
        Task { [weak self] in
            await self?.convertAndSave(sourceURL: url)
        }
    }

    // MARK: - 转换并存入相册

    private func convertAndSave(sourceURL: URL) async {
        let stagedURL: URL
        do {
            stagedURL = try stageIntoTempDirectory(sourceURL)
        } catch {
            showResult("复制文件失败：\(error.localizedDescription)")
            return
        }

        updateStatus("正在识别视频…")
        let info: MediaInfo
        do {
            info = try MediaProbe.probe(url: stagedURL)
        } catch {
            showResult(error.localizedDescription)
            return
        }

        let firstAudioIndex = info.audioStreams.first?.index
        let mode = ConversionEngine.decideMode(info: info, audioTrackIndex: firstAudioIndex)
        let job = ConversionJob(
            sourceURL: stagedURL,
            mediaInfo: info,
            mode: mode,
            audioTrackIndex: firstAudioIndex
        )

        updateStatus("正在转换…")
        do {
            let output = try await engine.convert(job: job, progress: { [weak self] value in
                Task { @MainActor [weak self] in
                    self?.progressView.progress = Float(value)
                }
            })
            updateStatus("正在存入相册…")
            try await saveToPhotos(outputURL: output)
            showResult("已存入相册")
        } catch {
            showResult(error.localizedDescription)
        }
    }

    private func saveToPhotos(outputURL: URL) async throws {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            throw ConversionError.photoAccessDenied
        }
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges({
                _ = PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputURL)
            }, completionHandler: { success, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if success {
                    continuation.resume()
                } else {
                    continuation.resume(throwing: ConversionError.unknown)
                }
            })
        }
    }

    // MARK: - 小工具

    /// 把分享来的文件复制到扩展自己的临时目录。来源可能是 security-scoped URL，复制期间持有访问权。
    private func stageIntoTempDirectory(_ url: URL) throws -> URL {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("RemuxShare", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        var destination = directory.appendingPathComponent(url.lastPathComponent)
        if FileManager.default.fileExists(atPath: destination.path) {
            let base = url.deletingPathExtension().lastPathComponent
            let suffix = String(UUID().uuidString.prefix(8))
            destination = directory.appendingPathComponent("\(base)-\(suffix)")
            if !url.pathExtension.isEmpty {
                destination = destination.appendingPathExtension(url.pathExtension)
            }
        }
        let didAccess = url.startAccessingSecurityScopedResource()
        defer { if didAccess { url.stopAccessingSecurityScopedResource() } }
        try FileManager.default.copyItem(at: url, to: destination)
        return destination
    }

    private func updateStatus(_ text: String) {
        DispatchQueue.main.async { [weak self] in
            self?.statusLabel.text = text
        }
    }

    /// 显示最终结果（成功或失败原因），隐藏进度条和取消按钮，露出“完成”按钮
    private func showResult(_ message: String) {
        DispatchQueue.main.async { [weak self] in
            self?.statusLabel.text = message
            self?.progressView.isHidden = true
            self?.cancelButton.isHidden = true
            self?.doneButton.isHidden = false
        }
    }
}
