import Foundation

enum BookmarkError: LocalizedError {
    case accessDenied(path: String)
    case staleBookmark(path: String)
    case resolutionFailed(underlying: Error)

    var errorDescription: String? {
        switch self {
        case .accessDenied(let path):
            return "Klasöre erişim izni sağlanamadı: \(path)"
        case .staleBookmark(let path):
            return "Bookmark süresi dolmuş, yeniden izin gerekli: \(path)"
        case .resolutionFailed(let error):
            return "Bookmark çözümlenemedi: \(error.localizedDescription)"
        }
    }
}

class BookmarkHelper {
    static let shared = BookmarkHelper()

    private init() {}

    /// Belirtilen URL (klasör veya dosya) için güvenlik kapsamlı yer işareti (bookmark) oluşturur.
    func createBookmark(for url: URL) throws -> Data {
        let bookmarkData = try url.bookmarkData(
            options: .withSecurityScope,
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        )
        return bookmarkData
    }

    /// Bookmark verisini kullanarak asıl URL'i geri döndürür.
    func restoreURL(from bookmarkData: Data) -> URL? {
        var isStale = false
        return try? URL(
            resolvingBookmarkData: bookmarkData,
            options: .withSecurityScope,
            relativeTo: nil,
            bookmarkDataIsStale: &isStale
        )
    }

    /// Stale bookmark'u yeniler. Yeni bookmark Data döner veya nil.
    func renewBookmark(for url: URL) -> Data? {
        return try? createBookmark(for: url)
    }

    /// Bookmark verisini kullanarak kaynağa erişir. Stale bookmark varsa yenilemeye çalışır.
    /// Başarı durumunda (url, yenilenmisBbookmarkData?) döner.
    func accessResource(from bookmarkData: Data, action: (URL) -> Void) throws {
        var isStale = false
        let url: URL
        do {
            url = try URL(
                resolvingBookmarkData: bookmarkData,
                options: .withSecurityScope,
                relativeTo: nil,
                bookmarkDataIsStale: &isStale
            )
        } catch {
            throw BookmarkError.resolutionFailed(underlying: error)
        }

        if isStale {
            // Stale bookmark yenileme denemesi — başarısız olursa yine de devam et
            if let newData = renewBookmark(for: url) {
                DispatchQueue.main.async {
                    DropZoneManager.shared.updateBookmark(for: url, newData: newData)
                }
            }
        }

        guard url.startAccessingSecurityScopedResource() else {
            throw BookmarkError.accessDenied(path: url.path)
        }
        defer { url.stopAccessingSecurityScopedResource() }

        action(url)
    }
}
