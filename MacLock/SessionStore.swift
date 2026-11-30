import Foundation
import Observation

/// Mirrors the daemon's session and runs the enforcers while one is active. The daemon is the
/// source of truth: quitting or killing the app ends nothing, and on relaunch the app picks the
/// session back up.
@Observable
final class SessionStore {
    /// The one instance for the app. Creating it has no side effects; `connect()` starts the work.
    static let shared = SessionStore()

    private(set) var session: Session?
    /// Updated once a second while a session runs, so views re-render the countdown.
    private(set) var now = Date()
    private(set) var helperStatus: DaemonClient.Status = .unavailable("Not checked yet")
    private(set) var isStarting = false
    /// The blocklists, as last read from the daemon (defaults until then).
    private(set) var config: BlockConfig = .defaults
    /// Focus totals and streaks, from the daemon's log of completed sessions.
    private(set) var stats: FocusStats = .empty

    private var ticker: Task<Void, Never>?
    /// Consecutive syncs where the helper was registered but didn't answer.
    private var unreachableCount = 0
    private var syncTask: Task<Void, Never>?
    private let daemon: DaemonClient
    private let enforcers: [any Enforcer]

    init(
        daemon: DaemonClient = DaemonClient(),
        enforcers: [any Enforcer] = [ClockBlocker(), ShortcutBlocker(), NotificationCenterWatchdog(), AppBlocker(), FocusController()]
    ) {
        self.daemon = daemon
        self.enforcers = enforcers
    }

    var isActive: Bool { session?.isActive(at: now) ?? false }
    var remaining: TimeInterval { session?.remaining(at: now) ?? 0 }
    var progress: Double { session?.progress(at: now) ?? 0 }

    /// Call once at launch: registers the daemon and resumes any session it holds.
    func connect() {
        checkHelper()
        reloadStats()
        // Keep in step with the daemon (e.g. a session started by a schedule, or after approval).
        syncTask = Task { [weak self] in
            while !Task.isCancelled {
                await self?.sync()
                try? await Task.sleep(for: .seconds(5), tolerance: .seconds(1))
            }
        }
    }

    /// Re-reads the session log (root-owned but world-readable) and recomputes the stats.
    func reloadStats() {
        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        stats = FocusStats(records: records, now: Date())
    }

    func checkHelper() {
        helperStatus = daemon.ensureRegistered()
    }

    func openHelperSettings() {
        daemon.openLoginItemsSettings()
    }

    func start(duration: Duration) {
        guard !isActive, !isStarting, helperStatus == .ready else { return }
        isStarting = true
        Task {
            let seconds = Int(duration.components.seconds)
            apply(await daemon.startSession(seconds: seconds))
            isStarting = false
        }
    }

    /// Starts a session tailored to a task. The helper checks the plan again before starting it.
    func start(plan: SessionPlan) {
        guard !isActive, !isStarting, helperStatus == .ready else { return }
        isStarting = true
        Task {
            apply(await daemon.startPlannedSession(plan))
            isStarting = false
        }
    }

    /// Seconds left to undo a session started by mistake (0 when it can't be undone).
    var undoSecondsLeft: Int { session?.undoSecondsLeft(at: now) ?? 0 }

    /// Ends a session started by mistake, within its first `Session.undoWindow` seconds.
    /// The helper decides; it refuses once the window has passed.
    func undo() {
        guard undoSecondsLeft > 0 else { return }
        Task {
            if await daemon.undoSession() { apply(nil) }
        }
    }

    /// Adds time to the running session. Sessions can only get longer.
    func extend(by duration: Duration) {
        guard isActive else { return }
        Task { apply(await daemon.extendSession(seconds: Int(duration.components.seconds))) }
    }

    /// Asks the daemon to replace the blocklists. Returns an error message if it refused
    /// (e.g. removing something during a session) or couldn't be reached.
    func updateConfig(_ proposed: BlockConfig) async -> String? {
        guard let (latest, refusal) = await daemon.setBlockConfig(proposed) else {
            return "Couldn't reach MacLock's helper."
        }
        if let latest { applyConfig(latest) }
        return refusal
    }

    private func applyConfig(_ latest: BlockConfig) {
        guard latest != config else { return }
        config = latest
        // Newly blocked apps that are already open get closed straight away.
        if let session, isActive { enforcers.forEach { $0.activate(session: session) } }
    }

    #if DEBUG
    /// Tests: asks the helper to undo without the app's own time check, to prove the helper refuses.
    func debugRequestUndo() async -> Bool {
        let undone = await daemon.undoSession()
        if undone { apply(nil) }
        return undone
    }

    /// Development escape hatch. Not compiled into Release builds.
    func debugEnd() {
        Task {
            if await daemon.debugEndSession() { apply(nil) }
        }
    }
    #endif

    private func sync() async {
        if helperStatus != .ready { checkHelper() }
        guard helperStatus == .ready else { return }
        if let latest = await daemon.blockConfig() { applyConfig(latest) }
        // nil = daemon unreachable: keep enforcing whatever we last knew.
        if let current = await daemon.currentSession() {
            unreachableCount = 0
            apply(current)
        } else {
            unreachableCount += 1
            // ~15 s without an answer, then once a minute. Re-registering doesn't touch the saved session.
            if unreachableCount % 12 == 3 { helperStatus = await daemon.repair() }
        }
    }

    private func apply(_ newSession: Session?) {
        now = Date()
        guard let newSession, newSession.isActive(at: now) else {
            if session != nil { finish() }
            return
        }
        guard newSession != session else { return }
        let wasActive = session != nil
        session = newSession
        // Also on changes (e.g. the daemon shifted the session after a clock change), so
        // enforcers that show the time left stay right. Activation is idempotent.
        enforcers.forEach { $0.activate(session: newSession) }
        if !wasActive { startTicking() }
    }

    private func startTicking() {
        ticker?.cancel()
        ticker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1), tolerance: .milliseconds(100))
                guard let self else { return }
                self.now = Date()
                if !self.isActive {
                    // Confirm with the daemon rather than trusting the local clock alone.
                    await self.sync()
                    if self.session.map({ !$0.isActive(at: Date()) }) ?? false { self.finish() }
                }
            }
        }
    }

    private func finish() {
        ticker?.cancel()
        ticker = nil
        enforcers.forEach { $0.deactivate() }
        session = nil
        now = Date()
        // The daemon logs the session as it expires; give it a moment.
        Task {
            try? await Task.sleep(for: .seconds(2))
            reloadStats()
        }
    }
}
