import SwiftUI
import SwiftData
import UIKit

struct BoxHomeView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Folder.position) private var folders: [Folder]
    @Query(sort: \Recipe.updatedAt, order: .reverse) private var recipes: [Recipe]

    var onOpenYou: () -> Void

    @State private var query = ""
    @State private var foldersExpanded = true
    @State private var recipesExpanded = true
    @State private var clipboardURL: URL?
    @State private var pasteDraft: ImportDraft?
    @State private var showNewFolder = false
    @State private var newFolderName = ""
    @StateObject private var importHUD = ImportHUD()

    private var trimmedQuery: String {
        query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
    }

    private var visibleFolders: [Folder] {
        guard !trimmedQuery.isEmpty else { return folders }
        return folders.filter { $0.name.lowercased().contains(trimmedQuery) }
    }

    private var visibleRecipes: [Recipe] {
        guard !trimmedQuery.isEmpty else { return recipes }
        return recipes.filter { recipe in
            let haystack = [
                recipe.title,
                recipe.recipeDescription,
                recipe.sourceName,
                recipe.notes,
                recipe.ingredients.map(\.rawText).joined(separator: " ")
            ].joined(separator: "\n").lowercased()
            return haystack.contains(trimmedQuery)
        }
    }

    private let columns = [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    header
                    searchField
                        .padding(.horizontal, 16)
                    if let clipboardURL, !importHUD.isVisible {
                        clipboardBanner(clipboardURL)
                            .padding(.horizontal, 16)
                    }
                    foldersSection
                    recipesSection
                }
                .padding(.top, 8)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .letsEatScreen()
            .toolbar(.hidden, for: .navigationBar)
            .overlay {
                if importHUD.isVisible {
                    ZStack {
                        Color.white.opacity(0.92)
                        VStack(spacing: 14) {
                            ProgressView()
                            Text(importHUD.message)
                                .font(.headline)
                                .foregroundStyle(.black)
                                .multilineTextAlignment(.center)
                        }
                        .padding(24)
                    }
                    .ignoresSafeArea()
                }
            }
            .task { refreshClipboard() }
            .onReceive(NotificationCenter.default.publisher(for: UIApplication.willEnterForegroundNotification)) { _ in
                refreshClipboard()
            }
            .alert("New folder", isPresented: $showNewFolder) {
                TextField("Name", text: $newFolderName)
                Button("Create") { createFolder() }
                Button("Cancel", role: .cancel) { newFolderName = "" }
            }
            .sheet(item: $pasteDraft) { draft in
                NavigationStack {
                    ImportReviewView(draft: draft) { pasteDraft = nil }
                }
            }
        }
    }

    private var header: some View {
        HStack(alignment: .center) {
            Text(AppConstants.appName)
                .font(LetsEatTheme.wordmarkFont)
                .foregroundStyle(LetsEatTheme.primary)
            Spacer()
            Button(action: onOpenYou) {
                Image(systemName: "person.crop.circle.fill")
                    .font(.system(size: 32))
                    .foregroundStyle(.black)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("You")
        }
        .padding(.horizontal, 16)
    }

    private var searchField: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(LetsEatTheme.muted)
            TextField("Search saved recipes...", text: $query)
                .textInputAutocapitalization(.never)
                .foregroundStyle(.black)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(LetsEatTheme.secondaryFill, in: Capsule())
    }

    private func clipboardBanner(_ url: URL) -> some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Link ready to import")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.black)
                Text(url.absoluteString)
                    .font(.caption)
                    .lineLimit(1)
                    .foregroundStyle(LetsEatTheme.muted)
            }
            Spacer(minLength: 8)
            Button("Import") {
                Task { await importClipboard(url) }
            }
            .buttonStyle(LetsEatPrimaryButtonStyle(prominent: false))
        }
        .padding(14)
        .background(LetsEatTheme.secondaryFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    private var foldersSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Folders", expanded: foldersExpanded) {
                withAnimation(.easeInOut(duration: 0.2)) { foldersExpanded.toggle() }
            }
            .padding(.horizontal, 16)

            if foldersExpanded {
                if visibleFolders.isEmpty && trimmedQuery.isEmpty {
                    Text("Create a folder for weeknight dinners, baking, and anything else you want together.")
                        .font(.subheadline)
                        .foregroundStyle(LetsEatTheme.muted)
                        .padding(.horizontal, 16)
                } else if visibleFolders.isEmpty {
                    Text("No folders match that search.")
                        .font(.subheadline)
                        .foregroundStyle(LetsEatTheme.muted)
                        .padding(.horizontal, 16)
                } else {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(visibleFolders) { folder in
                                NavigationLink {
                                    FolderDetailView(folder: folder)
                                } label: {
                                    FolderTile(name: folder.name, imageData: coverData(for: folder))
                                }
                                .buttonStyle(.plain)
                            }
                            Button {
                                showNewFolder = true
                            } label: {
                                VStack(spacing: 8) {
                                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                                        .strokeBorder(Color.black.opacity(0.16), style: StrokeStyle(lineWidth: 1, dash: [5]))
                                        .frame(width: 112, height: 112)
                                        .overlay {
                                            Image(systemName: "plus")
                                                .font(.title2)
                                                .foregroundStyle(.black)
                                        }
                                    Text("New")
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundStyle(.black)
                                        .frame(width: 112)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("New folder")
                        }
                        .padding(.horizontal, 16)
                    }
                }
            } else {
                Divider()
                    .padding(.horizontal, 16)
            }
        }
    }

    private var recipesSection: some View {
        VStack(alignment: .leading, spacing: 14) {
            sectionHeader("Recipes", expanded: recipesExpanded) {
                withAnimation(.easeInOut(duration: 0.2)) { recipesExpanded.toggle() }
            }
            if recipesExpanded {
                if visibleRecipes.isEmpty {
                    Text(trimmedQuery.isEmpty ? "Recipes you save will show up here." : "No saved recipes match that.")
                        .font(.subheadline)
                        .foregroundStyle(LetsEatTheme.muted)
                } else {
                    LazyVGrid(columns: columns, spacing: 18) {
                        ForEach(visibleRecipes) { recipe in
                            NavigationLink {
                                RecipeDetailView(recipe: recipe)
                            } label: {
                                RecipeGridCard(
                                    title: recipe.title,
                                    source: recipe.sourceName,
                                    imageData: recipe.coverPhoto?.imageData,
                                    isFavorite: recipe.isFavorite
                                )
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
        }
        .padding(.horizontal, 16)
    }

    private func sectionHeader(_ title: String, expanded: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Text(title)
                    .font(LetsEatTheme.headlineFont)
                    .foregroundStyle(.black)
                Image(systemName: "chevron.right")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundStyle(.black)
                Spacer()
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue(expanded ? "Expanded" : "Collapsed")
    }

    private func coverData(for folder: Folder) -> Data? {
        folder.recipes
            .sorted { $0.updatedAt > $1.updatedAt }
            .compactMap { $0.coverPhoto?.imageData }
            .first
    }

    private func refreshClipboard() {
        if UIPasteboard.general.hasURLs, let url = UIPasteboard.general.url {
            clipboardURL = url
        } else if let str = UIPasteboard.general.string,
                  let url = URL(string: str),
                  url.scheme == "http" || url.scheme == "https" {
            clipboardURL = url
        } else {
            clipboardURL = nil
        }
    }

    private func importClipboard(_ url: URL) async {
        let hud = importHUD
        hud.show()
        defer { hud.hide() }
        do {
            pasteDraft = try await URLRecipeImporter.importDraft(from: url.absoluteString) { hud.update($0) }
        } catch {
            var draft = ImportDraft.fromURL(url)
            draft.warning = error.localizedDescription
            pasteDraft = draft
        }
        clipboardURL = nil
    }

    private func createFolder() {
        let name = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        modelContext.insert(Folder(name: name, position: folders.count))
        try? modelContext.save()
        newFolderName = ""
    }
}

struct FolderDetailView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Bindable var folder: Folder

    @State private var showAdd = false
    @State private var showRename = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @State private var sharePayload: SharePayload?

    private var recipes: [Recipe] {
        folder.recipes.sorted { $0.updatedAt > $1.updatedAt }
    }

    private var coverData: Data? {
        recipes.compactMap { $0.coverPhoto?.imageData }.first
    }

    var body: some View {
        ZStack(alignment: .top) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    RecipeArtwork(imageData: coverData, cornerRadius: 0)
                        .frame(height: 280)
                        .frame(maxWidth: .infinity)
                        .clipped()

                    VStack(alignment: .leading, spacing: 16) {
                        Text(folder.name)
                            .font(LetsEatTheme.titleFont)
                            .foregroundStyle(.black)
                        Text("\(recipes.count) Recipe\(recipes.count == 1 ? "" : "s")")
                            .font(.body)
                            .foregroundStyle(LetsEatTheme.muted)

                        HStack(spacing: 12) {
                            Button { showAdd = true } label: {
                                outlineLabel("Add recipes", systemImage: "plus")
                            }
                            .buttonStyle(.plain)
                            Button { sharePayload = SharePayload(items: RecipeShare.items(for: RecipeShare.package(for: folder))) } label: {
                                outlineLabel("Share", systemImage: "square.and.arrow.up")
                            }
                            .buttonStyle(.plain)
                        }

                        ForEach(recipes) { recipe in
                            HStack(spacing: 12) {
                                NavigationLink {
                                    RecipeDetailView(recipe: recipe)
                                } label: {
                                    HStack(spacing: 12) {
                                        RecipeArtwork(imageData: recipe.coverPhoto?.imageData, cornerRadius: 12)
                                            .frame(width: 72, height: 72)
                                        VStack(alignment: .leading, spacing: 4) {
                                            Text(recipe.title)
                                                .font(.system(size: 17, weight: .semibold))
                                                .foregroundStyle(.black)
                                                .lineLimit(1)
                                            if !recipe.sourceName.isEmpty {
                                                Text(recipe.sourceName)
                                                    .font(.subheadline)
                                                    .foregroundStyle(LetsEatTheme.muted)
                                                    .lineLimit(1)
                                            }
                                        }
                                        Spacer(minLength: 0)
                                    }
                                }
                                .buttonStyle(.plain)

                                Menu {
                                    Button(recipe.isFavorite ? "Unfavorite" : "Favorite") {
                                        recipe.isFavorite.toggle()
                                        recipe.updatedAt = Date()
                                        try? modelContext.save()
                                    }
                                    Button("Remove from folder", role: .destructive) {
                                        remove(recipe)
                                    }
                                } label: {
                                    Image(systemName: "ellipsis")
                                        .font(.system(size: 18, weight: .semibold))
                                        .foregroundStyle(.black)
                                        .frame(width: 36, height: 36)
                                }
                            }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 28)
                }
            }
            .ignoresSafeArea(edges: .top)

            HStack {
                Button { dismiss() } label: {
                    CircleIconButton(systemName: "chevron.left")
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Back")
                Spacer()
                Menu {
                    Button("Rename") {
                        renameText = folder.name
                        showRename = true
                    }
                    Button("Delete folder", role: .destructive) { confirmDelete = true }
                } label: {
                    CircleIconButton(systemName: "ellipsis")
                }
                .accessibilityLabel("Folder options")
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
        .sheet(isPresented: $showAdd) {
            FolderRecipesSheet(folder: folder)
        }
        .alert("Rename folder", isPresented: $showRename) {
            TextField("Name", text: $renameText)
            Button("Save") {
                let name = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !name.isEmpty else { return }
                folder.name = name
                try? modelContext.save()
            }
            Button("Cancel", role: .cancel) {}
        }
        .confirmationDialog("Delete this folder?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete folder", role: .destructive) {
                modelContext.delete(folder)
                try? modelContext.save()
                dismiss()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("The recipes stay in your library.")
        }
    }

    private func outlineLabel(_ title: String, systemImage: String) -> some View {
        HStack(spacing: 6) {
            Image(systemName: systemImage)
            Text(title)
        }
        .font(.system(size: 16, weight: .semibold))
        .foregroundStyle(.black)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 14)
        .background(Color.white, in: Capsule())
        .overlay { Capsule().stroke(LetsEatTheme.line, lineWidth: 1) }
    }

    private func remove(_ recipe: Recipe) {
        recipe.folders.removeAll { $0.id == folder.id }
        folder.recipes.removeAll { $0.id == recipe.id }
        try? modelContext.save()
    }
}

struct FolderRecipesSheet: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Bindable var folder: Folder
    @Query(sort: \Recipe.updatedAt, order: .reverse) private var recipes: [Recipe]
    @State private var showImporter = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        showImporter = true
                    } label: {
                        Label("Import a new recipe", systemImage: "plus")
                    }
                }
                Section("In your library") {
                    if recipes.isEmpty {
                        Text("No recipes yet.")
                            .foregroundStyle(LetsEatTheme.muted)
                    }
                    ForEach(recipes) { recipe in
                        Button {
                            toggle(recipe)
                        } label: {
                            HStack {
                                Text(recipe.title)
                                    .foregroundStyle(.black)
                                Spacer()
                                if contains(recipe) {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(LetsEatTheme.primary)
                                }
                            }
                        }
                    }
                }
            }
            .letsEatListScreen()
            .navigationTitle("Add recipes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
            .sheet(isPresented: $showImporter) {
                NavigationStack {
                    AddRecipeSheet(presetFolderName: folder.name)
                }
            }
        }
    }

    private func contains(_ recipe: Recipe) -> Bool {
        folder.recipes.contains { $0.id == recipe.id }
    }

    private func toggle(_ recipe: Recipe) {
        if contains(recipe) {
            recipe.folders.removeAll { $0.id == folder.id }
            folder.recipes.removeAll { $0.id == recipe.id }
        } else {
            if !recipe.folders.contains(where: { $0.id == folder.id }) {
                recipe.folders.append(folder)
            }
            if !folder.recipes.contains(where: { $0.id == recipe.id }) {
                folder.recipes.append(recipe)
            }
        }
        recipe.updatedAt = Date()
        try? modelContext.save()
    }
}
