import Foundation

/// 保存/恢复用户选择文件或文件夹的 security-scoped bookmark。
enum BookmarkStore {
    static let lastOpenedKey = "KanTu.lastOpenedBookmark"
    static let lastFolderKey = "KanTu.lastFolderBookmark"

    static func save(_ url: URL, key: String = lastOpenedKey) {
        guard let data = try? url.bookmarkData(
            options: [.withSecurityScope],
            includingResourceValuesForKeys: nil,
            relativeTo: nil
        ) else { return }
        UserDefaults.standard.set(data, forKey: key)
    }

    static func resolve(key: String = lastOpenedKey) -> URL? {
        guard let data = UserDefaults.standard.data(forKey: key) else { return nil }
        var stale = false
        guard let url = try? URL(
            resolvingBookmarkData: data,
            options: [.withSecurityScope],
            relativeTo: nil,
            bookmarkDataIsStale: &stale
        ) else { return nil }
        if stale {
            save(url, key: key)
        }
        return url
    }

    static func clear(key: String = lastOpenedKey) {
        UserDefaults.standard.removeObject(forKey: key)
    }
}
