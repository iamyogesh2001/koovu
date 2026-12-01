import AVFoundation
import Foundation
import Observation
import SwiftUI

@MainActor
@Observable
final class AppModel {
    var account: SupabaseAPI.Account?
    var settings = KoovuSettings() {
        didSet { settingsChanged() }
    }
    var groqKey = "" {
        didSet {
            KeychainStore.saveSecret(groqKey, account: "groq")
            guard account != nil, groqKey != oldValue, groqKey.count >= 30 else { return }
            keyPush?.cancel()
            keyPush = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(800))
                guard let self, !Task.isCancelled else { return }
                await self.pushKeys()
            }
        }
    }
    var dictations: [Dictation] = []
    var historyComplete = false
    var loadingHistory = false
    var lastSyncedAt: Date?
    var stats = DictationStats(words: 0, sessions: 0, todayWords: 0, todaySessions: 0)
    var tab: AppTab = .home
    var isBusy = false
    var authError: String?
    var syncNote: String?
    var recording = false
    var processing = false
    var listeningForKeyboard = false
    var recordError: String?
    var keyboardSeen = false
    var fullAccess = false
    var micAllowed = false
    var onDevice = UserDefaults.standard.object(forKey: "koovu.onDevice") as? Bool ?? true {
        didSet { UserDefaults.standard.set(onDevice, forKey: "koovu.onDevice") }
    }

    static let pageSize = 50

    private let recorder = Recorder()
    private var syncedSettings: KoovuSettings?
    private var saveTask: Task<Void, Never>?
    private var keyPush: Task<Void, Never>?
    private var lastKeyboardBeat = Date.distantPast
    private var backgroundWatch: Task<Void, Never>?
    private var capWatch: Task<Void, Never>?
    private let cacheURL: URL

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        cacheURL = base.appendingPathComponent("dictations.json")
        dictations = Self.loadCache(cacheURL)
        recomputeLocalStats()
        keyboardSeen = KoovuBus.defaults?.bool(forKey: KoovuBus.Key.keyboardSeen) ?? false
        fullAccess = KoovuBus.defaults?.bool(forKey: KoovuBus.Key.fullAccess) ?? false
        account = KeychainStore.load()
        if let savedGroq = KeychainStore.loadSecret("groq") { groqKey = savedGroq }
        DarwinRelay.shared.handler = { [weak self] name in
            Task { @MainActor in self?.onDarwin(name) }
        }
        DarwinRelay.shared.start(names: [KoovuBus.visible, KoovuBus.stop, KoovuBus.cancel])
        Task { await bootstrap() }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-previewHome") {
            enterPreview()
        }
        #endif
    }

    #if DEBUG
    func enterPreview() {
        account = SupabaseAPI.Account(
            accessToken: "", refreshToken: "", expiresAt: Date().addingTimeInterval(3600),
            userID: "preview", email: "yogesh@kamuit.com", firstName: "Yogesh",
            lastName: "Rethinapandian", phone: ""
        )
        keyboardSeen = false
        fullAccess = false
        micAllowed = true
        var sample = KoovuSettings()
        sample.customVocabulary = ["Koovu", "Kamuit", "Supabase", "Priya"]
        sample.corrections = [Correction(heard: "cuvu", meant: "Koovu")]
        sample.learned = [
            LearnedFix(heard: "Yogeshwita", meant: "Yogesh", at: Int(Date().timeIntervalSince1970) - 120),
            LearnedFix(heard: "super base", meant: "Supabase", at: Int(Date().timeIntervalSince1970) - 90000),
        ]
        syncedSettings = sample
        settings = sample
        stats = DictationStats(words: 12840, sessions: 86, todayWords: 342, todaySessions: 4)
        historyComplete = true
        let lines = [
            "Send the deck to Priya before the standup, and keep the pricing slide as it is.",
            "I'm free this evening. Shall we do the call at six?",
            "Reminder: book the flights before prices go up this week.",
            "Can you share the Supabase dashboard link with the team?",
            "Running ten minutes late. Start without me and I'll catch up.",
            "Groceries: oat milk, eggs, spinach, and the good coffee.",
            "Thanks for the quick turnaround. The new onboarding flow looks great.",
            "Let's move the design review to Thursday at 3 PM.",
        ]
        dictations = (0..<22).map { index in
            let text = lines[index % lines.count]
            return Dictation(
                id: UUID(), text: text, words: text.split(separator: " ").count,
                source: index % 3 == 2 ? "practice" : "keyboard", asrModel: "apple-speech",
                llmModel: "apple-intelligence", createdAt: Date().addingTimeInterval(Double(-index) * 3.1 * 3600)
            )
        }
        let tabArg = ProcessInfo.processInfo.arguments
        if let index = tabArg.firstIndex(of: "-previewTab"), tabArg.indices.contains(index + 1) {
            switch tabArg[index + 1] {
            case "dictionary": tab = .dictionary
            case "settings": tab = .settings
            case "about": tab = .about
            default: tab = .home
            }
        }
    }
    #endif

    var firstName: String {
        let name = account?.firstName.trimmingCharacters(in: .whitespaces) ?? ""
        if !name.isEmpty { return name }
        let email = account?.email ?? ""
        let prefix = email.split(separator: "@").first.map(String.init) ?? ""
        return prefix.isEmpty ? "there" : prefix.capitalized
    }

    var signedIn: Bool { account != nil }

    var speechTitle: String { onDevice ? "On this iPhone" : settings.asrTitle }

    var cleanupTitle: String {
        guard settings.cleanup else { return "Off" }
        let level = settings.cleanupLevel == "heavy" ? "Advanced" : settings.cleanupLevel.capitalized
        if !onDevice { return "\(settings.llmTitle) · \(level)" }
        return OnDeviceSpeech.cleanupAvailable ? "Apple Intelligence · \(level)" : "Punctuation only"
    }

    func bootstrap() async {
        #if DEBUG
        if account?.userID == "preview" { return }
        #endif
        refreshPermissionFlags()
        if onDevice { Task.detached(priority: .utility) { await OnDeviceSpeech.prepare(language: "en") } }
        guard var account else { return }
        if account.expiresAt < Date() {
            do { account = try await SupabaseAPI.refresh(account) }
            catch {
                self.account = nil
                KeychainStore.clear()
                return
            }
            self.account = account
            KeychainStore.save(account)
        }
        await reloadRemote()
    }

    func refreshPermissionFlags() {
        keyboardSeen = KoovuBus.defaults?.bool(forKey: KoovuBus.Key.keyboardSeen) ?? keyboardSeen
        fullAccess = KoovuBus.defaults?.bool(forKey: KoovuBus.Key.fullAccess) ?? fullAccess
        micAllowed = AVAudioApplication.shared.recordPermission == .granted
    }

    struct NewProfile {
        var first: String
        var last: String
        var phone: String
    }

    /// Emails a 6-digit code. Pass a profile to create the account if it doesn't exist yet.
    func sendCode(email: String, creating profile: NewProfile?) async -> Bool {
        authError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            if let profile {
                try await SupabaseAPI.sendCode(
                    email: email, createUser: true, firstName: profile.first, lastName: profile.last, phone: profile.phone
                )
            } else {
                try await SupabaseAPI.sendCode(email: email, createUser: false)
            }
            return true
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    func verifyCode(email: String, code: String, profile: NewProfile?) async -> Bool {
        authError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            var created = try await SupabaseAPI.verifyCode(email: email, code: code)
            if created.firstName.isEmpty, let profile, !profile.first.isEmpty {
                created.firstName = profile.first
                created.lastName = profile.last
                try? await SupabaseAPI.updateProfile(firstName: profile.first, lastName: profile.last, token: created.accessToken)
            }
            await adopt(created)
            return true
        } catch {
            authError = error.localizedDescription
            return false
        }
    }

    #if DEBUG
    func signInWithPIN(email: String, pin: String) async -> Bool {
        authError = nil
        isBusy = true
        defer { isBusy = false }
        do {
            await adopt(try await SupabaseAPI.signIn(email: email, pin: pin))
            return true
        } catch {
            let text = error.localizedDescription
            authError = text.contains("Invalid login credentials") ? "That PIN doesn't match this email." : text
            return false
        }
    }
    #endif

    func signInWithApple() async {
        authError = nil
        do {
            guard let credential = try await AppleSignIn().run() else { return }
            isBusy = true
            defer { isBusy = false }
            var created = try await SupabaseAPI.signIn(provider: "apple", idToken: credential.idToken, nonce: credential.rawNonce)
            if created.firstName.isEmpty, !credential.firstName.isEmpty {
                created.firstName = credential.firstName
                created.lastName = credential.lastName
                try? await SupabaseAPI.updateProfile(
                    firstName: credential.firstName, lastName: credential.lastName, token: created.accessToken
                )
            }
            await adopt(created)
        } catch {
            authError = error.localizedDescription
        }
    }

    /// Returns the URL to open in the browser sheet, or nil if Google isn't turned on for this project.
    func googleSignInURL() async -> (url: URL, verifier: String)? {
        authError = nil
        guard await SupabaseAPI.enabledProviders().contains("google") else {
            authError = "Google sign-in is coming soon."
            return nil
        }
        let verifier = SignInSecrets.random()
        let url = SupabaseAPI.authorizeURL(provider: "google", codeChallenge: SignInSecrets.sha256Base64URL(verifier))
        return (url, verifier)
    }

    func finishGoogleSignIn(callback: URL, verifier: String) async {
        let items = URLComponents(url: callback, resolvingAgainstBaseURL: false)?.queryItems ?? []
        guard let code = items.first(where: { $0.name == "code" })?.value else {
            authError = items.first(where: { $0.name == "error_description" })?.value ?? "Google sign-in didn't finish."
            return
        }
        isBusy = true
        defer { isBusy = false }
        do {
            await adopt(try await SupabaseAPI.exchange(code: code, verifier: verifier))
        } catch {
            authError = error.localizedDescription
        }
    }

    func signOut() async {
        if let token = account?.accessToken { await SupabaseAPI.signOut(token: token) }
        resetLocal()
    }

    /// Returns an error message, or nil once the account is gone.
    func deleteAccount() async -> String? {
        guard let current = await liveAccount() else { return "You're not signed in." }
        do {
            try await SupabaseAPI.deleteAccount(token: current.accessToken)
            resetLocal()
            return nil
        } catch {
            return error.localizedDescription
        }
    }

    func pushKeys() async {
        guard let current = await liveAccount(), groqKey.count >= 30 else { return }
        try? await SupabaseAPI.saveAPIKey(groq: groqKey, token: current.accessToken)
    }

    func saveSettings() async {
        guard let current = await liveAccount() else { return }
        let snapshot = settings
        do {
            try await SupabaseAPI.upsertSettings(snapshot, userID: current.userID, token: current.accessToken)
            syncedSettings = snapshot
            lastSyncedAt = Date()
            syncNote = nil
        } catch {
            syncNote = error.localizedDescription
        }
    }

    func loadOlderDictations() async {
        guard !historyComplete, !loadingHistory else { return }
        loadingHistory = true
        defer { loadingHistory = false }
        guard let current = await liveAccount() else { return }
        do {
            let page = try await SupabaseAPI.fetchDictations(
                token: current.accessToken, offset: dictations.count, limit: Self.pageSize
            )
            let known = Set(dictations.map(\.id))
            dictations += page.filter { !known.contains($0.id) }
            historyComplete = page.count < Self.pageSize
        } catch {
            syncNote = error.localizedDescription
        }
    }

    /// Searches everything on the account, not just what's loaded.
    func searchDictations(_ query: String) async -> [Dictation] {
        let local = dictations.filter { $0.text.localizedCaseInsensitiveContains(query) }
        let term = query.replacingOccurrences(of: "*", with: "").replacingOccurrences(of: "%", with: "")
        guard !term.isEmpty, let current = await liveAccount(),
              let remote = try? await SupabaseAPI.fetchDictations(token: current.accessToken, limit: 200, search: term)
        else { return local }
        var seen = Set<UUID>()
        return (remote + local)
            .filter { seen.insert($0.id).inserted }
            .sorted { $0.createdAt > $1.createdAt }
    }

    func requestMicrophone() async {
        let granted = await AVAudioApplication.requestRecordPermission()
        micAllowed = granted
    }

    func handle(_ url: URL) {
        guard url.scheme == KoovuBus.urlScheme else { return }
        switch url.host {
        case "record":
            listeningForKeyboard = true
            Task { await startRecording(source: "keyboard") }
        case "settings":
            tab = .settings
        default:
            break
        }
    }

    func startPractice() async {
        listeningForKeyboard = false
        await startRecording(source: "practice")
    }

    func stopActiveRecording() {
        Task { await finishRecording(keep: true) }
    }

    func cancelActiveRecording() {
        Task { await finishRecording(keep: false) }
    }

    func sceneChanged(_ phase: ScenePhase) {
        refreshPermissionFlags()
        guard recording else { return }
        if phase == .active {
            backgroundWatch?.cancel()
            return
        }
        guard phase == .background else { return }
        if listeningForKeyboard {
            backgroundWatch?.cancel()
            backgroundWatch = Task { [weak self] in
                try? await Task.sleep(nanoseconds: 8_000_000_000)
                guard let self, !Task.isCancelled, self.recording else { return }
                if Date().timeIntervalSince(self.lastKeyboardBeat) > 2 {
                    await self.finishRecording(keep: true)
                }
            }
        } else {
            Task { await finishRecording(keep: true) }
        }
    }

    // MARK: - Private

    private func adopt(_ created: SupabaseAPI.Account) async {
        account = created
        KeychainStore.save(created)
        await reloadRemote(pushIfMissing: true)
    }

    /// The signed-in account, with its token renewed first if it has expired.
    private func liveAccount() async -> SupabaseAPI.Account? {
        guard let current = account else { return nil }
        guard current.expiresAt < Date() else { return current }
        guard let renewed = try? await SupabaseAPI.refresh(current) else { return current }
        account = renewed
        KeychainStore.save(renewed)
        return renewed
    }

    private func settingsChanged() {
        KoovuBus.defaults?.set(settings.outputStyle, forKey: KoovuBus.Key.outputStyle)
        guard account != nil, settings != syncedSettings else { return }
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(700))
            guard let self, !Task.isCancelled else { return }
            await self.saveSettings()
        }
    }

    private func resetLocal() {
        saveTask?.cancel()
        account = nil
        groqKey = ""
        KeychainStore.clear()
        syncedSettings = nil
        settings = KoovuSettings()
        dictations = []
        historyComplete = false
        lastSyncedAt = nil
        syncNote = nil
        try? FileManager.default.removeItem(at: cacheURL)
        recomputeLocalStats()
        tab = .home
        KoovuBus.setPhase(KoovuBus.Phase.idle)
    }

    private func reloadRemote(pushIfMissing: Bool = false) async {
        guard let account else { return }
        do {
            if let row = try await SupabaseAPI.fetchSettings(token: account.accessToken) {
                syncedSettings = row.settings
                settings = row.settings
            } else if pushIfMissing {
                try await SupabaseAPI.upsertSettings(settings, userID: account.userID, token: account.accessToken)
                syncedSettings = settings
            }
            if groqKey.isEmpty, let remote = try? await SupabaseAPI.fetchAPIKeys(token: account.accessToken),
               let saved = remote["groq_api_key"], saved.count >= 30 {
                groqKey = saved
            } else if groqKey.count >= 30 {
                try? await SupabaseAPI.saveAPIKey(groq: groqKey, token: account.accessToken)
            }
            dictations = try await SupabaseAPI.fetchDictations(token: account.accessToken, limit: Self.pageSize)
            historyComplete = dictations.count < Self.pageSize
            persistCache()
            stats = try await SupabaseAPI.fetchStats(token: account.accessToken)
            lastSyncedAt = Date()
            syncNote = nil
        } catch {
            syncNote = error.localizedDescription
            recomputeLocalStats()
        }
    }

    private func onDarwin(_ name: String) {
        switch name {
        case KoovuBus.visible:
            lastKeyboardBeat = Date()
            refreshPermissionFlags()
        case KoovuBus.stop:
            guard recording else { return }
            Task { await finishRecording(keep: true) }
        case KoovuBus.cancel:
            guard recording || processing else { return }
            Task { await finishRecording(keep: false) }
        default:
            break
        }
    }

    private func startRecording(source: String) async {
        guard !recording, !processing else { return }
        recordError = nil
        if AVAudioApplication.shared.recordPermission != .granted {
            await requestMicrophone()
        }
        guard micAllowed else {
            recordError = "Turn on the microphone for Koovu in Settings."
            KoovuBus.setPhase(KoovuBus.Phase.error, status: recordError ?? "")
            return
        }
        guard onDevice || !groqKey.isEmpty else {
            recordError = "Add your Groq key in Settings, or switch to On this iPhone."
            KoovuBus.setPhase(KoovuBus.Phase.error, status: recordError ?? "")
            listeningForKeyboard = source == "keyboard"
            return
        }
        do {
            try recorder.start()
            recording = true
            listeningForKeyboard = source == "keyboard"
            KoovuBus.setPhase(KoovuBus.Phase.recording)
            armCap()
        } catch {
            recordError = error.localizedDescription
            KoovuBus.setPhase(KoovuBus.Phase.error, status: recordError ?? "")
        }
    }

    private func armCap() {
        capWatch?.cancel()
        let seconds = UInt64(min(480, max(10, settings.maxSeconds)))
        capWatch = Task { [weak self] in
            try? await Task.sleep(nanoseconds: seconds * 1_000_000_000)
            guard let self, !Task.isCancelled, self.recording else { return }
            await self.finishRecording(keep: true)
        }
    }

    private func finishRecording(keep: Bool) async {
        guard recording || recorder.isRecording else { return }
        capWatch?.cancel()
        let wav = recorder.stop()
        let source = listeningForKeyboard ? "keyboard" : "practice"
        guard keep, let wav, wav.count > 1000 else {
            recording = false
            processing = false
            listeningForKeyboard = false
            KoovuBus.setPhase(KoovuBus.Phase.idle)
            return
        }
        processing = true
        recording = false
        KoovuBus.setPhase(KoovuBus.Phase.processing, status: "Writing…")
        var active = settings
        if let override = KoovuBus.defaults?.string(forKey: KoovuBus.Key.outputStyle), !override.isEmpty {
            active.outputStyle = override
        }
        do {
            let cleaned: String
            var asrLabel = active.asrModel
            var llmLabel = active.llmModel
            if onDevice {
                let raw = OnDeviceSpeech.applyCorrections(
                    try await OnDeviceSpeech.transcribe(wav: wav, language: active.language),
                    active.allCorrections
                )
                let polished = active.cleanup ? await OnDeviceSpeech.cleanup(raw, settings: active) : nil
                cleaned = polished ?? raw
                asrLabel = "apple-speech"
                llmLabel = polished == nil ? "none" : "apple-intelligence"
            } else {
                let raw = try await GroqClient.transcribe(wav: wav, settings: active, apiKey: groqKey)
                let text = try await GroqClient.cleanup(raw: raw, settings: active, apiKey: groqKey)
                cleaned = text.isEmpty ? raw : text
            }
            guard !cleaned.isEmpty else {
                KoovuBus.setPhase(KoovuBus.Phase.error, status: "We didn't catch anything.")
                processing = false
                return
            }
            let item = Dictation(
                id: UUID(), text: cleaned, words: cleaned.split { $0.isWhitespace }.count,
                source: source, asrModel: asrLabel, llmModel: llmLabel, createdAt: Date()
            )
            dictations.insert(item, at: 0)
            persistCache()
            recomputeLocalStats()
            if source == "keyboard" {
                KoovuBus.defaults?.set(cleaned, forKey: KoovuBus.Key.pendingText)
                KoovuBus.post(KoovuBus.ready)
            }
            KoovuBus.setPhase(KoovuBus.Phase.idle, status: "Inserted")
            if let account = await liveAccount() {
                do {
                    try await SupabaseAPI.insertDictation(item, userID: account.userID, token: account.accessToken)
                    stats = try await SupabaseAPI.fetchStats(token: account.accessToken)
                    syncNote = nil
                } catch {
                    syncNote = "Saved on this iPhone. \(error.localizedDescription)"
                }
            }
        } catch {
            recordError = error.localizedDescription
            KoovuBus.setPhase(KoovuBus.Phase.error, status: recordError ?? "")
        }
        processing = false
        listeningForKeyboard = false
    }

    private func recomputeLocalStats() {
        let calendar = Calendar.current
        let today = dictations.filter { calendar.isDateInToday($0.createdAt) }
        stats = DictationStats(
            words: dictations.reduce(0) { $0 + $1.words },
            sessions: dictations.count,
            todayWords: today.reduce(0) { $0 + $1.words },
            todaySessions: today.count
        )
    }

    private func persistCache() {
        let folder = cacheURL.deletingLastPathComponent()
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let slice = Array(dictations.prefix(200))
        if let data = try? JSONEncoder.iso.encode(slice) {
            try? data.write(to: cacheURL, options: .atomic)
        }
    }

    private static func loadCache(_ url: URL) -> [Dictation] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder.iso.decode([Dictation].self, from: data)) ?? []
    }
}

enum AppTab: Hashable {
    case home, dictionary, settings, about
}

private extension JSONEncoder {
    static let iso: JSONEncoder = {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        return encoder
    }()
}

private extension JSONDecoder {
    static let iso: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }()
}

enum KeychainStore {
    private static let service = "com.kamuit.koovu"

    static func save(_ account: SupabaseAPI.Account) {
        guard let data = try? JSONEncoder().encode(StoredAccount(account)) else { return }
        write(data, account: "session")
    }

    static func load() -> SupabaseAPI.Account? {
        guard let data = read("session"),
              let stored = try? JSONDecoder().decode(StoredAccount.self, from: data) else { return nil }
        return stored.account
    }

    static func saveSecret(_ value: String, account: String) {
        write(Data(value.utf8), account: account)
    }

    static func loadSecret(_ account: String) -> String? {
        guard let data = read(account) else { return nil }
        return String(data: data, encoding: .utf8)
    }

    static func clear() {
        for name in ["session", "groq"] { delete(name) }
    }

    private static func write(_ data: Data, account: String) {
        delete(account)
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlock,
        ]
        SecItemAdd(query as CFDictionary, nil)
    }

    private static func read(_ account: String) -> Data? {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecReturnData as String: true,
            kSecMatchLimit as String: kSecMatchLimitOne,
        ]
        var item: CFTypeRef?
        guard SecItemCopyMatching(query as CFDictionary, &item) == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func delete(_ account: String) {
        let query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
        ]
        SecItemDelete(query as CFDictionary)
    }
}

private struct StoredAccount: Codable {
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var userID: String
    var email: String
    var firstName: String
    var lastName: String
    var phone: String

    init(_ account: SupabaseAPI.Account) {
        accessToken = account.accessToken
        refreshToken = account.refreshToken
        expiresAt = account.expiresAt
        userID = account.userID
        email = account.email
        firstName = account.firstName
        lastName = account.lastName
        phone = account.phone
    }

    var account: SupabaseAPI.Account {
        SupabaseAPI.Account(
            accessToken: accessToken, refreshToken: refreshToken, expiresAt: expiresAt,
            userID: userID, email: email, firstName: firstName, lastName: lastName, phone: phone
        )
    }
}
