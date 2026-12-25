import SwiftUI

struct PopoverContentView: View {
    var closeAction: () -> Void

    @ObservedObject private var manager = DropZoneManager.shared
    @ObservedObject private var progressState = TransferProgressState.shared
    @ObservedObject private var watcher = FolderWatcherService.shared
    @State private var isPreparingDrop = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                headerBar
                    .padding(.bottom, 12)

                if !watcher.suggestions.isEmpty && !manager.dropZones.isEmpty {
                    suggestionBanner
                        .padding(.bottom, 12)
                }

                ScrollView {
                    if manager.dropZones.isEmpty {
                        emptyState
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(manager.dropZones) { zone in
                                DropZoneTileView(
                                    name: zone.name,
                                    zoneData: zone,
                                    isPreparingDrop: $isPreparingDrop,
                                    errorMessage: $errorMessage
                                )
                            }
                            DropZoneTileView(
                                name: "Nereye?",
                                zoneData: nil,
                                isPreparingDrop: $isPreparingDrop,
                                errorMessage: $errorMessage
                            )
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(20)
            .frame(width: 320, height: 390)

            if isPreparingDrop || progressState.isTransferring {
                progressOverlay
            }
        }
        .errorAlert(title: "İşlem Başarısız", message: $errorMessage)
    }

    private var headerBar: some View {
        HStack {
            Text("Drive Up")
                .font(.headline)
            Spacer()
            Button(action: closeAction) {
                Image(systemName: "xmark.circle.fill")
                    .foregroundStyle(.secondary)
                    .font(.title3)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Kapat")
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "tray.and.arrow.down")
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
            Text("Henüz hedef klasör eklenmedi")
                .font(.headline)
            Text("Sağ tıklayıp Ayarlar seçeneğiyle klasör ekleyin.")
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
                .font(.subheadline)
        }
        .padding(.top, 50)
        .accessibilityElement(children: .combine)
    }

    private var suggestionBanner: some View {
        let suggestion = watcher.suggestions[0]
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: "sparkles")
                    .foregroundStyle(Color.accentColor)
                    .font(.caption)
                Text(suggestion.fileName)
                    .font(.caption.weight(.medium))
                    .lineLimit(1)
                    .truncationMode(.middle)
                Spacer()
                Button {
                    watcher.dismissSuggestion(id: suggestion.id)
                } label: {
                    Image(systemName: "xmark")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .help("Öneriyi gizle")
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(manager.dropZones) { zone in
                        Button(zone.name) {
                            watcher.moveSuggestion(suggestion, to: zone) { error in
                                if let error { errorMessage = error.localizedDescription }
                            }
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.mini)
                    }
                }
            }
        }
        .padding(8)
        .background(
            RoundedRectangle(cornerRadius: 8)
                .fill(Color.accentColor.opacity(0.08))
        )
    }

    private var progressOverlay: some View {
        ZStack {
            Color(nsColor: .windowBackgroundColor).opacity(0.7)
                .ignoresSafeArea()

            VStack(spacing: 10) {
                if progressState.isTransferring && progressState.totalFiles > 0 {
                    Text(progressState.currentFileName.isEmpty ? "İşleniyor…" : progressState.currentFileName)
                        .font(.callout.weight(.medium))
                        .lineLimit(1)
                        .truncationMode(.middle)

                    ProgressView(value: progressState.progress)
                        .frame(width: 180)

                    HStack {
                        Text("\(min(progressState.completedFiles + 1, progressState.totalFiles)) / \(progressState.totalFiles)")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text("%\(Int(progressState.progress * 100))")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .frame(width: 180)

                    Button("İptal", role: .cancel) {
                        progressState.cancel()
                    }
                    .controlSize(.small)
                } else {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("Hazırlanıyor…")
                        .font(.headline)
                }
            }
            .padding(16)
            .frame(minWidth: 210)
            .background(.regularMaterial)
            .clipShape(.rect(cornerRadius: 16))
            .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
        }
    }
}

#Preview {
    PopoverContentView(closeAction: {})
}
