import Foundation
import SwiftData

struct SharedRecipe: Codable, Hashable {
    var title: String
    var recipeDescription: String
    var servings: Double?
    var servingsUnit: String
    var prepMinutes: Int?
    var cookMinutes: Int?
    var ingredients: [String]
    var steps: [String]
    var notes: String
    var sourceName: String
    var sourceURL: String

    func asDraft(folderName: String?) -> ImportDraft {
        ImportDraft(
            title: title,
            recipeDescription: recipeDescription,
            servings: servings,
            servingsUnit: servingsUnit.isEmpty ? "servings" : servingsUnit,
            prepMinutes: prepMinutes,
            cookMinutes: cookMinutes,
            ingredientsText: ingredients.joined(separator: "\n"),
            stepsText: steps.joined(separator: "\n\n"),
            notes: notes,
            sourceName: sourceName,
            sourceURL: sourceURL,
            folderName: folderName
        )
    }
}

struct SharedPackage: Codable, Hashable {
    var kind: String
    var folderName: String?
    var recipes: [SharedRecipe]
}

enum RecipeShare {
    static func package(for recipe: Recipe) -> SharedPackage {
        SharedPackage(kind: "recipe", folderName: nil, recipes: [shared(recipe)])
    }

    static func package(for folder: Folder) -> SharedPackage {
        let recipes = folder.recipes
            .sorted { $0.updatedAt > $1.updatedAt }
            .map(shared)
        return SharedPackage(kind: "folder", folderName: folder.name, recipes: recipes)
    }

    static func items(for package: SharedPackage) -> [Any] {
        let text = message(for: package)
        if let url = try? write(package) {
            return [text, url]
        }
        return [text]
    }

    static func message(for package: SharedPackage) -> String {
        if package.kind == "folder", let name = package.folderName {
            let bodies = package.recipes.map(body)
            return ShareCopy.folderMessage(name: name, recipeBodies: bodies, appStoreURL: AppConstants.appStoreURL)
        }
        if let recipe = package.recipes.first {
            return ShareCopy.recipeMessage(
                title: recipe.title,
                recipeDescription: recipe.recipeDescription,
                servings: recipe.servings,
                servingsUnit: recipe.servingsUnit,
                prepMinutes: recipe.prepMinutes,
                cookMinutes: recipe.cookMinutes,
                ingredients: recipe.ingredients,
                steps: recipe.steps,
                sourceName: recipe.sourceName,
                appStoreURL: AppConstants.appStoreURL
            )
        }
        return ShareCopy.invitation(appStoreURL: AppConstants.appStoreURL)
    }

    static func read(_ url: URL) -> SharedPackage? {
        if url.isFileURL {
            let accessing = url.startAccessingSecurityScopedResource()
            defer { if accessing { url.stopAccessingSecurityScopedResource() } }
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(SharedPackage.self, from: data)
        }
        guard url.scheme?.lowercased() == "letseat",
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let raw = components.queryItems?.first(where: { $0.name == "d" })?.value,
              let data = Data(base64URLEncoded: raw) else { return nil }
        return try? JSONDecoder().decode(SharedPackage.self, from: data)
    }

    private static func body(_ recipe: SharedRecipe) -> String {
        ShareCopy.recipeBody(
            title: recipe.title,
            recipeDescription: recipe.recipeDescription,
            servings: recipe.servings,
            servingsUnit: recipe.servingsUnit,
            prepMinutes: recipe.prepMinutes,
            cookMinutes: recipe.cookMinutes,
            ingredients: recipe.ingredients,
            steps: recipe.steps,
            sourceName: recipe.sourceName
        )
    }

    private static func shared(_ recipe: Recipe) -> SharedRecipe {
        SharedRecipe(
            title: recipe.title,
            recipeDescription: recipe.recipeDescription,
            servings: recipe.servings,
            servingsUnit: recipe.servingsUnit,
            prepMinutes: recipe.prepMinutes,
            cookMinutes: recipe.cookMinutes,
            ingredients: recipe.ingredients.sorted { $0.position < $1.position }.map(\.rawText),
            steps: recipe.steps.sorted { $0.position < $1.position }.map(\.body),
            notes: recipe.notes,
            sourceName: recipe.sourceName,
            sourceURL: recipe.sourceURL
        )
    }

    private static func write(_ package: SharedPackage) throws -> URL {
        let data = try JSONEncoder().encode(package)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safeFilename(package))
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func safeFilename(_ package: SharedPackage) -> String {
        let raw = package.folderName ?? package.recipes.first?.title ?? "recipe"
        let allowed = CharacterSet.alphanumerics
        let mapped = raw.unicodeScalars.map { allowed.contains($0) ? Character($0) : "-" }
        let collapsed = String(mapped)
            .replacingOccurrences(of: "-+", with: "-", options: .regularExpression)
            .trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        let base = collapsed.isEmpty ? "recipe" : String(collapsed.prefix(40))
        return base + ".letseat"
    }
}

private extension Data {
    init?(base64URLEncoded string: String) {
        var base = string.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        let remainder = base.count % 4
        if remainder > 0 {
            base.append(String(repeating: "=", count: 4 - remainder))
        }
        self.init(base64Encoded: base)
    }
}
