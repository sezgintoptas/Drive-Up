import Foundation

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

/// Watches user-selected folders and suggests one-click moves for newly arrived files.
final class FolderWatcherService: ObservableObject {
    static let shared = FolderWatcherService()

    @Published var watchedFolders: [WatchedFolder] = [] {
        didSet { saveFolders() }
    }
    @Published var isEnabled: Bool {
        didSet {
            UserDefaults.standard.set(isEnabled, forKey: enabledKey)
            startAll()
        }
    }
    @Published var suggestions: [WatchedFileSuggestion] = []

    private let foldersKey = "driveUpWatchedFolders"
    private let enabledKey = "driveUpFolderWatcherEnabled"
    private let maxSuggestions = 5
    private let ignoredExtensions: Set<String> = ["download", "crdownload", "part", "tmp", "opdownload"]

    private var monitors: [UUID: DispatchSourceFileSystemObject] = [:]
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
        for (_, monitor) in monitors { monitor.cancel() }
        monitors.removeAll()
        for (_, url) in securityScopedURLs { url.stopAccessingSecurityScopedResource() }
        securityScopedURLs.removeAll()
        knownEntries.removeAll()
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
        guard watchedFolders.contains(where: { $0.id == suggestion.watchedFolderID }) else {
            dismissSuggestion(id: suggestion.id)
            completion?(nil)
            return
        }

        TransferCoordinator.shared.transfer(sourceURLs: [suggestion.fileURL], to: zone, isCopy: false) { [weak self] error in
            if error == nil {
                self?.dismissSuggestion(id: suggestion.id)
            }
            completion?(error)
        }
    }

    private func startWatching(_ folder: WatchedFolder) {
        let folderID = folder.id
        guard let resolvedURL = try? BookmarkHelper.shared.resolveURL(
            from: folder.bookmarkData,
            fallbackPath: folder.path,
            onRenew: { [weak self] newData in
                DispatchQueue.main.async {
                    self?.updateBookmark(forID: folderID, newData: newData)
                }
            }
        ) else {
            return
        }

        if resolvedURL.startAccessingSecurityScopedResource() {
            securityScopedURLs[folderID] = resolvedURL
        }

        let fd = open(resolvedURL.path, O_EVTONLY)
        guard fd >= 0 else {
            if let url = securityScopedURLs.removeValue(forKey: folderID) {
                url.stopAccessingSecurityScopedResource()
            }
            return
        }

        knownEntries[folderID] = listValidEntries(in: resolvedURL)
        let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor: fd, eventMask: [.write, .rename], queue: watchQueue)
        source.setEventHandler { [weak self] in
            self?.handleFolderChange(folder: folder, url: resolvedURL)
        }
        source.setCancelHandler { close(fd) }

        monitors[folderID] = source
        source.resume()
    }

    private func stopWatching(id: UUID) {
        monitors[id]?.cancel()
        monitors.removeValue(forKey: id)
        if let url = securityScopedURLs.removeValue(forKey: id) {
            url.stopAccessingSecurityScopedResource()
        }
        knownEntries.removeValue(forKey: id)
    }

    private func updateBookmark(forID id: UUID, newData: Data) {
        guard let index = watchedFolders.firstIndex(where: { $0.id == id }) else { return }
        watchedFolders[index].bookmarkData = newData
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
        guard let encoded = try? JSONEncoder().encode(watchedFolders) else { return }
        UserDefaults.standard.set(encoded, forKey: foldersKey)
    }

    private func loadFolders() {
        guard let data = UserDefaults.standard.data(forKey: foldersKey),
              let decoded = try? JSONDecoder().decode([WatchedFolder].self, from: data) else {
            return
        }
        watchedFolders = decoded
    }
}
