import AppKit
import Foundation

private struct GitHubRelease: Decodable {
    let tagName: String
    let assets: [Asset]

    struct Asset: Decodable {
        let name: String
        let browserDownloadURL: URL

        enum CodingKeys: String, CodingKey {
            case name
            case browserDownloadURL = "browser_download_url"
        }
    }

    enum CodingKeys: String, CodingKey {
        case tagName = "tag_name"
        case assets
    }
}

private final class SafeDownloadDelegate: NSObject, URLSessionDownloadDelegate {
    var stagingURL: URL?
    var onProgress: ((Double) -> Void)?
    var onFinished: ((Result<URL, Error>) -> Void)?

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didWriteData bytesWritten: Int64,
        totalBytesWritten: Int64,
        totalBytesExpectedToWrite: Int64
    ) {
        guard totalBytesExpectedToWrite > 0 else { return }
        let progress = min(max(Double(totalBytesWritten) / Double(totalBytesExpectedToWrite), 0.0), 1.0)
        DispatchQueue.main.async { self.onProgress?(progress) }
    }

    func urlSession(
        _ session: URLSession,
        downloadTask: URLSessionDownloadTask,
        didFinishDownloadingTo location: URL
    ) {
        guard let targetURL = stagingURL else {
            onFinished?(.failure(CocoaError(.fileWriteUnknown)))
            return
        }
        // Move synchronously before URLSession cleans up the temporary file on return.
        do {
            try FileManager.default.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: targetURL.path) {
                try FileManager.default.removeItem(at: targetURL)
            }
            try FileManager.default.moveItem(at: location, to: targetURL)
            onFinished?(.success(targetURL))
        } catch {
            onFinished?(.failure(error))
        }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error {
            onFinished?(.failure(error))
        }
    }
}

/// Checks GitHub Releases on user click, downloads, verifies, installs automatically, and relaunches.
final class Updater: ObservableObject {
    static let shared = Updater()

    @Published private(set) var isChecking = false
    @Published private(set) var isDownloading = false
    @Published private(set) var isInstalling = false
    @Published private(set) var downloadProgress = 0.0

    private let githubOwner = "sezgintoptas"
    private let githubRepo = "Drive-Up"
    private var activeTempDir: URL?
    private let delegate = SafeDownloadDelegate()
    private lazy var session = URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)

    private init() {
        delegate.onProgress = { [weak self] progress in
            DispatchQueue.main.async { self?.downloadProgress = progress }
        }
        delegate.onFinished = { [weak self] result in
            self?.handleDownloadCompletion(result)
        }
    }

    func checkForUpdates(manual: Bool = true) {
        DispatchQueue.main.async {
            guard !self.isChecking && !self.isDownloading && !self.isInstalling else { return }
            self.isChecking = true

            Task { @MainActor in
                defer { self.isChecking = false }

                do {
                    let release = try await Self.fetchLatestRelease(owner: self.githubOwner, repo: self.githubRepo)
                    guard let zipAsset = release.assets.first(where: { $0.name.hasSuffix(".zip") }) else {
                        if manual {
                            self.presentAlert(title: "Güncelleme Bulunamadı", text: "Son sürümde kurulabilir bir uygulama paketi yer almıyor.")
                        }
                        return
                    }

                    let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.0.0"
                    let latestVersion = release.tagName.hasPrefix("v") ? String(release.tagName.dropFirst()) : release.tagName

                    if latestVersion.compare(currentVersion, options: .numeric) == .orderedDescending {
                        self.promptAndInstall(version: latestVersion, downloadURL: zipAsset.browserDownloadURL)
                    } else if manual {
                        self.presentAlert(title: "Güncelsiniz", text: "Drive Up (v\(currentVersion)) şu anda en güncel sürümde.")
                    }
                } catch {
                    if manual {
                        self.presentAlert(title: "Kontrol Hatası", text: "Güncelleme kontrolü başarısız oldu: \(error.localizedDescription)")
                    }
                }
            }
        }
    }

    private static func fetchLatestRelease(owner: String, repo: String) async throws -> GitHubRelease {
        guard let url = URL(string: "https://api.github.com/repos/\(owner)/\(repo)/releases/latest") else {
            throw URLError(.badURL)
        }
        var request = URLRequest(url: url)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            throw URLError(.badServerResponse)
        }
        return try JSONDecoder().decode(GitHubRelease.self, from: data)
    }

    @MainActor
    private func promptAndInstall(version: String, downloadURL: URL) {
        let installDir = Bundle.main.bundleURL.deletingLastPathComponent()
        guard FileManager.default.isWritableFile(atPath: installDir.path) else {
            presentAlert(
                title: "Kurulum Konumu Yazılabilir Değil",
                text: "Drive Up v\(version) mevcut, ancak otomatik kurulum için uygulamayı Uygulamalar klasörüne taşıyıp yeniden deneyin."
            )
            return
        }

        let alert = NSAlert()
        alert.messageText = "Yeni Sürüm Mevcut"
        alert.informativeText = "Drive Up v\(version) indirilebilir durumda. İndirip otomatik kurulsun ve uygulama yeniden başlatılsın mı?"
        alert.addButton(withTitle: "İndir ve Kur")
        alert.addButton(withTitle: "Daha Sonra")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            startDownload(from: downloadURL)
        }
    }

    @MainActor
    private func startDownload(from url: URL) {
        let tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("DriveUpUpdate-\(UUID().uuidString)")
        activeTempDir = tempDir
        delegate.stagingURL = tempDir.appendingPathComponent("update.zip")
        downloadProgress = 0.0
        isDownloading = true
        session.downloadTask(with: url).resume()
    }

    private func handleDownloadCompletion(_ result: Result<URL, Error>) {
        DispatchQueue.main.async { self.isDownloading = false }

        switch result {
        case .failure(let error):
            cleanupTempDir()
            DispatchQueue.main.async {
                self.downloadProgress = 0.0
                self.presentAlert(title: "İndirme Hatası", text: "Güncelleme indirilemedi: \(error.localizedDescription)")
            }
        case .success(let zipURL):
            DispatchQueue.main.async { self.isInstalling = true }
            let tempDir = zipURL.deletingLastPathComponent()
            let currentAppURL = Bundle.main.bundleURL

            DispatchQueue.global(qos: .userInitiated).async {
                do {
                    try UpdateInstaller.verifyAndLaunchInstall(zipURL: zipURL, currentAppURL: currentAppURL, tempDir: tempDir)
                    DispatchQueue.main.async {
                        NSApplication.shared.terminate(nil)
                    }
                } catch {
                    self.cleanupTempDir()
                    DispatchQueue.main.async {
                        self.isInstalling = false
                        self.downloadProgress = 0.0
                        self.presentAlert(title: "Kurulum Hatası", text: error.localizedDescription)
                    }
                }
            }
        }
    }

    private func cleanupTempDir() {
        DispatchQueue.main.async {
            if let dir = self.activeTempDir {
                try? FileManager.default.removeItem(at: dir)
                self.activeTempDir = nil
            }
        }
    }

    @MainActor
    private func presentAlert(title: String, text: String) {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        alert.addButton(withTitle: "Tamam")
        NSApp.activate(ignoringOtherApps: true)
        alert.runModal()
    }
}
