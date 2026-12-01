import Foundation

/// Something the lock stopped during a session (M20). Logged by the app, per user, to
/// `~/Library/Application Support/MacLock/attempts.jsonl`.
nonisolated struct BlockedAttempt: Codable, Equatable, Sendable {
    enum Kind: String, Codable, Sendable, CaseIterable {
        case clockClick       // clicked the blocked menu bar clock
        case shortcut         // pressed fn + N
        case notificationCenter   // Notification Center opened another way and was closed
        case app              // launched a blocked app

        var label: String {
            switch self {
            case .clockClick: "Clock clicks"
            case .shortcut: "fn + N"
            case .notificationCenter: "Notification Center"
            case .app: "Blocked apps"
            }
        }
    }

    var time: Date
    var kind: Kind
    /// The app's name, for `.app`.
    var detail: String?
    /// The session it happened in, to measure how far into the session it was.
    var sessionStart: Date

    var minutesIntoSession: Double { max(0, time.timeIntervalSince(sessionStart) / 60) }

    static func parseLog(_ data: Data) -> [BlockedAttempt] {
        let decoder = JSONDecoder()
        return data.split(separator: UInt8(ascii: "\n")).compactMap { try? decoder.decode(BlockedAttempt.self, from: Data($0)) }
    }

    func logLine() -> Data? {
        guard var data = try? JSONEncoder().encode(self) else { return nil }
        data.append(UInt8(ascii: "\n"))
        return data
    }
}

/// Aggregates over blocked attempts, for the Stats tab and the AI (counts only, no timestamps).
nonisolated struct DistractionPatterns: Equatable, Sendable {
    struct Bucket: Equatable, Sendable, Identifiable {
        let label: String
        let count: Int
        var id: String { label }
    }

    let total: Int
    let byKind: [Bucket]
    /// How far into the session: 0-10, 10-30, 30-60, 60+ minutes.
    let byMinute: [Bucket]
    /// Most-tried blocked apps, most first (top 5).
    let topApps: [Bucket]
    let sessions: Int
    /// Attempts per hour of locked time.
    let perHour: Double

    static let minuteBuckets: [(String, Range<Double>)] = [("First 10 min", 0..<10), ("10–30 min", 10..<30),
                                                             ("30–60 min", 30..<60), ("After 60 min", 60..<Double.infinity)]

    /// `attempts` and `records` over the same window (e.g. the last 7 days).
    init(attempts: [BlockedAttempt], records: [FocusRecord]) {
        total = attempts.count
        byKind = BlockedAttempt.Kind.allCases.map { kind in Bucket(label: kind.label, count: attempts.filter { $0.kind == kind }.count) }
        byMinute = Self.minuteBuckets.map { label, range in Bucket(label: label, count: attempts.filter { range.contains($0.minutesIntoSession) }.count) }
        let apps = Dictionary(grouping: attempts.filter { $0.kind == .app }.compactMap(\.detail), by: { $0 }).mapValues(\.count)
        topApps = apps.sorted { $0.value != $1.value ? $0.value > $1.value : $0.key < $1.key }.prefix(5).map { Bucket(label: $0.key, count: $0.value) }
        sessions = Set(attempts.map(\.sessionStart)).count
        let hours = records.reduce(0) { $0 + $1.duration } / 3600
        perHour = hours > 0 ? Double(total) / hours : 0
    }

    /// Plain text for the AI.
    var summary: String {
        guard total > 0 else { return "No blocked attempts." }
        let kinds = byKind.filter { $0.count > 0 }.map { "\($0.label): \($0.count)" }.joined(separator: ", ")
        let minutes = byMinute.map { "\($0.label): \($0.count)" }.joined(separator: ", ")
        var lines = ["\(total) blocked attempts (\(String(format: "%.1f", perHour)) per focused hour).",
                     "By type: \(kinds).", "By time into the session: \(minutes)."]
        if !topApps.isEmpty { lines.append("Apps tried most: \(topApps.map { "\($0.label) (\($0.count))" }.joined(separator: ", ")).") }
        return lines.joined(separator: "\n")
    }
}
