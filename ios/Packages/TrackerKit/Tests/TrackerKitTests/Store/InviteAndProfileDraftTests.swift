// 13-screens-social-you.md §14, §15.3: who invited you and how many you have
// invited; and editing your profile, first run's step with it.

import Foundation
import Testing
@testable import TrackerKit

private let me = StoreVectors.me, mira = "did:plc:mira", bluesky = "app.bsky.actor.profile"
private let referrals = "trackerapp_referrals", getProfiles = "app.bsky.actor.getProfiles"

private struct Picture: PreparedImage {
    var data = Data(count: 12)
    var mimeType = "image/jpeg"
}

@MainActor struct InviteAndProfileDraftTests {
    // MARK: The question

    /// - Parameter unread: your own answer couldn't be read, so a yes asks for
    ///   it first.
    private func invited(_ social: SocialWorld, unread: Bool = false) async -> ReferralInviteModel {
        social.net.answer(getProfiles) { _ in ["profiles": [["did": .string(mira), "handle": "mira.test", "displayName": "Mira"]]] }
        social.world.device.kv.setString(mira, forKey: ReferralService.pendingRefKey)
        if unread { social.world.services.fail { $0.reads(.referral) ? StoreWorld.error(502) : nil } }
        await social.world.signIn()
        return ReferralInviteModel(social.cx, referrer: social.store.pendingReferrer)
    }

    @Test func yesAndFollowThem() async throws {
        let social = try await SocialWorld()
        let invite = await invited(social)
        // Only a DID is known: nobody to name, nobody to follow.
        #expect(invite.referrer?.did == mira && invite.name == nil && !invite.canFollow && invite.answer == nil)
        invite.start()
        await social.until { invite.name == "Mira" }
        #expect(invite.handle == "@mira.test" && invite.canFollow)
        invite.follow = true
        let said = await invite.yes()
        #expect(said == .init(answer: .yes, words: "Thanks. Mira gets the credit, and you’re following them."))
        #expect(social.store.referral?.value["referrer"] == .string(mira) && social.store.isFollowing(mira) && social.store.pendingReferrer == nil)
        // Answered once, wherever it is asked.
        let again = ReferralInviteModel(social.cx, referrer: invite.referrer)
        #expect(again.answer == .yes && again.words == said?.words && !again.canFollow)
        #expect(again.no() == said && social.store.referral != nil)
        invite.stop()
    }

    @Test func noWritesNothing() async throws {
        let social = try await SocialWorld()
        let invite = await invited(social)
        #expect(invite.no() == .init(answer: .no, words: "No problem. Nothing was saved."))
        #expect(social.store.referral == nil && social.store.pendingReferrer == nil && social.store.follows.isEmpty)
        #expect(await invite.yes()?.answer == .no)
        #expect(social.store.referral == nil)
    }

    @Test func oneThatCouldNotBeSavedIsAskedAgain() async throws {
        let social = try await SocialWorld()
        let invite = await invited(social, unread: true)
        let said = await invite.yes()
        #expect(said?.answer == nil && invite.answer == nil && invite.error == said?.words && invite.error.hasPrefix("Couldn’t save that"))
        #expect(!invite.isBusy && social.store.pendingReferrer != nil)
        social.world.services.answer()
        #expect(await invite.yes()?.answer == .yes)
        #expect(invite.error == "")
    }

    /// The account changed while yes was on its way: nothing is said or kept.
    @Test func yesForTheAccountLeft() async throws {
        let social = try await SocialWorld()
        let invite = await invited(social, unread: true)
        invite.follow = true
        social.world.services.answer()
        let gate = social.world.services.hold { $0.reads(.referral) }
        async let said = invite.yes()
        await social.until { gate.isWaiting }
        social.cx.accountLeft()
        social.store.reset()
        gate.open()
        #expect(await said == nil)
        #expect(invite.answer == nil && social.store.follows.isEmpty && social.cx.caches.referralInvites.answers.isEmpty)
    }

    @Test func nobodyInvitedYou() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let invite = ReferralInviteModel(social.cx, referrer: nil)
        invite.start()
        await social.settle()
        #expect(invite.name == nil && invite.handle == nil && !invite.canFollow && invite.words == "")
        #expect(await invite.yes() == nil && invite.no() == nil)
        #expect(social.net.asked(getProfiles).isEmpty)
        invite.stop()
    }

    // MARK: How many

    @Test func howManyYouInvited() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let stats = ReferralStatsModel(social.cx)
        #expect(stats.isLoading && stats.count == 0)
        stats.start()
        await social.until { !stats.isLoading }
        // A 0 with no level to prove the AppView is up is hedged.
        #expect(stats.count == 0 && stats.state == .unknown && stats.settled == 1)
        social.net.rows("trackerapp_levels", [["did": .string(me), "xp": 10]])
        stats.refresh()
        await social.until { stats.state == .live }
        #expect(stats.count == 0)
        social.net.rows(referrals, [["referrer_did": .string(me), "referrals": 3]])
        stats.refresh()
        await social.until { stats.count == 3 }
        social.net.fail(referrals)
        stats.refresh()
        await social.until { stats.hasFailed }
        #expect(stats.count == 0 && stats.state == .unknown && !stats.isLoading)
        social.net.mend(referrals)
        await social.set(online: false)
        #expect(!stats.isLoading)
        await social.set(online: true)
        await social.until { stats.count == 3 }
        await social.change(to: "did:plc:two")
        #expect(stats.count == 0 && !stats.hasFailed)
        stats.stop()

        let dark = try await SocialWorld(dark: true)
        await dark.world.signIn()
        let none = ReferralStatsModel(dark.cx)
        none.start()
        await dark.settle()
        #expect(none.state == .dark && !none.isLoading && !none.hasFailed && dark.net.count == 0)
        none.stop()
    }

    // MARK: Your profile

    @Test func aFieldLeftAloneFollowsTheRecord() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let draft = ProfileDraftModel(social.cx)
        #expect(draft.displayName == "Sam Reed" && draft.description == "" && !draft.isDirty)
        draft.description = "Runs"
        social.store.profile = StoreVectors.row("profile", "self", ["displayName": "Sam R", "description": "Saved"])
        #expect(draft.displayName == "Sam R" && draft.description == "Runs" && draft.isDirty)
        draft.description = "Saved"
        #expect(!draft.isDirty)
        // A clear goes back to Bluesky's.
        draft.displayName = "  "
        #expect(await draft.save())
        #expect(social.store.profile?.value["displayName"] == nil && social.store.profile?.value["description"] == "Saved")
        #expect(draft.displayName == "Sam Reed" && !draft.isDirty && social.world.messages == ["Profile saved"])
    }

    @Test func picturesGoUpFirst() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        social.store.profile = StoreVectors.row("profile", "self", ["displayName": "Sam", "banner": ["$type": "blob"]])
        let draft = ProfileDraftModel(social.cx)
        draft.avatar = .picked(Picture())
        draft.banner = .remove
        #expect(draft.isDirty && draft.hasNewPicture)
        social.repo.fail("uploadBlob", with: StoreWorld.error(500, "It didn’t go up"))
        #expect(await !draft.save())
        // Nothing half saved, and what was picked is still here.
        #expect(social.store.profile?.value["banner"] != nil && draft.hasNewPicture && !draft.isBusy)
        #expect(social.world.messages == ["It didn’t go up"])
        // One the host won't take comes with no words of its own.
        social.repo.fail("uploadBlob", with: XRPCError(status: 401, code: "SESSION_EXPIRED", message: ""))
        #expect(await !draft.save())
        #expect(social.world.messages.last == "Couldn’t save your profile. Try again.")
        #expect(await draft.save())
        #expect(social.store.profile?.value["avatar"]?.objectValue?["$type"] == "blob" && social.store.profile?.value["banner"] == nil && !draft.isDirty)
    }

    /// What A typed is never saved to B.
    @Test func aDraftIsOneAccounts() async throws {
        let social = try await SocialWorld()
        await social.world.signIn()
        let draft = ProfileDraftModel(social.cx)
        draft.displayName = "A’s name"
        draft.avatar = .picked(Picture())
        await social.change(to: "did:plc:two")
        #expect(!draft.isDirty && !draft.hasNewPicture && draft.displayName == "Sam Reed")
        await social.change(to: nil)
        #expect(await !draft.save())
    }

    @Test func importingBlueskys() async throws {
        let social = try await SocialWorld()
        social.world.host.put(["displayName": "Sam on Bluesky", "description": "Hi", "avatar": ["$type": "blob"]], did: me, collection: bluesky, rkey: "self")
        await social.world.signIn()
        let draft = ProfileDraftModel(social.cx)
        #expect(!draft.canImport)
        draft.start()
        await social.until { draft.canImport }
        #expect(await draft.importFromBluesky())
        #expect(draft.displayName == "Sam on Bluesky" && draft.description == "Hi" && !draft.canImport && !draft.isDirty)
        #expect(social.world.messages == ["Imported your Bluesky profile"])
        // Whoever is next has none.
        await social.change(to: "did:plc:two")
        #expect(!draft.canImport)
        #expect(await !draft.importFromBluesky())
        #expect(social.world.messages.contains("No Bluesky profile to import"))
        draft.stop()
    }

    /// One that couldn't be read is not "none": it says so, and is asked for
    /// again by hand and when the connection comes back. As
    /// `check-services.mjs`' "Edit profile: …" has it.
    @Test func blueskysThatDidntLoad() async throws {
        let social = try await SocialWorld()
        let services = social.world.services, away = StoreWorld.error(502)
        services.fail { $0.collection == bluesky ? away : nil }
        await social.world.signIn()
        let draft = ProfileDraftModel(social.cx)
        #expect(!draft.isBlueskyUnread && !draft.isLookingForBluesky)
        draft.start()
        #expect(draft.isLookingForBluesky)
        await social.until { draft.isBlueskyUnread }
        #expect(!draft.canImport && !draft.isLookingForBluesky)
        services.answer()
        social.world.host.put(["displayName": "Sam on Bluesky"], did: me, collection: bluesky, rkey: "self")
        draft.lookForBluesky()
        await social.until { draft.canImport }
        #expect(!draft.isBlueskyUnread && !draft.isLookingForBluesky)
        // Nor is importing one that can't be read "none to import".
        services.fail { $0.collection == bluesky ? away : nil }
        #expect(await !draft.importFromBluesky())
        #expect(social.world.messages == ["Couldn’t import. Try again."] && !draft.isBusy)
        draft.lookForBluesky()
        await social.until { draft.isBlueskyUnread }
        await social.set(online: false)
        services.answer()
        await social.settle()
        #expect(draft.isBlueskyUnread)
        await social.set(online: true)
        await social.until { draft.canImport }
        draft.stop()
    }

    // MARK: First run

    @Test func whatTheProfileStepWrites() async throws {
        let theirs: JSONObject = ["displayName": "B", "avatar": ["$type": "blob", "size": 1], "banner": ["$type": "blob", "size": 2]]
        func write(_ start: ProfileStart, _ words: ProfileWords, avatar: Picture? = nil, failing: Bool = false) async throws -> JSONObject? {
            let social = try await SocialWorld()
            await social.world.signIn()
            if failing { social.repo.fail("uploadBlob", with: StoreWorld.error(500)) }
            await ProfileDraftModel.commitOnboarding(social.cx, start: start, words: words, avatar: avatar, bluesky: theirs)
            return social.store.profile?.value
        }
        let words = ProfileWords(displayName: " Sam ", description: "")
        #expect(try await write(.sync, words) == nil)
        #expect(try await write(.fresh, ProfileWords()) == nil)
        let fresh = try await write(.fresh, words)
        #expect(fresh?["displayName"] == "Sam" && fresh?["description"] == nil && fresh?["avatar"] == nil && fresh?["banner"] == nil)
        let copied = try await write(.import, words)
        #expect(copied?["avatar"] == theirs["avatar"] && copied?["banner"] == theirs["banner"])
        let picked = try await write(.import, words, avatar: Picture())
        #expect(picked?["avatar"]?.objectValue?["$type"] == "blob" && picked?["avatar"] != theirs["avatar"] && picked?["banner"] == theirs["banner"])
        // A picture that can't be sent leaves the words.
        let failed = try await write(.fresh, words, avatar: Picture(), failing: true)
        #expect(failed?["displayName"] == "Sam" && failed?["avatar"] == nil)
    }
}
