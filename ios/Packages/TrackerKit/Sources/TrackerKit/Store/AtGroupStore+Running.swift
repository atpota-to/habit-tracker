// What a person does as a group, through their own session as it: its details,
// who is in it, its roles and rules, who may see it and take part
// (docs/ios/port/02-store.md §2.23a; `src/state/groupStore.js`, "as the group").
//
// The host decides each write by the person's roles there. One refused for want
// of a session marks the group as signed out of, so its page offers to sign in.
//
// Several people may run a group, and its records are written whole. So the one
// about to be written is read again first, and only what was changed here since
// it was shown (`from`) goes over it: what someone else changed or took away
// meanwhile isn't put back (C-297). That read asks the group's own host alone,
// and whatever else a write waits for comes before it, so what it stands on is
// as new as it can be (C-299).

import Foundation

extension AtGroupStore {
    /// The group's roster as it is now, for a write over a record in it. Who
    /// has confirmed is each member's to say, and their hosts may take their
    /// time, so that stays as it was last heard.
    private func readAgain(_ at: Account, _ group: String) async throws -> AtGroupRoster {
        let own = try await ownRoster(at, group), held = groups[group]?.roster
        hold(own.confirmed(asIn: held), of: group)
        keepRead(of: group, at)
        // Someone let in since: nobody has heard yet whether they confirmed.
        if let held, own.members.contains(where: { held.member($0.did) == nil }) { Task { await loadRoster(group) } }
        return own
    }

    private func ownRoster(_ at: Account, _ group: String) async throws -> AtGroupRoster {
        let roster = try await fresh(at, group) { try await at.service.ownRoster(group) }
        try mayGoOn(at)
        return roster
    }

    /// Its details and how people join, as they are now.
    private func profileAgain(_ at: Account, _ group: String) async throws -> AtGroupProfile {
        let profile = try await fresh(at, group) { try await at.service.profile(group) }
        try mayGoOn(at)
        edit(group) {
            $0.profile = profile
            $0.profileState = .ready
        }
        return profile
    }

    // MARK: The session

    /// Signs the app in as the group, on its host's own page. `.refused` is for
    /// whoever asked to say, with the host's words; `.failed` is said here.
    public func signIn(asGroup group: String) async -> AtGroupSignIn {
        guard let at = bound(group), let signIn else { return .cancelled }
        let end = await signIn(group, at.did)
        guard holds(at) else { return .cancelled }
        switch end {
        case .signedIn:
            at.changed(group)
            edit(group) {
                $0.session = AtGroupSession(isSignedIn: true)
                $0.sessionState = .ready
            }
        case .refused:
            at.changed(group)
            signedOut(of: group)
        case .failed(let error):
            failed(group, error, "Couldn’t reach the group’s host.")
        case .cancelled:
            break
        }
        return end
    }

    public func signOut(ofGroup group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t sign out of the group.", { try await at.service.signOut(group) },
                         then: { signedOut(of: group) }) != nil
    }

    // MARK: Its details, and how people join

    /// Saves what `patch` changes of the group's name, about and website, and a
    /// new picture. What it leaves out stays as it is. The picture goes up
    /// first: that may take a while, and the details are read after it.
    public func saveProfile(_ group: String, _ patch: AtGroupAboutPatch, picture: (any PreparedImage)? = nil) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t save the group’s details.", {
            var patch = patch
            if let picture {
                patch.avatar = try await at.service.uploadAvatar(group, picture)
                try mayGoOn(at)
            }
            let before = try await profileAgain(at, group)
            // A group with a description and no name is worse than none.
            guard before.about != nil || patch.displayName != nil else { throw Refusal(words: AtGroupAdmin.detailsGone) }
            let record = try await at.service.saveAbout(group, before.about, patch)
            return AtGroupProfile(about: .init(read: record), config: before.config)
        }, then: { saved in
            edit(group) {
                $0.profile = AtGroupProfile(about: saved.about, config: $0.profile?.config ?? saved.config)
                $0.profileState = .ready
            }
            keep()
        }) != nil
    }

    public func setJoinPolicy(_ group: String, _ policy: AtGroupJoinPolicy) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t change who can join.", {
            var config = try await profileAgain(at, group).config ?? .init()
            try await at.service.saveJoinPolicy(group, policy, others: config.others)
            config.joinPolicy = policy.rawValue
            return config
        }, then: { config in
            edit(group) { $0.profile?.config = config }
            keep()
        }) != nil
    }

    // MARK: Who is in it

    /// Lets someone who asked in: writing their membership is what answers them.
    /// Nobody is let in who took their request back, or was turned down by
    /// someone else.
    public func admit(_ group: String, _ member: String, roles: [String] = [AtGrp.memberRole]) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t let them in.", {
            // Someone else may have by now, and given them a role.
            let now = try await readAgain(at, group).member(member)
            if now == nil {
                let waiting = try await fresh(at, group) { try await at.service.joinRequests(group, mayGoOn: { await self.holds(at) }) }
                try mayGoOn(at)
                edit(group) {
                    $0.requests = waiting
                    $0.requestsState = .ready
                }
                guard waiting.contains(where: { JSText.utf8Equal($0.member, member) }) else { throw Refusal(words: AtGroups.requestGone) }
            }
            return try await at.service.putMembership(group, member: member, roles: AtGroups.merged(now?.roles ?? [], from: [], to: roles),
                                                      createdAt: now?.createdAt, others: now?.others ?? [:])
        }, then: { roles in
            hold(roles, of: member, in: group)
            answered(member, in: group)
        }) != nil
    }

    public func deny(_ group: String, _ member: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t turn the request down.", { try await at.service.denyJoinRequest(group, member: member) },
                         then: { answered(member, in: group) }) != nil
    }

    private func answered(_ member: String, in group: String) {
        edit(group) { $0.requests?.removeAll { JSText.utf8Equal($0.member, member) } }
    }

    /// Changes a member's roles to `roles`, from the ones they were shown with.
    /// When they came in stays.
    public func setRoles(_ group: String, _ member: String, _ roles: [String], from before: [String]) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t change their roles.", {
            guard let now = try await readAgain(at, group).member(member) else { throw Refusal(words: "They aren’t in the group any more.") }
            return try await at.service.putMembership(group, member: member, roles: AtGroups.merged(now.roles, from: before, to: roles),
                                                      createdAt: now.createdAt, others: now.others)
        }, then: { hold($0, of: member, in: group) }) != nil
    }

    /// Puts someone out of the group.
    public func remove(_ group: String, _ member: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t remove them.", { try await at.service.removeMembership(group, member: member) }, then: {
            edit(group) { $0.roster?.members.removeAll { JSText.utf8Equal($0.did, member) } }
        }) != nil
    }

    private func hold(_ roles: [String], of member: String, in group: String) {
        edit(group) {
            if let at = $0.roster?.members.firstIndex(where: { JSText.utf8Equal($0.did, member) }) {
                $0.roster?.members[at].roles = roles
            } else {
                $0.roster?.members.append(AtGroupMember(did: member, roles: roles, createdAt: now, isConfirmed: false))
            }
        }
    }

    /// Invites people, one at a time, and stops at the first that couldn't be.
    ///
    /// - Returns: how many invites were written.
    public func invite(_ group: String, _ people: [String], message: String?) async -> Int {
        guard let at = bound(group) else { return 0 }
        var sent = 0
        for person in people {
            guard await act(at, group, "Couldn’t send an invite.", {
                try await at.service.sendInvite(group, to: person, message: message)
            }) != nil else { break }
            sent += 1
        }
        return sent
    }

    /// Takes an invite back.
    public func revokeInvite(_ group: String, uri: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t take the invite back.", { try await at.service.revokeInvite(group, uri: uri) }, then: {
            edit(group) { $0.sent?.removeAll { JSText.utf8Equal($0.uri, uri) } }
        }) != nil
    }

    // MARK: Tracking

    /// Makes the space the group's trackers and challenges are kept in, unless
    /// it has one; its address. The roster is read first: someone else may have
    /// made it since, and a second would split the group's challenges in two.
    /// Asked for twice at once, both get the one that is made.
    @discardableResult
    public func setUpTracking(_ group: String) async -> String? {
        guard let at = bound(group) else { return nil }
        if let space = groups[group]?.trackerSpace { return space }
        return await at.trackings.value(for: group) { [self] in
            await act(at, group, "Couldn’t set up tracking in the group.", {
                if let space = try await readAgain(at, group).trackerSpace { return space }
                guard let space = try await at.service.createTrackerSpace(group) else { throw JSONValue.unanswered("createSpace") }
                return space
            }, then: { space in
                edit(group) {
                    if $0.roster?.trackerSpace == nil {
                        $0.roster?.spaces.append(AtGroupSpace(space: space, type: AtGrp.trackerSpaceType, createdAt: now))
                    }
                    $0.trackerSpace = $0.roster?.trackerSpace ?? space
                }
                keep()
                refreshSpaces()
            })
        }
    }

    // MARK: Roles

    /// Makes a role, or changes one: `opened` is the draft its editor started
    /// from, nil for a new one.
    public func saveRole(_ group: String, id: String, _ draft: AtGroupRoleDraft, from opened: AtGroupRoleDraft?) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t save the role.", {
            let role = try await readAgain(at, group).role(id)
            guard let opened else {
                guard role == nil else { throw Refusal(words: AtGroups.roleTaken) }
                return try await at.service.putRole(group, id: id, draft)
            }
            guard let role else { throw Refusal(words: "That role is gone.") }
            return try await at.service.putRole(group, id: id, AtGroups.merged(draft, over: role, from: opened), others: role.others)
        }, then: { record in
            let role = AtGroupRole(id: id, read: record)
            edit(group) {
                if let at = $0.roster?.roles.firstIndex(where: { $0.id == id }) { $0.roster?.roles[at] = role } else { $0.roster?.roles.append(role) }
            }
        }) != nil
    }

    /// Takes a role away, unless someone has it. They may have been given it
    /// since its sheet opened: they would be left with a role that is gone, and
    /// whatever is made under its name later.
    public func removeRole(_ group: String, id: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t remove the role.", {
            if let problem = AtGroups.roleDeleteProblem(try await readAgain(at, group), role: id) { throw Refusal(words: problem) }
            try await at.service.deleteRole(group, id: id)
        }, then: {
            edit(group) { $0.roster?.roles.removeAll { $0.id == id } }
        }) != nil
    }

    // MARK: Rules

    /// Makes a rule, at the end, or changes the one `rkey` names, where it is:
    /// `opened` is the draft its editor started from.
    public func saveRule(_ group: String, _ draft: AtGroupRuleDraft, rkey: String? = nil, from opened: AtGroupRuleDraft? = nil) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t save the rule.", {
            let rules = try await readAgain(at, group).rules
            guard let rkey else { return try await at.service.putRule(group, AtGroups.atTheEnd(draft, of: rules)) }
            guard let rule = rules.first(where: { $0.rkey == rkey }) else { throw Refusal(words: "That rule is gone.") }
            return try await at.service.putRule(group, AtGroups.merged(draft, over: rule, from: opened), rkey: rkey, others: rule.others)
        }, then: { saved in
            let rule = AtGroupRule(uri: "\(AtGroups.membersSpace(of: group) ?? "")/\(group)/\(AtGrp.rule)/\(saved.rkey)", rkey: saved.rkey, read: saved.record)
            edit(group) {
                if let at = $0.roster?.rules.firstIndex(where: { $0.rkey == rule.rkey }) { $0.roster?.rules[at] = rule } else { $0.roster?.rules.append(rule) }
                $0.roster?.sortRules()
            }
        }) != nil
    }

    public func removeRule(_ group: String, rkey: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t remove the rule.", { try await at.service.deleteRule(group, rkey: rkey) }, then: {
            edit(group) { $0.roster?.rules.removeAll { $0.rkey == rkey } }
        }) != nil
    }

    /// Moves a rule past the one at `to`, wherever the two are by now: each one
    /// whose place changes is written again, one at a time, with its words as
    /// they are by its turn, and one that has gone by then isn't put back.
    /// Stopped half way, what is shown is read again.
    public func moveRule(_ group: String, from: Int, to: Int) async -> Bool {
        guard let at = bound(group) else { return false }
        let shown = groups[group]?.roster?.rules ?? []
        guard shown.indices.contains(from), shown.indices.contains(to), from != to else { return true }
        let words = "Couldn’t move the rule."
        var written = 0
        let isMoved = await act(at, group, words, {
            var rules = try await readAgain(at, group).rules
            guard let place = rules.firstIndex(where: { $0.rkey == shown[from].rkey }) else { throw Refusal(words: "That rule is gone.") }
            guard let past = rules.firstIndex(where: { $0.rkey == shown[to].rkey }) else { throw Refusal(words: words) }
            // Someone else may have moved it there already.
            let writes = (place < past) == (from < to) ? AtGroups.reorder(rules, from: place, to: past) : []
            for (moved, order) in writes {
                // Not shown before the last of them is written: half a move is no order.
                if written > 0 {
                    try mayGoOn(at)
                    rules = try await ownRoster(at, group).rules
                }
                guard let row = rules.firstIndex(where: { $0.rkey == moved.rkey }) else { continue }
                rules[row].order = order
                try await at.service.putRule(group, AtGroupRuleDraft(title: rules[row].title, text: rules[row].text, order: order),
                                                  rkey: moved.rkey, others: rules[row].others)
                written += 1
            }
            return rules
        }, then: { rules in
            edit(group) {
                $0.roster?.rules = rules
                $0.roster?.sortRules()
            }
        }) != nil
        if !isMoved, written > 0, holds(at) {
            at.changed(group)
            await loadRoster(group)
        }
        return isMoved
    }

    // MARK: Who sees it, finds it and takes part

    /// Whether anyone can read the group's profile, or only its members.
    public func setProfilePublic(_ group: String, _ isPublic: Bool) async -> Bool {
        await changePolicy(group, space: AtGroups.metaSpace(of: group), "Couldn’t change who can see the group.") { $0.with(publicRead: isPublic) }
    }

    /// Which roles read and write in the group's tracker space, from the ones
    /// that were shown. One of the group's own stays: two people may each have
    /// taken out the other's.
    public func setTrackingRoles(_ group: String, space: String, _ roles: [String], from before: [String]) async -> Bool {
        let roster = groups[group]?.roster
        return await changePolicy(group, space: space, "Couldn’t change who takes part.") { policy in
            let next = policy.with(rolesTakingPart: roles, from: before)
            guard next.rolesTakingPart.contains(where: { roster == nil || roster?.role($0) != nil }) else {
                throw Refusal(words: AtGroupAdmin.trackingNobody)
            }
            return next
        }
    }

    /// The policy is read again first, whatever is held of it.
    private func changePolicy(_ group: String, space: String?, _ words: String, _ change: (AtGroupPolicy) throws -> AtGroupPolicy) async -> Bool {
        guard let at = bound(group), let space else { return false }
        return await act(at, group, words, {
            let now = try await fresh(at, group) { try await policy(group, space: space, at) }
            try mayGoOn(at)
            // A sheet that has it open shows what someone else made of it.
            edit(group) { if $0.policies[space] != nil { $0.policies[space] = now } }
            let next = try change(now)
            try await at.service.setPolicy(group, space: space, next)
            return next
        }, then: { next in edit(group) { $0.policies[space] = next } }) != nil
    }

    /// Lists the group where apps find groups, or stops.
    public func setListed(_ group: String, _ isListed: Bool) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t change whether the group can be found.", { try await at.service.setListed(group, isListed) },
                         then: { edit(group) { $0.isListed = isListed } }) != nil
    }
}

private extension AtGroupRoster {
    /// One with no place of its own goes last.
    mutating func sortRules() {
        rules = rules.stableSorted { ($0.order ?? .max) < ($1.order ?? .max) }
    }
}
