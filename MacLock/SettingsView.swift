import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            Tab("Blocking", systemImage: "nosign") { BlockingSettingsView() }
            Tab("Schedules", systemImage: "calendar") { SchedulesSettingsView() }
            Tab("Stats", systemImage: "chart.bar") { StatsView() }
            Tab("AI", systemImage: "sparkles") { AISettingsView() }
            Tab("General", systemImage: "gearshape") { GeneralSettingsView() }
        }
        .frame(width: 560, height: 460)
        .environment(SessionStore.shared)
    }
}
