// The app's taps (docs/ios/port/00-conventions.md §3.13, 10-design-system.md
// §5.7; `src/utils/haptics.js`). TrackerKit names what a tap means and says
// whether it may be felt; this gives each its feedback. A haptic never stands
// in for words, a colour or a sound.
//
// The store and the services call `Haptics.fire`; a view that changes a value
// uses `.haptic(_:trigger:)`.

import SwiftUI
import TrackerKit
import UIKit

enum Haptics {
    /// The account's "Vibrate on a tap" (`preferences.haptics`); `nil`, never
    /// set, is on. The preferences sync writes it, and an account change
    /// leaves it as it was until the new account's record lands.
    static var enabled: Bool?

    /// How long after its success a celebration's light tap follows.
    static let celebrationGap = Duration.milliseconds(180)

    /// Whether a tap may be felt now: the account's setting, and Reduce Motion.
    static var isOn: Bool {
        HapticsGate.shouldFire(enabled: enabled, reduceMotion: UIAccessibility.isReduceMotionEnabled)
    }

    /// Feels an intent at once, where the device can.
    static func fire(_ intent: HapticIntent) {
        guard isOn else { return }
        switch intent {
        case .select: UISelectionFeedbackGenerator().selectionChanged()
        case .light: UIImpactFeedbackGenerator(style: .light).impactOccurred()
        case .medium: UIImpactFeedbackGenerator(style: .medium).impactOccurred()
        case .heavy: UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        case .success: UINotificationFeedbackGenerator().notificationOccurred(.success)
        case .warning: UINotificationFeedbackGenerator().notificationOccurred(.warning)
        case .celebrate:
            UINotificationFeedbackGenerator().notificationOccurred(.success)
            followCelebration()
        }
    }

    /// What `.sensoryFeedback` should play for an intent, `nil` when nothing
    /// may be felt.
    static func feedback(for intent: HapticIntent?) -> SensoryFeedback? {
        guard isOn, let intent else { return nil }
        if intent == .celebrate { followCelebration() }
        return intent.feedback
    }

    /// A celebration's second, light tap.
    private static func followCelebration() {
        Task {
            try? await Task.sleep(for: celebrationGap)
            UIImpactFeedbackGenerator(style: .light).impactOccurred()
        }
    }
}

extension HapticIntent {
    /// The feedback `.sensoryFeedback` plays for this intent. A celebration is
    /// two taps, of which this is the first.
    nonisolated var feedback: SensoryFeedback {
        switch self {
        case .select: .selection
        case .light: .impact(weight: .light)
        case .medium: .impact(weight: .medium)
        case .heavy: .impact(weight: .heavy)
        case .success, .celebrate: .success
        case .warning: .warning
        }
    }
}

extension View {
    /// Feels `intent` each time `trigger` changes, if the account and Reduce
    /// Motion allow it. Trigger it on what the person did here, not on a value
    /// the store may change by itself.
    func haptic(_ intent: HapticIntent, trigger: some Equatable) -> some View {
        haptic(trigger: trigger) { _, _ in intent }
    }

    /// The same, choosing the intent from the change; `nil` feels nothing (a
    /// segment set from outside, a stepper that didn't reach its limit).
    func haptic<T: Equatable>(trigger: T, _ intent: @escaping (_ old: T, _ new: T) -> HapticIntent?) -> some View {
        sensoryFeedback(trigger: trigger) { old, new in Haptics.feedback(for: intent(old, new)) }
    }
}
