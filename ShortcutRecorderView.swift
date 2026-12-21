import SwiftUI
import AppKit
import Carbon

/// Manages a single local key monitor so shortcut recording never leaks listeners.
private final class KeyMonitorController {
    private var monitor: Any?

    func start(onKeyDown: @escaping (NSEvent) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            onKeyDown(event) ? nil : event
        }
    }

    func stop() {
        if let monitor = monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        stop()
    }
}

@available(macOS 14.0, *)
struct ShortcutRecorderView: View {
    let zone: DropZone
    @ObservedObject var manager: DropZoneManager

    @State private var isRecording = false
    @State private var conflictMessage: String?
    @State private var showConflictAlert = false
    @State private var pendingBinding: ShortcutBinding?
    @State private var monitorController = KeyMonitorController()

    private var effectiveBinding: ShortcutBinding? {
        zone.shortcutBinding
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            LabeledContent("Kısayol") {
                HStack(spacing: 8) {
                    shortcutDisplay
                    actionButtons
                }
            }

            if isRecording {
                HStack(spacing: 4) {
                    Circle()
                        .fill(.red)
                        .frame(width: 6, height: 6)
                    Text("Kayıt modu — modifier + tuş kombinasyonu basın")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onDisappear {
            stopRecording()
        }
        .alert("Kısayol Çakışması", isPresented: $showConflictAlert) {
            Button("Yine de Ata") {
                if let binding = pendingBinding {
                    manager.updateShortcut(id: zone.id, binding: binding)
                    pendingBinding = nil
                }
            }
            Button("İptal", role: .cancel) {
                pendingBinding = nil
            }
        } message: {
            Text(conflictMessage ?? "")
        }
    }

    @ViewBuilder
    private var shortcutDisplay: some View {
        if isRecording {
            Text("Tuşlara basın…")
                .font(.callout)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .strokeBorder(Color.accentColor, lineWidth: 1.5)
                )
        } else if let binding = effectiveBinding, binding.isEnabled {
            Text(binding.displayLabel)
                .font(.callout.monospaced())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(
                    RoundedRectangle(cornerRadius: 5)
                        .fill(Color.accentColor.opacity(0.12))
                )
                .foregroundStyle(Color.accentColor)
        } else {
            Text("Yok")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if isRecording {
            Button("İptal") {
                stopRecording()
            }
            .controlSize(.small)
        } else {
            Button("Değiştir") {
                startRecording()
            }
            .controlSize(.small)

            if zone.shortcutBinding != nil {
                Button("Kaldır") {
                    manager.updateShortcut(id: zone.id, binding: nil)
                }
                .controlSize(.small)
                .foregroundStyle(.red)
            }
        }
    }

    private func startRecording() {
        isRecording = true
        let targetZoneID = zone.id

        monitorController.start { event in
            let flags = event.modifierFlags.intersection([.command, .control, .option, .shift])

            if event.keyCode == UInt16(kVK_Escape) {
                DispatchQueue.main.async { stopRecording() }
                return true
            }

            let newBinding = ShortcutBinding(keyCode: event.keyCode, modifierFlags: flags.rawValue)
            let conflict = ConflictChecker.check(
                keyCode: event.keyCode,
                modifiers: flags.rawValue,
                excludingZoneID: targetZoneID
            )

            DispatchQueue.main.async {
                stopRecording()
                applyConflictResult(conflict, binding: newBinding)
            }
            return true
        }
    }

    private func stopRecording() {
        monitorController.stop()
        isRecording = false
    }

    private func applyConflictResult(_ conflict: ConflictChecker.ConflictType, binding: ShortcutBinding) {
        switch conflict {
        case .noModifier:
            conflictMessage = "En az bir modifier tuşu (⌃, ⌥, ⌘, ⇧) gerekli."
            pendingBinding = nil
            showConflictAlert = true
        case .systemBlocked(let reason):
            conflictMessage = "Bu kısayol macOS sistemi tarafından kullanılıyor:\n\(reason)\n\nBu kısayol atanamaz."
            pendingBinding = nil
            showConflictAlert = true
        case .inAppDuplicate(let zoneName):
            conflictMessage = "Bu kısayol zaten \"\(zoneName)\" klasörüne atanmış.\nDeğiştirmek ister misiniz?"
            pendingBinding = binding
            showConflictAlert = true
        case .potentialConflict(let warning):
            conflictMessage = "Uyarı: \(warning)\n\nYine de atamak ister misiniz?"
            pendingBinding = binding
            showConflictAlert = true
        case .none:
            manager.updateShortcut(id: zone.id, binding: binding)
        }
    }
}
