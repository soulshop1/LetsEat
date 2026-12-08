import Foundation

enum RecipeGenerator {
    enum GeneratorError: LocalizedError {
        case missingKey
        case badURL
        case tooLarge
        case badResponse(String)

        var errorDescription: String? {
            switch self {
            case .missingKey:
                return "No API key is saved in Settings → Video import."
            case .badURL:
                return "The import service address in Settings isn’t a valid link."
            case .tooLarge:
                return "That video is larger than 25 MB, which is the transcription limit."
            case .badResponse(let message):
                return message
            }
        }
    }

    static func transcribe(fileURL: URL) async throws -> String {
        let key = try requireKey()
        guard let endpoint = ImportAPISettings.endpoint("/audio/transcriptions") else { throw GeneratorError.badURL }
        let fileData = try Data(contentsOf: fileURL)
        if fileData.count > 25_000_000 { throw GeneratorError.tooLarge }

        let boundary = "Boundary-\(UUID().uuidString)"
        let filename = fileURL.lastPathComponent.replacingOccurrences(of: "\"", with: "")
        let safeName = filename.isEmpty ? "video.mp4" : filename
        var body = Data()
        func append(_ string: String) { body.append(Data(string.utf8)) }
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"model\"\r\n\r\n")
        append("\(ImportAPISettings.transcriptionModel)\r\n")
        append("--\(boundary)\r\n")
        append("Content-Disposition: form-data; name=\"file\"; filename=\"\(safeName)\"\r\n")
        append("Content-Type: \(mimeType(for: fileURL))\r\n\r\n")
        body.append(fileData)
        append("\r\n--\(boundary)--\r\n")

        var request = URLRequest(url: endpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")
        request.httpBody = body

        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let text = object["text"] as? String else {
            throw GeneratorError.badResponse("The transcription service didn’t return text.")
        }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            throw GeneratorError.badResponse("The transcription came back empty.")
        }
        return trimmed
    }

    static func generate(sourceLabel: String, text: String) async throws -> GeneratedRecipeFields {
        let key = try requireKey()
        let clipped = text.count > 14_000 ? String(text.prefix(14_000)) : text
        let user = "Source: \(sourceLabel)\n\n\(clipped)"
        do {
            return try await chat(key: key, user: user, jsonMode: true)
        } catch let error as GeneratorError {
            if case .badResponse(let message) = error, !message.contains("API key") {
                return try await chat(key: key, user: user, jsonMode: false)
            }
            throw error
        }
    }

    // MARK: - Private

    private static func requireKey() throws -> String {
        let key = ImportAPISettings.apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty { throw GeneratorError.missingKey }
        return key
    }

    private static func chat(key: String, user: String, jsonMode: Bool) async throws -> GeneratedRecipeFields {
        guard let endpoint = ImportAPISettings.endpoint("/chat/completions") else { throw GeneratorError.badURL }
        var payload: [String: Any] = [
            "model": ImportAPISettings.recipeModel,
            "temperature": 0.2,
            "messages": [
                ["role": "system", "content": systemPrompt],
                ["role": "user", "content": user]
            ]
        ]
        if jsonMode {
            payload["response_format"] = ["type": "json_object"]
        }
        var request = URLRequest(url: endpoint, timeoutInterval: 60)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, response) = try await URLSession.shared.data(for: request)
        try throwIfNeeded(data: data, response: response)
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let choices = object["choices"] as? [[String: Any]],
              let message = choices.first?["message"] as? [String: Any],
              let content = message["content"] as? String,
              let fields = RecipeJSON.parse(content: content) else {
            throw GeneratorError.badResponse("The recipe service didn’t return a recipe.")
        }
        return fields
    }

    private static let systemPrompt = """
    You turn a video transcript, captions, or a social post into one cooking recipe.
    Return a single JSON object and nothing else, with these keys:
    title (string), description (string), servings (number or null), prepMinutes (number or null), cookMinutes (number or null), ingredients (array of strings, one ingredient each, keep quantities), steps (array of strings, one step each).
    Use only foods and steps the source supports. Do not invent ingredients or times.
    If the source is not a recipe, return empty ingredients and steps, and say what the source was in description.
    """

    private static func throwIfNeeded(data: Data, response: URLResponse) throws {
        guard let http = response as? HTTPURLResponse else {
            throw GeneratorError.badResponse("The import service didn’t answer.")
        }
        guard (200..<300).contains(http.statusCode) else {
            throw GeneratorError.badResponse(errorMessage(status: http.statusCode, data: data))
        }
    }

    private static func errorMessage(status: Int, data: Data) -> String {
        if status == 401 || status == 403 {
            return "The API key was rejected. Check the key and base URL in Settings → Video import."
        }
        if status == 429 {
            return "The import service is busy, or the account is out of credit. Try again later."
        }
        if status == 413 {
            return "The import service refused the file as too large."
        }
        if let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let error = object["error"] as? [String: Any],
           let message = error["message"] as? String,
           !message.isEmpty {
            return message
        }
        return "The import service returned status \(status)."
    }

    private static func mimeType(for url: URL) -> String {
        switch url.pathExtension.lowercased() {
        case "mp3", "mpga": return "audio/mpeg"
        case "m4a": return "audio/mp4"
        case "wav": return "audio/wav"
        case "webm": return "video/webm"
        case "mov": return "video/quicktime"
        case "mpeg", "mpg": return "video/mpeg"
        case "mp4", "m4v": return "video/mp4"
        default: return "application/octet-stream"
        }
    }
}
