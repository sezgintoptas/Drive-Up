import AppKit
import Foundation

/// Single entry point that coordinates background file transfers for popover drops, hotkeys, and watched folders.
final class TransferCoordinator {
    static let shared = TransferCoordinator()

    private init() {}

    func transfer(
        sourceURLs: [URL],
        to zone: DropZone,
        isCopy: Bool,
        revealInFinder: Bool = false,
        completion: ((Error?) -> Void)? = nil
    ) {
        let zoneID = zone.id
        let bookmarkData = zone.bookmarkData
        let fallbackPath = zone.path

        DispatchQueue.global(qos: .userInitiated).async {
            var transferredURLs: [URL] = []
            var transferError: Error?

            do {
                try BookmarkHelper.shared.accessResource(
                    from: bookmarkData,
                    fallbackPath: fallbackPath,
                    onRenew: { newData in
                        DispatchQueue.main.async {
                            DropZoneManager.shared.updateBookmark(forID: zoneID, newData: newData)
                        }
                    }
                ) { destinationURL in
                    let result = FileTransferService.shared.transferBatch(
                        sourceURLs: sourceURLs,
                        to: destinationURL,
                        isCopy: isCopy
                    )
                    transferredURLs = result.transferred
                    transferError = result.error
                }
            } catch {
                transferError = error
            }

            DispatchQueue.main.async {
                if revealInFinder && !transferredURLs.isEmpty {
                    NSWorkspace.shared.activateFileViewerSelecting(transferredURLs)
                }
                completion?(transferError)
            }
        }
    }

    func transfer(
        sourceURLs: [URL],
        toFolderURL destinationURL: URL,
        isCopy: Bool,
        completion: ((Error?) -> Void)? = nil
    ) {
        DispatchQueue.global(qos: .userInitiated).async {
            let startedScope = destinationURL.startAccessingSecurityScopedResource()
            defer {
                if startedScope { destinationURL.stopAccessingSecurityScopedResource() }
            }

            let result = FileTransferService.shared.transferBatch(
                sourceURLs: sourceURLs,
                to: destinationURL,
                isCopy: isCopy
            )

            DispatchQueue.main.async {
                completion?(result.error)
            }
        }
    }

    func openZoneInFinder(_ zone: DropZone) throws {
        try BookmarkHelper.shared.accessResource(
            from: zone.bookmarkData,
            fallbackPath: zone.path,
            onRenew: { newData in
                DispatchQueue.main.async {
                    DropZoneManager.shared.updateBookmark(forID: zone.id, newData: newData)
                }
            }
        ) { url in
            NSWorkspace.shared.open(url)
        }
    }
}
