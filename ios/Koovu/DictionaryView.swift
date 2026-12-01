import SwiftUI

/// Same three cards as the Mac's Dictionary tab. Every change saves to the account.
struct DictionaryView: View {
    @Environment(AppModel.self) private var model
    @State private var word = ""
    @State private var heard = ""
    @State private var meant = ""
    @FocusState private var focus: Field?

    private enum Field { case word, heard, meant }

    var body: some View {
        @Bindable var model = model
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                GlassCard { learnedCard(autoLearn: $model.settings.autoLearn) }
                GlassCard { wordsCard }
                GlassCard { correctionsCard }
                Text(model.syncNote ?? "Your dictionary syncs with Koovu on your Mac.")
                    .font(.footnote)
                    .foregroundStyle(KoovuTheme.muted)
                    .padding(.horizontal, 4)
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(KoovuTheme.paper)
        .navigationTitle("Dictionary")
    }

    // MARK: - Cards

    private func learnedCard(autoLearn: Binding<Bool>) -> some View {
        let learned = model.settings.learned
        return VStack(alignment: .leading, spacing: 14) {
            header("Learned automatically", count: learned.count)
            Toggle(isOn: autoLearn) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("Learn from my fixes")
                        .font(.body.weight(.semibold))
                    Text("When you fix a misheard word after dictating on your Mac, Koovu remembers it. What it learns works here too.")
                        .font(.subheadline)
                        .foregroundStyle(KoovuTheme.muted)
                }
            }
            if learned.isEmpty {
                empty("Nothing learned yet. Fix a misheard name or word after you dictate on your Mac and it shows up here.")
            } else {
                VStack(spacing: 0) {
                    ForEach(Array(learned.enumerated()), id: \.element.key) { index, fix in
                        if index > 0 { Divider() }
                        PairRow(heard: fix.heard, meant: fix.meant, when: fix.learnedAt) {
                            withAnimation { model.settings.forget(fix) }
                        }
                    }
                }
                .opacity(model.settings.autoLearn ? 1 : 0.45)
            }
        }
    }

    private var wordsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            header("Your words", count: model.settings.customVocabulary.count)
            lede("Names, brands, and jargon Koovu should always spell right.")
            if !model.settings.customVocabulary.isEmpty {
                FlowLayout(spacing: 8) {
                    ForEach(model.settings.customVocabulary, id: \.self) { item in
                        Chip(text: item) {
                            withAnimation { model.settings.customVocabulary.removeAll { $0 == item } }
                        }
                    }
                }
            }
            HStack(spacing: 10) {
                InputField(placeholder: "Add a word or name", text: $word)
                    .focused($focus, equals: .word)
                    .submitLabel(.done)
                    .onSubmit(addWord)
                ActionButton(title: "Add", disabled: word.trimmingCharacters(in: .whitespaces).isEmpty, action: addWord)
            }
        }
    }

    private var correctionsCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            header("Corrections", count: model.settings.corrections.count)
            lede("When Koovu mishears something, teach it here. It applies to every dictation after.")
            if !model.settings.corrections.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(model.settings.corrections.enumerated()), id: \.offset) { index, pair in
                        if index > 0 { Divider() }
                        PairRow(heard: pair.heard, meant: pair.meant, when: nil) {
                            withAnimation { model.settings.corrections.removeAll { $0 == pair } }
                        }
                    }
                }
            }
            VStack(spacing: 10) {
                InputField(placeholder: "Koovu heard", text: $heard)
                    .focused($focus, equals: .heard)
                    .submitLabel(.next)
                    .onSubmit { focus = .meant }
                HStack(spacing: 10) {
                    InputField(placeholder: "You meant", text: $meant)
                        .focused($focus, equals: .meant)
                        .submitLabel(.done)
                        .onSubmit(addPair)
                    ActionButton(title: "Teach", disabled: !canTeach, action: addPair)
                }
            }
        }
    }

    // MARK: - Actions

    private var canTeach: Bool {
        !heard.trimmingCharacters(in: .whitespaces).isEmpty && !meant.trimmingCharacters(in: .whitespaces).isEmpty
    }

    private func addWord() {
        let entries = word.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !entries.isEmpty else { return }
        var words = model.settings.customVocabulary
        for entry in entries where !words.contains(where: { $0.caseInsensitiveCompare(entry) == .orderedSame }) {
            words.append(entry)
        }
        withAnimation { model.settings.customVocabulary = words }
        word = ""
    }

    private func addPair() {
        let left = heard.trimmingCharacters(in: .whitespaces)
        let right = meant.trimmingCharacters(in: .whitespaces)
        guard !left.isEmpty, !right.isEmpty else { return }
        var pairs = model.settings.corrections.filter { $0.heard.caseInsensitiveCompare(left) != .orderedSame }
        pairs.append(Correction(heard: left, meant: right))
        withAnimation { model.settings.corrections = pairs }
        heard = ""
        meant = ""
        focus = .heard
    }

    // MARK: - Pieces

    private func header(_ title: String, count: Int) -> some View {
        HStack {
            Eyebrow(text: title)
            Spacer()
            if count > 0 {
                Text(count.formatted())
                    .font(.system(size: 11, weight: .medium, design: .monospaced))
                    .foregroundStyle(KoovuTheme.muted)
            }
        }
    }

    private func lede(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(KoovuTheme.muted)
    }

    private func empty(_ text: String) -> some View {
        Text(text)
            .font(.subheadline)
            .foregroundStyle(KoovuTheme.muted)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 14))
    }
}

private struct PairRow: View {
    var heard: String
    var meant: String
    var when: Date?
    var remove: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Text(heard)
                .foregroundStyle(KoovuTheme.muted)
                .lineLimit(1)
            Image(systemName: "arrow.right")
                .font(.caption.weight(.semibold))
                .foregroundStyle(KoovuTheme.muted)
            Text(meant)
                .fontWeight(.semibold)
                .lineLimit(1)
            Spacer(minLength: 8)
            if let when {
                if Date().timeIntervalSince(when) < 600 {
                    Text("New")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(.green)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.green.opacity(0.14), in: .capsule)
                } else {
                    Text(learnedLabel(when))
                        .font(.caption)
                        .foregroundStyle(KoovuTheme.muted)
                }
            }
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.caption.weight(.bold))
                    .foregroundStyle(KoovuTheme.muted)
                    .frame(width: 30, height: 30)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(heard) to \(meant)")
        }
        .font(.subheadline)
        .padding(.vertical, 8)
    }

    private func learnedLabel(_ date: Date) -> String {
        let calendar = Calendar.current
        if calendar.isDateInToday(date) { return "Today" }
        if calendar.isDateInYesterday(date) { return "Yesterday" }
        return date.formatted(.dateTime.month(.abbreviated).day())
    }
}

private struct Chip: View {
    var text: String
    var remove: () -> Void

    var body: some View {
        HStack(spacing: 6) {
            Text(text)
                .font(.subheadline.weight(.medium))
                .lineLimit(1)
            Button(action: remove) {
                Image(systemName: "xmark")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(KoovuTheme.muted)
                    .frame(width: 18, height: 18)
                    .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Remove \(text)")
        }
        .padding(.leading, 12)
        .padding(.trailing, 7)
        .frame(height: 34)
        .background(Color.primary.opacity(0.06), in: .capsule)
    }
}

private struct InputField: View {
    var placeholder: String
    @Binding var text: String

    var body: some View {
        TextField(placeholder, text: $text)
            .autocorrectionDisabled()
            .textInputAutocapitalization(.never)
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background(Color.primary.opacity(0.05), in: .rect(cornerRadius: 12))
    }
}

private struct ActionButton: View {
    var title: String
    var disabled: Bool
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(disabled ? KoovuTheme.muted : KoovuTheme.paper)
                .padding(.horizontal, 18)
                .frame(height: 44)
                .background(disabled ? Color.primary.opacity(0.08) : KoovuTheme.ink, in: .capsule)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
    }
}

/// Lays children out left to right, wrapping to a new line when a row is full.
struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0
        var y: CGFloat = 0
        var row: CGFloat = 0
        var widest: CGFloat = 0
        for view in subviews {
            let size = fitted(view, width: width)
            if x > 0, x + size.width > width {
                x = 0
                y += row + spacing
                row = 0
            }
            x += size.width + spacing
            widest = max(widest, x - spacing)
            row = max(row, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var row: CGFloat = 0
        for view in subviews {
            let size = fitted(view, width: bounds.width)
            if x > bounds.minX, x + size.width > bounds.maxX {
                x = bounds.minX
                y += row + spacing
                row = 0
            }
            view.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }

    private func fitted(_ view: LayoutSubview, width: CGFloat) -> CGSize {
        let size = view.sizeThatFits(.unspecified)
        return CGSize(width: min(size.width, width), height: size.height)
    }
}
