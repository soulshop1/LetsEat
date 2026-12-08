import Foundation

/// Editable payload shown on the review-before-save screen.
struct ImportDraft: Identifiable, Codable, Hashable {
    var id: UUID
    var title: String
    var recipeDescription: String
    var servings: Double?
    var servingsUnit: String
    var prepMinutes: Int?
    var cookMinutes: Int?
    var ingredientsText: String
    var stepsText: String
    var notes: String
    var sourceName: String
    var sourceURL: String
    var folderName: String?
    var warning: String?
    /// The share extension sets this so the main app fetches and transcribes before review.
    var needsExtraction: Bool
    var localMediaFilename: String?
    var coverImageData: Data?

    init(
        id: UUID = UUID(),
        title: String = "",
        recipeDescription: String = "",
        servings: Double? = nil,
        servingsUnit: String = "servings",
        prepMinutes: Int? = nil,
        cookMinutes: Int? = nil,
        ingredientsText: String = "",
        stepsText: String = "",
        notes: String = "",
        sourceName: String = "",
        sourceURL: String = "",
        folderName: String? = nil,
        warning: String? = nil,
        needsExtraction: Bool = false,
        localMediaFilename: String? = nil,
        coverImageData: Data? = nil
    ) {
        self.id = id
        self.title = title
        self.recipeDescription = recipeDescription
        self.servings = servings
        self.servingsUnit = servingsUnit
        self.prepMinutes = prepMinutes
        self.cookMinutes = cookMinutes
        self.ingredientsText = ingredientsText
        self.stepsText = stepsText
        self.notes = notes
        self.sourceName = sourceName
        self.sourceURL = sourceURL
        self.folderName = folderName
        self.warning = warning
        self.needsExtraction = needsExtraction
        self.localMediaFilename = localMediaFilename
        self.coverImageData = coverImageData
    }

    static func fromURL(_ url: URL) -> ImportDraft {
        ImportDraft(
            title: url.host ?? "Imported recipe",
            sourceName: url.host ?? "",
            sourceURL: url.absoluteString
        )
    }

    static func fromPlainText(_ text: String, sourceURL: String = "") -> ImportDraft {
        ImportDraft(
            title: "Pasted recipe",
            ingredientsText: text,
            sourceURL: sourceURL,
            warning: "Review and split ingredients vs directions before saving."
        )
    }

    enum CodingKeys: String, CodingKey {
        case id, title, recipeDescription, servings, servingsUnit, prepMinutes, cookMinutes
        case ingredientsText, stepsText, notes, sourceName, sourceURL, folderName, warning
        case needsExtraction, localMediaFilename, coverImageData
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = try container.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        title = try container.decodeIfPresent(String.self, forKey: .title) ?? ""
        recipeDescription = try container.decodeIfPresent(String.self, forKey: .recipeDescription) ?? ""
        servings = try container.decodeIfPresent(Double.self, forKey: .servings)
        servingsUnit = try container.decodeIfPresent(String.self, forKey: .servingsUnit) ?? "servings"
        prepMinutes = try container.decodeIfPresent(Int.self, forKey: .prepMinutes)
        cookMinutes = try container.decodeIfPresent(Int.self, forKey: .cookMinutes)
        ingredientsText = try container.decodeIfPresent(String.self, forKey: .ingredientsText) ?? ""
        stepsText = try container.decodeIfPresent(String.self, forKey: .stepsText) ?? ""
        notes = try container.decodeIfPresent(String.self, forKey: .notes) ?? ""
        sourceName = try container.decodeIfPresent(String.self, forKey: .sourceName) ?? ""
        sourceURL = try container.decodeIfPresent(String.self, forKey: .sourceURL) ?? ""
        folderName = try container.decodeIfPresent(String.self, forKey: .folderName)
        warning = try container.decodeIfPresent(String.self, forKey: .warning)
        needsExtraction = try container.decodeIfPresent(Bool.self, forKey: .needsExtraction) ?? false
        localMediaFilename = try container.decodeIfPresent(String.self, forKey: .localMediaFilename)
        coverImageData = try container.decodeIfPresent(Data.self, forKey: .coverImageData)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(id, forKey: .id)
        try container.encode(title, forKey: .title)
        try container.encode(recipeDescription, forKey: .recipeDescription)
        try container.encodeIfPresent(servings, forKey: .servings)
        try container.encode(servingsUnit, forKey: .servingsUnit)
        try container.encodeIfPresent(prepMinutes, forKey: .prepMinutes)
        try container.encodeIfPresent(cookMinutes, forKey: .cookMinutes)
        try container.encode(ingredientsText, forKey: .ingredientsText)
        try container.encode(stepsText, forKey: .stepsText)
        try container.encode(notes, forKey: .notes)
        try container.encode(sourceName, forKey: .sourceName)
        try container.encode(sourceURL, forKey: .sourceURL)
        try container.encodeIfPresent(folderName, forKey: .folderName)
        try container.encodeIfPresent(warning, forKey: .warning)
        try container.encode(needsExtraction, forKey: .needsExtraction)
        try container.encodeIfPresent(localMediaFilename, forKey: .localMediaFilename)
        try container.encodeIfPresent(coverImageData, forKey: .coverImageData)
    }
}
