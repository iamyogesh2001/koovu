import Foundation

/// The same Supabase project the Mac app uses.
enum SupabaseAPI {
    static let projectURL = URL(string: "https://kvvdscjpyvodmnuuqwul.supabase.co")!
    static let publishableKey = "sb_publishable_7oxx8MZkg643zsF2Uj5BIw_9PodxF8i"

    struct Account: Sendable {
        var accessToken: String
        var refreshToken: String
        var expiresAt: Date
        var userID: String
        var email: String
        var firstName: String
        var lastName: String
        var phone: String
    }

    struct SettingsRow: Sendable {
        var settings: KoovuSettings
    }

    enum APIError: LocalizedError {
        case message(String)
        case paused
        var errorDescription: String? {
            switch self {
            case .message(let text): return text
            case .paused:
                return "Koovu's database is paused. Open the Supabase project to wake it, then try again."
            }
        }
    }

    /// Emails a one-time code. With `createUser` false, an unknown email fails instead of creating an account.
    static func sendCode(email: String, createUser: Bool, firstName: String = "", lastName: String = "", phone: String = "") async throws {
        var body: [String: Any] = ["email": email, "create_user": createUser]
        if createUser {
            var data: [String: String] = ["first_name": firstName, "last_name": lastName]
            if !phone.isEmpty { data["phone"] = phone }
            body["data"] = data
        }
        _ = try await authJSON(path: "/otp", method: "POST", body: body, token: nil)
    }

    static func verifyCode(email: String, code: String) async throws -> Account {
        let json = try await authJSON(
            path: "/verify",
            method: "POST",
            body: ["type": "email", "email": email, "token": code],
            token: nil
        )
        guard let account = try account(from: json, fallbackEmail: email) else {
            throw APIError.message("That code didn't work. Send a new one and try again.")
        }
        return account
    }

    #if DEBUG
    /// Developer sign-in for builds run from Xcode. The PIN is the account's password on the server.
    static func signIn(email: String, pin: String) async throws -> Account {
        let json = try await authJSON(
            path: "/token?grant_type=password",
            method: "POST",
            body: ["email": email, "password": pin],
            token: nil
        )
        guard let account = try account(from: json, fallbackEmail: email) else {
            throw APIError.message("That PIN didn't work.")
        }
        return account
    }
    #endif

    static func refresh(_ account: Account) async throws -> Account {
        let json = try await authJSON(
            path: "/token?grant_type=refresh_token",
            method: "POST",
            body: ["refresh_token": account.refreshToken],
            token: nil
        )
        guard let next = try self.account(from: json, fallbackEmail: account.email) else {
            throw APIError.message("Your session expired. Sign in again.")
        }
        var merged = next
        if merged.firstName.isEmpty { merged.firstName = account.firstName }
        if merged.lastName.isEmpty { merged.lastName = account.lastName }
        return merged
    }

    static let oauthCallback = "koovu://auth-callback"

    static func signIn(provider: String, idToken: String, nonce: String) async throws -> Account {
        let json = try await authJSON(
            path: "/token?grant_type=id_token",
            method: "POST",
            body: ["provider": provider, "id_token": idToken, "nonce": nonce],
            token: nil
        )
        guard let account = try account(from: json, fallbackEmail: "") else {
            throw APIError.message("Sign-in didn't finish. Try again.")
        }
        return account
    }

    static func authorizeURL(provider: String, codeChallenge: String) -> URL {
        var components = URLComponents(url: projectURL.appending(path: "/auth/v1/authorize"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "provider", value: provider),
            URLQueryItem(name: "redirect_to", value: oauthCallback),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "s256"),
        ]
        return components.url!
    }

    static func exchange(code: String, verifier: String) async throws -> Account {
        let json = try await authJSON(
            path: "/token?grant_type=pkce",
            method: "POST",
            body: ["auth_code": code, "code_verifier": verifier],
            token: nil
        )
        guard let account = try account(from: json, fallbackEmail: "") else {
            throw APIError.message("Sign-in didn't finish. Try again.")
        }
        return account
    }

    static func enabledProviders() async -> Set<String> {
        var request = URLRequest(url: projectURL.appending(path: "/auth/v1/settings"))
        apply(&request, token: nil)
        guard let (data, _) = try? await URLSession.shared.data(for: request),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let external = json["external"] as? [String: Any] else { return [] }
        return Set(external.compactMap { key, value in (value as? Bool) == true ? key : nil })
    }

    static func updateProfile(firstName: String, lastName: String, token: String) async throws {
        _ = try await authJSON(
            path: "/user",
            method: "PUT",
            body: ["data": ["first_name": firstName, "last_name": lastName]],
            token: token
        )
    }

    static func signOut(token: String) async {
        var request = URLRequest(url: projectURL.appending(path: "/auth/v1/logout"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        _ = try? await URLSession.shared.data(for: request)
    }

    static func fetchSettings(token: String) async throws -> SettingsRow? {
        var components = URLComponents(url: projectURL.appending(path: "/rest/v1/user_settings"), resolvingAgainstBaseURL: false)!
        components.queryItems = [URLQueryItem(name: "select", value: "*")]
        var request = URLRequest(url: components.url!)
        apply(&request, token: token)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let rows = (try JSONSerialization.jsonObject(with: data) as? [[String: Any]]) ?? []
        guard let row = rows.first else { return nil }
        let settingsObject = row["settings"] as? [String: Any] ?? [:]
        return SettingsRow(settings: KoovuSettings(object: settingsObject))
    }

    /// Encrypted API keys for this signed-in user. The settings row does not hold the raw key.
    static func fetchAPIKeys(token: String) async throws -> [String: String] {
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/rpc/my_api_keys"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.httpBody = Data("{}".utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let json = (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
        var keys: [String: String] = [:]
        for name in ["groq_api_key", "deepgram_api_key"] {
            if let value = json[name] as? String, !value.isEmpty { keys[name] = value }
        }
        return keys
    }

    static func saveAPIKey(groq: String, token: String) async throws {
        guard groq.count >= 30 else { return }
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/rpc/save_my_api_keys"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: ["payload": ["groq_api_key": groq]])
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
    }

    static func upsertSettings(_ settings: KoovuSettings, userID: String, token: String) async throws {
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/user_settings"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.setValue("resolution=merge-duplicates,return=minimal", forHTTPHeaderField: "Prefer")
        let body: [String: Any] = [
            "user_id": userID,
            "settings": settings.syncJSON(),
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
    }

    static func insertDictation(_ item: Dictation, userID: String, token: String) async throws {
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/dictations"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.setValue("return=minimal", forHTTPHeaderField: "Prefer")
        let body: [String: Any] = [
            "id": item.id.uuidString,
            "user_id": userID,
            "text": item.text,
            "words": item.words,
            "source": item.source,
            "asr_model": item.asrModel,
            "llm_model": item.llmModel,
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
    }

    static func fetchDictations(token: String, offset: Int = 0, limit: Int = 50, search: String = "") async throws -> [Dictation] {
        var components = URLComponents(url: projectURL.appending(path: "/rest/v1/dictations"), resolvingAgainstBaseURL: false)!
        components.queryItems = [
            URLQueryItem(name: "select", value: "id,text,words,source,asr_model,llm_model,created_at"),
            URLQueryItem(name: "order", value: "created_at.desc"),
            URLQueryItem(name: "offset", value: String(offset)),
            URLQueryItem(name: "limit", value: String(limit)),
        ]
        if !search.isEmpty {
            components.queryItems?.append(URLQueryItem(name: "text", value: "ilike.*\(search)*"))
        }
        var request = URLRequest(url: components.url!)
        apply(&request, token: token)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let rows = try JSONDecoder.koovu.decode([DictationPayload].self, from: data)
        return rows.map(\.dictation)
    }

    static func fetchStats(token: String) async throws -> DictationStats {
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/rpc/my_dictation_stats"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.httpBody = Data("{}".utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let rows = try JSONDecoder().decode([DictationStats].self, from: data)
        return rows.first ?? DictationStats(words: 0, sessions: 0, todayWords: 0, todaySessions: 0)
    }

    /// Deletes the signed-in user. Their settings and dictations cascade with it.
    static func deleteAccount(token: String) async throws {
        var request = URLRequest(url: projectURL.appending(path: "/rest/v1/rpc/delete_my_account"))
        request.httpMethod = "POST"
        apply(&request, token: token)
        request.httpBody = Data("{}".utf8)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
    }

    // MARK: - Decoding

    private struct DictationPayload: Decodable {
        var id: UUID
        var text: String
        var words: Int
        var source: String
        var asrModel: String?
        var llmModel: String?
        var createdAt: Date
        enum CodingKeys: String, CodingKey {
            case id, text, words, source
            case asrModel = "asr_model"
            case llmModel = "llm_model"
            case createdAt = "created_at"
        }
        var dictation: Dictation {
            Dictation(id: id, text: text, words: words, source: source,
                      asrModel: asrModel ?? "whisper-large-v3",
                      llmModel: llmModel ?? "llama-3.3-70b-versatile",
                      createdAt: createdAt)
        }
    }

    private static func account(from json: [String: Any], fallbackEmail: String) throws -> Account? {
        let session = json["session"] as? [String: Any]
        let token = (json["access_token"] as? String) ?? (session?["access_token"] as? String)
        let refresh = (json["refresh_token"] as? String) ?? (session?["refresh_token"] as? String)
        guard let token, let refresh else {
            if json["user"] != nil || session?["user"] != nil { return nil }
            throw APIError.message(errorText(json))
        }
        let user = (json["user"] as? [String: Any]) ?? (session?["user"] as? [String: Any]) ?? [:]
        let meta = user["user_metadata"] as? [String: Any] ?? [:]
        let expiresIn = (json["expires_in"] as? Int) ?? (session?["expires_in"] as? Int) ?? 3600
        let userID = (user["id"] as? String) ?? jwtSubject(token)
        let fullName = ((meta["full_name"] as? String) ?? (meta["name"] as? String) ?? "")
            .split(separator: " ").map(String.init)
        return Account(
            accessToken: token,
            refreshToken: refresh,
            expiresAt: Date().addingTimeInterval(TimeInterval(expiresIn - 60)),
            userID: userID,
            email: (user["email"] as? String) ?? fallbackEmail,
            firstName: (meta["first_name"] as? String) ?? fullName.first ?? "",
            lastName: (meta["last_name"] as? String) ?? fullName.dropFirst().joined(separator: " "),
            phone: (meta["phone"] as? String) ?? ""
        )
    }

    private static func jwtSubject(_ token: String) -> String {
        let parts = token.split(separator: ".")
        guard parts.count > 1 else { return "" }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        let remainder = payload.count % 4
        if remainder != 0 { payload += String(repeating: "=", count: 4 - remainder) }
        guard let data = Data(base64Encoded: payload),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let sub = json["sub"] as? String else { return "" }
        return sub
    }

    private static func authJSON(path: String, method: String, body: [String: Any], token: String?) async throws -> [String: Any] {
        // appending(path:) would percent-encode the "?" in paths like "/token?grant_type=…".
        var request = URLRequest(url: URL(string: projectURL.absoluteString + "/auth/v1" + path)!)
        request.httpMethod = method
        apply(&request, token: token)
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        return (try JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    private static func apply(_ request: inout URLRequest, token: String?) {
        request.setValue(publishableKey, forHTTPHeaderField: "apikey")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let token { request.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization") }
    }

    private static func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else { return }
        guard http.statusCode >= 400 else { return }
        let text = String(data: data, encoding: .utf8) ?? ""
        let lower = text.lowercased()
        if lower.contains("paused") || http.statusCode == 540 || lower.contains("project is not active") {
            throw APIError.paused
        }
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            throw APIError.message(errorText(json))
        }
        throw APIError.message(text.isEmpty ? "Request failed (\(http.statusCode))." : text)
    }

    private static func errorText(_ json: [String: Any]) -> String {
        switch json["error_code"] as? String {
        case "otp_expired": return "That code is wrong or has expired. Check the email or send a new one."
        case "otp_disabled": return "There's no Koovu account with this email yet. Create one instead."
        case "over_email_send_rate_limit": return "Too many codes requested. Wait a minute, then try again."
        default: break
        }
        if let msg = json["msg"] as? String, msg.hasPrefix("Error sending") {
            return "We couldn't email a code to this address. Check it, or use a different email."
        }
        let candidates = [json["msg"], json["error_description"], json["message"], json["error"]]
        for value in candidates {
            if let text = value as? String, !text.isEmpty, text != "invalid_grant" { return text }
        }
        return "Something went wrong. Try again."
    }
}

struct DictationStats: Codable, Sendable {
    var words: Int
    var sessions: Int
    var todayWords: Int
    var todaySessions: Int

    enum CodingKeys: String, CodingKey {
        case words, sessions
        case todayWords = "today_words"
        case todaySessions = "today_sessions"
    }

    init(words: Int, sessions: Int, todayWords: Int, todaySessions: Int) {
        self.words = words
        self.sessions = sessions
        self.todayWords = todayWords
        self.todaySessions = todaySessions
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        words = Self.flex(c, .words)
        sessions = Self.flex(c, .sessions)
        todayWords = Self.flex(c, .todayWords)
        todaySessions = Self.flex(c, .todaySessions)
    }

    private static func flex(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int {
        if let value = try? c.decode(Int.self, forKey: key) { return value }
        if let value = try? c.decode(Double.self, forKey: key) { return Int(value) }
        return 0
    }
}

struct Dictation: Identifiable, Codable, Equatable, Sendable {
    var id: UUID
    var text: String
    var words: Int
    var source: String
    var asrModel: String
    var llmModel: String
    var createdAt: Date
}

struct Correction: Codable, Equatable, Sendable {
    var heard: String
    var meant: String
}

/// A fix Koovu on the Mac picked up from the user editing a dictation.
struct LearnedFix: Codable, Equatable, Sendable {
    var heard: String
    var meant: String
    var at: Int?

    var key: String { "\(heard.lowercased())→\(meant.lowercased())" }
    var learnedAt: Date? { at.map { Date(timeIntervalSince1970: TimeInterval($0)) } }

    init(heard: String, meant: String, at: Int?) {
        self.heard = heard
        self.meant = meant
        self.at = at
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        heard = try c.decodeIfPresent(String.self, forKey: .heard) ?? ""
        meant = try c.decodeIfPresent(String.self, forKey: .meant) ?? ""
        if let value = try? c.decode(Int.self, forKey: .at) { at = value }
        else if let value = try? c.decode(Double.self, forKey: .at) { at = Int(value) }
    }
}

struct KoovuSettings: Codable, Equatable, Sendable {
    var hotkey: String = "left_ctrl"
    var mode: String = "toggle"
    var language: String = "en"
    var engine: String = "groq_batch"
    var localModel: String = "mlx-community/whisper-large-v3-turbo"
    var deepgramLanguage: String = "en"
    var outputStyle: String = "auto"
    var customVocabulary: [String] = []
    var corrections: [Correction] = []
    var cleanup: Bool = true
    var cleanupLevel: String = "light"
    var sounds: Bool = true
    var maxSeconds: Int = 300
    var llmModel: String = "llama-3.3-70b-versatile"
    var asrModel: String = "whisper-large-v3"
    var autoLearn: Bool = true
    var learned: [LearnedFix] = []
    var learnBlocked: [String] = []

    enum CodingKeys: String, CodingKey {
        case hotkey, mode, language, engine
        case localModel = "local_model"
        case deepgramLanguage = "deepgram_language"
        case outputStyle = "output_style"
        case customVocabulary = "custom_vocabulary"
        case corrections, cleanup
        case cleanupLevel = "cleanup_level"
        case sounds
        case maxSeconds = "max_seconds"
        case llmModel = "llm_model"
        case asrModel = "asr_model"
        case autoLearn = "auto_learn"
        case learned
        case learnBlocked = "learn_blocked"
    }

    init() {}

    init(object: [String: Any]) {
        let data = (try? JSONSerialization.data(withJSONObject: object)) ?? Data()
        self = (try? JSONDecoder().decode(KoovuSettings.self, from: data)) ?? KoovuSettings()
        if cleanupLevel != "light" && cleanupLevel != "medium" && cleanupLevel != "heavy" {
            cleanupLevel = "light"
        }
        maxSeconds = min(480, max(10, maxSeconds))
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        hotkey = try c.decodeIfPresent(String.self, forKey: .hotkey) ?? "left_ctrl"
        mode = try c.decodeIfPresent(String.self, forKey: .mode) ?? "toggle"
        language = try c.decodeIfPresent(String.self, forKey: .language) ?? "en"
        engine = try c.decodeIfPresent(String.self, forKey: .engine) ?? "groq_batch"
        localModel = try c.decodeIfPresent(String.self, forKey: .localModel) ?? "mlx-community/whisper-large-v3-turbo"
        deepgramLanguage = try c.decodeIfPresent(String.self, forKey: .deepgramLanguage) ?? "en"
        outputStyle = try c.decodeIfPresent(String.self, forKey: .outputStyle) ?? "auto"
        customVocabulary = try c.decodeIfPresent([String].self, forKey: .customVocabulary) ?? []
        corrections = try c.decodeIfPresent([Correction].self, forKey: .corrections) ?? []
        cleanup = try c.decodeIfPresent(Bool.self, forKey: .cleanup) ?? true
        cleanupLevel = try c.decodeIfPresent(String.self, forKey: .cleanupLevel) ?? "light"
        sounds = try c.decodeIfPresent(Bool.self, forKey: .sounds) ?? true
        maxSeconds = Self.flexInt(c, .maxSeconds) ?? 300
        llmModel = try c.decodeIfPresent(String.self, forKey: .llmModel) ?? "llama-3.3-70b-versatile"
        asrModel = try c.decodeIfPresent(String.self, forKey: .asrModel) ?? "whisper-large-v3"
        autoLearn = try c.decodeIfPresent(Bool.self, forKey: .autoLearn) ?? true
        learned = (try? c.decodeIfPresent([LearnedFix].self, forKey: .learned)) ?? []
        learnBlocked = (try? c.decodeIfPresent([String].self, forKey: .learnBlocked)) ?? []
    }

    /// Manual words plus the ones Koovu learned, same as the Mac.
    var allVocabulary: [String] {
        var words = customVocabulary
        for fix in learned where !fix.meant.isEmpty && !words.contains(fix.meant) {
            words.append(fix.meant)
        }
        return words
    }

    var allCorrections: [Correction] {
        (corrections + learned.map { Correction(heard: $0.heard, meant: $0.meant) })
            .filter { !$0.heard.isEmpty && !$0.meant.isEmpty }
    }

    /// Removing a learned fix also blocks it, so the Mac doesn't learn it again.
    mutating func forget(_ fix: LearnedFix) {
        learned.removeAll { $0.heard == fix.heard && $0.meant == fix.meant }
        learnBlocked.append(fix.key)
        if learnBlocked.count > 500 { learnBlocked.removeFirst(learnBlocked.count - 500) }
    }

    private static func flexInt(_ c: KeyedDecodingContainer<CodingKeys>, _ key: CodingKeys) -> Int? {
        if let value = try? c.decode(Int.self, forKey: key) { return value }
        if let value = try? c.decode(Double.self, forKey: key) { return Int(value) }
        return nil
    }

    func syncJSON() -> [String: Any] {
        let data = (try? JSONEncoder().encode(self)) ?? Data()
        return (try? JSONSerialization.jsonObject(with: data) as? [String: Any]) ?? [:]
    }

    var asrTitle: String {
        switch asrModel {
        case "whisper-large-v3-turbo": return "Whisper large v3 turbo"
        default: return "Whisper large v3"
        }
    }

    var llmTitle: String {
        llmModel.contains("llama-3.3") ? "Llama 3.3 70B" : llmModel
    }
}

/// JSON value that round-trips an arbitrary settings object.
enum AnyJSON: Codable, Sendable {
    case string(String), number(Double), bool(Bool), object([String: AnyJSON]), array([AnyJSON]), null

    init(from decoder: Decoder) throws {
        let c = try decoder.singleValueContainer()
        if c.decodeNil() { self = .null }
        else if let value = try? c.decode(Bool.self) { self = .bool(value) }
        else if let value = try? c.decode(Double.self) { self = .number(value) }
        else if let value = try? c.decode(String.self) { self = .string(value) }
        else if let value = try? c.decode([String: AnyJSON].self) { self = .object(value) }
        else if let value = try? c.decode([AnyJSON].self) { self = .array(value) }
        else { self = .null }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        switch self {
        case .string(let value): try c.encode(value)
        case .number(let value): try c.encode(value)
        case .bool(let value): try c.encode(value)
        case .object(let value): try c.encode(value)
        case .array(let value): try c.encode(value)
        case .null: try c.encodeNil()
        }
    }
}

extension JSONDecoder {
    static let koovu: JSONDecoder = {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let text = try decoder.singleValueContainer().decode(String.self)
            if let date = ISO8601DateFormatter.koovu.date(from: text) { return date }
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: text))
        }
        return decoder
    }()
}

extension ISO8601DateFormatter {
    static let koovu: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()
}
