import UIKit
import UniformTypeIdentifiers

/// Share Extension entry — accepts URLs, text, and video files, then writes an ImportDraft into the App Group inbox.
final class ShareViewController: UIViewController {
    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .white
        Task { await processShare() }
    }

    private func processShare() async {
        defer { finish() }

        guard let items = extensionContext?.inputItems as? [NSExtensionItem] else { return }

        var urlString: String?
        var text: String?
        var mediaName: String?

        for item in items {
            guard let attachments = item.attachments else { continue }
            for provider in attachments {
                if mediaName == nil, let name = await loadMovie(provider) {
                    mediaName = name
                } else if provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    if let url = try? await loadURL(provider) {
                        urlString = url.absoluteString
                    }
                } else if provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    if let value = try? await loadText(provider) {
                        if value.hasPrefix("http://") || value.hasPrefix("https://") {
                            urlString = value.trimmingCharacters(in: .whitespacesAndNewlines)
                        } else if text == nil {
                            text = value
                        }
                    }
                }
            }
        }

        let draft: ImportDraft
        if let mediaName {
            draft = ImportDraft(
                title: "Shared video",
                sourceName: "Video file",
                sourceURL: urlString ?? "",
                needsExtraction: true,
                localMediaFilename: mediaName
            )
        } else if let urlString, let url = URL(string: urlString) {
            var fromURL = ImportDraft.fromURL(url)
            fromURL.needsExtraction = true
            draft = fromURL
        } else if let text {
            draft = ImportDraft.fromPlainText(text)
        } else {
            draft = ImportDraft(title: "Shared item", warning: "Couldn’t read the shared item. Try copying the link instead.")
        }

        try? ShareInbox.writePendingDraft(draft)
    }

    private func loadMovie(_ provider: NSItemProvider) async -> String? {
        let types = [
            UTType.mpeg4Movie.identifier,
            UTType.quickTimeMovie.identifier,
            UTType.movie.identifier,
            UTType.video.identifier
        ]
        for type in types where provider.hasItemConformingToTypeIdentifier(type) {
            if let url = try? await loadFile(provider, type: type) {
                return url.lastPathComponent
            }
        }
        return nil
    }

    private func loadFile(_ provider: NSItemProvider, type: String) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                if let error {
                    continuation.resume(throwing: error)
                    return
                }
                guard let url else {
                    continuation.resume(throwing: CocoaError(.fileReadCorruptFile))
                    return
                }
                let ext = url.pathExtension.isEmpty ? "mov" : url.pathExtension
                let name = "\(UUID().uuidString).\(ext)"
                do {
                    let dest = try ShareInbox.makeInboxMediaURL(filename: name)
                    if FileManager.default.fileExists(atPath: dest.path) {
                        try FileManager.default.removeItem(at: dest)
                    }
                    try FileManager.default.copyItem(at: url, to: dest)
                    continuation.resume(returning: dest)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    private func loadURL(_ provider: NSItemProvider) async throws -> URL {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let url = item as? URL {
                    continuation.resume(returning: url)
                } else if let data = item as? Data, let url = URL(dataRepresentation: data, relativeTo: nil) {
                    continuation.resume(returning: url)
                } else {
                    continuation.resume(throwing: CocoaError(.fileReadCorruptFile))
                }
            }
        }
    }

    private func loadText(_ provider: NSItemProvider) async throws -> String {
        try await withCheckedThrowingContinuation { continuation in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, error in
                if let error {
                    continuation.resume(throwing: error)
                } else if let text = item as? String {
                    continuation.resume(returning: text)
                } else if let data = item as? Data, let text = String(data: data, encoding: .utf8) {
                    continuation.resume(returning: text)
                } else {
                    continuation.resume(throwing: CocoaError(.fileReadCorruptFile))
                }
            }
        }
    }

    private func finish() {
        extensionContext?.completeRequest(returningItems: nil)
    }
}
