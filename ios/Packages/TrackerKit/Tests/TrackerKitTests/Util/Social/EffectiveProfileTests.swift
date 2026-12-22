// EffectiveProfile (docs/ios/port/06-utils-social.md §5.19, last bullet;
// scripts/check-referrals.mjs).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct EffectiveProfileTests {
    private let session = ProfileSessionLite(handle: "alex.test", displayName: "Alex Rivera", avatar: "https://x/me.jpg")

    @Test func theCustomRecordWinsFieldByField() {
        let custom = ProfileValue(raw: ["displayName": "Alex R", "description": "Runs slowly."])
        #expect(EffectiveProfile.resolve(custom, session: session)
            == EffectiveProfile(hasCustom: true, handle: "alex.test", displayName: "Alex R", description: "Runs slowly.",
                                bskyAvatarUrl: "https://x/me.jpg"))
        let blob: JSONObject = ["$type": "blob", "ref": ["$link": "bafy"]]
        let pictures = EffectiveProfile.resolve(ProfileValue(raw: ["displayName": "", "avatar": .object(blob)]),
                                                session: ProfileSessionLite(displayName: "A", description: "From Bluesky."))
        #expect(pictures == EffectiveProfile(hasCustom: true, handle: "", displayName: "A", description: "From Bluesky.",
                                             avatarBlob: BlobRef(raw: blob)))
    }

    @Test func withoutARecord() {
        let bluesky = EffectiveProfile.resolve(nil, session: session)
        #expect(bluesky.displayName == "Alex Rivera" && !bluesky.hasCustom)
        #expect(EffectiveProfile.resolve(nil, session: ProfileSessionLite(handle: "alex.test")).displayName == "alex.test")
        #expect(!EffectiveProfile.resolve(ProfileValue(raw: [:]), session: session).hasCustom)
        #expect(EffectiveProfile.resolve(nil, session: nil)
            == EffectiveProfile(hasCustom: false, handle: "", displayName: "", description: ""))
        #expect(EffectiveProfile.displayNameMax == 64 && EffectiveProfile.bioMax == 256)
    }
}
