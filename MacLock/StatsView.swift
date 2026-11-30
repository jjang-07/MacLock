import Charts
import SwiftUI

/// Focus totals, streaks and the last 14 days.
struct StatsView: View {
    @Environment(SessionStore.self) private var store

    var body: some View {
        let stats = store.stats
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                Tile(title: "Today", value: FocusStats.format(stats.today))
                Tile(title: "This week", value: FocusStats.format(stats.thisWeek))
                Tile(title: "All time", value: FocusStats.format(stats.allTime))
            }
            HStack(spacing: 12) {
                Tile(title: "Current streak", value: Self.days(stats.currentStreak))
                Tile(title: "Longest streak", value: Self.days(stats.longestStreak))
                Tile(title: "Sessions", value: "\(stats.sessionCount)")
            }

            VStack(alignment: .leading, spacing: 8) {
                Text("Last 14 days")
                    .font(.headline)
                Chart(stats.lastDays) { day in
                    BarMark(
                        x: .value("Day", day.date, unit: .day),
                        y: .value("Minutes", day.seconds / 60)
                    )
                    .foregroundStyle(Color.accentColor)
                    .cornerRadius(3)
                }
                .chartYAxisLabel("minutes")
                .chartXAxis {
                    AxisMarks(values: .stride(by: .day, count: 2)) {
                        AxisGridLine()
                        AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                    }
                }
            }
            .frame(maxHeight: .infinity)

            Text("Only sessions that ran to the end are counted.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(20)
        .task {
            // Pick up sessions that finish while the tab is open.
            while !Task.isCancelled {
                store.reloadStats()
                try? await Task.sleep(for: .seconds(10))
            }
        }
    }

    private static func days(_ n: Int) -> String { n == 1 ? "1 day" : "\(n) days" }
}

private struct Tile: View {
    let title: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Text(value)
                .font(.title2.weight(.semibold))
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
    }
}
