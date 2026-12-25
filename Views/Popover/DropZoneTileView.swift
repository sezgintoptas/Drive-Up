import AppKit
import SwiftUI
import UniformTypeIdentifiers

struct DropZoneTileView: View {
    let name: String
    var zoneData: DropZone?
    @Binding var isPreparingDrop: Bool
    @Binding var errorMessage: String?

    @State private var isTargeted = false
    @State private var didAcceptDrop = false

    private var strokeColor: Color {
        if didAcceptDrop { return .green }
        return isTargeted ? .accentColor : Color(nsColor: .separatorColor)
    }

    private var fillColor: Color {
        if didAcceptDrop { return .green.opacity(0.12) }
        return isTargeted ? .accentColor.opacity(0.12) : Color(nsColor: .controlBackgroundColor).opacity(0.5)
    }

    private var foregroundColor: Color {
        didAcceptDrop ? .green : (isTargeted ? .accentColor : .primary)
    }

    private var iconColor: Color {
        didAcceptDrop ? .green : (isTargeted ? .accentColor : .secondary)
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
                    .foregroundStyle(foregroundColor)
                    .lineLimit(2)
            }
            .padding(10)
        }
        .frame(height: 90)
        .accessibilityLabel(accessibilityDescription)
        .accessibilityAddTraits(.isButton)
        .onTapGesture(perform: openInFinder)
        .onDrop(of: [.fileURL], isTargeted: $isTargeted, perform: handleDrop)
    }

    private var accessibilityDescription: String {
        if let zone = zoneData {
            return "\(zone.name) hedef klasörü. Dosya bırakınca taşır, Option ile bırakınca kopyalar."
        }
        return "Nereye klasörü. Bırakınca hedef klasörü seçmenizi ister."
    }

    private func openInFinder() {
        guard let zone = zoneData else { return }
        do {
            try TransferCoordinator.shared.openZoneInFinder(zone)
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
                if let url {
                    urlLock.lock()
                    loadedURLs.append(url)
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
            TransferCoordinator.shared.transfer(sourceURLs: sourceURLs, to: zone, isCopy: isCopy) { error in
                if let error { errorMessage = error.localizedDescription }
            }
            return
        }

        FolderPicker.chooseFolder(
            message: isCopy ? "Dosyaların kopyalanacağı klasörü seçin" : "Dosyaların taşınacağı klasörü seçin",
            prompt: isCopy ? "Buraya Kopyala" : "Buraya Taşı"
        ) { destinationURL in
            TransferCoordinator.shared.transfer(sourceURLs: sourceURLs, toFolderURL: destinationURL, isCopy: isCopy) { error in
                if let error { errorMessage = error.localizedDescription }
            }
        }
    }
}
