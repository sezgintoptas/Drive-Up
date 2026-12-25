import AppKit
import ApplicationServices
import Carbon
import Foundation
import UserNotifications

/// Single source of truth for Accessibility, Notification, and Finder Automation permissions.
final class PermissionManager: ObservableObject {
    static let shared = PermissionManager()

    @Published private(set) var accessibilityGranted = false
    @Published private(set) var notificationsGranted = false
    @Published private(set) var automationGranted = false

    private init() {}

    var allGranted: Bool {
        accessibilityGranted && notificationsGranted && automationGranted
    }

    var missingCount: Int {
        [accessibilityGranted, notificationsGranted, automationGranted].filter { !$0 }.count
    }

    /// Refreshes all permission states silently without triggering system authorization prompts.
    func refreshAll() {
        checkAccessibility()
        checkNotifications()
        checkAutomation(askUserIfNeeded: false)
    }

    // MARK: - Accessibility

    func isAccessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }

    func checkAccessibility() {
        accessibilityGranted = AXIsProcessTrusted()
    }

    func requestAccessibility() {
        let options = [kAXTrustedCheckOptionPrompt.takeUnretainedValue(): true] as CFDictionary
        _ = AXIsProcessTrustedWithOptions(options)
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
            self?.checkAccessibility()
            if self?.accessibilityGranted == true {
                HotkeyManager.shared.start()
            }
        }
    }

    func openAccessibilitySettings() {
        openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility")
    }

    // MARK: - Notifications

    func checkNotifications() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            DispatchQueue.main.async {
                self?.notificationsGranted = settings.authorizationStatus == .authorized
            }
        }
    }

    func requestNotifications() {
        Task {
            let granted = (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
            await MainActor.run {
                self.notificationsGranted = granted
                if !granted {
                    self.openNotificationSettings()
                }
            }
        }
    }

    func openNotificationSettings() {
        openSystemSettings("x-apple.systempreferences:com.apple.preference.notifications")
    }

    // MARK: - Automation (Finder)

    func checkAutomation(askUserIfNeeded: Bool) {
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let status = self?.determineFinderAutomationStatus(askUserIfNeeded: askUserIfNeeded) ?? OSStatus(errAEEventNotPermitted)
            DispatchQueue.main.async {
                self?.automationGranted = (status == noErr)
            }
        }
    }

    func requestAutomation() {
        checkAutomation(askUserIfNeeded: true)
    }

    func openAutomationSettings() {
        openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_Automation")
    }

    private func determineFinderAutomationStatus(askUserIfNeeded: Bool) -> OSStatus {
        guard let targetDescriptor = NSAppleEventDescriptor(bundleIdentifier: "com.apple.finder").aeDesc else {
            return OSStatus(errAEEventNotPermitted)
        }
        return AEDeterminePermissionToAutomateTarget(
            targetDescriptor,
            typeWildCard,
            typeWildCard,
            askUserIfNeeded
        )
    }

    private func openSystemSettings(_ urlString: String) {
        guard let url = URL(string: urlString) else { return }
        NSWorkspace.shared.open(url)
    }
}

extension Notification.Name {
    static let openPermissionsSettings = Notification.Name("driveUp.openPermissionsSettings")
}
