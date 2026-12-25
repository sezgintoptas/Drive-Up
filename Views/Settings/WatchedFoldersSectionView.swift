import SwiftUI

struct WatchedFoldersSectionView: View {
    @ObservedObject private var watcher = FolderWatcherService.shared
    @State private var errorMessage: String?

    var body: some View {
        Section("İzlenen Klasörler") {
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
                Button("Klasör Ekle…", action: chooseFolderToWatch)
                Button("İndirilenler") { addQuickFolder(.downloadsDirectory) }
                Button("Masaüstü") { addQuickFolder(.desktopDirectory) }
            }
            .controlSize(.small)
        }
        .errorAlert(message: $errorMessage)
    }

    private func chooseFolderToWatch() {
        FolderPicker.chooseFolder(message: "Yeni dosyalar için izlenecek klasörü seçin", prompt: "İzle") { url in
            addFolder(url)
        }
    }

    private func addQuickFolder(_ directory: FileManager.SearchPathDirectory) {
        guard let url = FileManager.default.urls(for: directory, in: .userDomainMask).first else { return }
        addFolder(url)
    }

    private func addFolder(_ url: URL) {
        do {
            try watcher.addFolder(url: url)
        } catch {
            errorMessage = "Klasör izlemeye eklenemedi: \(error.localizedDescription)"
        }
    }
}
