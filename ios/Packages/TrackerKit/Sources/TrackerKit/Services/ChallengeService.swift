// services/challengeService.js (03 §2.8.8, §3.8): the AppView's reads for
// public challenges.
//
// For now this file holds only `OpenChallenge`, the value type 06's
// `FriendsGroups.featuredFromDiscovery` takes, with its reading of a row
// (unit 2w). K3.2 adds the rest: `StandingRow` and `ChallengeService`.

/// A public challenge someone could join, as `loadOpenChallenges` lists
/// it: the challenge's URI, its owner, the challenge record and how many
/// people are in it.
public struct OpenChallenge: Sendable, Equatable {
    public var uri: String
    public var did: String
    /// The owner's handle, "" when the AppView has none.
    public var handle: String
    /// The challenge record.
    public var value: JSONObject
    public var joined: Int

    public init(uri: String, did: String, handle: String = "", value: JSONObject, joined: Int) {
        self.uri = uri
        self.did = did
        self.handle = handle
        self.value = value
        self.joined = joined
    }

    /// A row of `trackerapp_challenge_records` and its participant count,
    /// as `loadOpenChallenges` maps them:
    /// `{ uri, did, handle: handle || '', value: record || { name }, joined }`.
    ///
    /// `loadOpenChallenges` only maps a row that has a `uri` and a record
    /// that names a challenge substrate, so there the `{ name }` half is
    /// never reached; a row with no `uri` reads "" here.
    public init(row: JSONObject, joined: Int) {
        self.init(
            uri: row["uri"]?.stringValue ?? "",
            did: row["did"]?.stringValue ?? "",
            handle: row["handle"]?.stringValue ?? "",
            // `{ name: r.name }`: the key is there with whatever the column
            // holds, `null` included, and absent only when the row has none.
            value: row["record"]?.objectValue ?? row["name"].map { ["name": $0] } ?? [:],
            joined: joined)
    }
}
