import SwiftUI
import AppKit

@available(macOS 14.0, *)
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
                Text("Finder'da dosya seçip atadığınız kısayollarla bu klasörlere gönderebilirsiniz. ⌘ içermeyen kısayollarda ⌘ ekleyerek kopyalama yapılır. Satıra tıklayarak detayları düzenleyin.")
            }
        }
        .formStyle(.grouped)
        .alert("Klasöre ad verin", isPresented: $showingAddAlert) {
            TextField("Örn: İndirmeler, Proje Dosyaları…", text: $newCategoryName)
            Button("Vazgeç", role: .cancel) {
                newCategoryName = ""
                selectedURL = nil
            }
            Button("Ekle") {
                addNewZone()
            }
            .disabled(newCategoryName.trimmingCharacters(in: .whitespaces).isEmpty)
        } message: {
            Text("Seçilen klasör için kısa ve tanımlayıcı bir ad girin.")
        }
        .alert("Hata", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }

    private func addNewZone() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespaces)
        if let url = selectedURL, !trimmed.isEmpty {
            do {
                try manager.addDropZone(name: trimmed, url: url)
            } catch {
                errorMessage = "Klasör eklenemedi: \(error.localizedDescription)"
            }
            newCategoryName = ""
            selectedURL = nil
        }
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
            ForEach(Array(manager.dropZones.enumerated()), id: \.element.id) { index, zone in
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
                        ZoneDetailView(zone: zone, index: index, manager: manager)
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
                Button(action: { withAnimation { _ = manager.undoLastRemove() } }) {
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
        let panel = NSOpenPanel()
        panel.message = "Hedef olarak eklenecek klasörü seçin"
        panel.prompt = "Seç"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        panel.begin { response in
            if response == .OK, let url = panel.url {
                self.selectedURL = url
                self.newCategoryName = ""
                self.showingAddAlert = true
            }
        }
    }
}

@available(macOS 14.0, *)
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
                Text(binding.displayLabel)
                    .font(.caption.monospaced())
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.accentColor.opacity(0.12))
                    )
                    .foregroundStyle(Color.accentColor)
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

@available(macOS 14.0, *)
private struct ZoneDetailView: View {
    let zone: DropZone
    let index: Int
    @ObservedObject var manager: DropZoneManager
    @State private var editedName: String
    @State private var errorMessage: String?

    init(zone: DropZone, index: Int, manager: DropZoneManager) {
        self.zone = zone
        self.index = index
        self.manager = manager
        _editedName = State(initialValue: zone.name)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider()

            LabeledContent("Ad") {
                TextField("Zone adı", text: $editedName, onCommit: {
                    let trimmed = editedName.trimmingCharacters(in: .whitespaces)
                    if !trimmed.isEmpty {
                        manager.rename(id: zone.id, to: trimmed)
                    } else {
                        editedName = zone.name
                    }
                })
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

                    Button("Değiştir") { changeFolder() }
                        .controlSize(.small)
                }
            }

            ShortcutRecorderView(zone: zone, manager: manager)

            Button {
                openInFinder()
            } label: {
                Label("Finder'da Aç", systemImage: "folder.badge.gearshape")
            }
            .controlSize(.small)
        }
        .padding(.leading, 34)
        .padding(.vertical, 6)
        .alert("Hata", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage { Text(msg) }
        }
    }

    private func changeFolder() {
        let panel = NSOpenPanel()
        panel.message = "Yeni hedef klasörü seçin"
        panel.prompt = "Seç"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        panel.begin { response in
            if response == .OK, let url = panel.url {
                do {
                    try manager.updatePath(id: zone.id, url: url)
                } catch {
                    errorMessage = "Klasör değiştirilemedi: \(error.localizedDescription)"
                }
            }
        }
    }

    private func openInFinder() {
        do {
            try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { url in
                NSWorkspace.shared.open(url)
            }
        } catch {
            errorMessage = "Klasör açılamadı: \(error.localizedDescription)"
        }
    }
}
