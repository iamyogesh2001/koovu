import Foundation

/// Names shared by the Koovu app and the keyboard extension.
enum KoovuBus {
    static let groupID = "group.com.kamuit.koovu"
    static let urlScheme = "koovu"

    static let visible = "com.kamuit.koovu.keyboard.visible"
    static let stop = "com.kamuit.koovu.keyboard.stop"
    static let cancel = "com.kamuit.koovu.keyboard.cancel"
    static let ready = "com.kamuit.koovu.transcript.ready"

    enum Key {
        static let phase = "phase"
        static let status = "status"
        static let handoffUntil = "handoffUntil"
        static let keyboardSeen = "keyboardSeen"
        static let fullAccess = "fullAccess"
        static let pendingText = "pendingText"
        static let outputStyle = "outputStyle"
        static let lastInsertCount = "lastInsertCount"
    }

    enum Phase {
        static let idle = "idle"
        static let starting = "starting"
        static let recording = "recording"
        static let processing = "processing"
        static let error = "error"
    }

    static var defaults: UserDefaults? {
        UserDefaults(suiteName: groupID)
    }

    static func post(_ name: String) {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(name as CFString),
            nil,
            nil,
            true
        )
    }

    static func phase() -> String {
        defaults?.string(forKey: Key.phase) ?? Phase.idle
    }

    static func setPhase(_ value: String, status: String = "") {
        let store = defaults
        store?.set(value, forKey: Key.phase)
        store?.set(status, forKey: Key.status)
    }

    static func beginHandoff() {
        defaults?.set(Date().timeIntervalSince1970 + 8, forKey: Key.handoffUntil)
        setPhase(Phase.starting)
    }

    static func handoffIsLive() -> Bool {
        let until = defaults?.double(forKey: Key.handoffUntil) ?? 0
        return Date().timeIntervalSince1970 < until
    }
}

/// One process-wide doorbell between the app and the keyboard.
final class DarwinRelay {
    static let shared = DarwinRelay()
    var handler: ((String) -> Void)?
    private var started = false

    func start(names: [String]) {
        guard !started else { return }
        started = true
        let center = CFNotificationCenterGetDarwinNotifyCenter()
        for name in names {
            CFNotificationCenterAddObserver(
                center,
                Unmanaged.passUnretained(self).toOpaque(),
                { _, _, incoming, _, _ in
                    let raw = incoming?.rawValue as String? ?? ""
                    DispatchQueue.main.async {
                        DarwinRelay.shared.handler?(raw)
                    }
                },
                name as CFString,
                nil,
                .deliverImmediately
            )
        }
    }
}
