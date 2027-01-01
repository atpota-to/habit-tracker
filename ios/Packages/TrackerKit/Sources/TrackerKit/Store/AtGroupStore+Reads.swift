// Reading one group, and the groups to be found (docs/ios/port/02-store.md
// §2.23a; `src/state/groupStore.js`, "finding groups" and "one group").
//
// None of these toasts: what a failed read leaves is on the group's entry, for
// the page that asked to say.

import Foundation

extension AtGroupStore {
    /// Who a group named by its handle or DID is (`resolveGroupRef`), asked once
    /// a session. nil: there is no such group. It throws when nobody could say,
    /// which isn't that.
    public func resolve(_ ref: String) async throws -> String? {
        let typed = JSText.trim(ref)
        if AtGroups.isDID(typed) { return typed }
        let name = AtGroups.cleanRef(typed)
        if AtGroups.isDID(name) { return name }
        guard !name.isEmpty else { return nil }
        if let known = handles[name] { return known }
        guard let at = account, holds(at) else { throw XRPCError.notAuthenticated }
        let found: AtGroupIdentity
        do {
            found = try await at.service.resolve(name)
        } catch {
            guard holds(at) else { throw CancellationError() }
            if ["GroupNotFound", "InvalidGroup"].contains(XRPCError(error).code) { return nil }
            // One this device kept is found with no signal too.
            if let known = groups.first(where: { $0.value.handle == name })?.key { return known }
            throw error
        }
        guard holds(at) else { throw CancellationError() }
        handles[name] = found.did
        edit(found.did) { $0.handle = found.handle ?? name }
        return found.did
    }

    /// The account's own part in it, when there is an account and `group` is one.
    func bound(_ group: String) -> Account? {
        guard let account, holds(account), AtGroups.isDID(group) else { return nil }
        return account
    }

    private nonisolated static func isClosed(_ error: any Error, and more: String? = nil) -> Bool {
        let error = XRPCError(error)
        return error.status == 403 || ["SpaceNotFound", "NotAuthorized", more].contains(error.code) && error.code != nil
    }

    // MARK: A group

    /// Its name, picture, about and how people join. A group's own host answers
    /// a stranger as if a profile only members read weren't there.
    @discardableResult
    public func loadProfile(_ group: String) async -> AtGroupProfile? {
        guard let at = bound(group) else { return nil }
        if !at.profiles.isReading(group) { edit(group) { $0.profileState = $0.profile == nil ? .loading : .ready } }
        return await at.profiles.value(for: group) { [self] in
            do {
                let profile = try await fresh(at, group) { try await at.service.profile(group) }
                guard holds(at) else { return nil }
                edit(group) {
                    $0.profile = profile
                    $0.profileState = .ready
                }
                keepRead(of: group, at)
                return profile
            } catch {
                if holds(at) { edit(group) { $0.profileState = Self.isClosed(error) ? .closed : .error } }
                return nil
            }
        }
    }

    /// Who is in it and who confirmed, its roles, rules and spaces: for its
    /// members alone. Every member's host is asked, so this is for a screen that
    /// shows who they are or how many.
    @discardableResult
    public func loadRoster(_ group: String) async -> AtGroupRoster? {
        guard let at = bound(group) else { return nil }
        markReading(group, with: at.rosters)
        return await at.rosters.value(for: group) { [self] in
            do {
                let roster = try await fresh(at, group) { try await at.service.roster(group) }
                guard holds(at) else { return nil }
                at.timesAsked[group, default: 0] += 1
                hold(roster, of: group)
                keepRead(of: group, at)
                return groups[group]?.roster
            } catch {
                return rosterFailed(error, of: group, at)
            }
        }
    }

    /// The same without who else confirmed: what the group wrote, and whether
    /// this account did (`groupStore.js#loadRoster`). Enough for its roles, for
    /// letting people in and for hearing that it was let in, and two hosts are
    /// asked, however many are in the group.
    @discardableResult
    func loadOwnRoster(_ group: String) async -> AtGroupRoster? {
        guard let at = bound(group) else { return nil }
        if at.rosters.isReading(group) { return await loadRoster(group) }
        markReading(group, with: at.ownRosters)
        return await at.ownRosters.value(for: group) { [self] in
            let asked = at.timesAsked[group]
            do {
                let roster = try await fresh(at, group) { try await at.service.rosterForYou(group) }
                guard holds(at) else { return nil }
                if at.timesAsked[group] == asked {
                    hold(roster, of: group)
                    keepRead(of: group, at)
                }
                return groups[group]?.roster
            } catch {
                guard at.timesAsked[group] == asked else { return groups[group]?.roster }
                return rosterFailed(error, of: group, at)
            }
        }
    }

    private func markReading(_ group: String, with reads: SharedReads<String, AtGroupRoster?>) {
        if !reads.isReading(group) { edit(group) { $0.rosterState = $0.roster == nil ? .loading : .ready } }
    }

    private func rosterFailed(_ error: any Error, of group: String, _ at: Account) -> AtGroupRoster? {
        guard holds(at) else { return nil }
        let isClosed = Self.isClosed(error, and: "AccountNotAuthorized")
        edit(group) {
            $0.rosterState = isClosed ? .closed : .error
            // For its members alone, and this account isn't one, or was
            // put out: what is held isn't its to go by any more (C-299).
            if isClosed { ($0.roster, $0.trackerSpace, $0.lastCount) = (nil, nil, nil) }
        }
        if isClosed {
            at.timesAsked[group, default: 0] += 1
            keepRead(of: group, at)
        }
        return nil
    }

    /// Who confirmed is as it was last heard where this read can't say.
    func hold(_ roster: AtGroupRoster, of group: String) {
        edit(group) {
            $0.roster = roster.confirmed(asIn: $0.roster)
            $0.rosterState = .ready
            $0.trackerSpace = roster.trackerSpace
            $0.lastCount = $0.memberCount
        }
    }

    /// How many are in each of this account's groups, for a screen that says so
    /// (`loadMemberCounts`): the members of those not read yet, two groups at a
    /// time. Nothing while it is at it already.
    public func loadMemberCounts() async {
        guard let at = account, holds(at), !at.isCounting else { return }
        at.isCounting = true
        defer { at.isCounting = false }
        await sweep(mine.filter { groups[$0]?.roster?.hasAskedAll != true && groups[$0]?.rosterState != .closed }, at, atOnce: 2) {
            _ = await $0.loadRoster($1)
        }
    }

    /// What a group's page reads: its profile and everyone in it where they
    /// aren't in yet, or again with `force`, and for someone who asked to join and still
    /// isn't in it, whether their request waits.
    public func loadGroup(_ group: String, force: Bool = false) async {
        guard let at = bound(group) else { return }
        let entry = groups[group]
        async let profile: Void = {
            if force || entry?.profile == nil || entry?.profileState == .error { _ = await loadProfile(group) }
        }()
        async let roster: Void = {
            if force || entry?.roster?.hasAskedAll != true || entry?.rosterState == .error { _ = await loadRoster(group) }
        }()
        _ = await (profile, roster)
        guard holds(at), asked[group] != nil, groups[group]?.roster?.member(at.did) == nil else { return }
        // A roster that couldn't be read may have them in it by now.
        guard [.ready, .closed].contains(groups[group]?.rosterState) else { return }
        guard case .gone = await at.service.myJoinRequest(group), holds(at) else { return }
        // Let in between the two reads, their request is gone as well. The
        // roster says which it was.
        let now = await loadRoster(group)
        guard holds(at), [.ready, .closed].contains(groups[group]?.rosterState) else { return }
        if now?.member(at.did) == nil { forgetAsked(group) } else { await letIn(group, at) }
    }

    /// Whether this account is signed in as the group.
    @discardableResult
    public func loadSession(_ group: String) async -> AtGroupSession? {
        guard let at = bound(group) else { return nil }
        edit(group) { $0.sessionState = $0.session == nil ? .loading : .ready }
        do {
            let session = try await fresh(at, group) { try await at.service.session(group) }
            guard holds(at) else { return nil }
            edit(group) {
                $0.session = session
                $0.sessionState = .ready
            }
            return session
        } catch {
            if holds(at) { edit(group) { $0.sessionState = .error } }
            return nil
        }
    }

    /// The host has no session as the group for this account, whatever was
    /// heard before: what only that session could read goes with it.
    func signedOut(of group: String) {
        edit(group) {
            $0.session = .signedOut
            $0.sessionState = .ready
            $0.requests = nil
            $0.requestsState = .idle
        }
    }

    /// Whether a call as the group was refused for want of a session.
    nonisolated static func isSignedOut(_ error: any Error) -> Bool {
        XRPCError(error).code == "GROUP_SESSION_MISSING"
    }

    // MARK: Running one

    /// Who waits to be let in, as the group.
    @discardableResult
    public func loadRequests(_ group: String) async -> [AtGroupRequest]? {
        guard let at = bound(group) else { return nil }
        edit(group) { $0.requestsState = $0.requests == nil ? .loading : .ready }
        do {
            let requests = try await fresh(at, group) {
                try await at.service.joinRequests(group, mayGoOn: { await self.holds(at) })
            }
            guard holds(at) else { return nil }
            edit(group) {
                $0.requests = requests
                $0.requestsState = .ready
            }
            return requests
        } catch {
            guard holds(at) else { return nil }
            if Self.isSignedOut(error) {
                signedOut(of: group)
            } else if ["Forbidden", "ScopeMissing", "ScopeMissingError", "NotAuthorized"].contains(XRPCError(error).code) {
                edit(group) {
                    $0.requests = nil
                    $0.requestsState = .refused
                }
            } else {
                edit(group) { $0.requestsState = .error }
            }
            return nil
        }
    }

    /// What its host lets this account give, for the role editor.
    public func loadDetail(_ group: String) async {
        guard let at = bound(group) else { return }
        let detail = await at.service.detail(group)
        guard holds(at) else { return }
        edit(group) {
            if let detail { $0.detail = .says(detail) } else if $0.detail == .unread { $0.detail = .silent }
        }
    }

    /// Who may read and write in one of its spaces, as the group. `quiet`: a
    /// row's value read in passing, which toasts nothing when it can't be.
    @discardableResult
    public func loadPolicy(_ group: String, space: String, quiet: Bool = false) async -> AtGroupPolicy? {
        guard let at = bound(group) else { return nil }
        do {
            let policy = try await fresh(at, group) { try await policy(group, space: space, at) }
            guard holds(at) else { return nil }
            edit(group) { $0.policies[space] = policy }
            return policy
        } catch {
            guard holds(at) else { return nil }
            if !quiet { failed(group, error, "Couldn’t read the space’s settings.") } else if Self.isSignedOut(error) { signedOut(of: group) }
            return nil
        }
    }

    /// A space whose policy the host doesn't say has one all the same: taken
    /// for none, the next change would write every grant away.
    func policy(_ group: String, space: String, _ at: Account) async throws -> AtGroupPolicy {
        guard let policy = try await at.service.policy(group, space: space) else { throw JSONValue.unanswered("getSpace") }
        return policy
    }

    /// Whether apps can find it, as the group; nil when that couldn't be read.
    @discardableResult
    public func loadListed(_ group: String) async -> Bool? {
        guard let at = bound(group) else { return nil }
        do {
            let isListed = try await fresh(at, group) { try await at.service.isListed(group) }
            guard holds(at) else { return nil }
            edit(group) { $0.isListed = isListed }
            return isListed
        } catch {
            if holds(at), Self.isSignedOut(error) { signedOut(of: group) }
            return nil
        }
    }

    /// The invites it has out.
    @discardableResult
    public func loadInvitesSent(_ group: String) async -> [AtGroupSentInvite]? {
        guard let at = bound(group) else { return nil }
        edit(group) { $0.sentState = $0.sent == nil ? .loading : .ready }
        do {
            let sent = try await fresh(at, group) { try await at.service.invitesSent(group) }
            guard holds(at) else { return nil }
            edit(group) {
                $0.sent = sent
                $0.sentState = .ready
            }
            return sent
        } catch {
            guard holds(at) else { return nil }
            let error = XRPCError(error)
            let isRefused = error.status == 501 || ["Forbidden", "NotAuthorized", "MethodNotImplemented"].contains(error.code)
            edit(group) {
                if isRefused { $0.sent = nil }
                $0.sentState = isRefused ? .refused : .error
            }
            return nil
        }
    }

    // MARK: Finding and starting one

    /// The groups that asked to be found, and the first twenty's profiles. One
    /// only its members see never gets a profile, so it stays off the list.
    public func loadDiscover() async {
        guard let at = account, holds(at), status != .off, discover.state != .loading else { return }
        update { $0.discover.state = .loading }
        do {
            let rows = try await at.service.declaredGroups()
            guard holds(at) else { return }
            guard let rows else { return update { $0.discover.state = .off; $0.discover.list = [] } }
            let found = rows.filter { !JSText.utf8Equal($0.did, at.did) }
            update {
                for row in found where row.handle != nil && $0.groups[row.did]?.handle == nil {
                    $0.groups[row.did, default: AtGroupEntry(did: row.did)].handle = row.handle
                }
                $0.discover.list = AtGroups.unique(found.map(\.did))
                $0.discover.state = .ready
            }
            for group in discover.list.prefix(20) where ![.ready, .closed].contains(groups[group]?.profileState) {
                Task { await loadProfile(group) }
            }
        } catch {
            if holds(at) { update { $0.discover.state = .error } }
        }
    }

    /// The host New group starts groups on, asked until it answers. nil: there
    /// is none, or it didn't (`host` says which).
    @discardableResult
    public func loadHost() async -> AtGroupHost? {
        if case .unread = host, let at = account, holds(at) {
            // A call that failed isn't a no: it is asked again next time.
            guard let read = try? HostRead(await at.service.host()), holds(at) else { return nil }
            update { $0.host = read }
        }
        if case .at(let host) = host { return host }
        return nil
    }
}

private extension AtGroupStore.HostRead {
    init(_ host: AtGroupHost?) {
        self = host.map(Self.at) ?? .absent
    }
}
