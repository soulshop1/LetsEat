import Foundation

/// Where a shared link came from. Used to decide what the phone can actually read.
enum SocialPlatform: String {
    case youtube, instagram, tiktok, facebook, x, threads, vimeo, pinterest, other

    var displayName: String {
        switch self {
        case .youtube: return "YouTube"
        case .instagram: return "Instagram"
        case .tiktok: return "TikTok"
        case .facebook: return "Facebook"
        case .x: return "X"
        case .threads: return "Threads"
        case .vimeo: return "Vimeo"
        case .pinterest: return "Pinterest"
        case .other: return "the page"
        }
    }

    static func detect(url: URL) -> SocialPlatform {
        let host = (url.host ?? "").lowercased()
        if host == "youtu.be" || host.hasSuffix(".youtu.be") || host.contains("youtube.com") || host.contains("youtube-nocookie.com") {
            return .youtube
        }
        if host.contains("instagram.com") { return .instagram }
        if host.contains("tiktok.com") { return .tiktok }
        if host.contains("facebook.com") || host == "fb.watch" || host.hasSuffix(".fb.watch") { return .facebook }
        if host == "x.com" || host.hasSuffix(".x.com") || host.contains("twitter.com") { return .x }
        if host.contains("threads.net") { return .threads }
        if host.contains("vimeo.com") { return .vimeo }
        if host.contains("pinterest.com") || host == "pin.it" || host.hasSuffix(".pin.it") { return .pinterest }
        return .other
    }
}

enum ImportParsing {
    static func isPrivateHost(_ host: String) -> Bool {
        let h = host.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "[]"))
        if h.isEmpty || h == "localhost" || h.hasSuffix(".local") || h.hasSuffix(".internal") { return true }
        if h.hasPrefix("127.") || h.hasPrefix("10.") || h.hasPrefix("192.168.") || h.hasPrefix("169.254.") || h == "0.0.0.0" || h == "::1" {
            return true
        }
        if h.hasPrefix("172.") {
            let parts = h.split(separator: ".")
            if parts.count >= 2, let second = Int(parts[1]), (16...31).contains(second) {
                return true
            }
        }
        return false
    }

    static func youtubeVideoID(from url: URL) -> String? {
        let host = (url.host ?? "").lowercased()
        let parts = url.path.split(separator: "/").map(String.init)
        if host == "youtu.be" || host.hasSuffix(".youtu.be") {
            return parts.first.flatMap(cleanVideoID)
        }
        if host.contains("youtube.com") || host.contains("youtube-nocookie.com") {
            if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
               let value = items.first(where: { $0.name == "v" })?.value,
               let id = cleanVideoID(value) {
                return id
            }
            let markers = ["shorts", "embed", "live", "v"]
            if let index = parts.firstIndex(where: { markers.contains($0.lowercased()) }), index + 1 < parts.count {
                return cleanVideoID(parts[index + 1])
            }
        }
        return nil
    }

    static func instagramEmbedURL(from url: URL) -> URL? {
        let parts = url.path.split(separator: "/").map(String.init)
        let kinds = ["reel", "reels", "p", "tv"]
        guard let index = parts.firstIndex(where: { kinds.contains($0.lowercased()) }),
              index + 1 < parts.count else { return nil }
        let rawKind = parts[index].lowercased()
        let kind = rawKind == "reels" ? "reel" : rawKind
        let code = parts[index + 1]
        guard !code.isEmpty, !code.contains(".") else { return nil }
        return URL(string: "https://www.instagram.com/\(kind)/\(code)/embed/captioned/")
    }

    static func cleanTitle(_ raw: String) -> String {
        var title = decodeEntities(raw).trimmingCharacters(in: .whitespacesAndNewlines)
        let suffixes = [" • Instagram", " - Instagram", " | TikTok", " - YouTube", " on TikTok"]
        for suffix in suffixes where title.hasSuffix(suffix) {
            title = String(title.dropLast(suffix.count)).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if title.count > 90 {
            title = String(title.prefix(90)).trimmingCharacters(in: .whitespacesAndNewlines) + "…"
        }
        return title.isEmpty ? "Imported recipe" : title
    }

    static func looksLikeLoginWall(_ html: String, finalURL: URL?) -> Bool {
        let path = finalURL?.path.lowercased() ?? ""
        let host = finalURL?.host?.lowercased() ?? ""
        if path.contains("accounts/login") || path.contains("/login") && (host.contains("instagram") || host.contains("facebook")) {
            return true
        }
        let title = (plainTitle(in: html) ?? "").lowercased()
        if title.contains("login") && (title.contains("instagram") || title.contains("facebook") || title.contains("log in")) {
            return true
        }
        return false
    }

    static func usablePageText(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        let junk = ["log in to instagram", "log into instagram", "sign up", "watch more videos on", "create an account"]
        if junk.contains(where: { lower.contains($0) }) && trimmed.count < 220 { return "" }
        return trimmed
    }

    // MARK: Captions

    static func preferredCaptionURL(in html: String) -> String? {
        let urls = captionBaseURLs(in: html)
        guard !urls.isEmpty else { return nil }
        for url in urls {
            let needle = url.replacingOccurrences(of: "&", with: "\\u0026")
            let window: String
            if let range = html.range(of: url) {
                window = context(around: range, in: html)
            } else if let range = html.range(of: needle) {
                window = context(around: range, in: html)
            } else {
                window = ""
            }
            let lower = window.lowercased()
            if lower.contains("languagecode\":\"en") || lower.contains("languagecode\\\":\\\"en") || lower.contains("lang=en") {
                return url
            }
        }
        return urls.first
    }

    static func captionBaseURLs(in html: String) -> [String] {
        let patterns = [
            #"baseUrl":"(.*?)"#,
            #"baseUrl\\":\\"(.*?)\\""#
        ]
        var found: [String] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern) else { continue }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            for match in regex.matches(in: html, options: [], range: range) {
                guard let slice = Range(match.range(at: 1), in: html) else { continue }
                let value = unescape(String(html[slice]))
                if value.contains("timedtext") || value.contains("caption") {
                    found.append(value)
                }
            }
        }
        var seen = Set<String>()
        return found.filter { seen.insert($0).inserted }
    }

    struct TimedTextTrack {
        var language: String
        var kind: String?
    }

    static func timedTextTracks(in xml: String) -> [TimedTextTrack] {
        let pattern = #"<track\b([^>/]*)/?>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { return [] }
        let range = NSRange(xml.startIndex..<xml.endIndex, in: xml)
        return regex.matches(in: xml, options: [], range: range).compactMap { match in
            guard let slice = Range(match.range(at: 1), in: xml) else { return nil }
            let attrs = String(xml[slice])
            guard let lang = htmlAttribute("lang_code", in: attrs) ?? htmlAttribute("lang", in: attrs) else { return nil }
            return TimedTextTrack(language: lang, kind: htmlAttribute("kind", in: attrs))
        }
    }

    static func preferredTrack(_ tracks: [TimedTextTrack]) -> TimedTextTrack? {
        if let english = tracks.first(where: { $0.language.lowercased().hasPrefix("en") }) {
            return english
        }
        return tracks.first
    }

    static func transcript(fromCaptionBody body: String) -> String? {
        let trimmed = body.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if trimmed.first == "{" {
            return transcript(fromJSON3: trimmed)
        }
        if trimmed.contains("<text") {
            return transcript(fromXML: trimmed)
        }
        let plain = stripHTML(trimmed)
        return plain.isEmpty ? nil : plain
    }

    static func transcript(fromXML xml: String) -> String? {
        let pattern = #"<text[^>]*>(.*?)</text>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators, .caseInsensitive]) else {
            return nil
        }
        let range = NSRange(xml.startIndex..<xml.endIndex, in: xml)
        var lines: [String] = []
        for match in regex.matches(in: xml, options: [], range: range) {
            guard let slice = Range(match.range(at: 1), in: xml) else { continue }
            let line = decodeEntities(String(xml[slice]))
                .replacingOccurrences(of: "\n", with: " ")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !line.isEmpty { lines.append(line) }
        }
        let text = lines.joined(separator: " ")
        return text.isEmpty ? nil : text
    }

    static func transcript(fromJSON3 json: String) -> String? {
        guard let data = json.data(using: .utf8),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let events = object["events"] as? [[String: Any]] else { return nil }
        var pieces: [String] = []
        for event in events {
            guard let segs = event["segs"] as? [[String: Any]] else { continue }
            for seg in segs {
                if let utf = seg["utf8"] as? String {
                    pieces.append(utf)
                }
            }
        }
        let text = pieces.joined()
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "  ", with: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return text.isEmpty ? nil : text
    }

    static func jsonStringField(_ name: String, in text: String) -> String? {
        if let direct = readJSONString(after: "\"\(name)\":\"", in: text) {
            let value = direct.trimmingCharacters(in: .whitespacesAndNewlines)
            return value.isEmpty ? nil : value
        }
        return nil
    }

    // MARK: HTML

    static func metaContent(in html: String, keys: [String]) -> String? {
        for key in keys {
            let escaped = NSRegularExpression.escapedPattern(for: key)
            let patterns = [
                #"(?:property|name|itemprop)\s*=\s*["']\#(escaped)["'][^>]*content\s*=\s*["']([^"']*)["']"#,
                #"content\s*=\s*["']([^"']*)["'][^>]*(?:property|name|itemprop)\s*=\s*["']\#(escaped)["']"#
            ]
            for pattern in patterns {
                guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
                      let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
                      let slice = Range(match.range(at: 1), in: html) else { continue }
                let value = decodeEntities(unescape(String(html[slice]))).trimmingCharacters(in: .whitespacesAndNewlines)
                if !value.isEmpty { return value }
            }
        }
        return nil
    }

    static func plainTitle(in html: String) -> String? {
        let pattern = #"(?is)<title[^>]*>(.*?)</title>"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..<html.endIndex, in: html)),
              let slice = Range(match.range(at: 1), in: html) else { return nil }
        let title = decodeEntities(String(html[slice])).trimmingCharacters(in: .whitespacesAndNewlines)
        return title.isEmpty ? nil : title
    }

    static func mediaCandidates(in html: String) -> [URL] {
        let patterns = [
            #"https?:\\/\\/[^"'\\\s>]+\.mp4[^"'\\\s<]*"#,
            #"https?://[^"'\\\s>]+\.(?:mp4|m4a|mp3|webm|mov|m4v)[^"'\\\s<]*"#
        ]
        var urls: [URL] = []
        for pattern in patterns {
            guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive) else { continue }
            let range = NSRange(html.startIndex..<html.endIndex, in: html)
            for match in regex.matches(in: html, options: [], range: range) {
                guard let slice = Range(match.range, in: html) else { continue }
                let raw = unescape(String(html[slice]))
                guard let url = URL(string: raw), let host = url.host else { continue }
                if isPrivateHost(host) || isUndownloadableMediaHost(host) { continue }
                if looksLikeMediaFile(url) || raw.lowercased().contains(".mp4") {
                    urls.append(url)
                }
            }
            if urls.count >= 3 { break }
        }
        var seen = Set<String>()
        return urls.filter { seen.insert($0.absoluteString).inserted }
    }

    static func looksLikeMediaFile(_ url: URL) -> Bool {
        let ext = url.pathExtension.lowercased()
        return ["mp4", "m4a", "mp3", "mpeg", "mpga", "wav", "webm", "mov", "m4v"].contains(ext)
    }

    /// YouTube does not hand the phone a video file. Ignore stream hosts even if they appear in page HTML.
    static func isUndownloadableMediaHost(_ host: String) -> Bool {
        let h = host.lowercased()
        return h.contains("googlevideo.com")
            || h.contains("youtube.com")
            || h.contains("youtu.be")
            || h.contains("youtube-nocookie.com")
    }

    static func stripHTML(_ html: String) -> String {
        let withoutScripts = html.replacingOccurrences(
            of: #"(?is)<script[^>]*>.*?</script>"#,
            with: " ",
            options: .regularExpression
        )
        let withoutStyle = withoutScripts.replacingOccurrences(
            of: #"(?is)<style[^>]*>.*?</style>"#,
            with: " ",
            options: .regularExpression
        )
        let withoutTags = withoutStyle.replacingOccurrences(
            of: #"<[^>]+>"#,
            with: " ",
            options: .regularExpression
        )
        return decodeEntities(withoutTags)
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func unescape(_ string: String) -> String {
        var text = string
        let pairs = [
            ("\\u0026", "&"),
            ("\\u003d", "="),
            ("\\u003c", "<"),
            ("\\u003e", ">"),
            ("\\/", "/"),
            ("\\\"", "\"")
        ]
        for (from, to) in pairs {
            text = text.replacingOccurrences(of: from, with: to)
        }
        return text
    }

    static func decodeEntities(_ string: String) -> String {
        var text = string
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .replacingOccurrences(of: "&apos;", with: "'")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&nbsp;", with: " ")
        text = replaceNumericEntities(in: text, pattern: #"&#(\d+);"#, radix: 10)
        text = replaceNumericEntities(in: text, pattern: #"&#x([0-9a-fA-F]+);"#, radix: 16)
        return text
    }

    // MARK: - Private

    private static func cleanVideoID(_ raw: String) -> String? {
        let id = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard (6...32).contains(id.count) else { return nil }
        let allowed = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_-")
        guard id.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        return id
    }

    private static func context(around range: Range<String.Index>, in html: String) -> String {
        let start = html.index(range.lowerBound, offsetBy: -180, limitedBy: html.startIndex) ?? html.startIndex
        return String(html[start..<range.upperBound])
    }

    private static func htmlAttribute(_ name: String, in attrs: String) -> String? {
        let pattern = #"\#(name)\s*=\s*["']([^"']*)["']"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: attrs, range: NSRange(attrs.startIndex..<attrs.endIndex, in: attrs)),
              let slice = Range(match.range(at: 1), in: attrs) else { return nil }
        let value = String(attrs[slice])
        return value.isEmpty ? nil : value
    }

    private static func readJSONString(after token: String, in text: String) -> String? {
        guard let start = text.range(of: token) else { return nil }
        var index = start.upperBound
        var output = ""
        while index < text.endIndex {
            let character = text[index]
            if character == "\\" {
                let next = text.index(after: index)
                guard next < text.endIndex else { break }
                let escaped = text[next]
                switch escaped {
                case "n": output.append("\n")
                case "\"": output.append("\"")
                case "\\": output.append("\\")
                case "/": output.append("/")
                case "u":
                    let hexStart = text.index(after: next)
                    guard let hexEnd = text.index(hexStart, offsetBy: 4, limitedBy: text.endIndex),
                          let value = Int(text[hexStart..<hexEnd], radix: 16),
                          let scalar = UnicodeScalar(value) else {
                        output.append(escaped)
                        index = text.index(after: next)
                        continue
                    }
                    output.append(Character(scalar))
                    index = hexEnd
                    if output.count > 8000 { return output }
                    continue
                default:
                    output.append(escaped)
                }
                index = text.index(after: next)
            } else if character == "\"" {
                break
            } else {
                output.append(character)
                index = text.index(after: index)
            }
            if output.count > 8000 { break }
        }
        return output
    }

    private static func replaceNumericEntities(in text: String, pattern: String, radix: Int) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return text }
        var result = text
        let matches = regex.matches(in: result, range: NSRange(result.startIndex..<result.endIndex, in: result)).reversed()
        for match in matches {
            guard let whole = Range(match.range(at: 0), in: result),
                  let numberRange = Range(match.range(at: 1), in: result),
                  let value = Int(result[numberRange], radix: radix),
                  let scalar = UnicodeScalar(value) else { continue }
            result.replaceSubrange(whole, with: String(Character(scalar)))
        }
        return result
    }
}

struct LocalRecipeSplit {
    var title: String?
    var ingredients: [String]
    var steps: [String]
    var usedSections: Bool
}

enum LocalRecipeExtractor {
    /// Splits text only when it has an ingredients heading and a directions heading.
    /// Otherwise the caller keeps the raw text and does not pretend a recipe was generated.
    static func split(_ text: String) -> LocalRecipeSplit {
        let rawLines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        let lines = rawLines.map(cleanLine).filter { !$0.isEmpty }
        var mode: String?
        var title: String?
        var ingredients: [String] = []
        var steps: [String] = []
        var sawHeader = false

        for line in lines {
            if let kind = headerKind(line) {
                mode = kind
                sawHeader = true
                continue
            }
            if !sawHeader && title == nil && line.count < 80 && !line.contains(",") {
                title = line
                continue
            }
            switch mode {
            case "ingredients":
                ingredients.append(line)
            case "steps":
                steps.append(stripStepNumber(line))
            default:
                break
            }
        }

        let used = sawHeader && (!ingredients.isEmpty || !steps.isEmpty)
        return LocalRecipeSplit(title: title, ingredients: ingredients, steps: steps, usedSections: used)
    }

    private static func headerKind(_ line: String) -> String? {
        var token = line.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)
        token = token.trimmingCharacters(in: CharacterSet(charactersIn: "#*:.- "))
        let ingredients = ["ingredients", "ingredient", "what you need", "you will need", "you'll need", "youll need"]
        let steps = ["directions", "direction", "instructions", "instruction", "method", "steps", "preparation", "how to make"]
        if ingredients.contains(token) { return "ingredients" }
        if steps.contains(token) { return "steps" }
        return nil
    }

    private static func cleanLine(_ line: String) -> String {
        var text = line.trimmingCharacters(in: .whitespacesAndNewlines)
        if let regex = try? NSRegularExpression(pattern: #"^\d{1,2}:\d{2}(?::\d{2})?\s*"#),
           let match = regex.firstMatch(in: text, range: NSRange(text.startIndex..<text.endIndex, in: text)),
           let slice = Range(match.range, in: text) {
            text = String(text[slice.upperBound...])
        }
        if text.hasPrefix("- ") || text.hasPrefix("• ") || text.hasPrefix("* ") {
            text = String(text.dropFirst(2))
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func stripStepNumber(_ line: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: #"^\d+[\).\]]\s+"#),
              let match = regex.firstMatch(in: line, range: NSRange(line.startIndex..<line.endIndex, in: line)),
              let slice = Range(match.range, in: line) else { return line }
        return String(line[slice.upperBound...]).trimmingCharacters(in: .whitespaces)
    }
}

struct GeneratedRecipeFields {
    var title: String
    var recipeDescription: String
    var servings: Double?
    var prepMinutes: Int?
    var cookMinutes: Int?
    var ingredients: [String]
    var steps: [String]

    var foundRecipe: Bool { !ingredients.isEmpty || !steps.isEmpty }
}

enum RecipeJSON {
    static func parse(content: String) -> GeneratedRecipeFields? {
        guard let start = content.firstIndex(of: "{"), let end = content.lastIndex(of: "}") else { return nil }
        let slice = String(content[start...end])
        guard let data = slice.data(using: .utf8) else { return nil }
        return parse(data: data)
    }

    static func parse(data: Data) -> GeneratedRecipeFields? {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        let ingredients = stringList(object["ingredients"])
        let steps = stringList(object["steps"])
        return GeneratedRecipeFields(
            title: (object["title"] as? String) ?? "",
            recipeDescription: (object["description"] as? String) ?? "",
            servings: doubleValue(object["servings"]),
            prepMinutes: intValue(object["prepMinutes"]),
            cookMinutes: intValue(object["cookMinutes"]),
            ingredients: ingredients,
            steps: steps
        )
    }

    private static func stringList(_ value: Any?) -> [String] {
        if let list = value as? [String] {
            return list.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        if let list = value as? [Any] {
            return list.compactMap { $0 as? String }.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        }
        return []
    }

    private static func doubleValue(_ value: Any?) -> Double? {
        if let number = value as? Double { return number == 0 ? nil : number }
        if let number = value as? Int { return number == 0 ? nil : Double(number) }
        if let text = value as? String {
            let number = Double(text.split(separator: " ").first.map(String.init) ?? "")
            return number == 0 ? nil : number
        }
        return nil
    }

    private static func intValue(_ value: Any?) -> Int? {
        if let number = value as? Int { return number == 0 ? nil : number }
        if let number = value as? Double { return number == 0 ? nil : Int(number) }
        if let text = value as? String, let number = Int(text), number != 0 { return number }
        return nil
    }
}

enum ShareCopy {
    static func invitation(appStoreURL: String?) -> String {
        var lines = [
            "Download LetsEat",
            "LetsEat is a recipe box for your phone. This was shared from LetsEat.",
            "The app is not on the App Store yet, so there is no download link in this message."
        ]
        if let appStoreURL, let url = URL(string: appStoreURL), url.scheme == "https" {
            lines[2] = "Download LetsEat: \(appStoreURL)"
        } else {
            lines.append("If you already have LetsEat, open the attached .letseat file to save it in the app.")
        }
        return lines.joined(separator: "\n")
    }

    static func recipeMessage(
        title: String,
        recipeDescription: String,
        servings: Double?,
        servingsUnit: String,
        prepMinutes: Int?,
        cookMinutes: Int?,
        ingredients: [String],
        steps: [String],
        sourceName: String,
        appStoreURL: String?
    ) -> String {
        recipeBody(
            title: title,
            recipeDescription: recipeDescription,
            servings: servings,
            servingsUnit: servingsUnit,
            prepMinutes: prepMinutes,
            cookMinutes: cookMinutes,
            ingredients: ingredients,
            steps: steps,
            sourceName: sourceName
        ) + "\n—\n" + invitation(appStoreURL: appStoreURL)
    }

    static func recipeBody(
        title: String,
        recipeDescription: String,
        servings: Double?,
        servingsUnit: String,
        prepMinutes: Int?,
        cookMinutes: Int?,
        ingredients: [String],
        steps: [String],
        sourceName: String
    ) -> String {
        var lines: [String] = [title.isEmpty ? "Recipe" : title, ""]
        if !recipeDescription.isEmpty {
            lines.append(recipeDescription)
            lines.append("")
        }
        var facts: [String] = []
        if let prepMinutes { facts.append("Prep: \(prepMinutes) min") }
        if let cookMinutes { facts.append("Cook: \(cookMinutes) min") }
        if let servings {
            let unit = servingsUnit.isEmpty ? "servings" : servingsUnit
            facts.append("Servings: \(format(servings)) \(unit)")
        }
        if !facts.isEmpty {
            lines.append(facts.joined(separator: " · "))
            lines.append("")
        }
        if !ingredients.isEmpty {
            lines.append("Ingredients")
            lines.append(contentsOf: ingredients.map { "• \($0)" })
            lines.append("")
        }
        if !steps.isEmpty {
            lines.append("Directions")
            for (index, step) in steps.enumerated() {
                lines.append("\(index + 1). \(step)")
            }
            lines.append("")
        }
        if !sourceName.isEmpty {
            lines.append("Source: \(sourceName)")
            lines.append("")
        }
        return lines.joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func folderMessage(name: String, recipeBodies: [String], appStoreURL: String?) -> String {
        """
        \(name)
        A folder shared from LetsEat.

        \(recipeBodies.joined(separator: "\n\n———\n\n"))

        —
        \(invitation(appStoreURL: appStoreURL))
        """
    }

    private static func format(_ value: Double) -> String {
        abs(value - value.rounded()) < 0.001 ? String(Int(value.rounded())) : String(format: "%g", value)
    }
}
