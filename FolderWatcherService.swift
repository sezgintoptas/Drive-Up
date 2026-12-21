import Foundation
import Combine
import AppKit

struct WatchedFolder: Identifiable, Codable, Equatable {
    var id: UUID = UUID()
    var name: String
    var path: String
    var bookmarkData: Data
}

struct WatchedFileSuggestion: Identifiable, Equatable {
    let id: UUID
    let watchedFolderID: UUID
    let watchedFolderName: String
    let fileURL: URL
    let fileName: String
    let detectedAt: Date

    init(watchedFolderID: UUID, watchedFolderName: String, fileURL: URL) {
        self.id = UUID()
        self.watchedFolderID = watchedFolderID
        self.watchedFolderName = watchedFolderName
        self.fileURL = fileURL
        self.fileName = fileURL.lastPathComponent
        self.detectedAt = Date()
    }
}

/// Watches user-selected folders (such as Downloads or Desktop) and suggests one-click moves for new files.
final class FolderWatcherService: ObservableObject {
    static let shared = FolderWatcherService()

    @Published var watchedFolders: [WatchedFolder] = [] {
        didSet { saveFolders() }
    }
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: enabledKey)
            restartAll()
        }
    }
    @Published var suggestions: [WatchedFileSuggestion] = []

    private let foldersKey = "driveUpWatchedFolders"
    private let enabledKey = "driveUpFolderWatcherEnabled"
    private let maxSuggestions = 5
    private let ignoredExtensions: Set<String> = ["download", "crdownload", "part", "tmp", "opdownload"]

    private var monitors: [UUID: DispatchSourceFileSystemObject] = [:]
    private var fileDescriptors: [UUID: Int32] = [:]
    private var securityScopedURLs: [UUID: URL] = [:]
    private var knownEntries: [UUID: Set<String>] = [:]
    private let watchQueue = DispatchQueue(label: "com.driveup.folderwatcher")

    private init() {
        self.isEnabled = UserDefaults.standard.bool(forKey: enabledKey)
        loadFolders()
    }

    func startAll() {
        stopAll()
        guard isEnabled else { return }
        for folder in watchedFolders {
            startWatching(folder)
        }
    }

    func stopAll() {
        for (_, monitor) in monitors {
            monitor.cancel()
        }
        monitors.removeAll()
        for (_, url) in securityScopedURLs {
            url.stopAccessingSecurityScopedResource()
        }
        securityScopedURLs.removeAll()
        fileDescriptors.removeAll()
        knownEntries.removeAll()
    }

    func restartAll() {
        startAll()
    }

    func addFolder(url: URL) throws {
        if watchedFolders.contains(where: { $0.path == url.path }) { return }
        let bookmark = try BookmarkHelper.shared.createBookmark(for: url)
        let folder = WatchedFolder(name: url.lastPathComponent, path: url.path, bookmarkData: bookmark)
        watchedFolders.append(folder)
        if !isEnabled {
            isEnabled = true
        } else {
            startWatching(folder)
        }
    }

    func removeFolder(id: UUID) {
        watchedFolders.removeAll { $0.id == id }
        suggestions.removeAll { $0.watchedFolderID == id }
        stopWatching(id: id)
    }

    func dismissSuggestion(id: UUID) {
        suggestions.removeAll { $0.id == id }
    }

    func moveSuggestion(_ suggestion: WatchedFileSuggestion, to zone: DropZone, completion: ((Error?) -> Void)? = nil) {
        guard let folder = watchedFolders.first(where: { $0.id == suggestion.watchedFolderID }) else {
            dismissSuggestion(id: suggestion.id)
            completion?(nil)
            return
        }

        let sourceURL = suggestion.fileURL
        DispatchQueue.global(qos: .userInitiated).async {
            var moveError: Error?
            do {
                try BookmarkHelper.shared.accessResource(from: folder.bookmarkData) { _ in
                    do {
                        try BookmarkHelper.shared.accessResource(from: zone.bookmarkData) { destinationURL in
                            let result = FileTransferService.shared.transferBatch(
                                sourceURLs: [sourceURL],
                                to: destinationURL,
                                isCopy: false
                            )
                            moveError = result.error
                        }
                    } catch {
                        moveError = error
                    }
                }
            } catch {
                moveError = error
            }

            DispatchQueue.main.async {
                if moveError == nil {
                    self.dismissSuggestion(id: suggestion.id)
                }
                completion?(moveError)
            }
        }
    }

    private func startWatching(_ folder: WatchedFolder) {
        guard let resolvedURL = BookmarkHelper.shared.restoreURL(from: folder.bookmarkData) else { return }
        let didStart = resolvedURL.startAccessingSecurityScopedResource()
        if didStart {
            securityScopedURLs[folder.id] = resolvedURL
        }

        let fd = open(resolvedURL.path, O_EVTONLY)
        guard fd >= 0 else {
            if didStart {
                resolvedURL.stopAccessingSecurityScopedResource()
                securityScopedURLs.removeValue(forKey: folder.id)
            }
            return
        }

        fileDescriptors[folder.id] = fd
        knownEntries[folder.id] = listValidEntries(in: resolvedURL)

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: watchQueue
        )

        source.setEventHandler { [weak self] in
            self?.handleFolderChange(folder: folder, url: resolvedURL)
        }

        source.setCancelHandler {
            close(fd)
        }

        monitors[folder.id] = source
        source.resume()
    }

    private func stopWatching(id: UUID) {
        monitors[id]?.cancel()
        monitors.removeValue(forKey: id)
        if let url = securityScopedURLs.removeValue(forKey: id) {
            url.stopAccessingSecurityScopedResource()
        }
        fileDescriptors.removeValue(forKey: id)
        knownEntries.removeValue(forKey: id)
    }

    private func handleFolderChange(folder: WatchedFolder, url: URL) {
        let current = listValidEntries(in: url)
        let previous = knownEntries[folder.id] ?? []
        knownEntries[folder.id] = current

        let addedNames = current.subtracting(previous).sorted()
        guard !addedNames.isEmpty else { return }

        DispatchQueue.main.async {
            for name in addedNames {
                let fileURL = url.appendingPathComponent(name)
                if self.suggestions.contains(where: { $0.fileURL.path == fileURL.path }) { continue }

                let suggestion = WatchedFileSuggestion(
                    watchedFolderID: folder.id,
                    watchedFolderName: folder.name,
                    fileURL: fileURL
                )
                self.suggestions.insert(suggestion, at: 0)
                if self.suggestions.count > self.maxSuggestions {
                    self.suggestions = Array(self.suggestions.prefix(self.maxSuggestions))
                }

                NotificationManager.shared.sendInfoNotification(
                    title: "Yeni Dosya Algılandı",
                    body: "\(folder.name): \"\(name)\" — taşımak için Drive Up'ı açın."
                )
            }
        }
    }

    private func listValidEntries(in folderURL: URL) -> Set<String> {
        guard let names = try? FileManager.default.contentsOfDirectory(atPath: folderURL.path) else {
            return []
        }
        return Set(names.filter { name in
            guard !name.hasPrefix(".") else { return false }
            let ext = (name as NSString).pathExtension.lowercased()
            return !ignoredExtensions.contains(ext)
        })
    }

    private func saveFolders() {
        if let encoded = try? JSONEncoder().encode(watchedFolders) {
            UserDefaults.standard.set(encoded, forKey: foldersKey)
        }
    }

    private func loadFolders() {
        guard let data = UserDefaults.standard.data(forKey: foldersKey),
              let decoded = try? JSONDecoder().decode([WatchedFolder].self, from: data) else {
            return
        }
        watchedFolders = decoded
    }
}
