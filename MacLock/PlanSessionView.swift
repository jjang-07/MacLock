import SwiftUI

/// "Plan a Session": describe the task, answer the AI's questions, edit its proposal, lock in.
struct PlanSessionView: View {
    @State private var model = IntentModel()
    @State private var store = SessionStore.shared
    @State private var ai = AIService.shared
    @State private var task = ""
    @State private var freeAnswer = ""
    @State private var confirming = false
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Plan a session", systemImage: "sparkles").font(.title2.weight(.semibold))

            if !ai.isReady {
                Text("Turn on AI features in Settings → AI to plan sessions around a task.")
                    .foregroundStyle(.secondary)
            } else if store.isActive {
                Text("A session is already running.").foregroundStyle(.secondary)
            } else {
                content
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(width: 520, height: 600)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle, .failed:
            VStack(alignment: .leading, spacing: 10) {
                Text("What are you working on?").font(.headline)
                TextField("e.g. Write the intro of my CS193T essay", text: $task, axis: .vertical)
                    .lineLimit(2...4)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { model.start(task: task) }
                Text("The AI looks at your apps and recent sessions, may ask a question, then proposes which apps to keep and how long to lock in. Nothing locks until you approve.")
                    .font(.caption).foregroundStyle(.secondary)
                if case .failed(let message) = model.phase {
                    Text(message).font(.callout).foregroundStyle(.orange)
                }
                HStack {
                    Spacer()
                    Button("Plan It") { model.start(task: task) }
                        .buttonStyle(.borderedProminent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(task.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }

        case .working:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView().controlSize(.small)
                ForEach(Array(model.status.enumerated()), id: \.offset) { _, line in
                    Text(line).font(.callout).foregroundStyle(.secondary)
                }
                Button("Cancel") { model.reset() }
            }

        case .question(let question, let options):
            VStack(alignment: .leading, spacing: 10) {
                Text(question).font(.headline)
                ForEach(options, id: \.self) { option in
                    Button(option) { model.answer(option) }
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack {
                    TextField("Or type an answer", text: $freeAnswer)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit { send() }
                    Button("Send") { send() }.disabled(freeAnswer.isEmpty)
                }
            }

        case .proposal:
            if confirming, let plan = model.plan {
                confirm(plan)
            } else {
                proposal
            }
        }
    }

    private func send() {
        model.answer(freeAnswer)
        freeAnswer = ""
    }

    @ViewBuilder private var proposal: some View {
        if let plan = Binding($model.plan) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack {
                        Text(plan.wrappedValue.task).font(.headline)
                        Spacer()
                        if model.approvedByChecker {
                            Label("Checked", systemImage: "checkmark.seal").font(.caption).foregroundStyle(.green)
                                .help("A second AI reviewed this plan against your task.")
                        }
                    }
                    Text(plan.wrappedValue.reason).foregroundStyle(.secondary)

                    Stepper(value: plan.minutes, in: SessionPlan.minutes, step: 5) {
                        Text("Length: \(plan.wrappedValue.minutes) min").monospacedDigit()
                    }

                    if plan.wrappedValue.allowedApps != nil {
                        allowedApps(plan)
                    } else {
                        Text("Apps: your usual blocklist.").font(.callout)
                    }

                    if !plan.wrappedValue.extraWebsites.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            Text("Also blocked this session").font(.subheadline.weight(.medium))
                            Text(plan.wrappedValue.extraWebsites.joined(separator: ", ")).font(.callout)
                        }
                    }

                    ForEach(model.notes, id: \.self) { note in
                        Label(note, systemImage: "info.circle").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }
            HStack {
                Button("Start Over") { model.reset() }
                Spacer()
                Button("Lock In…") { confirming = true }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func allowedApps(_ plan: Binding<SessionPlan>) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Keep open (everything else is closed)").font(.subheadline.weight(.medium))
            ForEach(plan.wrappedValue.allowedApps ?? [], id: \.bundleID) { app in
                HStack {
                    Text(app.name)
                    Spacer()
                    Button("Remove") { plan.wrappedValue.allowedApps?.removeAll { $0.bundleID == app.bundleID } }
                        .controlSize(.small)
                }
            }
            Menu("Add an App") {
                ForEach(model.addableApps, id: \.bundleID) { app in
                    Button(app.name) { plan.wrappedValue.allowedApps?.append(app) }
                }
            }
            .fixedSize()
            Text("Finder, System Settings and Terminal always stay available.")
                .font(.caption).foregroundStyle(.secondary)
        }
    }

    private func confirm(_ plan: SessionPlan) -> some View {
        let ends = Date().addingTimeInterval(TimeInterval(plan.minutes * 60))
        return VStack(alignment: .leading, spacing: 12) {
            Text("Lock in for \(plan.minutes) min?").font(.headline)
            VStack(alignment: .leading, spacing: 4) {
                Label("Notification Center", systemImage: "bell.slash")
                if let apps = plan.allowedApps {
                    Label("Every app except \(apps.isEmpty ? "system apps" : apps.map(\.name).joined(separator: ", "))", systemImage: "nosign")
                } else {
                    Label("\(store.config.apps.count) apps", systemImage: "nosign")
                }
                Label("\(store.config.websites.count + plan.extraWebsites.count) websites", systemImage: "globe")
                Label("Until \(ends.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
            }
            let closing = store.appsToClose(for: .plan(plan)).compactMap(\.localizedName)
            if !closing.isEmpty {
                Label("Closes now: \(closing.joined(separator: ", ")). Each app will ask you to save first.", systemImage: "xmark.app")
                    .font(.callout)
            }
            Text("You can't end the session early; a misclick can be undone within \(Int(Session.undoWindow)) seconds from the menu bar.")
                .font(.caption).foregroundStyle(.secondary)
            HStack {
                Button("Back") { confirming = false }.keyboardShortcut(.cancelAction)
                Spacer()
                Button(closing.isEmpty ? "Lock In" : "Close Apps & Lock In") {
                    store.startAfterClosingApps(.plan(plan))
                    confirming = false
                    model.reset()
                    dismissWindow(id: WindowID.plan)
                }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
            }
        }
    }
}
