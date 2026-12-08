import SwiftUI
import UIKit

/// White pages, black text, and blue for the LetsEat name and actions.
enum LetsEatTheme {
    static let primaryUIColor = UIColor(red: 0.00, green: 0.478, blue: 0.965, alpha: 1)
    static let inkUIColor = UIColor.black
    static let backgroundUIColor = UIColor.white
    static let cardUIColor = UIColor.white
    static let secondaryFillUIColor = UIColor(red: 0.949, green: 0.949, blue: 0.961, alpha: 1)
    static let mutedUIColor = UIColor(red: 0.43, green: 0.43, blue: 0.45, alpha: 1)
    static let shadowUIColor = UIColor(white: 0, alpha: 0.08)
    static let lineUIColor = UIColor(white: 0.88, alpha: 1)

    static let accent = Color(uiColor: primaryUIColor)
    static let primary = Color(uiColor: primaryUIColor)
    static let heading = Color(uiColor: inkUIColor)
    static let background = Color(uiColor: backgroundUIColor)
    static let skyTop = Color(uiColor: backgroundUIColor)
    static let skyBottom = Color(uiColor: backgroundUIColor)
    static let card = Color(uiColor: cardUIColor)
    static let ink = Color(uiColor: inkUIColor)
    static let secondaryFill = Color(uiColor: secondaryFillUIColor)
    static let muted = Color(uiColor: mutedUIColor)
    static let shadow = Color(uiColor: shadowUIColor)
    static let line = Color(uiColor: lineUIColor)

    static let wordmarkFont = Font.system(size: 34, weight: .heavy, design: .rounded)
    static let titleFont = Font.system(size: 34, weight: .bold)
    static let headlineFont = Font.system(size: 30, weight: .bold)
    static let bodyFont = Font.system(.body, design: .default)
    static let cookStepFont = Font.system(size: 28, weight: .medium)

    static func installNavigationAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithOpaqueBackground()
        nav.backgroundColor = backgroundUIColor
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: inkUIColor]
        nav.largeTitleTextAttributes = [.foregroundColor: inkUIColor]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().tintColor = primaryUIColor
    }
}

struct PageBackground: View {
    var body: some View {
        LetsEatTheme.background.ignoresSafeArea()
    }
}

struct LetsEatScreenModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .background(PageBackground())
            .toolbarBackground(LetsEatTheme.background, for: .navigationBar)
            .toolbarColorScheme(.light, for: .navigationBar)
    }
}

extension View {
    func letsEatScreen() -> some View {
        modifier(LetsEatScreenModifier())
    }

    func letsEatListScreen() -> some View {
        listStyle(.insetGrouped)
            .scrollContentBackground(.hidden)
            .letsEatScreen()
    }

    func letsEatCard(radius: CGFloat = 28) -> some View {
        background(LetsEatTheme.card, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
            .shadow(color: LetsEatTheme.shadow, radius: 12, y: 4)
    }
}

struct LetsEatPrimaryButtonStyle: ButtonStyle {
    var prominent: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .headline : .subheadline.weight(.semibold))
            .foregroundStyle(Color.white)
            .padding(.horizontal, prominent ? 22 : 16)
            .padding(.vertical, prominent ? 16 : 9)
            .frame(maxWidth: prominent ? .infinity : nil)
            .background(
                LetsEatTheme.primary.opacity(configuration.isPressed ? 0.85 : 1),
                in: Capsule()
            )
    }
}

struct LetsEatSecondaryButtonStyle: ButtonStyle {
    var prominent: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .headline : .subheadline.weight(.semibold))
            .foregroundStyle(.black)
            .padding(.horizontal, prominent ? 22 : 16)
            .padding(.vertical, prominent ? 16 : 9)
            .frame(maxWidth: prominent ? .infinity : nil)
            .background(Color.white, in: Capsule())
            .overlay {
                Capsule().stroke(LetsEatTheme.line, lineWidth: 1)
            }
    }
}

struct RecipeArtwork: View {
    var imageData: Data?
    var cornerRadius: CGFloat = 16

    var body: some View {
        LetsEatTheme.secondaryFill
            .overlay {
                if let imageData, let uiImage = UIImage(data: imageData) {
                    Image(uiImage: uiImage)
                        .resizable()
                        .scaledToFill()
                } else {
                    Image(systemName: "fork.knife")
                        .font(.system(size: 28, weight: .light))
                        .foregroundStyle(Color.black.opacity(0.22))
                }
            }
            .clipped()
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}

struct RecipeGridCard: View {
    let title: String
    var source: String?
    var imageData: Data?
    var isFavorite: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            RecipeArtwork(imageData: imageData)
                .aspectRatio(1, contentMode: .fit)
                .overlay(alignment: .bottomLeading) {
                    if isFavorite {
                        Image(systemName: "heart.fill")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(LetsEatTheme.primary)
                            .padding(7)
                            .background(.white.opacity(0.92), in: Circle())
                            .padding(8)
                    }
                }

            Text(title)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.black)
                .lineLimit(2)
                .multilineTextAlignment(.leading)

            if let source, !source.isEmpty {
                Text(source)
                    .font(.system(size: 13))
                    .foregroundStyle(LetsEatTheme.muted)
                    .lineLimit(1)
            }
        }
    }
}

struct FolderTile: View {
    let name: String
    var imageData: Data?

    var body: some View {
        VStack(spacing: 8) {
            RecipeArtwork(imageData: imageData, cornerRadius: 14)
                .frame(width: 112, height: 112)
            Text(name)
                .font(.system(size: 14, weight: .medium))
                .foregroundStyle(.black)
                .lineLimit(1)
                .frame(width: 112, alignment: .center)
        }
    }
}

struct CircleIconButton: View {
    let systemName: String

    var body: some View {
        Image(systemName: systemName)
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(.black)
            .frame(width: 40, height: 40)
            .background(.white, in: Circle())
            .shadow(color: Color.black.opacity(0.12), radius: 6, y: 2)
    }
}

struct MainTabBarHiddenKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) {
        value = value || nextValue()
    }
}

extension View {
    func hidesMainTabBar() -> some View {
        preference(key: MainTabBarHiddenKey.self, value: true)
    }
}
