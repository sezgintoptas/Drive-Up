import Foundation

enum TransferServiceError: LocalizedError {
    case cancelled
    case skipped

    var errorDescription: String? {
        switch self {
        case .cancelled: return "Transfer iptal edildi."
        case .skipped:   return "Dosya atlandı."
        }
    }
}

/// Centralizes file and folder transfers with conflict handling, live byte progress, and cancellation.
final class FileTransferService {
    static let shared = FileTransferService()

    private let chunkSize = 1024 * 1024 // 1 MB
    private let formatterLock = NSLock()
    private let timestampFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd_HHmmss"
        return formatter
    }()

    private init() {}

    /// Transfers a batch of URLs with live progress and cancellation support.
    func transferBatch(
        sourceURLs: [URL],
        to destinationFolderURL: URL,
        isCopy: Bool,
        useSecurityScopeForSource: Bool = false
    ) -> (transferred: [URL], error: Error?) {
        let state = TransferProgressState.shared
        state.beginBatch(totalFiles: sourceURLs.count)
        defer { state.finishBatch() }

        var transferred: [URL] = []
        var lastError: Error?

        for (index, sourceURL) in sourceURLs.enumerated() {
            if state.isCancelled {
                break
            }

            let secured = useSecurityScopeForSource ? sourceURL.startAccessingSecurityScopedResource() : false
            defer {
                if secured { sourceURL.stopAccessingSecurityScopedResource() }
            }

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

    /// Moves or copies a single file/folder, returning nil if skipped due to conflict policy.
    @discardableResult
    func transfer(
        sourceURL: URL,
        to destinationFolderURL: URL,
        isCopy: Bool,
        progressHandler: ((Double) -> Void)? = nil
    ) throws -> URL? {
        let fileManager = FileManager.default
        let state = TransferProgressState.shared

        if state.isCancelled {
            throw TransferServiceError.cancelled
        }

        guard let destinationURL = resolveDestinationURL(
            for: sourceURL,
            in: destinationFolderURL,
            fileManager: fileManager
        ) else {
            throw TransferServiceError.skipped
        }

        if isCopy {
            try copyItemWithProgress(from: sourceURL, to: destinationURL, fileManager: fileManager, progressHandler: progressHandler)
        } else {
            do {
                try fileManager.moveItem(at: sourceURL, to: destinationURL)
                progressHandler?(1.0)
            } catch {
                // Fallback for cross-volume moves: stream copy with progress then remove source.
                try copyItemWithProgress(from: sourceURL, to: destinationURL, fileManager: fileManager, progressHandler: progressHandler)
                try fileManager.removeItem(at: sourceURL)
            }
        }

        NotificationManager.shared.sendNotification(
            sourceURL: sourceURL,
            destinationURL: destinationURL,
            isCopy: isCopy
        )

        return destinationURL
    }

    private func resolveDestinationURL(
        for sourceURL: URL,
        in folderURL: URL,
        fileManager: FileManager
    ) -> URL? {
        let originalURL = folderURL.appendingPathComponent(sourceURL.lastPathComponent)
        guard fileManager.fileExists(atPath: originalURL.path) else {
            return originalURL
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
            return nil
        case .overwrite:
            try? fileManager.removeItem(at: originalURL)
            return originalURL
        case .rename, .ask:
            return uniqueDestinationURL(for: sourceURL, in: folderURL, fileManager: fileManager)
        }
    }

    private func uniqueDestinationURL(for sourceURL: URL, in folderURL: URL, fileManager: FileManager) -> URL {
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

    private func copyItemWithProgress(
        from sourceURL: URL,
        to destinationURL: URL,
        fileManager: FileManager,
        progressHandler: ((Double) -> Void)?
    ) throws {
        var isDirectory: ObjCBool = false
        guard fileManager.fileExists(atPath: sourceURL.path, isDirectory: &isDirectory) else {
            throw CocoaError(.fileReadNoSuchFile)
        }

        if isDirectory.boolValue {
            let totalBytes = max(directorySize(at: sourceURL, fileManager: fileManager), 1)
            var copiedBytes: Int64 = 0
            do {
                try copyDirectory(
                    from: sourceURL,
                    to: destinationURL,
                    fileManager: fileManager,
                    copiedBytes: &copiedBytes,
                    totalBytes: totalBytes,
                    progressHandler: progressHandler
                )
            } catch {
                try? fileManager.removeItem(at: destinationURL)
                throw error
            }
            return
        }

        let totalBytes = fileSize(at: sourceURL)
        var copiedBytes: Int64 = 0
        do {
            try streamCopyFile(
                from: sourceURL,
                to: destinationURL,
                copiedBytes: &copiedBytes,
                totalBytes: max(totalBytes, 1),
                progressHandler: progressHandler
            )
        } catch {
            try? fileManager.removeItem(at: destinationURL)
            throw error
        }
    }

    private func copyDirectory(
        from sourceURL: URL,
        to destinationURL: URL,
        fileManager: FileManager,
        copiedBytes: inout Int64,
        totalBytes: Int64,
        progressHandler: ((Double) -> Void)?
    ) throws {
        if TransferProgressState.shared.isCancelled {
            throw TransferServiceError.cancelled
        }

        try fileManager.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let children = try fileManager.contentsOfDirectory(
            at: sourceURL,
            includingPropertiesForKeys: [.isDirectoryKey],
            options: []
        )

        for child in children {
            if TransferProgressState.shared.isCancelled {
                throw TransferServiceError.cancelled
            }
            let targetChild = destinationURL.appendingPathComponent(child.lastPathComponent)
            let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                try copyDirectory(
                    from: child,
                    to: targetChild,
                    fileManager: fileManager,
                    copiedBytes: &copiedBytes,
                    totalBytes: totalBytes,
                    progressHandler: progressHandler
                )
            } else {
                try streamCopyFile(
                    from: child,
                    to: targetChild,
                    copiedBytes: &copiedBytes,
                    totalBytes: totalBytes,
                    progressHandler: progressHandler
                )
            }
        }
    }

    private func streamCopyFile(
        from sourceURL: URL,
        to destinationURL: URL,
        copiedBytes: inout Int64,
        totalBytes: Int64,
        progressHandler: ((Double) -> Void)?
    ) throws {
        guard let input = InputStream(url: sourceURL),
              let output = OutputStream(url: destinationURL, append: false) else {
            throw CocoaError(.fileWriteUnknown)
        }

        input.open()
        output.open()
        defer {
            input.close()
            output.close()
        }

        var buffer = [UInt8](repeating: 0, count: chunkSize)
        while input.hasBytesAvailable {
            if TransferProgressState.shared.isCancelled {
                throw TransferServiceError.cancelled
            }

            let bytesRead = input.read(&buffer, maxLength: chunkSize)
            if bytesRead < 0 {
                throw input.streamError ?? CocoaError(.fileReadUnknown)
            }
            if bytesRead == 0 {
                break
            }

            var totalWritten = 0
            while totalWritten < bytesRead {
                let written = buffer.withUnsafeBytes { rawBuffer -> Int in
                    guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return -1 }
                    return output.write(base.advanced(by: totalWritten), maxLength: bytesRead - totalWritten)
                }
                if written <= 0 {
                    throw output.streamError ?? CocoaError(.fileWriteUnknown)
                }
                totalWritten += written
            }

            copiedBytes += Int64(bytesRead)
            progressHandler?(Double(copiedBytes) / Double(totalBytes))
        }
        progressHandler?(min(Double(copiedBytes) / Double(totalBytes), 1.0))
    }

    private func fileSize(at url: URL) -> Int64 {
        let values = try? url.resourceValues(forKeys: [.fileSizeKey])
        return Int64(values?.fileSize ?? 0)
    }

    private func directorySize(at url: URL, fileManager: FileManager) -> Int64 {
        guard let enumerator = fileManager.enumerator(
            at: url,
            includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]
        ) else {
            return 0
        }
        var total: Int64 = 0
        for case let itemURL as URL in enumerator {
            let values = try? itemURL.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey])
            if values?.isRegularFile == true {
                total += Int64(values?.fileSize ?? 0)
            }
        }
        return total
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
