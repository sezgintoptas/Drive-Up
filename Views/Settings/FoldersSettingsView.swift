import SwiftUI

struct FoldersSettingsView: View {
    @ObservedObject private var manager = DropZoneManager.shared

    @State private var showingAddAlert = false
    @State private var newCategoryName = ""
    @State private var selectedURL: URL?
    @State private var errorMessage: String?
    @State private var expandedZoneID: UUID?

    var body: some View {
        Form {
            Section {
                folderListContent
            } header: {
                folderSectionHeader
            } footer: {
                Text("Finder'da dosya seçip atadığınız kısayollarla bu klasörlere gönderebilirsiniz. Komut tuşu içermeyen kısayollarda Komut ekleyerek kopyalama yapılır. Detaylar için satıra tıklayın.")
            }
        }
        .formStyle(.grouped)
        .alert("Klasöre ad verin", isPresented: $showingAddAlert) {
            TextField("Örn: İndirmeler, Proje Dosyaları…", text: $newCategoryName)
            Button("Vazgeç", role: .cancel) {
                newCategoryName = ""
                selectedURL = nil
            }
            Button("Ekle", action: addNewZone)
                .disabled(newCategoryName.trimmingCharacters(in: .whitespaces).isEmpty)
        } message: {
            Text("Seçilen klasör için kısa ve tanımlayıcı bir ad girin.")
        }
        .errorAlert(message: $errorMessage)
    }

    private func addNewZone() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespaces)
        guard let url = selectedURL, !trimmed.isEmpty else { return }
        do {
            try manager.addDropZone(name: trimmed, url: url)
        } catch {
            errorMessage = "Klasör eklenemedi: \(error.localizedDescription)"
        }
        newCategoryName = ""
        selectedURL = nil
    }

    @ViewBuilder
    private var folderListContent: some View {
        if manager.dropZones.isEmpty && !manager.canUndo {
            ContentUnavailableView {
                Label("Hedef Klasör Yok", systemImage: "tray")
            } description: {
                Text("Dosya bırakmak için bir hedef klasör ekleyin.")
            } actions: {
                Button("Klasör Ekle", action: selectFolder)
            }
            .frame(height: 120)
        } else {
            ForEach(manager.dropZones) { zone in
                VStack(spacing: 0) {
                    ZoneRowView(
                        zone: zone,
                        isExpanded: expandedZoneID == zone.id,
                        onTap: {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                expandedZoneID = expandedZoneID == zone.id ? nil : zone.id
                            }
                        },
                        onDelete: {
                            withAnimation { manager.remove(id: zone.id) }
                            if expandedZoneID == zone.id { expandedZoneID = nil }
                        }
                    )

                    if expandedZoneID == zone.id {
                        ZoneDetailView(zone: zone, manager: manager)
                            .transition(.opacity.combined(with: .move(edge: .top)))
                    }
                }
            }
            .onMove { source, destination in
                manager.dropZones.move(fromOffsets: source, toOffset: destination)
            }
        }
    }

    private var folderSectionHeader: some View {
        HStack {
            Text("Klasörler")
            Spacer()
            if manager.canUndo {
                Button {
                    withAnimation { _ = manager.undoLastRemove() }
                } label: {
                    Label("Geri Al", systemImage: "arrow.uturn.backward")
                        .font(.caption)
                }
                .transition(.opacity.combined(with: .scale))
            }
            Button(action: selectFolder) {
                Label("Ekle", systemImage: "plus")
                    .font(.caption)
            }
        }
    }

    private func selectFolder() {
        FolderPicker.chooseFolder(message: "Hedef olarak eklenecek klasörü seçin", prompt: "Seç") { url in
            selectedURL = url
            newCategoryName = url.lastPathComponent
            showingAddAlert = true
        }
    }
}

private struct ZoneRowView: View {
    let zone: DropZone
    let isExpanded: Bool
    let onTap: () -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: isExpanded ? "folder.fill.badge.gearshape" : "folder.fill")
                .foregroundStyle(isExpanded ? Color.accentColor : .secondary)
                .font(.title3)
                .frame(width: 24)

            VStack(alignment: .leading, spacing: 2) {
                Text(zone.name)
                    .font(.body.weight(isExpanded ? .medium : .regular))
                Text(zone.path)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.middle)
            }

            Spacer()

            if let binding = zone.shortcutBinding, binding.isEnabled {
                ShortcutBadgeView(label: binding.displayLabel)
            }

            Button(role: .destructive, action: onDelete) {
                Image(systemName: "trash")
                    .font(.body)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("\(zone.name) hedef klasörünü kaldır")
        }
        .padding(.vertical, 2)
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}
