import Foundation
import Testing
import TrackerKit

/// `Mention`, which unit 2w declared ahead of the service that posts with
/// it (00 §3.7). 03 gives no case for the value alone: §5.8's are of
/// `sendComposedPost`.
///
/// K3.2 adds 03 §5.8's cases with the service itself.
@Suite struct PostServiceTests {
    private static let mira = Mention(did: "did:plc:mira", handle: "mira.test")
    private static let jonas = Mention(did: "did:plc:jonas", handle: "jonas.test")

    /// 06's `ChallengeDraft` and `SharePayload` are `Hashable` and hold a
    /// list of these, which is why 00 §3.7 adds `Hashable` to 03's.
    @Test func mentionsCompareAndHash() {
        #expect(Self.mira == Mention(did: "did:plc:mira", handle: "mira.test"))
        #expect(Self.mira != Self.jonas)
        #expect(Self.mira != Mention(did: "did:plc:mira", handle: "mira.bsky.social"))
        #expect(Set([Self.mira, Self.jonas, Self.mira]) == [Self.mira, Self.jonas])
        #expect([[Self.mira, Self.jonas]: 1][[Self.mira, Self.jonas]] == 1)
    }

    /// §5.8's two mentions, as the JS holds them: `{ did, handle }`.
    @Test func asJSONAMentionIsItsDidAndItsHandle() throws {
        let text = Data(#"[{"did":"did:plc:mira","handle":"mira.test"},{"did":"did:plc:jonas","handle":"jonas.test"}]"#.utf8)
        #expect(try JSONDecoder().decode([Mention].self, from: text) == [Self.mira, Self.jonas])
        #expect(try TrackerJSON.decode(JSONEncoder().encode(Self.mira)) == ["did": "did:plc:mira", "handle": "mira.test"])
        // A mention is whole or it is not one: half of one is not read.
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Mention.self, from: Data(#"{"did":"did:plc:x"}"#.utf8)) }
        #expect(throws: DecodingError.self) { try JSONDecoder().decode(Mention.self, from: Data(#"{"handle":"x.test"}"#.utf8)) }
    }
}
