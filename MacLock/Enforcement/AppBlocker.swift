import AppKit
import os

/// Closes blocklisted apps during a session (and, for a session planned around a task, every
/// app it doesn't need).
/// - Already running at session start: asked to quit (so they can save), force-quit after 15 s.
///   (Normally they're already closed: the confirmation step asks them to quit before locking in.)
/// - Launched during the session: force-quit immediately, before a window can show.
final class AppBlocker: Enforcer {
    private static let log = Logger(subsystem: MacLockID.app, category: "AppBlocker")

    private var session: Session?
    private var launchObserver: NSObjectProtocol?
    private let toast = FocusToast()

    /// Bundle IDs to block, from the daemon's config (edited in Settings).
    private var blocklist: Set<String> { SessionStore.shared.config.appBundleIDs }

    isolated deinit {
        deactivate()
    }

    /// Also called again when the session or the blocklist changes, so it sweeps every time.
    func activate(session: Session) {
        self.session = session
        defer {
            for app in NSWorkspace.shared.runningApplications { blockIfListed(app, graceful: true) }
        }
        guard launchObserver == nil else { return }

        launchObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main
        ) { [weak self] note in
            let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
            MainActor.assumeIsolated {
                guard let self, let app else { return }
                self.blockIfListed(app, graceful: false)
            }
        }

    }

    func deactivate() {
        if let launchObserver { NSWorkspace.shared.notificationCenter.removeObserver(launchObserver) }
        launchObserver = nil
        toast.dismiss()
        session = nil
    }

    private func blockIfListed(_ app: NSRunningApplication, graceful: Bool) {
        // Allowlist mode only closes ordinary windowed apps, never background helpers or agents.
        let allowlist = app.activationPolicy == .regular ? session?.allowedApps : nil
        guard AppBlocklist.shouldBlock(app.bundleIdentifier, blocklist: blocklist, allowlist: allowlist) else { return }
        let name = app.localizedName ?? app.bundleIdentifier ?? "App"
        Self.log.info("Blocking \(name, privacy: .public) (\(graceful ? "quit" : "force quit", privacy: .public))")

        if graceful {
            app.terminate()
            DispatchQueue.main.asyncAfter(deadline: .now() + 15) {
                if !app.isTerminated { app.forceTerminate() }
            }
        } else {
            app.forceTerminate()
            showToast(for: name)
            AttemptLog.shared.record(.app, detail: name)
        }
    }

    private func showToast(for name: String) {
        guard let session, let screen = NSScreen.main else { return }
        let remaining = Countdown.focusMessage(remaining: session.remaining(at: Date()))
            .replacingOccurrences(of: " — stay focused.", with: "")
        let anchor = ClockGeometry.fallbackFrame(screen: screen.frame)
        toast.show("\(name) is blocked — \(remaining)", below: anchor)
    }
}
