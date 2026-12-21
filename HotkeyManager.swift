import Foundation
import AppKit
import Combine

/// Finder'da seçili dosyaları global klavye kısayollarıyla hedef zone'lara gönderen yönetici.
final class HotkeyManager {
    static let shared = HotkeyManager()

    private struct ActiveShortcut {
        let zoneID: UUID
        let keyCode: UInt16
        let modifiers: NSEvent.ModifierFlags
    }

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var cancellable: AnyCancellable?
    private var activeShortcuts: [ActiveShortcut] = []
    private let relevantModifiers: NSEvent.ModifierFlags = [.command, .control, .option, .shift]

    private init() {
        cancellable = DropZoneManager.shared.$dropZones
            .receive(on: DispatchQueue.main)
            .sink { [weak self] zones in
                self?.rebuildShortcutCache(from: zones)
            }
    }

    private func rebuildShortcutCache(from zones: [DropZone]) {
        activeShortcuts = zones.compactMap { zone in
            guard let binding = zone.shortcutBinding, binding.isEnabled else { return nil }
            let flags = NSEvent.ModifierFlags(rawValue: binding.modifierFlags)
                .intersection(relevantModifiers)
            return ActiveShortcut(zoneID: zone.id, keyCode: binding.keyCode, modifiers: flags)
        }
    }

    // MARK: - Erişilebilirlik İzni

    @discardableResult
    func checkAccessibilityPermission() -> Bool {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    var isAccessibilityGranted: Bool {
        AXIsProcessTrusted()
    }

    // MARK: - Başlat / Durdur

    func start() {
        guard checkAccessibilityPermission() else {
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
        guard globalMonitor == nil && localMonitor == nil else { return }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            if self?.handleKeyEvent(event) == true {
                return nil
            }
            return event
        }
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
    }

    // MARK: - Event İşleme

    @discardableResult
    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let eventFlags = event.modifierFlags.intersection(relevantModifiers)
        let eventFlagsWithoutCommand = eventFlags.subtracting(.command)

        for shortcut in activeShortcuts {
            guard event.keyCode == shortcut.keyCode else { continue }

            let bindingUsesCommand = shortcut.modifiers.contains(.command)
            let isMatch = bindingUsesCommand
                ? (eventFlags == shortcut.modifiers)
                : (eventFlagsWithoutCommand == shortcut.modifiers)

            if isMatch {
                let isCopy = !bindingUsesCommand && eventFlags.contains(.command)
                DispatchQueue.main.async {
                    self.transferFinderSelection(toZoneID: shortcut.zoneID, isCopy: isCopy)
                }
                return true
            }
        }
        return false
    }

    // MARK: - Finder Entegrasyonu

    private func transferFinderSelection(toZoneID zoneID: UUID, isCopy: Bool) {
        guard let zone = DropZoneManager.shared.dropZones.first(where: { $0.id == zoneID }) else {
            NotificationManager.shared.sendErrorNotification(
                title: "Kısayol Hatası",
                body: "Hedef klasör bulunamadı."
            )
            return
        }

        let bookmarkData = zone.bookmarkData
        let zoneName = zone.name

        DispatchQueue.global(qos: .userInitiated).async {
            guard let fileURLs = self.getFinderSelection(), !fileURLs.isEmpty else {
                NotificationManager.shared.sendErrorNotification(
                    title: "Dosya Seçilmedi",
                    body: "Finder'da seçili dosya bulunamadı. Önce dosya(ları) seçin."
                )
                return
            }

            var transferredURLs: [URL] = []

            do {
                try BookmarkHelper.shared.accessResource(from: bookmarkData) { destinationFolderURL in
                    for sourceURL in fileURLs {
                        do {
                            let destURL = try FileTransferService.shared.transfer(
                                sourceURL: sourceURL,
                                to: destinationFolderURL,
                                isCopy: isCopy
                            )
                            transferredURLs.append(destURL)
                        } catch {
                            let action = isCopy ? "kopyalanamadı" : "taşınamadı"
                            NotificationManager.shared.sendErrorNotification(
                                title: "Transfer Başarısız",
                                body: "\"\(sourceURL.lastPathComponent)\" \(action): \(error.localizedDescription)"
                            )
                        }
                    }
                }
            } catch {
                NotificationManager.shared.sendErrorNotification(
                    title: "Erişim Hatası",
                    body: "\(zoneName) klasörüne erişilemedi: \(error.localizedDescription)"
                )
                return
            }

            if !transferredURLs.isEmpty {
                DispatchQueue.main.async {
                    NSWorkspace.shared.activateFileViewerSelecting(transferredURLs)
                }
            }
        }
    }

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
}
