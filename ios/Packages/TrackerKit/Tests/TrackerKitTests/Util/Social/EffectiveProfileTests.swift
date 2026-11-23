import Foundation
import Testing
import TrackerKit

/// The EffectiveProfile rows of 06 §5.19, then every row of
/// `js-social-basics-profile.json`.
@Suite struct EffectiveProfileTests {
    private static let session = ProfileSessionLite(handle: "alex.test", displayName: "Alex Rivera", avatar: "https://x/me.jpg")
    private static let custom = ProfileValue(raw: ["displayName": "Alex R", "description": "Runs slowly."])
    private static let blob: JSONObject = [
        "$type": "blob", "ref": ["$link": "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku"], "mimeType": "image/jpeg", "size": 4821,
    ]

    // MARK: 06 §5.19

    @Test func theRecordWinsFieldByField() {
        #expect(EffectiveProfile.resolve(Self.custom, session: Self.session) == EffectiveProfile(
            hasCustom: true, handle: "alex.test", displayName: "Alex R", description: "Runs slowly.", avatarBlob: nil, bannerBlob: nil,
            bskyAvatarUrl: "https://x/me.jpg"))
    }

    @Test func withNoRecordItIsTheBlueskyProfile() {
        let plain = EffectiveProfile.resolve(nil, session: Self.session)
        #expect(plain.displayName == "Alex Rivera")
        #expect(!plain.hasCustom)
        #expect(plain == EffectiveProfile(hasCustom: false, handle: "alex.test", displayName: "Alex Rivera", description: "", bskyAvatarUrl: "https://x/me.jpg"))
        // No display name anywhere: the handle.
        #expect(EffectiveProfile.resolve(nil, session: ProfileSessionLite(handle: "alex.test")).displayName == "alex.test")
        // A record with no key is no profile of its own.
        #expect(!EffectiveProfile.resolve(ProfileValue(raw: [:]), session: Self.session).hasCustom)
        #expect(EffectiveProfile.resolve(ProfileValue(raw: [:]), session: Self.session) == plain)
    }

    @Test func theCaps() {
        #expect(EffectiveProfile.displayNameMax == 64)
        #expect(EffectiveProfile.bioMax == 256)
    }

    // MARK: Beyond the spec's rows

    @Test func nothingAtAllIsEmpty() {
        let empty = EffectiveProfile(hasCustom: false, handle: "", displayName: "", description: "")
        #expect(EffectiveProfile.resolve(nil, session: nil) == empty)
        #expect(EffectiveProfile.resolve(nil, session: ProfileSessionLite()) == empty)
        #expect(EffectiveProfile.resolve(nil, session: ProfileSessionLite(handle: "", displayName: "", avatar: "", description: "")) == empty)
    }

    @Test func eachFieldFallsBackOnItsOwn() {
        let bluesky = ProfileSessionLite(handle: "alex.test", displayName: "Alex Rivera", avatar: "https://x/me.jpg", description: "Runner, lifter, slow gardener.")
        let nameOnly = EffectiveProfile.resolve(ProfileValue(raw: ["displayName": "Alex R"]), session: bluesky)
        #expect(nameOnly.displayName == "Alex R")
        #expect(nameOnly.description == "Runner, lifter, slow gardener.")
        let bioOnly = EffectiveProfile.resolve(ProfileValue(raw: ["description": "Runs slowly."]), session: bluesky)
        #expect(bioOnly.displayName == "Alex Rivera")
        #expect(bioOnly.description == "Runs slowly.")
        // An empty field falls back; one of spaces is kept as it is (nothing is trimmed).
        let empties = EffectiveProfile.resolve(ProfileValue(raw: ["displayName": "", "description": ""]), session: bluesky)
        #expect(empties.displayName == "Alex Rivera")
        #expect(empties.description == "Runner, lifter, slow gardener.")
        #expect(empties.hasCustom)
        let spaces = EffectiveProfile.resolve(ProfileValue(raw: ["displayName": " ", "description": " "]), session: bluesky)
        #expect(spaces.displayName == " ")
        #expect(spaces.description == " ")
        // An empty Bluesky name gives way to the handle.
        #expect(EffectiveProfile.resolve(nil, session: ProfileSessionLite(handle: "alex.test", displayName: "")).displayName == "alex.test")
    }

    @Test func anyKeyMakesItTheAccountsOwn() {
        #expect(EffectiveProfile.resolve(ProfileValue(raw: ["$type": "to.atpota.tracker.profile"]), session: Self.session).hasCustom)
        #expect(EffectiveProfile.resolve(ProfileValue(raw: ["createdAt": "2026-09-01T08:00:00.000Z"]), session: Self.session).hasCustom)
        #expect(EffectiveProfile.resolve(ProfileValue(raw: ["unknown": .null]), session: Self.session).hasCustom)
        #expect(!EffectiveProfile.resolve(nil, session: Self.session).hasCustom)
    }

    @Test func theBlobsAndTheBlueskyPicture() {
        let record = ProfileValue(raw: ["avatar": .object(Self.blob), "banner": ["$type": "blob"]])
        let profile = EffectiveProfile.resolve(record, session: Self.session)
        #expect(profile.avatarBlob == BlobRef(raw: Self.blob))
        #expect(profile.avatarBlob?.cid == "bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku")
        #expect(profile.bannerBlob == BlobRef(raw: ["$type": "blob"]))
        // The Bluesky picture is carried beside them, as the fallback.
        #expect(profile.bskyAvatarUrl == "https://x/me.jpg")
        #expect(EffectiveProfile.resolve(record, session: ProfileSessionLite(handle: "alex.test", avatar: "")).bskyAvatarUrl == nil)
        // An empty object is still a blob, as in the JS; a null is none.
        #expect(EffectiveProfile.resolve(ProfileValue(raw: ["avatar": [:]]), session: nil).avatarBlob == BlobRef(raw: [:]))
        #expect(EffectiveProfile.resolve(ProfileValue(raw: ["avatar": .null, "banner": .null]), session: nil).avatarBlob == nil)
    }

    @Test func aFieldOfTheWrongKindReadsAsMissing() {
        // The JS hands such a value on as it is; a lens reads it as missing (01 §4.3), so the field falls back.
        let junk = ProfileValue(raw: ["displayName": 5, "description": ["a": 1], "avatar": "bafkrei", "banner": ["x"]])
        #expect(EffectiveProfile.resolve(junk, session: Self.session) == EffectiveProfile(
            hasCustom: true, handle: "alex.test", displayName: "Alex Rivera", description: "", avatarBlob: nil, bannerBlob: nil,
            bskyAvatarUrl: "https://x/me.jpg"))
    }

    // MARK: js-social-basics-profile.json

    @Test func theCapsAreTheWebs() throws {
        let fixture: JSProfileFixture = try JSSocialBasicsFixture.load("js-social-basics-profile")
        #expect(fixture.limits.displayNameMax == EffectiveProfile.displayNameMax)
        #expect(fixture.limits.bioMax == EffectiveProfile.bioMax)
    }

    @Test func everyRowMatchesJS() throws {
        let fixture: JSProfileFixture = try JSSocialBasicsFixture.load("js-social-basics-profile")
        var mismatches = Mismatches()
        var coerced = 0
        for (index, row) in fixture.rows.enumerated() {
            // A row marked `coerced` holds a field of the wrong kind: `r` is the JS's answer with that field missing.
            if row.coerced == true { coerced += 1 }
            let custom = row.value.flatMap { ProfileValue(json: $0) }
            let session = row.session.map { ProfileSessionLite(handle: $0.handle, displayName: $0.displayName, avatar: $0.avatar, description: $0.description) }
            let got = EffectiveProfile.resolve(custom, session: session)
            let what = "row \(index)\(row.coerced == true ? " (coerced)" : "")"
            mismatches.check(got.hasCustom, row.r.hasCustom, "hasCustom, \(what)")
            mismatches.checkText(got.handle, row.r.handle, "handle, \(what)")
            mismatches.checkText(got.displayName, row.r.displayName, "displayName, \(what)")
            mismatches.checkText(got.description, row.r.description, "description, \(what)")
            mismatches.check(got.avatarBlob?.json, row.r.avatarBlob, "avatarBlob, \(what)")
            mismatches.check(got.bannerBlob?.json, row.r.bannerBlob, "bannerBlob, \(what)")
            mismatches.checkText(got.bskyAvatarUrl, row.r.bskyAvatarUrl, "bskyAvatarUrl, \(what)")
        }
        mismatches.report("effectiveProfile")
        #expect(coerced > 0, "no row holds a field of the wrong kind")
        #expect(coerced < fixture.rows.count / 2, "most rows are whole records")
    }
}
