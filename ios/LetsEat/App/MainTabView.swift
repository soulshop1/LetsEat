import SwiftUI

enum AppTab: Hashable {
    case home, you
}

struct MainTabView: View {
    @State private var tab: AppTab = .home
    @State private var showAddSheet = false
    @State private var hideTabBar = false

    var body: some View {
        ZStack {
            BoxHomeView(onOpenYou: { tab = .you })
                .opacity(tab == .home ? 1 : 0)
                .allowsHitTesting(tab == .home)
                .accessibilityHidden(tab != .home)

            SettingsView()
                .opacity(tab == .you ? 1 : 0)
                .allowsHitTesting(tab == .you)
                .accessibilityHidden(tab != .you)
        }
        .background(LetsEatTheme.background)
        .preferredColorScheme(.light)
        .ignoresSafeArea(.keyboard, edges: .bottom)
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if !hideTabBar {
                bottomBar
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .onPreferenceChange(MainTabBarHiddenKey.self) { hidden in
            withAnimation(.easeInOut(duration: 0.2)) {
                hideTabBar = hidden
            }
        }
        .sheet(isPresented: $showAddSheet) {
            NavigationStack {
                AddRecipeSheet()
            }
        }
    }

    private var bottomBar: some View {
        HStack(alignment: .center, spacing: 14) {
            HStack(spacing: 4) {
                tabButton(.home, selected: "house.fill", idle: "house", label: "Home")
                tabButton(.you, selected: "person.fill", idle: "person", label: "You")
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .background(Color.white, in: Capsule())
            .shadow(color: Color.black.opacity(0.08), radius: 16, y: 6)

            Button {
                showAddSheet = true
            } label: {
                Image(systemName: "plus")
                    .font(.system(size: 26, weight: .medium))
                    .foregroundStyle(.white)
                    .frame(width: 58, height: 58)
                    .background(LetsEatTheme.primary, in: Circle())
                    .padding(4)
                    .background(LetsEatTheme.primary.opacity(0.18), in: Circle())
            }
            .buttonStyle(.plain)
            .shadow(color: LetsEatTheme.primary.opacity(0.25), radius: 10, y: 5)
            .accessibilityLabel("Add recipe")
        }
        .padding(.horizontal, 22)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
    }

    private func tabButton(_ tab: AppTab, selected: String, idle: String, label: String) -> some View {
        let isSelected = self.tab == tab
        return Button {
            self.tab = tab
        } label: {
            Image(systemName: isSelected ? selected : idle)
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(isSelected ? LetsEatTheme.primary : LetsEatTheme.muted)
                .frame(width: 52, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}
