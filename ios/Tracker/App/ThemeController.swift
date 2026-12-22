// System, Light or Dark (docs/ios/port/11-screens-home-checkin.md §2.13;
// `src/app/theme.js`): the account's choice, with a copy on this device for the
// first frame, before the account is read.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class ThemeController {
    private(set) var choice: ThemePreference
    @ObservationIgnored private let kv: any KeyValueStore
    #if DEBUG
    /// The sample account's own choice, which a preview draws in the device's
    /// appearance: that is what a picture is asked for in.
    @ObservationIgnored var sample: ThemePreference?
    #endif

    init(kv: any KeyValueStore) {
        self.kv = kv
        choice = Theme.choice(kv.string(forKey: Theme.cacheKey))
    }

    /// The choice, drawn at once and kept for the next launch.
    func set(_ next: ThemePreference) {
        if next != choice { choice = next }
        if kv.string(forKey: Theme.cacheKey) != next.rawValue { kv.setString(next.rawValue, forKey: Theme.cacheKey) }
    }

    /// Nil follows the device.
    var colorScheme: ColorScheme? {
        #if DEBUG
        if choice == sample { return nil }
        #endif
        return switch choice {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}
