import Foundation

enum AppConstants {
    static let appGroupID = "group.com.soulshop.letseat"
    static let pendingImportFilename = "pending-import.json"
    static let inboxMediaDirectoryName = "inbox-media"
    static let exportFormatVersion = 1
    static let appName = "LetsEat"
    /// Fill this in when LetsEat has a real App Store page. Until then, shares invite people to download the app without a link.
    static let appStoreURL: String? = nil

    static var sharedContainerURL: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: appGroupID)
    }

    static var pendingImportURL: URL? {
        sharedContainerURL?.appendingPathComponent(pendingImportFilename)
    }
}
