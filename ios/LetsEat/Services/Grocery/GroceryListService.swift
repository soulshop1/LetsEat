import Foundation
import SwiftData

/// Local helpers for building grocery lists from recipes (no CloudKit).
enum GroceryListService {
    @discardableResult
    static func createList(named name: String, in context: ModelContext) -> GroceryList {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let list = GroceryList(name: trimmed.isEmpty ? "Grocery" : trimmed)
        context.insert(list)
        return list
    }

    /// Appends non-heading ingredient lines from a recipe into a list.
    /// Uses the current serving scale for quantities when available.
    @discardableResult
    static func addRecipe(
        _ recipe: Recipe,
        to list: GroceryList,
        scale: Double = 1,
        in context: ModelContext
    ) -> Int {
        let lines = recipe.ingredients
            .sorted { $0.position < $1.position }
            .filter { !$0.isHeading }

        guard !lines.isEmpty else { return 0 }

        var nextPosition = (list.items.map(\.position).max() ?? -1) + 1
        var added = 0

        for line in lines {
            let itemName: String = {
                if let item = line.item, !item.isEmpty { return item }
                return line.rawText
            }()
            let scaledQty = line.qty.map { $0 * scale }
            let groceryItem = GroceryItem(
                name: itemName,
                qty: scaledQty,
                unit: line.unit,
                note: "",
                groupName: recipe.title,
                position: nextPosition,
                recipeID: recipe.id
            )
            // Prefer a readable line when parsing was sparse.
            if line.item == nil || line.qty == nil {
                groceryItem.name = ServingScaler.display(line: line, scale: scale)
                groceryItem.qty = nil
                groceryItem.unit = nil
            }
            list.items.append(groceryItem)
            context.insert(groceryItem)
            nextPosition += 1
            added += 1
        }

        list.touch()
        try? context.save()
        return added
    }

    static func addManualItem(
        name: String,
        qty: Double? = nil,
        unit: String? = nil,
        note: String = "",
        to list: GroceryList,
        in context: ModelContext
    ) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let position = (list.items.map(\.position).max() ?? -1) + 1
        let item = GroceryItem(
            name: trimmed,
            qty: qty,
            unit: unit,
            note: note.trimmingCharacters(in: .whitespacesAndNewlines),
            groupName: "Other",
            position: position
        )
        list.items.append(item)
        context.insert(item)
        list.touch()
        try? context.save()
    }
}
