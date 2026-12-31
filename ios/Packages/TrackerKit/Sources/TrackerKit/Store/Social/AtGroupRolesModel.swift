// A group's roles, and the editor of one, in the same sheet (docs/ios/port/
// 13-screens-social-you.md §6.10; `GroupAdminSheets.jsx#RoleListSheet`,
// `RoleEditorSheet`).
//
// What a role may be let do is what this account could give away itself. The
// group's host says that where it can; it is asked as the sheet opens, and
// until it has answered nothing can be ticked.

import Observation

@MainActor @Observable public final class AtGroupRolesModel: AtGroupSheetModel {
    /// Which of the two the sheet shows.
    public enum Page: Sendable, Hashable {
        case list
        /// nil: a new one.
        case editor(role: String?)
    }

    public let desk: AtGroupDesk
    /// The write on its way takes the role away.
    public private(set) var isRemoving = false
    private var asked: Page = .list
    private var draft = AtGroupRoleDraft()
    /// The draft as its editor opened.
    @ObservationIgnored private var opened = AtGroupRoleDraft()
    private var tried = false
    /// Counts the editors opened: a save closes only the one it was made in.
    @ObservationIgnored private var turn = 0

    public init(_ cx: SocialContext, group: String) {
        desk = AtGroupDesk(cx, group, offers: { $1.editRoles || $1.assignRoles })
    }

    public func start() {
        desk.start()
        // One that didn't answer may by now.
        if !hasHeard { Task { [desk] in await desk.cx.groups.loadDetail(desk.group) } }
    }

    private var hasHeard: Bool {
        if case .says = desk.entry?.detail { true } else { false }
    }

    // MARK: The list

    /// The editor, while its role is there and is this account's to change.
    public var page: Page {
        guard case .editor(let id) = asked else { return .list }
        return id.map { role($0) != nil && desk.abilities.canEditRole($0) } ?? desk.abilities.editRoles ? asked : .list
    }

    private func role(_ id: String) -> AtGroupRole? { desk.roster?.role(id) }
    /// The one being changed; nil for a new one.
    private var role: AtGroupRole? {
        if case .editor(let id?) = page { role(id) } else { nil }
    }

    public var words: AtGroupSheet {
        page == .list ? AtGroupSheet(AtGroupAdmin.rolesTitle, go: AtGroupAdmin.newRole) : AtGroupAdmin.roleEditor(role)
    }

    public var rows: [AtGroupAdmin.RoleRow] { AtGroupAdmin.roleRows(desk.roster, abilities: desk.abilities) }
    /// Under them, where some can't be changed; nil for none.
    public var note: String? { rows.contains { !$0.isEditable } ? AtGroupAdmin.someRolesEditable : nil }
    public var canMake: Bool { desk.abilities.editRoles }

    /// Opens the editor: nil for a new role. Nothing for one that isn't theirs
    /// to change.
    public func open(_ id: String?) {
        guard id.map(desk.abilities.canEditRole) ?? canMake else { return }
        turn += 1
        draft = AtGroupAdmin.roleDraft(id.flatMap(role))
        opened = draft
        tried = false
        asked = .editor(role: id)
    }

    /// To the list, with nothing kept.
    public func back() { asked = .list }

    // MARK: The editor

    public var name: String {
        get { draft.displayName }
        set { if newValue != draft.displayName { draft.displayName = newValue } }
    }
    public var about: String {
        get { draft.description }
        set { if newValue != draft.description { draft.description = newValue } }
    }
    public var isDefault: Bool {
        get { draft.isDefault }
        set { if newValue != draft.isDefault { draft.isDefault = newValue } }
    }

    private var isNew: Bool { page == .editor(role: nil) }
    private var problem: AtGroupProblem? { AtGroups.roleProblem(draft, roster: desk.roster, isNew: isNew) }
    /// Under the name, once Save was pressed.
    public var nameError: String? { tried ? problem?.message : nil }
    /// Under a new one's name: the id it makes.
    public var nameHint: String? { isNew ? AtGroupAdmin.roleHint(draft.displayName) : nil }

    /// What the host says this account may give, or its own roles where the
    /// host doesn't say; nil until it was asked.
    private var grantable: [AtGroupCapability.ID]? {
        switch desk.entry?.detail {
        case .says(let detail): AtGroups.grantable(roster: desk.roster, did: desk.cx.store.did, hostSays: detail.grantable)
        case .silent: AtGroups.grantable(roster: desk.roster, did: desk.cx.store.did, hostSays: nil)
        case .unread, nil: nil
        }
    }

    /// The host hasn't said yet: what it can do waits, under
    /// `AtGroupAdmin.settingsLoading`.
    public var isAsking: Bool { grantable == nil }

    public struct CapabilityBox: Sendable, Hashable, Identifiable {
        public var id: AtGroupCapability.ID
        public var label: String
        /// "" for none.
        public var note: String
        public var isOn: Bool
        public var isOpen: Bool

        public init(id: AtGroupCapability.ID, label: String, note: String, isOn: Bool, isOpen: Bool) {
            self.id = id
            self.label = label
            self.note = note
            self.isOn = isOn
            self.isOpen = isOpen
        }
    }

    /// What it can do.
    public var capabilities: [CapabilityBox] {
        let grantable = grantable ?? []
        return AtGroupCapability.all.map {
            CapabilityBox(id: $0.id, label: $0.label, note: $0.sub ?? "", isOn: draft.capabilities.contains($0.id), isOpen: grantable.contains($0.id))
        }
    }

    public func set(_ capability: AtGroupCapability.ID, on: Bool) {
        if grantable?.contains(capability) == true { draft.set(capability, on: on) }
    }

    /// Under those, where it has permissions this app doesn't name; nil for none.
    public var others: String? { AtGroupAdmin.otherPermissions(draft.other.count) }

    private static let every = "*"

    /// Which roles it can give: `*`, every one, first where this account can
    /// give them all, and with that ticked nothing else. Empty where it can
    /// give none, and the list isn't drawn.
    public var gives: [AtGroupRoleBox] {
        let assignable = desk.abilities.assignable, words = AtGroupAdmin.everyRole
        let all = assignable == .all ? [AtGroupRoleBox(id: Self.every, label: words.label, note: words.sub, isOn: draft.givesEvery)] : []
        guard !draft.givesEvery else { return all }
        return all + AtGroupAdmin.giveable(desk.roster, assignable: assignable, role: role?.id).map {
            AtGroupRoleBox(id: $0.id, label: $0.name, isOn: draft.canAssign.contains($0.id))
        }
    }

    public func setGives(_ role: String, on: Bool) {
        if gives.contains(where: { $0.id == role }) { draft.setGives(role, on: on) }
    }

    /// Remove this role shows: never for a new one, nor `member`.
    public var hasRemove: Bool { role.map { $0.id != AtGrp.memberRole } ?? false }
    /// Why it can't go yet, under the button; nil where it can.
    public var removeProblem: String? { role.flatMap { AtGroups.roleDeleteProblem(desk.roster, role: $0.id) } }

    // MARK: What the buttons do

    /// Makes the role, or saves it, and is back at the list.
    public func save() async -> AtGroupSheetNext {
        guard page != .list, !isSaving else { return .stay }
        if let problem {
            tried = true
            return .fix(problem.field)
        }
        let id = role?.id ?? AtGroups.roleId(from: draft.displayName), draft = draft, opened = isNew ? nil : opened, turn = turn
        let isSaved = await desk.save(AtGroupAdmin.roleSaved(draft.displayName, isNew: isNew)) {
            await desk.cx.groups.saveRole(desk.group, id: id, draft, from: opened)
        }
        if isSaved, turn == self.turn { back() }
        return .stay
    }

    /// Takes the role away, and is back at the list.
    public func remove() async {
        guard let role, hasRemove, removeProblem == nil, !isSaving else { return }
        isRemoving = true
        defer { isRemoving = false }
        let turn = turn
        let isGone = await desk.save(AtGroupAdmin.gone(role.name)) { await desk.cx.groups.removeRole(desk.group, id: role.id) }
        if isGone, turn == self.turn { back() }
    }
}
