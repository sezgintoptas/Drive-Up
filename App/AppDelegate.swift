import AppKit
import SwiftUI

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var statusItem: NSStatusItem!
    private var popover: NSPopover!
    private var rightClickMenu: NSMenu!
    private var settingsWindow: NSWindow?
    private var permissionsObserver: NSObjectProtocol?

    func applicationDidFinishLaunching(_ notification: Notification) {
        setupPopover()
        setupStatusItem()
        setupRightClickMenu()
        registerObservers()

        NotificationManager.shared.configure()
        PermissionManager.shared.refreshAll()
        HotkeyManager.shared.start()
        FolderWatcherService.shared.startAll()
    }

    deinit {
        if let observer = permissionsObserver {
            NotificationCenter.default.removeObserver(observer)
        }
    }

    // MARK: - Setup

    private func setupPopover() {
        popover = NSPopover()
        popover.behavior = .applicationDefined
        popover.contentViewController = NSHostingController(
            rootView: PopoverContentView { [weak self] in
                self?.closePopover()
            }
        )
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        guard let button = statusItem.button else { return }

        button.image = NSImage(systemSymbolName: "icloud.and.arrow.up", accessibilityDescription: "Drive Up")
        button.image?.isTemplate = true
        button.sendAction(on: [.leftMouseUp, .rightMouseUp])
        button.action = #selector(statusBarButtonClicked(_:))
        button.target = self
    }

    private func setupRightClickMenu() {
        rightClickMenu = NSMenu(title: "Drive Up")

        let settingsItem = NSMenuItem(title: "Ayarlar…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = .command
        settingsItem.target = self
        rightClickMenu.addItem(settingsItem)

        let updateItem = NSMenuItem(title: "Güncellemeleri Denetle…", action: #selector(checkForUpdates), keyEquivalent: "")
        updateItem.target = self
        rightClickMenu.addItem(updateItem)

        rightClickMenu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Drive Up'ı Kapat", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = .command
        quitItem.target = self
        rightClickMenu.addItem(quitItem)
    }

    private func registerObservers() {
        permissionsObserver = NotificationCenter.default.addObserver(
            forName: .openPermissionsSettings,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            self?.showSettingsWindow(initialTab: .permissions)
        }
    }

    // MARK: - Status Item Actions

    @objc private func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }

        if event.type == .rightMouseUp {
            if popover.isShown {
                closePopover()
            }
            statusItem.menu = rightClickMenu
            statusItem.button?.performClick(nil)
            DispatchQueue.main.async { [weak self] in
                self?.statusItem.menu = nil
            }
            return
        }

        if event.type == .leftMouseUp {
            togglePopover()
        }
    }

    private func togglePopover() {
        if popover.isShown {
            closePopover()
        } else {
            showPopover()
        }
    }

    func showPopover() {
        guard let button = statusItem.button else { return }
        NSApp.activate(ignoringOtherApps: true)
        popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
    }

    func closePopover() {
        popover.performClose(nil)
    }

    // MARK: - Menu Actions

    @objc private func openSettings() {
        showSettingsWindow(initialTab: nil)
    }

    @objc private func checkForUpdates() {
        Updater.shared.checkForUpdates(manual: true)
    }

    func showSettingsWindow(initialTab: SettingsTab?) {
        if let tab = initialTab {
            SettingsNavigationState.shared.selectedTab = tab
        }

        NSApp.activate(ignoringOtherApps: true)
        if let window = settingsWindow, window.isVisible {
            window.makeKeyAndOrderFront(nil)
            return
        }

        let controller = NSHostingController(rootView: SettingsView())
        let window = NSWindow(contentViewController: controller)
        window.title = "Drive Up — Ayarlar"
        window.styleMask = [.titled, .closable, .miniaturizable]
        window.setContentSize(NSSize(width: 660, height: 460))
        window.center()
        window.isReleasedWhenClosed = false
        settingsWindow = window
        window.makeKeyAndOrderFront(nil)
    }

    @objc private func quitApp() {
        NSApplication.shared.terminate(nil)
    }
}
