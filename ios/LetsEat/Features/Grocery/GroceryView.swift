import SwiftUI
import SwiftData

/// Grocery tab — local checklists (CloudKit sharing is deferred).
struct GroceryView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \GroceryList.updatedAt, order: .reverse) private var lists: [GroceryList]

    @State private var showNewList = false
    @State private var newListName = ""
    @State private var listPendingDelete: GroceryList?

    var body: some View {
        NavigationStack {
            Group {
                if lists.isEmpty {
                    emptyState
                } else {
                    listContent
                }
            }
            .background(LetsEatTheme.paper.ignoresSafeArea())
            .navigationTitle("Grocery")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        newListName = ""
                        showNewList = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("New list")
                }
            }
            .alert("New grocery list", isPresented: $showNewList) {
                TextField("Name", text: $newListName)
                Button("Create") { createList() }
                Button("Cancel", role: .cancel) { newListName = "" }
            } message: {
                Text("Start a checklist, then add items or pull ingredients from a recipe.")
            }
            .alert(
                "Delete list?",
                isPresented: Binding(
                    get: { listPendingDelete != nil },
                    set: { if !$0 { listPendingDelete = nil } }
                )
            ) {
                Button("Delete", role: .destructive) {
                    if let list = listPendingDelete {
                        modelContext.delete(list)
                        try? modelContext.save()
                    }
                    listPendingDelete = nil
                }
                Button("Cancel", role: .cancel) { listPendingDelete = nil }
            } message: {
                Text("“\(listPendingDelete?.name ?? "")” and its items will be removed.")
            }
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No grocery lists", systemImage: "cart")
        } description: {
            Text("Create a list here, or open a recipe and tap Add to grocery.")
        } actions: {
            Button("New list") {
                newListName = ""
                showNewList = true
            }
            .buttonStyle(.borderedProminent)
            .tint(LetsEatTheme.herb)
        }
    }

    private var listContent: some View {
        List {
            Section {
                Text("Check off as you shop. Lists stay on this device until sharing lands.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .listRowBackground(Color.clear)
            }

            Section {
                ForEach(lists) { list in
                    NavigationLink {
                        GroceryListDetailView(list: list)
                    } label: {
                        GroceryListRow(list: list)
                    }
                    .swipeActions(edge: .trailing, allowsFullSwipe: true) {
                        Button(role: .destructive) {
                            listPendingDelete = list
                        } label: {
                            Label("Delete", systemImage: "trash")
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
    }

    private func createList() {
        let list = GroceryListService.createList(named: newListName, in: modelContext)
        try? modelContext.save()
        newListName = ""
        _ = list
    }
}

private struct GroceryListRow: View {
    let list: GroceryList

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(list.name)
                .font(.headline)
                .foregroundStyle(LetsEatTheme.ink)
            Text(subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.vertical, 4)
    }

    private var subtitle: String {
        let total = list.items.count
        if total == 0 { return "Empty · add items or a recipe" }
        let left = list.uncheckedCount
        if left == 0 { return "All \(total) checked" }
        return "\(left) left · \(total) item\(total == 1 ? "" : "s")"
    }
}

struct GroceryListDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Bindable var list: GroceryList

    @State private var showAddItem = false
    @State private var editingItem: GroceryItem?
    @State private var draftName = ""
    @State private var draftNote = ""
    @State private var draftQtyText = ""
    @State private var draftUnit = ""

    private var unchecked: [GroceryItem] {
        list.sortedItems.filter { !$0.isChecked }
    }

    private var checked: [GroceryItem] {
        list.sortedItems.filter(\.isChecked)
    }

    private var groupedUnchecked: [(String, [GroceryItem])] {
        Dictionary(grouping: unchecked, by: \.groupName)
            .map { ($0.key, $0.value.sorted { $0.position < $1.position }) }
            .sorted { $0.0.localizedCaseInsensitiveCompare($1.0) == .orderedAscending }
    }

    var body: some View {
        List {
            if list.items.isEmpty {
                Section {
                    ContentUnavailableView {
                        Label("Empty list", systemImage: "checklist")
                    } description: {
                        Text("Add items by hand, or use Add to grocery on a recipe.")
                    }
                    .listRowBackground(Color.clear)
                }
            } else {
                ForEach(groupedUnchecked, id: \.0) { group, items in
                    Section(group) {
                        ForEach(items) { item in
                            groceryRow(item)
                        }
                        .onDelete { offsets in
                            delete(items: items, at: offsets)
                        }
                    }
                }

                if !checked.isEmpty {
                    Section("Checked") {
                        ForEach(checked) { item in
                            groceryRow(item)
                        }
                        .onDelete { offsets in
                            delete(items: checked, at: offsets)
                        }

                        Button("Clear checked") {
                            clearChecked()
                        }
                        .foregroundStyle(LetsEatTheme.coral)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(LetsEatTheme.paper.ignoresSafeArea())
        .navigationTitle(list.name)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    beginAdd()
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityLabel("Add item")
            }
        }
        .sheet(isPresented: $showAddItem) {
            itemEditorSheet(title: "Add item", saveTitle: "Add") {
                GroceryListService.addManualItem(
                    name: draftName,
                    qty: Double(draftQtyText.replacingOccurrences(of: ",", with: ".")),
                    unit: draftUnit.isEmpty ? nil : draftUnit,
                    note: draftNote,
                    to: list,
                    in: modelContext
                )
            }
        }
        .sheet(item: $editingItem) { item in
            itemEditorSheet(title: "Edit item", saveTitle: "Save") {
                applyEdits(to: item)
            }
        }
    }

    @ViewBuilder
    private func groceryRow(_ item: GroceryItem) -> some View {
        Button {
            item.isChecked.toggle()
            list.touch()
            try? modelContext.save()
        } label: {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: item.isChecked ? "checkmark.circle.fill" : "circle")
                    .font(.title3)
                    .foregroundStyle(item.isChecked ? LetsEatTheme.herb : LetsEatTheme.mist)
                    .padding(.top, 2)

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayLine)
                        .font(LetsEatTheme.bodyFont)
                        .foregroundStyle(item.isChecked ? .secondary : LetsEatTheme.ink)
                        .strikethrough(item.isChecked, color: .secondary)
                    if !item.note.isEmpty {
                        Text(item.note)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer(minLength: 0)
                Button {
                    beginEdit(item)
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }

    private func itemEditorSheet(
        title: String,
        saveTitle: String,
        onSave: @escaping () -> Void
    ) -> some View {
        NavigationStack {
            Form {
                Section("Item") {
                    TextField("Name", text: $draftName)
                    TextField("Quantity", text: $draftQtyText)
                        .keyboardType(.decimalPad)
                    TextField("Unit", text: $draftUnit)
                    TextField("Note", text: $draftNote)
                }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") {
                        showAddItem = false
                        editingItem = nil
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saveTitle) {
                        onSave()
                        showAddItem = false
                        editingItem = nil
                    }
                    .disabled(draftName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .presentationDetents([.medium])
    }

    private func beginAdd() {
        draftName = ""
        draftNote = ""
        draftQtyText = ""
        draftUnit = ""
        showAddItem = true
    }

    private func beginEdit(_ item: GroceryItem) {
        draftName = item.name
        draftNote = item.note
        draftQtyText = item.qty.map { String(format: "%g", $0) } ?? ""
        draftUnit = item.unit ?? ""
        editingItem = item
    }

    private func applyEdits(to item: GroceryItem) {
        let trimmed = draftName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        item.name = trimmed
        item.note = draftNote.trimmingCharacters(in: .whitespacesAndNewlines)
        item.qty = Double(draftQtyText.replacingOccurrences(of: ",", with: "."))
        let unit = draftUnit.trimmingCharacters(in: .whitespacesAndNewlines)
        item.unit = unit.isEmpty ? nil : unit
        list.touch()
        try? modelContext.save()
    }

    private func delete(items: [GroceryItem], at offsets: IndexSet) {
        for index in offsets {
            modelContext.delete(items[index])
        }
        list.touch()
        try? modelContext.save()
    }

    private func clearChecked() {
        for item in list.items where item.isChecked {
            modelContext.delete(item)
        }
        list.touch()
        try? modelContext.save()
    }
}
