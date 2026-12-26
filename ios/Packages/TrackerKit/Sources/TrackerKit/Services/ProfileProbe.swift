// First run's look for a Bluesky profile
// (docs/ios/port/05-utils-trackers.md §2.29; `src/utils/firstRunProfile.js`,
// its one read). The answer's type and the step's pure parts are in
// `Util/FirstRun/FirstRunProfile.swift`.

import Foundation

public extension FirstRunProfile {
    /// `probeBskyProfile(agent, did)`: the account's
    /// `app.bsky.actor.profile`, read from its own host. Never throws: a host
    /// that has none (`isRecordMissing`) answers `absent`, and anything else that goes
    /// wrong `failed`, so a profile is only started fresh when there is
    /// nothing to keep.
    static func probeBskyProfile(_ agent: (any RepoAgent)?, did: String?) async -> ProfileProbe {
        guard let agent, let did, !did.isEmpty else { return .failed }
        do {
            let found = try await agent.getRecord(repo: did, collection: "app.bsky.actor.profile", rkey: "self")
            return found.value.map(ProfileProbe.found) ?? .failed
        } catch {
            return await agent.isRecordMissing(error, repo: did, collection: "app.bsky.actor.profile", rkey: "self") ? .absent : .failed
        }
    }
}
