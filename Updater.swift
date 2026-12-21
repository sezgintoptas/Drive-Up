import Foundation
import AppKit

private class DownloadDelegate: NSObject, URLSessionDownloadDelegate {
    var onProgress: ((Double) -> Void)?
    var onFinished: ((URL) -> Void)?
    var onError: ((Error) -> Void)?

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
        DispatchQueue.main.async { self.onFinished?(location) }
    }

    func urlSession(_ session: URLSession, task: URLSessionTask, didCompleteWithError error: Error?) {
        if let error = error {
            DispatchQueue.main.async { self.onError?(error) }
        }
    }
}

final class Updater: ObservableObject {
    static let shared = Updater()

    @Published var isChecking = false
    @Published var isDownloading = false
    @Published var downloadProgress: Double = 0.0

    let githubOwner = "sezgintoptas"
    let githubRepo = "Drive-Up"

    private var downloadTask: URLSessionDownloadTask?
    private let delegate = DownloadDelegate()
    private lazy var session: URLSession = {
        URLSession(configuration: .default, delegate: delegate, delegateQueue: nil)
    }()

    private init() {
        delegate.onProgress = { [weak self] progress in
            DispatchQueue.main.async { self?.downloadProgress = progress }
        }
        delegate.onFinished = { [weak self] location in
            DispatchQueue.main.async { self?.isDownloading = false }
            self?.installUpdate(from: location)
        }
        delegate.onError = { [weak self] error in
            DispatchQueue.main.async {
                self?.isDownloading = false
                self?.downloadProgress = 0.0
                self?.showPrompt(title: "İndirme Hatası", text: "Güncelleme indirilemedi: \(error.localizedDescription)")
            }
        }
    }

    func checkForUpdates(manual: Bool = false) {
        DispatchQueue.main.async { self.isChecking = true }

        let urlString = "https://api.github.com/repos/\(githubOwner)/\(githubRepo)/releases/latest"
        guard let url = URL(string: urlString) else {
            DispatchQueue.main.async { self.isChecking = false }
            return
        }

        var request = URLRequest(url: url)
        request.setValue("application/vnd.github.v3+json", forHTTPHeaderField: "Accept")

        URLSession.shared.dataTask(with: request) { [weak self] data, _, error in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isChecking = false

                guard let data, error == nil else {
                    if manual { self.showPrompt(title: "Hata", text: "İnternet bağlantısı kurulamadı.") }
                    return
                }

                guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                      let tagName = json["tag_name"] as? String else {
                    if manual { self.showPrompt(title: "Hata", text: "Güncel sürüm bilgisi alınamadı.") }
                    return
                }

                let assets = json["assets"] as? [[String: Any]] ?? []
                let zipAsset = assets.first(where: { ($0["name"] as? String ?? "").hasSuffix(".zip") })

                guard let downloadURLString = zipAsset?["browser_download_url"] as? String,
                      let downloadURL = URL(string: downloadURLString) else {
                    if manual { self.showPrompt(title: "Güncelsiniz", text: "Şu anda en güncel sürümü kullanıyorsunuz.") }
                    return
                }

                let currentVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0.0"
                let latestVersion = tagName.hasPrefix("v") ? String(tagName.dropFirst()) : tagName

                if latestVersion.compare(currentVersion, options: .numeric) == .orderedDescending {
                    self.askToUpdate(version: latestVersion, url: downloadURL)
                } else if manual {
                    self.showPrompt(title: "Sistem Güncel", text: "Drive Up (v\(currentVersion)) güncel sürümde.")
                }
            }
        }.resume()
    }

    private func askToUpdate(version: String, url: URL) {
        let alert = NSAlert()
        alert.messageText = "Yeni Sürüm Mevcut!"
        alert.informativeText = "Drive Up v\(version) indirilebilir durumda. Şimdi güncelleyip yeniden başlatmak ister misiniz?"
        alert.addButton(withTitle: "Güncelle")
        alert.addButton(withTitle: "Daha Sonra")

        NSApp.activate(ignoringOtherApps: true)
        if alert.runModal() == .alertFirstButtonReturn {
            startDownload(url: url)
        }
    }

    private func startDownload(url: URL) {
        DispatchQueue.main.async {
            self.isDownloading = true
            self.downloadProgress = 0.0
        }
        downloadTask = session.downloadTask(with: url)
        downloadTask?.resume()
    }

    private func shellQuote(_ value: String) -> String {
        "'" + value.replacingOccurrences(of: "'", with: "'\\''") + "'"
    }

    private func installUpdate(from location: URL) {
        let fileManager = FileManager.default
        let tempDir = fileManager.temporaryDirectory.appendingPathComponent(UUID().uuidString)

        do {
            try fileManager.createDirectory(at: tempDir, withIntermediateDirectories: true)
            let zipURL = tempDir.appendingPathComponent("update.zip")
            try fileManager.moveItem(at: location, to: zipURL)

            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/ditto")
            process.arguments = ["-xk", zipURL.path, tempDir.path]
            try process.run()
            process.waitUntilExit()

            let contents = try fileManager.contentsOfDirectory(at: tempDir, includingPropertiesForKeys: nil)
            guard let appURL = contents.first(where: { $0.pathExtension == "app" }) else {
                showPrompt(title: "Hata", text: "İndirilen dosya içerisinde uygulama bulunamadı.")
                return
            }

            let currentAppURL = Bundle.main.bundleURL
            let destinationDir = currentAppURL.deletingLastPathComponent()
            let scriptPath = tempDir.appendingPathComponent("update_script.sh").path
            let scriptContent = """
            #!/bin/bash
            sleep 2
            rm -rf \(shellQuote(currentAppURL.path))
            mv \(shellQuote(appURL.path)) \(shellQuote(destinationDir.path))/
            open \(shellQuote(currentAppURL.path))
            """

            try scriptContent.write(toFile: scriptPath, atomically: true, encoding: .utf8)
            try fileManager.setAttributes([.posixPermissions: 0o755], ofItemAtPath: scriptPath)

            let alert = NSAlert()
            alert.messageText = "Güncelleme Hazır"
            alert.informativeText = "Drive Up kurulumu tamamlandı. Yeniden başlatılıyor..."
            alert.addButton(withTitle: "Tamam")
            alert.runModal()

            let task = Process()
            task.executableURL = URL(fileURLWithPath: "/bin/bash")
            task.arguments = ["-c", "nohup \(shellQuote(scriptPath)) > /dev/null 2>&1 &"]
            try task.run()

            NSApplication.shared.terminate(nil)
        } catch {
            showPrompt(title: "Hata", text: "Güncelleme yüklenirken hata oluştu: \(error.localizedDescription)")
        }
    }

    private func showPrompt(title: String, text: String) {
        DispatchQueue.main.async {
            let alert = NSAlert()
            alert.messageText = title
            alert.informativeText = text
            alert.addButton(withTitle: "Tamam")
            NSApp.activate(ignoringOtherApps: true)
            alert.runModal()
        }
    }
}
