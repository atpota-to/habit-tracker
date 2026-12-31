// The records an account has one of (docs/ios/port/02-store.md §2.7, §2.27,
// §3.4, vectors §5.19, §5.34; `src/state/trackerStore.js#confirmSingleton`,
// `#singletonReady`, `#savePreferences`, `#setUnits`, `#syncUnitsViewer`,
// `#getQuickLog` and what follows it): what must be known before one is
// written, the preferences, who the figures are drawn for, and the quick log.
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

    /// May `slice` be written for this account? Signed out it can't be, without
    /// a word. One the host was never asked about is read now; when it can't
    /// be, or another account is bound by the time it answers, the write is
    /// refused.
    ///
    /// - Parameter quietly: a write the app makes by itself says nothing, and
    ///   tries again later.
    func canWrite(_ slice: SingletonSlice, quietly: Bool = false) async -> Bool {
        guard !noAccount else { return false }
        if isKnown(slice) { return true }
        let generation = generation
        let known = quietly ? await confirmSingleton(slice) : await singletonReady(slice)
        return known && generation == self.generation
    }

    /// The write itself: `patch` over what the account has, which stays as it
    /// was made. Ask `canWrite` first.
    func mergeSingleton(_ slice: SingletonSlice, _ patch: RecordPatch) {
        let collection = slice.collection
        let held = self[slice]
        var value = patch.applied(to: held?.value ?? [:])
        let now = JSONValue.string(nowIso), created = held?.value["createdAt"]
        value["$type"] = .string(collection.nsid)
        value["createdAt"] = jsTruthy(created) ? created : now
        value["updatedAt"] = now
        self[slice] = record(collection, "self", value, cid: held?.cid)
        persist()
        enqueuePut(collection, "self", value)
    }
}

// MARK: - Preferences

public extension TrackerStore {
    /// Merges `patch` into the account's preferences. Refuses, saying so, when
    /// they were never read and can't be now.
    func savePreferences(_ patch: RecordPatch) async {
        guard await canWrite(.preferences) else { return }
        mergeSingleton(.preferences, patch)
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
                                                              locale: clock.locale), did: did, locale: clock.locale)
    }

    /// The account's units, on every device.
    func setUnits(_ system: UnitSystem) async {
        await savePreferences(["units": .set(.string(system.rawValue))])
    }

    /// The clock, its locale and its zone, for the views to be given: one that
    /// reads any of them is drawn again when the locale or the zone changes.
    var viewsClock: any StoreClock { ViewsClock(clock: clock, revision: localeRevision) }
    var locale: Locale { viewsClock.locale }
    var timeZone: TimeZone { viewsClock.cal.timeZone }

    /// The device's region or time zone changed: what is drawn by either is
    /// drawn again. For `NSLocale.currentLocaleDidChangeNotification` and
    /// `NSSystemTimeZoneDidChange`.
    func localeChanged() {
        localeRevision &+= 1
    }
}

/// The device's own clock never differs from itself: with the revision a view
/// is given another one, which is what has it drawn again.
private struct ViewsClock: StoreClock {
    let clock: any StoreClock
    let revision: Int

    func now() -> Date { clock.now() }
    var cal: JSCalendar { clock.cal }
    var locale: Locale { clock.locale }
}

// MARK: - The quick log

public extension TrackerStore {
    /// `getQuickLog`: which trackers the widgets show, in what order and at
    /// what size, as the preferences have it.
    func quickLog() -> QuickLogState {
        QuickLog.normalize(preferences?.value["quickLog"])
    }

    /// Saves an arrangement built from `quickLog()`. The preferences are a
    /// public record, so a tracker in a space is left out of it.
    ///
    /// One built before the preferences were read was built from an empty
    /// layout, and would replace the real one: it is dropped, and said to be.
    func saveQuickLog(_ next: QuickLogState) async {
        guard !noAccount else { return }
        guard isKnown(.preferences) else {
            _ = await singletonReady(.preferences)
            return
        }
        func isPublic(_ uri: String?) -> Bool { LeakRule.canReference(dest: nil, uri: uri) }
        let layout = QuickLog.normalize(["items": .array(next.items.map(\.json)),
                                         "removed": .array(next.removed.map(JSONValue.string))])
        let items = layout.items.compactMap { item -> JSONValue? in
            switch item {
            case .tracker(let tracker): return isPublic(tracker.uri) ? item.json : nil
            case .folder(var folder):
                folder.items = (folder.items ?? []).filter { isPublic($0.uri) }
                return QuickLogItem.folder(folder).json
            }
        }
        let removed = layout.removed.filter(isPublic).map(JSONValue.string)
        await savePreferences(["quickLog": .set(["items": .array(items), "removed": .array(removed)])])
    }

    /// A tracker's place in it, for its own settings.
    func quickLogMode(_ uri: String) -> QuickLogMode {
        QuickLog.mode(for: quickLog(), uri)
    }

    func setQuickLogMode(_ uri: String, _ mode: QuickLogMode) async {
        guard await canWrite(.preferences) else { return }
        await saveQuickLog(QuickLog.applyMode(quickLog(), uri: uri, mode: mode))
    }
}
