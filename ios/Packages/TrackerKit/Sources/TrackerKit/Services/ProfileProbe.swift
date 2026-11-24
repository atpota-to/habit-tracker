import Foundation

// utils/firstRunProfile.js#probeBskyProfile (05 §2.29, §4.2 step 7): first
// run's read of the account's Bluesky profile. The answer's type,
// `ProfileProbe`, and the pure half of the module are
// `Util/FirstRun/FirstRunProfile.swift`.
//
// The probe tells "there is no Bluesky profile" from "Bluesky could not be
// asked" (offline, a 5xx, a timeout), which `loadBskyProfileRecord` folds
// together as nil. Only the first may start the profile fresh; the second
// is said, and asked again.

extension ProfileProbe {
    /// The collection and key of the account's Bluesky profile record.
    static let bskyProfileCollection = "app.bsky.actor.profile"

    /// probeBskyProfile(agent, did): `app.bsky.actor.profile/self` read from
    /// the account's own repo with the signed-in agent. Never throws.
    ///
    /// - `found` with the record when the answer holds one (an object; `{}`
    ///   is one, as it is truthy to the JS);
    /// - `absent` when the answer holds none (a `value` that is no object
    ///   is none here, where the JS would take any truthy one: no PDS sends
    ///   such a record), or the read failed with the
    ///   PDS's "no such record" (`FirstRunProfile.isRecordNotFound`: the
    ///   code `RecordNotFound`, a 404, or the words "could not locate
    ///   record");
    /// - `failed` with no agent (signed out) or no DID, both before
    ///   anything is sent, and for every other failure: no answer, a 5xx,
    ///   a lapsed session.
    public static func probeBskyProfile(agent: (any RepoAgent)?, did: String?) async -> ProfileProbe {
        guard let agent, let did, !did.isEmpty else { return ProfileProbe(status: .failed) }
        do {
            let answer = try await agent.getRecord(repo: did, collection: bskyProfileCollection, rkey: singletonRkey)
            guard let record = answer.value else { return ProfileProbe(status: .absent) }
            return ProfileProbe(status: .found, record: record)
        } catch {
            return ProfileProbe(status: FirstRunProfile.isRecordNotFound(error) ? .absent : .failed)
        }
    }
}
