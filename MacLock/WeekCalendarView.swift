import EventKit
import SwiftUI

enum DayItem {
    case event(CalendarAccess.Shown)
    case block(BlockSlot)
    var id: String { switch self { case .event(let e): "e|" + e.id; case .block(let b): "b|" + b.id } }
    var start: Date { switch self { case .event(let e): e.start; case .block(let b): b.window.start } }
    var end: Date { switch self { case .event(let e): e.end; case .block(let b): b.window.end } }
}

struct BlockSlot: Identifiable {
    let name: String
    let window: DateInterval
    var id: String { "\(name)|\(window.start.timeIntervalSince1970)" }
}

/// Settings → Schedules: the next seven days from the user's calendars (every included calendar,
/// in its own color) with MacLock's focus blocks laid over them. Click an event to focus during it.
struct WeekCalendarView: View {
    let schedules: [Schedule]
    /// Adds a one-time focus block covering an event.
    let onFocusDuring: (CalendarAccess.Shown) -> Void

    @State private var events: [CalendarAccess.Shown] = []
    @State private var authorized = CalendarAccess.shared.isAuthorized
    @State private var picked: CalendarAccess.Shown?

    private let firstHour = 7, lastHour = 24
    private let hourHeight: CGFloat = 40
    private var days: [Date] {
        (0..<7).compactMap { Calendar.current.date(byAdding: .day, value: $0, to: Calendar.current.startOfDay(for: .now)) }
    }

    var body: some View {
        Group {
            if authorized {
                grid
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "calendar").font(.largeTitle).foregroundStyle(.secondary)
                    Text("See your week here").font(.headline)
                    Text("MacLock can show events from every calendar on this Mac (Google, iCloud, Outlook…) so you can plan focus time around them.")
                        .font(.callout).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 380)
                    Button("Show My Calendar") {
                        Task { authorized = await CalendarAccess.shared.requestAccess(); reload() }
                    }
                    .buttonStyle(.borderedProminent)
                }
                .frame(maxWidth: .infinity, minHeight: 240)
            }
        }
        .background(.background.secondary, in: .rect(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.5)))
        .onAppear(perform: reload)
        .onReceive(NotificationCenter.default.publisher(for: .EKEventStoreChanged)) { _ in reload() }
    }

    private func reload() {
        authorized = CalendarAccess.shared.isAuthorized
        guard authorized, let start = days.first, let end = Calendar.current.date(byAdding: .day, value: 7, to: start) else { return }
        // MacLock's own block events are drawn from the schedules instead.
        events = CalendarAccess.shared.shownEvents(from: start, to: end).filter { !$0.isMacLock }
    }

    // MARK: Grid

    private var grid: some View {
        VStack(spacing: 0) {
            // Day headers and all-day events.
            HStack(alignment: .top, spacing: 0) {
                Color.clear.frame(width: 44, height: 1)
                ForEach(days, id: \.self) { day in
                    VStack(alignment: .leading, spacing: 3) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated).day()))
                            .font(.caption.weight(Calendar.current.isDateInToday(day) ? .bold : .medium))
                            .foregroundStyle(Calendar.current.isDateInToday(day) ? Color.accentColor : .primary)
                        ForEach(events.filter { $0.isAllDay && Calendar.current.isDate($0.start, inSameDayAs: day) }) { e in
                            Text(e.title).font(.caption2).lineLimit(1)
                                .padding(.horizontal, 4).padding(.vertical, 1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(Color(cgColor: e.color).opacity(0.25), in: .rect(cornerRadius: 3))
                        }
                    }
                    .padding(.horizontal, 3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(.vertical, 6)
            Divider()
            ScrollView {
                HStack(alignment: .top, spacing: 0) {
                    VStack(spacing: 0) {
                        ForEach(firstHour..<lastHour, id: \.self) { hour in
                            Text(hourLabel(hour)).font(.caption2).foregroundStyle(.secondary)
                                .frame(width: 44, height: hourHeight, alignment: .topTrailing).padding(.trailing, 4)
                        }
                    }
                    ForEach(days, id: \.self) { day in dayColumn(day) }
                }
                .padding(.top, 4)
            }
            .defaultScrollAnchor(UnitPoint(x: 0, y: 0.1))
        }
        .padding(.horizontal, 6)
    }

    private func dayColumn(_ day: Date) -> some View {
        let timed = events.filter { !$0.isAllDay && $0.end > day && $0.start < day.addingTimeInterval(86400) }
        let blocks: [BlockSlot] = schedules.filter(\.enabled).flatMap { schedule in
            CalendarAgent.windows(of: schedule, from: day.addingTimeInterval(-1), to: day.addingTimeInterval(86400))
                .map { BlockSlot(name: schedule.name, window: $0) }
        }
        let items = timed.map { DayItem.event($0) } + blocks.map { DayItem.block($0) }
        let placed = Self.columns(for: items)
        return ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                ForEach(firstHour..<lastHour, id: \.self) { _ in
                    Rectangle().fill(.separator.opacity(0.35)).frame(height: 0.5).frame(maxHeight: hourHeight, alignment: .top)
                }
            }
            GeometryReader { geo in
                // Overlapping items share the width side by side, like Calendar does.
                ForEach(placed, id: \.item.id) { p in
                    let width = (geo.size.width - 4) / CGFloat(p.count)
                    Group {
                        switch p.item {
                        case .event(let e): eventBox(e)
                        case .block(let b): blockBox(b.name)
                        }
                    }
                    .frame(width: max(8, width - 2), height: max(16, height(p.item.start, p.item.end, day)))
                    .offset(x: 2 + width * CGFloat(p.column), y: y(p.item.start, day))
                }
                if Calendar.current.isDateInToday(day) {
                    TimelineView(.periodic(from: .now, by: 60)) { ctx in
                        Rectangle().fill(.red).frame(height: 1.5).offset(y: y(ctx.date, day))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: CGFloat(lastHour - firstHour) * hourHeight)
        .overlay(alignment: .leading) { Rectangle().fill(.separator.opacity(0.5)).frame(width: 0.5) }
    }

    /// Lays out a day's items: each overlapping group splits the width into columns.
    static func columns(for items: [DayItem]) -> [(item: DayItem, column: Int, count: Int)] {
        let sorted = items.sorted { ($0.start, $1.end) < ($1.start, $0.end) }
        var result: [(item: DayItem, column: Int, count: Int)] = []
        var group: [(item: DayItem, column: Int)] = []
        var columnEnds: [Date] = []
        var groupEnd = Date.distantPast
        func flush() {
            let count = max(1, columnEnds.count)
            result += group.map { ($0.item, $0.column, count) }
            group = []; columnEnds = []
        }
        for item in sorted {
            if item.start >= groupEnd { flush() }
            if let free = columnEnds.firstIndex(where: { $0 <= item.start }) {
                columnEnds[free] = item.end
                group.append((item, free))
            } else {
                columnEnds.append(item.end)
                group.append((item, columnEnds.count - 1))
            }
            groupEnd = max(groupEnd, item.end)
        }
        flush()
        return result
    }

    private func eventBox(_ e: CalendarAccess.Shown) -> some View {
        let color = Color(cgColor: e.color)
        return Button { picked = e } label: {
            Text(e.title).font(.caption2.weight(.medium)).lineLimit(2)
                .padding(3)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .background(color.opacity(0.28), in: .rect(cornerRadius: 4))
                .overlay(alignment: .leading) { Rectangle().fill(color).frame(width: 2.5) }
                .clipShape(.rect(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .help("\(e.title) · \(e.calendar)")
        .popover(item: Binding(get: { picked?.id == e.id ? picked : nil }, set: { picked = $0 })) { e in
            VStack(alignment: .leading, spacing: 8) {
                Text(e.title).font(.headline)
                Text("\(e.start.formatted(.dateTime.weekday(.wide).hour().minute()))–\(e.end.formatted(date: .omitted, time: .shortened)) · \(e.calendar)")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Focus During This", systemImage: "lock") { onFocusDuring(e); picked = nil }
                    .buttonStyle(.borderedProminent)
                    .disabled(e.start < Date().addingTimeInterval(Schedule.lockLead) || e.end.timeIntervalSince(e.start) > 8 * 3600)
                Text("Adds a one-time focus block for this event's time.").font(.caption2).foregroundStyle(.secondary)
            }
            .padding(14).frame(width: 260)
        }
    }

    private func blockBox(_ name: String) -> some View {
        Label(name, systemImage: "lock.fill").font(.caption2.weight(.semibold)).lineLimit(2)
            .padding(3)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .foregroundStyle(Color.accentColor)
            .background(Color.accentColor.opacity(0.18), in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            .help("MacLock focus block: a session starts automatically")
    }

    private func y(_ date: Date, _ day: Date) -> CGFloat {
        let minutes = date.timeIntervalSince(day) / 60 - Double(firstHour * 60)
        return CGFloat(max(0, min(minutes, Double((lastHour - firstHour) * 60)))) / 60 * hourHeight
    }

    private func height(_ start: Date, _ end: Date, _ day: Date) -> CGFloat { y(end, day) - y(start, day) }

    private func hourLabel(_ hour: Int) -> String {
        Calendar.current.date(bySettingHour: hour % 24, minute: 0, second: 0, of: .now)!.formatted(.dateTime.hour())
    }
}
