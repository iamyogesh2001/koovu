import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model

    private static let levelDetail = [
        "light": "Adds punctuation and capitals, removes um and uh, and follows \"no wait\" corrections. Every other word stays exactly as you said it.",
        "medium": "Light, plus: drops stutters and doubled words, fixes small grammar, writes numbers as digits, and lays out lists and emails. Your words and order stay.",
        "heavy": "Medium, plus: cuts filler like \"basically\" and \"you know\", fixes grammar fully, and tightens long sentences. Every fact and name stays.",
    ]

    var body: some View {
        @Bindable var model = model
        Form {
            Section {
                Picker("Transcription", selection: $model.onDevice) {
                    Text("On this iPhone").tag(true)
                    Text("Groq Whisper").tag(false)
                }
                if !model.onDevice {
                    Picker("Speech model", selection: $model.settings.asrModel) {
                        Text("Whisper large v3").tag("whisper-large-v3")
                        Text("Whisper large v3 turbo").tag("whisper-large-v3-turbo")
                    }
                    Picker("Cleanup model", selection: $model.settings.llmModel) {
                        Text("Llama 3.3 70B").tag("llama-3.3-70b-versatile")
                    }
                }
            } header: {
                Text("Engine")
            } footer: {
                Text(model.onDevice
                    ? "Audio never leaves your iPhone, and it works offline."
                    : "Audio is sent to Groq with your own key. Fast, and very accurate with names.")
            }

            Section {
                Toggle("Clean up transcripts", isOn: $model.settings.cleanup)
                if model.settings.cleanup {
                    Picker("Level", selection: $model.settings.cleanupLevel) {
                        Text("Light").tag("light")
                        Text("Medium").tag("medium")
                        Text("Advanced").tag("heavy")
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Style", selection: $model.settings.outputStyle) {
                    Text("Auto").tag("auto")
                    Text("Tanglish").tag("tanglish")
                }
            } header: {
                Text("Cleanup")
            } footer: {
                Text(cleanupFooter)
            }

            Section {
                status("Koovu keyboard", done: model.keyboardSeen, yes: "Added", no: "Not added")
                status("Full Access", done: model.fullAccess, yes: "On", no: "Off")
                status("Microphone", done: model.micAllowed, yes: "Allowed", no: "Not allowed")
                NavigationLink("Keyboard setup") { KeyboardSetupView() }
                Picker("Max length", selection: $model.settings.maxSeconds) {
                    ForEach(lengths, id: \.self) { seconds in
                        Text(Self.duration(seconds)).tag(seconds)
                    }
                }
            } header: {
                Text("Keyboard")
            } footer: {
                Text("Recording stops when the keyboard closes, or when it reaches the max length.")
            }

            Section {
                HStack {
                    Text("Groq")
                    Spacer()
                    Text(model.groqKey.isEmpty ? "Missing" : "Saved")
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(model.groqKey.isEmpty ? Color.orange : Color.green)
                }
                SecureField("Paste your key (gsk_…)", text: $model.groqKey)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                Link("Get a free key at console.groq.com", destination: URL(string: "https://console.groq.com/keys")!)
            } header: {
                Text("Your own API key")
            } footer: {
                Text("Powers Groq transcription and cleanup. The key stays on this iPhone and never syncs.")
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.bottom, 24, for: .scrollContent)
        .background(KoovuTheme.paper)
        .navigationTitle("Settings")
        .safeAreaInset(edge: .bottom) {
            if let note = model.syncNote {
                Text(note)
                    .font(.footnote)
                    .foregroundStyle(.red)
                    .padding(.horizontal, 20)
                    .padding(.bottom, 8)
            }
        }
        .onAppear { model.refreshPermissionFlags() }
    }

    private var cleanupFooter: String {
        guard model.settings.cleanup else {
            return "Koovu types exactly what it hears."
        }
        var text = Self.levelDetail[model.settings.cleanupLevel] ?? ""
        if model.onDevice && !OnDeviceSpeech.cleanupAvailable {
            text += " On this iPhone, cleanup needs Apple Intelligence. Without it, Koovu adds punctuation only."
        }
        return text + " Tanglish keeps Tamil in English letters."
    }

    private var lengths: [Int] {
        Array(Set([60, 120, 180, 300, 480, model.settings.maxSeconds])).sorted()
    }

    private func status(_ title: String, done: Bool, yes: String, no: String) -> some View {
        HStack {
            Text(title)
            Spacer()
            Label(done ? yes : no, systemImage: done ? "checkmark.circle.fill" : "circle.dashed")
                .font(.subheadline)
                .foregroundStyle(done ? Color.green : KoovuTheme.muted)
        }
    }

    static func duration(_ seconds: Int) -> String {
        if seconds < 60 { return "\(seconds) seconds" }
        let minutes = seconds / 60
        let rest = seconds % 60
        let head = minutes == 1 ? "1 minute" : "\(minutes) minutes"
        return rest == 0 ? head : "\(head) \(rest) sec"
    }
}
