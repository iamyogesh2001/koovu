import AuthenticationServices
import SwiftUI

struct AuthView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.webAuthenticationSession) private var webAuthenticationSession
    @State private var screen: Screen = .welcome
    @State private var pending: Provider?
    @State private var first = ""
    @State private var last = ""
    @State private var email = ""
    @State private var phone = ""
    @State private var code = ""
    @State private var creating = false
    @State private var usingPIN = false
    @State private var resendAt = Date.distantPast
    @State private var notice: String?
    @FocusState private var focus: Field?

    enum Screen { case welcome, signUp, signIn, code }
    enum Provider { case apple, google }
    enum Field { case first, last, email, phone, code }

    private static let codeLength = 6

    var body: some View {
        ZStack {
            AuthBackground()
            if screen == .welcome {
                welcome
                    .transition(.asymmetric(insertion: .opacity, removal: .opacity.combined(with: .scale(scale: 0.98))))
            } else {
                emailScreen
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
        .foregroundStyle(Brand.snow)
        .animation(.smooth(duration: 0.35), value: screen)
    }

    // MARK: - Welcome

    private var welcome: some View {
        GeometryReader { geo in
            let tall = geo.size.height >= 760
            let roomy = geo.size.height >= 680
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 10) {
                    KoovuBadge(size: 34)
                    Text("Koovu")
                        .font(.system(size: 21, weight: .semibold))
                        .tracking(-0.3)
                }
                .padding(.top, 12)
                .opacity(model.authError == nil ? 1 : 0)

                Spacer(minLength: 20)

                if roomy {
                    DictationDemo()
                }

                VStack(alignment: .leading, spacing: 14) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Your voice,")
                        Text("typed anywhere.")
                            .foregroundStyle(.white.opacity(0.42))
                    }
                    .font(.system(size: tall ? 38 : 34, weight: .bold))
                    .tracking(-1)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)

                    Text("Talk in any app. Koovu types it out, privately, right on your iPhone.")
                        .font(.system(size: 16))
                        .lineSpacing(3)
                        .foregroundStyle(.white.opacity(0.6))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, roomy ? 36 : 0)

                Spacer(minLength: 24)

                VStack(spacing: 8) {
                    Button { apple() } label: {
                        providerLabel(.apple) {
                            Image(systemName: "apple.logo").font(.system(size: 17, weight: .medium))
                        } title: { Text("Continue with Apple") }
                    }
                    .buttonStyle(AuthButtonStyle(kind: .filled, height: 48))

                    Button { google() } label: {
                        providerLabel(.google) {
                            Image("GoogleG").resizable().scaledToFit().frame(width: 16, height: 16)
                        } title: { Text("Continue with Google") }
                    }
                    .buttonStyle(AuthButtonStyle(kind: .glass, height: 48))

                    Button { go(.signUp) } label: {
                        Label("Create account with email", systemImage: "envelope.fill")
                            .labelStyle(SpacedLabelStyle())
                    }
                    .buttonStyle(AuthButtonStyle(kind: .glass, height: 48))

                    HStack(spacing: 5) {
                        Text("Already have an account?")
                            .foregroundStyle(.white.opacity(0.55))
                        Button("Sign in") { go(.signIn) }
                            .fontWeight(.semibold)
                            .foregroundStyle(Brand.snow)
                    }
                    .font(.system(size: 14))
                    .padding(.top, 12)
                }
                .disabled(pending != nil)
            }
            .padding(.horizontal, 28)
            .padding(.bottom, 12)
            .overlay(alignment: .top) {
                if let authError = model.authError {
                    Text(authError)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundStyle(Brand.snow)
                        .multilineTextAlignment(.center)
                        .lineLimit(2)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .frame(maxWidth: .infinity)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20, style: .continuous))
                        .padding(.horizontal, 28)
                        .padding(.top, 6)
                        .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
                        .task(id: authError) {
                            try? await Task.sleep(for: .seconds(3))
                            if model.authError == authError { model.authError = nil }
                        }
                }
            }
            .animation(.smooth(duration: 0.3), value: model.authError)
        }
    }

    private func providerLabel<Icon: View, Title: View>(
        _ provider: Provider,
        @ViewBuilder icon: () -> Icon,
        @ViewBuilder title: () -> Title
    ) -> some View {
        HStack(spacing: 10) {
            if pending == provider {
                ProgressView().tint(provider == .apple ? Brand.ink : Brand.snow)
            } else {
                icon()
                title()
            }
        }
    }

    // MARK: - Email

    private var emailScreen: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Button { go(screen == .code ? (creating ? .signUp : .signIn) : .welcome) } label: {
                    Image(systemName: "chevron.left")
                        .font(.system(size: 17, weight: .semibold))
                        .frame(width: 44, height: 44)
                        .contentShape(.circle)
                }
                .buttonStyle(.plain)
                .glassEffect(.regular.interactive(), in: .circle)
                .accessibilityLabel("Back")
                .padding(.top, 8)

                VStack(alignment: .leading, spacing: 10) {
                    Text(title)
                        .font(.system(size: 34, weight: .bold))
                        .tracking(-0.8)
                    subtitle
                        .font(.system(size: 16))
                        .lineSpacing(2)
                        .foregroundStyle(.white.opacity(0.62))
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.top, 28)

                Group {
                    if screen == .code { codeBoxes } else { fields }
                }
                .padding(.top, 28)

                if let authError = model.authError {
                    message(authError, warning: true).padding(.top, 16)
                } else if let notice {
                    message(notice, warning: false).padding(.top, 16)
                }

                Button { screen == .code ? verify() : sendCode() } label: {
                    if model.isBusy { ProgressView().tint(Brand.ink) } else { Text(primaryTitle) }
                }
                .buttonStyle(AuthButtonStyle(kind: .filled))
                .disabled(model.isBusy || (screen == .code && code.count < Self.codeLength))
                .opacity(screen == .code && code.count < Self.codeLength ? 0.5 : 1)
                .padding(.top, 24)

                footerLink
                    .frame(maxWidth: .infinity)
                    .padding(.top, 20)

                if screen == .signIn {
                    pinLink
                        .frame(maxWidth: .infinity)
                        .padding(.top, 14)
                }

                if screen == .code && !usingPIN {
                    Text("Not in your inbox? Check your spam folder.")
                        .font(.system(size: 13))
                        .foregroundStyle(.white.opacity(0.42))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity)
                        .padding(.top, 28)
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
    }

    private var codeBoxes: some View {
        let digits = Array(code)
        let active = min(digits.count, Self.codeLength - 1)
        return ZStack {
            TextField("", text: $code)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
                .foregroundStyle(.clear)
                .tint(.clear)
                .focused($focus, equals: .code)
                .onChange(of: code) { _, typed in
                    let cleaned = String(typed.filter(\.isNumber).prefix(Self.codeLength))
                    if cleaned != typed { code = cleaned; return }
                    if !cleaned.isEmpty { model.authError = nil; notice = nil }
                    if cleaned.count == Self.codeLength { verify() }
                }
                .accessibilityLabel("6-digit code")

            HStack(spacing: 8) {
                ForEach(0..<Self.codeLength, id: \.self) { index in
                    Text(index < digits.count ? String(digits[index]) : "")
                        .font(.system(size: 26, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .frame(maxWidth: .infinity)
                        .frame(height: 60)
                        .glassEffect(.regular, in: .rect(cornerRadius: 16, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .strokeBorder(.white.opacity(focus == .code && index == active ? 0.6 : 0), lineWidth: 1.5)
                        }
                }
            }
            .allowsHitTesting(false)
        }
        .frame(height: 60)
        .animation(.snappy(duration: 0.15), value: code)
    }

    private var fields: some View {
        VStack(spacing: 0) {
            if screen == .signUp {
                HStack(spacing: 0) {
                    AuthField(placeholder: "First name", text: $first, icon: "person", content: .givenName, capitalization: .words)
                        .focused($focus, equals: .first)
                        .submitLabel(.next)
                        .onSubmit { focus = .last }
                    Rectangle().fill(.white.opacity(0.1)).frame(width: 1, height: 28)
                    AuthField(placeholder: "Last name", text: $last, content: .familyName, capitalization: .words)
                        .focused($focus, equals: .last)
                        .submitLabel(.next)
                        .onSubmit { focus = .email }
                }
                divider
            }
            AuthField(placeholder: "Email", text: $email, icon: "envelope", keyboard: .emailAddress, content: .emailAddress)
                .focused($focus, equals: .email)
                .submitLabel(screen == .signUp ? .next : .send)
                .onSubmit {
                    if screen == .signUp { focus = .phone } else { sendCode() }
                }
            if screen == .signUp {
                divider
                AuthField(placeholder: "Phone (optional)", text: $phone, icon: "phone", keyboard: .phonePad, content: .telephoneNumber)
                    .focused($focus, equals: .phone)
            }
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }

    private var divider: some View {
        Rectangle().fill(.white.opacity(0.1)).frame(height: 1).padding(.leading, 18)
    }

    @ViewBuilder
    private var footerLink: some View {
        switch screen {
        case .signUp:
            linkRow("Already have an account?", "Sign in") { go(.signIn) }
        case .signIn:
            linkRow("New to Koovu?", "Create an account") { go(.signUp) }
        default:
            if usingPIN {
                linkRow("No PIN?", "Email me a code") { go(.signIn) }
            } else {
                resendRow
            }
        }
    }

    private var pinLink: some View {
        #if DEBUG
        Button("Sign in with developer PIN") { startPIN() }
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(.white.opacity(0.45))
        #else
        EmptyView()
        #endif
    }

    private var resendRow: some View {
        TimelineView(.periodic(from: .now, by: 1)) { context in
            let wait = Int(resendAt.timeIntervalSince(context.date).rounded(.up))
            if wait > 0 {
                Text("Send a new code in \(wait)s")
                    .font(.system(size: 15))
                    .monospacedDigit()
                    .foregroundStyle(.white.opacity(0.45))
            } else {
                linkRow("Didn't get it?", "Send a new code") { sendCode(again: true) }
            }
        }
    }

    private func linkRow(_ lead: String, _ action: String, _ perform: @escaping () -> Void) -> some View {
        HStack(spacing: 5) {
            Text(lead).foregroundStyle(.white.opacity(0.55))
            Button(action, action: perform)
                .fontWeight(.semibold)
                .foregroundStyle(Brand.snow)
        }
        .font(.system(size: 15))
    }

    private func message(_ text: String, warning: Bool) -> some View {
        Label(text, systemImage: warning ? "exclamationmark.circle.fill" : "checkmark.circle.fill")
            .labelStyle(SpacedLabelStyle(spacing: 8, alignment: .top))
            .font(.system(size: 14, weight: .medium))
            .foregroundStyle(warning ? Color(hex: 0xFF8A80) : .white.opacity(0.8))
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var title: String {
        switch screen {
        case .signUp: return "Create your account"
        case .signIn: return "Welcome back"
        default: return usingPIN ? "Enter your PIN" : "Check your email"
        }
    }

    private var subtitle: Text {
        let address = Text(email.trimmingCharacters(in: .whitespaces)).foregroundStyle(Brand.snow).fontWeight(.semibold)
        switch screen {
        case .signUp: return Text("One account for Koovu on iPhone and Mac. We'll email you a code, so there's no password to remember.")
        case .signIn: return Text("Enter your email and we'll send you a 6-digit code to sign in.")
        default:
            if usingPIN { return Text("Developer sign-in for \(address).") }
            return Text("Enter the 6-digit code we sent to \(address).")
        }
    }

    private var primaryTitle: String {
        switch screen {
        case .signUp: return "Continue"
        case .signIn: return "Send code"
        default: return usingPIN ? "Sign in" : "Verify"
        }
    }

    // MARK: - Actions

    private func go(_ next: Screen) {
        model.authError = nil
        notice = nil
        focus = nil
        if next != .code { usingPIN = false }
        screen = next
    }

    #if DEBUG
    private func startPIN() {
        model.authError = nil
        guard email.contains("@") else {
            model.authError = "Enter your email first."
            focus = .email
            return
        }
        creating = false
        usingPIN = true
        code = ""
        go(.code)
        Task {
            try? await Task.sleep(for: .milliseconds(400))
            focus = .code
        }
    }
    #endif

    private func apple() {
        pending = .apple
        Task {
            await model.signInWithApple()
            pending = nil
        }
    }

    private func google() {
        pending = .google
        Task {
            defer { pending = nil }
            guard let start = await model.googleSignInURL() else { return }
            do {
                let callback = try await webAuthenticationSession.authenticate(
                    using: start.url,
                    callbackURLScheme: "koovu",
                    preferredBrowserSession: .ephemeral
                )
                await model.finishGoogleSignIn(callback: callback, verifier: start.verifier)
            } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
                return
            } catch {
                model.authError = error.localizedDescription
            }
        }
    }

    private var profile: AppModel.NewProfile? {
        guard creating else { return nil }
        return AppModel.NewProfile(
            first: first.trimmingCharacters(in: .whitespaces),
            last: last.trimmingCharacters(in: .whitespaces),
            phone: phone.trimmingCharacters(in: .whitespaces)
        )
    }

    private func sendCode(again: Bool = false) {
        model.authError = nil
        notice = nil
        let address = email.trimmingCharacters(in: .whitespaces)
        if !again {
            usingPIN = false
            creating = screen == .signUp
            guard address.contains("@"), address.contains(".") else {
                model.authError = "Enter a valid email address."
                return
            }
            if creating, first.trimmingCharacters(in: .whitespaces).isEmpty {
                model.authError = "Add your first name."
                focus = .first
                return
            }
        }
        focus = nil
        Task {
            guard await model.sendCode(email: address, creating: profile) else { return }
            resendAt = Date().addingTimeInterval(60)
            code = ""
            if again {
                notice = "New code sent."
            } else {
                screen = .code
            }
            try? await Task.sleep(for: .milliseconds(400))
            focus = .code
        }
    }

    private func verify() {
        guard code.count == Self.codeLength, !model.isBusy else { return }
        let address = email.trimmingCharacters(in: .whitespaces)
        let entered = code
        Task {
            var signedIn = false
            #if DEBUG
            if usingPIN {
                signedIn = await model.signInWithPIN(email: address, pin: entered)
            } else {
                signedIn = await model.verifyCode(email: address, code: entered, profile: profile)
            }
            #else
            signedIn = await model.verifyCode(email: address, code: entered, profile: profile)
            #endif
            if !signedIn {
                code = ""
                focus = .code
            }
        }
    }
}

struct SpacedLabelStyle: LabelStyle {
    var spacing: CGFloat = 10
    var alignment: VerticalAlignment = .center

    func makeBody(configuration: Configuration) -> some View {
        HStack(alignment: alignment, spacing: spacing) {
            configuration.icon
            configuration.title
        }
    }
}

/// A looping preview of Koovu typing what someone says, in a few languages.
private struct DictationDemo: View {
    private struct Sample {
        var app: String
        var language: String
        var text: String
    }

    private let samples = [
        Sample(app: "Messages", language: "English", text: "Running ten minutes late. Start without me and I'll catch up."),
        Sample(app: "Mail", language: "English", text: "Can you send the final deck by Friday? Thanks!"),
        Sample(app: "WhatsApp", language: "Español", text: "¿Cenamos a las ocho? Yo reservo la mesa."),
        Sample(app: "Notes", language: "Français", text: "Idée : lancer la bêta le 12, avec dix premiers clients."),
    ]
    private let cycle = 6.5

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let sample = samples[Int(t / cycle) % samples.count]
            let phase = t.truncatingRemainder(dividingBy: cycle)
            let typed = max(0, min(sample.text.count, Int((phase - 0.6) * 32)))
            let speaking = typed < sample.text.count
            let blink = sin(t * 7) > 0 ? 1.0 : 0.0

            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(speaking ? Brand.live : .white.opacity(0.5))
                        .frame(width: 7, height: 7)
                        .opacity(speaking ? 0.6 + 0.4 * sin(t * 6) : 1)
                    Text(speaking ? "LISTENING" : "TYPED")
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .tracking(1.2)
                        .foregroundStyle(.white.opacity(0.6))
                    Spacer()
                    Text("\(sample.app) · \(sample.language)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.45))
                        .contentTransition(.opacity)
                }

                LiveBars(time: t, active: speaking)
                    .frame(height: 28)

                Text("\(String(sample.text.prefix(typed)))\(Text("|").foregroundStyle(.white.opacity(speaking ? blink : 0)))")
                    .font(.system(size: 18, weight: .medium))
                    .lineSpacing(3)
                    .foregroundStyle(Brand.snow)
                    .frame(maxWidth: .infinity, minHeight: 50, maxHeight: 50, alignment: .topLeading)
            }
            .padding(20)
        }
        .glassEffect(.regular, in: .rect(cornerRadius: 28, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Preview of Koovu typing what you say")
    }
}

private struct LiveBars: View {
    var time: Double
    var active: Bool

    var body: some View {
        Canvas { context, size in
            let width: CGFloat = 3
            let gap: CGFloat = 3.5
            let count = Int((size.width + gap) / (width + gap))
            for index in 0..<count {
                let height = barHeight(index, count: count, max: size.height)
                let rect = CGRect(
                    x: CGFloat(index) * (width + gap),
                    y: (size.height - height) / 2,
                    width: width,
                    height: height
                )
                context.fill(Path(roundedRect: rect, cornerRadius: width / 2), with: .color(.white.opacity(active ? 0.85 : 0.3)))
            }
        }
    }

    private func barHeight(_ index: Int, count: Int, max: CGFloat) -> CGFloat {
        guard active else { return 3 }
        let x = Double(index)
        let wave = abs(sin(time * 5.2 + x * 0.55) * 0.6 + sin(time * 2.4 + x * 1.7) * 0.4)
        let envelope = 0.3 + 0.7 * sin(x / Double(Swift.max(count - 1, 1)) * .pi)
        return 3 + CGFloat(wave * envelope) * (max - 3)
    }
}
