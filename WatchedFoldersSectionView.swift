import SwiftUI
import AppKit

@available(macOS 14.0, *)
struct WatchedFoldersSectionView: View {
    @ObservedObject private var watcher = FolderWatcherService.shared
    @State private var errorMessage: String?

    var body: some View {
        Section {
            Toggle(isOn: $watcher.isEnabled) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Klasör İzlemeyi Etkinleştir")
                    Text("Yeni gelen dosyalar için tek tıkla taşıma önerisi gösterir.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if watcher.watchedFolders.isEmpty {
                Text("Henüz izlenen klasör eklenmedi. İndirilenler veya Masaüstü ekleyebilirsiniz.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(watcher.watchedFolders) { folder in
                    HStack(spacing: 8) {
                        Image(systemName: "eye")
                            .foregroundStyle(Color.accentColor)
                            .frame(width: 20)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(folder.name)
                                .font(.body)
                            Text(folder.path)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                                .truncationMode(.middle)
                        }

                        Spacer()

                        Button(role: .destructive) {
                            watcher.removeFolder(id: folder.id)
                        } label: {
                            Image(systemName: "trash")
                                .font(.caption)
                        }
                        .buttonStyle(.borderless)
                        .help("\(folder.name) izlemesini kaldır")
                    }
                }
            }

            HStack(spacing: 8) {
                Button("Klasör Ekle…") {
                    chooseFolderToWatch()
                }
                .controlSize(.small)

                Button("İndirilenler") {
                    addQuickFolder(.downloadsDirectory)
                }
                .controlSize(.small)

                Button("Masaüstü") {
                    addQuickFolder(.desktopDirectory)
                }
                .controlSize(.small)
            }
        } header: {
            Text("İzlenen Klasörler")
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

    private func chooseFolderToWatch() {
        let panel = NSOpenPanel()
        panel.message = "Yeni dosyalar için izlenecek klasörü seçin"
        panel.prompt = "İzle"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        panel.begin { response in
            guard response == .OK, let url = panel.url else { return }
            do {
                try watcher.addFolder(url: url)
            } catch {
                errorMessage = "Klasör izlemeye eklenemedi: \(error.localizedDescription)"
            }
        }
    }

    private func addQuickFolder(_ directory: FileManager.SearchPathDirectory) {
        guard let url = FileManager.default.urls(for: directory, in: .userDomainMask).first else { return }
        do {
            try watcher.addFolder(url: url)
        } catch {
            errorMessage = "Klasör izlemeye eklenemedi: \(error.localizedDescription)"
        }
    }
}
