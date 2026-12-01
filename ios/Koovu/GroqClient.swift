import Foundation

enum GroqClient {
    private static let asrURL = URL(string: "https://api.groq.com/openai/v1/audio/transcriptions")!
    private static let chatURL = URL(string: "https://api.groq.com/openai/v1/chat/completions")!

    static func transcribe(wav: Data, settings: KoovuSettings, apiKey: String) async throws -> String {
        guard !apiKey.isEmpty else { throw GroqError.message("Add your Groq key in Settings.") }
        let boundary = "Koovu-\(UUID().uuidString)"
        var request = URLRequest(url: asrURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = multipart(boundary: boundary, settings: settings, wav: wav)
        request.timeoutInterval = 180
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        return ((json?["text"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func cleanup(raw: String, settings: KoovuSettings, apiKey: String) async throws -> String {
        guard settings.cleanup, !raw.isEmpty else { return raw }
        var request = URLRequest(url: chatURL)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.timeoutInterval = 90
        let temperature = settings.cleanupLevel == "light" ? 0.1 : 0.2
        let body: [String: Any] = [
            "model": settings.llmModel,
            "temperature": temperature,
            "messages": [
                ["role": "system", "content": systemPrompt(settings.cleanupLevel, romanizedTamil: settings.outputStyle == "tanglish")],
                ["role": "user", "content": userPrompt(raw: raw, settings: settings)],
            ],
        ]
        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let choices = json?["choices"] as? [[String: Any]]
        let message = choices?.first?["message"] as? [String: Any]
        let text = (message?["content"] as? String) ?? raw
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func multipart(boundary: String, settings: KoovuSettings, wav: Data) -> Data {
        var body = Data()
        func field(_ name: String, _ value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        field("model", settings.asrModel)
        field("temperature", "0")
        field("response_format", "json")
        let prompt = asrPrompt(settings)
        if !prompt.isEmpty { field("prompt", prompt) }
        if settings.outputStyle != "tanglish" {
            field("language", settings.language)
        }
        body.append("--\(boundary)\r\n".data(using: .utf8)!)
        body.append("Content-Disposition: form-data; name=\"file\"; filename=\"audio.wav\"\r\n".data(using: .utf8)!)
        body.append("Content-Type: audio/wav\r\n\r\n".data(using: .utf8)!)
        body.append(wav)
        body.append("\r\n--\(boundary)--\r\n".data(using: .utf8)!)
        return body
    }

    private static func asrPrompt(_ settings: KoovuSettings) -> String {
        let vocab = settings.allVocabulary.joined(separator: ", ")
        var base = ""
        if settings.outputStyle == "tanglish" {
            base = "Speaker mixes English and Tamil. Write Tamil words in romanized English letters (Tanglish), e.g. 'naan poi varen', never Tamil script."
        }
        if !vocab.isEmpty { base += (base.isEmpty ? "" : " ") + "Vocabulary that may appear: \(vocab)." }
        return base
    }

    private static func userPrompt(raw: String, settings: KoovuSettings) -> String {
        let vocab = settings.allVocabulary.joined(separator: ", ")
        var text = "Active app: iPhone keyboard\n"
        if !vocab.isEmpty { text += "Known vocabulary: \(vocab)\n" }
        let corrections = settings.allCorrections
        if !corrections.isEmpty {
            let pairs = corrections.prefix(50).map { "\"\($0.heard)\" means \"\($0.meant)\"" }.joined(separator: "; ")
            text += "Known mis-hearings for this speaker (apply if seen): \(pairs)\n"
        }
        text += "Raw transcript:\n\(raw)"
        return text
    }

    private static func systemPrompt(_ level: String, romanizedTamil: Bool) -> String {
        let language = romanizedTamil
            ? "The speaker mixes English and Tamil. Keep Tamil words romanized, never Tamil script, and never translate them."
            : "The speaker may use any language or mix languages. Keep their language and never translate."
        switch level {
        case "medium":
            return """
            You clean up raw voice-dictation transcripts. \(language) Rules:

            1. Remove filler words (um, uh, you know) unless they carry meaning.
            2. Resolve mid-sentence self-corrections: keep only the final intent.
            3. Fix punctuation, capitalization, and light grammar, but keep the speaker's own voice and dialect.
            4. Obey spoken meta-commands: "new paragraph", "bullet list", etc.
            5. Chat apps: keep casual. Emails: light structure only if clearly an email.
            6. Output ONLY the cleaned text. No explanations.
            """
        case "heavy":
            return """
            You heavily clean up raw voice-dictation transcripts. \(language) Rules:

            1. Remove filler words (um, uh, you know, like, actually, basically) unless meaningful.
            2. Resolve mid-sentence self-corrections: keep only the final intent.
            3. Fix punctuation, capitalization, paragraph breaks. Polish grammar while keeping meaning.
            4. Obey spoken meta-commands: "new paragraph", "write this as an email", "make it a bullet list".
            5. If clearly an email, format as one: greeting, body, sign-off.
            6. Messages stay casual and compact.
            7. Output ONLY the cleaned text. No explanations.
            """
        default:
            return """
            You lightly polish raw voice-dictation. \(language) Your job is minimal:

            1. Add basic punctuation and capitalization only where clearly needed.
            2. Remove obvious filler sounds (um, uh, ah), but keep meaningful words like "like" or "actually".
            3. Fix only clear speech-to-text typos, using the vocabulary/corrections provided.
            4. Resolve obvious self-corrections (e.g. "Tuesday, no Wednesday" means Wednesday).
            5. DO NOT rewrite sentences, change word choice, formalize tone, or "fix" regional phrasing. Preserve the speaker's natural voice and cadence.
            6. Output ONLY the lightly polished text. No explanations.
            """
        }
    }

    private static func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse, http.statusCode >= 400 else { return }
        var detail = ""
        if let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            if let error = json["error"] as? [String: Any] { detail = error["message"] as? String ?? "" }
            else if let error = json["error"] as? String { detail = error }
        }
        if detail.isEmpty { detail = String(data: data, encoding: .utf8) ?? "request failed" }
        if detail.contains("gsk_") { detail = "request rejected" }
        throw GroqError.message("Groq \(http.statusCode): \(detail.prefix(160))")
    }

    enum GroqError: LocalizedError {
        case message(String)
        var errorDescription: String? {
            switch self { case .message(let text): return text }
        }
    }
}
