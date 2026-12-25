// Foundation Models' part of an account change
// (docs/ios/port/22-foundation-models.md §11.0): what was being suggested for
// the account you leave ends there. Nothing of it was kept.

import TrackerIntelligence
import TrackerKit

@MainActor final class IntelligenceAccountHandler: AccountChangeHandler {
    private let intelligence: IntelligenceService

    init(_ intelligence: IntelligenceService) { self.intelligence = intelligence }

    func leaving(_ did: String, _ why: StoreSignOut.Leaving) async { intelligence.cancelAll() }
}
