import SwiftUI
import UniformTypeIdentifiers

struct DropZoneView: View {
    let name: String
    var zoneData: DropZone?
    @State private var isTargeted: Bool = false
    // HIG patterns/drag-and-drop.md: drop kabul edilince kısa onay görseli
    @State private var didAcceptDrop: Bool = false
    @Binding var isProcessing: Bool
    @Binding var errorMessage: String?

    // HIG color: semantic + accent renk, dark mode uyumlu
    private var strokeColor: Color {
        if didAcceptDrop { return .green }
        return isTargeted ? .accentColor : Color(nsColor: .separatorColor)
    }
    private var fillColor: Color {
        if didAcceptDrop { return .green.opacity(0.12) }
        return isTargeted ? .accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor).opacity(0.5)
    }
    private var iconColor: Color { didAcceptDrop ? .green : (isTargeted ? .accentColor : .secondary) }
    private var textColor: Color { didAcceptDrop ? .green : (isTargeted ? .accentColor : .primary) }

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
            let isOptionPressed = NSEvent.modifierFlags.contains(.option)
            // P2-9: Çoklu dosya desteği
            let fileProviders = providers.filter { $0.canLoadObject(ofClass: URL.self) }
            guard !fileProviders.isEmpty else { return false }

            isProcessing = true
            withAnimation { didAcceptDrop = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                withAnimation { didAcceptDrop = false }
            }

            let totalFiles = fileProviders.count
            var processedCount = 0

            for provider in fileProviders {
                _ = provider.loadObject(ofClass: URL.self) { url, error in
                    if let fileURL = url {
                        DispatchQueue.main.async {
                            self.handleFileDrop(sourceURL: fileURL, isCopy: isOptionPressed)
                        }
                    }
                    processedCount += 1
                    if processedCount >= totalFiles {
                        DispatchQueue.main.async { self.isProcessing = false }
                    }
                }
            }
            return true
        }
    }

    private var accessibilityDescription: String {
        if let zone = zoneData {
            return "\(zone.name) hedef klasörü. Dosya bırakınca taşır, Option+bırak kopyalar."
        }
        return "Nereye klasörü. Bırakınca hedef klasörü seçmenizi ister."
    }

    private func openInFinder() {
        if let zone = zoneData {
            do {
                try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationFolderURL in
                    NSWorkspace.shared.open(destinationFolderURL)
                }
            } catch {
                DispatchQueue.main.async {
                    self.errorMessage = "Klasör açılamadı: \(error.localizedDescription)"
                }
            }
        }
    }

    private func handleFileDrop(sourceURL: URL, isCopy: Bool) {
        if let zone = zoneData {
            DispatchQueue.global(qos: .userInitiated).async {
                let sourceSecured = sourceURL.startAccessingSecurityScopedResource()
                do {
                    try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationFolderURL in
                        self.processFileSync(sourceURL: sourceURL, destinationFolderURL: destinationFolderURL, isCopy: isCopy)
                    }
                } catch {
                    DispatchQueue.main.async {
                        self.errorMessage = error.localizedDescription
                        self.isProcessing = false
                    }
                }
                if sourceSecured { sourceURL.stopAccessingSecurityScopedResource() }
            }
        } else {
            let panel = NSOpenPanel()
            panel.message = isCopy ? "Dosyanın kopyalanacağı klasörü seçin" : "Dosyanın taşınacağı klasörü seçin"
            panel.prompt = isCopy ? "Buraya Kopyala" : "Buraya Taşı"
            panel.canChooseFiles = false
            panel.canChooseDirectories = true
            panel.allowsMultipleSelection = false

            NSApp.activate(ignoringOtherApps: true)

            panel.begin { response in
                if response == .OK, let destinationFolderURL = panel.url {
                    DispatchQueue.global(qos: .userInitiated).async {
                        let sourceSecured = sourceURL.startAccessingSecurityScopedResource()
                        let targetSecured = destinationFolderURL.startAccessingSecurityScopedResource()
                        self.processFileSync(sourceURL: sourceURL, destinationFolderURL: destinationFolderURL, isCopy: isCopy)
                        if targetSecured { destinationFolderURL.stopAccessingSecurityScopedResource() }
                        if sourceSecured { sourceURL.stopAccessingSecurityScopedResource() }
                    }
                } else {
                    DispatchQueue.main.async { self.isProcessing = false }
                }
            }
        }
    }

    private func processFileSync(sourceURL: URL, destinationFolderURL: URL, isCopy: Bool) {
        let fileManager = FileManager.default
        let fileName = sourceURL.lastPathComponent
        var destinationURL = destinationFolderURL.appendingPathComponent(fileName)

        if fileManager.fileExists(atPath: destinationURL.path) {
            let nameWithoutExtension = sourceURL.deletingPathExtension().lastPathComponent
            let fileExtension = sourceURL.pathExtension
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyyMMdd_HHmmss"
            let dateString = formatter.string(from: Date())
            let newFileName = fileExtension.isEmpty
                ? "\(nameWithoutExtension)_\(dateString)"
                : "\(nameWithoutExtension)_\(dateString).\(fileExtension)"
            destinationURL = destinationFolderURL.appendingPathComponent(newFileName)
        }

        do {
            if isCopy {
                try fileManager.copyItem(at: sourceURL, to: destinationURL)
            } else {
                try fileManager.moveItem(at: sourceURL, to: destinationURL)
            }
            NotificationManager.shared.sendNotification(sourceURL: sourceURL, destinationURL: destinationURL, isCopy: isCopy)
        } catch {
            DispatchQueue.main.async {
                self.errorMessage = "Dosya işlenemedi: \(error.localizedDescription)"
            }
        }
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
                // HIG: App name header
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

            // HIG: İşlem sırasında overlay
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
        // P0-4: Hata mesajı alert'i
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
