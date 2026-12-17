import SwiftUI

/// Settings: a sidebar that's always visible, so every section is one click away.
struct SettingsView: View {
    enum Section: String, CaseIterable, Identifiable {
        case assistant = "Assistant", blocking = "Blocking", schedules = "Schedules", calendar = "Calendar", stats = "Stats", ai = "AI", general = "General"
        var id: Self { self }
        var icon: String {
            switch self {
            case .assistant: "bubble.left.and.text.bubble.right"
            case .blocking: "nosign"
            case .schedules: "clock"
            case .calendar: "calendar"
            case .stats: "chart.bar"
            case .ai: "sparkles"
            case .general: "gearshape"
            }
        }
    }

    @AppStorage("settings.section") private var section: Section = .blocking

    var body: some View {
        NavigationSplitView(columnVisibility: .constant(.all)) {
            List(Section.allCases, selection: Binding(get: { section }, set: { if let s = $0 { section = s } })) { item in
                Label(item.rawValue, systemImage: item.icon).tag(item)
            }
            // Keep the selection highlight clear of the sidebar's rounded edges.
            .contentMargins(.horizontal, 6, for: .scrollContent)
            .navigationSplitViewColumnWidth(min: 200, ideal: 210, max: 240)
            .toolbar(removing: .sidebarToggle)
        } detail: {
            VStack(alignment: .leading, spacing: 0) {
                Text(section.rawValue)
                    .font(.title.weight(.bold))
                    .padding(.horizontal, 32)
                    .padding(.top, 12)
                    .padding(.bottom, 4)
                page
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .navigationTitle("Settings")
        }
        .frame(minWidth: 900, idealWidth: 980, minHeight: 660, idealHeight: 740)
        .environment(SessionStore.shared)
    }

    @ViewBuilder private var page: some View {
            Group {
                switch section {
                case .assistant: AssistantView()
                case .blocking: BlockingSettingsView()
                case .schedules: SchedulesSettingsView()
                case .calendar: CalendarSettingsView()
                case .stats: StatsView()
                case .ai: AISettingsView()
                case .general: GeneralSettingsView()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }
}
