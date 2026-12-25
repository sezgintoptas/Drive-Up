import Foundation

enum TransferServiceError: LocalizedError {
    case cancelled
    case skipped
    case invalidDestination(String)

    var errorDescription: String? {
        switch self {
        case .cancelled:
            return "Transfer iptal edildi."
        case .skipped:
            return "Dosya atlandı."
        case .invalidDestination(let reason):
            return reason
        }
    }
}

private enum ResolvedDestination {
    case skip
    case write(url: URL, replaceExisting: Bool)
}

/// Handles safe single and batch transfers with same-path guards and atomic overwrite protection.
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

    func transferBatch(
        sourceURLs: [URL],
        to destinationFolderURL: URL,
        isCopy: Bool
    ) -> (transferred: [URL], error: Error?) {
        let state = TransferProgressState.shared
        state.beginBatch(totalFiles: sourceURLs.count)
        defer { state.finishBatch() }

        var transferred: [URL] = []
        var lastError: Error?

        for (index, sourceURL) in sourceURLs.enumerated() {
            if state.isCancelled { break }

            state.update(
                currentFileName: sourceURL.lastPathComponent,
                completedFiles: index,
                totalFiles: sourceURLs.count,
                currentFileProgress: 0.0
            )

            do {
                if let destURL = try transfer(
                    sourceURL: sourceURL,
                    to: destinationFolderURL,
                    isCopy: isCopy,
                    progressHandler: { fileProgress in
                        state.update(
                            currentFileName: sourceURL.lastPathComponent,
                            completedFiles: index,
                            totalFiles: sourceURLs.count,
                            currentFileProgress: fileProgress
                        )
                    }
                ) {
                    transferred.append(destURL)
                }
            } catch TransferServiceError.cancelled {
                break
            } catch TransferServiceError.skipped {
                continue
            } catch {
                lastError = error
            }
        }

        return (transferred, lastError)
    }

    @discardableResult
    func transfer(
        sourceURL: URL,
        to destinationFolderURL: URL,
        isCopy: Bool,
        progressHandler: ((Double) -> Void)? = nil
    ) throws -> URL? {
        if TransferProgressState.shared.isCancelled {
            throw TransferServiceError.cancelled
        }

        let fm = FileManager.default
        let source = sourceURL.standardizedFileURL
        let folder = destinationFolderURL.standardizedFileURL

        try validateNotRecursive(source: source, destinationFolder: folder)

        let intendedURL = folder.appendingPathComponent(source.lastPathComponent).standardizedFileURL
        if !isCopy && source == intendedURL {
            throw TransferServiceError.skipped
        }

        let resolution = resolveDestination(for: source, in: folder, isCopy: isCopy, fm: fm)
        guard case .write(let destinationURL, let replaceExisting) = resolution else {
            throw TransferServiceError.skipped
        }

        if isCopy {
            try performSafeCopy(from: source, to: destinationURL, replaceExisting: replaceExisting, fm: fm, progressHandler: progressHandler)
        } else {
            try performSafeMove(from: source, to: destinationURL, replaceExisting: replaceExisting, fm: fm, progressHandler: progressHandler)
        }

        NotificationManager.shared.sendTransferSuccess(sourceURL: source, destinationURL: destinationURL, isCopy: isCopy)
        return destinationURL
    }

    // MARK: - Validation & Conflict Resolution

    private func validateNotRecursive(source: URL, destinationFolder: URL) throws {
        let sourcePrefix = source.path.hasSuffix("/") ? source.path : source.path + "/"
        if destinationFolder.path == source.path || destinationFolder.path.hasPrefix(sourcePrefix) {
            throw TransferServiceError.invalidDestination("\"\(source.lastPathComponent)\" kendi içine aktarılamaz.")
        }
    }

    private func resolveDestination(
        for sourceURL: URL,
        in folderURL: URL,
        isCopy: Bool,
        fm: FileManager
    ) -> ResolvedDestination {
        let originalURL = folderURL.appendingPathComponent(sourceURL.lastPathComponent)
        guard fm.fileExists(atPath: originalURL.path) else {
            return .write(url: originalURL, replaceExisting: false)
        }

        if isCopy && sourceURL.standardizedFileURL == originalURL.standardizedFileURL {
            return .write(url: uniqueDestinationURL(for: sourceURL, in: folderURL, fm: fm), replaceExisting: false)
        }

        var policy = TransferConflictPolicy.current
        if policy == .ask {
            policy = TransferConflictPolicy.promptUser(
                fileName: sourceURL.lastPathComponent,
                destinationFolderName: folderURL.lastPathComponent
            )
        }

        switch policy {
        case .skip:
            return .skip
        case .overwrite:
            return .write(url: originalURL, replaceExisting: true)
        case .rename, .ask:
            return .write(url: uniqueDestinationURL(for: sourceURL, in: folderURL, fm: fm), replaceExisting: false)
        }
    }

    private func uniqueDestinationURL(for sourceURL: URL, in folderURL: URL, fm: FileManager) -> URL {
        let baseName = sourceURL.deletingPathExtension().lastPathComponent
        let ext = sourceURL.pathExtension
        let timestamp = currentTimestamp()

        var candidate = makeURL(in: folderURL, baseName: "\(baseName)_\(timestamp)", ext: ext)
        var counter = 2
        while fm.fileExists(atPath: candidate.path) {
            candidate = makeURL(in: folderURL, baseName: "\(baseName)_\(timestamp)_\(counter)", ext: ext)
            counter += 1
        }
        return candidate
    }

    // MARK: - Safe Copy & Move

    private func performSafeCopy(
        from sourceURL: URL,
        to destinationURL: URL,
        replaceExisting: Bool,
        fm: FileManager,
        progressHandler: ((Double) -> Void)?
    ) throws {
        guard replaceExisting else {
            try FileStreamCopier.copyItem(from: sourceURL, to: destinationURL, fm: fm, progressHandler: progressHandler)
            return
        }

        let stagingURL = temporarySiblingURL(near: destinationURL)
        defer { try? fm.removeItem(at: stagingURL) }

        try FileStreamCopier.copyItem(from: sourceURL, to: stagingURL, fm: fm, progressHandler: progressHandler)
        try replaceItemSafely(existingURL: destinationURL, with: stagingURL, fm: fm)
    }

    private func performSafeMove(
        from sourceURL: URL,
        to destinationURL: URL,
        replaceExisting: Bool,
        fm: FileManager,
        progressHandler: ((Double) -> Void)?
    ) throws {
        if !replaceExisting {
            do {
                try fm.moveItem(at: sourceURL, to: destinationURL)
                progressHandler?(1.0)
            } catch {
                try FileStreamCopier.copyItem(from: sourceURL, to: destinationURL, fm: fm, progressHandler: progressHandler)
                try fm.removeItem(at: sourceURL)
            }
            return
        }

        let stagingURL = temporarySiblingURL(near: destinationURL)
        var movedSourceToStaging = false

        do {
            try fm.moveItem(at: sourceURL, to: stagingURL)
            movedSourceToStaging = true
            progressHandler?(1.0)
            try replaceItemSafely(existingURL: destinationURL, with: stagingURL, fm: fm)
        } catch {
            if movedSourceToStaging {
                // Restore original source file if atomic replace failed.
                if fm.fileExists(atPath: stagingURL.path) && !fm.fileExists(atPath: sourceURL.path) {
                    try? fm.moveItem(at: stagingURL, to: sourceURL)
                }
                throw error
            }

            // Cross-volume fallback: stage copy safely before replacing destination or removing source.
            defer { try? fm.removeItem(at: stagingURL) }
            try FileStreamCopier.copyItem(from: sourceURL, to: stagingURL, fm: fm, progressHandler: progressHandler)
            try replaceItemSafely(existingURL: destinationURL, with: stagingURL, fm: fm)
            try fm.removeItem(at: sourceURL)
        }
    }

    private func replaceItemSafely(existingURL: URL, with newItemURL: URL, fm: FileManager) throws {
        _ = try fm.replaceItemAt(
            existingURL,
            withItemAt: newItemURL,
            backupItemName: ".driveup_backup_\(UUID().uuidString)",
            options: []
        )
    }

    private func temporarySiblingURL(near destinationURL: URL) -> URL {
        destinationURL.deletingLastPathComponent()
            .appendingPathComponent(".driveup_tmp_\(UUID().uuidString)_\(destinationURL.lastPathComponent)")
    }

    private func makeURL(in folderURL: URL, baseName: String, ext: String) -> URL {
        folderURL.appendingPathComponent(ext.isEmpty ? baseName : "\(baseName).\(ext)")
    }

    private func currentTimestamp() -> String {
        formatterLock.lock()
        defer { formatterLock.unlock() }
        return timestampFormatter.string(from: Date())
    }
}
