import Foundation

/// Which apps get closed during a session.
nonisolated enum AppBlocklist {
    static var defaults: [String] { BlockConfig.defaults.apps.map(\.bundleID) }

    /// Never blocked, even if added by mistake: blocking these would break the Mac or MacLock itself.
    static let protected: Set<String> = [
        MacLockID.app,
        "com.apple.finder",
        "com.apple.dock",
        "com.apple.systemuiserver",
        "com.apple.controlcenter",
        "com.apple.loginwindow",
        "com.apple.systempreferences",
        "com.apple.Terminal",
        "com.apple.dt.Xcode",
    ]

    /// `allowlist`: session intent mode, where anything not on it is blocked too.
    static func shouldBlock(_ bundleID: String?, blocklist: some Sequence<String>, allowlist: Set<String>? = nil) -> Bool {
        guard let bundleID, !protected.contains(bundleID) else { return false }
        if blocklist.contains(bundleID) { return true }
        if let allowlist { return !allowlist.contains(bundleID) }
        return false
    }
}
