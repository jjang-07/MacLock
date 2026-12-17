import AppKit
import SwiftUI

/// "Plan a Session": describe the task and pick a website mode, answer the AI's questions on one
/// page, edit its proposal, lock in.
struct PlanSessionView: View {
    @State private var model = IntentModel()
    @State private var store = SessionStore.shared
    @State private var ai = AIService.shared
    @State private var task = ""
    @State private var newSite = ""
    @State private var confirming = false
    @Environment(\.dismissWindow) private var dismissWindow

    var body: some View {
        VStack(spacing: 0) {
            if !ai.isReady {
                message("Turn on AI features in Settings → AI to plan sessions around a task.", icon: "sparkles")
            } else if store.isActive {
                message("A session is already running.", icon: "lock.fill")
            } else {
                content
            }
        }
        .frame(minWidth: 600, idealWidth: 660, maxWidth: .infinity, minHeight: 560, idealHeight: 700, maxHeight: .infinity)
    }

    @ViewBuilder private var content: some View {
        switch model.phase {
        case .idle, .failed: start
        case .working: working
        case .questions(let questions): questionsPage(questions)
        case .proposal:
            if confirming, let plan = model.plan { confirm(plan) } else { proposal }
        }
    }

    /// Back to an empty first page.
    private func startOver() {
        model.reset()
        task = ""
        newSite = ""
        confirming = false
    }

    // MARK: Page layout

    /// A scrolling page with a header and a bar of buttons pinned at the bottom.
    private func page<Body: View, Bar: View>(_ title: String, subtitle: String? = nil,
                                             @ViewBuilder body: () -> Body, @ViewBuilder bar: () -> Bar) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    VStack(alignment: .leading, spacing: 4) {
                        Label(title, systemImage: "sparkles").font(.title2.weight(.semibold))
                        if let subtitle { Text(subtitle).foregroundStyle(.secondary) }
                    }
                    body()
                }
                .padding(28)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
            Divider()
            HStack { bar() }
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .frame(maxWidth: 720)
                .frame(maxWidth: .infinity)
        }
    }

    private func message(_ text: String, icon: String) -> some View {
        ContentUnavailableView { Label("Plan a session", systemImage: icon) } description: { Text(text) }
    }

    // MARK: 1. Task and website mode

    private var start: some View {
        page("Plan a session", subtitle: "Tell MacLock what you're working on. It'll ask a few questions, then propose which apps and websites to keep.") {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Text("What are you working on?").font(.headline)
                    TextField("e.g. Write the intro of my CS193T essay in Google Docs", text: $task, axis: .vertical)
                        .lineLimit(3...6)
                        .textFieldStyle(.plain)
                        .font(.title3)
                        .padding(10)
                        .background(.background.secondary, in: .rect(cornerRadius: 8))
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Websites").font(.headline)
                HStack(spacing: 12) {
                    ModeCard(title: "Block a few sites", detail: "Everything loads except your usual blocklist and the distractions the AI suggests.",
                             icon: "hand.raised", selected: model.websiteMode == .blocklist) { model.websiteMode = .blocklist }
                    ModeCard(title: "Only allow some sites", detail: "Nothing loads except the sites your task needs, which the AI works out with you.",
                             icon: "checkmark.shield", selected: model.websiteMode == .allowlist) { model.websiteMode = .allowlist }
                }
            }
            if case .failed(let message) = model.phase {
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        } bar: {
            Text("Nothing locks until you approve.").font(.caption).foregroundStyle(.secondary)
            Spacer()
            Button("Plan It") { model.start(task: task) }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
                .disabled(task.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
        }
    }

    // MARK: 2. Working

    private var working: some View {
        VStack(spacing: 18) {
            Spacer()
            ProgressView().controlSize(.large)
            Text(model.status.last ?? "Starting…").font(.title3.weight(.medium))
            if model.status.count > 1 {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(model.status.dropLast().enumerated()), id: \.offset) { _, line in
                        Label(line, systemImage: "checkmark.circle.fill")
                            .foregroundStyle(.secondary)
                            .symbolRenderingMode(.hierarchical)
                    }
                }
            }
            Spacer()
            Button("Cancel") { startOver() }.keyboardShortcut(.cancelAction)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 3. Questions, all on one page

    private func questionsPage(_ questions: [IntentQuestion]) -> some View {
        page("A few questions", subtitle: "Answer what you like and skip the rest.") {
            ForEach(Array(questions.enumerated()), id: \.element.id) { index, q in
                Card {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .firstTextBaseline) {
                            Text("\(index + 1).").foregroundStyle(.secondary).monospacedDigit()
                            Text(q.question).font(.headline)
                            Spacer()
                            if q.multiple { Text("Pick any").font(.caption).foregroundStyle(.secondary) }
                        }
                        FlowLayout(spacing: 8) {
                            ForEach(q.options, id: \.self) { option in
                                Chip(option, selected: model.picked[q.id]?.contains(option) == true, multiple: q.multiple) {
                                    model.toggle(option, in: q)
                                }
                            }
                        }
                        TextField("Something else…", text: Binding(get: { model.typed[q.id, default: ""] },
                                                                  set: { model.typed[q.id] = $0 }))
                            .textFieldStyle(.roundedBorder)
                    }
                }
            }
        } bar: {
            Button("Start Over") { startOver() }
            Spacer()
            Button("Continue") { model.submitAnswers() }
                .buttonStyle(.borderedProminent)
                .keyboardShortcut(.defaultAction)
        }
    }

    // MARK: 4. Proposal

    @ViewBuilder private var proposal: some View {
        if let plan = Binding($model.plan) {
            page("Your session") {
                Card {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(plan.wrappedValue.task).font(.headline)
                            Spacer()
                            if model.approvedByChecker {
                                Label("Checked", systemImage: "checkmark.seal.fill").font(.caption).foregroundStyle(.green)
                                    .help("A second AI reviewed this plan against your task.")
                            }
                        }
                        Text(plan.wrappedValue.reason).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Divider()
                        Stepper(value: plan.minutes, in: SessionPlan.minutes, step: 5) {
                            Label("\(plan.wrappedValue.minutes) min", systemImage: "timer").monospacedDigit().font(.title3)
                        }
                    }
                }
                appsCard(plan)
                websitesCard(plan.wrappedValue)
                if !model.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(model.notes, id: \.self) { note in
                            Label(note, systemImage: "info.circle").font(.callout).foregroundStyle(.secondary)
                        }
                    }
                }
            } bar: {
                Button("Start Over") { startOver() }
                Spacer()
                Button("Lock In…") { confirming = true }
                    .buttonStyle(.borderedProminent)
                    .keyboardShortcut(.defaultAction)
            }
        }
    }

    private func appsCard(_ plan: Binding<SessionPlan>) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Apps you keep", systemImage: "square.grid.2x2").font(.headline)
                    Spacer()
                    Menu("Add App") {
                        ForEach(model.addableApps, id: \.bundleID) { app in
                            Button(app.name) { plan.wrappedValue.allowedApps = (plan.wrappedValue.allowedApps ?? []) + [app] }
                        }
                    }
                    .fixedSize()
                }
                let apps = plan.wrappedValue.allowedApps ?? []
                if apps.isEmpty {
                    Text("No apps besides the system ones.").foregroundStyle(.secondary)
                }
                ForEach(apps, id: \.bundleID) { app in
                    HStack(spacing: 10) {
                        AppIcon(bundleID: app.bundleID)
                        Text(app.name)
                        if model.browsers.contains(app) {
                            Text("Browser").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        RemoveButton { plan.wrappedValue.allowedApps?.removeAll { $0.bundleID == app.bundleID } }
                    }
                }
                Text("Everything else closes. \(IntentAgent.alwaysAvailable) always stay available.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func websitesCard(_ plan: SessionPlan) -> some View {
        let allowlist = plan.websiteMode == .allowlist
        let sites = allowlist ? plan.allowedWebsites : plan.extraWebsites
        return Card {
            VStack(alignment: .leading, spacing: 10) {
                Label(allowlist ? "Only these websites load" : "Websites blocked this session",
                      systemImage: allowlist ? "checkmark.shield" : "hand.raised").font(.headline)
                if sites.isEmpty {
                    Text(allowlist ? "No websites: nothing will load in a browser." : "Just your usual blocklist.")
                        .foregroundStyle(.secondary)
                } else {
                    FlowLayout(spacing: 6) {
                        ForEach(sites, id: \.self) { site in
                            HStack(spacing: 4) {
                                Text(site).font(.callout.monospaced())
                                Button { model.removeWebsite(site) } label: { Image(systemName: "xmark.circle.fill") }
                                    .buttonStyle(.plain).foregroundStyle(.secondary)
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4)
                            .background(.quaternary, in: .capsule)
                        }
                    }
                }
                HStack {
                    TextField(allowlist ? "Allow a site, e.g. canvas.stanford.edu" : "Block a site, e.g. espn.com", text: $newSite)
                        .textFieldStyle(.roundedBorder)
                        .onSubmit(addSite)
                    Button("Add", action: addSite).disabled(HostsFile.normalize(newSite) == nil)
                }
                Text(allowlist
                     ? "Subdomains are included. \(store.config.websites.count) sites on your blocklist stay blocked whatever this says."
                     : "On top of your \(store.config.websites.count) usual blocked sites.")
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
    }

    private func addSite() {
        if model.addWebsite(newSite) { newSite = "" }
    }

    // MARK: 5. Confirm

    private func confirm(_ plan: SessionPlan) -> some View {
        let ends = Date().addingTimeInterval(TimeInterval(plan.minutes * 60))
        let closing = store.appsToClose(for: .plan(plan)).compactMap(\.localizedName)
        return page("Lock in for \(plan.minutes) min?") {
            Card {
                VStack(alignment: .leading, spacing: 10) {
                    Label("Notification Center", systemImage: "bell.slash")
                    if let apps = plan.allowedApps {
                        Label("Every app except \(apps.isEmpty ? "system apps" : apps.map(\.name).joined(separator: ", "))", systemImage: "nosign")
                    } else {
                        Label("\(store.config.apps.count) apps", systemImage: "nosign")
                    }
                    if plan.websiteMode == .allowlist {
                        Label("Every website except \(plan.allowedWebsites.count) you allowed", systemImage: "globe")
                    } else {
                        Label("\(store.config.websites.count + plan.extraWebsites.count) websites", systemImage: "globe")
                    }
                    Label("Until \(ends.formatted(date: .omitted, time: .shortened))", systemImage: "clock")
                }
            }
            if !closing.isEmpty {
                Label("Closes now: \(closing.joined(separator: ", ")). Each app will ask you to save first.", systemImage: "xmark.app")
            }
            Text("You can't end the session early; a misclick can be undone within \(Int(Session.undoWindow)) seconds from the menu bar.")
                .font(.callout).foregroundStyle(.secondary)
        } bar: {
            Button("Back") { confirming = false }.keyboardShortcut(.cancelAction)
            Spacer()
            Button(closing.isEmpty ? "Lock In" : "Close Apps & Lock In") {
                store.startAfterClosingApps(.plan(plan))
                startOver()
                dismissWindow(id: WindowID.plan)
            }
            .buttonStyle(.borderedProminent)
            .keyboardShortcut(.defaultAction)
        }
    }
}

// MARK: - Pieces

/// A rounded panel that groups one part of a page.
private struct Card<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(.background.secondary, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator.opacity(0.5)))
    }
}

private struct ModeCard: View {
    let title: String, detail: String, icon: String, selected: Bool
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon).font(.title2)
                    Spacer()
                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(selected ? Color.accentColor : .secondary)
                }
                Text(title).font(.headline)
                Text(detail).font(.callout).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
            .padding(16)
            .frame(maxWidth: .infinity, minHeight: 130, alignment: .topLeading)
            .background(.background.secondary, in: .rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12)
                .strokeBorder(selected ? Color.accentColor : Color.secondary.opacity(0.25), lineWidth: selected ? 2 : 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A selectable answer: a radio-style pill for single choice, a checkbox-style one for multiple.
private struct Chip: View {
    let title: String, selected: Bool, multiple: Bool
    let action: () -> Void
    init(_ title: String, selected: Bool, multiple: Bool, action: @escaping () -> Void) {
        self.title = title; self.selected = selected; self.multiple = multiple; self.action = action
    }
    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: selected ? (multiple ? "checkmark.square.fill" : "largecircle.fill.circle")
                                           : (multiple ? "square" : "circle"))
                Text(title)
            }
            .padding(.horizontal, 12).padding(.vertical, 7)
            .background(selected ? AnyShapeStyle(Color.accentColor.opacity(0.18)) : AnyShapeStyle(.quaternary), in: .capsule)
            .overlay(Capsule().strokeBorder(selected ? Color.accentColor : .clear))
            .contentShape(.capsule)
        }
        .buttonStyle(.plain)
    }
}

private struct RemoveButton: View {
    let action: () -> Void
    var body: some View {
        Button(action: action) { Image(systemName: "minus.circle.fill") }
            .buttonStyle(.plain)
            .foregroundStyle(.secondary)
            .help("Remove")
    }
}

private struct AppIcon: View {
    let bundleID: String
    var body: some View {
        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) {
            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
        } else {
            Image(systemName: "app").frame(width: 24, height: 24)
        }
    }
}

/// Lays children out left to right, wrapping onto new lines.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0,
                      height: rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for index in row.indices {
                let size = subviews[index].sizeThatFits(.unspecified)
                subviews[index].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for (index, view) in subviews.enumerated() {
            let size = view.sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(index)
            rows[rows.count - 1] = row
        }
        return rows
    }
}
