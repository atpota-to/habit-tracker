// When first run opens (docs/ios/port/05-utils-trackers.md §2.30;
// `src/utils/onboarding.js#needsOnboarding`, `#looksFirstRun`). The
// suggestions step's models (`buildGroups`, `seedItems`, …) read the preset
// catalogue and join them with first run.

import Foundation

/// The parts of the store first run and the gate read.
public struct OnboardingFacts: Sendable, Hashable {
    /// The store's `status`, `loadedAt` and `settledAt`.
    public var load: LoadFacts
    /// `preferences.value.onboardedAt`, set on finish and on skip, and synced.
    public var onboardedAt: String?
    public var hasTrackers: Bool
    public var hasFolders: Bool

    public init(load: LoadFacts, onboardedAt: String?, hasTrackers: Bool, hasFolders: Bool) {
        self.load = load
        self.onboardedAt = onboardedAt
        self.hasTrackers = hasTrackers
        self.hasFolders = hasFolders
    }
}

public enum Onboarding {
    /// `needsOnboarding`: should first run open on its own? Only for an account
    /// a whole load this session has just confirmed is empty. A snapshot,
    /// a failed read or an offline device would make an existing account look
    /// new. (A replay from Settings is not this rule's.)
    public static func needsOnboarding(_ store: OnboardingFacts, online: Bool) -> Bool {
        guard store.load.status == .ready, store.load.loadedAt != nil, online else { return false }
        return looksFirstRun(store)
    }

    /// `looksFirstRun`: no trackers, no folders and never onboarded, whether
    /// or not a load has confirmed it.
    public static func looksFirstRun(_ store: OnboardingFacts) -> Bool {
        (store.onboardedAt ?? "").isEmpty && !store.hasTrackers && !store.hasFolders
    }
}
