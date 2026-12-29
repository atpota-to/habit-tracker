// The sheets over a group's page that change one thing (docs/ios/port/
// 13-screens-social-you.md §6.10; `src/screens/groups/AtGroupPage.jsx` and
// `GroupAdminSheets.jsx`): its details, who can join, who sees it, who finds
// it, who takes part in tracking, and a member's roles. Roles, rules and
// invites have files of their own, asking to join is `AtGroupPageModel`'s, and
// `AtGroupAdmin` has the words.
//
// Each opens on what the group says now. Until that is read nothing is chosen
// and nothing saves, and what was changed here is kept apart from it, so a
// read that lands late never undoes an edit.

import Observation

/// Its name, picture, about and website.
@MainActor @Observable public final class AtGroupDetailsModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    /// A new picture, picked and ready to send.
    public private(set) var picture: (any PreparedImage)?
    /// A picked picture is being made ready, so Save waits.
    public private(set) var isPreparing = false
    private var edited: AtGroupAdmin.DetailsDraft?
    /// What it said when the first of it was changed.
    @ObservationIgnored private var opened: AtGroupAdmin.DetailsDraft?
    private var tried = false
    @ObservationIgnored private var picks = 0

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.editProfile }, holds: { $0.profile != nil }, ask: { await cx.groups.loadProfile(group) != nil })
    }

    public var words: AtGroupSheet { AtGroupAdmin.details }

    public var draft: AtGroupAdmin.DetailsDraft {
        get { edited ?? AtGroupAdmin.DetailsDraft(desk.entry?.profile?.about) }
        set {
            guard newValue != draft else { return }
            opened = opened ?? draft
            edited = newValue
        }
    }

    /// Under each field, once Save was pressed.
    public var nameError: String? { tried ? draft.nameProblem : nil }
    public var websiteError: String? { tried ? draft.websiteProblem : nil }

    /// The picture it has now, for the group's face where none is picked.
    public var avatarCid: String? { desk.entry?.profile?.avatarCid }
    public var pictureLabel: String { AtGroupAdmin.pictureLabel(has: picture != nil || avatarCid != nil) }

    /// Takes a picked picture once `prepare` has made it ready; the last one
    /// picked counts. It throws what `prepare` did, for whoever picks to say.
    public func pick(_ prepare: () async throws -> any PreparedImage) async throws {
        picks += 1
        let pick = picks
        isPreparing = true
        defer { if pick == picks { isPreparing = false } }
        do {
            let ready = try await prepare()
            if pick == picks { picture = ready }
        } catch {
            if pick == picks { throw error }
        }
    }

    public var canSave: Bool { phase == .ready && !isPreparing }

    public func save() async -> AtGroupSheetNext {
        guard canSave, !isSaving else { return .stay }
        if let problem = draft.problem {
            tried = true
            return .fix(problem.field)
        }
        // With its details gone (`AtGroupAdmin.detailsGone`), all of these are new.
        let before = desk.entry?.profile?.about == nil ? AtGroupAdmin.DetailsDraft() : opened ?? draft
        let patch = draft.patch(from: before), picture = picture
        return await desk.save(AtGroupAdmin.detailsSaved) { await desk.cx.groups.saveProfile(desk.group, patch, picture: picture) } ? .close : .stay
    }
}

/// Who can join.
@MainActor @Observable public final class AtGroupJoinPolicyModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    private var picked: AtGroupJoinPolicy?

    public init(_ cx: SocialContext, group: String) {
        // How people join comes with the profile.
        desk = AtGroupDesk(cx, group, offers: { $1.editJoinPolicy }, holds: { $0.profile != nil }, ask: { await cx.groups.loadProfile(group) != nil })
    }

    public var words: AtGroupSheet { AtGroupAdmin.joinPolicy }
    private var current: String? { desk.entry?.profile?.config?.joinPolicy }

    /// nil until it is read, and for a way to join this app doesn't know.
    public var chosen: AtGroupJoinPolicy? {
        phase == .ready ? picked ?? AtGroupAdmin.startPolicy(current) : nil
    }
    public func pick(_ policy: AtGroupJoinPolicy) { picked = policy }

    public var canSave: Bool { AtGroupAdmin.canSave(chosen, over: current) }

    public func save() async -> AtGroupSheetNext {
        guard canSave, let chosen else { return .stay }
        return await desk.save(AtGroupAdmin.policySaved(chosen)) { await desk.cx.groups.setJoinPolicy(desk.group, chosen) } ? .close : .stay
    }
}

/// Who can see its name and about.
@MainActor @Observable public final class AtGroupVisibilityModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    private var picked: AtGroupAdmin.Visibility?

    public init(_ cx: SocialContext, group: String) {
        let space = AtGroups.metaSpace(of: group) ?? ""
        desk = AtGroupDesk(cx, group, offers: { $1.editVisibility }, holds: { $0.policies[space] != nil },
                           ask: { await cx.groups.loadPolicy(group, space: space, quiet: true) != nil })
    }

    public var words: AtGroupSheet { AtGroupAdmin.visibility }
    private var current: AtGroupAdmin.Visibility? {
        AtGroups.metaSpace(of: desk.group).flatMap { desk.entry?.policies[$0] }.map { .init(publicRead: $0.publicRead) }
    }

    /// nil until it is read.
    public var chosen: AtGroupAdmin.Visibility? { current.map { picked ?? $0 } }
    public func pick(_ visibility: AtGroupAdmin.Visibility) { picked = visibility }

    public var canSave: Bool { chosen != current }

    public func save() async -> AtGroupSheetNext {
        guard canSave, let chosen else { return .stay }
        return await desk.save(chosen.saved) { await desk.cx.groups.setProfilePublic(desk.group, chosen.publicRead) } ? .close : .stay
    }
}

/// Whether apps can find it.
@MainActor @Observable public final class AtGroupListingModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    private var picked: AtGroupAdmin.Listing?

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.editVisibility }, holds: { $0.isListed != nil }, ask: { await cx.groups.loadListed(group) != nil })
    }

    public var words: AtGroupSheet { AtGroupAdmin.listing }
    private var current: AtGroupAdmin.Listing? { desk.entry?.isListed.map(AtGroupAdmin.Listing.init) }

    /// nil until it is read.
    public var chosen: AtGroupAdmin.Listing? { current.map { picked ?? $0 } }
    public func pick(_ listing: AtGroupAdmin.Listing) { picked = listing }

    /// Under the choice, where listing it wouldn't show it yet.
    public var note: String? {
        chosen?.note(publicRead: AtGroups.metaSpace(of: desk.group).flatMap { desk.entry?.policies[$0]?.publicRead })
    }

    public var canSave: Bool { chosen != current }

    public func save() async -> AtGroupSheetNext {
        guard canSave, let chosen else { return .stay }
        return await desk.save(chosen.saved) { await desk.cx.groups.setListed(desk.group, chosen.isListed) } ? .close : .stay
    }
}

/// A role as one of a list of checkboxes.
public struct AtGroupRoleBox: Sendable, Hashable, Identifiable {
    public var id: String
    public var label: String
    /// "" for none.
    public var note: String
    public var isOn: Bool
    /// It can be ticked and unticked.
    public var isOpen: Bool

    public init(id: String, label: String, note: String = "", isOn: Bool, isOpen: Bool = true) {
        self.id = id
        self.label = label
        self.note = note
        self.isOn = isOn
        self.isOpen = isOpen
    }
}

/// Which roles take part in its tracking.
@MainActor @Observable public final class AtGroupTrackingModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    /// The boxes changed here, as they were left.
    private var ticks: [String: Bool] = [:]

    public init(_ cx: SocialContext, group: String) {
        func policy(_ entry: AtGroupEntry) -> AtGroupPolicy? { entry.trackerSpace.flatMap { entry.policies[$0] } }
        desk = AtGroupDesk(cx, group, offers: { $1.configureTracking && $0.trackerSpace != nil }, holds: { policy($0) != nil }, ask: {
            guard let space = cx.groups.groups[group]?.trackerSpace else { return false }
            return await cx.groups.loadPolicy(group, space: space, quiet: true) != nil
        })
    }

    public var words: AtGroupSheet { AtGroupAdmin.tracking }
    private var space: String? { desk.entry?.trackerSpace }
    private var current: [String]? { space.flatMap { desk.entry?.policies[$0]?.rolesTakingPart } }
    private var chosen: [String] {
        let current = current ?? []
        return current.filter { ticks[$0] != false } + ticks.filter { $0.value && !current.contains($0.key) }.keys.sorted()
    }

    /// Every role of the group; none until who takes part is read.
    public var boxes: [AtGroupRoleBox] {
        guard current != nil else { return [] }
        return (desk.roster?.roles ?? []).map {
            AtGroupRoleBox(id: $0.id, label: $0.name, note: AtGroupAdmin.trackingRoleNote($0.id), isOn: chosen.contains($0.id))
        }
    }

    public func set(_ role: String, on: Bool) {
        if current != nil { ticks[role] = on }
    }

    public var canSave: Bool { current.map { AtGroupAdmin.trackingChanged(chosen, from: $0) } ?? false }

    public func save() async -> AtGroupSheetNext {
        guard canSave, !isSaving, let space, let current else { return .stay }
        // By the boxes: a role the group has let go of may still be in the list.
        guard boxes.contains(where: \.isOn) else {
            desk.say(AtGroupAdmin.trackingNobody)
            return .stay
        }
        let roles = chosen
        return await desk.save(AtGroupAdmin.trackingSaved) { await desk.cx.groups.setTrackingRoles(desk.group, space: space, roles, from: current) } ? .close : .stay
    }
}

/// One member's roles.
@MainActor @Observable public final class AtGroupMemberRolesModel: AtGroupSheetModel {
    public let desk: AtGroupDesk
    public let did: String
    /// Theirs, as their row says it.
    public let name: String
    private var edited: AtGroupAdmin.MemberRolesDraft?

    public init(_ cx: SocialContext, group: String, did: String, name: String) {
        self.did = did
        self.name = name
        // It closes where they leave, too.
        desk = AtGroupDesk(cx, group, offers: { $1.assignRoles && $0.roster?.member(did) != nil })
    }

    public var words: AtGroupSheet { AtGroupAdmin.memberRoles(name) }
    private var draft: AtGroupAdmin.MemberRolesDraft? {
        edited ?? desk.roster?.member(did).map(AtGroupAdmin.MemberRolesDraft.init)
    }

    /// Every role but `member`, each open only where you may give it.
    public var boxes: [AtGroupRoleBox] {
        let picked = draft?.picked ?? [], assignable = desk.abilities.assignable
        return AtGroupAdmin.MemberRolesDraft.offered(desk.roster).map {
            AtGroupRoleBox(id: $0.id, label: $0.name, note: $0.description, isOn: picked.contains($0.id), isOpen: assignable.contains($0.id))
        }
    }

    /// Under them, where some aren't yours to give; nil for none.
    public var note: String? {
        AtGroupAdmin.MemberRolesDraft.isLimited(desk.roster, assignable: desk.abilities.assignable) ? AtGroupAdmin.someRolesOnly : nil
    }

    public func set(_ role: String, on: Bool) {
        guard var draft, desk.abilities.assignable.contains(role) else { return }
        draft.set(role, on: on)
        edited = draft
    }

    public var canSave: Bool { draft?.canSave(in: desk.roster, assignable: desk.abilities.assignable) ?? false }

    public func save() async -> AtGroupSheetNext {
        guard canSave, let draft else { return .stay }
        let roles = draft.roles(in: desk.roster)
        return await desk.save(AtGroupAdmin.memberRolesSaved(name)) { await desk.cx.groups.setRoles(desk.group, did, roles, from: draft.from) } ? .close : .stay
    }
}
