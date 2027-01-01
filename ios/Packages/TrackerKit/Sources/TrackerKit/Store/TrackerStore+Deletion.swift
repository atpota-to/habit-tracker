// What the store does about an account whose data goes
// (docs/design/account-deletion.md §4.6, §7, §8): it holds still while the
// deletion runs, lets go of the account's copies when it is over, and asks
// first when a queue comes back to an account that was emptied meanwhile.

import Foundation

extension TrackerStore {
    /// Whether anything here may read or write that account: false from the
    /// moment its deletion is confirmed (§7). Asked of what is kept on the
    /// device, never of memory, by everything that queues, sends, reads or
    /// saves.
    public func mayWrite(_ did: String?) -> Bool { DeletionFlags(kv: kv).mayWrite(did) }

    /// At Confirm, once the flag is written: lets go of the account as a switch
    /// does, so that an answer still under way is dropped. The queue stays, for
    /// a Stop to give back. A clock only this device holds is dropped: it is a
    /// record of an account that is being deleted.
    ///
    /// - Returns: the pass that was sending, for the caller to wait for.
    func closeForDeletion() -> Task<Void, Never>? {
        guard let did else { return nil }
        if isLocalClock() {
            runningTimer = nil
            snapshots.save(snapshot, did: did)
        }
        reset()
        return leftPasses[did]
    }

    /// Waits for the pass `closeForDeletion` left, ten seconds at most: a
    /// request that never comes back can't keep a deletion from beginning, and
    /// what it still saves is found when the host is asked what is left.
    func settle(_ pass: Task<Void, Never>?) async {
        guard let pass else { return }
        await wait(atMost: .seconds(10)) { await pass.value }
    }

    /// How many trackers, entries and records the account holds, as the page
    /// that offers to delete them says (§5.3).
    public var deletionCounts: DeletionCounts { DeletionCounts(slices, isClockRunning: runningTimer != nil && !isLocalClock()) }

    /// Every space of an account this device knows of, for its deletion (§6):
    /// what `spaces` keeps of them, and what the account's copy here names.
    public func spacesKnown(of did: String, _ spaces: SpaceStore) -> [String] {
        var seen: Set<String> = []
        return ((did == self.did ? spaces.allSpaceUris : []) + spaces.kept(of: did) + spacesNamed(by: did)).filter { seen.insert($0).inserted }
    }

    private func spacesNamed(by did: String) -> [String] {
        let held = did == self.did ? snapshot : snapshots.snapshot(did: did)
        guard let held else { return [] }
        var seen: Set<String> = [], uris: [String] = []
        let lists = [held.trackers, held.folders, held.challenges, held.participations, held.entryParts, held.folderParts]
        for record in (lists.compactMap(\.self) + (held.entriesByTracker ?? [:]).values).joined() {
            guard let space = SpaceURI.parse(record.uri), let uri = SpaceURI.build(authority: space.authority, type: space.type, skey: space.skey),
                  seen.insert(uri).inserted else { continue }
            uris.append(uri)
        }
        return uris
    }

    /// How many of an account's changes were never sent. A past copy of Apple
    /// Health's isn't one.
    func unsent(of did: String) -> Int { outbox.pending(for: did) }

    /// Drops everything the store keeps of an account that isn't bound: its
    /// snapshot, its queue with what the queue's log still says of it, its
    /// check-in times, and every value kept under its name.
    ///
    /// - Returns: whether all of it is gone, read back.
    func erase(_ did: String) -> Bool {
        guard !did.isEmpty, did != self.did else { return false }
        forgetAccountOnDevice(did)
        _ = try? outbox.removeQueued { $0.did == did }
        // A log that wasn't written anew still has all of it, for a launch to read.
        let isLogClean = outbox.forgetSent(of: did)
        leftPasses[did] = nil
        ClockMemory(store: kv).forget(did: did)
        for key in valueKeys(of: did) {
            kv.setString(nil, forKey: key)
            kv.setData(nil, forKey: key)
        }
        return isLogClean && outbox.count(for: did) == 0 && !snapshots.holds(did) && valueKeys(of: did).isEmpty
            && ClockMemory(store: kv).readLastClock(did: did) == nil
    }

    /// Every value named for the account (`tracker-share-<did>` and the rest of
    /// §8's table), but the deletion's own flag, which goes last.
    private func valueKeys(of did: String) -> [String] {
        kv.keys(withPrefix: "tracker-").filter { $0.hasSuffix("-\(did)") && $0 != DeletionFlags.key(did: did) }
    }

    // MARK: Signed in again (§4.6)

    private static func firstDrainKey(_ did: String) -> String { "tracker-first-drain-\(did)" }

    /// Someone signed in, before the account is bound. A device that was signed
    /// out has no session to hear by that the account was emptied, and may have
    /// kept a queue: that one is asked about before it is sent (`mayStillSend`).
    /// Kept on the device, since the app may close before the host answers.
    func signedIn(_ did: String) {
        guard !did.isEmpty else { return }
        kv.setString(outbox.count(for: did) > 0 ? "1" : nil, forKey: Self.firstDrainKey(did))
    }

    /// Before a pass: whether what is queued may go. In the first after a
    /// sign-in the host is asked what the account holds. When it holds nothing
    /// of the app's and no first run is waiting to be sent, its data was
    /// deleted from another device: the queue goes, and is said to have gone.
    /// No answer waits, as being offline does.
    func mayStillSend(_ did: String, generation: Int) async -> Bool {
        let key = Self.firstDrainKey(did)
        guard kv.string(forKey: key) != nil else { return true }
        if outbox.count(for: did) > 0 {
            let present = await services.listRepoCollections(did: did)
            guard generation == self.generation else { return false }
            guard let present else {
                retryLater(nil)
                return false
            }
            let firstRun = outbox.ops(for: did).contains { $0.type == .put && $0.collection == TrackerCollection.preferences.nsid }
            if AccountDeletion.ours(present).isEmpty, !firstRun { return emptied(did, key: key) }
        }
        kv.setString(nil, forKey: key)
        return true
    }

    private func emptied(_ did: String, key: String) -> Bool {
        // Past copies of Apple Health's go too, and are nobody's loss.
        let lost = unsent(of: did)
        guard let gone = try? outbox.removeQueued(where: { $0.did == did }) else { return false }
        outbox.store()
        kv.setString(nil, forKey: key)
        for op in gone { journal.flushed(op, dropped: true) }
        sync.set(pending: outbox.count(for: did), syncing: false)
        if lost > 0 {
            toasts.push(AccountDeletionWords.emptied(lost, locale: clock.locale), ttl: AccountDeletionWords.heardTTL, tellsOfLoss: true)
        }
        // What the queue showed goes from the screen too.
        let generation = generation
        Task {
            guard generation == self.generation else { return }
            await load()
        }
        return false
    }
}
