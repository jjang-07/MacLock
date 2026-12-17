import SwiftUI

/// Settings → Calendar: put focus time on a calendar, and the calendar agent.
struct CalendarSettingsView: View {
    @State private var sync = CalendarSync.shared
    @State private var agent = CalendarAgentModel.shared
    @State private var authorized = CalendarAccess.shared.isAuthorized
    @State private var calendars: [EventKitCalendar] = []
    @State private var allCalendars: [EventKitCalendar] = []
    @State private var excluded = CalendarAccess.shared.excludedCalendarIDs

    var body: some View {
        @Bindable var sync = sync
        @Bindable var agent = agent
        Form {
            if !authorized {
                Section {
                    Text("MacLock uses the calendars on this Mac: any account in System Settings → Internet Accounts, including Google, iCloud and Outlook. It only ever changes events it added itself.")
                        .font(.callout)
                    Button("Allow Calendar Access…") {
                        Task {
                            authorized = await CalendarAccess.shared.requestAccess()
                            reload()
                        }
                    }
                }
            } else {
                Section {
                    ForEach(Dictionary(grouping: allCalendars, by: \.account).sorted { $0.key < $1.key }, id: \.key) { account, list in
                        DisclosureGroup {
                            ForEach(list) { cal in
                                Toggle(isOn: Binding(get: { !excluded.contains(cal.id) }, set: { on in
                                    if on { excluded.remove(cal.id) } else { excluded.insert(cal.id) }
                                    CalendarAccess.shared.excludedCalendarIDs = excluded
                                })) {
                                    Label { Text(cal.title) } icon: { Circle().fill(Color(cgColor: cal.color)).frame(width: 10, height: 10) }
                                }
                            }
                        } label: {
                            let on = list.filter { !excluded.contains($0.id) }.count
                            HStack {
                                Text(account).fontWeight(.medium)
                                Spacer()
                                Text(on == list.count ? "All \(list.count)" : "\(on) of \(list.count)").foregroundStyle(.secondary)
                            }
                        }
                    }
                } header: {
                    HStack {
                        Text("Calendars to plan around")
                        Spacer()
                        if !excluded.isEmpty {
                            Button("Include All") {
                                excluded = []
                                CalendarAccess.shared.excludedCalendarIDs = []
                            }
                            .controlSize(.small)
                        }
                    }
                } footer: {
                    Text("The week planner, the calendar agent and the Schedules week view look at every calendar in every account by default, so they see your whole week. Turn off any that shouldn't count, like holidays or a shared team calendar.")
                        .font(.caption).foregroundStyle(.secondary)
                }

                Section("Add focus time to") {
                    Picker("Calendar", selection: $sync.calendarID) {
                        Text("Choose…").tag("")
                        ForEach(Dictionary(grouping: calendars, by: \.account).sorted { $0.key < $1.key }, id: \.key) { account, list in
                            Section(account) {
                                ForEach(list) { Text($0.title).tag($0.id) }
                            }
                        }
                    }
                    Toggle("Log each focus session as an event", isOn: $sync.logSessions)
                    Toggle("Add week planner blocks as events", isOn: $sync.addBlocks)
                    Toggle("Name the task in event titles", isOn: $sync.showTask)
                    Text(sync.showTask ? "For example “🔒 Focus: Essay intro”." : "Every event is titled “🔒 Focus session”.")
                        .font(.caption).foregroundStyle(.secondary)
                    if sync.calendarID.isEmpty && (sync.logSessions || sync.addBlocks) {
                        Label("Choose a calendar to start adding events.", systemImage: "exclamationmark.triangle")
                            .font(.caption).foregroundStyle(.orange)
                    }
                }

                Section {
                    Toggle("Calendar agent", isOn: $agent.enabled)
                    Text("Watches your calendar and focus blocks. When a block is missed (your Mac was asleep or off) or a new event lands on an upcoming one, it suggests a better time from your free slots. Nothing moves until you tap Move It.")
                        .font(.caption).foregroundStyle(.secondary)
                    if agent.enabled {
                        HStack {
                            Button(agent.isChecking ? "Checking…" : "Check Now") { Task { await agent.check() } }
                                .disabled(agent.isChecking)
                            Spacer()
                            if let last = agent.lastChecked {
                                Text("Last checked \(last.formatted(date: .omitted, time: .shortened))")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        Text(AIService.shared.isReady
                             ? "The AI picks the best slot for your habits and explains why."
                             : "AI is off, so it suggests the next free slot. Turn on AI in Settings → AI for smarter picks.")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
        }
        .formStyle(.grouped)
        .contentMargins(.leading, 12, for: .scrollContent)
        .frame(maxWidth: 760, alignment: .leading)
        .onAppear(perform: reload)
    }

    private func reload() {
        authorized = CalendarAccess.shared.isAuthorized
        calendars = CalendarAccess.shared.writableCalendars.map(EventKitCalendar.init)
        allCalendars = CalendarAccess.shared.allCalendars.map(EventKitCalendar.init)
        excluded = CalendarAccess.shared.excludedCalendarIDs
    }
}

/// The agent's suggestions in the menu bar popover, each with Move It / Skip.
struct AgentSuggestionsView: View {
    @State private var agent = CalendarAgentModel.shared
    @State private var error: String?

    var body: some View {
        if agent.enabled, !agent.suggestions.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Calendar agent", systemImage: "calendar.badge.clock").font(.subheadline.weight(.semibold))
                ForEach(agent.suggestions) { s in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(CalendarAgentModel.headline(s.issue)).font(.callout.weight(.medium))
                        if let window = s.newWindow {
                            Text("→ \(CalendarAgentModel.describe(window))").font(.callout)
                        }
                        Text(s.reason).font(.caption).foregroundStyle(.secondary)
                        HStack {
                            if s.newWindow != nil {
                                Button("Move It") { Task { error = await agent.accept(s.id) } }
                                    .buttonStyle(.borderedProminent).controlSize(.small)
                            }
                            Button(s.newWindow == nil ? "OK" : "Skip") { agent.skip(s.id) }.controlSize(.small)
                        }
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.quaternary.opacity(0.5), in: .rect(cornerRadius: 8))
                }
                if let error { Text(error).font(.caption).foregroundStyle(.red) }
            }
        }
    }
}
