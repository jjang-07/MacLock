import SwiftUI

/// Recurring lock windows. Schedules that are running or start within 10 minutes are locked:
/// the daemon refuses changes to them, and the UI disables their controls.
struct SchedulesSettingsView: View {
    @Environment(SessionStore.self) private var store
    @Environment(\.openWindow) private var openWindow
    @State private var editing: Schedule?
    @State private var message: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 28) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Your week").font(.title3.weight(.semibold))
                        Spacer()
                        Text("Events from your calendars · \(Image(systemName: "lock.fill")) focus blocks")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                    WeekCalendarView(schedules: store.config.schedules) { event in
                        let cal = Calendar.current
                        let start = cal.component(.hour, from: event.start) * 60 + cal.component(.minute, from: event.start)
                        let minutes = Int(event.end.timeIntervalSince(event.start) / 60)
                        change { $0.schedules.append(Schedule(name: event.title, weekdays: [], start: start, end: (start + minutes) % (24 * 60),
                                                              date: Schedule.dayString(event.start))) }
                    }
                    .frame(height: 480)
                }

                VStack(alignment: .leading, spacing: 10) {
                    HStack(alignment: .firstTextBaseline) {
                        Text("Focus blocks").font(.title3.weight(.semibold))
                        Spacer()
                        if AIService.shared.isReady {
                            Button("Plan My Week…", systemImage: "sparkles") {
                                openWindow(id: WindowID.weekPlan)
                                NSApp.activate()
                            }
                        }
                        Button("Add Schedule…", systemImage: "plus") {
                            editing = Schedule(name: "Focus", weekdays: [2, 3, 4, 5, 6], start: 9 * 60, end: 12 * 60)
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    Text("MacLock starts a session automatically during these times. A schedule can't be changed while it's running or in the 10 minutes before it starts.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                    if let message {
                        Label(message, systemImage: "exclamationmark.triangle").font(.callout).foregroundStyle(.red)
                    }

                    // Re-evaluate locks every few seconds as times pass.
                    TimelineView(.periodic(from: .now, by: 5)) { context in
                        VStack(spacing: 0) {
                            if store.config.schedules.isEmpty {
                                Text("No focus blocks yet. Add one, plan your week, or click an event above and choose Focus During This.")
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity)
                                    .padding(24)
                            }
                            ForEach(Array(store.config.schedules.enumerated()), id: \.element.id) { index, schedule in
                                if index > 0 { Divider() }
                                ScheduleRow(schedule: schedule, locked: schedule.isLocked(at: context.date)) {
                                    editing = schedule
                                } onToggle: { enabled in
                                    change { config in
                                        if let i = config.schedules.firstIndex(where: { $0.id == schedule.id }) {
                                            config.schedules[i].enabled = enabled
                                        }
                                    }
                                } onDelete: {
                                    change { $0.schedules.removeAll { $0.id == schedule.id } }
                                }
                                .padding(.horizontal, 14)
                                .padding(.vertical, 10)
                            }
                        }
                        .background(.background.secondary, in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.5)))
                    }
                }
            }
            .padding(.horizontal, 32)
            .padding(.top, 12).padding(.bottom, 24)
        }
        .disabled(store.helperStatus != .ready)
        .sheet(item: $editing) { schedule in
            ScheduleEditor(schedule: schedule) { saved in
                change { config in
                    if let i = config.schedules.firstIndex(where: { $0.id == saved.id }) {
                        config.schedules[i] = saved
                    } else {
                        config.schedules.append(saved)
                    }
                }
            }
        }
    }

    private func change(_ edit: (inout BlockConfig) -> Void) {
        var proposed = store.config
        edit(&proposed)
        message = nil
        Task { message = await store.updateConfig(proposed) }
    }
}

private struct ScheduleRow: View {
    let schedule: Schedule
    let locked: Bool
    let onEdit: () -> Void
    let onToggle: (Bool) -> Void
    let onDelete: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Toggle("", isOn: Binding(get: { schedule.enabled }, set: { onToggle($0) }))
                .labelsHidden()
                .toggleStyle(.switch)
                .controlSize(.small)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(schedule.name).fontWeight(.medium)
                    if locked { Image(systemName: "lock.fill").font(.caption).foregroundStyle(.orange) }
                }
                Text("\(ScheduleFormat.when(schedule)) · \(ScheduleFormat.time(schedule.start))–\(ScheduleFormat.time(schedule.end))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Edit", action: onEdit)
                .buttonStyle(.borderless)
            Button("Delete", systemImage: "trash", action: onDelete)
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
        }
        .disabled(locked)
        .help(locked ? "Running or starting soon, so it can't be changed right now" : "")
    }
}

private struct ScheduleEditor: View {
    @State var schedule: Schedule
    let onSave: (Schedule) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            TextField("Name", text: $schedule.name)
                .textFieldStyle(.roundedBorder)

            if schedule.date != nil {
                Text("Once, on \(ScheduleFormat.when(schedule))").font(.headline)
                    .help("Planned by the AI. It runs on this day only.")
            } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Days").font(.headline)
                HStack(spacing: 4) {
                    // Monday first; Calendar weekdays are 1 = Sunday … 7 = Saturday.
                    ForEach([2, 3, 4, 5, 6, 7, 1], id: \.self) { day in
                        Toggle(ScheduleFormat.shortDay(day), isOn: Binding(
                            get: { schedule.weekdays.contains(day) },
                            set: { on in if on { schedule.weekdays.insert(day) } else { schedule.weekdays.remove(day) } }
                        ))
                        .toggleStyle(.button)
                    }
                }
            }
            }

            HStack(spacing: 16) {
                DatePicker("From", selection: minutes(\.start), displayedComponents: .hourAndMinute)
                DatePicker("To", selection: minutes(\.end), displayedComponents: .hourAndMinute)
            }
            if schedule.end <= schedule.start {
                Text("Ends the next day (\(schedule.durationMinutes / 60)h \(schedule.durationMinutes % 60)m).")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Save") {
                    onSave(schedule)
                    dismiss()
                }
                .buttonStyle(.borderedProminent)
                .disabled((schedule.date == nil && schedule.weekdays.isEmpty) || schedule.start == schedule.end
                          || schedule.name.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .padding(20)
        .frame(width: 420)
    }

    /// Binds a minutes-after-midnight field to a DatePicker.
    private func minutes(_ keyPath: WritableKeyPath<Schedule, Int>) -> Binding<Date> {
        Binding(
            get: { Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(schedule[keyPath: keyPath] * 60)) },
            set: { date in
                let parts = Calendar.current.dateComponents([.hour, .minute], from: date)
                schedule[keyPath: keyPath] = (parts.hour ?? 0) * 60 + (parts.minute ?? 0)
            }
        )
    }
}

enum ScheduleFormat {
    static func time(_ minutes: Int) -> String {
        let date = Calendar.current.startOfDay(for: .now).addingTimeInterval(TimeInterval(minutes * 60))
        return date.formatted(date: .omitted, time: .shortened)
    }

    static func shortDay(_ weekday: Int) -> String {
        Calendar.current.veryShortWeekdaySymbols[weekday - 1]
    }

    /// "Weekdays", or "Tue, Dec 2" for a one-time schedule.
    static func when(_ schedule: Schedule) -> String {
        guard let date = schedule.date else { return days(schedule.weekdays) }
        return Schedule.day(from: date)?.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()) ?? date
    }

    static func days(_ weekdays: Set<Int>) -> String {
        switch weekdays {
        case Set(1...7): return "Every day"
        case [2, 3, 4, 5, 6]: return "Weekdays"
        case [1, 7]: return "Weekends"
        default:
            let symbols = Calendar.current.shortWeekdaySymbols
            return [2, 3, 4, 5, 6, 7, 1].filter(weekdays.contains).map { symbols[$0 - 1] }.joined(separator: ", ")
        }
    }
}
