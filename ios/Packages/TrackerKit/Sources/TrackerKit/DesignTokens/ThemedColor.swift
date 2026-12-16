// A token's two values (docs/ios/port/10-design-system.md §2, §3.1): light on
// tokens.css's `:root`, dark on `:root[data-theme="dark"]`. The app resolves
// one per appearance (`Color(ThemedColor)` over `UIColor(dynamicProvider:)`,
// whose `@Sendable` closure captures it, hence `Sendable`).

import Foundation

public struct ThemedColor: Sendable, Hashable {
    /// The web's two themes (`THEMES` in check-tokens.mjs, `data-theme`).
    public enum Theme: String, CaseIterable, Sendable {
        case light, dark
    }

    public var light: RGBA
    public var dark: RGBA

    public init(light: RGBA, dark: RGBA) {
        self.light = light
        self.dark = dark
    }

    /// The same colour in both themes.
    public init(_ both: RGBA) {
        self.init(light: both, dark: both)
    }

    /// The value in one theme.
    public subscript(_ theme: Theme) -> RGBA {
        switch theme {
        case .light: light
        case .dark: dark
        }
    }
}
