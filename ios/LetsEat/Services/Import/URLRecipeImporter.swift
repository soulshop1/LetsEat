import Foundation

/// Fetches a page and extracts schema.org/Recipe JSON-LD when present.
/// YouTube, Instagram, TikTok, and other social links go through VideoRecipeImporter.
enum URLRecipeImporter {
    enum ImportError: LocalizedError {
        case invalidURL
        case privateHost
        case fetchFailed(String)

        var errorDescription: String? {
            switch self {
            case .invalidURL: return "That doesn’t look like a valid link."
            case .privateHost: return "Private-network links can’t be imported."
            case .fetchFailed(let message): return message
            }
        }
    }

    static func importDraft(
        from rawURL: String,
        progress: @escaping (String) -> Void = { _ in }
    ) async throws -> ImportDraft {
        guard let url = URL(string: rawURL.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https"
        else { throw ImportError.invalidURL }

        if ImportParsing.isPrivateHost(url.host ?? "") {
            throw ImportError.privateHost
        }

        let platform = SocialPlatform.detect(url: url)
        if platform != .other {
            return await VideoRecipeImporter.importPlatform(url, platform: platform, progress: progress)
        }
        return try await importWebPage(url, progress: progress)
    }

    private static func importWebPage(_ url: URL, progress: @escaping (String) -> Void) async throws -> ImportDraft {
        ImportProgress.report("Opening the link…", progress)
        let (data, _) = try await HTTPFetch.data(from: url, maxBytes: 3_000_000)
        let html = String(decoding: data, as: UTF8.self)
        if let extracted = extractJSONLDRecipe(from: html) {
            var draft = extracted.withSource(url: url)
            draft = await VideoRecipeImporter.attachThumbnail(draft, html: html)
            draft.needsExtraction = false
            return draft
        }

        var draft = ImportDraft.fromURL(url)
        if let title = ImportParsing.metaContent(in: html, keys: ["og:title"]) ?? ImportParsing.plainTitle(in: html) {
            draft.title = ImportParsing.cleanTitle(title)
        }
        draft.warning = "No recipe markup was found on this page. Fill in the fields, or import a video file if the recipe is spoken."
        draft = await VideoRecipeImporter.enrichWebPage(draft, html: html, progress: progress)
        draft.needsExtraction = false
        return draft
    }

    // MARK: - JSON-LD

    private static func extractJSONLDRecipe(from html: String) -> ImportDraft? {
        let pattern = #"<script[^>]*type=["']application/ld\+json["'][^>]*>(.*?)</script>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else {
            return nil
        }
        let range = NSRange(html.startIndex..<html.endIndex, in: html)
        let matches = regex.matches(in: html, options: [], range: range)

        for match in matches {
            guard let bodyRange = Range(match.range(at: 1), in: html) else { continue }
            let jsonText = String(html[bodyRange])
            guard let data = jsonText.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: data) else { continue }
            if let draft = draftFromJSONLD(obj) { return draft }
        }
        return nil
    }

    private static func draftFromJSONLD(_ obj: Any) -> ImportDraft? {
        if let dict = obj as? [String: Any] {
            if let type = dict["@type"] as? String, type.lowercased().contains("recipe") {
                return mapRecipeDict(dict)
            }
            if let types = dict["@type"] as? [String], types.contains(where: { $0.lowercased().contains("recipe") }) {
                return mapRecipeDict(dict)
            }
            if let graph = dict["@graph"] as? [Any] {
                for node in graph {
                    if let draft = draftFromJSONLD(node) { return draft }
                }
            }
        }
        if let array = obj as? [Any] {
            for node in array {
                if let draft = draftFromJSONLD(node) { return draft }
            }
        }
        return nil
    }

    private static func mapRecipeDict(_ dict: [String: Any]) -> ImportDraft {
        let ingredients: [String]
        if let list = dict["recipeIngredient"] as? [String] {
            ingredients = list
        } else {
            ingredients = []
        }

        let steps: [String]
        if let instructions = dict["recipeInstructions"] as? [String] {
            steps = instructions
        } else if let instructions = dict["recipeInstructions"] as? [[String: Any]] {
            steps = instructions.compactMap { $0["text"] as? String }
        } else if let text = dict["recipeInstructions"] as? String {
            steps = [text]
        } else {
            steps = []
        }

        let yield = dict["recipeYield"]
        let servings: Double?
        if let number = yield as? Double {
            servings = number
        } else if let number = yield as? Int {
            servings = Double(number)
        } else if let text = yield as? String {
            servings = Double(text.split(separator: " ").first.flatMap { Double($0) } ?? 0)
        } else {
            servings = nil
        }

        return ImportDraft(
            title: dict["name"] as? String ?? "Imported recipe",
            recipeDescription: dict["description"] as? String ?? "",
            servings: servings == 0 ? nil : servings,
            prepMinutes: durationMinutes(dict["prepTime"]),
            cookMinutes: durationMinutes(dict["cookTime"]),
            ingredientsText: ingredients.joined(separator: "\n"),
            stepsText: steps.joined(separator: "\n\n"),
            sourceName: (dict["author"] as? [String: Any])?["name"] as? String
                ?? (dict["author"] as? String)
                ?? ""
        )
    }

    private static func durationMinutes(_ value: Any?) -> Int? {
        guard let text = value as? String else { return nil }
        // ISO-8601 duration like PT15M / PT1H30M
        var total = 0
        let pattern = #"PT(?:(\d+)H)?(?:(\d+)M)?"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text))
        else { return nil }
        if let h = Range(match.range(at: 1), in: text), let hours = Int(text[h]) { total += hours * 60 }
        if let m = Range(match.range(at: 2), in: text), let mins = Int(text[m]) { total += mins }
        return total == 0 ? nil : total
    }

}

private extension ImportDraft {
    func withSource(url: URL) -> ImportDraft {
        var copy = self
        copy.sourceURL = url.absoluteString
        if copy.sourceName.isEmpty { copy.sourceName = url.host ?? "" }
        return copy
    }
}
