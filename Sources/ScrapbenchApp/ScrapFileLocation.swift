import Foundation

/// The security-scoped bookmark of the scrap file in the sandboxed build.
/// Nothing else in the app knows about bookmarks: `restore` runs once at
/// launch, `remember` after Choose…, `forget` on "Use default".
enum ScrapFileLocation {
    enum Restored {
        case none
        case resolved(URL)
        case failed(path: String)
    }

    static let bookmarkKey = "fileBookmark"
    private static var accessed: URL?

    /// Resolves the saved bookmark and starts security-scoped access to it
    /// for the life of the process; a stale bookmark is re-saved.
    static func restore(defaults: UserDefaults = .standard) -> Restored {
        guard let data = defaults.data(forKey: bookmarkKey) else { return .none }
        var stale = false
        do {
            let url = try URL(resolvingBookmarkData: data, options: [.withSecurityScope, .withoutUI],
                              relativeTo: nil, bookmarkDataIsStale: &stale)
            // A bookmark follows a file moved to the Trash; opening and
            // autosaving there would lose the scraps on the next Empty Trash.
            if url.pathComponents.contains(where: { $0 == ".Trash" || $0 == ".Trashes" }) {
                return .failed(path: defaults.string(forKey: "filePath") ?? url.path)
            }
            startAccess(url)
            if stale { try? remember(url, defaults: defaults) }
            return .resolved(url)
        } catch {
            NSLog("bookmark did not resolve: \(error)")
            return .failed(path: defaults.string(forKey: "filePath") ?? "?")
        }
    }

    static func remember(_ url: URL, defaults: UserDefaults = .standard) throws {
        let data = try url.bookmarkData(options: .withSecurityScope, includingResourceValuesForKeys: nil, relativeTo: nil)
        defaults.set(data, forKey: bookmarkKey)
        startAccess(url)
    }

    static func forget(defaults: UserDefaults = .standard) {
        defaults.removeObject(forKey: bookmarkKey)
        stopAccess()
    }

    private static func startAccess(_ url: URL) {
        guard accessed != url else { return }
        stopAccess()
        if url.startAccessingSecurityScopedResource() { accessed = url }
    }

    private static func stopAccess() {
        accessed?.stopAccessingSecurityScopedResource()
        accessed = nil
    }
}
