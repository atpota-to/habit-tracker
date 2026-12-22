// A tap's meaning and its feedback (docs/ios/port/10-design-system.md §5.7).

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

/// Serialised: the account's setting is one value for the whole app.
@MainActor @Suite(.serialized) struct HapticsTests {
    @Test func everyIntentHasItsFeedback() {
        #expect(HapticIntent.select.feedback == .selection)
        #expect(HapticIntent.light.feedback == .impact(weight: .light))
        #expect(HapticIntent.medium.feedback == .impact(weight: .medium))
        #expect(HapticIntent.heavy.feedback == .impact(weight: .heavy))
        #expect(HapticIntent.success.feedback == .success)
        #expect(HapticIntent.warning.feedback == .warning)
        // Its light tap follows by itself.
        #expect(HapticIntent.celebrate.feedback == .success)
    }

    /// Never set is on; off is off, whatever is asked for.
    @Test func theAccountsSettingIsTheGate() {
        defer { Haptics.enabled = nil }
        for (stored, on) in [(Bool?.none, true), (true, true), (false, false)] {
            Haptics.enabled = stored
            #expect(Haptics.isOn == (on && !UIAccessibility.isReduceMotionEnabled))
        }
    }

    /// What a view's change comes to, once the gate has been asked.
    @Test func aViewsChangeIsGated() {
        defer { Haptics.enabled = nil }
        guard !UIAccessibility.isReduceMotionEnabled else { return }
        #expect(Haptics.feedback(for: .light) == .impact(weight: .light))
        #expect(Haptics.feedback(for: nil) == nil)
        Haptics.enabled = false
        #expect(Haptics.feedback(for: .light) == nil)
        #expect(Haptics.feedback(for: .celebrate) == nil)
    }
}
