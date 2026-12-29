// What a person does about a group: asks to join, comes in, leaves, turns an
// invite down, starts one, ends one (docs/ios/port/02-store.md §2.23a;
// `src/state/groupStore.js`, "as the person").
//
// Each is its own request, never queued: offline it fails, and says so.

import Foundation

extension AtGroupStore {
    public enum JoinResult: Sendable, Hashable {
        /// In the group, and confirmed.
        case admitted
        /// Asked: the group decides.
        case pending
        /// The host answered neither. Said in a toast.
        case unknown
        /// Said in a toast, unless the account went meanwhile.
        case failed
    }

    public enum StartResult: Sendable, Hashable {
        /// Its DID.
        case made(String)
        /// `words` for the form to show, "" when the account went meanwhile.
        /// `code`: the host's, `HandleTaken` among them.
        case failed(words: String, code: String?)
    }

    // MARK: One thing done

    /// Does `write` at the network and then `change` here, for the account it
    /// was asked by. nil: it failed, which is said in `words` or the host's
    /// own, or the account went, and then nothing is changed or said.
    @discardableResult
    func act<T>(_ at: Account, _ group: String, _ words: String, _ write: () async throws -> T,
                then change: (T) -> Void = { _ in }) async -> T? {
        guard holds(at) else { return nil }
        do {
            let answer = try await write()
            guard holds(at) else { return nil }
            at.changed(group)
            change(answer)
            return answer
        } catch {
            if holds(at) { failed(group, error, words) }
            return nil
        }
    }

    /// Between two writes of one action: the second isn't sent for an account
    /// that has gone, or whose data is being deleted.
    func mayGoOn(_ at: Account) throws {
        guard holds(at) else { throw CancellationError() }
    }

    /// The exception: an account's own side of a membership follows the group's
    /// even when the app is in another account by then, since nothing would
    /// write it later. Never once its data is being deleted.
    private func mayFollow(_ at: Account) -> Bool {
        home?.mayWrite(at.did) == true
    }

    /// Why a write wasn't sent after all, once the group was read again for it.
    struct Refusal: Error {
        let words: String
    }

    /// `fail`: the host's refusal by its code, else `words`.
    func failed(_ group: String, _ error: any Error, _ words: String) {
        if let refusal = error as? Refusal {
            home?.toasts.push(refusal.words, .error)
            return
        }
        guard !Self.isSignedOut(error) else {
            signedOut(of: group)
            home?.toasts.push("Sign in as the group first.", .info)
            return
        }
        home?.toasts.push(AtGroups.errorWords(error, fallback: words), .error)
    }

    private func refuses(_ error: any Error, _ codes: String...) -> Bool {
        codes.contains(XRPCError(error).code ?? "")
    }

    // MARK: Coming in and leaving

    /// Asks to join, or takes up an invite by its address (`AtGroupInvite.uri`).
    /// Let in at once, this account's side is written too.
    public func join(_ group: String, message: String? = nil, invite: String? = nil) async -> JoinResult {
        guard let at = bound(group) else { return .failed }
        let words = "Couldn’t ask to join."
        // The group may let them in before its answer is here (`asking`).
        asking[group] = now
        keep()
        let outcome = await act(at, group, words, {
            let outcome = try await at.service.requestJoin(group, message: message, invite: invite)
            if outcome == .admitted, !holds(at), mayFollow(at) { try? await at.service.confirmMembership(group) }
            return outcome
        }, then: { outcome in
            switch outcome {
            case .pending: markAsked(group)
            case .unknown:
                stopAsking(group)
                home?.toasts.push(words, .error)
            case .admitted: break
            }
        })
        switch outcome {
        case .pending: return .pending
        case .unknown: return .unknown
        case .admitted:
            if await confirm(group, at) { return .admitted }
            // The group let them in all the same: its page offers Confirm, and
            // the next read of the groups writes it as for any request sent.
            if holds(at) {
                markAsked(group)
                await loadRoster(group)
            }
            return .failed
        case nil:
            // In another account by now, it stays kept for this one.
            if holds(at) { stopAsking(group) }
            return .failed
        }
    }

    private func markAsked(_ group: String) {
        asking[group] = nil
        update { $0.asked[group] = $0.now }
        keep()
    }

    private func stopAsking(_ group: String) {
        asking[group] = nil
        keep()
    }

    func forgetAsked(_ group: String) {
        guard asked[group] != nil else { return }
        update { $0.asked[group] = nil }
        keep()
    }

    /// Takes a request to join back. One the host doesn't have is as good as
    /// taken back, unless the group has let this account in, which its roster says.
    public func withdrawRequest(_ group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t withdraw the request.", {
            do { try await at.service.cancelJoinRequest(group) } catch where refuses(error, "JoinRequestNotFound") { return false }
            return true
        }, then: { wasWaiting in
            forgetAsked(group)
            if !wasWaiting { Task { await loadRoster(group) } }
        }) != nil
    }

    /// Writes this account's side of a membership the group already granted.
    public func confirm(_ group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await confirm(group, at)
    }

    private func confirm(_ group: String, _ at: Account) async -> Bool {
        await act(at, group, "Couldn’t confirm it.", { try await at.service.confirmMembership(group) }, then: { joined(group, at) }) != nil
    }

    public func leave(_ group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t leave the group.", {
            try await at.service.leave(group) { await self.mayFollow(at) }
        }, then: {
            left(group, at)
            Task { await loadRoster(group) }
        }) != nil
    }

    /// Turns an invite down. Its host takes it back where it can; either way it
    /// stays gone on this device.
    public func declineInvite(_ group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t turn the invite down.", {
            do {
                try await at.service.declineInvite(group)
            } catch where refuses(error, "InviteNotFound", "MethodNotImplemented") || XRPCError(error).status == 501 {}
        }, then: {
            update {
                $0.invites.removeAll { $0.group == group }
                $0.declined[group] = $0.now
            }
            keep()
        }) != nil
    }

    /// Forgets something that happened: it was read, or acted on.
    public func dismiss(_ event: AtGroupEvent) {
        guard events.contains(event) else { return }
        update { $0.events.removeAll { $0 == event } }
        keep()
    }

    // MARK: Starting and ending one

    /// Starts a group on the app's own group host, with this account as its
    /// founder and admin, and confirms its place there. The form says what went
    /// wrong, so nothing here toasts.
    public func startGroup(address: String, domain: String, name: String, description: String, joinPolicy: AtGroupJoinPolicy,
                           isProfilePublic: Bool) async -> StartResult {
        guard let at = account, holds(at) else { return .failed(words: "Not signed in.", code: nil) }
        let gone = StartResult.failed(words: "", code: nil), handle = "\(address).\(domain)"
        let made: String?
        do {
            made = try await at.service.createGroup(handle: handle, displayName: name, description: description, joinPolicy: joinPolicy,
                                                    metaPublicRead: isProfilePublic)
        } catch {
            guard holds(at) else { return gone }
            return .failed(words: AtGroups.errorWords(error, fallback: "Couldn’t start the group."), code: XRPCError(error).code)
        }
        // Best effort: unconfirmed, the group's page offers it.
        if let made, mayFollow(at) { try? await at.service.confirmMembership(made) }
        guard holds(at) else { return gone }
        guard let made else { return .failed(words: "The host didn’t say what it made.", code: nil) }
        handles[handle] = made
        edit(made) {
            $0.handle = handle
            $0.profile = AtGroupProfile(about: .init(displayName: name, description: description), config: .init(joinPolicy: joinPolicy.rawValue))
            $0.profileState = .ready
        }
        add(made, at, first: true)
        return .made(made)
    }

    /// Ends the group for good, on its host.
    public func deleteGroup(_ group: String) async -> Bool {
        guard let at = bound(group) else { return false }
        return await act(at, group, "Couldn’t delete the group.", { try await at.service.deleteGroup(group) }, then: {
            update {
                $0.groups[group] = nil
                $0.events.removeAll { $0.group == group }
                $0.handles = $0.handles.filter { $0.value != group }
            }
            left(group, at)
            // Its tracker space ended with it.
            refreshSpaces()
        }) != nil
    }
}
