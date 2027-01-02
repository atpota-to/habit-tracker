// Everything an `AtGroupStore` does and reads at the network, each as a test
// asks for it, in a world where all of it can be done. A helper, not a suite.

import Foundation
import Testing
@testable import TrackerKit

/// One thing asked of the store.
enum AtGroupDeed: String, CaseIterable, Sendable, CustomTestStringConvertible {
    // As the person.
    case joinAnOpenGroup, askToJoin, takeUpAnInvite, withdrawTheRequest, confirm, leave, declineAnInvite, startAGroup, deleteAGroup
    // As the group.
    case signOut, saveTheProfile, saveAPicture, changeWhoCanJoin, admit, deny, setRoles, remove, invite, revokeAnInvite
    case setUpTracking, saveARole, removeARole, saveARule, removeARule, orderTheRules, hideTheProfile, changeWhoTakesPart, list
    // Reads.
    case refresh, resolve, readTheProfile, readTheRoster, readTheGroup, readTheSession, readTheRequests, readTheDetail, readAPolicy
    case readWhetherListed, readTheInvitesSent, discover, readTheHost

    private static let first = Set<AtGroupDeed>([.refresh, .resolve, .readTheProfile, .readTheRoster, .readTheGroup, .readTheSession, .readTheRequests,
                                                 .readTheDetail, .readAPolicy, .readWhetherListed, .readTheInvitesSent, .discover, .readTheHost])
    static let reads = allCases.filter(first.contains)
    static let writes = allCases.filter { !first.contains($0) }

    var testDescription: String { rawValue }

    /// One whose method answers nothing: whether it was read is on the store.
    var saysNothing: Bool { [.refresh, .readTheGroup, .readTheDetail, .discover].contains(self) }
    /// An account's own side of a membership, written once the group's is: the
    /// second write goes whichever account the app is in by then.
    var ownSide: String? {
        switch self {
        case .joinAnOpenGroup, .takeUpAnInvite, .startAGroup: "alex proxy com.atproto.space.putRecord"
        case .leave: "alex proxy com.atproto.space.deleteRecord"
        default: nil
        }
    }

    static let alex = GroupBackend.alex, blair = GroupBackend.blair, casey = GroupBackend.casey
    static let crew = GroupBackend.crew, walkers = GroupBackend.walkers
    /// They decide who joins. The Hall let alex in, who hasn't confirmed; the Lido has a request of theirs waiting.
    static let club = "did:plc:club", hall = "did:plc:hall", lido = "did:plc:lido"
    static let meta = AtGroups.metaSpace(of: crew)!, members = AtGroups.membersSpace(of: crew)!
    static let tracking = "at:space/did:plc:crew/app.ethogram.group/3kcrew"

    /// Alex runs the Crew, signed in as it: someone waits, someone is invited,
    /// it has a role and three rules of its own.
    static func world() -> GroupBackend {
        let backend = GroupBackend()
        backend.add(club, "club.groups.test", "The Club", .approval, members: [:])
        backend.add(hall, "hall.groups.test", "The Hall", .approval, members: [alex: ["member"]], unconfirmed: [alex])
        backend.add(lido, "lido.groups.test", "The Lido", .approval, members: [:])
        backend.approve(crew, as: alex)
        backend.invite(alex, to: walkers, message: "Come along")
        backend.invite(casey, to: crew)
        backend.edit { state in
            state.groups[crew]?.requests = [["member": .string(casey), "createdAt": .string(GroupBackend.now)]]
            state.groups[lido]?.requests = [["member": .string(alex), "createdAt": .string(GroupBackend.now)]]
            state.put(["$type": .string(AtGrp.role), "displayName": "Captain", "permissions": [], "canAssign": []], members, crew, AtGrp.role, "captain")
            for (at, title) in ["Be kind", "Be on time", "Bring water"].enumerated() {
                state.put(["$type": .string(AtGrp.rule), "title": .string(title), "order": .int(at)], members, crew, AtGrp.rule, "3krule\(at)")
            }
        }
        return backend
    }

    /// The store in it, everything read, and the request at the Lido known here.
    @MainActor static func open(_ backend: GroupBackend = world()) async -> GroupStoreRig {
        let rig = await GroupStoreRig(GroupRig.signedIn(backend))
        rig.keep(#"{"asked":{"did:plc:lido":"2026-10-01T09:00:00.000Z"}}"#)
        rig.start(alex)
        await rig.settle { rig.store.groups[crew]?.requestsState == .ready }
        await rig.settle()
        await rig.store.loadRoster(crew)
        _ = await rig.store.loadInvitesSent(crew)
        _ = backend.takeCalls()
        return rig
    }

    /// Asks for it. Whether it was done, or read.
    @MainActor func run(_ store: AtGroupStore) async -> Bool {
        let crew = Self.crew, casey = Self.casey, blair = Self.blair
        switch self {
        case .joinAnOpenGroup: return await store.join(Self.walkers) == .admitted
        case .askToJoin: return await store.join(Self.club, message: "Hello") == .pending
        case .takeUpAnInvite: return await store.join(Self.walkers, invite: store.invites.first?.uri) == .admitted
        case .withdrawTheRequest: return await store.withdrawRequest(Self.lido)
        case .confirm: return await store.confirm(Self.hall)
        case .leave: return await store.leave(crew)
        case .declineAnInvite: return await store.declineInvite(Self.walkers)
        case .startAGroup:
            let end = await store.startGroup(address: "new", domain: "groups.test", name: "New", description: "", joinPolicy: .open, isProfilePublic: true)
            if case .made = end { return true } else { return false }
        case .deleteAGroup: return await store.deleteGroup(crew)
        case .signOut: return await store.signOut(ofGroup: crew)
        case .saveTheProfile: return await store.saveProfile(crew, AtGroupAboutPatch(displayName: "Crew"))
        case .saveAPicture: return await store.saveProfile(crew, AtGroupAboutPatch(displayName: "Crew"), picture: Picture())
        case .changeWhoCanJoin: return await store.setJoinPolicy(crew, .open)
        case .admit: return await store.admit(crew, casey)
        case .deny: return await store.deny(crew, casey)
        case .setRoles: return await store.setRoles(crew, blair, ["member", "captain"], from: ["member"])
        case .remove: return await store.remove(crew, blair)
        case .invite: return await store.invite(crew, [blair, casey], message: "Hello") == 2
        case .revokeAnInvite: return await store.revokeInvite(crew, uri: store.groups[crew]?.sent?.first?.uri ?? "")
        case .setUpTracking: return await store.setUpTracking(crew) != nil
        case .saveARole: return await store.saveRole(crew, id: "coach", AtGroupRoleDraft(displayName: "Coach"), from: nil)
        case .removeARole: return await store.removeRole(crew, id: "captain")
        case .saveARule: return await store.saveRule(crew, AtGroupRuleDraft(title: "Have fun"))
        case .removeARule: return await store.removeRule(crew, rkey: "3krule1")
        case .orderTheRules: return await store.setRuleOrder(crew, ["3krule1", "3krule2", "3krule0"])
        case .hideTheProfile: return await store.setProfilePublic(crew, false)
        case .changeWhoTakesPart: return await store.setTrackingRoles(crew, space: Self.members, ["captain"], from: ["member"])
        case .list: return await store.setListed(crew, true)
        case .refresh: return await { await store.refresh(); return store.invitesState == .ready }()
        case .resolve: return (try? await store.resolve("club.groups.test")) == Self.club
        case .readTheProfile: return await store.loadProfile(crew) != nil
        case .readTheRoster: return await store.loadRoster(crew) != nil
        case .readTheGroup: return await { await store.loadGroup(Self.lido, force: true); return true }()
        case .readTheSession: return await store.loadSession(crew) != nil
        case .readTheRequests: return await store.loadRequests(crew) != nil
        case .readTheDetail: return await { await store.loadDetail(crew); return ![nil, .unread].contains(store.groups[crew]?.detail) }()
        case .readAPolicy: return await store.loadPolicy(crew, space: Self.meta) != nil
        case .readWhetherListed: return await store.loadListed(crew) != nil
        case .readTheInvitesSent: return await store.loadInvitesSent(crew) != nil
        case .discover: return await { await store.loadDiscover(); return store.discover.state == .ready }()
        case .readTheHost: return await store.loadHost() != nil
        }
    }

    struct Picture: PreparedImage {
        var data = Data([1, 2, 3])
        var mimeType = "image/png"
    }
}
