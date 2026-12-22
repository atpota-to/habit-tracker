// The records an account has one of (docs/ios/port/02-store.md §2.7, §2.27,
// §3.4, vectors §5.34; `src/state/trackerStore.js#confirmSingleton`,
// `#singletonReady`, `#savePreferences`, `#setUnits`, `#syncUnitsViewer`): what
// must be known before one is written, the preferences, and who the figures
// are drawn for.
//
// Each of them is written whole, the new fields over the ones it has, so
// writing one that was never read would erase the rest of it.

import Foundation

extension TrackerStore {
    /// The store holds the record, or has been told there is none.
    func isKnown(_ slice: SingletonSlice) -> Bool {
        self[slice] != nil || known.contains(slice)
    }

    /// The state's own slot for one of them.
    subscript(slice: SingletonSlice) -> RepoRecord? {
        get {
            switch slice {
            case .preferences: preferences
            case .progress: progress
            case .referral: referral
            case .profile: profile
            case .checkins: checkins
            }
        }
        set {
            switch slice {
            case .preferences: preferences = newValue
            case .progress: progress = newValue
            case .referral: referral = newValue
            case .profile: profile = newValue
            case .checkins: checkins = newValue
            }
        }
    }

    /// `confirmSingleton`: is the store's value the record itself, or a
    /// confirmed absence? If not it is read now, when there is a network. A
    /// write of it still queued is what its host will have, so that stands
    /// over the read.
    func confirmSingleton(_ slice: SingletonSlice) async -> Bool {
        if isKnown(slice) { return true }
        guard let did, isOnline else { return false }
        if let under = confirming[slice] { return await under.value }
        let generation = generation, services = services
        let task = Task {
            let answer: Result<RepoRecord?, any Error>
            do {
                answer = .success(try await services.loadSingleton(did: did, collection: slice.collection))
            } catch { answer = .failure(error) }
            // `forgetSession` let go of this task with the rest.
            guard generation == self.generation else { return false }
            confirming[slice] = nil
            guard case .success(let record) = answer else { return false }
            // A load landed meanwhile.
            if isKnown(slice) { return true }
            known.insert(slice)
            self[slice] = queued(slice, did: did) ?? record
            persist()
            return true
        }
        confirming[slice] = task
        return await task.value
    }

    /// The queued put or delete of `slice`, as the record it leaves; nil when
    /// none is queued.
    private func queued(_ slice: SingletonSlice, did: String) -> RepoRecord?? {
        let key = OutboxOp.key(did: did, collection: slice.collection.nsid, rkey: "self")
        guard let op = outbox.op(forKey: key) else { return nil }
        guard op.type == .put, let value = op.record else { return .some(nil) }
        return .some(record(slice.collection, "self", value))
    }

    /// `singletonReady`: the same, saying why when the write is refused; not to
    /// whoever signs in while it asks.
    func singletonReady(_ slice: SingletonSlice) async -> Bool {
        let generation = generation
        if await confirmSingleton(slice) { return true }
        if generation == self.generation, let refusal = NotLoadedRefusal(rawValue: slice.rawValue) {
            toasts.push(refusal.message, .info, ttl: .seconds(4))
        }
        return false
    }
}

// MARK: - Preferences

public extension TrackerStore {
    /// Merges `patch` into the account's preferences. Refuses, saying so, when
    /// they were never read and can't be now.
    func savePreferences(_ patch: RecordPatch) async {
        guard let did else { return }
        let generation = generation
        if !isKnown(.preferences) {
            guard await singletonReady(.preferences), generation == self.generation, did == self.did else { return }
        }
        let collection = TrackerCollection.preferences
        let held = preferences?.value ?? [:]
        let now = nowIso
        var value = patch.applied(to: held)
        value["$type"] = .string(collection.nsid)
        value["createdAt"] = jsTruthy(held["createdAt"]) ? held["createdAt"] : .string(now)
        value["updatedAt"] = .string(now)
        preferences = record(collection, "self", value, cid: preferences?.cid)
        persist()
        enqueuePut(collection, "self", value)
    }
}

// MARK: - Units

public extension TrackerStore {
    /// Who the figures are drawn for, and in which system (D-24, D-25): the
    /// account's choice, else this device's region, and the account itself,
    /// for a unit its owner pinned. A view reading it is drawn again when the
    /// choice, the account or the region changes.
    var unitsViewer: UnitsViewer {
        _ = localeRevision
        return UnitsViewer(system: Units.systemFromPreference(preferences?.value["units"]?.stringValue,
                                                              locale: clock.locale), did: did)
    }

    /// The account's units, on every device.
    func setUnits(_ system: UnitSystem) async {
        await savePreferences(["units": .set(.string(system.rawValue))])
    }

    /// The device's region changed: figures by its units are drawn again. For
    /// `NSLocale.currentLocaleDidChangeNotification`.
    func localeChanged() {
        localeRevision &+= 1
    }
}
