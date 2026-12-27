// What a group's page does (docs/ios/port/13-screens-social-you.md §6.6;
// `src/screens/groups/GroupPage.jsx`): it reads the group and its members, and
// adds people, names it, takes someone out and deletes it. Each write goes over
// the network at once, so offline a press says why instead. `GroupPage` has the
// words; `SpaceStore` says what failed.
//
//     GroupPageModel(cx, uri: uri).start()
//     model.openAdd()        // the sheet, or a toast saying why not

import Observation

@MainActor @Observable public final class GroupPageModel {
    /// Which sheet is up over the page.
    public enum Sheet: Sendable, Hashable, Identifiable {
        case add, name, confirm(GroupPage.Confirm)

        public var id: Self { self }
    }

    public let uri: String
    public let group: GroupModel
    public let people: PeopleNamesModel
    public var sheet: Sheet?
    /// Who Add people is picking.
    public let picker: PeoplePickerModel
    public private(set) var add = AddMembersState()
    public private(set) var name = NameGroupState()
    /// A member is being taken out, or the group deleted.
    public private(set) var isConfirming = false

    /// As it was when it was deleted: its page leaves showing it, not that it
    /// is gone.
    private var last: GroupRow?

    @ObservationIgnored private let cx: SocialContext

    public init(_ cx: SocialContext, uri: String) {
        self.cx = cx
        self.uri = uri
        let group = GroupModel(cx, uri: uri)
        self.group = group
        people = PeopleNamesModel(cx) { group.group?.memberList?.map(\.did) ?? [] }
        picker = PeoplePickerModel(cx, verb: .add)
    }

    public func start() {
        group.start()
        people.start()
    }

    public func stop() {
        group.stop()
        people.stop()
    }

    /// From a New group that stopped part way: whom it didn't add, waiting in
    /// Add people, and the name it couldn't give.
    public func take(waiting: [PickedPerson], name given: String?) {
        if let given, !given.isEmpty { name = NameGroupState(given) }
        let waiting = waiting.filter { !$0.did.isEmpty }
        guard isOwner, !waiting.isEmpty else { return }
        picker.hold(waiting)
        sheet = .add
    }

    // MARK: The head

    public var row: GroupRow? { group.group ?? last }
    public var authority: String? { SpaceURI.parse(uri)?.authority }
    public var isOwner: Bool { cx.store.did != nil && authority == cx.store.did }
    /// Still finding out whether it is one of yours.
    public var isWaiting: Bool { group.status == .idle || group.status == .checking }

    /// The name your own folder in it holds.
    private var descriptor: String? {
        guard isOwner else { return nil }
        return cx.store.folders.lazy.filter { [store = cx.store, uri] in store.spaceOf($0) == uri }
            .compactMap { Analytics.truthyString($0.value["name"]) }.first
    }

    /// What it is called, "" where it has no name.
    private var label: String { row.map { $0.name.isEmpty ? descriptor ?? "" : $0.name } ?? "" }
    public var title: String { GroupPage.name(row?.name ?? "", descriptor: descriptor) }
    public var isUnnamed: Bool {
        GroupPage.unnamed(owner: isOwner, label: row?.name ?? "", descriptor: descriptor, storeReady: cx.store.status == .ready)
    }

    // MARK: Its sheets

    private var online: Bool { cx.sync.online }
    private func waits(_ why: String) { cx.toasts.push(why, .info) }

    public func openAdd() {
        guard online else { return waits(GroupPage.changeOffline) }
        sheet = .add
    }

    public func openName() {
        guard online else { return waits(NameGroupState.offline) }
        sheet = .name
    }

    public func openRemove(_ did: String, name: String) {
        guard online else { return waits(GroupPage.changeOffline) }
        sheet = .confirm(.remove(did: did, name: name))
    }

    public func openDelete() {
        guard online else { return waits(GroupPage.deleteOffline) }
        // Yours in it go with it.
        let mine = SpacesView.trackersInSpace(cx.store.trackers, space: uri, spaceOf: cx.store.spaceOf)
            .map { (name: $0.value["name"]?.stringValue, entries: cx.store.entries(for: $0.uri).count) }
        sheet = .confirm(.delete(SpacesView.deleteGroupWords(trackers: mine)))
    }

    // MARK: Adding people

    public var addTitle: String { AddMembersState.title(label) }
    /// Offline with someone picked: the button waits, and a line says why.
    public var addWaits: Bool { !online && !picker.state.chosen.isEmpty }

    /// Adds them one at a time. Whoever goes in, the sheet closes.
    public func sendPeople() async {
        add.pick(picker.state.chosen)
        switch add.send(online: online) {
        case .ignored: return
        case .offline: waits(AddMembersState.offline)
        case .add(let dids):
            let ticket = cx.ticket
            var added: [String] = []
            for did in dids {
                if await cx.spaces.addMember(uri, did: did) { added.append(did) }
                // The rest aren't another account's to add.
                guard cx.holds(ticket) else { return add = AddMembersState() }
            }
            let words = add.added(added, group: label)
            if !words.isEmpty { cx.toasts.push(words, .success) }
            if sheet == .add { sheet = nil }
        }
    }

    /// The picks go with the sheet, however it closed.
    public func forgetPeople() {
        picker.hold([])
        picker.type("")
    }

    /// Nobody who is in it already is offered.
    public func membersChanged() { picker.exclude = Set(row?.memberList?.map(\.did) ?? []) }

    // MARK: Naming it

    public var typedName: String {
        get { name.name }
        set { if newValue != name.name { name.edit(newValue) } }
    }
    public var nameWaits: Bool { !online }

    /// False where there is nothing to save: focus goes to the field.
    public func saveName() async -> Bool {
        switch name.save(online: online) {
        case .ignored: break
        case .fix: return false
        case .offline: waits(NameGroupState.offline)
        case .save(let clean):
            let isSaved = await cx.spaces.nameGroup(uri, name: clean)
            name.done()
            if isSaved {
                cx.toasts.push(NameGroupState.savedToast(clean), .success)
                if sheet == .name { sheet = nil }
            }
        }
        return true
    }

    // MARK: Removing and deleting

    public var confirmWaits: Bool { !online }

    /// True once the group is gone, and its page with it.
    public func carryOut(_ confirm: GroupPage.Confirm) async -> Bool {
        guard !isConfirming else { return false }
        guard online else {
            waits(confirm.offline)
            return false
        }
        isConfirming = true
        defer { isConfirming = false }
        // Its name goes with it.
        let group = title
        switch confirm {
        case .remove(let did, _):
            if await cx.spaces.removeMember(uri, did: did) { cx.toasts.push(confirm.done(group), .success) }
        case .delete:
            // One that stays keeps the question up, to try again.
            last = row
            guard await cx.spaces.deleteGroup(uri) else {
                last = nil
                return false
            }
            cx.toasts.push(confirm.done(group), .success)
        }
        if sheet == .confirm(confirm) { sheet = nil }
        if case .delete = confirm { return true }
        return false
    }
}
