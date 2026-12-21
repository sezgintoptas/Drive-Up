import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let name: String
    var zoneData: DropZone?
    @State private var isTargeted: Bool = false
    @State private var didAcceptDrop: Bool = false
    @Binding var isProcessing: Bool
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

        isProcessing = true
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
            guard !loadedURLs.isEmpty else {
                isProcessing = false
                return
            }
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
                        lastError = transferBatch(sourceURLs, to: destinationFolderURL, isCopy: isCopy)
                    }
                } catch {
                    lastError = error
                }
                DispatchQueue.main.async {
                    if let error = lastError {
                        errorMessage = error.localizedDescription
                    }
                    isProcessing = false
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
            guard response == .OK, let destinationFolderURL = panel.url else {
                DispatchQueue.main.async { isProcessing = false }
                return
            }

            DispatchQueue.global(qos: .userInitiated).async {
                let targetSecured = destinationFolderURL.startAccessingSecurityScopedResource()
                let lastError = transferBatch(sourceURLs, to: destinationFolderURL, isCopy: isCopy)
                if targetSecured { destinationFolderURL.stopAccessingSecurityScopedResource() }

                DispatchQueue.main.async {
                    if let error = lastError {
                        errorMessage = error.localizedDescription
                    }
                    isProcessing = false
                }
            }
        }
    }

    private func transferBatch(_ sourceURLs: [URL], to destinationFolderURL: URL, isCopy: Bool) -> Error? {
        var lastError: Error?
        for sourceURL in sourceURLs {
            let sourceSecured = sourceURL.startAccessingSecurityScopedResource()
            defer {
                if sourceSecured { sourceURL.stopAccessingSecurityScopedResource() }
            }
            do {
                try FileTransferService.shared.transfer(
                    sourceURL: sourceURL,
                    to: destinationFolderURL,
                    isCopy: isCopy
                )
            } catch {
                lastError = error
            }
        }
        return lastError
    }
}

struct PopoverContentView: View {
    var closeAction: () -> Void
    @ObservedObject private var manager = DropZoneManager.shared
    @State private var isProcessing: Bool = false
    @State private var errorMessage: String?

    let columns = [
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
                .padding(.bottom, 16)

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
                                DropZoneView(name: zone.name, zoneData: zone, isProcessing: $isProcessing, errorMessage: $errorMessage)
                            }
                            DropZoneView(name: "Nereye?", zoneData: nil, isProcessing: $isProcessing, errorMessage: $errorMessage)
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            .padding(20)
            .frame(width: 320, height: 380)

            if isProcessing {
                Color(nsColor: .windowBackgroundColor).opacity(0.6)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    ProgressView()
                        .scaleEffect(1.2)
                    Text("İşleniyor…")
                        .font(.headline)
                        .foregroundStyle(.primary)
                }
                .frame(width: 140, height: 120)
                .background(.regularMaterial)
                .clipShape(.rect(cornerRadius: 16))
                .shadow(color: .black.opacity(0.12), radius: 12, x: 0, y: 4)
                .accessibilityLabel("Dosya işleniyor, lütfen bekleyin.")
                .accessibilityAddTraits(.updatesFrequently)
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
}

#Preview {
    PopoverContentView(closeAction: {})
}
