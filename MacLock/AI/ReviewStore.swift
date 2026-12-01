import Foundation
import Observation
import os

/// Writes the weekly focus review with the AI and keeps the latest one. Automatic once a week
/// when AI features are on; also on demand from the Stats tab.
@Observable
final class ReviewStore {
    static let shared = ReviewStore()

    private(set) var latest: FocusReview?
    private(set) var isWriting = false
    private(set) var lastError: String?

    private let ai: AIService
    private static let log = Logger(subsystem: MacLockID.app, category: "Review")
    private static let lastAttemptKey = "review.lastAutoAttempt"
    private var scheduler: Task<Void, Never>?

    /// Per-user file; the review is the user's own data, not the daemon's.
    private static var fileURL: URL {
        let dir = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("MacLock", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("review.json")
    }

    init(ai: AIService = .shared) {
        self.ai = ai
        latest = (try? Data(contentsOf: Self.fileURL)).flatMap { try? Self.decoder.decode(FocusReview.self, from: $0) }
    }

    /// Checks hourly whether a weekly review is due.
    func startScheduler() {
        scheduler = Task { [weak self] in
            while !Task.isCancelled {
                await self?.writeIfDue()
                try? await Task.sleep(for: .seconds(3600), tolerance: .seconds(300))
            }
        }
    }

    private func writeIfDue(now: Date = Date()) async {
        guard ai.isReady, !isWriting else { return }
        if let latest, now.timeIntervalSince(latest.createdAt) < 7 * 86400 { return }
        // Don't retry a failing request (no credit, offline) more than every 6 hours.
        let lastAttempt = UserDefaults.standard.object(forKey: Self.lastAttemptKey) as? Date ?? .distantPast
        guard now.timeIntervalSince(lastAttempt) > 6 * 3600 else { return }
        UserDefaults.standard.set(now, forKey: Self.lastAttemptKey)
        await write()
    }

    func write() async {
        guard !isWriting else { return }
        isWriting = true
        lastError = nil
        defer { isWriting = false }

        let records = (try? Data(contentsOf: DaemonPaths.statsFile)).map(FocusRecord.parseLog) ?? []
        let now = Date()
        let attempts = AttemptLog.load(since: now.addingTimeInterval(-8 * 86400))
        let (prompt, start, end) = FocusReview.prompt(records: records, attempts: attempts, now: now)
        do {
            let reply = try await ai.send(system: FocusReview.systemPrompt, [.user(prompt)], maxTokens: 8000, schema: FocusReview.schema)
            guard let review = FocusReview.parse(reply.text, periodStart: start, periodEnd: end, createdAt: now) else {
                lastError = "The AI's reply wasn't in the expected format. Try again."
                Self.log.error("Unparseable review: \(reply.text, privacy: .private)")
                return
            }
            latest = review
            try? Self.encoder.encode(review).write(to: Self.fileURL, options: .atomic)
            Self.log.notice("Wrote a weekly review: \(review.headline, privacy: .private)")
        } catch {
            lastError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private static let encoder: JSONEncoder = { let e = JSONEncoder(); e.dateEncodingStrategy = .iso8601; return e }()
    private static let decoder: JSONDecoder = { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }()
}
