import SwiftUI

struct ZoneDetailView: View {
    let zone: DropZone
    @ObservedObject var manager: DropZoneManager

    @State private var editedName: String
    @State private var errorMessage: String?

    init(zone: DropZone, manager: DropZoneManager) {
        self.zone = zone
        self.manager = manager
        _editedName = State(initialValue: zone.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            LabeledContent("Ad") {
                TextField("Klasör adı", text: $editedName, onCommit: saveName)
                    .textFieldStyle(.roundedBorder)
                    .frame(maxWidth: 200)
            }

            LabeledContent("Klasör") {
                HStack(spacing: 6) {
                    Text(zone.path)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .truncationMode(.middle)
                        .frame(maxWidth: 160, alignment: .leading)

                    Button("Değiştir", action: changeFolder)
                        .controlSize(.small)
                }
            }

            ShortcutRecorderView(zone: zone, manager: manager)

            Button(action: openInFinder) {
                Label("Finder'da Aç", systemImage: "folder.badge.gearshape")
            }
            .controlSize(.small)
        }
        .padding(.leading, 34)
        .padding(.vertical, 6)
        .errorAlert(message: $errorMessage)
    }

    private func saveName() {
        let trimmed = editedName.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else {
            editedName = zone.name
            return
        }
        manager.rename(id: zone.id, to: trimmed)
    }

    private func changeFolder() {
        FolderPicker.chooseFolder(message: "Yeni hedef klasörü seçin", prompt: "Seç") { url in
            do {
                try manager.updatePath(id: zone.id, url: url)
            } catch {
                errorMessage = "Klasör değiştirilemedi: \(error.localizedDescription)"
            }
        }
    }

    private func openInFinder() {
        do {
            try TransferCoordinator.shared.openZoneInFinder(zone)
        } catch {
            errorMessage = "Klasör açılamadı: \(error.localizedDescription)"
        }
    }
}
