// What the settings pages and their sheets are drawn with
// (docs/ios/port/13-screens-social-you.md §11.4, §12; `Settings.module.css`).

import SwiftUI
import TrackerKit

extension View {
    /// A section of a settings page: the page itself on a phone, a panel on
    /// iPad's canvas.
    ///
    /// - Parameter foot: Under its last line. A list's rows bring most of
    ///   their own.
    func settingsPanel(foot: CGFloat = Space.s2) -> some View { modifier(SettingsPanel(foot: foot)) }
}

private struct SettingsPanel: ViewModifier {
    let foot: CGFloat
    @Environment(\.layoutMode) private var layout

    func body(content: Content) -> some View {
        if layout == .phone {
            content
        } else {
            content
                .padding(EdgeInsets(top: Space.s3, leading: Space.s5, bottom: foot, trailing: Space.s5))
                .background(Palette.surface)
                // A row swiped aside stays in it.
                .clipShape(.rounded(Radius.cardLarge))
                .innerRing(Palette.fill2, in: .rounded(Radius.cardLarge))
        }
    }
}

/// The page's own column, narrower than the app's: a row's title and its value
/// stay in one glance.
nonisolated enum SettingsMeasure {
    static let column: CGFloat = 680
}

/// A line in a sheet that changes what you do, starting where its title does.
struct SheetNote: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: words)
            .type(.caption, weight: .semibold)
            .foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 6)
    }
}

/// A line of a settings page's section, in line with a row's words.
struct SectionLine: View {
    private let words: String

    init(_ words: String) { self.words = words }

    var body: some View {
        Text(verbatim: HandleBreaks.within(words)).type(.secondary, weight: .semibold).foregroundStyle(Palette.dim)
            .fixedSize(horizontal: false, vertical: true)
            .padding(EdgeInsets(top: Space.s1, leading: 6, bottom: 0, trailing: 6))
            .accessibilityLabel(Text(verbatim: words))
    }
}

/// A section's buttons, under its lines.
struct SectionActions<Buttons: View>: View {
    @ViewBuilder let buttons: () -> Buttons

    var body: some View {
        FlowLayout { buttons() }.padding(EdgeInsets(top: Space.s3, leading: 6, bottom: 0, trailing: 6))
    }
}
