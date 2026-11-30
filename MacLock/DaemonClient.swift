import Foundation
import os
import ServiceManagement

/// Talks to the root daemon over XPC and manages its registration with launchd.
final class DaemonClient {
    enum Status: Equatable {
        case ready
        /// Registered, but the user hasn't allowed it in System Settings → General → Login Items.
        case needsApproval
        case unavailable(String)
    }

    nonisolated private static let log = Logger(subsystem: MacLockID.app, category: "DaemonClient")
    private let service = SMAppService.daemon(plistName: DaemonPaths.plistName)
    private var connection: NSXPCConnection?

    /// Registers the daemon if needed and reports whether it can be used.
    func ensureRegistered() -> Status {
        switch service.status {
        case .enabled:
            return .ready
        case .requiresApproval:
            return .needsApproval
        case .notRegistered, .notFound:
            do {
                try service.register()
                Self.log.info("Registered daemon")
                return service.status == .enabled ? .ready : .needsApproval
            } catch {
                Self.log.error("Couldn't register daemon: \(error.localizedDescription, privacy: .public)")
                return service.status == .requiresApproval ? .needsApproval : .unavailable(error.localizedDescription)
            }
        @unknown default:
            return .unavailable("Unknown helper status")
        }
    }

    /// Registered but unreachable: launchd can lose track of the app bundle if it was moved or
    /// deleted and reinstalled (the job fails with EX_CONFIG). Registering again points it at
    /// this copy of the app.
    func repair() async -> Status {
        Self.log.notice("Helper is registered but not answering; registering it again")
        // `unregister()` can hang when launchd has lost the job, so don't await it; wait for the
        // status to change instead, then register this copy fresh (no new approval needed).
        service.unregister { @Sendable error in
            if let error { Self.log.error("Unregister failed: \(error.localizedDescription, privacy: .public)") }
        }
        for _ in 0..<20 where service.status == .enabled {
            try? await Task.sleep(for: .milliseconds(500))
        }
        // The status this process sees can stay stale, so register regardless of what it says.
        do {
            try service.register()
            Self.log.notice("Re-registered the helper")
        } catch {
            Self.log.error("Re-register failed: \(error.localizedDescription, privacy: .public)")
        }
        return ensureRegistered()
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    // MARK: Calls

    func startSession(seconds: Int) async -> Session? {
        await call { proxy, reply in proxy.startSession(seconds: seconds) { reply(Self.decode($0)) } } ?? nil
    }

    func startPlannedSession(_ plan: SessionPlan) async -> Session? {
        guard let data = try? JSONEncoder().encode(plan) else { return nil }
        return await call { proxy, reply in proxy.startPlannedSession(data) { reply(Self.decode($0)) } } ?? nil
    }

    func extendSession(seconds: Int) async -> Session? {
        await call { proxy, reply in proxy.extendSession(seconds: seconds) { reply(Self.decode($0)) } } ?? nil
    }

    func currentSession() async -> Session?? {
        await call { proxy, reply in proxy.currentSession { reply(Self.decode($0)) } }
    }

    func blockConfig() async -> BlockConfig? {
        await call { proxy, reply in proxy.blockConfig { reply(Self.decodeConfig($0)) } } ?? nil
    }

    /// Returns the config now in effect and, if the change was refused, why.
    func setBlockConfig(_ config: BlockConfig) async -> (BlockConfig?, String?)? {
        guard let data = try? JSONEncoder().encode(config) else { return nil }
        return await call { proxy, reply in
            proxy.setBlockConfig(data) { reply((Self.decodeConfig($0), $1)) }
        }
    }

    func undoSession() async -> Bool {
        await call { proxy, reply in proxy.undoSession { reply($0) } } ?? false
    }

    func debugEndSession() async -> Bool {
        await call { proxy, reply in proxy.debugEndSession { reply($0) } } ?? false
    }

    /// Runs one XPC call. Returns nil if the daemon couldn't be reached.
    private func call<T: Sendable>(_ body: (MacLockDaemonProtocol, @escaping @Sendable (T) -> Void) -> Void) async -> T? {
        let connection = connect()
        return await withCheckedContinuation { continuation in
            let once = ResumeOnce(continuation)
            let proxy = connection.remoteObjectProxyWithErrorHandler { @Sendable error in
                Self.log.error("XPC error: \(error.localizedDescription, privacy: .public)")
                once.resume(nil)
            } as? MacLockDaemonProtocol
            guard let proxy else { return once.resume(nil) }
            body(proxy) { once.resume($0) }
            // A registered daemon that launchd can't start never answers; don't wait forever.
            Task {
                try? await Task.sleep(for: .seconds(4))
                once.resume(nil)
            }
        }
    }

    private func connect() -> NSXPCConnection {
        if let connection { return connection }
        let connection = NSXPCConnection(machServiceName: MacLockID.daemon, options: .privileged)
        connection.remoteObjectInterface = NSXPCInterface(with: MacLockDaemonProtocol.self)
        connection.invalidationHandler = { @Sendable [weak self] in
            Task { @MainActor in self?.connection = nil }
        }
        connection.resume()
        self.connection = connection
        return connection
    }

    nonisolated private static func decodeConfig(_ data: Data) -> BlockConfig? {
        try? JSONDecoder().decode(BlockConfig.self, from: data)
    }

    nonisolated private static func decode(_ data: Data?) -> Session? {
        data.flatMap { try? JSONDecoder().decode(Session.self, from: $0) }
    }
}

/// XPC can call both the reply and the error handler; resume the continuation only once.
nonisolated private final class ResumeOnce<T: Sendable>: @unchecked Sendable {
    private let lock = NSLock()
    private var continuation: CheckedContinuation<T?, Never>?

    init(_ continuation: CheckedContinuation<T?, Never>) {
        self.continuation = continuation
    }

    func resume(_ value: T?) {
        lock.lock()
        let c = continuation
        continuation = nil
        lock.unlock()
        c?.resume(returning: value)
    }
}
