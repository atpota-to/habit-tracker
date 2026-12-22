// Who this account is, and who invited it (docs/ios/port/02-store.md §2.22;
// `src/state/trackerStore.js#resolvePendingReferrer`).

import Foundation

extension TrackerStore {
    /// An invite link opened before signing in names who sent it. Once their
    /// DID is known they are offered as `pendingReferrer`, to accept or
    /// decline; nothing is written until then.
    func resolvePendingReferrer() async {
        guard let did else { return }
        if jsTruthy(referral?.value["referrer"]) {
            // Already said, so there is nothing to ask.
            forgetPendingRef()
            if pendingReferrer != nil { pendingReferrer = nil }
            return
        }
        guard let ref = kv.string(forKey: ReferralService.pendingRefKey), !ref.isEmpty else { return }
        let generation = generation
        let referrer = ref.hasPrefix("did:") ? ref : try? await services.resolveHandleToDid(ref)
        guard generation == self.generation else { return }
        guard let referrer, !referrer.isEmpty, referrer != did else {
            // Nobody by that name, or your own link.
            forgetPendingRef()
            return
        }
        pendingReferrer = PendingReferrer(did: referrer, ref: ref)
    }

    /// `clearPendingRef`.
    func forgetPendingRef() {
        kv.setString(nil, forKey: ReferralService.pendingRefKey)
    }
}
