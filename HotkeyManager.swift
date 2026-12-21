import Foundation
import AppKit
import Carbon
import UserNotifications

/// Finder'da seçili dosyaları global klavye kısayollarıyla hedef zone'lara gönderen yönetici.
/// Kısayollar artık dinamik olarak DropZoneManager'dan okunur (özel veya varsayılan ⌃⌥1–⌃⌥9).
class HotkeyManager {
    static let shared = HotkeyManager()

    private var globalMonitor: Any?
    private var localMonitor: Any?

    private init() {}

    // MARK: - Erişilebilirlik İzni

    /// Erişilebilirlik izni kontrolü. İzin yoksa macOS izin dialogunu tetikler.
    @discardableResult
    func checkAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    /// Erişilebilirlik izni var mı kontrol eder (dialog göstermeden).
    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    // MARK: - Başlat / Durdur

    /// Global ve local event monitor'ları kurar. Erişilebilirlik izni yoksa kullanıcıdan ister.
    func start() {
        if !checkAccessibilityPermission() {
            print("⌨️ HotkeyManager: Erişilebilirlik izni bekleniyor…")
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.retryStartIfNeeded()
            }
            return
        }
        setupMonitors()
    }

    private func retryStartIfNeeded() {
        if isAccessibilityGranted && globalMonitor == nil {
            setupMonitors()
        } else if !isAccessibilityGranted {
            DispatchQueue.main.asyncAfter(deadline: .now() + 5) { [weak self] in
                self?.retryStartIfNeeded()
            }
        }
    }

    private func setupMonitors() {
        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleKeyEvent(event) == true {
                return nil
            }
            return event
        }
        print("⌨️ HotkeyManager: Global kısayollar aktif (dinamik)")
    }

    func stop() {
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
        print("⌨️ HotkeyManager: Global kısayollar devre dışı.")
    }

    // MARK: - Event İşleme (Dinamik)

    /// Gelen tuş olayını tüm zone kısayollarıyla karşılaştırır.
    @discardableResult
    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let zones = DropZoneManager.shared.dropZones
        let eventFlags = event.modifierFlags.intersection([.command, .control, .option, .shift])

        for (index, zone) in zones.enumerated() {
            // Zone'un efektif kısayolunu al (özel veya varsayılan)
            guard let binding = zone.shortcutBinding,
                  binding.isEnabled else { continue }

            let bindingFlags = NSEvent.ModifierFlags(rawValue: binding.modifierFlags)
                .intersection([.command, .control, .option, .shift])

            if event.keyCode == binding.keyCode && eventFlags == bindingFlags {
                DispatchQueue.main.async {
                    self.transferFinderSelection(toZoneIndex: index)
                }
                return true
            }
        }
        return false
    }

    // MARK: - Finder Entegrasyonu

    private func transferFinderSelection(toZoneIndex index: Int) {
        let manager = DropZoneManager.shared

        guard index < manager.dropZones.count else {
            let zone = manager.dropZones.indices.contains(index) ? manager.dropZones[index] : nil
            showErrorNotification(
                title: "Kısayol Hatası",
                body: "Hedef klasör bulunamadı."
            )
            return
        }

        let zone = manager.dropZones[index]

        guard let fileURLs = getFinderSelection(), !fileURLs.isEmpty else {
            showErrorNotification(
                title: "Dosya Seçilmedi",
                body: "Finder'da seçili dosya bulunamadı. Önce dosya(ları) seçin."
            )
            return
        }

        // Command tuşu ile kopyalama
        let isCopy = NSEvent.modifierFlags.contains(.command)

        DispatchQueue.global(qos: .userInitiated).async {
            do {
                try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationFolderURL in
                    for sourceURL in fileURLs {
                        self.processFile(
                            sourceURL: sourceURL,
                            destinationFolderURL: destinationFolderURL,
                            isCopy: isCopy,
                            zoneName: zone.name
                        )
                    }
                }
            } catch {
                DispatchQueue.main.async {
                    self.showErrorNotification(
                        title: "Erişim Hatası",
                        body: "\(zone.name) klasörüne erişilemedi: \(error.localizedDescription)"
                    )
                }
            }
        }
    }

    /// AppleScript ile Finder'da seçili dosya URL'lerini döndürür.
    private func getFinderSelection() -> [URL]? {
        let script = """
        tell application "Finder"
            set selectedItems to selection
            if (count of selectedItems) is 0 then
                return ""
            end if
            set pathList to ""
            repeat with anItem in selectedItems
                set pathList to pathList & (POSIX path of (anItem as alias)) & linefeed
            end repeat
            return pathList
        end tell
        """

        guard let appleScript = NSAppleScript(source: script) else { return nil }

        var error: NSDictionary?
        let result = appleScript.executeAndReturnError(&error)

        if let error = error {
            let errorMessage = error[NSAppleScript.errorMessage] as? String ?? "Bilinmeyen hata"
            print("❌ AppleScript hatası: \(errorMessage)")
            return nil
        }

        guard let pathString = result.stringValue, !pathString.isEmpty else { return nil }

        let urls = pathString
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }

        return urls.isEmpty ? nil : urls
    }

    // MARK: - Dosya İşleme

    private func processFile(sourceURL: URL, destinationFolderURL: URL, isCopy: Bool, zoneName: String) {
        let fileManager = FileManager.default
        let fileName = sourceURL.lastPathComponent
        var destinationURL = destinationFolderURL.appendingPathComponent(fileName)

        if fileManager.fileExists(atPath: destinationURL.path) {
            let nameWithoutExtension = sourceURL.deletingPathExtension().lastPathComponent
            let fileExtension = sourceURL.pathExtension
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let dateString = formatter.string(from: Date())
            let newFileName = fileExtension.isEmpty
                ? "\(nameWithoutExtension)_\(dateString)"
                : "\(nameWithoutExtension)_\(dateString).\(fileExtension)"
            destinationURL = destinationFolderURL.appendingPathComponent(newFileName)
        }

        do {
            if isCopy {
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
            } else {
                try fileManager.moveItem(at: sourceURL, to: destinationURL)
            }

            NotificationManager.shared.sendNotification(
                sourceURL: sourceURL,
                destinationURL: destinationURL,
                isCopy: isCopy
            )

            DispatchQueue.main.async {
                NSWorkspace.shared.activateFileViewerSelecting([destinationURL])
            }
        } catch {
            DispatchQueue.main.async {
                self.showErrorNotification(
                    title: "Transfer Başarısız",
                    body: "\"\(fileName)\" \(isCopy ? "kopyalanamadı" : "taşınamadı"): \(error.localizedDescription)"
                )
            }
        }
    }

    // MARK: - Bildirimler

    private func showErrorNotification(title: String, body: String) {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.sound = .defaultCritical

        let request = UNNotificationRequest(
            identifier: UUID().uuidString,
            content: content,
            trigger: nil
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error {
                print("❌ Hata bildirimi gönderilemedi: \(error.localizedDescription)")
            }
        }
    }
}
