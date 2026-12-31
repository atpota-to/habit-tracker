// The Atmosphere Groups' screens over a `GroupBackend`, in a `SocialWorld`
// whose account runs the Crew with blair in it
// (docs/ios/port/13-screens-social-you.md §6.10). A helper, not a suite.
//
//     let at = try await AtGroupPageRig.open()
//     let page = await at.page()                       // the Crew's, opened by its handle
//     await page.press()
//     #expect(at.said == ["success You’re in Walkers."])

import Foundation
import Testing
@testable import TrackerKit

@MainActor final class AtGroupPageRig {
    nonisolated static let me = StoreVectors.me, crew = GroupBackend.crew, walkers = GroupBackend.walkers
    nonisolated static let alex = GroupBackend.alex, blair = GroupBackend.blair, casey = GroupBackend.casey
    /// Where the Crew keeps its trackers, once it has somewhere.
    nonisolated static let tracking = "at:space/\(crew)/\(AtGrp.trackerSpaceType)/3kcrew"

    let rig: GroupStoreRig
    let social: SocialWorld

    var cx: SocialContext { social.cx }
    var groups: AtGroupStore { rig.store }
    var backend: GroupBackend { rig.backend }
    /// What the pages said, then what the store said of what failed.
    var said: [String] { social.world.toasts.toasts.map { "\($0.kind) \($0.message)" } }
    var refusals: [String] { rig.messages }

    private init(_ rig: GroupStoreRig, _ social: SocialWorld) {
        self.rig = rig
        self.social = social
    }

    /// The Crew with `me` in it by `roles`, none of them for someone outside it.
    nonisolated static func crew(_ roles: [String] = ["member", "admin"], unconfirmed: Bool = false, tracking: Bool = false) -> GroupBackend {
        let backend = GroupBackend()
        let members = [me: roles, blair: ["member"]].filter { !$0.value.isEmpty }
        backend.add(crew, "crew.groups.test", "The Crew", .approval, members: members, unconfirmed: unconfirmed ? [me] : [])
        backend.edit { state in
            for did in [alex] + (roles.isEmpty ? [me] : []) {
                state.delete(AtGroups.membersSpace(of: crew)!, crew, AtGrp.membership, did)
                state.delete(AtGroups.membersSpace(of: crew)!, did, AtGrp.confirmation, "self")
            }
            state.spaces[AtGroups.inbox(of: me)!] = [:]
            guard tracking else { return }
            state.spaces[Self.tracking] = [:]
            state.policies[Self.tracking] = AtGroupPolicy.trackerSpace.json
            state.put(["$type": .string(AtGrp.space), "space": .string(Self.tracking), "createdAt": .string(GroupBackend.now)],
                      AtGroups.membersSpace(of: crew)!, crew, AtGrp.space, "3kspace")
        }
        return backend
    }

    /// `signedIn`: as the Crew too.
    static func open(_ backend: GroupBackend = crew(), signedIn: Bool = false) async throws -> AtGroupPageRig {
        if signedIn { backend.approve(crew, as: me) }
        let rig = await GroupStoreRig.open(backend, as: me)
        rig.store.signIn = { group, did in
            backend.approve(group, as: did)
            return .signedIn
        }
        let social = try await SocialWorld(groups: rig.store)
        await social.world.signIn()
        social.net.answer("app.bsky.actor.getProfiles") { _ in
            ["profiles": [["did": .string(blair), "handle": "blair.test", "displayName": "Blair Reed"], ["did": .string(casey), "handle": "casey.test"]]]
        }
        // Said by the pages and lists that opened it before.
        rig.store.edit(crew) { $0.handle = "crew.groups.test" }
        return AtGroupPageRig(rig, social)
    }

    /// A group's page, opened and read.
    func page(_ ref: String = "crew.groups.test") async -> AtGroupPageModel {
        let page = AtGroupPageModel(cx, ref: ref)
        page.start()
        await settle()
        return page
    }

    func set(_ group: String = crew, _ change: (inout AtGroupEntry) -> Void) { rig.store.edit(group, change) }

    /// Forgets what was said and asked.
    func clear() {
        social.world.toasts.clear()
        rig.toasts.clear()
        _ = backend.takeCalls()
    }

    /// Another account is in, as a switch does it, every store letting go at
    /// once: alex's, who is in nothing here.
    func change() async {
        groups.reset()
        await social.change(to: Self.alex)
        await rig.leave(.switched, to: Self.alex, from: Self.me)
    }

    func settle() async {
        for _ in 0 ..< 2 {
            await rig.settle()
            await social.settle()
        }
    }
}
