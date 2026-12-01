import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        Group {
            if model.signedIn {
                MainShell()
            } else {
                AuthView()
            }
        }
        .background(KoovuTheme.paper.ignoresSafeArea())
        .preferredColorScheme(model.signedIn ? nil : .dark)
        .fullScreenCover(isPresented: $model.listeningForKeyboard) {
            ListeningView(keyboardSession: true)
        }
        .onChange(of: scenePhase) { _, phase in
            model.sceneChanged(phase)
        }
        .onAppear { model.refreshPermissionFlags() }
    }
}

struct MainShell: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        TabView(selection: $model.tab) {
            Tab("Home", systemImage: "house", value: AppTab.home) {
                NavigationStack { HomeView() }
            }
            Tab("Dictionary", systemImage: "character.book.closed", value: AppTab.dictionary) {
                NavigationStack { DictionaryView() }
            }
            Tab("Settings", systemImage: "slider.horizontal.3", value: AppTab.settings) {
                NavigationStack { SettingsView() }
            }
            Tab("About", systemImage: "info.circle", value: AppTab.about) {
                NavigationStack { AboutView() }
            }
        }
        .tint(.primary)
        .scrollEdgeEffectStyle(.soft, for: .bottom)
    }
}

struct ListeningView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var keyboardSession: Bool

    var body: some View {
        VStack(spacing: 22) {
            Spacer()
            Waveform(active: model.recording || model.processing)
            Text(model.processing ? "Writing" : "Listening")
                .font(.system(size: 34, weight: .semibold, design: .rounded))
            Text(keyboardSession
                 ? "Swipe back to your app. Recording stops when the keyboard closes."
                 : "Talk naturally. Tap stop when you're done.")
                .font(.body)
                .foregroundStyle(KoovuTheme.muted)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 36)
            if let recordError = model.recordError {
                Text(recordError)
                    .font(.callout)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 28)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(KoovuTheme.paper.ignoresSafeArea())
        .safeAreaBar(edge: .bottom) {
            GlassEffectContainer {
                HStack(spacing: 12) {
                    Button("Cancel") { model.cancelActiveRecording(); dismiss() }
                        .buttonStyle(.glass)
                        .controlSize(.large)
                    Button(model.processing ? "Working" : "Stop") { model.stopActiveRecording() }
                        .buttonStyle(.glassProminent)
                        .controlSize(.large)
                        .disabled(model.processing && !model.recording)
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            }
        }
        .onChange(of: model.recording) { _, recording in
            if !recording && !model.processing && model.recordError == nil && !keyboardSession {
                dismiss()
            }
        }
        .onChange(of: model.processing) { _, processing in
            if !processing && !model.recording && !keyboardSession {
                dismiss()
            }
        }
    }
}
