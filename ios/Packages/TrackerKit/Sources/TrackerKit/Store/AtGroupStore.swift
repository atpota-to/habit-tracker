// The Atmosphere Groups this account is in, and its invites (docs/ios/port/
// 02-store.md §1.17, §2.23a, §3.8; 00-conventions.md C-292, C-296;
// `src/state/groupStore.js`; docs/GROUPS.md): each group's profile and roster as
// last read, this account's own sessions as a group, and the requests to join
// sent from this device.
//
// It stands apart from `TrackerStore`, as `SpaceStore` does: groups need both
// the server's group grants and a host that serves spaces, so every surface
// asks this "can I?" first. What the app keeps in a group (trackers, entries,
// challenges) reaches `TrackerStore` as any space's does.
//
// All of it is the network's, never the outbox's. A read that failed keeps what
// was there and says so; an action that failed says why in a toast. After every
// wait it is asked whether this is still the account that asked (`holds`): if it
// isn't, nothing is changed, kept or said, and nothing more is written.
//
// `+Reads` reads one group, `+Joining` is what a person does, `+Running` what
// they do as a group.

import Foundation
import Observation

@MainActor @Observable public final class AtGroupStore {
    /// `idle` until it is known whether groups work here. `waiting`: they may,
    /// once the spaces are heard of.
    public enum Status: String, Sendable { case idle, off, waiting, loading, ready, error }
    /// Why groups are off: the app's own server, or the account's host.
    public enum Reason: String, Sendable { case backend, pds }
    /// `closed`: only a group's members can read it. `refused`: this account's
    /// roles, or the host, don't allow it.
    public enum ReadState: String, Sendable, Hashable { case idle, loading, ready, closed, refused, error }

    /// The host New group starts groups on.
    public enum HostRead: Sendable, Hashable {
        /// Not asked yet, or it didn't answer.
        case unread
        /// The server has none: groups can be joined and run here, not started.
        case absent
        case at(AtGroupHost)
    }

    /// The groups that asked to be found.
    public struct Discover: Sendable, Hashable {
        /// `off`: there is no AppView to ask.
        public enum State: String, Sendable { case idle, loading, ready, error, off }
        public internal(set) var state = State.idle
        /// Newest first. One's profile is in `groups` once it is read.
        public internal(set) var list: [String] = []

        public init() {}
    }

    public internal(set) var status: Status = .idle
    /// Only with `off`.
    public internal(set) var reason: Reason?
    /// False: this sign-in is from before groups were on, and can do nothing in
    /// them until the person signs out and in again.
    public internal(set) var hasGrant = true
    /// The groups this account is in: those it confirmed.
    public internal(set) var mine: [String] = []
    /// Newest first, each group's one.
    public internal(set) var invites: [AtGroupInvite] = []
    public internal(set) var invitesState: ReadState = .idle
    /// Each group heard of this session, and those kept from an earlier one.
    public internal(set) var groups: [String: AtGroupEntry] = [:]
    /// When this device asked to join each group it is waiting for.
    public internal(set) var asked: [String: String] = [:]
    /// Being let in, newest first, until it is dismissed.
    public internal(set) var events: [AtGroupEvent] = []
    /// When each invite was turned down here, so that it stays gone.
    public internal(set) var declined: [String: String] = [:]
    public internal(set) var host: HostRead = .unread
    public internal(set) var discover = Discover()

    /// Signs the app in as a group (`AuthSession.signInAsGroup`), for the
    /// account named. Set once the session is made.
    @ObservationIgnored public var signIn: (@MainActor (_ group: String, _ did: String) async -> AtGroupSignIn)?

    nonisolated static let mostEvents = 20
    /// How often coming back to the front reads the groups again (C-296).
    nonisolated static let readAgainAfter: TimeInterval = 15 * 60
    /// How many groups are read at a time: someone may be in thirty.
    nonisolated static let readsAtOnce = 8

    /// Where the groups are, and what this store needs beside them.
    struct Home {
        let kv: any KeyValueStore
        let toasts: ToastCenter
        let clock: any StoreClock
        let spaces: SpaceStore
        let mayWrite: @MainActor (_ did: String) -> Bool
        let service: @MainActor (_ did: String) -> AtGroupService
    }

    /// Whose groups these are, from `initialize` to `reset`. An answer that
    /// comes back to another one is dropped.
    @MainActor final class Account {
        let did: String
        let service: AtGroupService
        /// What the server could do when the groups were last begun.
        fileprivate var begunWith: BFFCapabilities?
        fileprivate var begun = 0
        /// Groups work: there is something to read.
        fileprivate(set) var isOpen = false
        /// They would, but for its spaces: begun again when those work.
        fileprivate var isHeldBySpaces = false
        fileprivate var isInboxMade = false
        /// The last read of the groups or the invites got no answer.
        fileprivate var isBehind = false
        /// When the profiles and rosters in place were last gone over.
        fileprivate var wentOverAt: Date?
        fileprivate var reading: Task<Bool, Never>?
        /// The groups joined and left while they were being listed.
        fileprivate var moved: [String: Bool] = [:]
        /// Many groups are being read, and what this device keeps of them is
        /// written once they are all in.
        fileprivate var sweeps = 0
        fileprivate var isUnkept = false
        /// How often something was changed in each group from here.
        fileprivate private(set) var changes: [String: Int] = [:]
        /// Whoever asks for the same thing meanwhile shares its one read.
        let profiles = SharedReads<String, AtGroupProfile?>()
        let rosters = SharedReads<String, AtGroupRoster?>()
        /// The same, of the group's own repo and this account's word alone.
        let ownRosters = SharedReads<String, AtGroupRoster?>()
        /// How often a group's members were all asked, or were closed to this
        /// account. A smaller read that was out meanwhile is older than that.
        var timesAsked: [String: Int] = [:]
        /// How many are in each group is being read.
        var isCounting = false
        /// And one of a group's tracker space being made, or there would be two.
        let trackings = SharedReads<String, String?>()

        fileprivate init(did: String, service: AtGroupService) {
            self.did = did
            self.service = service
        }

        func changed(_ group: String) { changes[group, default: 0] += 1 }
    }

    @ObservationIgnored let home: Home?
    @ObservationIgnored private(set) var account: Account?
    /// The groups asked just now, or whose yes hasn't been answered yet. They
    /// are kept as `asked` is, so that the app ending here loses nothing: the
    /// next launch goes on from there. Nothing waits yet, so no page says so.
    @ObservationIgnored var asking: [String: String] = [:]
    /// The groups named by a handle so far.
    @ObservationIgnored var handles: [String: String] = [:]
    @ObservationIgnored private var listeners: [@MainActor () -> Void] = []
    /// Starts waiting to hear of the spaces.
    @ObservationIgnored private var waiting: [CheckedContinuation<Void, Never>] = []

    /// One with no network behind it: it says what a test tells it.
    public init() {
        home = nil
    }

    /// - Parameters:
    ///   - mayWrite: false once an account's data is being deleted (C-258).
    ///   - service: an account's part in groups, each call sent as that one (C-128).
    public init(kv: any KeyValueStore, toasts: ToastCenter, clock: any StoreClock, spaces: SpaceStore,
                mayWrite: @escaping @MainActor (_ did: String) -> Bool,
                service: @escaping @MainActor (_ did: String) -> AtGroupService) {
        home = Home(kv: kv, toasts: toasts, clock: clock, spaces: spaces, mayWrite: mayWrite, service: service)
        spaces.onChange { [weak self] in self?.spacesChanged() }
    }

    /// `subscribeGroups`: `fn` runs after each change. There is no way to stop:
    /// the one listener lives as long.
    public func onChange(_ fn: @escaping @MainActor () -> Void) {
        listeners.append(fn)
    }

    /// `set(patch)`: the one way its state changes, so that no change goes unsaid.
    func update(_ change: (AtGroupStore) -> Void) {
        change(self)
        for listener in listeners { listener() }
    }

    /// `patchGroup`. A read that brought what was there tells nobody.
    func edit(_ group: String, _ change: (inout AtGroupEntry) -> Void) {
        var entry = groups[group] ?? AtGroupEntry(did: group)
        change(&entry)
        if entry != groups[group] { update { $0.groups[group] = entry } }
    }

    /// Whether `at` is still the account here, and may still be written for.
    func holds(_ at: Account) -> Bool {
        account === at && home?.mayWrite(at.did) == true
    }

    /// What `read` answers of a group. One that was out while something was
    /// changed there would put back what it was, so it is asked again, while
    /// this is still the account that asks.
    func fresh<T: Sendable>(_ at: Account, _ group: String, _ read: () async throws -> T) async throws -> T {
        for _ in 0 ..< 2 {
            let before = at.changes[group]
            let answer = try await read()
            guard at.changes[group] != before else { return answer }
            try mayGoOn(at)
        }
        return try await read()
    }

    // MARK: What it says

    /// `knownGroupDids`: whether an account is a group the app knows of, this
    /// account's or one it has come across since. Having looked is enough on the
    /// web; here something was read of it (C-299). A person's own handle, or an
    /// invite that names a person, would hide the private groups on their account.
    public func isKnown(_ did: String) -> Bool {
        mine.contains(did) || groups[did]?.isGroup == true
    }

    /// What Notifications lists of groups, newest first, in the AppView's shape
    /// (`AtGroups.notificationRows`).
    public var noticeRows: [JSONObject] {
        AtGroups.notificationRows(
            invites: invites, events: events,
            groups: groups.mapValues { AtGroupNoticeSource(handle: $0.handle, profile: $0.profile, requests: $0.requests) }, mine: mine)
    }

    // MARK: The account

    /// `initGroups`: binds the account, says what this device kept of its
    /// groups, then asks. The same one again does nothing.
    ///
    /// What was kept is in place before this first waits: `start`.
    public func initialize(did: String) async {
        guard let home, !did.isEmpty, did != account?.did, home.mayWrite(did) else { return }
        if account != nil { reset() }
        let at = Account(did: did, service: home.service(did))
        account = at
        paint(at)
        await begin(at)
    }

    /// `initialize`, with nobody waiting for the network.
    public func start(did: String) {
        Task.immediate { await initialize(did: did) }
    }

    /// The groups as an earlier launch left them.
    private func paint(_ at: Account) {
        guard let kept = Kept(home?.kv.string(forKey: Self.cacheKey(at.did))) else { return }
        update {
            $0.mine = kept.mine
            $0.groups = kept.groups
            $0.asked = kept.asked
            $0.events = kept.events
            $0.declined = kept.declined
            $0.status = .waiting
            $0.reason = nil
        }
    }

    /// Whether groups work here, and then what there is. An overtaken one stops.
    private func begin(_ at: Account) async {
        at.begun += 1
        let turn = at.begun
        guard let can = await at.service.capabilities(), holds(at), turn == at.begun else { return }
        at.begunWith = can
        at.isOpen = false
        at.isHeldBySpaces = false
        guard can.takesGroups else {
            return update {
                $0.blank()
                $0.status = .off
                $0.reason = .backend
            }
        }
        if status == .off { paint(at) }
        update {
            $0.status = .waiting
            $0.reason = nil
            $0.hasGrant = can.groupGrant
            if can.groupHost == nil { $0.host = .absent } else if $0.host == .absent { $0.host = .unread }
        }
        await spacesHeard()
        guard holds(at), turn == at.begun, let home else { return }
        guard home.spaces.supported else { return heldBySpaces(at) }
        at.isOpen = true
        await refresh()
    }

    /// The host's own no is `off`. No answer isn't one, so that can be tried again.
    private func heldBySpaces(_ at: Account) {
        at.isHeldBySpaces = true
        let isNo = home?.spaces.reason != nil
        update {
            $0.status = isNo ? .off : $0.mine.isEmpty ? .error : .ready
            $0.reason = isNo ? .pds : nil
            if !isNo { $0.invitesState = .error }
        }
    }

    /// Whether the spaces work, said by the host or by its silence. What this
    /// device kept of an earlier no is neither: the probe is still out.
    private var hasHeardOfSpaces: Bool {
        guard let spaces = home?.spaces else { return false }
        return spaces.status == .ready
            || spaces.status == .unsupported && (spaces.reason != nil || spaces.error != nil || spaces.errorStatus != nil)
    }

    private func spacesHeard() async {
        guard !hasHeardOfSpaces else { return }
        await withCheckedContinuation { waiting.append($0) }
    }

    private func spacesChanged() {
        guard hasHeardOfSpaces else { return }
        goOn()
        guard let at = account, at.isHeldBySpaces, holds(at) else { return }
        if home?.spaces.supported == true {
            at.isHeldBySpaces = false
            Task { await begin(at) }
        } else {
            heldBySpaces(at)
        }
    }

    /// Lets every start that waits for the spaces look again.
    private func goOn() {
        let starts = waiting
        waiting = []
        for start in starts { start.resume() }
    }

    /// The session was read again, or the network is back: begins again where
    /// the server now says something else, and else reads what got no answer.
    public func recheck() async {
        guard let at = account, holds(at), let can = await at.service.capabilities(), holds(at) else { return }
        guard can == at.begunWith else { return await begin(at) }
        // It may be failing for the reason that has just gone.
        if let reading = at.reading { await finish(reading, at) }
        guard holds(at), at.isBehind || at.isHeldBySpaces && status != .off else { return }
        await refresh()
    }

    /// The app is in front again (C-296): the groups are read again when they
    /// haven't been for a while, since the app may stay open for days, and with
    /// them the profiles and rosters already in.
    public func cameToFront() async {
        guard let home, let at = account, at.reading == nil, let wentOverAt = at.wentOverAt,
              home.clock.now().timeIntervalSince(wentOverAt) >= Self.readAgainAfter else { return }
        await refresh(again: true)
    }

    /// `resetGroups`: lets go of the account. What is still on its way for it is
    /// dropped as it lands. `forgetCache`, a sign-out, also deletes what this
    /// device kept; a switch keeps it for when it is back.
    public func reset(forgetCache: Bool = false) {
        if forgetCache, let account { home?.kv.setString(nil, forKey: Self.cacheKey(account.did)) }
        account = nil
        update { $0.blank() }
        goOn()
    }

    /// `forgetGroupsCacheOf`: another account left this device, and what was
    /// kept of its groups goes. Nothing for the bound one.
    public func forgetCache(of did: String) {
        guard !did.isEmpty, did != account?.did else { return }
        home?.kv.setString(nil, forKey: Self.cacheKey(did))
    }

    private func blank() {
        status = .idle
        reason = nil
        hasGrant = true
        mine = []
        invites = []
        invitesState = .idle
        groups = [:]
        asked = [:]
        events = []
        declined = [:]
        host = .unread
        discover = Discover()
        asking = [:]
        handles = [:]
    }

    // MARK: The groups and the invites

    /// `refreshGroups`: this account's groups and invites again, then the
    /// profiles and rosters not read yet, whether the requests sent from here
    /// were let in, and who waits at the groups it runs. One at a time: whoever
    /// asks while a read is out gets its answer.
    public func refresh() async {
        await refresh(again: false)
    }

    /// `again`: the profiles and rosters that are in are read again too.
    private func refresh(again: Bool) async {
        guard let at = account, holds(at) else { return }
        guard at.isOpen else {
            // Nobody said whether its spaces work. That is asked first, and
            // this begins again by itself once they do.
            if at.isHeldBySpaces, status != .off { await home?.spaces.refresh() }
            return
        }
        if let reading = at.reading {
            _ = await finish(reading, at)
            return
        }
        if again || at.wentOverAt == nil { at.wentOverAt = home?.clock.now() }
        let reading = Task.immediate { await read(at) }
        at.reading = reading
        guard await finish(reading, at), holds(at) else { return }
        await readFurther(at, again: again)
    }

    @discardableResult
    private func finish(_ reading: Task<Bool, Never>, _ at: Account) async -> Bool {
        let isRead = await reading.value
        if at.reading == reading { at.reading = nil }
        return isRead
    }

    /// False when the account went meanwhile, or the server took groups away.
    private func read(_ at: Account) async -> Bool {
        let service = at.service, knewThem = status == .ready
        update {
            $0.status = knewThem || !$0.mine.isEmpty ? .ready : .loading
            if $0.invitesState != .ready { $0.invitesState = .loading }
        }
        if !at.isInboxMade {
            // Best effort: without an inbox, invites wait at the groups' hosts.
            at.isInboxMade = (try? await service.ensureInbox()) != nil
            guard holds(at), status != .off else { return false }
        }
        at.moved = [:]
        let hasHost = host != .absent
        async let listed = try? service.myGroups()
        async let received = try? service.invites()
        // The app's own group host keeps a list too: one sent before there was
        // an inbox is only there.
        async let kept = hasHost ? service.hostInvites() : nil
        let (found, inbox, hosted) = await (listed, received, kept)
        guard holds(at), status != .off else { return false }

        let now = found.map { found in
            found.filter { at.moved[$0] != false } + mine.filter { at.moved[$0] == true && !found.contains($0) }
        } ?? mine
        // Where the inbox wasn't read whole, what was in it before still may be;
        // and one without an address is only on the host's list.
        let before = inbox?.isPartial ?? true ? invites : hosted == nil && hasHost ? invites.filter { $0.uri == nil } : []
        let all = (before + (hosted ?? []) + (inbox?.invites ?? [])).filter { !now.contains($0.group) && declined[$0.group] == nil }
        update {
            for invite in all where invite.handle != nil && $0.groups[invite.group]?.handle == nil {
                $0.groups[invite.group, default: AtGroupEntry(did: invite.group)].handle = invite.handle
            }
            $0.mine = now
            $0.status = found != nil || knewThem || !now.isEmpty ? .ready : .error
            if inbox != nil || hosted != nil {
                $0.invites = Self.oneOfEach(all)
                $0.invitesState = .ready
            } else {
                $0.invitesState = .error
            }
        }
        at.isBehind = found == nil || inbox == nil
        keep()
        return true
    }

    /// One invite of each group, newest first: a later row's words over an
    /// earlier one's, with the address and the handle whichever has them.
    private static func oneOfEach(_ rows: [AtGroupInvite]) -> [AtGroupInvite] {
        var order: [String] = [], byGroup: [String: AtGroupInvite] = [:]
        for row in rows {
            guard let before = byGroup[row.group] else {
                order.append(row.group)
                byGroup[row.group] = row
                continue
            }
            var row = row
            if row.uri == nil {
                row.uri = before.uri
                row.expiresAt = before.expiresAt
            }
            row.handle = row.handle ?? before.handle
            row.name = row.name ?? before.name
            byGroup[row.group] = row
        }
        return AtGroups.newestFirst(order.compactMap { byGroup[$0] })
    }

    private func readFurther(_ at: Account, again: Bool) async {
        let unread = (mine + invites.map(\.group)).filter { again || groups[$0]?.profile == nil || groups[$0]?.profileState != .ready }
        Task.immediate { await sweep(unread, at) { _ = await $0.loadProfile($1) } }
        async let letIn: Void = checkAsked(at)
        // Who may let people in is read off the rosters, so the requests wait for
        // them. Who confirmed is asked of every member's host, so only where a
        // screen has asked it before.
        await sweep(mine.filter { again || groups[$0]?.rosterState != .ready }, at) {
            _ = $0.groups[$1]?.roster?.hasAskedAll == true ? await $0.loadRoster($1) : await $0.loadOwnRoster($1)
        }
        if holds(at) { await checkRequests(at) }
        await letIn
    }

    /// Reads something of each group, a few at a time, and keeps it all at the end.
    func sweep(_ groups: [String], _ at: Account, atOnce: Int = AtGroupStore.readsAtOnce,
               _ read: @escaping @MainActor @Sendable (AtGroupStore, String) async -> Void) async {
        guard !groups.isEmpty else { return }
        at.sweeps += 1
        await withTaskGroup(of: Void.self) { reads in
            for (i, group) in groups.enumerated() {
                if i >= atOnce { await reads.next() }
                guard holds(at) else { break }
                reads.addTask { await read(self, group) }
            }
        }
        at.sweeps -= 1
        guard at.sweeps == 0, at.isUnkept else { return }
        at.isUnkept = false
        if holds(at) { keep() }
    }

    /// Keeps what a read of `group` brought: at once, or with the others being read.
    func keepRead(of group: String, _ at: Account) {
        guard mine.contains(group) else { return }
        if at.sweeps > 0 { at.isUnkept = true } else { keep() }
    }

    /// The requests sent from this device: once a group's roster has this
    /// account in it, the group let it in, so its own side is written, since it
    /// asked to be in, and Notifications says so. A roster that still can't be
    /// read is a request still waiting.
    private func checkAsked(_ at: Account) async {
        for group in asked.keys.sorted() {
            let roster = await loadOwnRoster(group)
            guard holds(at) else { return }
            if roster?.member(at.did) != nil { await letIn(group, at) }
            guard holds(at) else { return }
        }
    }

    /// The group let this account in, which had asked it to.
    func letIn(_ group: String, _ at: Account) async {
        guard asked[group] != nil else { return }
        do { try await at.service.confirmMembership(group) } catch { return }
        // Said already, or it was confirmed by hand meanwhile.
        guard holds(at), asked[group] != nil else { return }
        update {
            $0.events = Array(([AtGroupEvent(group: group, at: now)] + $0.events).prefix(Self.mostEvents))
        }
        joined(group, at)
    }

    /// Who waits at the groups this account may let people into and is signed
    /// in as, five at most.
    private func checkRequests(_ at: Account) async {
        for group in mine.filter({ AtGroupAbilities(roster: groups[$0]?.roster, did: at.did, group: $0).admit }).prefix(5) {
            let session = if let known = groups[group]?.session { known } else { await loadSession(group) }
            guard holds(at) else { return }
            if session?.isSignedIn == true { await loadRequests(group) }
            guard holds(at) else { return }
        }
    }

    // MARK: What changes where this account is

    var now: String { home.map { ISOTime.string($0.clock.now()) } ?? "" }

    /// This account is in `group` now, by its own word: nothing about coming in
    /// is open any more. The group's space for trackers may be one it can read
    /// from here on.
    func joined(_ group: String, _ at: Account) {
        asking[group] = nil
        update {
            $0.asked[group] = nil
            $0.invites.removeAll { $0.group == group }
            // A roster already held says so too, should the next read of it fail.
            if let row = $0.groups[group]?.roster?.members.firstIndex(where: { JSText.utf8Equal($0.did, at.did) }) {
                $0.groups[group]?.roster?.members[row].isConfirmed = true
            }
        }
        add(group, at)
        Task { await loadRoster(group) }
        refreshSpaces()
    }

    /// Puts a group among this account's, and keeps it.
    func add(_ group: String, _ at: Account, first: Bool = false) {
        at.moved[group] = true
        at.changed(group)
        update { $0.mine = AtGroups.unique(first ? [group] + $0.mine : $0.mine + [group]) }
        keep()
    }

    /// This account is out of `group`. The roster held may be the last one it
    /// can read, and would go on calling it a member.
    func left(_ group: String, _ at: Account) {
        at.moved[group] = false
        at.changed(group)
        update {
            $0.mine.removeAll { $0 == group }
            $0.groups[group]?.roster?.members.removeAll { JSText.utf8Equal($0.did, at.did) }
        }
        keep()
    }

    func refreshSpaces() {
        guard let spaces = home?.spaces else { return }
        Task { await spaces.refresh() }
    }

    // MARK: What this device keeps

    public nonisolated static func cacheKey(_ did: String) -> String { "tracker-groups-\(did)" }

    /// `writeCache`. Where the server took groups away there is nothing in
    /// place, and what was kept waits for them to be back.
    func keep() {
        guard let account, let home, holds(account), reason != .backend else { return }
        home.kv.setString(Kept(self).json.stringify(), forKey: Self.cacheKey(account.did))
    }
}
