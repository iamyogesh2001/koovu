import SwiftUI

struct AboutView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmDelete = false
    @State private var deleting = false
    @State private var deleteError: String?

    private static let whatsNew = [
        "Dictate in any app with the Koovu keyboard.",
        "Transcribe right on your iPhone, offline, or with Groq and your own key.",
        "Cleanup with Apple Intelligence: punctuation, no filler, lists laid out.",
        "Your dictionary and settings sync with Koovu on your Mac.",
        "Sign in with a 6-digit email code. No password.",
        "Your full history, with one-tap copy.",
    ]

    private var version: String {
        let info = Bundle.main.infoDictionary
        let short = info?["CFBundleShortVersionString"] as? String ?? "1.0"
        let build = info?["CFBundleVersion"] as? String ?? "1"
        return "\(short) (\(build))"
    }

    private var shortVersion: String {
        Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                hero
                GlassCard { latest }
                GlassCard { today }
                soon
                GlassCard { accountCard }
                credit
            }
            .padding(.horizontal, 20)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .background(KoovuTheme.paper)
        .navigationTitle("About")
        .confirmationDialog("Delete your Koovu account?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete account", role: .destructive) { delete() }
        } message: {
            Text("This permanently deletes your account, along with your settings, dictionary, and history on every device. It can't be undone.")
        }
    }

    // MARK: - Sections

    private var hero: some View {
        VStack(spacing: 10) {
            KoovuBadge(size: 72)
            Text("Koovu")
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(KoovuTheme.ink)
            Text("Your voice, typed anywhere.")
                .font(.headline)
                .foregroundStyle(KoovuTheme.muted)
            Text("Talk naturally in any app. Koovu types it out, cleans it up, and learns the names and words that matter to you.")
                .font(.subheadline)
                .foregroundStyle(KoovuTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
            Text("Version \(version)")
                .font(.footnote.weight(.medium))
                .monospacedDigit()
                .padding(.horizontal, 12)
                .frame(height: 28)
                .glassEffect(.regular, in: .capsule)
                .padding(.top, 2)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
    }

    private var latest: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Eyebrow(text: "Latest update")
                Spacer()
                Text("Version \(shortVersion)")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(KoovuTheme.muted)
            }
            Text("What's new in \(shortVersion)")
                .font(.title3.weight(.semibold))
            VStack(alignment: .leading, spacing: 9) {
                ForEach(Self.whatsNew, id: \.self) { line in
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Circle()
                            .frame(width: 5, height: 5)
                            .foregroundStyle(KoovuTheme.muted)
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + 4 }
                        Text(line)
                            .font(.subheadline)
                    }
                }
            }
        }
    }

    private var today: some View {
        VStack(alignment: .leading, spacing: 14) {
            Eyebrow(text: "What Koovu does today")
            feature("waveform", "Types in any app",
                    "Tap the mic on the Koovu keyboard in Messages, Mail, Notes, or anywhere you type.")
            feature("sparkles", "Learns your words",
                    "Fix a name once on your Mac. Koovu spells it right everywhere after.")
            feature("text.badge.checkmark", "Cleans it up",
                    "Drops filler words, fixes punctuation, and formats lists and emails.")
            feature("lock", "Private by choice",
                    "Pick On this iPhone and your audio never leaves your phone.")
        }
    }

    private var soon: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Launching soon")
                .font(.caption.weight(.bold))
                .foregroundStyle(Brand.ink)
                .padding(.horizontal, 10)
                .frame(height: 24)
                .background(Brand.snow, in: .capsule)
            Text("Your own speech model, open source.")
                .font(.title3.weight(.semibold))
            let promise = Text("Your words never leave your computer.").fontWeight(.semibold).foregroundStyle(Brand.snow)
            Text("We're building a lightweight, open-source Koovu model that runs right on your Mac or Windows PC. \(promise) Not to the cloud, not to anyone, not even to us.")
                .font(.subheadline)
                .foregroundStyle(Brand.snow.opacity(0.72))
            HStack(spacing: 8) {
                tag("Open source")
                tag("Runs offline")
                tag("Mac and Windows")
            }
            Text("Also on the way: Hindi and more languages.")
                .font(.footnote)
                .foregroundStyle(Brand.snow.opacity(0.6))
        }
        .foregroundStyle(Brand.snow)
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Brand.ink, in: .rect(cornerRadius: 22))
    }

    private var accountCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Eyebrow(text: "Account")
                Spacer()
                Label("Signed in", systemImage: "checkmark.circle.fill")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.green)
            }
            HStack(spacing: 12) {
                Text(initial)
                    .font(.system(size: 18, weight: .semibold, design: .rounded))
                    .foregroundStyle(Brand.snow)
                    .frame(width: 44, height: 44)
                    .background(Brand.ink, in: .circle)
                VStack(alignment: .leading, spacing: 2) {
                    Text(fullName)
                        .font(.body.weight(.semibold))
                    Text(model.account?.email ?? "")
                        .font(.subheadline)
                        .foregroundStyle(KoovuTheme.muted)
                }
            }
            Text(syncLine)
                .font(.footnote)
                .foregroundStyle(model.syncNote == nil ? KoovuTheme.muted : Color.red)

            Button {
                Task { await model.signOut() }
            } label: {
                Text("Sign out")
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(height: 48)
                    .contentShape(.capsule)
            }
            .buttonStyle(.plain)
            .glassEffect(.regular.interactive(), in: .capsule)
            .disabled(deleting)

            Button(role: .destructive) {
                deleteError = nil
                confirmDelete = true
            } label: {
                Group {
                    if deleting {
                        ProgressView()
                    } else {
                        Text("Delete account")
                    }
                }
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
                .frame(height: 40)
            }
            .buttonStyle(.plain)
            .foregroundStyle(.red)
            .disabled(deleting)

            if let deleteError {
                Text(deleteError)
                    .font(.footnote)
                    .foregroundStyle(.red)
            }
        }
    }

    private var credit: some View {
        HStack(spacing: 4) {
            Text("Made with ♥ by")
            Link("Yogesh", destination: URL(string: "https://github.com/iamyogesh2001")!)
                .fontWeight(.semibold)
        }
        .font(.footnote)
        .foregroundStyle(KoovuTheme.muted)
        .tint(KoovuTheme.ink)
        .frame(maxWidth: .infinity)
        .padding(.top, 4)
    }

    // MARK: - Pieces

    private var fullName: String {
        let first = model.account?.firstName ?? ""
        let last = model.account?.lastName ?? ""
        let name = "\(first) \(last)".trimmingCharacters(in: .whitespaces)
        return name.isEmpty ? model.firstName : name
    }

    private var initial: String {
        String(fullName.first ?? "K").uppercased()
    }

    private var syncLine: String {
        if let note = model.syncNote { return note }
        guard let synced = model.lastSyncedAt else {
            return "Settings and your dictionary sync with Koovu on your Mac."
        }
        return "Settings and your dictionary sync with Koovu on your Mac. Last synced \(synced.formatted(.relative(presentation: .named)))."
    }

    private func feature(_ icon: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 15, weight: .semibold))
                .frame(width: 34, height: 34)
                .background(Color.primary.opacity(0.06), in: .rect(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                Text(detail)
                    .font(.subheadline)
                    .foregroundStyle(KoovuTheme.muted)
            }
        }
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(.caption.weight(.medium))
            .padding(.horizontal, 9)
            .frame(height: 24)
            .background(Brand.snow.opacity(0.1), in: .capsule)
    }

    private func delete() {
        deleting = true
        Task {
            deleteError = await model.deleteAccount()
            deleting = false
        }
    }
}
