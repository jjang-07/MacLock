import Foundation

/// XPC interface the root daemon exports to the app. Sessions cross the connection as
/// JSON-encoded `Session` data (nil = no active session), which keeps the interface to plain types.
@objc nonisolated protocol MacLockDaemonProtocol {
    /// Starts a session unless one is already active. Replies with the session now in effect.
    func startSession(seconds: Int, reply: @escaping @Sendable (Data?) -> Void)

    /// Starts a session from a JSON-encoded `SessionPlan` (session intent), unless one is active.
    func startPlannedSession(_ plan: Data, reply: @escaping @Sendable (Data?) -> Void)

    /// Adds time to the active session (it can only get longer). Replies with the session, or nil.
    func extendSession(seconds: Int, reply: @escaping @Sendable (Data?) -> Void)

    /// Replies with the active session, or nil.
    func currentSession(reply: @escaping @Sendable (Data?) -> Void)

    /// Replies with the JSON-encoded `BlockConfig`.
    func blockConfig(reply: @escaping @Sendable (Data) -> Void)

    /// Replaces the blocklists. During a session only additions are accepted. Replies with the
    /// config now in effect, plus an error message if the change was refused.
    func setBlockConfig(_ data: Data, reply: @escaping @Sendable (Data, String?) -> Void)

    /// Ends a session started by hand if it's still within its undo window (`Session.undoWindow`).
    /// Replies whether it was undone.
    func undoSession(reply: @escaping @Sendable (Bool) -> Void)

    /// Debug builds only: ends the active session. Release daemons reply false.
    func debugEndSession(reply: @escaping @Sendable (Bool) -> Void)
}

nonisolated enum DaemonPaths {
    /// Root-owned, mode 600: a normal user can't read or edit the session.
    static let stateDirectory = URL(fileURLWithPath: "/Library/Application Support/MacLock", isDirectory: true)
    static let stateFile = stateDirectory.appendingPathComponent("state.json")
    /// Completed sessions, one JSON `FocusRecord` per line. Root-owned, mode 644 so the app can read it.
    static let statsFile = stateDirectory.appendingPathComponent("sessions.jsonl")
    static let plistName = "com.maclock.daemon.plist"
}
