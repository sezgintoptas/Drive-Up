import SwiftUI

@available(macOS 14.0, *)
@main
struct DriveUpApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        // Ayarlar penceresi AppDelegate tarafından doğrudan NSWindow ile açılıyor.
        // Settings scene kullanmıyoruz — SwiftUI "use SettingsLink" uyarısından kaçınmak için.
        Settings { EmptyView() }
    }
}
