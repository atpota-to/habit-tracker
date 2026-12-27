// Theme (docs/ios/port/11-screens-home-checkin.md §2.13; `src/app/theme.js`).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ThemeTests {
    @Test func choices() {
        #expect(Theme.choices.map(\.rawValue) == ["system", "light", "dark"])
        #expect(Theme.cacheKey == "ui-theme")
        #expect(Theme.choice("light") == .light)
        #expect(Theme.choice("dark") == .dark)
        for other in ["system", "Dark", "sepia", "", nil] { #expect(Theme.choice(other) == .system, "\(other ?? "nil")") }
    }

    @Test func resolves() {
        for dark in [true, false] {
            #expect(Theme.resolve(.light, systemIsDark: dark) == .light)
            #expect(Theme.resolve(.dark, systemIsDark: dark) == .dark)
            #expect(Theme.resolve(.system, systemIsDark: dark) == (dark ? .dark : .light))
        }
    }

    /// `PAGE_COLORS`: rgb(255, 255, 255) and rgb(19, 18, 24).
    @Test func thePageBehindTheFirstFrame() {
        #expect(Theme.pageColor[.light] == RGBA(0xFFFFFF))
        #expect(Theme.pageColor[.dark] == RGBA(0x131218))
    }
}
