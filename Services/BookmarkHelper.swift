import Foundation

enum BookmarkError: LocalizedError {
    case accessDenied(path: String)
    case resolutionFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .accessDenied(let path):
            return "Klasöre erişim izni sağlanamadı: \(path)"
        case .resolutionFailed(let error):
            return "Klasör konumu çözümlenemedi: \(error.localizedDescription)"
        }
    }
}

/// Manages macOS folder bookmarks cleanly without coupling to UI stores.
final class BookmarkHelper {
    static let shared = BookmarkHelper()

    private init() {}

    /// Creates a bookmark for the given folder URL. Falls back to standard bookmark if security scope is unavailable.
    func createBookmark(for url: URL) throws -> Data {
        if let scoped = try? url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) {
            return scoped
        }
        return try url.bookmarkData(
            options: [],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
    }

    /// Resolves a bookmark to a URL, optionally reporting refreshed data when stale.
    func resolveURL(
        from bookmarkData: Data,
        fallbackPath: String? = nil,
        onRenew: ((Data) -> Void)? = nil
    ) throws -> URL {
        if let resolved = resolveBookmarkData(bookmarkData, options: .withSecurityScope, onRenew: onRenew) {
            return resolved
        }
        if let resolved = resolveBookmarkData(bookmarkData, options: [], onRenew: onRenew) {
            return resolved
        }
        if let fallbackPath, FileManager.default.fileExists(atPath: fallbackPath) {
            let fallbackURL = URL(fileURLWithPath: fallbackPath)
            if let renewed = try? createBookmark(for: fallbackURL) {
                onRenew?(renewed)
            }
            return fallbackURL
        }
        throw BookmarkError.accessDenied(path: fallbackPath ?? "Bilinmeyen konum")
    }

    /// Executes an action with scoped access when applicable and always releases scope afterwards.
    @discardableResult
    func accessResource<T>(
        from bookmarkData: Data,
        fallbackPath: String? = nil,
        onRenew: ((Data) -> Void)? = nil,
        action: (URL) throws -> T
    ) throws -> T {
        let url = try resolveURL(from: bookmarkData, fallbackPath: fallbackPath, onRenew: onRenew)
        let startedScope = url.startAccessingSecurityScopedResource()
        defer {
            if startedScope {
                url.stopAccessingSecurityScopedResource()
            }
        }
        return try action(url)
    }

    private func resolveBookmarkData(
        _ data: Data,
        options: URL.BookmarkResolutionOptions,
        onRenew: ((Data) -> Void)?
    ) -> URL? {
        var isStale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: options,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        ) else {
            return nil
        }

        if isStale, let renewed = try? createBookmark(for: url) {
            onRenew?(renewed)
        }
        return url
    }
}
