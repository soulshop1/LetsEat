import SwiftUI
import SwiftData

/// Pick or create a grocery list, then append a recipe’s ingredients.
struct AddToGrocerySheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \GroceryList.updatedAt, order: .reverse) private var lists: [GroceryList]

    let recipe: Recipe
    var scale: Double = 1

    @State private var selectedListID: UUID?
    @State private var createNew = false
    @State private var newListName = ""
    @State private var statusMessage: String?
    @State private var didAdd = false

    private var ingredientCount: Int {
        recipe.ingredients.filter { !$0.isHeading }.count
    }

    private var previewLines: [String] {
        recipe.ingredients
            .sorted { $0.position < $1.position }
            .filter { !$0.isHeading }
            .prefix(6)
            .map { ServingScaler.display(line: $0, scale: scale) }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(recipe.title)
                            .font(LetsEatTheme.headlineFont)
                            .foregroundStyle(LetsEatTheme.ink)
                        Text("\(ingredientCount) ingredient\(ingredientCount == 1 ? "" : "s") · scaled to current servings")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    ForEach(previewLines, id: \.self) { line in
                        Text(line)
                            .font(LetsEatTheme.bodyFont)
                    }
                    if ingredientCount > previewLines.count {
                        Text("+\(ingredientCount - previewLines.count) more")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("From recipe")
                }

                Section {
                    if lists.isEmpty || createNew {
                        TextField("New list name", text: $newListName)
                        if !lists.isEmpty {
                            Button("Choose existing list") {
                                createNew = false
                                newListName = ""
                            }
                        }
                    } else {
                        Picker("List", selection: $selectedListID) {
                            ForEach(lists) { list in
                                Text(list.name).tag(Optional(list.id))
                            }
                        }
                        Button("Create a new list") {
                            createNew = true
                            selectedListID = nil
                            newListName = suggestedNewName
                        }
                    }
                } header: {
                    Text("Add to")
                }

                if let statusMessage {
                    Section {
                        Text(statusMessage)
                            .font(.footnote)
                            .foregroundStyle(didAdd ? LetsEatTheme.herb : .secondary)
                    }
                }
            }
            .navigationTitle("Add to grocery")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add") { addIngredients() }
                        .disabled(!canAdd || didAdd)
                }
            }
            .onAppear {
                if lists.isEmpty {
                    createNew = true
                    newListName = suggestedNewName
                } else {
                    selectedListID = lists.first?.id
                }
            }
        }
    }

    private var suggestedNewName: String {
        "\(recipe.title)"
    }

    private var canAdd: Bool {
        guard ingredientCount > 0 else { return false }
        if createNew || lists.isEmpty {
            return !newListName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        }
        return selectedListID != nil
    }

    private func addIngredients() {
        let target: GroceryList
        if createNew || lists.isEmpty {
            target = GroceryListService.createList(named: newListName, in: modelContext)
        } else if let id = selectedListID, let existing = lists.first(where: { $0.id == id }) {
            target = existing
        } else {
            statusMessage = "Pick a list first."
            return
        }

        let added = GroceryListService.addRecipe(recipe, to: target, scale: scale, in: modelContext)
        if added == 0 {
            statusMessage = "This recipe has no ingredients to add."
            return
        }
        didAdd = true
        statusMessage = "Added \(added) item\(added == 1 ? "" : "s") to “\(target.name)”."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.85) {
            dismiss()
        }
    }
}
