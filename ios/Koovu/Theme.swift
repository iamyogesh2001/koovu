import SwiftUI

enum KoovuTheme {
    static let paper = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(red: 0.07, green: 0.07, blue: 0.07, alpha: 1)
            : UIColor(red: 0.965, green: 0.953, blue: 0.937, alpha: 1)
    })
    static let ink = Color.primary
    static let muted = Color.secondary
    static let card = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark
            ? UIColor(white: 0.11, alpha: 1)
            : UIColor(white: 1, alpha: 0.72)
    })
    static let line = Color.primary.opacity(0.08)
}

/// The Mac app's palette: near-black and off-white.
enum Brand {
    static let ink = Color(hex: 0x0A0A0A)
    static let snow = Color(hex: 0xFAFAFA)
    static let live = Color(hex: 0xFF5A4E)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

/// Three bars, same proportions as the app icon.
struct KoovuMark: View {
    var height: CGFloat = 24
    var color: Color = Brand.snow

    var body: some View {
        let width = height * 0.25
        HStack(alignment: .center, spacing: width * 0.58) {
            Capsule().frame(width: width, height: height * 0.5)
            Capsule().frame(width: width, height: height)
            Capsule().frame(width: width, height: height * 0.75)
        }
        .foregroundStyle(color)
        .frame(height: height)
    }
}

struct KoovuBadge: View {
    var size: CGFloat = 36

    var body: some View {
        KoovuMark(height: size * 0.42)
            .frame(width: size, height: size)
            .background(Brand.ink, in: .rect(cornerRadius: size * 0.28, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: size * 0.28, style: .continuous)
                    .strokeBorder(.white.opacity(0.16), lineWidth: 1)
            }
            .shadow(color: .white.opacity(0.08), radius: 12)
    }
}

/// Slow-moving graphite mesh behind the sign-in screens, so the glass has depth to refract.
struct AuthBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 24.0)) { context in
            let t = context.date.timeIntervalSinceReferenceDate
            let dx = Float(sin(t * 0.31)) * 0.10
            let dy = Float(cos(t * 0.23)) * 0.06
            MeshGradient(
                width: 3, height: 3,
                points: [
                    [0, 0], [0.5, 0], [1, 0],
                    [0, 0.40 - dy * 0.5], [0.52 + dx, 0.30 + dy], [1, 0.36 + dy * 0.5],
                    [0, 1], [0.5 - dx * 0.5, 1], [1, 1],
                ],
                colors: [
                    Color(hex: 0x0B0B0C), Color(hex: 0x1E1A17), Color(hex: 0x0B0B0C),
                    Color(hex: 0x121216), Color(hex: 0x3A332C), Color(hex: 0x191C24),
                    Brand.ink, Color(hex: 0x0D0D0E), Brand.ink,
                ]
            )
        }
        .ignoresSafeArea()
    }
}

struct AuthButtonStyle: ButtonStyle {
    enum Kind { case filled, glass }
    var kind: Kind
    var height: CGFloat = 54

    func makeBody(configuration: Configuration) -> some View {
        let label = configuration.label
            .font(.system(size: height < 52 ? 16 : 17, weight: .semibold))
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .contentShape(.capsule)
        return Group {
            switch kind {
            case .filled:
                label
                    .foregroundStyle(Brand.ink)
                    .background(Brand.snow, in: .capsule)
            case .glass:
                label
                    .foregroundStyle(Brand.snow)
                    .glassEffect(.regular.interactive(), in: .capsule)
            }
        }
        .scaleEffect(configuration.isPressed ? 0.97 : 1)
        .animation(.snappy(duration: 0.18), value: configuration.isPressed)
    }
}

struct AuthField: View {
    var placeholder: String
    @Binding var text: String
    var icon: String?
    var keyboard: UIKeyboardType = .default
    var content: UITextContentType?
    var capitalization: TextInputAutocapitalization = .never

    var body: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 15, weight: .medium))
                    .foregroundStyle(.white.opacity(0.4))
                    .frame(width: 20)
            }
            TextField("", text: $text, prompt: prompt)
                .font(.system(size: 17))
                .foregroundStyle(Brand.snow)
                .textContentType(content)
                .keyboardType(keyboard)
                .textInputAutocapitalization(capitalization)
                .autocorrectionDisabled()
        }
        .padding(.horizontal, 18)
        .frame(height: 56)
    }

    private var prompt: Text {
        Text(placeholder).foregroundStyle(.white.opacity(0.35))
    }
}

struct Waveform: View {
    var active: Bool = true
    var bars: Int = 5
    var color: Color = .primary

    var body: some View {
        TimelineView(.animation(minimumInterval: 1.0 / 30.0, paused: !active)) { context in
            HStack(alignment: .center, spacing: 5) {
                ForEach(0..<bars, id: \.self) { index in
                    Capsule()
                        .fill(color)
                        .frame(width: 5, height: height(index, date: context.date))
                }
            }
        }
        .frame(height: 48)
    }

    private func height(_ index: Int, date: Date) -> CGFloat {
        guard active else { return 10 }
        let t = date.timeIntervalSinceReferenceDate
        let wave = sin(t * 3.2 + Double(index) * 0.7)
        return 12 + CGFloat((wave + 1) / 2) * 34
    }
}

struct Eyebrow: View {
    var text: String
    var body: some View {
        Text(text.uppercased())
            .font(.system(size: 11, weight: .medium, design: .monospaced))
            .tracking(1.3)
            .foregroundStyle(KoovuTheme.muted)
    }
}

struct GlassCard<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}

struct KoovuField: View {
    var title: String
    @Binding var text: String
    var secure = false
    var keyboard: UIKeyboardType = .default
    var textContent: UITextContentType?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Eyebrow(text: title)
            Group {
                if secure {
                    SecureField("", text: $text)
                } else {
                    TextField("", text: $text)
                        .keyboardType(keyboard)
                        .textInputAutocapitalization(keyboard == .emailAddress ? .never : .words)
                }
            }
            .textContentType(textContent)
            .autocorrectionDisabled()
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .background(Color.primary.opacity(0.04), in: .rect(cornerRadius: 12))
        }
    }
}

struct PrimaryButton: View {
    var title: String
    var busy = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if busy { ProgressView().tint(.white) }
                else { Text(title).font(.body.weight(.semibold)) }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 52)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(.primary)
        .foregroundStyle(KoovuTheme.paper)
        .disabled(busy)
    }
}
