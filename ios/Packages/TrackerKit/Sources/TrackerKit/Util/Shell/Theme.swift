// The Theme setting: System, Light or Dark
// (docs/ios/port/11-screens-home-checkin.md §2.13; `src/app/theme.js`).
// `ThemeController` (the app) keeps the choice on the device for the first
// frame and applies it; the synced truth is `preferences.theme`.

import Foundation

public enum Theme {
    /// Where the choice waits for the next launch's first frame (`ui-theme`).
    public static let cacheKey = "ui-theme"

    /// `THEME_CHOICES`, in order.
    public static let choices = ThemePreference.allCases

    /// The choice a stored word names; anything else is System.
    public static func choice(_ stored: String?) -> ThemePreference {
        stored.flatMap(ThemePreference.init(rawValue:)) ?? .system
    }

    /// `resolveTheme`: what is painted.
    public static func resolve(_ choice: ThemePreference, systemIsDark: Bool) -> ThemedColor.Theme {
        switch choice {
        case .system: systemIsDark ? .dark : .light
        case .light: .light
        case .dark: .dark
        }
    }

    /// `PAGE_COLORS`: the page behind the first frame, from the tokens.
    public static let pageColor = NeutralTokens.page
}
