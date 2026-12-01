import SwiftUI

/// "Plan My Week": the AI reads your calendar and focus history and proposes deep-work blocks.
/// You tick the ones you want; they become one-time (or weekly) schedules.
struct WeekPlanView: View {
    @State private var model = WeekPlanModel()
    @State private var ai = AIService.shared
    @State private var goal = ""
    @State private var error: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Plan my week", systemImage: "calendar.badge.clock").font(.title2.weight(.semibold))
            if !ai.isReady {
                Text("Turn on AI features in Settings → AI to plan your week.").foregroundStyle(.secondary)
            } else {
                content
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 540, height: 620)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle, .failed:
            VStack(alignment: .leading, spacing: 10) {
                Text("Anything coming up?").font(.headline)
                TextField("e.g. CS exam Thursday, essay due Friday", text: $goal, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
                Text("The AI reads your calendar for the next week (\(ai.shareEventTitles ? "times and titles" : "times only, shown as busy")), looks at when you usually focus, and proposes deep-work blocks around your events. Nothing is scheduled until you pick blocks and add them.")
                    .font(.caption).foregroundStyle(.secondary)
                if case .failed(let message) = model.phase {
                    Text(message).font(.callout).foregroundStyle(.orange)
                }
                HStack {
                    Spacer()
                    Button("Plan My Week") { model.start(goal: goal) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                }
            }

        case .working:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView().controlSize(.small)
                ForEach(Array(model.status.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.callout).foregroundStyle(.secondary)
                }
                Button("Cancel") { model.cancel() }
            }

        case .proposal:
            if let result = model.result {
                proposal(result)
            }

        case .added(let count):
            VStack(alignment: .leading, spacing: 10) {
                Label("Added \(count) focus block\(count == 1 ? "" : "s") to Settings → Schedules.", systemImage: "checkmark.circle")
                Text("MacLock starts a session at each one. Like any schedule, a block can't be changed in the 10 minutes before it starts.")
                    .font(.caption).foregroundStyle(.secondary)
                Button("Plan Again") { model.cancel() }
            }
        }
    }

    private func proposal(_ result: PlannerAgent.Result) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(result.summary).foregroundStyle(.secondary)
                Spacer()
                if result.approvedByChecker {
                    Label("Checked", systemImage: "checkmark.seal").font(.caption).foregroundStyle(.green)
                        .help("A second AI reviewed this plan against your calendar and habits.")
                }
            }
            if result.blocks.isEmpty {
                Text("No blocks fit. Try again with a different goal.").foregroundStyle(.secondary)
            }
            List(result.blocks) { block in
                Toggle(isOn: Binding(
                    get: { model.selected.contains(block.id) },
                    set: { on in if on { model.selected.insert(block.id) } else { model.selected.remove(block.id) } }
                )) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(block.title).fontWeight(.medium)
                        Text("\(block.start.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())) · \(block.start.formatted(date: .omitted, time: .shortened))–\(block.end.formatted(date: .omitted, time: .shortened)) · \(block.minutes) min\(block.repeatWeekly ? " · every week" : "")")
                            .font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            .listStyle(.bordered)
            ForEach(result.notes, id: \.self) { note in
                Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
            }
            if let error {
                Text(error).font(.callout).foregroundStyle(.red)
            }
            HStack {
                Button("Start Over") { model.cancel() }
                Spacer()
                Button("Add \(model.selected.count) Block\(model.selected.count == 1 ? "" : "s")") {
                    Task { error = await model.addSelected() }
                }
                .buttonStyle(.borderedProminent)
                .disabled(model.selected.isEmpty)
            }
        }
    }
}
