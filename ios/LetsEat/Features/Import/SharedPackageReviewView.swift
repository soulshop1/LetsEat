import SwiftUI
import SwiftData

/// Review step for a shared folder file. Nothing is saved until the person taps Save.
struct SharedPackageReviewView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let package: SharedPackage
    var onFinished: () -> Void
    @State private var saveError: String?

    var body: some View {
        List {
            Section {
                Text(package.folderName ?? "Shared recipes")
                    .font(.title2.bold())
                    .foregroundStyle(.black)
                Text("\(package.recipes.count) recipes. Look them over, then save them into LetsEat. Nothing is saved until you tap Save.")
                    .font(.subheadline)
                    .foregroundStyle(LetsEatTheme.muted)
            }
            Section("Recipes") {
                ForEach(Array(package.recipes.enumerated()), id: \.offset) { _, recipe in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(recipe.title.isEmpty ? "Untitled recipe" : recipe.title)
                            .font(.headline)
                            .foregroundStyle(.black)
                        Text("\(recipe.ingredients.count) ingredients · \(recipe.steps.count) steps")
                            .font(.caption)
                            .foregroundStyle(LetsEatTheme.muted)
                    }
                }
            }
            if let saveError {
                Section {
                    Text(saveError).foregroundStyle(.red)
                }
            }
        }
        .letsEatListScreen()
        .navigationTitle("Shared folder")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Cancel") {
                    onFinished()
                    dismiss()
                }
            }
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(package.recipes.isEmpty)
            }
        }
    }

    private func save() {
        do {
            for recipe in package.recipes {
                var draft = recipe.asDraft(folderName: package.folderName)
                if draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    draft.title = "Untitled recipe"
                }
                _ = try RecipeFactory.save(draft: draft, context: modelContext)
            }
            onFinished()
            dismiss()
        } catch {
            saveError = error.localizedDescription
        }
    }
}
