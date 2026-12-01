import SwiftUI

struct HomeView: View {
    @Environment(AppModel.self) private var model
    @State private var practice = false

    private static let recentCount = 15

    private var recent: [Dictation] { Array(model.dictations.prefix(Self.recentCount)) }

    private var older: Int { max(0, max(model.stats.sessions, model.dictations.count) - recent.count) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Welcome,")
                        .font(.title3)
                        .foregroundStyle(KoovuTheme.muted)
                    Text(model.firstName)
                        .font(.system(size: 44, weight: .semibold, design: .rounded))
                        .foregroundStyle(KoovuTheme.ink)
                }
                .padding(.top, 8)

                if !model.keyboardSeen || !model.fullAccess {
                    NavigationLink { KeyboardSetupView() } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Finish keyboard setup")
                                    .font(.body.weight(.semibold))
                                Text("Add Koovu in Settings, then allow Full Access.")
                                    .font(.subheadline)
                                    .foregroundStyle(KoovuTheme.muted)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                                .foregroundStyle(KoovuTheme.muted)
                        }
                    }
                    .buttonStyle(.plain)
                    .padding(16)
                    .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))
                }

                VStack(alignment: .leading, spacing: 12) {
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 12) {
                            stat("Today", value: model.stats.todayWords, caption: "words")
                            stat("All time", value: model.stats.words, caption: "words")
                        }
                    }
                    Button { model.tab = .settings } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform")
                            Text("\(model.speechTitle) · \(model.cleanupTitle)")
                                .lineLimit(1)
                            Image(systemName: "chevron.right")
                                .font(.caption2.weight(.semibold))
                        }
                        .font(.footnote)
                        .foregroundStyle(KoovuTheme.muted)
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, 4)
                }

                Button {
                    practice = true
                    Task { await model.startPractice() }
                } label: {
                    Label("Try a dictation", systemImage: "mic.fill")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(.primary)

                VStack(alignment: .leading, spacing: 10) {
                    Eyebrow(text: "Recent")
                        .padding(.horizontal, 4)
                    if recent.isEmpty {
                        Text("Nothing yet. Tap the mic on the Koovu keyboard and say something.")
                            .font(.subheadline)
                            .foregroundStyle(KoovuTheme.muted)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(16)
                            .glassEffect(.regular, in: .rect(cornerRadius: 22))
                    } else {
                        VStack(spacing: 0) {
                            ForEach(Array(recent.enumerated()), id: \.element.id) { index, item in
                                if index > 0 { Divider() }
                                DictationRow(item: item, stamp: When.stamp(item.createdAt), lineLimit: 3)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                        .glassEffect(.regular, in: .rect(cornerRadius: 22))

                        NavigationLink { HistoryView() } label: {
                            HStack(spacing: 4) {
                                Text("More")
                                    .fontWeight(.semibold)
                                if older > 0 {
                                    Text("· \(older.formatted()) older")
                                        .foregroundStyle(KoovuTheme.muted)
                                }
                                Image(systemName: "chevron.right")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(KoovuTheme.muted)
                            }
                            .font(.subheadline)
                            .frame(maxWidth: .infinity)
                            .frame(height: 46)
                            .contentShape(.capsule)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .capsule)
                    }
                }

                if let syncNote = model.syncNote {
                    Text(syncNote).font(.footnote).foregroundStyle(KoovuTheme.muted)
                }
            }
            .padding(.horizontal, 20)
            .padding(.bottom, 12)
        }
        .background(KoovuTheme.paper)
        .refreshable { await model.bootstrap() }
        .fullScreenCover(isPresented: $practice) {
            ListeningView(keyboardSession: false)
        }
        .navigationTitle("Home")
        .toolbar(.hidden, for: .navigationBar)
    }

    private func stat(_ title: String, value: Int, caption: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Eyebrow(text: title)
            Text(value.formatted())
                .font(.system(size: 36, weight: .semibold, design: .rounded))
                .foregroundStyle(KoovuTheme.ink)
                .contentTransition(.numericText())
            Text(caption)
                .font(.subheadline)
                .foregroundStyle(KoovuTheme.muted)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
