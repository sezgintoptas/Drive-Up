import Cocoa
import SwiftUI

@available(macOS 14.0, *)
class AppDelegate: NSObject, NSApplicationDelegate {
    var statusItem: NSStatusItem!
    var popover: NSPopover!
    var rightClickMenu: NSMenu!
    var settingsWindow: NSWindow?
    
    func applicationDidFinishLaunching(_ notification: Notification) {
        setupPopover()
        setupStatusItem()
        setupRightClickMenu()
        // Bildirim izni iste
        NotificationManager.shared.requestPermission()
        // Global klavye kısayollarını başlat (⌃⌥1–⌃⌥9)
        HotkeyManager.shared.start()
        // Seçili klasörleri izlemeyi başlat
        FolderWatcherService.shared.startAll()
        // İzinleri kontrol et ve eksikse uyar
        PermissionManager.shared.checkOnLaunch()
        // İzinler sekmesine yönlendirme dinleyicisi
        NotificationCenter.default.addObserver(self, selector: #selector(openPermissionsSettings), name: .openPermissionsSettings, object: nil)
        // P2-15: Uygulama başlangıcında sessiz güncelleme kontrolü
        DispatchQueue.main.asyncAfter(deadline: .now() + 3) {
            Updater.shared.checkForUpdates(manual: false)
        }
    }
    
    @objc private func openPermissionsSettings() {
        showSettingsWindow(initialTab: .permissions)
    }
    
    private func setupPopover() {
        popover = NSPopover()
        // ÖNEMLİ: applicationDefined sayesinde başka bir yere tıklandığında popover kapanmaz
        // Sadece kendi içerisindeki kapat butonundan veya ikona tekrar tıklandığında kapanır.
        popover.behavior = .applicationDefined 
        
        popover.contentViewController = NSHostingController(rootView: PopoverContentView(closeAction: { [weak self] in
            self?.closePopover()
        }))
    }
    
    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        
        if let button = statusItem.button {
            // Drive Up için bulut ikonu (icloud.and.arrow.up) veya (folder.badge.plus)
            button.image = NSImage(systemSymbolName: "icloud.and.arrow.up", accessibilityDescription: "Drive Up")
            button.image?.isTemplate = true
            
            // Hem sol hem sağ tıklamayı algılaması için actionları belirliyoruz
            button.sendAction(on: [.leftMouseUp, .rightMouseUp])
            button.action = #selector(statusBarButtonClicked(_:))
            button.target = self
        }
    }
    
    private func setupRightClickMenu() {
        rightClickMenu = NSMenu(title: "Drive Up")

        // HIG: Ayarlar Cmd+, macOS standardı
        let settingsItem = NSMenuItem(title: "Ayarlar…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.keyEquivalentModifierMask = .command
        settingsItem.target = self
        rightClickMenu.addItem(settingsItem)

        // HIG: Separator, çıkış eylemini ana eylemlerden ayırır
        rightClickMenu.addItem(NSMenuItem.separator())

        // HIG: Çıkış için sistem standardı Cmd+Q — bunu isterseniz aktif edebilirsiniz
        let quitItem = NSMenuItem(title: "Drive Up'ı Kapat", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.keyEquivalentModifierMask = .command
        quitItem.target = self
        rightClickMenu.addItem(quitItem)
    }
    
    @objc func statusBarButtonClicked(_ sender: NSStatusBarButton) {
        guard let event = NSApp.currentEvent else { return }
        
        if event.type == .rightMouseUp {
            // Sağ tık durumu: Menüyü aç
            if popover.isShown {
                closePopover()
            }
            
            // statusItem.menu'yu geçici olarak atayarak menüyü göster
            // popUp() yöntemi status bar bağlamında target/action zincirini kırar
            statusItem.menu = rightClickMenu
            statusItem.button?.performClick(nil)
            // Menü kapandıktan sonra tekrar nil yap ki sol tık çalışmaya devam etsin
            DispatchQueue.main.async { [weak self] in
                self?.statusItem.menu = nil
            }
            
        } else if event.type == .leftMouseUp {
            // Sol tık durumu: Popover aç / kapat
            togglePopover(sender)
        }
    }
    
    @objc func togglePopover(_ sender: Any?) {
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
    
    @available(macOS 14.0, *)
    @objc func openSettings() {
        showSettingsWindow(initialTab: nil)
    }

    @available(macOS 14.0, *)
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
        window.setContentSize(NSSize(width: 650, height: 450))
        window.center()
        window.isReleasedWhenClosed = false
        settingsWindow = window
        window.makeKeyAndOrderFront(nil)
    }
    
    @objc func quitApp() {
        NSApplication.shared.terminate(self)
    }
}
