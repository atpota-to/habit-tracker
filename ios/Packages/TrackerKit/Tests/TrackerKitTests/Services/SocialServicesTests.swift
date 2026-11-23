import Foundation
import Testing
import TrackerKit

/// The value types of the smaller social services, which unit 2w declared
/// ahead of the services: the referral ladder (03 §5.12's three ladder
/// rows, then every row of `js-value-types.json`) and a discovery row.
///
/// K3.2 adds the rest of 03 §5.12 with the services themselves.
@Suite struct SocialServicesTests {
    // MARK: ReferralLadder (03 §5.12)

    @Test func theTierIsTheLastOneReached() {
        let want: [(Int, String?)] = [
            (0, nil), (1, "Friend"), (2, "Friend"), (3, "Advocate"), (9, "Advocate"), (10, "Ambassador"), (24, "Ambassador"),
            (25, "Champion"), (99, "Champion"),
        ]
        for (count, tier) in want { #expect(ReferralLadder.tier(count) == tier, "\(count)") }
        // The ranks `referralSteps()` reads.
        #expect(ReferralLadder.tiers == [
            ReferralTier(min: 1, name: "Friend"), ReferralTier(min: 3, name: "Advocate"), ReferralTier(min: 10, name: "Ambassador"),
            ReferralTier(min: 25, name: "Champion"),
        ])
    }

    @Test func whatACountIsWorth() {
        #expect(ReferralLadder.perks(3) == ReferralPerks(count: 3, xp: 300, premiumSchemes: true, supporter: false, tier: "Advocate"))
        let ten = ReferralLadder.perks(10)
        #expect(ten.supporter && ten.tier == "Ambassador")
        #expect(ReferralLadder.perks(-4) == ReferralPerks(count: 0, xp: 0, premiumSchemes: false, supporter: false, tier: nil))
    }

    @Test func theOldLaddersNextRung() {
        let schemes = ReferralReward(at: 3, reward: "all premium color schemes")
        let supporter = ReferralReward(at: 10, reward: "supporter perks, free")
        #expect(ReferralLadder.nextReward(0) == schemes && ReferralLadder.nextReward(2) == schemes)
        #expect(ReferralLadder.nextReward(3) == supporter && ReferralLadder.nextReward(9) == supporter)
        #expect(ReferralLadder.nextReward(10) == nil)
    }

    // MARK: The ladder against referralService.js

    private struct Fixture: Decodable {
        var referrals: Referrals

        struct Referrals: Decodable {
            var xp: Int
            var premiumSchemesAt: Int
            var supporterAt: Int
            var tiers: [Tier]
            var counts: [Count]
        }

        struct Tier: Decodable { var min: Int; var name: String }
        struct Reward: Decodable { var at: Int; var reward: String }
        struct Perks: Decodable { var count: Int; var xp: Int; var premiumSchemes: Bool; var supporter: Bool; var tier: String? }
        struct Count: Decodable { var n: Int; var tier: String?; var next: Reward?; var perks: Perks }
    }

    @Test func theLadderIsReferralServices() throws {
        let js = try JSCoreFixture.load("js-value-types", as: Fixture.self).referrals
        #expect(ReferralLadder.xpPerReferral == js.xp)
        #expect(ReferralLadder.premiumSchemesAt == js.premiumSchemesAt)
        #expect(ReferralLadder.supporterAt == js.supporterAt)
        #expect(ReferralLadder.tiers == js.tiers.map { ReferralTier(min: $0.min, name: $0.name) })

        var wrong = Mismatches()
        for row in js.counts {
            wrong.check(ReferralLadder.tier(row.n), row.tier, "referralTier(\(row.n))")
            wrong.check(ReferralLadder.nextReward(row.n), row.next.map { ReferralReward(at: $0.at, reward: $0.reward) }, "nextReferralReward(\(row.n))")
            wrong.check(ReferralLadder.perks(row.n),
                        ReferralPerks(count: row.perks.count, xp: row.perks.xp, premiumSchemes: row.perks.premiumSchemes,
                                      supporter: row.perks.supporter, tier: row.perks.tier),
                        "referralPerks(\(row.n))")
        }
        #expect(wrong.checked == js.counts.count * 3 && js.counts.count >= 38)
        wrong.report("the referral ladder")
    }

    /// A count no ladder was written for neither traps nor wraps.
    @Test func aCountPastAnyLadder() {
        let most = ReferralLadder.perks(.max)
        #expect(most == ReferralPerks(count: .max, xp: .max, premiumSchemes: true, supporter: true, tier: "Champion"))
        #expect(ReferralLadder.perks(.min) == ReferralLadder.perks(0))
        #expect(ReferralLadder.tier(.min) == nil && ReferralLadder.nextReward(.max) == nil)
        #expect(ReferralLadder.nextReward(.min) == ReferralReward(at: 3, reward: "all premium color schemes"))
    }

    // MARK: DiscoveryRow

    private static let run: JSONObject = [
        "uri": "at://did:plc:jonasberg/to.atpota.tracker.number/3krun",
        "did": "did:plc:jonasberg",
        "handle": "jonasberg.bsky.social",
        "kind": "number",
        "name": "Run",
        "description": "Every morning.",
        "icon": "🏃",
        "unit": "km",
        "save_count": 31,
        "created_at": "2026-09-01T07:00:00+00:00",
        "record": ["$type": "to.atpota.tracker.number", "name": "Run", "unit": "km", "scale": 1, "visibility": "public"],
    ]

    /// The columns `loadDiscoverTrackers` and `loadPublicTrackers` select.
    @Test func aDiscoveryRowReadsTheViewsColumns() {
        let row = DiscoveryRow(row: Self.run)
        #expect(row == DiscoveryRow(
            uri: "at://did:plc:jonasberg/to.atpota.tracker.number/3krun", did: "did:plc:jonasberg", handle: "jonasberg.bsky.social",
            kind: "number", name: "Run", description: "Every morning.", icon: "🏃", unit: "km", saveCount: 31,
            createdAt: "2026-09-01T07:00:00+00:00",
            record: ["$type": "to.atpota.tracker.number", "name": "Run", "unit": "km", "scale": 1, "visibility": "public"]))
        #expect(row.row == Self.run)
        // The record is what a tile reads through the tracker lens (06 §3.5).
        #expect(TrackerValue(raw: row.record ?? [:]).name == "Run")
    }

    @Test func aDiscoveryRowReadsWhatIsThere() {
        // Nothing at all: the row 06's vectors write `{}`.
        let none = DiscoveryRow(row: [:])
        #expect(none == DiscoveryRow())
        #expect(none.uri == "" && none.did == "" && none.saveCount == 0 && none.record == nil && none.handle == nil)
        #expect(none.row == ["uri": "", "did": "", "save_count": 0])

        // A column that is null, as a tracker with no handle, icon or unit has.
        var nulls = Self.run
        for column in ["handle", "kind", "name", "description", "icon", "unit", "created_at", "record"] { nulls[column] = .null }
        let bare = DiscoveryRow(row: nulls)
        #expect(bare == DiscoveryRow(uri: "at://did:plc:jonasberg/to.atpota.tracker.number/3krun", did: "did:plc:jonasberg", saveCount: 31))

        // A column holding another kind of value reads as missing.
        let odd = DiscoveryRow(row: ["uri": 5, "did": ["did:plc:a"], "handle": true, "name": 12, "save_count": "31", "record": "{}", "created_at": 0])
        #expect(odd == DiscoveryRow())
        // The count as a whole number, however PostgREST writes it.
        #expect(DiscoveryRow(row: ["save_count": .double(31)]).saveCount == 31)
        #expect(DiscoveryRow(row: ["save_count": .double(31.5)]).saveCount == 0)
        // An empty record is still a record.
        #expect(DiscoveryRow(row: ["record": [:]]).record == [:])
    }

    /// As JSON a row is the view's row, whatever the coder does to keys.
    @Test func aDiscoveryRowIsCodedAsTheViewsRow() throws {
        let text = try TrackerJSON.encode(.array([.object(Self.run), [:]]))
        let snake = JSONDecoder()
        snake.keyDecodingStrategy = .convertFromSnakeCase
        for decoder in [JSONDecoder(), snake] {
            #expect(try decoder.decode([DiscoveryRow].self, from: text) == [DiscoveryRow(row: Self.run), DiscoveryRow()])
        }
        let encoder = JSONEncoder()
        encoder.keyEncodingStrategy = .convertToSnakeCase
        for encoder in [JSONEncoder(), encoder] {
            #expect(try TrackerJSON.decode(encoder.encode(DiscoveryRow(row: Self.run))) == .object(Self.run))
        }
    }
}
