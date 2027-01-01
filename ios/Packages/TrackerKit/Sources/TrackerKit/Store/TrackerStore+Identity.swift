// Who this account is, and who invited it (docs/ios/port/02-store.md §1.13,
// §2.20, §3.4, vectors §5.14, §5.19; `src/state/trackerStore.js#saveProfile`
// to `#seedOnboarding`): the app's own profile, the badge worn and the level
// seen, the referral, and first run's last steps.
//
// The level itself is worked out from the records (`Leveling`), never stored.

import Foundation

// MARK: - The profile

public extension TrackerStore {
    /// Merges `patch` into the app's own profile; a key removed, or set to
    /// null, is cleared, and the Bluesky profile's shows again. A picture's
    /// blob is uploaded first, by whoever calls: only the record can wait for
    /// a network.
    @discardableResult
    func saveProfile(_ patch: RecordPatch) async -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        guard await canWrite(.profile) else { return OkResult(ok: false, refusal: .notLoaded(.profile)) }
        var patch = patch
        for (key, change) in patch.changes where change == .set(.null) { patch.remove(key) }
        mergeSingleton(.profile, patch)
        return OkResult(ok: true)
    }

    /// The account's own `app.bsky.actor.profile` record; nil when it has none.
    /// Throws when it couldn't be read.
    func getBskyProfileRecord() async throws -> JSONObject? {
        guard let did else { return nil }
        return try await services.loadBskyProfileRecord(did: did)
    }

    /// Copies the Bluesky profile's name, bio and pictures into the app's own.
    /// The pictures are in the same repo, so their blobs are named again, not
    /// uploaded again. Throws when it couldn't be read.
    @discardableResult
    func importBskyProfile() async throws -> ProfileImportResult {
        let generation = generation
        guard let theirs = try await getBskyProfileRecord() else { return ProfileImportResult(ok: false, empty: true) }
        // Never into the profile of whoever signed in meanwhile.
        guard generation == self.generation else { return ProfileImportResult(ok: false, refused: true) }
        let fields = theirs.filter { ["displayName", "description", "avatar", "banner"].contains($0.key) && jsTruthy($0.value) }
        let saved = await saveProfile(RecordPatch(fields)).ok
        return ProfileImportResult(ok: saved, refused: !saved)
    }
}

// MARK: - Progress

public extension TrackerStore {
    /// Merges `patch` into the badge worn and the level seen. Refused without
    /// a word: whoever watches the level asks again on its own.
    func saveProgress(_ patch: RecordPatch) async {
        guard await canWrite(.progress, quietly: true) else { return }
        mergeSingleton(.progress, patch)
    }

    /// Wears an earned badge beside the account's name; nil takes it off.
    func equipBadge(_ id: String?) async {
        await saveProgress(["equippedBadge": .set(.string(id ?? ""))])
    }

    /// A level was said, on every device: in the public progress record, so
    /// never a level private spaces lifted (`LevelClaim`).
    func markLevelClaimed(_ level: Double) async {
        await saveProgress(["claimedLevel": .set(.int(Int(exactly: max(0, level.rounded(.down))) ?? 0))])
    }

    /// The same on this device alone, where your own level counts whole.
    func markLevelSaid(_ level: Int) {
        guard did != nil else { return }
        levelSaid = max(0, level)
        persist()
    }
}

// MARK: - First run

public extension TrackerStore {
    /// First run was finished or skipped: it never opens again, on any device.
    func completeOnboarding() async {
        await savePreferences(["onboardedAt": .set(.string(nowIso))])
    }

    /// Makes what was picked: a tracker an id, however many picks share it,
    /// then an area for each group that has one. All of it is queued like any
    /// other write, so it works offline. One that counts another app's records
    /// starts counting now, not at the next load, from as far back as its
    /// `past` says; one with a `space` is made there.
    ///
    /// - Returns: the trackers, in the items' order.
    @discardableResult
    func seedOnboarding(items: [SeedItem], groups: [FolderDef]) -> [RepoRecord] {
        guard !noAccount else { return [] }
        var uris: [String: String] = [:]
        var made: [RepoRecord] = []
        var past: [String: SeedPast] = [:]
        for item in items {
            let id = item.id.flatMap { $0.isEmpty ? nil : $0 }
            if let id, uris[id] != nil { continue }
            // No room for the rest (D-43).
            guard let tracker = createTracker(item.substrate, fields: item.fields, space: item.space) else { break }
            if let id { uris[id] = tracker.uri }
            made.append(tracker)
            past[tracker.uri] = item.past
        }
        for group in groups {
            let members = group.ids.compactMap { uris[$0] }
            if !members.isEmpty { createArea(name: group.name, members: members, quiet: true) }
        }
        startConnections(made, past: past)
        return made
    }
}

// MARK: - Who invited this account

extension TrackerStore {
    /// An invite link opened before signing in names who sent it. Once their
    /// DID is known they are offered as `pendingReferrer`, to accept or
    /// decline; nothing is written until then.
    func resolvePendingReferrer() async {
        guard let did else { return }
        if jsTruthy(referral?.value["referrer"]) {
            // Already said, so there is nothing to ask.
            forgetPendingRef()
            if pendingReferrer != nil { pendingReferrer = nil }
            return
        }
        guard let ref = kv.string(forKey: ReferralService.pendingRefKey), !ref.isEmpty else { return }
        let generation = generation
        let referrer = ref.hasPrefix("did:") ? ref : try? await services.resolveHandleToDid(ref)
        guard generation == self.generation else { return }
        guard let referrer, !referrer.isEmpty, referrer != did else {
            // Nobody by that name, or your own link.
            forgetPendingRef()
            return
        }
        pendingReferrer = PendingReferrer(did: referrer, ref: ref)
    }

    /// `clearPendingRef`.
    func forgetPendingRef() {
        kv.setString(nil, forKey: ReferralService.pendingRefKey)
    }
}

public extension TrackerStore {
    /// Says who invited this account, once and for good. The record is only
    /// ever made, never merged into or replaced, so one that can't be read
    /// refuses it (`unconfirmed`): there may be one.
    @discardableResult
    func recordReferral(_ referrerDid: String, via: String = "link") async -> ReferralResult {
        guard let did, !referrerDid.isEmpty else { return ReferralResult(ok: false, reason: .signedOut) }
        guard referrerDid != did else { return ReferralResult(ok: false, reason: .self) }
        guard await canWrite(.referral, quietly: true) else { return ReferralResult(ok: false, reason: .unconfirmed) }
        guard !jsTruthy(referral?.value["referrer"]) else { return ReferralResult(ok: false, reason: .attributed) }
        let collection = TrackerCollection.referral
        let value: JSONObject = ["$type": .string(collection.nsid), "referrer": .string(referrerDid), "via": .string(via),
                                 "createdAt": .string(nowIso)]
        referral = record(collection, "self", value)
        persist()
        enqueuePut(collection, "self", value)
        return ReferralResult(ok: true)
    }

    /// Yes to the invite. The offer and its code go once the answer is
    /// settled; a yes that couldn't be saved keeps both, to be given again.
    @discardableResult
    func acceptReferral() async -> ReferralResult {
        guard let pending = pendingReferrer, !pending.did.isEmpty else { return ReferralResult(ok: false, reason: .noPending) }
        let generation = generation
        let answer = await recordReferral(pending.did)
        guard generation == self.generation else { return answer }
        if answer.ok || answer.reason == .attributed || answer.reason == .self {
            forgetPendingRef()
            if pendingReferrer?.did == pending.did { pendingReferrer = nil }
        }
        return answer
    }

    /// No to it: nothing is written, and it isn't asked again.
    func declineReferral() {
        forgetPendingRef()
        pendingReferrer = nil
    }
}
