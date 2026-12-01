import Foundation
import Observation
import os

/// Records what the lock stopped during sessions (M20), for Stats and the weekly review.
/// The user's own data: kept in their Library, not the root helper's folder.
@Observable
final class AttemptLog {
    static let shared = AttemptLog()
    private static let log = Logger(subsystem: MacLockID.app, category: "Attempts")

    private(set) var changeCount = 0
    private var last: (kind: BlockedAttempt.Kind, detail: String?, time: Date)?

    static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacLock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("attempts.jsonl")
    }

    func record(_ kind: BlockedAttempt.Kind, detail: String? = nil) {
        guard let session = SessionStore.shared.session else { return }
        let now = Date()
        // A double click or key repeat is one attempt.
        if let last, last.kind == kind, last.detail == detail, now.timeIntervalSince(last.time) < 1.5 { return }
        last = (kind, detail, now)
        let attempt = BlockedAttempt(time: now, kind: kind, detail: detail, sessionStart: session.start)
        guard let line = attempt.logLine() else { return }
        let url = Self.fileURL
        if let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: line)
        } else {
            try? line.write(to: url, options: .atomic)
        }
        changeCount += 1
        Self.log.info("Blocked attempt: \(kind.rawValue, privacy: .public) \(detail ?? "", privacy: .public)")
    }

    static func load(since: Date) -> [BlockedAttempt] {
        ((try? Data(contentsOf: fileURL)).map(BlockedAttempt.parseLog) ?? []).filter { $0.time >= since }
    }
}
