import Foundation
import os

/// Appends completed sessions to `sessions.jsonl`. Only called with the session lock held, so
/// writes never interleave.
enum StatsLog {
    private static let log = Logger(subsystem: MacLockID.daemon, category: "Stats")

    static func append(_ record: FocusRecord) {
        guard let line = record.logLine() else { return }
        let url = DaemonPaths.statsFile
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: DaemonPaths.stateDirectory, withIntermediateDirectories: true,
                                   attributes: [.posixPermissions: 0o755])
            if !fm.fileExists(atPath: url.path) {
                guard fm.createFile(atPath: url.path, contents: nil, attributes: [.posixPermissions: 0o644]) else {
                    throw CocoaError(.fileWriteUnknown)
                }
            }
            let handle = try FileHandle(forWritingTo: url)
            defer { try? handle.close() }
            try handle.seekToEnd()
            try handle.write(contentsOf: line)
            log.notice("Logged a completed \(Int(record.duration))s session")
        } catch {
            log.error("Couldn't log session: \(error.localizedDescription, privacy: .public)")
        }
    }
}
