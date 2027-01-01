// An Atmosphere Group's page (docs/ios/port/13-screens-social-you.md §6.10;
// `src/screens/groups/AtGroupPage.jsx`, `src/hooks/useAtGroups.js#useAtGroup`,
// `#useTrackerSpaceGroup`): it finds the group, reads it, and says how you
// stand with it, what it is doing together, who is in it and what your roles
// let you change. `AtGroupStore` does each thing and says what failed;
// `AtGroupPage` has the words. The sheets that run the group have models of
// their own.
//
//     let model = AtGroupPageModel(cx, ref: "crew.groups.test")
//     model.start()
//     await model.press()        // Join, Ask to join, Confirm or Withdraw
//
// Every press goes over the network at once, so offline it says why instead.

import Foundation
import Observation

@MainActor @Observable public final class AtGroupPageModel {
    public enum Body: Sendable, Hashable {
        /// Groups don't work on this account.
        case off(hostLacksSpaces: Bool)
        /// Nothing has that name.
        case notFound
        /// Nobody could say who it is, which isn't that (C-294).
        case unreached
        /// The group, or what holds its place while it loads.
        case page
    }

    /// Which sheet is up over the page.
    public enum Sheet: Sendable, Hashable, Identifiable {
        /// Ask to join, with a message.
        case ask
        /// A row of Run the group, never `.setUp`: that one opens nothing.
        case run(AtGroupPage.RunRow.ID)
        case memberRoles(did: String, name: String)
        case confirm(AtGroupPage.Confirm)

        public var id: Self { self }
    }

    /// The one thing being done to how you stand with the group.
    public enum Doing: Sendable, Hashable { case join, turnDown, signIn, setUp, signOut }

    /// Someone waiting to join, while they are answered.
    public struct Answering: Sendable, Hashable {
        public var did: String
        public var isLettingIn: Bool
    }

    private enum LookUp: Equatable { case looking, found(String), missing, unreached }

    public let ref: String
    public var sheet: Sheet?
    /// Ask to join's, kept while the page is open.
    public var message = ""
    public private(set) var doing: Doing?
    public private(set) var answering: Answering?
    /// Leaving, taking someone out or deleting.
    public private(set) var isConfirming = false
    /// Finding out who `ref` is.
    public private(set) var isLooking = false
    private var lookUp: LookUp
    private var tries = 0
    /// As it was when it was left or deleted: its page goes showing it, not
    /// that you aren't in it.
    private var last: AtGroupEntry?

    @ObservationIgnored private let cx: SocialContext
    @ObservationIgnored private let watch = SocialWatch()
    @ObservationIgnored private let looks = LatestRead()
    @ObservationIgnored private lazy var people = PeopleNamesModel(cx) { [weak self] in self?.named ?? [] }

    /// `ref`: its handle or its DID.
    public init(_ cx: SocialContext, ref: String) {
        self.cx = cx
        let typed = JSText.trim(ref), ref = AtGroups.isDID(typed) ? typed : AtGroups.cleanRef(typed)
        self.ref = ref
        // One of yours is open at once by its handle, as its row was.
        lookUp = cx.groups.did(named: ref).map(LookUp.found) ?? .looking
    }

    // MARK: Reading it

    private struct Ask: Equatable { var account: String?, isOpen: Bool, tries: Int }
    private struct Read: Equatable { var of: String, account: String?, tries: Int }

    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] in
            self.map { Ask(account: $0.me, isOpen: ![.idle, .off].contains($0.cx.groups.status), tries: $0.tries) }
        }) { [weak self] ask in
            if ask?.isOpen == true { self?.find() }
        }
        // Whether you're signed in as it, where your roles run something.
        follow({ $0.manages && $0.entry?.session == nil ? $0.did : nil }) { [groups = cx.groups] did in await groups.loadSession(did) }
        follow({ $0.space }) { [cx] space in await cx.caches.groupChallenges.load(space, did: cx.store.did, force: true) }
        follow({ $0.mayAnswer ? $0.did : nil }) { [groups = cx.groups] did in
            guard let entry = groups.groups[did], entry.requests == nil, ![.loading, .refused].contains(entry.requestsState) else { return }
            await groups.loadRequests(did)
        }
        // What Run the group's rows say of who sees it and who finds it.
        follow({ $0.showsVisibility && $0.entry?.policies[AtGroups.metaSpace(of: $0.did) ?? ""] == nil ? $0.did : nil }) { [groups = cx.groups] did in
            if let space = AtGroups.metaSpace(of: did) { await groups.loadPolicy(did, space: space, quiet: true) }
        }
        follow({ $0.showsVisibility && $0.entry?.isListed == nil ? $0.did : nil }) { [groups = cx.groups] did in await groups.loadListed(did) }
        watch.follow({ [weak self] in self.map { $0.sheet.map($0.stays) ?? true } ?? true }) { [weak self] stays in
            if !stays { self?.sheet = nil }
        }
        watch.whenBackOnline(cx.sync) { [weak self] in
            if self?.hasFailed == true { self?.retry() }
        }
        people.start()
    }

    /// Reads something of the group each time `what` names it, and again on Try
    /// again.
    private func follow(_ what: @escaping @MainActor (AtGroupPageModel) -> String?, _ read: @escaping @MainActor (String) async -> Void) {
        watch.follow({ [weak self] in
            self.flatMap { me in what(me).map { Read(of: $0, account: me.me, tries: me.tries) } }
        }) { ask in
            if let ask { Task { await read(ask.of) } }
        }
    }

    public func stop() {
        watch.stop()
        looks.drop()
        isLooking = false
        people.stop()
    }

    /// Reads it all again.
    public func retry() { tries += 1 }

    private func find() {
        if case .found(let did) = lookUp { return read(did) }
        isLooking = true
        looks.run(cx, { [groups = cx.groups, ref] () -> LookUp in
            do { return try await groups.resolve(ref).map(LookUp.found) ?? .missing } catch { return .unreached }
        }) { [weak self] answer in
            guard let self else { return }
            isLooking = false
            lookUp = answer
            if case .found(let did) = answer { read(did) }
        }
    }

    private func read(_ did: String) {
        Task { [groups = cx.groups] in await groups.loadGroup(did, force: true) }
    }

    /// Something on the page couldn't be read.
    private var hasFailed: Bool {
        guard lookUp != .unreached else { return true }
        guard let entry else { return false }
        if case .list(_, _, .error) = challenges { return true }
        return [entry.profileState, entry.rosterState, entry.sessionState, entry.requestsState].contains(.error)
    }

    // MARK: The group

    private var me: String? { cx.store.did }
    private var online: Bool { cx.sync.online }

    /// nil until it is found.
    public var did: String? { if case .found(let did) = lookUp { did } else { nil } }

    public var entry: AtGroupEntry? { last ?? did.flatMap { cx.groups.groups[$0] } }

    public var body: Body {
        guard last == nil else { return .page }
        switch cx.groups.status {
        case .off: return .off(hostLacksSpaces: cx.groups.reason == .pds)
        // Nothing is known of this account's groups before the server has said
        // whether it can have any.
        case .idle: return online ? .page : .unreached
        case .waiting, .loading, .ready, .error: break
        }
        return switch lookUp {
        case .missing: .notFound
        case .unreached: .unreached
        case .looking, .found: .page
        }
    }

    // MARK: The head

    public enum Head: Sendable, Hashable { case loading, failed, ready }

    /// What it says about itself. One only its members see is `.ready`.
    public var head: Head {
        guard let entry else { return .loading }
        guard entry.profile == nil else { return .ready }
        return switch entry.profileState {
        case .idle, .loading: .loading
        case .error, .refused: .failed
        case .ready, .closed: .ready
        }
    }

    /// What is being waited for while `head` loads.
    public var loadingLabel: String { did == nil ? AtGroupPage.finding : AtGroupPage.loading }

    /// Its own, else its handle, else "A group".
    public var name: String { AtGroups.name(entry?.profile, handle: handle) }
    /// Without the "@"; nil while only its DID is known.
    public var handle: String? { AtGroupPage.handle(entry?.handle, ref: ref) }

    public var title: String {
        switch body {
        case .off: AtGroupPage.offTitle
        case .notFound: AtGroupPage.missingTitle
        case .unreached: name
        case .page: head == .loading ? AtGroupPage.loadingTitle : name
        }
    }

    /// nil where there is no group to say it of.
    public var kicker: String? {
        guard body == .page, head != .loading else { return nil }
        return AtGroupPage.kicker(members: entry?.memberCount, joinPolicy: joinPolicy)
    }

    /// Its picture (`AtGroupPictures`); nil for none.
    public var avatarCid: String? { entry?.profile?.avatarCid }

    /// What it says about itself, or that only its members see it; "" for nothing.
    public var about: String {
        if let words = entry?.profile?.about?.description, !words.isEmpty { return words }
        return entry?.profileState == .closed ? AtGroupPage.profileClosed : ""
    }

    /// Its website, as it prints and as it opens; nil for none.
    public var site: (words: String, url: URL)? {
        guard let address = entry?.profile?.about?.website, let url = URL(string: address) else { return nil }
        return (AtGroupPage.site(address), url)
    }

    private var joinPolicy: String? { entry?.profile?.config?.joinPolicy }

    /// How people join it, said to its members; "" where that isn't known.
    public var policyLabel: String { standing.countsAsMember ? AtGroups.joinPolicyLabel(joinPolicy) : "" }

    // MARK: How you stand with it

    public var invite: AtGroupInvite? { did.flatMap { did in cx.groups.invites.first { $0.group == did } } }

    /// One of yours, as far as anyone has said. Its host answers someone it put
    /// out as if the roster weren't there.
    private var isMine: Bool { did.map(cx.groups.mine.contains) == true && entry?.rosterState != .closed }

    public var standing: AtGroupPage.Standing {
        AtGroupPage.Standing(mine: isMine, roster: entry?.roster, did: me, pending: did.flatMap { cx.groups.asked[$0] } != nil,
                             invited: invite != nil, joinPolicy: joinPolicy)
    }

    /// The button and the line under it. Neither stands before there is a group
    /// to press it for.
    public var showsJoin: Bool { did != nil && head != .loading && !standing.isMember && standing != .reading }

    /// You joined, and the read that takes the button away hasn't begun: the list
    /// it had was closed to you.
    public var isComingIn: Bool { showsJoin && standing.press == .join && did.map(cx.groups.mine.contains) == true }

    /// "" for none.
    public var joinLine: String { standing.line(invite: invite?.message) }

    /// The line that says why the button waits; nil when it doesn't.
    public var joinWaits: String? { showsJoin && !online && standing.action != nil ? AtGroupPage.needsConnection : nil }

    /// In its list, your side of it written or not, or one of yours whose list
    /// isn't read. What is in the group shows from here on.
    public var isIn: Bool { member != nil || standing == .reading }

    private var member: AtGroupMember? { entry?.roster?.member(me) }

    /// What your roles let you do, which its host has the last word on.
    public var abilities: AtGroupAbilities { AtGroupAbilities(roster: entry?.roster, did: me, group: did) }
    public var isSignedIn: Bool { entry?.session?.isSignedIn == true }

    private var manages: Bool { member != nil && abilities.managesAnything }
    private var mayAnswer: Bool { member != nil && isSignedIn && abilities.admit }
    private var showsVisibility: Bool { member != nil && isSignedIn && online && abilities.editVisibility }

    public var note: String { AtGroupPage.note(member: standing.countsAsMember) }

    // MARK: What it is doing together

    public enum Challenges: Sendable, Hashable {
        /// It has nowhere to keep them yet.
        case noTracking(canSetUp: Bool)
        /// Its tracker space's, as a private group's page lists its own. Anyone
        /// in it may start one.
        case list(space: String, [RepoRecord], GroupRow.ChallengesState)
    }

    /// Where its trackers and challenges are.
    private var space: String? { isIn ? entry?.roster?.trackerSpace ?? entry?.trackerSpace : nil }

    /// nil for someone who isn't in it, and until its spaces are known.
    public var challenges: Challenges? {
        guard let space else { return member == nil ? nil : .noTracking(canSetUp: abilities.createSpace) }
        let store = cx.store
        let (all, state) = GroupRowsModel.challenges(in: space, own: store.challenges.filter { store.spaceOf($0) == space }, cx)
        return .list(space: space, all, state)
    }

    // MARK: Who is in it

    public struct Member: Sendable, Equatable, Identifiable {
        public var person: BskyProfile
        public var title: String
        /// "" for none.
        public var subtitle: String
        public var isYou: Bool
        /// Roles and Remove, for whoever is signed in as the group.
        public var mayRoles: Bool
        public var mayRemove: Bool
        public var id: String { person.did }
    }

    public var membersState: GroupPage.Members {
        entry?.roster?.hasAskedAll == true ? .list : entry?.rosterState == .error ? .failed : .loading
    }

    /// Those who said yes too, once everyone was asked.
    public var members: [Member] {
        guard let roster = entry?.roster, roster.hasAskedAll else { return [] }
        let abilities = abilities, isSignedIn = isSignedIn
        return roster.members.filter { $0.isConfirmed == true }.map { member in
            let person = people.person(member.did), isYou = me.map { JSText.utf8Equal($0, member.did) } == true
            let words = AtGroupPage.memberRow(roles: roster.rolesWords(member), displayName: person.displayName, handle: person.handle, you: isYou)
            let may = AtGroupPage.memberActions(member, abilities: abilities, signedIn: isSignedIn, you: isYou)
            return Member(person: person, title: words.title, subtitle: words.subtitle, isYou: isYou, mayRoles: may.roles, mayRemove: may.remove)
        }
    }

    /// How many were let in and haven't said yes, for whoever lets people in.
    public var unconfirmed: String? {
        guard let roster = entry?.roster, roster.hasAskedAll, abilities.admit else { return nil }
        return AtGroupPage.unconfirmed(roster.members.count { $0.isConfirmed == false })
    }

    /// Someone may be missing from the list (`GroupPage.partial`).
    public var isPartial: Bool { entry?.roster?.isPartial == true }

    public var rules: [AtGroupRule] { member == nil ? [] : entry?.roster?.rules ?? [] }

    // MARK: Who waits to join

    public struct Request: Sendable, Equatable, Identifiable {
        public var person: BskyProfile
        public var title: String
        /// Their message, else their handle; "" for neither.
        public var subtitle: String
        public var id: String { person.did }
    }

    public enum Requests: Sendable, Equatable {
        case loading, failed
        case list([Request])
    }

    /// nil for whoever may not answer them.
    public var requests: Requests? {
        guard mayAnswer, let entry, entry.requestsState != .refused else { return nil }
        guard let waiting = entry.requests else { return entry.requestsState == .error ? .failed : .loading }
        return .list(waiting.map { request in
            let person = people.person(request.member)
            let words = AtGroupPage.requestRow(message: request.message, displayName: person.displayName, handle: person.handle)
            return Request(person: person, title: words.title, subtitle: words.subtitle)
        })
    }

    /// Everyone the page names.
    private var named: [String] {
        (entry?.roster?.members.filter { $0.isConfirmed == true }.map(\.did) ?? []) + (mayAnswer ? entry?.requests?.map(\.member) ?? [] : [])
    }

    // MARK: Run the group

    public enum Run: Sendable, Hashable {
        /// Whether you're signed in as it isn't known, or couldn't be asked.
        case loading, failed
        case signIn
        case rows([AtGroupPage.RunRow])
    }

    /// nil for whoever's roles run nothing.
    public var run: Run? {
        guard manages, let entry else { return nil }
        guard let session = entry.session else { return entry.sessionState == .error ? .failed : .loading }
        return session.isSignedIn ? .rows(runRows) : .signIn
    }

    private var runRows: [AtGroupPage.RunRow] {
        AtGroupPage.runRows(abilities, roster: entry?.roster, joinPolicy: joinPolicy,
                            publicRead: AtGroups.metaSpace(of: did).flatMap { entry?.policies[$0] }?.publicRead,
                            isListed: entry?.isListed, hasTrackerSpace: space != nil)
    }

    public var canDelete: Bool { manages && isSignedIn && abilities.deleteGroup }

    // MARK: Its sheets

    private func waits(_ why: String) { cx.toasts.push(why, .info) }

    private func show(_ sheet: Sheet, offline why: String = AtGroupPage.needsConnection) {
        guard online else { return waits(why) }
        self.sheet = sheet
    }

    /// Whether what it is for still stands. Being signed out as the group closes
    /// none: what was typed stays, and its save says why it can't go.
    private func stays(_ sheet: Sheet) -> Bool {
        func has(_ did: String) -> Bool { entry?.roster?.member(did) != nil }
        return switch sheet {
        case .ask: standing.press == .ask
        case .run(let row): member != nil && runRows.contains { $0.id == row }
        case .memberRoles(let did, _): abilities.assignRoles && has(did)
        case .confirm(.leave): isIn
        case .confirm(.remove(let did, _)): abilities.canRemove(entry?.roster?.member(did))
        case .confirm(.delete): abilities.deleteGroup
        }
    }

    /// Presses a row of Run the group: its sheet, or Set up tracking itself.
    public func open(_ row: AtGroupPage.RunRow.ID) async {
        if row == .setUp { await setUp() } else { show(.run(row)) }
    }

    public func openRoles(_ member: Member) { show(.memberRoles(did: member.id, name: member.title)) }
    public func openRemove(_ member: Member) { show(.confirm(.remove(did: member.id, name: member.title))) }
    public func openDelete() { show(.confirm(.delete)) }
    public func openLeave() { show(.confirm(.leave), offline: AtGroupPage.leaveOffline) }

    // MARK: Joining

    /// Does one thing at a time, and says the words it answers with: nil where
    /// there is nothing to say, or the store said it.
    private func carry(_ what: Doing, _ act: (_ group: String) async -> String?) async {
        guard let did, doing == nil else { return }
        guard online else { return waits(AtGroupPage.needsConnection) }
        doing = what
        let ticket = cx.ticket, words = await act(did)
        doing = nil
        if let words, cx.holds(ticket) { cx.toasts.push(words, .success) }
    }

    /// The head's button: how you stand with the group says what it does.
    public func press() async {
        guard showsJoin else { return }
        let name = name, invite = invite?.uri
        switch standing.press {
        case nil: return
        case .ask: show(.ask)
        case .join: await carry(.join) { [groups = cx.groups] did in Self.said(await groups.join(did, invite: invite), name) }
        case .withdraw: await carry(.join) { [groups = cx.groups] did in await groups.withdrawRequest(did) ? AtGroupPage.withdrawn : nil }
        case .confirm: await carry(.join) { [groups = cx.groups] did in await groups.confirm(did) ? AtGroupPage.youAreIn(name) : nil }
        }
    }

    /// Sends Ask to join. The sheet closes once the group has the request;
    /// otherwise it stays, with the message, to try again.
    public func sendRequest() async {
        let name = name, message = message
        await carry(.join) { [weak self, groups = cx.groups] did in
            let words = Self.said(await groups.join(did, message: message), name)
            if words != nil, let self {
                self.message = ""
                if sheet == .ask { sheet = nil }
            }
            return words
        }
    }

    private static func said(_ result: AtGroupStore.JoinResult, _ name: String) -> String? {
        switch result {
        case .admitted: AtGroupPage.youAreIn(name)
        case .pending: AtGroupPage.asked
        case .unknown, .failed: nil
        }
    }

    public func turnDown() async {
        guard standing.canTurnDown else { return }
        await carry(.turnDown) { [groups = cx.groups] did in await groups.declineInvite(did) ? AtGroupPage.turnedDown : nil }
    }

    // MARK: As the group

    public func signIn() async {
        await carry(.signIn) { [weak self] did in
            await self?.signIn(as: did)
            return nil
        }
    }

    /// The group's host asks in a sheet of its own. True once the app is signed
    /// in as the group; closing the sheet says nothing.
    @discardableResult
    private func signIn(as group: String) async -> Bool {
        let ticket = cx.ticket, end = await cx.groups.signIn(asGroup: group)
        guard cx.holds(ticket) else { return false }
        switch end {
        case .signedIn:
            cx.toasts.push(AtGroupPage.signIn.done, .success)
            return true
        case .refused(let words): cx.toasts.push(AtGroupPage.signInRefused(words), .error)
        case .cancelled, .failed: break
        }
        return false
    }

    /// Makes the group's tracker space, signing in as the group first where
    /// that is needed. Nothing is made when the sign-in didn't come through.
    public func setUp() async {
        await carry(.setUp) { [weak self, groups = cx.groups] did in
            guard let self else { return nil }
            if !isSignedIn { guard await signIn(as: did) else { return nil } }
            return await groups.setUpTracking(did) == nil ? nil : AtGroupPage.setUp.done
        }
    }

    public func signOut() async {
        await carry(.signOut) { [groups = cx.groups] did in await groups.signOut(ofGroup: did) ? AtGroupPage.signOut.done : nil }
    }

    /// Lets someone in, or turns their request down: one of them at a time.
    public func letIn(_ request: Request) async { await answer(request, lettingIn: true) }
    public func turnAway(_ request: Request) async { await answer(request, lettingIn: false) }

    private func answer(_ request: Request, lettingIn: Bool) async {
        guard let did, answering == nil else { return }
        guard online else { return waits(AtGroupPage.needsConnection) }
        answering = Answering(did: request.id, isLettingIn: lettingIn)
        let ticket = cx.ticket
        let isDone = lettingIn ? await cx.groups.admit(did, request.id) : await cx.groups.deny(did, request.id)
        answering = nil
        guard isDone, cx.holds(ticket) else { return }
        cx.toasts.push(lettingIn ? AtGroupPage.isIn(request.title) : AtGroupPage.requestTurnedDown(request.title), .success)
    }

    // MARK: Leaving, removing and deleting

    /// The page isn't going after all, as something came over it while it was
    /// left: it says how you stand with the group now, or that there is none.
    public func stay(after confirm: AtGroupPage.Confirm) {
        last = nil
        if confirm == .delete { lookUp = .missing }
    }

    /// True once you are out of the group or it is gone, and the page gives way
    /// to Groups and challenges, or `stay`s.
    public func carryOut(_ confirm: AtGroupPage.Confirm) async -> Bool {
        guard let did, !isConfirming else { return false }
        guard online else {
            waits(confirm.offline)
            return false
        }
        isConfirming = true
        defer { isConfirming = false }
        let ticket = cx.ticket, name = name, isDone: Bool, leavesPage: Bool
        switch confirm {
        case .remove(let member, _):
            isDone = await cx.groups.remove(did, member)
            leavesPage = false
        case .leave:
            last = entry
            isDone = await cx.groups.leave(did)
            leavesPage = true
        case .delete:
            last = entry
            isDone = await cx.groups.deleteGroup(did)
            leavesPage = true
        }
        // One that stays keeps the question up, to try again.
        guard isDone, cx.holds(ticket) else {
            last = nil
            return false
        }
        cx.toasts.push(confirm.done(name), .success)
        if sheet == .confirm(confirm) { sheet = nil }
        return leavesPage
    }
}
