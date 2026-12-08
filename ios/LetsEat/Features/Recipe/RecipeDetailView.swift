import SwiftUI
import SwiftData
import UIKit

private enum RecipePane: String, CaseIterable {
    case ingredients = "Ingredients"
    case directions = "Directions"
}

struct RecipeDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var recipe: Recipe

    @State private var scale: Double = 1
    @State private var pane: RecipePane = .ingredients
    @State private var showCook = false
    @State private var showEdit = false
    @State private var showFolders = false
    @State private var confirmDelete = false
    @State private var sharePayload: SharePayload?

    private var baseServings: Double { recipe.servings ?? 1 }
    private var shownServings: Double { baseServings * scale }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    hero
                    VStack(alignment: .leading, spacing: 18) {
                        Text(recipe.title)
                            .font(LetsEatTheme.titleFont)
                            .foregroundStyle(.black)
                        if recipe.prepMinutes != nil || recipe.cookMinutes != nil {
                            timing
                        }
                        if !recipe.recipeDescription.isEmpty {
                            Text(recipe.recipeDescription)
                                .font(.body)
                                .foregroundStyle(LetsEatTheme.muted)
                        }
                        actionRow
                        panePicker
                        if pane == .ingredients {
                            servingsControl
                            ingredients
                        } else {
                            directions
                        }
                        if !recipe.notes.isEmpty {
                            notes
                        }
                        if !recipe.sourceName.isEmpty || !recipe.sourceURL.isEmpty {
                            sourceLine
                        }
                    }
                    .padding(16)
                    .padding(.bottom, 28)
                }
            }
            .ignoresSafeArea(edges: .top)

            HStack(spacing: 10) {
                Button { dismiss() } label: {
                    CircleIconButton(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer()
                Button {
                    sharePayload = SharePayload(items: RecipeShare.items(for: RecipeShare.package(for: recipe)))
                } label: {
                    CircleIconButton(systemName: "square.and.arrow.up")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Share")
                Menu {
                    Button("Edit") { showEdit = true }
                    Button("Delete recipe", role: .destructive) { confirmDelete = true }
                } label: {
                    CircleIconButton(systemName: "ellipsis")
                }
                .accessibilityLabel("More")
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .safeAreaPadding(.top)
        }
        .background(LetsEatTheme.background)
        .toolbar(.hidden, for: .navigationBar)
        .navigationBarBackButtonHidden(true)
        .hidesMainTabBar()
        .background(SharePresenter(payload: $sharePayload))
        .fullScreenCover(isPresented: $showCook) {
            CookModeView(recipe: recipe, scale: scale)
        }
        .sheet(isPresented: $showEdit) {
            NavigationStack {
                RecipeEditorView(recipe: recipe)
            }
        }
        .sheet(isPresented: $showFolders) {
            RecipeFolderSheet(recipe: recipe)
        }
        .confirmationDialog("Delete this recipe?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete", role: .destructive) {
                modelContext.delete(recipe)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        }
    }

    private var hero: some View {
        RecipeArtwork(imageData: recipe.coverPhoto?.imageData, cornerRadius: 0)
            .frame(height: 360)
            .frame(maxWidth: .infinity)
            .clipped()
    }

    private var timing: some View {
        HStack(spacing: 8) {
            if let prep = recipe.prepMinutes {
                Text("Prep: \(prep) mins")
            }
            if recipe.prepMinutes != nil && recipe.cookMinutes != nil {
                Text("|")
            }
            if let cook = recipe.cookMinutes {
                Text("Cook: \(cook) mins")
            }
        }
        .font(.system(size: 16))
        .foregroundStyle(LetsEatTheme.muted)
    }

    private var actionRow: some View {
        HStack(spacing: 0) {
            actionButton("Cook", systemImage: "fork.knife") { showCook = true }
            actionButton("Folder", systemImage: "folder") { showFolders = true }
            actionButton(recipe.isFavorite ? "Saved" : "Favorite", systemImage: recipe.isFavorite ? "heart.fill" : "heart") {
                recipe.isFavorite.toggle()
                recipe.updatedAt = Date()
                try? modelContext.save()
            }
        }
    }

    private func actionButton(_ title: String, systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: systemImage)
                    .font(.system(size: 22, weight: .regular))
                    .foregroundStyle(Color.black.opacity(0.72))
                    .frame(width: 64, height: 64)
                    .background(LetsEatTheme.secondaryFill, in: Circle())
                Text(title)
                    .font(.system(size: 13))
                    .foregroundStyle(LetsEatTheme.muted)
            }
            .frame(maxWidth: .infinity)
        }
        .buttonStyle(.plain)
    }

    private var panePicker: some View {
        HStack(spacing: 0) {
            ForEach(RecipePane.allCases, id: \.self) { item in
                Button {
                    pane = item
                } label: {
                    Text(item.rawValue)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(pane == item ? Color.black : LetsEatTheme.muted)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .background {
                            if pane == item {
                                Capsule().fill(Color.white).shadow(color: Color.black.opacity(0.06), radius: 4, y: 1)
                            }
                        }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(LetsEatTheme.secondaryFill, in: Capsule())
    }

    private var servingsControl: some View {
        HStack(spacing: 0) {
            Button { bump(-1) } label: {
                Image(systemName: "minus")
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
            HStack(spacing: 6) {
                Image(systemName: "person.2")
                Text(format(shownServings))
                    .font(.system(size: 18, weight: .semibold))
            }
            .foregroundStyle(.black)
            .frame(minWidth: 84)
            Button { bump(1) } label: {
                Image(systemName: "plus")
                    .frame(width: 48, height: 48)
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(.black)
        .background(LetsEatTheme.secondaryFill, in: Capsule())
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Servings \(format(shownServings))")
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: 12) {
            if recipe.ingredients.isEmpty {
                Text("No ingredients yet.")
                    .foregroundStyle(LetsEatTheme.muted)
            }
            ForEach(recipe.ingredients.sorted(by: { $0.position < $1.position })) { line in
                if line.isHeading {
                    Text(line.rawText)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.black)
                        .padding(.top, 6)
                } else {
                    Text(ServingScaler.display(line: line, scale: scale))
                        .font(.body)
                        .foregroundStyle(.black)
                }
            }
        }
    }

    private var directions: some View {
        VStack(alignment: .leading, spacing: 16) {
            let steps = recipe.steps.sorted { $0.position < $1.position }
            if steps.isEmpty {
                Text("No directions yet.")
                    .foregroundStyle(LetsEatTheme.muted)
            }
            ForEach(Array(steps.enumerated()), id: \.element.id) { index, step in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)")
                        .font(.headline)
                        .foregroundStyle(LetsEatTheme.muted)
                        .frame(width: 24, alignment: .leading)
                    Text(step.body)
                        .font(.body)
                        .foregroundStyle(.black)
                }
            }
        }
    }

    private var notes: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes")
                .font(.headline)
                .foregroundStyle(.black)
            Text(recipe.notes)
                .foregroundStyle(LetsEatTheme.muted)
        }
    }

    private var sourceLine: some View {
        VStack(alignment: .leading, spacing: 4) {
            if !recipe.sourceName.isEmpty {
                Text(recipe.sourceName)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
            }
            if !recipe.sourceURL.isEmpty {
                Text(recipe.sourceURL)
                    .font(.caption)
                    .foregroundStyle(LetsEatTheme.muted)
                    .lineLimit(2)
            }
        }
    }

    private func bump(_ delta: Double) {
        let next = shownServings + delta
        let ceiling = max(baseServings * 8, 12)
        guard next >= 1, next <= ceiling else { return }
        scale = next / baseServings
    }

    private func format(_ value: Double) -> String {
        abs(value - value.rounded()) < 0.001 ? String(Int(value.rounded())) : String(format: "%g", value)
    }
}

struct RecipeFolderSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var recipe: Recipe
    @Query(sort: \Folder.position) private var folders: [Folder]
    @State private var newName = ""

    var body: some View {
        NavigationStack {
            List {
                if folders.isEmpty {
                    Text("You don’t have a folder yet.")
                        .foregroundStyle(LetsEatTheme.muted)
                }
                ForEach(folders) { folder in
                    Button {
                        toggle(folder)
                    } label: {
                        HStack {
                            Text(folder.name)
                                .foregroundStyle(.black)
                            Spacer()
                            if recipe.folders.contains(where: { $0.id == folder.id }) {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(LetsEatTheme.primary)
                            }
                        }
                    }
                }
                Section("New folder") {
                    TextField("Folder name", text: $newName)
                    Button("Create and add") { create() }
                        .disabled(newName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .letsEatListScreen()
            .navigationTitle("Folder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func toggle(_ folder: Folder) {
        if recipe.folders.contains(where: { $0.id == folder.id }) {
            recipe.folders.removeAll { $0.id == folder.id }
            folder.recipes.removeAll { $0.id == recipe.id }
        } else {
            recipe.folders.append(folder)
            if !folder.recipes.contains(where: { $0.id == recipe.id }) {
                folder.recipes.append(recipe)
            }
        }
        recipe.updatedAt = Date()
        try? modelContext.save()
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        let folder = Folder(name: name, position: folders.count)
        modelContext.insert(folder)
        recipe.folders.append(folder)
        folder.recipes.append(recipe)
        recipe.updatedAt = Date()
        try? modelContext.save()
        newName = ""
    }
}
