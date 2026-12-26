import Foundation

/// Keeps a second copy of the app from running beside the first: two copies are two icons and two screens.
enum OneCopy {
    /// Held open for the life of the app. macOS lets go of the lock when the app ends, also after a crash.
    private static var lock: Int32 = -1

    /// True: this is the only copy. False: another one holds the lock.
    static func claim() -> Bool {
        let files = FileManager.default
        guard let caches = files.urls(for: .cachesDirectory, in: .userDomainMask).first else { return true }
        let folder = caches.appendingPathComponent(Bundle.main.bundleIdentifier ?? "jig-screen")
        try? files.createDirectory(at: folder, withIntermediateDirectories: true)
        lock = open(folder.appendingPathComponent("running.lock").path, O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        // With no file to lock, run: no copy at all is worse than two.
        guard lock >= 0 else { return true }
        return flock(lock, LOCK_EX | LOCK_NB) == 0 || errno != EWOULDBLOCK
    }
}
