import Foundation

/// Low-level streaming file and directory copier with byte-level progress and cancellation support.
enum FileStreamCopier {
    private static let chunkSize = 1024 * 1024

    static func copyItem(
        from sourceURL: URL,
        to destinationURL: URL,
        fm: FileManager = .default,
        progressHandler: ((Double) -> Void)?
    ) throws {
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: sourceURL.path, isDirectory: &isDirectory) else {
            throw CocoaError(.fileReadNoSuchFile)
        }

        do {
            if isDirectory.boolValue {
                let totalBytes = max(directorySize(at: sourceURL, fm: fm), 1)
                var copiedBytes: Int64 = 0
                try copyDirectory(
                    from: sourceURL,
                    to: destinationURL,
                    fm: fm,
                    copiedBytes: &copiedBytes,
                    totalBytes: totalBytes,
                    progressHandler: progressHandler
                )
            } else {
                let totalBytes = max(fileSize(at: sourceURL), 1)
                var copiedBytes: Int64 = 0
                try copyFile(
                    from: sourceURL,
                    to: destinationURL,
                    copiedBytes: &copiedBytes,
                    totalBytes: totalBytes,
                    progressHandler: progressHandler
                )
            }
        } catch {
            try? fm.removeItem(at: destinationURL)
            throw error
        }
    }

    private static func copyDirectory(
        from sourceURL: URL,
        to destinationURL: URL,
        fm: FileManager,
        copiedBytes: inout Int64,
        totalBytes: Int64,
        progressHandler: ((Double) -> Void)?
    ) throws {
        if TransferProgressState.shared.isCancelled {
            throw TransferServiceError.cancelled
        }

        try fm.createDirectory(at: destinationURL, withIntermediateDirectories: true)
        let children = try fm.contentsOfDirectory(at: sourceURL, includingPropertiesForKeys: [.isDirectoryKey])

        for child in children {
            if TransferProgressState.shared.isCancelled {
                throw TransferServiceError.cancelled
            }
            let targetChild = destinationURL.appendingPathComponent(child.lastPathComponent)
            let isDir = (try? child.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) ?? false
            if isDir {
                try copyDirectory(from: child, to: targetChild, fm: fm, copiedBytes: &copiedBytes, totalBytes: totalBytes, progressHandler: progressHandler)
            } else {
                try copyFile(from: child, to: targetChild, copiedBytes: &copiedBytes, totalBytes: totalBytes, progressHandler: progressHandler)
            }
        }
    }

    private static func copyFile(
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
            if bytesRead < 0 { throw input.streamError ?? CocoaError(.fileReadUnknown) }
            if bytesRead == 0 { break }

            var totalWritten = 0
            while totalWritten < bytesRead {
                let written = buffer.withUnsafeBytes { rawBuffer -> Int in
                    guard let base = rawBuffer.baseAddress?.assumingMemoryBound(to: UInt8.self) else { return -1 }
                    return output.write(base.advanced(by: totalWritten), maxLength: bytesRead - totalWritten)
                }
                if written <= 0 { throw output.streamError ?? CocoaError(.fileWriteUnknown) }
                totalWritten += written
            }

            copiedBytes += Int64(bytesRead)
            progressHandler?(Double(copiedBytes) / Double(totalBytes))
        }
        progressHandler?(min(Double(copiedBytes) / Double(totalBytes), 1.0))
    }

    private static func fileSize(at url: URL) -> Int64 {
        Int64((try? url.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0)
    }

    private static func directorySize(at url: URL, fm: FileManager) -> Int64 {
        guard let enumerator = fm.enumerator(at: url, includingPropertiesForKeys: [.isRegularFileKey, .fileSizeKey]) else {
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
}
