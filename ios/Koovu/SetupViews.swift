import SwiftUI

struct KeyboardSetupView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                Text("The keyboard is where you dictate. Recording stops when the keyboard closes, or after \(SettingsView.duration(model.settings.maxSeconds)).")
                    .foregroundStyle(KoovuTheme.muted)
                step(1, "Add the keyboard", "Settings → General → Keyboard → Keyboards → Add New Keyboard → Koovu.", done: model.keyboardSeen)
                step(2, "Allow Full Access", "Tap Koovu in the keyboard list and turn on Allow Full Access. That's how a transcript gets back into the app you were typing in.", done: model.fullAccess)
                step(3, "Allow the microphone", "The keyboard can't ask for this itself. Allow it here, once.", done: model.micAllowed)
                Button {
                    if let url = URL(string: UIApplication.openSettingsURLString) {
                        UIApplication.shared.open(url)
                    }
                } label: {
                    Text("Open Settings")
                        .font(.body.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                }
                .buttonStyle(.borderedProminent)
                .buttonBorderShape(.capsule)
                .tint(.primary)
                if !model.micAllowed {
                    Button { Task { await model.requestMicrophone() } } label: {
                        Text("Allow microphone")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.large)
                }
            }
            .padding(20)
        }
        .contentMargins(.bottom, 12, for: .scrollContent)
        .background(KoovuTheme.paper)
        .navigationTitle("Keyboard")
        .onAppear { model.refreshPermissionFlags() }
    }

    private func step(_ number: Int, _ title: String, _ detail: String, done: Bool) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: done ? "checkmark.circle.fill" : "\(number).circle")
                .font(.title3)
                .frame(width: 28)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.body.weight(.semibold))
                Text(detail).font(.subheadline).foregroundStyle(KoovuTheme.muted)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}
