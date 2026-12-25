import AppKit
import Carbon
import SwiftUI

private final class KeyMonitorController {
    private var monitor: Any?

    func start(onKeyDown: @escaping (NSEvent) -> Bool) {
        stop()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            onKeyDown(event) ? nil : event
        }
    }

    func stop() {
        if let monitor {
            NSEvent.removeMonitor(monitor)
            self.monitor = nil
        }
    }

    deinit {
        stop()
    }
}

struct ShortcutRecorderView: View {
    let zone: DropZone
    @ObservedObject var manager: DropZoneManager

    @State private var isRecording = false
    @State private var conflictMessage: String?
    @State private var showConflictAlert = false
    @State private var pendingBinding: ShortcutBinding?
    @State private var monitorController = KeyMonitorController()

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
                    Text("Kayıt modu — değiştirici tuş ve bir tuşa basın")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .onDisappear(perform: stopRecording)
        .alert("Kısayol Çakışması", isPresented: $showConflictAlert) {
            if let binding = pendingBinding {
                Button("Yine de Ata") {
                    manager.updateShortcut(id: zone.id, binding: binding)
                    pendingBinding = nil
                }
            }
            Button(pendingBinding == nil ? "Tamam" : "İptal", role: .cancel) {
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
        } else if let binding = zone.shortcutBinding, binding.isEnabled {
            ShortcutBadgeView(label: binding.displayLabel)
        } else {
            Text("Yok")
                .font(.callout)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var actionButtons: some View {
        if isRecording {
            Button("İptal", action: stopRecording)
                .controlSize(.small)
        } else {
            Button("Değiştir", action: startRecording)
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
            if event.keyCode == UInt16(kVK_Escape) {
                DispatchQueue.main.async { stopRecording() }
                return true
            }

            let flags = event.modifierFlags.intersection(ShortcutBinding.relevantModifiers)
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
            conflictMessage = "En az bir değiştirici tuş (⌃, ⌥, ⌘, ⇧) gerekli."
            pendingBinding = nil
            showConflictAlert = true
        case .systemBlocked(let reason):
            conflictMessage = "Bu kısayol macOS sistemi tarafından kullanılıyor: \(reason). Atanamaz."
            pendingBinding = nil
            showConflictAlert = true
        case .inAppDuplicate(let zoneName):
            conflictMessage = "Bu kısayol zaten \"\(zoneName)\" klasörüne atanmış. Değiştirmek ister misiniz?"
            pendingBinding = binding
            showConflictAlert = true
        case .potentialConflict(let warning):
            conflictMessage = "Uyarı: \(warning). Yine de atamak ister misiniz?"
            pendingBinding = binding
            showConflictAlert = true
        case .none:
            manager.updateShortcut(id: zone.id, binding: binding)
        }
    }
}
