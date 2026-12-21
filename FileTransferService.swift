import Foundation

/// Centralizes file move/copy operations and collision-safe destination naming.
final class FileTransferService {
    static let shared = FileTransferService()

    private let formatterLock = NSLock()
    private let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    private init() {}

    /// Moves or copies a single file into `destinationFolderURL`, resolving name collisions safely.
    @discardableResult
    func transfer(sourceURL: URL, to destinationFolderURL: URL, isCopy: Bool) throws -> URL {
        let fileManager = FileManager.default
        let destinationURL = uniqueDestinationURL(for: sourceURL, in: destinationFolderURL, fileManager: fileManager)

        if isCopy {
            try fileManager.copyItem(at: sourceURL, to: destinationURL)
        } else {
            try fileManager.moveItem(at: sourceURL, to: destinationURL)
        }

        NotificationManager.shared.sendNotification(
            sourceURL: sourceURL,
            destinationURL: destinationURL,
            isCopy: isCopy
        )

        return destinationURL
    }

    private func uniqueDestinationURL(for sourceURL: URL, in folderURL: URL, fileManager: FileManager) -> URL {
        let originalURL = folderURL.appendingPathComponent(sourceURL.lastPathComponent)
        guard fileManager.fileExists(atPath: originalURL.path) else {
            return originalURL
        }

        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension
        let timestamp = currentTimestamp()

        var candidate = makeURL(in: folderURL, baseName: "\(baseName)_\(timestamp)", ext: ext)
        var counter = 2
        while fileManager.fileExists(atPath: candidate.path) {
            candidate = makeURL(in: folderURL, baseName: "\(baseName)_\(timestamp)_\(counter)", ext: ext)
            counter += 1
        }
        return candidate
    }

    private func makeURL(in folderURL: URL, baseName: String, ext: String) -> URL {
        let fileName = ext.isEmpty ? baseName : "\(baseName).\(ext)"
        return folderURL.appendingPathComponent(fileName)
    }

    private func currentTimestamp() -> String {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        return timestampFormatter.string(from: Date())
    }
}
