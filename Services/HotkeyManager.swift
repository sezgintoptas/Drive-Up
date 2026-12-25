import AppKit
import Foundation

/// Listens for configured global keyboard shortcuts and transfers Finder's current selection.
final class HotkeyManager {
    static let shared = HotkeyManager()

    private struct ActiveShortcut {
        let zoneID: UUID
        let keyCode: UInt16
        let modifiers: NSEvent.ModifierFlags
    }

    private var globalMonitor: Any?
    private var localMonitor: Any?
    private var zonesObserver: NSObjectProtocol?
    private var activeShortcuts: [ActiveShortcut] = []
    private var retryTimer: Timer?

    private init() {
        rebuildShortcutCache(from: DropZoneManager.shared.dropZones)
        zonesObserver = NotificationCenter.default.addObserver(
            forName: .dropZonesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.rebuildShortcutCache(from: DropZoneManager.shared.dropZones)
        }
    }

    deinit {
        stop()
        if let observer = zonesObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Lifecycle

    func start() {
        guard PermissionManager.shared.isAccessibilityTrusted() else {
            scheduleRetry()
            return
        }
        retryTimer?.invalidate()
        retryTimer = nil
        setupMonitors()
    }

    func stop() {
        retryTimer?.invalidate()
        retryTimer = nil
        if let monitor = globalMonitor {
            NSEvent.removeMonitor(monitor)
            globalMonitor = nil
        }
        if let monitor = localMonitor {
            NSEvent.removeMonitor(monitor)
            localMonitor = nil
        }
    }

    private func scheduleRetry() {
        guard retryTimer == nil else { return }
        retryTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self else { return }
            if PermissionManager.shared.isAccessibilityTrusted() {
                self.start()
            }
        }
    }

    private func setupMonitors() {
        guard globalMonitor == nil && localMonitor == nil else { return }

        globalMonitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event)
        }
        localMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
            self?.handleKeyEvent(event) == true ? nil : event
        }
    }

    private func rebuildShortcutCache(from zones: [DropZone]) {
        activeShortcuts = zones.compactMap { zone in
            guard let binding = zone.shortcutBinding, binding.isEnabled else { return nil }
            return ActiveShortcut(
                zoneID: zone.id,
                keyCode: binding.keyCode,
                modifiers: binding.normalizedModifiers
            )
        }
    }

    // MARK: - Key Handling

    @discardableResult
    private func handleKeyEvent(_ event: NSEvent) -> Bool {
        let eventFlags = event.modifierFlags.intersection(ShortcutBinding.relevantModifiers)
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

    // MARK: - Finder Integration

    private func transferFinderSelection(toZoneID zoneID: UUID, isCopy: Bool) {
        guard let zone = DropZoneManager.shared.dropZones.first(where: { $0.id == zoneID }) else {
            NotificationManager.shared.sendErrorNotification(title: "Kısayol Hatası", body: "Hedef klasör bulunamadı.")
            return
        }

        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            guard let fileURLs = self?.fetchFinderSelection(), !fileURLs.isEmpty else {
                NotificationManager.shared.sendErrorNotification(
                    title: "Dosya Seçilmedi",
                    body: "Finder'da seçili dosya bulunamadı veya Otomasyon izni verilmedi."
                )
                return
            }

            TransferCoordinator.shared.transfer(sourceURLs: fileURLs, to: zone, isCopy: isCopy, revealInFinder: true) { error in
                if let error {
                    NotificationManager.shared.sendErrorNotification(title: "Transfer Başarısız", body: error.localizedDescription)
                }
            }
        }
    }

    private func fetchFinderSelection() -> [URL]? {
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
        guard error == nil, let pathString = result.stringValue, !pathString.isEmpty else { return nil }

        let urls = pathString
            .split(separator: "\n")
            .map { String($0).trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
            .map { URL(fileURLWithPath: $0) }

        return urls.isEmpty ? nil : urls
    }
}
