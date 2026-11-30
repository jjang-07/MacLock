import Foundation

/// A single lock session. Times are wall-clock; tamper-resistant timing arrives with the daemon (M8).
nonisolated struct Session: Codable, Equatable, Sendable, Identifiable {
    enum Source: String, Codable, Sendable {
        case manual
        case schedule
    }

    let id: UUID
    let start: Date
    let end: Date
    let source: Source

    init(id: UUID = UUID(), start: Date, duration: Duration, source: Source = .manual) {
        self.id = id
        self.start = start
        self.end = start.addingTimeInterval(TimeInterval(duration.components.seconds))
        self.source = source
    }

    private init(id: UUID, start: Date, end: Date, source: Source) {
        self.id = id
        self.start = start
        self.end = end
        self.source = source
    }

    /// The same session moved in time, e.g. to undo a change to the system clock.
    func shifted(by seconds: TimeInterval) -> Session {
        Session(id: id, start: start.addingTimeInterval(seconds), end: end.addingTimeInterval(seconds), source: source)
    }

    /// The same session ending at `newEnd`, if that's later. A session never gets shorter.
    func extended(to newEnd: Date) -> Session {
        newEnd > end ? Session(id: id, start: start, end: newEnd, source: source) : self
    }

    var totalSeconds: TimeInterval { end.timeIntervalSince(start) }

    /// How long after starting a session by hand it can still be undone, in case it was a misclick.
    /// The one exception to "no early exit"; long enough to notice, too short to talk yourself out of it.
    static let undoWindow: TimeInterval = 10

    /// Sessions started by a schedule can't be undone: nobody clicked anything by mistake.
    func canUndo(at now: Date) -> Bool {
        source == .manual && now >= start && now.timeIntervalSince(start) < Self.undoWindow
    }

    func undoSecondsLeft(at now: Date) -> Int {
        canUndo(at: now) ? Int((Self.undoWindow - now.timeIntervalSince(start)).rounded(.up)) : 0
    }

    func remaining(at now: Date) -> TimeInterval { max(0, end.timeIntervalSince(now)) }

    func isActive(at now: Date) -> Bool { now >= start && now < end }

    /// 0 at start, 1 at end.
    func progress(at now: Date) -> Double {
        guard totalSeconds > 0 else { return 1 }
        return min(1, max(0, now.timeIntervalSince(start) / totalSeconds))
    }
}

nonisolated enum Countdown {
    /// "23:41" under an hour, "1:05:09" at or above. Rounds up so it never shows 0:00 while active.
    static func format(_ seconds: TimeInterval) -> String {
        let total = Int(seconds.rounded(.up))
        let h = total / 3600, m = total % 3600 / 60, s = total % 60
        return h > 0
            ? String(format: "%d:%02d:%02d", h, m, s)
            : String(format: "%d:%02d", m, s)
    }
}
