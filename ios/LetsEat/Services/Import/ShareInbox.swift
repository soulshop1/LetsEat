import Foundation

/// App Group mailbox between the Share Extension and the main app.
enum ShareInbox {
    static func writePendingDraft(_ draft: ImportDraft) throws {
        guard let url = AppConstants.pendingImportURL else {
            throw CocoaError(.fileNoSuchFile)
        }
        let data = try JSONEncoder().encode(draft)
        try data.write(to: url, options: .atomic)
    }

    static func consumePendingDraft() -> ImportDraft? {
        guard let url = AppConstants.pendingImportURL,
              FileManager.default.fileExists(atPath: url.path),
              let data = try? Data(contentsOf: url),
              let draft = try? JSONDecoder().decode(ImportDraft.self, from: data)
        else { return nil }
        try? FileManager.default.removeItem(at: url)
        return draft
    }

    static func inboxMediaDirectory() -> URL? {
        AppConstants.sharedContainerURL?.appendingPathComponent(AppConstants.inboxMediaDirectoryName, isDirectory: true)
    }

    static func makeInboxMediaURL(filename: String) throws -> URL {
        guard let directory = inboxMediaDirectory() else { throw CocoaError(.fileNoSuchFile) }
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appendingPathComponent(filename)
    }

    static func inboxMediaURL(filename: String) -> URL? {
        guard let url = inboxMediaDirectory()?.appendingPathComponent(filename),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    static func cleanupOldMedia() {
        guard let directory = inboxMediaDirectory(),
              let files = try? FileManager.default.contentsOfDirectory(
                at: directory,
                includingPropertiesForKeys: [.contentModificationDateKey]
              ) else { return }
        let cutoff = Date().addingTimeInterval(-86_400)
        for file in files {
            let modified = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
            if modified < cutoff {
                try? FileManager.default.removeItem(at: file)
            }
        }
    }
}
