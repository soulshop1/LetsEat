import SwiftUI
import UIKit

/// White and blue surfaces for LetsEat.
/// Light mode matches the pale sky, white cards, and bright blue actions.
/// Dark mode keeps those roles on navy so text stays readable.
enum LetsEatTheme {
    static let primaryUIColor = dynamic(
        light: UIColor(red: 0.00, green: 0.573, blue: 0.980, alpha: 1),
        dark: UIColor(red: 0.00, green: 0.573, blue: 0.980, alpha: 1)
    )
    static let headingUIColor = dynamic(
        light: UIColor(red: 0.00, green: 0.573, blue: 0.980, alpha: 1),
        dark: UIColor(red: 0.45, green: 0.74, blue: 1.00, alpha: 1)
    )
    static let skyTopUIColor = dynamic(
        light: UIColor(red: 0.878, green: 0.937, blue: 0.992, alpha: 1),
        dark: UIColor(red: 0.059, green: 0.090, blue: 0.157, alpha: 1)
    )
    static let skyBottomUIColor = dynamic(
        light: UIColor(red: 0.773, green: 0.902, blue: 0.992, alpha: 1),
        dark: UIColor(red: 0.086, green: 0.125, blue: 0.220, alpha: 1)
    )
    static let cardUIColor = dynamic(
        light: .white,
        dark: UIColor(red: 0.106, green: 0.153, blue: 0.267, alpha: 1)
    )
    static let inkUIColor = dynamic(
        light: UIColor(red: 0.086, green: 0.102, blue: 0.231, alpha: 1),
        dark: UIColor(red: 0.957, green: 0.969, blue: 1.000, alpha: 1)
    )
    static let secondaryFillUIColor = dynamic(
        light: UIColor(red: 0.910, green: 0.953, blue: 0.996, alpha: 1),
        dark: UIColor(red: 0.141, green: 0.212, blue: 0.337, alpha: 1)
    )
    static let mutedUIColor = dynamic(
        light: UIColor(red: 0.243, green: 0.361, blue: 0.471, alpha: 1),
        dark: UIColor(red: 0.663, green: 0.765, blue: 0.863, alpha: 1)
    )
    static let shadowUIColor = dynamic(
        light: UIColor(red: 0.157, green: 0.431, blue: 0.667, alpha: 0.18),
        dark: UIColor(red: 0, green: 0, blue: 0, alpha: 0.45)
    )

    static let accent = Color(uiColor: primaryUIColor)
    static let primary = Color(uiColor: primaryUIColor)
    static let heading = Color(uiColor: headingUIColor)
    static let skyTop = Color(uiColor: skyTopUIColor)
    static let skyBottom = Color(uiColor: skyBottomUIColor)
    static let card = Color(uiColor: cardUIColor)
    static let ink = Color(uiColor: inkUIColor)
    static let secondaryFill = Color(uiColor: secondaryFillUIColor)
    static let muted = Color(uiColor: mutedUIColor)
    static let shadow = Color(uiColor: shadowUIColor)

    static let titleFont = Font.system(.largeTitle, design: .serif).weight(.semibold)
    static let headlineFont = Font.system(.title2, design: .serif).weight(.semibold)
    static let bodyFont = Font.system(.body, design: .default)
    static let cookStepFont = Font.system(size: 28, weight: .medium, design: .serif)

    static func dynamic(light: UIColor, dark: UIColor) -> UIColor {
        UIColor { traits in
            traits.userInterfaceStyle == .dark ? dark : light
        }
    }

    static func installNavigationAppearance() {
        let nav = UINavigationBarAppearance()
        nav.configureWithTransparentBackground()
        nav.shadowColor = .clear
        nav.titleTextAttributes = [.foregroundColor: headingUIColor]
        nav.largeTitleTextAttributes = [.foregroundColor: headingUIColor]
        UINavigationBar.appearance().standardAppearance = nav
        UINavigationBar.appearance().compactAppearance = nav
        UINavigationBar.appearance().scrollEdgeAppearance = nav
        UINavigationBar.appearance().tintColor = primaryUIColor
    }
}

struct SkyBackground: View {
    var body: some View {
        LinearGradient(
            colors: [LetsEatTheme.skyTop, LetsEatTheme.skyBottom],
            startPoint: .top,
            endPoint: .bottom
        )
        .ignoresSafeArea()
    }
}

struct LetsEatScreenModifier: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme

    func body(content: Content) -> some View {
        content
            .background(SkyBackground())
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbarColorScheme(colorScheme == .dark ? .dark : .light, for: .navigationBar)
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
            .shadow(color: LetsEatTheme.shadow, radius: 16, y: 8)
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
            .shadow(
                color: LetsEatTheme.primary.opacity(configuration.isPressed ? 0.08 : 0.28),
                radius: prominent ? 12 : 6,
                y: prominent ? 6 : 3
            )
    }
}

struct LetsEatSecondaryButtonStyle: ButtonStyle {
    var prominent: Bool = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(prominent ? .headline : .subheadline.weight(.semibold))
            .foregroundStyle(LetsEatTheme.primary)
            .padding(.horizontal, prominent ? 22 : 16)
            .padding(.vertical, prominent ? 16 : 9)
            .frame(maxWidth: prominent ? .infinity : nil)
            .background(
                LetsEatTheme.secondaryFill.opacity(configuration.isPressed ? 0.7 : 1),
                in: Capsule()
            )
    }
}

struct RecipeCardView: View {
    let title: String
    var subtitle: String? = nil
    var isFavorite: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ZStack(alignment: .topTrailing) {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(LetsEatTheme.secondaryFill)
                    .frame(height: 120)
                    .overlay {
                        Image(systemName: "fork.knife")
                            .font(.system(size: 36, weight: .light))
                            .foregroundStyle(LetsEatTheme.primary.opacity(0.55))
                    }

                if isFavorite {
                    Image(systemName: "heart.fill")
                        .foregroundStyle(LetsEatTheme.primary)
                        .padding(10)
                }
            }

            Text(title)
                .font(.headline)
                .foregroundStyle(LetsEatTheme.ink)
                .lineLimit(2)

            if let subtitle {
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LetsEatTheme.muted)
            }
        }
        .padding(12)
        .letsEatCard()
    }
}

struct FolderCoverView: View {
    let name: String
    let count: Int

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(LetsEatTheme.secondaryFill)
                .frame(height: 96)
                .overlay(alignment: .bottomLeading) {
                    Text(name)
                        .font(LetsEatTheme.headlineFont)
                        .foregroundStyle(LetsEatTheme.heading)
                        .padding(14)
                }

            Text("\(count) recipe\(count == 1 ? "" : "s")")
                .font(.caption)
                .foregroundStyle(LetsEatTheme.muted)
                .padding(.horizontal, 4)
        }
        .padding(10)
        .letsEatCard()
    }
}
