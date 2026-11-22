/// The two themes a token has a value for: light on `:root`, dark on
/// `:root[data-theme="dark"]` in `tokens.css`. It names a column of the
/// token tables, not the user's setting (System, Light or Dark is
/// `ThemePreference`).
public enum TokenTheme: String, CaseIterable, Sendable {
    case light, dark
}

/// A colour token: its value in light and in dark (10 §2). The app builds one
/// dynamic colour from the pair, so a view never branches on the theme.
public struct ThemedColor: Sendable, Hashable {
    public var light: RGBA
    public var dark: RGBA

    public init(light: RGBA, dark: RGBA) {
        self.light = light
        self.dark = dark
    }

    /// A token that is the same in both themes.
    public init(_ both: RGBA) {
        self.init(light: both, dark: both)
    }

    public subscript(theme: TokenTheme) -> RGBA {
        switch theme {
        case .light: light
        case .dark: dark
        }
    }
}
