import Foundation

enum ImportProgress {
    static func report(_ message: String, _ progress: @escaping (String) -> Void) {
        DispatchQueue.main.async {
            progress(message)
        }
    }
}

/// Holds import status so a SwiftUI view can show it without capturing `self` in the importer callback.
final class ImportHUD: ObservableObject {
    @Published var message = "Opening the link…"
    @Published var isVisible = false

    func update(_ message: String) {
        let apply = { self.message = message }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func show(_ message: String = "Opening the link…") {
        let apply = {
            self.message = message
            self.isVisible = true
        }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }

    func hide() {
        let apply = { self.isVisible = false }
        if Thread.isMainThread {
            apply()
        } else {
            DispatchQueue.main.async(execute: apply)
        }
    }
}

enum HTTPFetch {
    static let browserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15"

    static func data(
        from url: URL,
        maxBytes: Int,
        timeout: TimeInterval = 30,
        headers: [String: String] = [:]
    ) async throws -> (Data, HTTPURLResponse) {
        try checkPublic(url)
        var request = URLRequest(url: url, timeoutInterval: timeout)
        request.setValue(browserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("en-US,en;q=0.9", forHTTPHeaderField: "Accept-Language")
        for (field, value) in headers {
            request.setValue(value, forHTTPHeaderField: field)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else {
            throw URLRecipeImporter.ImportError.fetchFailed("The site didn’t return a usable response.")
        }
        if let final = http.url { try checkPublic(final) }
        guard (200..<300).contains(http.statusCode) else {
            throw URLRecipeImporter.ImportError.fetchFailed("The site returned status \(http.statusCode).")
        }
        guard data.count <= maxBytes else {
            throw URLRecipeImporter.ImportError.fetchFailed("That page is too large to import on the phone.")
        }
        return (data, http)
    }

    static func downloadFile(from url: URL, maxBytes: Int) async throws -> URL {
        try checkPublic(url)
        if ImportParsing.isUndownloadableMediaHost(url.host ?? "") {
            throw URLRecipeImporter.ImportError.fetchFailed("That site doesn’t give the phone a video file to transcribe.")
        }
        var request = URLRequest(url: url, timeoutInterval: 90)
        request.setValue(browserAgent, forHTTPHeaderField: "User-Agent")
        let (temp, response) = try await URLSession.shared.download(for: request)
        guard let http = response as? HTTPURLResponse else {
            try? FileManager.default.removeItem(at: temp)
            throw URLRecipeImporter.ImportError.fetchFailed("The video didn’t download.")
        }
        if let final = http.url {
            try checkPublic(final)
            if ImportParsing.isUndownloadableMediaHost(final.host ?? "") {
                try? FileManager.default.removeItem(at: temp)
                throw URLRecipeImporter.ImportError.fetchFailed("That site doesn’t give the phone a video file to transcribe.")
            }
        }
        guard (200..<300).contains(http.statusCode) else {
            try? FileManager.default.removeItem(at: temp)
            throw URLRecipeImporter.ImportError.fetchFailed("The video returned status \(http.statusCode).")
        }
        let size = fileSize(temp)
        if size == 0 || size > maxBytes {
            try? FileManager.default.removeItem(at: temp)
            throw URLRecipeImporter.ImportError.fetchFailed(
                size == 0
                    ? "The video file was empty."
                    : "That video is larger than 25 MB, which is the transcription limit. Trim it, or paste the recipe text."
            )
        }
        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        let dest = FileManager.default.temporaryDirectory.appendingPathComponent("\(UUID().uuidString).\(ext)")
        try? FileManager.default.removeItem(at: dest)
        try FileManager.default.moveItem(at: temp, to: dest)
        return dest
    }

    static func fileSize(_ url: URL) -> Int {
        let attributes = try? FileManager.default.attributesOfItem(atPath: url.path)
        if let number = attributes?[.size] as? NSNumber { return number.intValue }
        if let size = attributes?[.size] as? Int { return size }
        return 0
    }

    private static func checkPublic(_ url: URL) throws {
        guard let scheme = url.scheme?.lowercased(), scheme == "http" || scheme == "https" else {
            throw URLRecipeImporter.ImportError.invalidURL
        }
        if ImportParsing.isPrivateHost(url.host ?? "") {
            throw URLRecipeImporter.ImportError.privateHost
        }
    }
}

enum PendingImportResolver {
    static func resolve(_ draft: ImportDraft, progress: @escaping (String) -> Void) async -> ImportDraft {
        if let name = draft.localMediaFilename, let fileURL = ShareInbox.inboxMediaURL(filename: name) {
            var result = await VideoRecipeImporter.importLocalVideo(fileURL: fileURL, sourceURL: draft.sourceURL, progress: progress)
            result.folderName = draft.folderName ?? result.folderName
            result.needsExtraction = false
            try? FileManager.default.removeItem(at: fileURL)
            return result
        }

        let raw = draft.sourceURL.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            var copy = draft
            copy.needsExtraction = false
            return copy
        }
        do {
            var result = try await URLRecipeImporter.importDraft(from: raw, progress: progress)
            result.folderName = draft.folderName ?? result.folderName
            result.needsExtraction = false
            return result
        } catch {
            var copy = draft
            copy.needsExtraction = false
            copy.warning = error.localizedDescription
            if copy.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                copy.title = "Imported recipe"
            }
            return copy
        }
    }
}

enum VideoRecipeImporter {
    static func importPlatform(
        _ url: URL,
        platform: SocialPlatform,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        switch platform {
        case .youtube:
            return await importYouTube(url, progress: progress)
        case .instagram:
            return await importInstagram(url, progress: progress)
        case .tiktok:
            return await importTikTok(url, progress: progress)
        case .facebook, .x, .threads, .vimeo, .pinterest:
            return await importSocialPage(url, platform: platform, progress: progress)
        case .other:
            return ImportDraft.fromURL(url)
        }
    }

    static func importLocalVideo(
        fileURL: URL,
        sourceURL: String,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        let rawName = fileURL.deletingPathExtension().lastPathComponent
        let title = UUID(uuidString: rawName) == nil ? rawName : "Shared video"
        if !ImportAPISettings.hasAPIKey {
            return ImportDraft(
                title: title,
                sourceName: "Video file",
                sourceURL: sourceURL,
                warning: "LetsEat has the video file, but it did not transcribe it. Add an API key in Settings → Video import, then import the video again. LetsEat will not invent a transcript."
            )
        }
        if HTTPFetch.fileSize(fileURL) > 25_000_000 {
            return ImportDraft(
                title: title,
                sourceName: "Video file",
                sourceURL: sourceURL,
                warning: "That video is larger than 25 MB, which is the transcription limit. Trim it, or paste the recipe text."
            )
        }
        ImportProgress.report("Transcribing the video…", progress)
        do {
            let transcript = try await RecipeGenerator.transcribe(fileURL: fileURL)
            return await finish(
                title: title,
                author: "Video file",
                sourceURL: sourceURL,
                platformName: "the video file",
                transcript: transcript,
                transcriptLabel: "transcription of the video file",
                pageText: "",
                pageLabel: "",
                thumbnail: nil,
                limitation: nil,
                progress: progress
            )
        } catch {
            return ImportDraft(
                title: title,
                sourceName: "Video file",
                sourceURL: sourceURL,
                warning: "Transcription failed: \(error.localizedDescription) The video was not turned into a recipe."
            )
        }
    }

    static func attachThumbnail(_ draft: ImportDraft, html: String) async -> ImportDraft {
        var copy = draft
        if copy.coverImageData == nil,
           let imageURL = ImportParsing.metaContent(in: html, keys: ["og:image", "twitter:image"]).flatMap(URL.init(string:)) {
            copy.coverImageData = await imageData(from: imageURL)
        }
        return copy
    }

    /// A normal recipe page keeps its extracted text. A direct video file on that page can be transcribed when a key is saved.
    static func enrichWebPage(
        _ draft: ImportDraft,
        html: String,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        var copy = await attachThumbnail(draft, html: html)
        let hasRecipe = !copy.ingredientsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            || !copy.stepsText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        guard !hasRecipe, let media = ImportParsing.mediaCandidates(in: html).first else {
            return copy
        }
        guard ImportAPISettings.hasAPIKey else {
            copy.warning = "This page has a video file, but LetsEat did not transcribe it because no API key is saved in Settings → Video import."
            return copy
        }
        ImportProgress.report("Downloading the video…", progress)
        do {
            let file = try await HTTPFetch.downloadFile(from: media, maxBytes: 25_000_000)
            defer { try? FileManager.default.removeItem(at: file) }
            ImportProgress.report("Transcribing the video…", progress)
            let transcript = try await RecipeGenerator.transcribe(fileURL: file)
            return await finish(
                title: copy.title,
                author: copy.sourceName,
                sourceURL: copy.sourceURL,
                platformName: "the page",
                transcript: transcript,
                transcriptLabel: "transcription of the video on the page",
                pageText: "",
                pageLabel: "",
                thumbnail: copy.coverImageData,
                limitation: nil,
                progress: progress
            )
        } catch {
            copy.warning = "LetsEat found a video on the page but couldn’t transcribe it: \(error.localizedDescription)"
            return copy
        }
    }

    // MARK: - Platforms

    private static func importYouTube(_ url: URL, progress: @escaping (String) -> Void) async -> ImportDraft {
        ImportProgress.report("Opening the link…", progress)
        let videoID = ImportParsing.youtubeVideoID(from: url)
        let watch = videoID.flatMap { URL(string: "https://www.youtube.com/watch?v=\($0)") } ?? url
        let embed = await fetchOEmbed(url: watch, service: "https://www.youtube.com/oembed?format=json&url=")

        ImportProgress.report("Reading captions…", progress)
        var transcript: String?
        var description = ""
        if let videoID {
            transcript = await youtubeTranscript(videoID: videoID)
        }
        if let (data, _) = try? await HTTPFetch.data(
            from: watch,
            maxBytes: 2_500_000,
            headers: ["Cookie": "SOCS=CAI"]
        ) {
            let page = String(decoding: data, as: UTF8.self)
            if transcript == nil, let caption = ImportParsing.preferredCaptionURL(in: page), let captionURL = URL(string: caption) {
                transcript = await fetchTranscript(captionURL)
            }
            if let short = ImportParsing.jsonStringField("shortDescription", in: page) {
                description = short
            }
        }
        if transcript == nil, let videoID, let caption = await innertubeCaptionURL(videoID: videoID), let captionURL = URL(string: caption) {
            transcript = await fetchTranscript(captionURL)
        }

        var thumbnail: Data?
        if let imageURL = embed?.thumbnailURL {
            thumbnail = await imageData(from: imageURL)
        }
        let limitation: String?
        if transcript != nil {
            limitation = nil
        } else if !description.isEmpty {
            limitation = "LetsEat used the YouTube description. No caption track was available, and YouTube does not give the phone the video file, so the soundtrack was not transcribed."
        } else {
            limitation = "LetsEat could not find captions for this YouTube video. YouTube does not give the phone the video or audio file, so the soundtrack cannot be transcribed from the link. Save the video and import that file after adding an API key in Settings → Video import, or paste the recipe."
        }
        return await finish(
            title: embed?.title ?? "YouTube video",
            author: embed?.author ?? "YouTube",
            sourceURL: watch.absoluteString,
            platformName: "YouTube",
            transcript: transcript,
            transcriptLabel: "YouTube captions",
            pageText: description,
            pageLabel: "the YouTube description",
            thumbnail: thumbnail,
            limitation: limitation,
            progress: progress
        )
    }

    private static func importTikTok(_ url: URL, progress: @escaping (String) -> Void) async -> ImportDraft {
        ImportProgress.report("Reading the post…", progress)
        let embed = await fetchOEmbed(url: url, service: "https://www.tiktok.com/oembed?url=")
        var thumbnail: Data?
        if let imageURL = embed?.thumbnailURL {
            thumbnail = await imageData(from: imageURL)
        }
        let caption = ImportParsing.usablePageText(embed?.title ?? "")
        let limitation = caption.isEmpty
            ? "TikTok did not return a caption for this link, and it does not give the phone the video file to transcribe. Paste the caption, or import a video you saved."
            : "LetsEat used the TikTok caption from TikTok’s public oEmbed page. TikTok does not give the phone the video file, so the spoken audio was not transcribed."
        return await finish(
            title: caption.isEmpty ? "TikTok" : caption,
            author: embed?.author ?? "TikTok",
            sourceURL: url.absoluteString,
            platformName: "TikTok",
            transcript: nil,
            transcriptLabel: "",
            pageText: caption,
            pageLabel: "the TikTok caption",
            thumbnail: thumbnail,
            limitation: limitation,
            progress: progress
        )
    }

    private static func importInstagram(_ url: URL, progress: @escaping (String) -> Void) async -> ImportDraft {
        ImportProgress.report("Reading the post…", progress)
        let embedURL = ImportParsing.instagramEmbedURL(from: url) ?? url
        var html = ""
        var finalURL: URL?
        if let (data, response) = try? await HTTPFetch.data(from: embedURL, maxBytes: 2_500_000) {
            html = String(decoding: data, as: UTF8.self)
            finalURL = response.url
        }
        if html.isEmpty, let (data, response) = try? await HTTPFetch.data(from: url, maxBytes: 2_500_000) {
            html = String(decoding: data, as: UTF8.self)
            finalURL = response.url
        }
        return await importHTMLPage(
            originalURL: url,
            html: html,
            finalURL: finalURL,
            platform: .instagram,
            fallbackTitle: "Instagram",
            fallbackAuthor: "Instagram",
            pageLabel: "the Instagram caption",
            blockedMessage: "Instagram did not return this post. The site usually shows a login wall unless you are signed in, so the caption and video could not be read. Save the video and import that file from Add, or paste the caption.",
            progress: progress
        )
    }

    private static func importSocialPage(
        _ url: URL,
        platform: SocialPlatform,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        ImportProgress.report("Reading the post…", progress)
        var oembed: OEmbed?
        if platform == .vimeo {
            oembed = await fetchOEmbed(url: url, service: "https://vimeo.com/api/oembed.json?url=")
        }
        var html = ""
        var finalURL: URL?
        if let (data, response) = try? await HTTPFetch.data(from: url, maxBytes: 2_500_000) {
            html = String(decoding: data, as: UTF8.self)
            finalURL = response.url
        }
        let pageText = ImportParsing.usablePageText(
            [oembed?.description, ImportParsing.metaContent(in: html, keys: ["og:description", "description", "twitter:description"])]
                .compactMap { $0 }
                .first { !$0.isEmpty } ?? ""
        )
        let title = oembed?.title
            ?? ImportParsing.metaContent(in: html, keys: ["og:title", "twitter:title"])
            ?? ImportParsing.plainTitle(in: html)
            ?? platform.displayName
        var thumbnail: Data?
        if let imageURL = oembed?.thumbnailURL
            ?? ImportParsing.metaContent(in: html, keys: ["og:image", "twitter:image"]).flatMap(URL.init(string:)) {
            thumbnail = await imageData(from: imageURL)
        }
        let mediaResult = await transcribeFirstMedia(in: html, progress: progress)
        let blocked = html.isEmpty || ImportParsing.looksLikeLoginWall(html, finalURL: finalURL)
        var limitation: String?
        if mediaResult.transcript == nil && pageText.isEmpty && (blocked || html.isEmpty) {
            limitation = "\(platform.displayName) did not return this post to the phone, and there was no video file to transcribe. Paste the caption, or import a video you saved."
        } else if let failure = mediaResult.failure {
            limitation = failure
        } else if mediaResult.transcript == nil && !pageText.isEmpty {
            limitation = "LetsEat used the text \(platform.displayName) included on the page. It did not transcribe a video, because the phone didn’t receive a video file."
        } else if mediaResult.transcript == nil {
            limitation = "\(platform.displayName) did not include a caption or a video file LetsEat can read. Paste the recipe, or import a video you saved."
        }
        return await finish(
            title: title,
            author: oembed?.author ?? platform.displayName,
            sourceURL: url.absoluteString,
            platformName: platform.displayName,
            transcript: mediaResult.transcript,
            transcriptLabel: "transcription of the \(platform.displayName) video",
            pageText: pageText,
            pageLabel: "the \(platform.displayName) post",
            thumbnail: thumbnail,
            limitation: limitation,
            progress: progress
        )
    }

    private static func importHTMLPage(
        originalURL: URL,
        html: String,
        finalURL: URL?,
        platform: SocialPlatform,
        fallbackTitle: String,
        fallbackAuthor: String,
        pageLabel: String,
        blockedMessage: String,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        let caption = ImportParsing.usablePageText(
            ImportParsing.metaContent(in: html, keys: ["og:description", "description", "twitter:description"]) ?? ""
        )
        let title = ImportParsing.metaContent(in: html, keys: ["og:title", "twitter:title"])
            ?? ImportParsing.plainTitle(in: html)
            ?? fallbackTitle
        let author = ImportParsing.metaContent(in: html, keys: ["author"]) ?? fallbackAuthor
        var thumbnail: Data?
        if let imageURL = ImportParsing.metaContent(in: html, keys: ["og:image", "twitter:image"]).flatMap(URL.init(string:)) {
            thumbnail = await imageData(from: imageURL)
        }
        let mediaResult = await transcribeFirstMedia(in: html, progress: progress)
        let blocked = html.isEmpty || ImportParsing.looksLikeLoginWall(html, finalURL: finalURL)
        var limitation: String?
        if let failure = mediaResult.failure {
            limitation = failure
        } else if mediaResult.transcript == nil && caption.isEmpty {
            limitation = blocked ? blockedMessage : "LetsEat opened the \(platform.displayName) link but didn’t get a caption or a video file it can read."
        } else if mediaResult.transcript == nil {
            limitation = "LetsEat used text from the page. It did not transcribe the video\(ImportAPISettings.hasAPIKey ? " because no direct video file was available." : ". Import a saved video after you add an API key in Settings → Video import if you want the soundtrack transcribed.")"
        }
        return await finish(
            title: title,
            author: author,
            sourceURL: originalURL.absoluteString,
            platformName: platform.displayName,
            transcript: mediaResult.transcript,
            transcriptLabel: "transcription of the \(platform.displayName) video",
            pageText: caption,
            pageLabel: pageLabel,
            thumbnail: thumbnail,
            limitation: limitation,
            progress: progress
        )
    }

    // MARK: - Transcript and recipe

    private struct MediaResult {
        var transcript: String?
        var failure: String?
    }

    private static func transcribeFirstMedia(in html: String, progress: @escaping (String) -> Void) async -> MediaResult {
        guard let media = ImportParsing.mediaCandidates(in: html).first else { return MediaResult() }
        guard ImportAPISettings.hasAPIKey else {
            return MediaResult(failure: "LetsEat found a video file on the page but did not download or transcribe it, because no API key is saved in Settings → Video import.")
        }
        ImportProgress.report("Downloading the video…", progress)
        do {
            let file = try await HTTPFetch.downloadFile(from: media, maxBytes: 25_000_000)
            defer { try? FileManager.default.removeItem(at: file) }
            ImportProgress.report("Transcribing the video…", progress)
            let transcript = try await RecipeGenerator.transcribe(fileURL: file)
            return MediaResult(transcript: transcript)
        } catch {
            return MediaResult(failure: "LetsEat found a video address but couldn’t transcribe it: \(error.localizedDescription)")
        }
    }

    private static func finish(
        title: String,
        author: String,
        sourceURL: String,
        platformName: String,
        transcript: String?,
        transcriptLabel: String,
        pageText: String,
        pageLabel: String,
        thumbnail: Data?,
        limitation: String?,
        progress: @escaping (String) -> Void
    ) async -> ImportDraft {
        let cleanedTitle = ImportParsing.cleanTitle(title)
        var draft = ImportDraft(
            title: cleanedTitle == "Imported recipe" && !title.isEmpty ? ImportParsing.cleanTitle(title) : cleanedTitle,
            sourceName: author,
            sourceURL: sourceURL,
            coverImageData: thumbnail
        )
        let transcriptText = transcript?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let page = pageText.trimmingCharacters(in: .whitespacesAndNewlines)
        var notes: [String] = []
        if let limitation, !limitation.isEmpty { notes.append(limitation) }

        let sourceBody: String
        let sourceLabel: String
        if !transcriptText.isEmpty {
            sourceBody = transcriptText
            sourceLabel = transcriptLabel
        } else if !page.isEmpty {
            sourceBody = page
            sourceLabel = pageLabel
        } else {
            sourceBody = ""
            sourceLabel = platformName
        }

        if sourceBody.isEmpty {
            if notes.isEmpty {
                notes.append("LetsEat opened the \(platformName) link but didn’t get a caption, description, or video file it can read.")
            }
            draft.warning = notes.joined(separator: " ")
            draft.needsExtraction = false
            return draft
        }

        if ImportAPISettings.hasAPIKey {
            ImportProgress.report("Writing the recipe…", progress)
            let modelInput = combinedInput(transcript: transcriptText, page: page, title: draft.title, author: author)
            do {
                let fields = try await RecipeGenerator.generate(sourceLabel: sourceLabel, text: modelInput)
                if fields.foundRecipe {
                    apply(fields, to: &draft)
                    notes.append("This draft came from the \(sourceLabel). Check the ingredients and directions before you save.")
                } else {
                    draft.notes = capped(sourceBody)
                    notes.append("The recipe service read the \(sourceLabel) but didn’t find a recipe in it. The text is in Notes. Nothing was invented to fill the gaps.")
                }
            } catch {
                notes.append("The recipe service couldn’t finish: \(error.localizedDescription)")
                applyLocal(sourceBody, label: sourceLabel, page: page, pageLabel: pageLabel, to: &draft, notes: &notes)
            }
        } else {
            applyLocal(sourceBody, label: sourceLabel, page: page, pageLabel: pageLabel, to: &draft, notes: &notes)
        }

        draft.warning = notes.joined(separator: " ")
        draft.needsExtraction = false
        return draft
    }

    private static func applyLocal(
        _ text: String,
        label: String,
        page: String,
        pageLabel: String,
        to draft: inout ImportDraft,
        notes: inout [String]
    ) {
        let primary = LocalRecipeExtractor.split(text)
        let secondary = page.isEmpty || page == text ? nil : LocalRecipeExtractor.split(page)
        let split = primary.usedSections ? primary : (secondary?.usedSections == true ? secondary! : primary)
        let usedLabel = primary.usedSections ? label : (secondary?.usedSections == true ? pageLabel : label)
        if split.usedSections {
            draft.ingredientsText = split.ingredients.joined(separator: "\n")
            draft.stepsText = split.steps.joined(separator: "\n\n")
            if (draft.title == "Imported recipe" || draft.title.isEmpty), let found = split.title {
                draft.title = found
            }
            notes.append("LetsEat split the \(usedLabel) into ingredients and directions on this phone. Review every line before you save.")
            if !ImportAPISettings.hasAPIKey {
                notes.append("No API key is saved in Settings → Video import, so a recipe model was not used.")
            }
        } else {
            draft.notes = capped(text)
            if ImportAPISettings.hasAPIKey {
                notes.append("The \(label) is in Notes. It was not labeled as ingredients and directions.")
            } else {
                notes.append("LetsEat saved the \(label) in Notes. It is not labeled as ingredients and directions, and no API key is set in Settings → Video import, so it was not rewritten into a recipe.")
            }
        }
    }

    private static func apply(_ fields: GeneratedRecipeFields, to draft: inout ImportDraft) {
        let title = fields.title.trimmingCharacters(in: .whitespacesAndNewlines)
        if !title.isEmpty { draft.title = ImportParsing.cleanTitle(title) }
        draft.recipeDescription = fields.recipeDescription
        draft.servings = fields.servings
        draft.prepMinutes = fields.prepMinutes
        draft.cookMinutes = fields.cookMinutes
        draft.ingredientsText = fields.ingredients.joined(separator: "\n")
        draft.stepsText = fields.steps.joined(separator: "\n\n")
    }

    private static func combinedInput(transcript: String, page: String, title: String, author: String) -> String {
        var parts: [String] = []
        if !title.isEmpty { parts.append("Title hint: \(title)") }
        if !author.isEmpty { parts.append("Author: \(author)") }
        if !page.isEmpty { parts.append("On-page text:\n\(page)") }
        if !transcript.isEmpty { parts.append("Transcript or captions:\n\(transcript)") }
        let joined = parts.joined(separator: "\n\n")
        return joined.count <= 14_000 ? joined : String(joined.prefix(14_000))
    }

    private static func capped(_ text: String) -> String {
        text.count <= 8000 ? text : String(text.prefix(8000))
    }

    // MARK: - YouTube captions (no video download)

    private static func youtubeTranscript(videoID: String) async -> String? {
        guard let listURL = URL(string: "https://www.youtube.com/api/timedtext?type=list&v=\(videoID)"),
              let (data, _) = try? await HTTPFetch.data(from: listURL, maxBytes: 500_000) else {
            return await fetchYouTubeLanguage(videoID: videoID, language: "en", kind: nil)
        }
        let tracks = ImportParsing.timedTextTracks(in: String(decoding: data, as: UTF8.self))
        if let track = ImportParsing.preferredTrack(tracks) {
            if let text = await fetchYouTubeLanguage(videoID: videoID, language: track.language, kind: track.kind) {
                return text
            }
            if track.kind != "asr", let text = await fetchYouTubeLanguage(videoID: videoID, language: track.language, kind: "asr") {
                return text
            }
        }
        return await fetchYouTubeLanguage(videoID: videoID, language: "en", kind: nil)
            ?? await fetchYouTubeLanguage(videoID: videoID, language: "en", kind: "asr")
    }

    private static func fetchYouTubeLanguage(videoID: String, language: String, kind: String?) async -> String? {
        var parts = [
            "v=\(videoID)",
            "lang=\(language.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? language)",
            "fmt=json3"
        ]
        if let kind, !kind.isEmpty {
            parts.append("kind=\(kind.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? kind)")
        }
        guard let url = URL(string: "https://www.youtube.com/api/timedtext?\(parts.joined(separator: "&"))") else { return nil }
        return await fetchTranscript(url)
    }

    /// Reads caption track URLs only. The player response also contains video streams; those are ignored.
    private static func innertubeCaptionURL(videoID: String) async -> String? {
        guard let endpoint = URL(string: "https://www.youtube.com/youtubei/v1/player?prettyPrint=false") else { return nil }
        let payload: [String: Any] = [
            "videoId": videoID,
            "context": [
                "client": [
                    "clientName": "WEB",
                    "clientVersion": "2.20240701.00.00",
                    "hl": "en"
                ]
            ]
        ]
        guard let body = try? JSONSerialization.data(withJSONObject: payload) else { return nil }
        var request = URLRequest(url: endpoint, timeoutInterval: 30)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(HTTPFetch.browserAgent, forHTTPHeaderField: "User-Agent")
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              let http = response as? HTTPURLResponse,
              (200..<300).contains(http.statusCode),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let captions = object["captions"] as? [String: Any],
              let renderer = captions["playerCaptionsTracklistRenderer"] as? [String: Any],
              let tracks = renderer["captionTracks"] as? [[String: Any]] else { return nil }
        let pairs: [(String, String)] = tracks.compactMap { track in
            guard let base = track["baseUrl"] as? String else { return nil }
            return ((track["languageCode"] as? String ?? "").lowercased(), base)
        }
        if let english = pairs.first(where: { $0.0.hasPrefix("en") }) { return english.1 }
        return pairs.first?.1
    }

    private static func fetchTranscript(_ url: URL) async -> String? {
        var requestURL = url
        if !url.absoluteString.contains("fmt="),
           let updated = URL(string: url.absoluteString + (url.absoluteString.contains("?") ? "&" : "?") + "fmt=json3") {
            requestURL = updated
        }
        guard let (data, _) = try? await HTTPFetch.data(from: requestURL, maxBytes: 2_000_000) else { return nil }
        return ImportParsing.transcript(fromCaptionBody: String(decoding: data, as: UTF8.self))
    }

    // MARK: - Small fetches

    private struct OEmbed {
        var title: String?
        var author: String?
        var thumbnailURL: URL?
        var description: String?
    }

    private static func fetchOEmbed(url: URL, service: String) async -> OEmbed? {
        guard let encoded = url.absoluteString.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed),
              let endpoint = URL(string: service + encoded),
              let (data, _) = try? await HTTPFetch.data(from: endpoint, maxBytes: 1_000_000),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else { return nil }
        return OEmbed(
            title: object["title"] as? String,
            author: object["author_name"] as? String,
            thumbnailURL: (object["thumbnail_url"] as? String).flatMap(URL.init(string:)),
            description: object["description"] as? String
        )
    }

    private static func imageData(from url: URL) async -> Data? {
        guard !ImportParsing.isPrivateHost(url.host ?? ""),
              let (data, response) = try? await HTTPFetch.data(from: url, maxBytes: 1_500_000, timeout: 20) else { return nil }
        let type = response.value(forHTTPHeaderField: "Content-Type")?.lowercased() ?? ""
        if type.contains("text/html") || data.count < 32 { return nil }
        return data
    }
}
