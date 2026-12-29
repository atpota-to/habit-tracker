// The account goes while something of its groups is under way (docs/ios/port/
// 02-store.md §2.23a, §5.13a; 00-conventions.md C-258, C-292): switched, signed
// out, or its data being deleted, at each wait of each thing the store does or
// reads. Nothing is changed, kept or said for it after, under either account,
// and nothing more is asked for in its name.

import Foundation
import Testing
@testable import TrackerKit

@MainActor @Suite struct AtGroupLeavingTests {
    private typealias Deed = AtGroupDeed

    /// What must not move once the account has gone.
    private struct Still: Equatable {
        let shown: GroupStoreRig.Shown
        let messages: [String]
        let kept: [String?]

        @MainActor init(_ rig: GroupStoreRig) {
            (shown, messages, kept) = (rig.shown, rig.messages, [rig.kept(Deed.alex), rig.kept(Deed.blair)])
        }
    }

    @Test(arguments: AtGroupDeed.allCases, GroupStoreRig.Leaving.allCases)
    func atEachWait(_ deed: AtGroupDeed, _ why: GroupStoreRig.Leaving) async throws {
        let once = await Deed.open()
        #expect(await deed.run(once.store))
        let waits = deed == .discover ? 1 : once.backend.takeCalls().count
        try #require(waits > 0)
        for wait in 1 ... waits {
            let rig = await Deed.open(), backend = rig.backend
            let gate = deed == .discover ? backend.hold("declared") : backend.hold(nth: wait)
            let doing = Task { await deed.run(rig.store) }
            await rig.settle { gate.isWaiting }
            await rig.settle()
            await rig.leave(why)
            let before = Still(rig)
            #expect(before.kept[0] == nil || why != .signedOut)
            _ = backend.takeCalls()
            gate.open()
            let isDone = await doing.value
            await rig.settle()
            #expect(!isDone || deed.saysNothing, "wait \(wait)")
            #expect(Still(rig) == before, "wait \(wait)")
            let after = wait == 1 && why != .deleting ? [deed.ownSide].compactMap(\.self) : []
            #expect(backend.takeCalls().filter { $0.hasPrefix("alex ") } == after, "wait \(wait)")
        }
    }

    /// An account whose data is being deleted, and one that has gone.
    @Test(arguments: AtGroupDeed.allCases, [GroupStoreRig.Leaving.deleting, .signedOut])
    func nothingIsAsked(_ deed: AtGroupDeed, _ why: GroupStoreRig.Leaving) async {
        let rig = await Deed.open()
        await rig.leave(why)
        let before = Still(rig), asked = rig.rig.net.requests.count
        #expect(await !deed.run(rig.store) || deed.saysNothing)
        await rig.settle()
        #expect(Still(rig) == before && rig.rig.net.requests.count == asked)
    }

    /// A read that has more to ask: again, since something was changed while it
    /// was out, or for its next page.
    @Test(arguments: [AtGroupDeed.readTheRoster, .readTheProfile, .readTheRequests, .readTheSession, .readAPolicy, .readWhetherListed, .readTheInvitesSent],
          GroupStoreRig.Leaving.allCases)
    func askingAgain(_ deed: AtGroupDeed, _ why: GroupStoreRig.Leaving) async {
        for isPaged in deed == .readTheRequests ? [false, true] : [false] {
            let rig = await Deed.open(), backend = rig.backend
            if isPaged { backend.edit { $0.emptyPages = 2 } }
            let gate = backend.hold(nth: 1)
            let doing = Task { await deed.run(rig.store) }
            await rig.settle { gate.isWaiting }
            if !isPaged { #expect(await rig.store.revokeInvite(Deed.crew, uri: rig.store.groups[Deed.crew]?.sent?.first?.uri ?? "")) }
            await rig.settle()
            await rig.leave(why)
            let before = Still(rig)
            _ = backend.takeCalls()
            gate.open()
            #expect(await !doing.value)
            await rig.settle()
            #expect(Still(rig) == before && !backend.takeCalls().contains { $0.hasPrefix("alex ") }, "paged \(isPaged)")
        }
    }

    /// A page that finds the group let them in, and writes their side of it.
    @Test(arguments: GroupStoreRig.Leaving.allCases) func asItWritesAYes(_ why: GroupStoreRig.Leaving) async {
        let backend = Deed.world(), members = AtGroups.membersSpace(of: Deed.lido)!, rig = await Deed.open(backend)
        #expect(rig.store.asked[Deed.lido] != nil)
        let roster = backend.hold(AtGrp.role), yes = backend.hold("com.atproto.space.putRecord")
        let reading = Task { await rig.store.loadGroup(Deed.lido, force: true) }
        await rig.settle { roster.isWaiting }
        backend.edit { state in
            state.put(AtGroups.membershipRecord(roles: [], createdAt: GroupBackend.now), members, Deed.lido, AtGrp.membership, Deed.alex)
            state.groups[Deed.lido]?.requests = []
        }
        roster.open()
        await rig.settle { yes.isWaiting }
        #expect(yes.isWaiting)
        await rig.leave(why)
        let before = Still(rig)
        _ = backend.takeCalls()
        yes.open()
        await reading.value
        await rig.settle()
        #expect(Still(rig) == before && !backend.takeCalls().contains { $0.hasPrefix("alex ") })
    }

    /// Many groups are being read, a few at a time: the rest aren't asked for.
    @Test(arguments: GroupStoreRig.Leaving.allCases) func amongManyGroups(_ why: GroupStoreRig.Leaving) async {
        let backend = Deed.world()
        for n in 10 ..< 40 { backend.add("did:plc:g\(n)", "g\(n).groups.test", "Group \(n)", .open, members: [Deed.alex: ["member"]]) }
        let rig = await Deed.open(backend)
        rig.device.pass(3600)
        let gates = (0 ..< 200).map { _ in backend.hold(AtGrp.about) } + (0 ..< 200).map { _ in backend.hold(AtGrp.role) }
        let reading = Task { await rig.store.cameToFront() }
        await rig.settle()
        #expect(gates.contains { $0.isWaiting })
        await rig.leave(why)
        let before = Still(rig)
        _ = backend.takeCalls()
        for gate in gates { gate.open() }
        await reading.value
        await rig.settle()
        // The next account's own reads were held here too, so what shows is its.
        let now = Still(rig)
        #expect(now.kept[0] == before.kept[0] && now.messages == before.messages && (why == .switched || now == before))
        #expect(!backend.takeCalls().contains { $0.hasPrefix("alex ") })
    }

    /// The host's own page, in a sheet: the app may be in another account by
    /// the time it closes.
    @Test(arguments: GroupStoreRig.Leaving.allCases) func duringATripToItsHost(_ why: GroupStoreRig.Leaving) async {
        for end: AtGroupSignIn in [.signedIn, .refused("No"), .failed(XRPCError(status: 502, code: nil, message: "Down"))] {
            let rig = await Deed.open(), gate = FakeStoreServices.Gate()
            rig.store.signIn = { group, did in
                #expect(group == Deed.crew && did == Deed.alex)
                try? await gate.wait()
                return end
            }
            let doing = Task { await rig.store.signIn(asGroup: Deed.crew) }
            await rig.settle { gate.isWaiting }
            await rig.leave(why)
            let before = Still(rig)
            gate.open()
            #expect(await doing.value == .cancelled)
            await rig.settle()
            #expect(Still(rig) == before)
        }
    }

    /// Two in a row, back where it began: the first visit's answer is still not
    /// this one's.
    @Test func awayAndBack() async {
        let rig = await Deed.open(), gate = rig.backend.hold("com.atproto.space.putRecord")
        let doing = Task { await rig.store.saveProfile(Deed.crew, AtGroupAboutPatch(displayName: "Late")) }
        await rig.settle { gate.isWaiting }
        await rig.leave(.switched)
        await rig.leave(.switched, to: Deed.alex)
        rig.store.edit(Deed.crew) { $0.profile?.about?.displayName = "Here" }
        gate.open()
        #expect(await !doing.value)
        #expect(rig.store.groups[Deed.crew]?.profile?.about?.displayName == "Here" && rig.messages.isEmpty)
    }

    /// The account goes before it is known whether groups work at all.
    @Test(arguments: GroupStoreRig.Leaving.allCases) func beforeTheSpacesAnswer(_ why: GroupStoreRig.Leaving) async {
        let spaces = SpaceStore(), rig = await GroupStoreRig(GroupRig.signedIn(Deed.world()), spaces: spaces)
        spaces.update { $0.status = .checking }
        rig.store.start(did: Deed.alex)
        await rig.settle { rig.store.status == .waiting }
        if why == .switched {
            rig.store.reset()
            rig.store.start(did: Deed.blair)
        } else {
            await rig.leave(why)
        }
        spaces.update { $0.status = .ready; $0.supported = true }
        await rig.settle()
        #expect(!rig.backend.calls.contains { $0.did == Deed.alex })
        #expect(rig.store.mine.isEmpty)
    }
}
