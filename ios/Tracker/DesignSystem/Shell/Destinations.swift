// The four places' words and glyphs, for the tab bar and the sidebar
// (docs/ios/port/10-design-system.md §9.12; the web's `shell/navIcons.jsx`).
// Which paths each one owns is TrackerKit's `Place`.

import TrackerKit

nonisolated extension Place {
    var label: String {
        switch self {
        case .home: DesignStrings.home
        case .trackers: DesignStrings.trackers
        case .friends: DesignStrings.friends
        case .you: DesignStrings.you
        }
    }

    /// Its symbol while you are in it.
    var currentSymbol: String { "\(symbol).fill" }

    /// Its symbol.
    var symbol: String {
        switch self {
        case .home: "house"
        case .trackers: "square.grid.2x2"
        case .friends: "person.2"
        case .you: "person"
        }
    }
}
