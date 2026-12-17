import SwiftUI

/// Settings → Assistant: talk to MacLock freely. Changes it suggests appear as cards to apply.
struct AssistantView: View {
    @State private var chat = ChatModel.shared
    @State private var ai = AIService.shared
    @State private var draft = ""
    @FocusState private var focused: Bool

    private let starters = [
        "How did I focus this week?",
        "When do I get distracted most?",
        "Block news and shopping sites",
        "Find time for 2 study blocks tomorrow",
    ]

    var body: some View {
        if !ai.isReady {
            ContentUnavailableView {
                Label("Assistant", systemImage: "bubble.left.and.text.bubble.right")
            } description: {
                Text("Turn on AI features in Settings → AI to chat with MacLock about your focus, your rules and your calendar.")
            }
        } else {
            VStack(spacing: 0) {
                ScrollViewReader { proxy in
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 14) {
                            if chat.items.isEmpty { welcome }
                            ForEach(chat.items) { item in row(item).id(item.id) }
                            if chat.isThinking {
                                HStack(spacing: 8) {
                                    ProgressView().controlSize(.small)
                                    Text(chat.status ?? "Thinking…").font(.callout).foregroundStyle(.secondary)
                                }
                                .id("thinking")
                            }
                        }
                        .padding(.horizontal, 32)
                        .padding(.vertical, 16)
                    }
                    .onChange(of: chat.items.count) {
                        withAnimation { proxy.scrollTo(chat.items.last?.id, anchor: .bottom) }
                    }
                    .onChange(of: chat.isThinking) {
                        if chat.isThinking { withAnimation { proxy.scrollTo("thinking", anchor: .bottom) } }
                    }
                }
                Divider()
                HStack(alignment: .bottom, spacing: 10) {
                    TextField("Ask anything, or tell MacLock what to change…", text: $draft, axis: .vertical)
                        .textFieldStyle(.plain)
                        .lineLimit(1...5)
                        .focused($focused)
                        .padding(10)
                        .background(.background.secondary, in: .rect(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(.separator.opacity(0.6)))
                        .onSubmit(send)
                    Button(action: send) { Image(systemName: "arrow.up.circle.fill").font(.title) }
                        .buttonStyle(.plain)
                        .foregroundStyle(draft.trimmingCharacters(in: .whitespaces).isEmpty || chat.isThinking ? Color.secondary : Color.accentColor)
                        .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty || chat.isThinking)
                        .keyboardShortcut(.defaultAction)
                    if !chat.items.isEmpty {
                        Button("New Chat", systemImage: "square.and.pencil") { chat.newChat() }
                            .labelStyle(.iconOnly)
                            .help("Start a new conversation")
                    }
                }
                .padding(.horizontal, 32)
                .padding(.vertical, 14)
            }
            .onAppear { focused = true }
        }
    }

    private func send() {
        let text = draft
        draft = ""
        chat.send(text)
    }

    private var welcome: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Ask about your focus, get your habits analyzed, or have MacLock block things and plan focus time. It can read your stats, rules and calendar; any change it suggests shows up as a card for you to apply.")
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            FlowLayout(spacing: 8) {
                ForEach(starters, id: \.self) { s in
                    Button(s) { chat.send(s) }
                        .buttonStyle(.bordered)
                }
            }
        }
        .padding(.bottom, 6)
    }

    @ViewBuilder private func row(_ item: ChatModel.Item) -> some View {
        switch item.kind {
        case .user(let text):
            HStack {
                Spacer(minLength: 80)
                Text(text)
                    .textSelection(.enabled)
                    .padding(.horizontal, 12).padding(.vertical, 8)
                    .background(Color.accentColor.opacity(0.22), in: .rect(cornerRadius: 12))
            }
        case .assistant(let text):
            HStack {
                Text(LocalizedStringKey(text))   // renders **bold** and simple markdown
                    .textSelection(.enabled)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 80)
            }
        case .error(let message):
            Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
        case .action(let action, let status):
            ActionCard(action: action, status: status) {
                Task { await chat.apply(item.id) }
            } onDismiss: {
                chat.dismiss(item.id)
            }
        }
    }
}

private struct ActionCard: View {
    let action: ChatAction
    let status: ChatModel.Item.Status
    let onApply: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: icon).font(.headline)
            Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            switch status {
            case .pending:
                HStack {
                    Button(applyLabel, action: onApply).buttonStyle(.borderedProminent)
                    Button("Dismiss", action: onDismiss)
                }
            case .applied:
                Label("Done", systemImage: "checkmark.circle.fill").foregroundStyle(.green)
            case .dismissed:
                Text("Dismissed").foregroundStyle(.secondary)
            case .failed(let message):
                Label(message, systemImage: "exclamationmark.triangle").foregroundStyle(.orange)
            }
        }
        .padding(14)
        .frame(maxWidth: 520, alignment: .leading)
        .background(.background.secondary, in: .rect(cornerRadius: 12))
        .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(.separator.opacity(0.6)))
    }

    private var title: String {
        switch action {
        case .blockWebsites(let s): "Block \(s.count) website\(s.count == 1 ? "" : "s")"
        case .blockApps(let a): "Block \(a.count) app\(a.count == 1 ? "" : "s")"
        case .addSchedule(let s): "Add focus block: \(s.name)"
        case .startSession(let m, _): "Start a \(m)-minute session"
        }
    }

    private var detail: String {
        switch action {
        case .blockWebsites(let s): s.joined(separator: ", ")
        case .blockApps(let a): a.map(\.name).joined(separator: ", ")
        case .addSchedule(let s): "\(ScheduleFormat.when(s)) · \(ScheduleFormat.time(s.start))–\(ScheduleFormat.time(s.end))"
        case .startSession(_, let task): task.isEmpty ? "Your usual blocklist. It can't be ended early." : "\(task). Your usual blocklist; it can't be ended early."
        }
    }

    private var icon: String {
        switch action {
        case .blockWebsites: "globe"
        case .blockApps: "nosign"
        case .addSchedule: "calendar.badge.plus"
        case .startSession: "lock.fill"
        }
    }

    private var applyLabel: String { if case .startSession = action { "Lock In" } else { "Apply" } }
}
