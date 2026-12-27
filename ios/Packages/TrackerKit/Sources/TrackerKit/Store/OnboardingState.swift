// Replaying first run (docs/ios/port/02-store.md §1.17, §3.8;
// `src/state/onboardingStore.js`): Settings and the empty Trackers list open
// it again. Whether a new account sees it is the gate's to work out from
// `preferences.onboardedAt` (05 `Onboarding.needsOnboarding`); this is only
// the manual flag, and it is never kept.

import Foundation
import Observation

@MainActor @Observable public final class OnboardingState {
    public private(set) var open = false

    public init() {}

    /// `openOnboarding()`.
    public func show() { open = true }

    /// `closeOnboarding()`.
    public func close() { open = false }
}
