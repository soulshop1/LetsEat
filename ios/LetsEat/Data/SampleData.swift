import Foundation
import SwiftData

enum SampleData {
    static func seedIfEmpty(context: ModelContext) {
        let descriptor = FetchDescriptor<Recipe>()
        let count = (try? context.fetchCount(descriptor)) ?? 0
        guard count == 0 else { return }

        let weeknight = Folder(name: "Weeknight", position: 0)
        let baking = Folder(name: "Baking", position: 1)
        context.insert(weeknight)
        context.insert(baking)

        let pasta = Recipe(
            title: "Lemon Garlic Pasta",
            recipeDescription: "Bright weeknight pasta with lemon, garlic, and parsley.",
            servings: 2,
            prepMinutes: 10,
            cookMinutes: 15,
            isFavorite: true,
            sourceName: "Sample"
        )
        pasta.ingredients = [
            IngredientLine(position: 0, rawText: "8 oz spaghetti", qty: 8, unit: "oz", item: "spaghetti"),
            IngredientLine(position: 1, rawText: "3 cloves garlic, sliced", qty: 3, unit: "cloves", item: "garlic"),
            IngredientLine(position: 2, rawText: "1 lemon, zest + juice", qty: 1, unit: nil, item: "lemon"),
            IngredientLine(position: 3, rawText: "2 tbsp olive oil", qty: 2, unit: "tbsp", item: "olive oil"),
            IngredientLine(position: 4, rawText: "Salt and pepper")
        ]
        pasta.steps = [
            Step(position: 0, body: "Boil pasta in salted water until al dente. Reserve ½ cup pasta water."),
            Step(position: 1, body: "Warm olive oil and gently cook garlic until fragrant."),
            Step(position: 2, body: "Toss pasta with garlic oil, lemon, and a splash of pasta water. Season.")
        ]
        pasta.folders = [weeknight]

        let muffins = Recipe(
            title: "Blueberry Muffins",
            recipeDescription: "Tender muffins with a crunchy sugar top.",
            servings: 12,
            servingsUnit: "muffins",
            prepMinutes: 15,
            cookMinutes: 22,
            sourceName: "Sample"
        )
        muffins.ingredients = [
            IngredientLine(position: 0, rawText: "2 cups flour", qty: 2, unit: "cups", item: "flour"),
            IngredientLine(position: 1, rawText: "¾ cup sugar", qty: 0.75, unit: "cup", item: "sugar"),
            IngredientLine(position: 2, rawText: "1 ½ cups blueberries", qty: 1.5, unit: "cups", item: "blueberries")
        ]
        muffins.steps = [
            Step(position: 0, body: "Mix dry ingredients. Fold in wet and berries."),
            Step(position: 1, body: "Bake at 375°F for 20–22 minutes.")
        ]
        muffins.folders = [baking]

        let chili = Recipe(
            title: "Weeknight Chili",
            recipeDescription: "A pot of chili that comes together while the rice cooks.",
            servings: 4,
            prepMinutes: 15,
            cookMinutes: 35,
            sourceName: "Sample"
        )
        chili.ingredients = [
            IngredientLine(position: 0, rawText: "1 lb ground beef", qty: 1, unit: "lb", item: "ground beef"),
            IngredientLine(position: 1, rawText: "1 onion, chopped", qty: 1, unit: nil, item: "onion"),
            IngredientLine(position: 2, rawText: "2 tbsp chili powder", qty: 2, unit: "tbsp", item: "chili powder"),
            IngredientLine(position: 3, rawText: "1 can crushed tomatoes", qty: 1, unit: "can", item: "crushed tomatoes")
        ]
        chili.steps = [
            Step(position: 0, body: "Brown the beef with the onion."),
            Step(position: 1, body: "Stir in chili powder and tomatoes. Simmer 30 minutes.")
        ]
        chili.folders = [weeknight]

        let bread = Recipe(
            title: "Banana Bread",
            recipeDescription: "A simple loaf for ripe bananas.",
            servings: 8,
            servingsUnit: "slices",
            prepMinutes: 15,
            cookMinutes: 55,
            sourceName: "Sample"
        )
        bread.ingredients = [
            IngredientLine(position: 0, rawText: "3 ripe bananas", qty: 3, unit: nil, item: "bananas"),
            IngredientLine(position: 1, rawText: "1/3 cup butter", qty: 0.33, unit: "cup", item: "butter"),
            IngredientLine(position: 2, rawText: "1 1/2 cups flour", qty: 1.5, unit: "cups", item: "flour")
        ]
        bread.steps = [
            Step(position: 0, body: "Mash the bananas with the melted butter."),
            Step(position: 1, body: "Fold in the flour and bake at 350°F for about 55 minutes.")
        ]
        bread.folders = [baking]

        context.insert(pasta)
        context.insert(muffins)
        context.insert(chili)
        context.insert(bread)
        try? context.save()
    }
}
