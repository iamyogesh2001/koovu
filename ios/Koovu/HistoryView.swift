import SwiftUI

/// Everything dictated on this account, grouped by day, newest first.
struct HistoryView: View {
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var results: [Dictation]?
    @State private var searchTask: Task<Void, Never>?

    private var items: [Dictation] { results ?? model.dictations }

    private var days: [(label: String, items: [Dictation])] {
        var groups: [(label: String, items: [Dictation])] = []
        for item in items {
            let label = When.day(item.createdAt)
            if groups.last?.label == label {
                groups[groups.count - 1].items.append(item)
            } else {
                groups.append((label, [item]))
            }
        }
        return groups
    }

    var body: some View {
        List {
            Section {
                Text(summary)
                    .font(.footnote)
                    .monospacedDigit()
                    .foregroundStyle(KoovuTheme.muted)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 0, leading: 4, bottom: 0, trailing: 4))
            }
            ForEach(days, id: \.label) { day in
                Section(day.label) {
                    ForEach(day.items) { item in
                        DictationRow(item: item, stamp: When.time(item.createdAt), detailed: true)
                            .listRowBackground(KoovuTheme.card)
                            .onAppear {
                                if results == nil, item.id == model.dictations.last?.id {
                                    Task { await model.loadOlderDictations() }
                                }
                            }
                    }
                }
            }
            if results == nil, !model.dictations.isEmpty {
                Section {
                    footer
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
        }
        .listStyle(.insetGrouped)
        .listSectionSpacing(14)
        .scrollContentBackground(.hidden)
        .background(KoovuTheme.paper)
        .navigationTitle("History")
        .searchable(text: $query, prompt: "Search your dictations")
        .onChange(of: query) { _, text in search(text) }
        .refreshable { await model.bootstrap() }
        .overlay {
            if items.isEmpty {
                if results != nil {
                    ContentUnavailableView.search(text: query)
                } else {
                    ContentUnavailableView {
                        Label("No dictations yet", systemImage: "text.quote")
                    } description: {
                        Text("Dictate with the Koovu keyboard, or try one from Home. Everything you say shows up here.")
                    }
                }
            }
        }
    }

    private var summary: String {
        if let results {
            return "\(results.count.formatted()) \(results.count == 1 ? "match" : "matches") for “\(query)”"
        }
        let count = max(model.stats.sessions, model.dictations.count)
        return "\(count.formatted()) \(count == 1 ? "dictation" : "dictations") · \(model.stats.words.formatted()) words"
    }

    @ViewBuilder private var footer: some View {
        if model.loadingHistory {
            ProgressView()
        } else if model.historyComplete {
            Text("That's everything.")
                .font(.footnote)
                .foregroundStyle(KoovuTheme.muted)
        }
    }

    private func search(_ text: String) {
        searchTask?.cancel()
        let term = text.trimmingCharacters(in: .whitespaces)
        guard !term.isEmpty else {
            results = nil
            return
        }
        searchTask = Task {
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            let found = await model.searchDictations(term)
            guard !Task.isCancelled else { return }
            results = found
        }
    }
}

struct DictationRow: View {
    var item: Dictation
    var stamp: String
    var detailed = false
    var lineLimit: Int?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(item.text)
                .font(.body)
                .foregroundStyle(KoovuTheme.ink)
                .lineLimit(lineLimit)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
            HStack(spacing: 5) {
                Text(details)
                    .lineLimit(1)
                Spacer(minLength: 8)
                CopyButton(text: item.text)
            }
            .font(.caption)
            .monospacedDigit()
            .foregroundStyle(KoovuTheme.muted)
        }
        .padding(.vertical, 12)
    }

    private var details: String {
        var parts = [stamp, item.words == 1 ? "1 word" : "\(item.words.formatted()) words"]
        if detailed {
            if item.source == "keyboard" { parts.append("Keyboard") }
            parts.append(engine)
        }
        return parts.joined(separator: " · ")
    }

    private var engine: String {
        switch item.asrModel {
        case "apple-speech": return "On iPhone"
        case "whisper-large-v3-turbo": return "Whisper Turbo"
        default: return "Whisper"
        }
    }
}

struct CopyButton: View {
    var text: String
    @State private var copied = false

    var body: some View {
        Button {
            UIPasteboard.general.string = text
            copied = true
            Task {
                try? await Task.sleep(for: .seconds(1.4))
                copied = false
            }
        } label: {
            Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                .font(.caption.weight(.semibold))
                .contentTransition(.symbolEffect(.replace))
                .padding(.horizontal, 11)
                .frame(height: 28)
                .background(Color.primary.opacity(0.07), in: .capsule)
        }
        .buttonStyle(.plain)
        .foregroundStyle(copied ? Color.green : KoovuTheme.ink)
        .sensoryFeedback(.success, trigger: copied) { _, now in now }
        .accessibilityLabel(copied ? "Copied" : "Copy this dictation")
    }
}

enum When {
    /// "Today", "Yesterday", a weekday this week, then "Mon, Nov 3".
    static func day(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        let days = calendar.dateComponents([.day], from: calendar.startOfDay(for: date), to: calendar.startOfDay(for: .now)).day ?? 0
        if days < 7 { return date.formatted(.dateTime.weekday(.wide)) }
        if calendar.isDate(date, equalTo: .now, toGranularity: .year) {
            return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
        }
        return date.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day().year())
    }

    static func time(_ date: Date) -> String {
        date.formatted(date: .omitted, time: .shortened)
    }

    /// "Today at 3:04 PM", "Yesterday at 9:12 AM", "Nov 3 at 6:40 PM".
    static func stamp(_ date: Date) -> String {
        let calendar = Calendar.current
        let time = time(date)
        if calendar.isDateInToday(date) { return "Today at \(time)" }
        if calendar.isDateInYesterday(date) { return "Yesterday at \(time)" }
        return "\(date.formatted(.dateTime.month(.abbreviated).day())) at \(time)"
    }
}
