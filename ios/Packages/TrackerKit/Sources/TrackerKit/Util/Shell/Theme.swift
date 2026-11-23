// app/theme.js, its pure half (11 §2.13; design spec §3.3a): the theme
// setting is System, Light or Dark.
//
// The synced truth is `preferences.theme`. A copy is kept on the device so
// the first frame is drawn in the right theme before the record has loaded.
// Applying a choice (the window's colour scheme, the status bar over the
// check-in) is the app's `ThemeController`.

public enum Theme {
    /// THEME_KEY: where the device keeps its copy of the choice
    /// (`UserDefaults`).
    public static let storageKey = "ui-theme"

    /// THEME_CHOICES, in the order a picker shows them.
    public static let choices: [ThemePreference] = [.system, .light, .dark]

    /// A stored choice as one of the three: anything else, and nothing, is
    /// System.
    public static func choice(_ stored: String?) -> ThemePreference {
        guard let stored, let choice = choices.first(where: { JSText.utf8Equal($0.rawValue, stored) }) else { return .system }
        return choice
    }

    /// resolveTheme: what a choice paints. System follows the device,
    /// which the caller reads and passes as `system`.
    public static func resolve(_ choice: ThemePreference, system: TokenTheme) -> TokenTheme {
        switch choice {
        case .system: system
        case .light: .light
        case .dark: .dark
        }
    }

    /// PAGE_COLORS: the page's colour in a theme (the `--page` token), for
    /// the launch screen, before any view has drawn.
    public static func pageColor(_ theme: TokenTheme) -> RGBA {
        NeutralTokens.page[theme]
    }
}
