// Onboarding: when first run opens (docs/ios/port/05-utils-trackers.md §2.30,
// §5; scripts/check-social-models.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct OnboardingTests {
    @Test func firstRunOpensOnlyForAConfirmedEmptyAccount() {
        let at = Date(timeIntervalSince1970: 1)
        func facts(_ status: LoadStatus? = .ready, loaded: Bool = true, onboardedAt: String? = nil, trackers: Bool = false,
                   folders: Bool = false) -> OnboardingFacts {
            OnboardingFacts(load: LoadFacts(status: status, loadedAt: loaded ? at : nil, settledAt: loaded ? at : nil),
                            onboardedAt: onboardedAt, hasTrackers: trackers, hasFolders: folders)
        }
        #expect(Onboarding.needsOnboarding(facts(), online: true))
        #expect(!Onboarding.needsOnboarding(facts(trackers: true), online: true))
        #expect(!Onboarding.needsOnboarding(facts(folders: true), online: true))
        #expect(!Onboarding.needsOnboarding(facts(onboardedAt: "2026-10-01T08:00:00Z"), online: true))
        #expect(!Onboarding.needsOnboarding(facts(), online: false))
        #expect(!Onboarding.needsOnboarding(facts(loaded: false), online: true))
        for status in [LoadStatus.idle, .loading, .error, nil] {
            #expect(!Onboarding.needsOnboarding(facts(status), online: true))
        }
        // Whether or not a load has confirmed it.
        #expect(Onboarding.looksFirstRun(facts(.idle, loaded: false)))
        #expect(!Onboarding.looksFirstRun(facts(trackers: true)))
    }
}
