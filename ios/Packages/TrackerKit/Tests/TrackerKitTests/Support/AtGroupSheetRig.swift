// A sheet over the Crew's page (docs/ios/port/13-screens-social-you.md §6.10):
// `AtGroupDeed`'s store, alex running the Crew and signed in as it, in a
// `SocialWorld` of alex's. A helper, not a suite.
//
//     let sheet = try await AtGroupSheetRig.open()
//     let model = AtGroupDetailsModel(sheet.cx, group: AtGroupDeed.crew)
//     #expect(await model.save() == .close && sheet.said == ["success The group’s details are saved."])

import Foundation
import Testing
@testable import TrackerKit

@MainActor final class AtGroupSheetRig {
    let rig: GroupStoreRig
    let social: SocialWorld

    var cx: SocialContext { social.cx }
    var backend: GroupBackend { rig.backend }
    var crew: AtGroupEntry? { rig.store.groups[AtGroupDeed.crew] }

    private init(_ rig: GroupStoreRig) async throws {
        self.rig = rig
        social = try await SocialWorld(groups: rig.store)
        await social.world.signIn(GroupBackend.alex)
        social.net.answer("app.bsky.actor.getProfiles") { _ in
            ["profiles": [["did": .string(GroupBackend.blair), "handle": "blair.test", "displayName": "Blair"],
                          ["did": .string(GroupBackend.casey), "handle": "casey.test", "displayName": "Casey"]]]
        }
    }

    static func open(_ backend: GroupBackend = AtGroupDeed.world()) async throws -> AtGroupSheetRig {
        try await AtGroupSheetRig(AtGroupDeed.open(backend))
    }

    /// The Crew with a tracker space, as `setUpTracking` leaves it, and alex
    /// let change who takes part, which being an admin isn't enough for.
    static func tracking(_ backend: GroupBackend = AtGroupDeed.world()) async throws -> AtGroupSheetRig {
        backend.edit { state in
            state.put(["$type": .string(AtGrp.role), "permissions": [.string(AtGrp.PermissionSet.admin), "space:*?manage=update"], "canAssign": ["*"]],
                      AtGroupDeed.members, AtGroupDeed.crew, AtGrp.role, "admin")
        }
        let sheet = try await open(backend)
        _ = await sheet.rig.store.setUpTracking(AtGroupDeed.crew)
        sheet.clear()
        return sheet
    }

    /// What the model said, and what the store said of a refusal.
    var said: [String] { social.cx.toasts.toasts.map { "\($0.kind) \($0.message)" } }
    var refusals: [String] { rig.messages }

    /// Forgets what was said and asked.
    func clear() {
        social.cx.toasts.clear()
        rig.toasts.clear()
        _ = backend.takeCalls()
    }

    func set(_ change: (inout AtGroupEntry) -> Void) { rig.store.edit(AtGroupDeed.crew, change) }

    /// Alex's account goes, and blair's is in. `halfway`: the store of groups
    /// hasn't heard yet, so what it was asked still comes back as done.
    func change(halfway: Bool = false) async {
        await social.change(to: GroupBackend.blair)
        if !halfway { await rig.leave(.switched) }
    }

    func settle() async {
        await rig.settle()
        await social.settle()
    }
}
