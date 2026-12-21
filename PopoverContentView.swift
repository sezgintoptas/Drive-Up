import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let name: String
    var zoneData: DropZone?
    @State private var isTargeted: Bool = false
    @State private var didAcceptDrop: Bool = false
    @Binding var isPreparingDrop: Bool
    @Binding var errorMessage: String?

    private var strokeColor: Color {
        if didAcceptDrop { return .green }
        return isTargeted ? .accentColor : Color(nsColor: .separatorColor)
    }

    private var fillColor: Color {
        if didAcceptDrop { return .green.opacity(0.12) }
        return isTargeted ? .accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor).opacity(0.5)
    }

    private var iconColor: Color {
        didAcceptDrop ? .green : (isTargeted ? .accentColor : .secondary)
    }

    private var textColor: Color {
        didAcceptDrop ? .green : (isTargeted ? .accentColor : .primary)
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 12)
                .fill(fillColor)
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(strokeColor, style: StrokeStyle(lineWidth: 1.5, dash: didAcceptDrop ? [] : [6]))
                )
                .animation(.spring(response: 0.2, dampingFraction: 0.8), value: isTargeted)
                .animation(.easeOut(duration: 0.3), value: didAcceptDrop)

            VStack(spacing: 4) {
                Image(systemName: zoneData == nil ? "questionmark.folder.fill" : "folder.fill")
                    .font(.system(size: 24, weight: .medium))
                    .foregroundStyle(iconColor)

                Text(name)
                    .font(.callout.weight(.medium))
                    .multilineTextAlignment(.center)
                    .foregroundStyle(textColor)
                    .lineLimit(2)
            }
            .padding(10)
        }
        .frame(height: 90)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(.isButton)
        .onTapGesture {
            openInFinder()
        }
        .onDrop(of: [.fileURL], isTargeted: $isTargeted) { providers in
            handleDrop(providers: providers)
        }
    }

    private var accessibilityDescription: String {
        if let zone = zoneData {
            return "\(zone.name) hedef klasörü. Dosya bırakınca taşır, Option+bırak kopyalar."
        }
        return "Nereye klasörü. Bırakınca hedef klasörü seçmenizi ister."
    }

    private func openInFinder() {
        guard let zone = zoneData else { return }
        do {
            try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationFolderURL in
                NSWorkspace.shared.open(destinationFolderURL)
            }
        } catch {
            errorMessage = "Klasör açılamadı: \(error.localizedDescription)"
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        let isCopy = NSEvent.modifierFlags.contains(.option)
        let fileProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
        guard !fileProviders.isEmpty else { return false }

        isPreparingDrop = true
        withAnimation { didAcceptDrop = true }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
            withAnimation { didAcceptDrop = false }
        }

        let group = DispatchGroup()
        let urlLock = NSLock()
        var loadedURLs: [URL] = []

        for provider in fileProviders {
            group.enter()
            _ = provider.loadObject(ofClass: URL.self) { url, _ in
                if let fileURL = url {
                    urlLock.lock()
                    loadedURLs.append(fileURL)
                    urlLock.unlock()
                }
                group.leave()
            }
        }

        group.notify(queue: .main) {
            isPreparingDrop = false
            guard !loadedURLs.isEmpty else { return }
            processDroppedFiles(loadedURLs, isCopy: isCopy)
        }
        return true
    }

    private func processDroppedFiles(_ sourceURLs: [URL], isCopy: Bool) {
        if let zone = zoneData {
            DispatchQueue.global(qos: .userInitiated).async {
                var lastError: Error?
                do {
                    try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationFolderURL in
                        let result = FileTransferService.shared.transferBatch(
                            sourceURLs: sourceURLs,
                            to: destinationFolderURL,
                            isCopy: isCopy,
                            useSecurityScopeForSource: true
                        )
                        lastError = result.error
                    }
                } catch {
                    lastError = error
                }
                DispatchQueue.main.async {
                    if let error = lastError {
                        errorMessage = error.localizedDescription
                    }
                }
            }
            return
        }

        let panel = NSOpenPanel()
        panel.message = isCopy ? "Dosyaların kopyalanacağı klasörü seçin" : "Dosyaların taşınacağı klasörü seçin"
        panel.prompt = isCopy ? "Buraya Kopyala" : "Buraya Taşı"
        panel.canChooseFiles = false
        panel.canChooseDirectories = true
        panel.allowsMultipleSelection = false

        NSApp.activate(ignoringOtherApps: true)

        panel.begin { response in
            guard response == .OK, let destinationFolderURL = panel.url else { return }

            DispatchQueue.global(qos: .userInitiated).async {
                let targetSecured = destinationFolderURL.startAccessingSecurityScopedResource()
                let result = FileTransferService.shared.transferBatch(
                    sourceURLs: sourceURLs,
                    to: destinationFolderURL,
                    isCopy: isCopy,
                    useSecurityScopeForSource: true
                )
                if targetSecured { destinationFolderURL.stopAccessingSecurityScopedResource() }

                DispatchQueue.main.async {
                    if let error = result.error {
                        errorMessage = error.localizedDescription
                    }
                }
            }
        }
    }
}

struct PopoverContentView: View {
    var closeAction: () -> Void
    @ObservedObject private var manager = DropZoneManager.shared
    @ObservedObject private var progressState = TransferProgressState.shared
    @ObservedObject private var watcher = FolderWatcherService.shared
    @State private var isPreparingDrop: Bool = false
    @State private var errorMessage: String?

    private let columns = [
        GridItem(.flexible(), spacing: 12),
        GridItem(.flexible(), spacing: 12)
    ]

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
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
                .padding(.bottom, 12)

                if !watcher.suggestions.isEmpty && !manager.dropZones.isEmpty {
                    suggestionBanner
                        .padding(.bottom, 12)
                }

                ScrollView {
                    if manager.dropZones.isEmpty {
                        VStack(spacing: 12) {
                            Image(systemName: "tray.and.arrow.down")
                                .font(.system(size: 40, weight: .light))
                                .foregroundStyle(.secondary)
                            Text("Henüz hedef klasör eklenmedi")
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text("Sağ tıklayıp Ayarlar…'ı seçerek klasör ekleyin.")
                                .multilineTextAlignment(.center)
                                .foregroundStyle(.secondary)
                                .font(.subheadline)
                        }
                        .padding(.top, 50)
                        .accessibilityElement(children: .combine)
                    } else {
                        LazyVGrid(columns: columns, spacing: 12) {
                            ForEach(manager.dropZones) { zone in
                                DropZoneView(name: zone.name, zoneData: zone, isPreparingDrop: $isPreparingDrop, errorMessage: $errorMessage)
                            }
                            DropZoneView(name: "Nereye?", zoneData: nil, isPreparingDrop: $isPreparingDrop, errorMessage: $errorMessage)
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
        .alert("İşlem Başarısız", isPresented: Binding(
            get: { errorMessage != nil },
            set: { if !$0 { errorMessage = nil } }
        )) {
            Button("Tamam", role: .cancel) { errorMessage = nil }
        } message: {
            if let msg = errorMessage {
                Text(msg)
            }
        }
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
                        .foregroundStyle(.primary)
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
