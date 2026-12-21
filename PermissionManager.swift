import Foundation
import AppKit
import UserNotifications

/// Drive Up için gerekli tüm sistem izinlerini kontrol eden ve yöneten sınıf.
class PermissionManager: ObservableObject {
    static let shared = PermissionManager()

    /// İzin durumları
    @Published var accessibilityGranted: Bool = false
    @Published var notificationsGranted: Bool = false
    @Published var automationGranted: Bool = false

    private init() {
        refreshAll()
    }

    // MARK: - Toplu Kontrol

    /// Tüm izin durumlarını yeniden kontrol eder.
    func refreshAll() {
        checkAccessibility()
        checkNotifications()
        checkAutomation()
    }

    /// Tüm izinler verilmiş mi?
    var allGranted: Bool {
        accessibilityGranted && notificationsGranted && automationGranted
    }

    /// Eksik izin sayısı
    var missingCount: Int {
        var count = 0
        if !accessibilityGranted { count += 1 }
        if !notificationsGranted { count += 1 }
        if !automationGranted { count += 1 }
        return count
    }

    // MARK: - Erişilebilirlik (Accessibility)
    // Global kısayollar için gerekli

    func checkAccessibility() {
        accessibilityGranted = AXIsProcessTrusted()
    }

    /// Erişilebilirlik iznini iste — macOS dialog gösterir
    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        // Dialog sonrası durumu kontrol et (kısa gecikme ile)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [weak self] in
            self?.checkAccessibility()
        }
    }

    func openAccessibilitySettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Bildirimler (Notifications)
    // Transfer bildirimleri için gerekli

    func checkNotifications() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.notificationsGranted = settings.authorizationStatus == .authorized
            }
        }
    }

    func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            DispatchQueue.main.async {
                self?.notificationsGranted = granted
            }
        }
    }

    func openNotificationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.notifications") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Otomasyon / Finder (Automation)
    // Finder'dan seçili dosyaları almak için gerekli

    func checkAutomation() {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let script = """
            tell application "Finder"
                return "ok"
            end tell
            """
            guard let appleScript = NSAppleScript(source: script) else {
                DispatchQueue.main.async { self?.automationGranted = false }
                return
            }
            var error: NSDictionary?
            let result = appleScript.executeAndReturnError(&error)
            let granted = error == nil && result.stringValue == "ok"
            DispatchQueue.main.async {
                self?.automationGranted = granted
            }
        }
    }

    func requestAutomation() {
        // Otomasyon izni AppleScript çalıştırıldığında otomatik sorulur
        checkAutomation()
    }

    func openAutomationSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Automation") {
            NSWorkspace.shared.open(url)
        }
    }

    // MARK: - Açılış Kontrolü

    /// Açılışta eksik izinleri kontrol eder ve uyarır.
    func checkOnLaunch() {
        // Kısa gecikme ile — UI hazır olduktan sonra
        DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
            self?.refreshAll()

            DispatchQueue.main.asyncAfter(deadline: .now() + 1) {
                guard let self = self else { return }
                if !self.allGranted {
                    self.showMissingPermissionsAlert()
                }
            }
        }
    }

    private func showMissingPermissionsAlert() {
        var missing: [String] = []
        if !accessibilityGranted { missing.append("Erişilebilirlik") }
        if !notificationsGranted { missing.append("Bildirimler") }
        if !automationGranted { missing.append("Otomasyon (Finder)") }

        guard !missing.isEmpty else { return }

        let alert = NSAlert()
        alert.messageText = "Eksik İzinler"
        alert.informativeText = "Drive Up'ın tam olarak çalışabilmesi için şu izinler gerekli:\n\n• \(missing.joined(separator: "\n• "))\n\nAyarlar → İzinler bölümünden düzeltebilirsiniz."
        alert.addButton(withTitle: "Ayarları Aç")
        alert.addButton(withTitle: "Daha Sonra")
        alert.alertStyle = .warning

        NSApp.activate(ignoringOtherApps: true)

        if alert.runModal() == .alertFirstButtonReturn {
            // AppDelegate'e settings açma mesajı gönder
            NotificationCenter.default.post(name: .openPermissionsSettings, object: nil)
        }
    }
}

// MARK: - Notification Name Extension

extension Notification.Name {
    static let openPermissionsSettings = Notification.Name("openPermissionsSettings")
}
