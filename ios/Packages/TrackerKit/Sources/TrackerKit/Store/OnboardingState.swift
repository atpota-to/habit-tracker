import Observation

// state/onboardingStore.js (02 §1.17, §3.8): whether first run has been asked
// for by hand.
//
// It carries only the replay flag (Settings' Replay first run, the empty
// Trackers list). Whether first run opens by itself is decided from the
// preferences record (05's `Onboarding.needsOnboarding`), not here.

/// The manual replay flag of first run: `{ open }`.
@MainActor @Observable public final class OnboardingState {
    public private(set) var open = false

    public init() {}

    /// `openOnboarding`.
    public func show() {
        if !open { open = true }
    }

    /// `closeOnboarding`.
    public func close() {
        if open { open = false }
    }
}
