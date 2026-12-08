import SwiftUI

enum AppTab: Hashable {
    case box, search, add, grocery, you
}

struct MainTabView: View {
    @State private var tab: AppTab = .box
    @State private var showAddSheet = false

    var body: some View {
        TabView(selection: $tab) {
            BoxHomeView()
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.box)

            SearchView()
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.search)

            GroceryPlaceholderView()
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.grocery)

            SettingsView()
                .toolbar(.hidden, for: .tabBar)
                .tag(AppTab.you)
        }
        .toolbar(.hidden, for: .tabBar)
        .safeAreaInset(edge: .bottom, spacing: 8) {
            PillTabBar(selection: tab, onSelect: { next in
                if next == .add {
                    tab = .box
                    showAddSheet = true
                } else {
                    tab = next
                }
            })
            .padding(.horizontal, 28)
            .padding(.bottom, 4)
        }
        .sheet(isPresented: $showAddSheet) {
            NavigationStack {
                AddRecipeSheet()
            }
        }
    }
}

private struct PillTabBar: View {
    let selection: AppTab
    let onSelect: (AppTab) -> Void

    private let items: [(AppTab, String, String)] = [
        (.box, "Box", "square.stack.fill"),
        (.search, "Search", "magnifyingglass"),
        (.add, "Add", "plus"),
        (.grocery, "Grocery", "cart"),
        (.you, "You", "person.fill")
    ]

    var body: some View {
        HStack(spacing: 0) {
            ForEach(items, id: \.0) { item in
                let isSelected = selection == item.0 && item.0 != .add
                Button {
                    onSelect(item.0)
                } label: {
                    Image(systemName: item.2)
                        .font(.system(size: 18, weight: .semibold))
                        .foregroundStyle(isSelected ? Color.white : LetsEatTheme.muted)
                        .frame(width: 44, height: 44)
                        .background {
                            if isSelected {
                                Circle().fill(LetsEatTheme.primary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(item.1)
                .accessibilityAddTraits(isSelected ? .isSelected : [])
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background(LetsEatTheme.card, in: Capsule())
        .shadow(color: LetsEatTheme.shadow, radius: 18, y: 8)
        .frame(maxWidth: 460)
        .frame(maxWidth: .infinity)
        .animation(.spring(response: 0.28, dampingFraction: 0.78), value: selection)
    }
}
