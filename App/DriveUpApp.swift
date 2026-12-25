import SwiftUI

@main
struct DriveUpApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate

    var body: some Scene {
        // Settings window is managed explicitly by AppDelegate for menu bar behavior.
        Settings {
            EmptyView()
        }
    }
}
