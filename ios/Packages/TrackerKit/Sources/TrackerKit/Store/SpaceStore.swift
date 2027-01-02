// What this device knows of the account's spaces (docs/ios/port/02-store.md
// §1.17, §2.23, §3.8; `src/state/spaceStore.js`): whether they work here, the
// personal space, the groups with their names and members, and the actions
// that make, name, fill and delete one.
//
// Not every host serves spaces, so every surface asks this store "can I
// even?" and goes on with the public network. `TrackerStore` reads it and hears
// of every change; it knows nothing of `TrackerStore`.
//
// These are network actions, not queued writes: each answers how it went, and
// one that finishes after the account has gone changes nothing and says nothing.

import Foundation
import Observation

@MainActor @Observable public final class SpaceStore {
    /// `idle` before the first probe, `checking` while one is out.
    public enum Status: String, Sendable { case idle, checking, ready, unsupported }
    /// Who doesn't serve spaces: the app's own server, or the account's host.
    public enum Reason: String, Sendable { case backend, pds }
    public typealias Member = SpaceMember

    public struct Group: Codable, Sendable, Hashable {
        /// The space's bare URI.
        public var uri: String
        public var authority: String
        public var skey: String
        /// The account made it.
        public var mine: Bool

        public init(uri: String, authority: String, skey: String, mine: Bool) {
            self.uri = uri
            self.authority = authority
            self.skey = skey
            self.mine = mine
        }
    }

    public internal(set) var status: Status = .idle
    public internal(set) var supported = false
    /// nil with `unsupported` when the probe got no answer: that is not a no.
    public internal(set) var reason: Reason?
    /// The account's own space; nil until it is made.
    public internal(set) var personal: String?
    public internal(set) var groups: [Group] = []
    /// The members of each space asked about; empty too when they couldn't be
    /// read, unless they had been before.
    public internal(set) var membersBySpace: [String: [Member]] = [:]
    /// The spaces whose members weren't read when last asked for: the host
    /// didn't answer, or the group says them to nobody but its owner. Nobody
    /// there isn't the same as nobody in it.
    public internal(set) var membersUnread: Set<String> = []
    /// Those of them whose read failed: they can be asked again.
    public internal(set) var membersFailed: Set<String> = []
    /// Each group's name; nil for one that has none. One not here hasn't been
    /// read: not asked for yet, on its way, or a read that failed.
    public internal(set) var labelsBySpace: [String: String?] = [:]
    /// A space is being made or deleted.
    public internal(set) var busy = false
    public internal(set) var error: String?
    /// The last failed probe's or listing's status: a 401 or 403 is a refusal,
    /// which signing out and back in can fix.
    public internal(set) var errorStatus: Int?

    /// Where the spaces are, and what this store needs beside them.
    private struct Host {
        let service: @MainActor (_ did: String) -> SpaceService
        let kv: any KeyValueStore
        let toasts: ToastCenter
        let ids: any IDSource
    }

    /// Whose spaces these are, from `initialize` to `reset`. An answer that
    /// comes back to another one is dropped.
    private struct Account {
        let did: String
        let number: Int
        let service: SpaceService
    }

    @ObservationIgnored private let host: Host?
    @ObservationIgnored private var account: Account?
    @ObservationIgnored private var accounts = 0
    /// The names being read, by space: every row that asks for one shares its read.
    @ObservationIgnored private var nameReads: [String: Task<String?, Never>] = [:]
    @ObservationIgnored private var listeners: [@MainActor () -> Void] = []

    /// One with no network behind it: it says what a test tells it.
    public init() {
        host = nil
    }

    /// `service`: the spaces of an account, each call sent as that one whoever
    /// is signed in by then (`BFFClient.agent(as:)`, C-128).
    public init(kv: any KeyValueStore, toasts: ToastCenter, ids: any IDSource,
                service: @escaping @MainActor (_ did: String) -> SpaceService) {
        host = Host(service: service, kv: kv, toasts: toasts, ids: ids)
    }

    /// `allSpaceUris()`: the personal space, then the groups.
    public var allSpaceUris: [String] {
        [personal].compactMap(\.self) + groups.map(\.uri)
    }

    /// This state as `SpacesView.spaceGate` words it.
    public var gateInput: SpaceGateInput {
        SpaceGateInput(status: status.rawValue, supported: supported, reason: reason?.rawValue, error: error,
                       errorStatus: errorStatus, groupCount: groups.count)
    }

    /// `subscribeSpaces`: `fn` runs after each change, before anything else
    /// does. There is no way to stop: the one listener lives as long.
    public func onChange(_ fn: @escaping @MainActor () -> Void) {
        listeners.append(fn)
    }

    /// `set(patch)`: the one way its state changes, so that no change goes
    /// unsaid.
    func update(_ change: (SpaceStore) -> Void) {
        change(self)
        for listener in listeners { listener() }
    }

    // MARK: The account

    /// `initSpaces`: binds the account, says what this device kept of its
    /// spaces, then asks the host. The same one again does nothing.
    ///
    /// What was kept is in place before this first waits: `start`.
    public func initialize(did: String) async {
        guard let host, !did.isEmpty, did != account?.did else { return }
        if account != nil { reset() }
        accounts += 1
        account = Account(did: did, number: accounts, service: host.service(did))
        if let kept = Kept(host.kv.string(forKey: Self.cacheKey(did))) {
            update {
                $0.supported = kept.supported
                $0.personal = kept.personal
                $0.groups = kept.groups
                $0.labelsBySpace = kept.names.mapValues(Optional.some)
                // A no is asked about again at each launch, so until then
                // nothing is known: a page that said one would say it for as
                // long as the answer takes.
                $0.status = kept.supported ? .ready : .checking
                $0.reason = nil
            }
        } else {
            update { $0.status = .checking; $0.reason = nil }
        }
        await refresh()
    }

    /// `initialize`, with nobody waiting for the host. Called in the same turn
    /// as the store's own `initialize`, it has the spaces this device knew of
    /// in place before the first load, which reads them with everything else.
    public func start(did: String) {
        Task.immediate { await initialize(did: did) }
    }

    /// `resetSpaces`: lets go of the account. What is still on its way for it
    /// is dropped as it lands. `forgetCache`, a sign-out, also deletes what
    /// this device kept: the spaces' addresses, names read from inside them,
    /// and what its host was heard to serve. A switch keeps those for when it
    /// is back, as on the web, where one only opens the page anew.
    public func reset(forgetCache: Bool = false) {
        if forgetCache, let account, let host {
            host.kv.setString(nil, forKey: Self.cacheKey(account.did))
            account.service.resetSupportCache(of: account.did)
        }
        account = nil
        nameReads = [:]
        update {
            $0.status = .idle
            $0.supported = false
            $0.reason = nil
            $0.personal = nil
            $0.groups = []
            $0.membersBySpace = [:]
            $0.membersUnread = []
            $0.membersFailed = []
            $0.labelsBySpace = [:]
            $0.busy = false
            $0.error = nil
            $0.errorStatus = nil
        }
    }

    /// `forgetSpacesCacheOf`: another account left this device; what was kept
    /// of its spaces goes, and what its host was heard to serve. Nothing for
    /// the bound one.
    public func forgetCache(of did: String) {
        guard let host, !did.isEmpty, did != account?.did else { return }
        host.kv.setString(nil, forKey: Self.cacheKey(did))
        host.service(did).resetSupportCache(of: did)
    }

    /// The spaces this device kept the addresses of, for an account whether
    /// it is bound or not.
    func kept(of did: String) -> [String] {
        guard let host, let kept = Kept(host.kv.string(forKey: Self.cacheKey(did))) else { return [] }
        return [kept.personal].compactMap(\.self) + kept.groups.map(\.uri)
    }

    /// `refreshSpaces`: asks again whether spaces work, then lists them.
    /// `answered` false: nobody said (offline, a server error, a refusal),
    /// which is not a no. `listed` only when the list is fresh, so "it isn't
    /// there" can be told from "couldn't look". `force` asks the host even
    /// when its answer is remembered.
    @discardableResult
    public func refresh(force: Bool = false) async -> (answered: Bool, listed: Bool) {
        guard let account else { return (false, false) }
        let probe = await account.service.probeSupport(did: account.did, force: force)
        guard isCurrent(account) else { return (false, false) }
        guard probe.supported else {
            let noAnswer = probe.reason == nil
            let message = noAnswer ? nonEmpty(probe.error?.message) : nil
            let status = noAnswer ? probe.error?.status : nil
            // Spaces known to work stay so: called unsupported, the next load
            // would drop every record in them until a later probe got through.
            // A no the host gave stands too.
            if noAnswer, supported || reason == .pds {
                update { $0.error = message; $0.errorStatus = status }
                return (false, false)
            }
            update {
                $0.status = .unsupported
                $0.supported = false
                $0.reason = probe.reason.flatMap { Reason(rawValue: $0.rawValue) }
                $0.error = message
                $0.errorStatus = status
            }
            keep()
            return (!noAnswer, false)
        }

        do {
            let uris = try await account.service.ownSpaces(did: account.did)
            guard isCurrent(account) else { return (false, false) }
            let found = Self.sort(uris, for: account.did)
            update {
                $0.status = .ready
                $0.supported = true
                $0.reason = nil
                $0.personal = found.personal
                $0.groups = found.groups
                $0.error = nil
                $0.errorStatus = nil
            }
            keep()
            return (true, true)
        } catch {
            guard isCurrent(account) else { return (false, false) }
            // They work, but this listing didn't: what was known stands.
            let error = XRPCError(error)
            update {
                $0.status = .ready
                $0.supported = true
                $0.error = error.message
                $0.errorStatus = error.status
            }
            return (true, false)
        }
    }

    /// A host's list as this store holds it: the account's own space, and the
    /// groups. Anything else in it is another app's, or someone else's.
    private nonisolated static func sort(_ uris: [String], for did: String) -> (personal: String?, groups: [Group]) {
        let spaces = uris.compactMap { uri in SpaceURI.parse(uri).map { (uri: uri, at: $0) } }
        func isMine(_ space: ParsedSpaceURI) -> Bool { JSText.utf8Equal(space.authority, did) }
        return (spaces.last { $0.at.type == SpaceType.personal.nsid && isMine($0.at) }?.uri,
                spaces.filter { $0.at.type == SpaceType.group.nsid }
                    .map { Group(uri: $0.uri, authority: $0.at.authority, skey: $0.at.skey, mine: isMine($0.at)) })
    }

    private func isCurrent(_ asked: Account) -> Bool {
        account?.number == asked.number
    }

    // MARK: The personal space

    /// The account's private space, made the first time. nil when it can't be:
    /// the caller stays on the public network. `TrackerStore` never makes it
    /// (C-205); a Save or a Create that needs it does, before writing.
    public func ensurePersonalSpace() async -> String? {
        guard let account, supported else { return nil }
        if let personal { return personal }
        update { $0.busy = true }
        do {
            let uri = try await account.service.ensurePersonalSpace(did: account.did)
            guard isCurrent(account) else { return nil }
            update { $0.personal = uri; $0.busy = false }
            keep()
            return uri
        } catch {
            return fail(account, error, "Couldn’t create your private space.")
        }
    }

    /// Says that making or deleting a space failed, unless its account has gone.
    private func fail(_ asked: Account, _ error: any Error, _ words: String) -> String? {
        guard isCurrent(asked) else { return nil }
        update { $0.busy = false; $0.error = XRPCError(error).message }
        host?.toasts.push(words, .error)
        return nil
    }

    // MARK: Groups

    /// Makes a group a step at a time, saying where it stopped
    /// (`SpacesCreate.runGroupSteps`); an earlier answer as `resume` carries on
    /// with what is left of the same draft. A space that was made is in
    /// `groups` at once, finished or not, so that it can be opened. It never
    /// toasts: the caller has the words.
    ///
    /// nil: spaces don't work here, or the account has gone since. There is
    /// nothing to say.
    public func createGroupSteps(name: String, description: String? = nil, members: [String] = [],
                                 resume: GroupStepsResult? = nil) async -> GroupStepsResult? {
        guard let host, let account, supported else { return nil }
        update { $0.busy = true }
        let steps = Steps(service: account.service, did: account.did, ids: host.ids, name: name, description: description)
        let result = await SpacesCreate.runGroupSteps(GroupPlan(owner: account.did, members: members, name: name), resume: resume, ops: steps)
        guard isCurrent(account) else { return nil }
        update {
            if let uri = result.uri {
                $0.add(group: uri)
                if result.named, !name.isEmpty { $0.labelsBySpace[uri] = .some(name) }
            }
            $0.busy = false
            $0.error = result.error.flatMap { nonEmpty(XRPCError($0).message) }
        }
        keep()
        return result
    }

    private struct Steps: GroupStepOps {
        let service: SpaceService
        let did: String
        let ids: any IDSource
        let name: String
        let description: String?

        func createSpace() async throws -> String? {
            let skey = ids.tid()
            return try await service.createSpace(type: SpaceType.group.nsid, skey: skey)
                ?? SpaceURI.build(authority: did, type: SpaceType.group.nsid, skey: skey)
        }

        func putMember(_ uri: String, _ did: String) async throws {
            try await service.putMember(uri, did: did)
        }

        func writeName(_ uri: String) async throws {
            _ = try await service.writeSpaceDescriptor(did: did, space: uri, name: name, description: description)
        }
    }

    /// A group just made is the first of the list, once.
    private func add(group uri: String) {
        guard !groups.contains(where: { $0.uri == uri }), let at = SpaceURI.parse(uri) else { return }
        groups.insert(Group(uri: uri, authority: at.authority, skey: at.skey, mine: true), at: 0)
    }

    /// Names a group of yours that never got its name.
    @discardableResult
    public func nameGroup(_ space: String, name: String, description: String? = nil) async -> Bool {
        let name = JSText.trim(name)
        guard let account, !space.isEmpty, !name.isEmpty else { return false }
        do {
            _ = try await account.service.writeSpaceDescriptor(did: account.did, space: space, name: name, description: description)
            guard isCurrent(account) else { return false }
            update { $0.labelsBySpace[space] = .some(name) }
            keep()
            return true
        } catch {
            if isCurrent(account) { host?.toasts.push("Couldn’t name the circle.", .error) }
            return false
        }
    }

    /// `loadSpaceLabel`: a group's name, read once and kept. nil is ordinary
    /// (it has none yet, which stands until the next launch): show its key
    /// instead. A read that failed says nothing, and whoever shows the group
    /// next asks again.
    @discardableResult
    public func loadLabel(_ space: String) async -> String? {
        if let known = labelsBySpace[space] { return nonEmpty(known) }
        guard let account, !space.isEmpty else { return nil }
        if let reading = nameReads[space] { return await reading.value }
        let read = Task { await readLabel(space, account) }
        nameReads[space] = read
        return await read.value
    }

    private func readLabel(_ space: String, _ asked: Account) async -> String? {
        let read: Bool, name: String?
        do { (read, name) = (true, try await asked.service.loadSpaceLabel(space)) } catch { (read, name) = (false, nil) }
        guard isCurrent(asked) else { return nil }
        nameReads[space] = nil
        guard read else { return nil }
        update { $0.labelsBySpace[space] = .some(name) }
        keep()
        return name
    }

    /// Reads who is in a space. Whoever made it asks its own host; anyone else
    /// reads the list the group publishes to its members, which may be none:
    /// nobody is the honest answer then. A read that fails leaves the list
    /// there was. `membersUnread` has both.
    @discardableResult
    public func loadMembers(_ space: String) async -> [Member] {
        guard let account, !space.isEmpty else { return [] }
        let service = account.service
        let read: Bool, list: [Member]?
        do {
            (read, list) = (true, SpaceService.isOwnSpace(space, did: account.did)
                ? try await service.listMembers(space) : try await service.readPublishedMembers(space))
        } catch {
            (read, list) = (false, nil)
        }
        guard isCurrent(account) else { return [] }
        let members = list ?? (read ? [] : membersBySpace[space] ?? [])
        update {
            $0.membersBySpace[space] = members
            if list == nil { $0.membersUnread.insert(space) } else { $0.membersUnread.remove(space) }
            if read { $0.membersFailed.remove(space) } else { $0.membersFailed.insert(space) }
        }
        return members
    }

    /// The groups this account made, with how many are in each, itself too:
    /// nil where nobody could see. Said before the account's data is deleted,
    /// and its groups with it (docs/design/account-deletion.md §6).
    ///
    /// - Parameter asked: only those whose members have been asked for, so
    ///   that one still being read isn't said to be out of sight.
    public func ownGroups(asked: Bool = false) -> [DeletionGroup] {
        groups.filter { $0.mine && (!asked || membersBySpace[$0.uri] != nil) }.map { group in
            let members = membersUnread.contains(group.uri) ? nil : membersBySpace[group.uri], name = (labelsBySpace[group.uri] ?? nil) ?? ""
            return DeletionGroup(name: name.isEmpty ? GroupPage.nameless : name, people: members.map { Set($0.map(\.did) + [group.authority]).count })
        }
    }

    /// Lets someone in, or changes what they may do.
    @discardableResult
    public func addMember(_ space: String, did: String, read: Bool = true, write: Bool = true) async -> Bool {
        guard let account, !space.isEmpty, !did.isEmpty else { return false }
        do {
            try await account.service.putMember(space, did: did, read: read, write: write)
        } catch {
            return refused(account, error, "Couldn’t add that member.")
        }
        guard isCurrent(account) else { return false }
        let member = Member(did: did, read: read, write: write)
        update {
            if let at = $0.membersBySpace[space]?.firstIndex(where: { $0.did == did }) {
                $0.membersBySpace[space]?[at] = member
            } else {
                $0.membersBySpace[space, default: []].append(member)
            }
        }
        return true
    }

    @discardableResult
    public func removeMember(_ space: String, did: String) async -> Bool {
        guard let account, !space.isEmpty, !did.isEmpty else { return false }
        do {
            try await account.service.removeMember(space, did: did)
        } catch {
            return refused(account, error, "Couldn’t remove that member.")
        }
        guard isCurrent(account) else { return false }
        update { $0.membersBySpace[space, default: []].removeAll { $0.did == did } }
        return true
    }

    /// The host's own words when it has some.
    private func refused(_ asked: Account, _ error: any Error, _ words: String) -> Bool {
        if isCurrent(asked) { host?.toasts.push(nonEmpty(XRPCError(error).message) ?? words, .error) }
        return false
    }

    /// Deletes a space with everything in it. Its members can't reach it any
    /// more, but what another app has already read of it is out of reach: say
    /// so before calling this.
    @discardableResult
    public func deleteGroup(_ space: String) async -> Bool {
        guard let account, !space.isEmpty else { return false }
        update { $0.busy = true }
        do {
            try await account.service.deleteSpace(space)
        } catch {
            _ = fail(account, error, "Couldn’t delete the space.")
            return false
        }
        guard isCurrent(account) else { return false }
        update {
            $0.groups.removeAll { $0.uri == space }
            $0.membersBySpace[space] = nil
            $0.membersUnread.remove(space)
            $0.membersFailed.remove(space)
            $0.busy = false
        }
        keep()
        return true
    }

    // MARK: What this device keeps

    private nonisolated static func cacheKey(_ did: String) -> String { "tracker-spaces-\(did)" }

    /// `writeCache`: enough for the next launch to know at once whether to
    /// show the spaces, before any probe.
    private func keep() {
        guard let account, let host else { return }
        let kept = Kept(supported: supported, personal: personal, groups: groups, names: labelsBySpace.compactMapValues(\.self))
        host.kv.setString(kept.json.stringify(), forKey: Self.cacheKey(account.did))
    }

    #if DEBUG
    /// What an earlier launch of a preview kept: these spaces, or nil for
    /// none, since they didn't work.
    nonisolated static func remember(_ uris: [String]?, of did: String, in kv: any KeyValueStore) {
        let found = sort(uris ?? [], for: did)
        let kept = Kept(supported: uris != nil, personal: found.personal, groups: found.groups, names: [:])
        kv.setString(kept.json.stringify(), forKey: cacheKey(did))
    }
    #endif

    private struct Kept {
        var supported: Bool
        var personal: String?
        var groups: [Group]
        /// Only the names there are: a group with none may be given one, so it
        /// is asked about again at the next launch.
        var names: [String: String]

        init(supported: Bool, personal: String?, groups: [Group], names: [String: String]) {
            self.supported = supported
            self.personal = personal
            self.groups = groups
            self.names = names
        }

        /// nil: nothing kept, or nothing that reads. A space an earlier build
        /// kept in the alpha's form is left out: no host knows it by that.
        init?(_ text: String?) {
            guard let text, let kept = (try? TrackerJSON.decode(Data(text.utf8)))?.objectValue else { return nil }
            supported = jsTruthy(kept["supported"])
            personal = kept["personal"]?.stringValue.flatMap { SpaceURI.isSpace($0) ? $0 : nil }
            groups = (kept["groups"]?.arrayValue ?? []).compactMap { row in
                guard let row = row.objectValue, let uri = row["uri"]?.stringValue, SpaceURI.isSpace(uri),
                      let authority = row["authority"]?.stringValue, let skey = row["skey"]?.stringValue else { return nil }
                return Group(uri: uri, authority: authority, skey: skey, mine: jsTruthy(row["mine"]))
            }
            names = (kept["labelsBySpace"]?.objectValue ?? [:]).filter { SpaceURI.isSpace($0.key) }.compactMapValues { nonEmpty($0.stringValue) }
        }

        var json: OrderedJSON {
            .object([
                .init("supported", .bool(supported)),
                .init("personal", personal.map(OrderedJSON.string) ?? .null),
                .init("groups", .array(groups.map { group in
                    .object([.init("uri", .string(group.uri)), .init("authority", .string(group.authority)),
                             .init("skey", .string(group.skey)), .init("mine", .bool(group.mine))])
                })),
                .init("labelsBySpace", .object(names.sorted { $0.key < $1.key }.map { .init($0.key, .string($0.value)) })),
            ])
        }
    }
}

private func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
