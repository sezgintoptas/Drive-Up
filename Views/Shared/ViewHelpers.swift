import AppKit
import SwiftUI

// MARK: - Shared Error Alert Modifier

extension View {
    func errorAlert(title: String = "Hata", message: Binding<String?>) -> some View {
        alert(
            title,
            isPresented: Binding(
                get: { message.wrappedValue != nil },
                set: { if !$0 { message.wrappedValue = nil } }
            )
        ) {
            Button("Tamam", role: .cancel) { message.wrappedValue = nil }
        } message: {
            if let text = message.wrappedValue {
                Text(text)
            }
        }
    }
}

// MARK: - Shared Folder Picker

enum FolderPicker {
    static func chooseFolder(
        message: String,
        prompt: String,
        completion: @escaping (URL) -> Void
    ) {
        let panel = NSOpenPanel()
        panel.message = message
        panel.prompt = prompt
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        NSApp.activate(ignoringOtherApps: true)
        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            completion(url)
        }
    }
}

// MARK: - Shared Shortcut Badge

struct ShortcutBadgeView: View {
    let label: String

    var body: some View {
        Text(label)
            .font(.caption.monospaced())
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                RoundedRectangle(cornerRadius: 4)
                    .fill(Color.accentColor.opacity(0.12))
            )
            .foregroundStyle(Color.accentColor)
    }
}
