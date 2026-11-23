// The consent gate (25 §9.4, §9.5; 00 C-84): what may be read from Apple
// Health, saved to it and copied into the account, decided from the link,
// what this device holds for the tracker, and a few facts.
//
// Consent is enforced here, not only in copy. The sync engine asks `read`
// before it derives a tracker's figures, `save` before it saves an entry
// and `publish` for every derived entry before it enqueues it, and the
// drain asks `publish` again at flush. `state` is the same reading for the
// screens, and `mayLeaveDevice` and `onGlanceSurfaces` answer for posts,
// exports, widgets and Siri.
//
// Every function is pure and total: a link, an entry or a day that is not
// what it should be holds, it never copies.
//
// The web has no such feature, so nothing here follows a JS file.

/// Where the link in effect is kept: the tracker record (an everyday type)
/// or this device's file (a sensitive one, 25 §9.3).
public enum HealthLinkSource: String, Sendable, Hashable {
    case record, device
}

/// The device a sentence names: `this iPhone` or `this iPad` (25 §1).
public enum DeviceWord: String, Sendable, Hashable, Codable {
    case iPhone, iPad
}

/// Whether Apple Health would show its sheet for a request (HealthKit's
/// `statusForAuthorizationRequest`). `unknown`: the question failed.
public enum HealthRequestStatus: String, Sendable, Hashable {
    case shouldRequest, unnecessary, unknown
}

/// Whether the app may save a link's type (`HealthAccess.saveStatus`).
public enum HealthSaveStatus: String, Sendable, Hashable {
    case notApplicable, notDetermined, denied, allowed
}

/// What the gate needs to know of a tracker, read from the store.
public struct HealthTrackerFacts: Sendable, Hashable {
    public var uri: String
    /// Whether the store still has the tracker. One that was deleted, or
    /// that the server refused for good, publishes nothing.
    public var exists: Bool
    public var archived: Bool
    /// The kind of repo it lives in (`HealthRepo.init(space:)`).
    public var repo: HealthRepo
    /// Whether it has entries logged by hand, for the link sheet's words.
    public var hasManualEntries: Bool
    /// How many of its stored entries were copied in (`auto`), for the
    /// stop sheet's count.
    public var copiedCount: Int

    public init(uri: String, exists: Bool, archived: Bool, repo: HealthRepo, hasManualEntries: Bool, copiedCount: Int) {
        self.uri = uri
        self.exists = exists
        self.archived = archived
        self.repo = repo
        self.hasManualEntries = hasManualEntries
        self.copiedCount = copiedCount
    }
}

/// What the gate needs to know of this device and of Apple Health on it,
/// for one link: the answers of `HealthAccess` for the link's metric, and
/// whether a figure has arrived.
public struct HealthDeviceFacts: Sendable, Hashable {
    public var available: Bool
    public var request: HealthRequestStatus
    public var save: HealthSaveStatus
    /// Whether this device shows any figure for the tracker yet.
    public var hasFigures: Bool
    public var device: DeviceWord

    public init(available: Bool, request: HealthRequestStatus, save: HealthSaveStatus, hasFigures: Bool, device: DeviceWord) {
        self.available = available
        self.request = request
        self.save = save
        self.hasFigures = hasFigures
        self.device = device
    }
}

/// Why the gate held something back.
public enum HoldReason: String, Sendable, Hashable, CaseIterable {
    case notLinked, noRead, noSave, unavailable, notSyncedHere, archived, sensitive, copyingOff
    case deviceOnly, noConsentHere, staleConsent, repoChanged, beforeFrom, derived, needsAccess, notAllowed
}

/// Which pass asks to publish: the forward sync, which copies from the
/// consent day on, or the one-off job that copies the earlier days the
/// person agreed to (25 §9.5 step 7).
public enum PublishMode: String, Sendable, Hashable {
    case forward, copyPast
}

public enum ReadDecision: Sendable, Hashable {
    /// Derive the tracker's figures. `toOutbox` says whether any of them
    /// could be copied, so whether the publish pass is worth running; each
    /// entry is still asked for with `HealthGate.publish`.
    case read(toOutbox: Bool)
    case skip(HoldReason)
}

public enum SaveDecision: Sendable, Hashable {
    case save
    case hold(HoldReason)
}

public enum PublishDecision: Sendable, Hashable {
    /// Copy the day's entry. `backfill` marks a day before the consent day,
    /// copied as history.
    case publish(backfill: Bool)
    case hold(HoldReason)
}

/// Where a link's figures are, as a row says it (25 §5.2).
public enum FiguresWhere: Sendable, Hashable {
    /// The link reads nothing, so there are no figures from Apple Health.
    case notApplicable
    /// Only on this device. `locked`: a sensitive type's, which can go
    /// nowhere else.
    case device(locked: Bool)
    /// Copied into the tracker since this day.
    case copied(since: String)
    /// The record copies and this device does not: it holds no consent for
    /// it, or an older one.
    case copiedElsewhere
}

/// The `Saves to Apple Health` row of an active link (25 §5.2).
public enum SavingState: String, Sendable, Hashable {
    /// `off`: the link does not save. `on`: it saves. `notAllowed`: it
    /// would, and Apple Health does not let it. `locked`: a sensitive
    /// type's, never saved.
    case off, on, notAllowed, locked
}

/// A link in a few words, for a row or a line of the review screen.
public struct HealthLinkSummary: Sendable, Hashable {
    /// The `HealthPreset` id of the link. A link names its metric, so this
    /// is the row `HealthMapping.row(for:)` finds; where it finds none, the
    /// metric's first row, and for a metric with no row the metric itself.
    public var preset: String
    public var read: Bool
    public var save: Bool
    public var figures: FiguresWhere

    public init(preset: String, read: Bool, save: Bool, figures: FiguresWhere) {
        self.preset = preset
        self.read = read
        self.save = save
        self.figures = figures
    }
}

/// A link this device syncs, with what its section shows.
public struct HealthActiveLink: Sendable, Hashable {
    public var summary: HealthLinkSummary
    public var saving: SavingState
    /// The first day Apple Health shares, when the history is limited.
    public var limitedFrom: String?
    /// Whether to show the note that nothing has come yet: the link reads,
    /// no figure has arrived, and no limited window says a read was
    /// granted (25 §4.7).
    public var nothingYet: Bool

    public init(summary: HealthLinkSummary, saving: SavingState, limitedFrom: String?, nothingYet: Bool) {
        self.summary = summary
        self.saving = saving
        self.limitedFrom = limitedFrom
        self.nothingYet = nothingYet
    }
}

/// What a tracker with no link can be offered (25 §5.2).
///
/// The first case is `noOffer`, not `none`: inside an Optional, `.none`
/// reads as nil (00 §6.4 pitfall 2).
public enum HealthOffer: Sendable, Hashable {
    case noOffer
    /// It can link to these presets (`HealthPresets.candidates(for:)`).
    case link([String])
    /// Apple Health counts this in another unit than the tracker's, so only
    /// a new tracker from Apple Health can use it. Nothing produces it yet:
    /// which preset such a tracker is about waits on the owner (25 §12, *A
    /// tracker whose unit cannot map*), and until then a tracker with no
    /// candidate shows no section (25 §5.1).
    case newTrackerOnly(unit: String)
}

/// The states of a tracker's Apple Health section (25 §5.2).
public enum HealthLinkState: Sendable, Hashable {
    case notLinked(HealthOffer)
    /// Linked, and this device has no Apple Health.
    case unavailableHere(HealthLinkSummary)
    /// Linked, and synced by another device.
    case elsewhere(HealthLinkSummary)
    /// Synced here, and Apple Health would ask again before it works.
    case needsAccess(HealthLinkSummary)
    case active(HealthActiveLink)
    /// Synced here, and paused while the tracker is archived.
    case paused(HealthLinkSummary)
}

/// The link in effect for a tracker, and where it is kept
/// (`HealthGate.effectiveLink`). The two go into every gate call together.
public struct HealthEffectiveLink: Sendable, Hashable {
    public var link: HealthLink
    public var source: HealthLinkSource

    public init(link: HealthLink, source: HealthLinkSource) {
        self.link = link
        self.source = source
    }
}

public enum HealthGate {
    /// The link in effect for a tracker: the one this device keeps for it
    /// (a sensitive type's, 25 §9.3), else the record's. nil for a tracker
    /// with neither.
    ///
    /// The device's wins where both exist, because it is the stricter: a
    /// link held on the device is never copied, saved or shown on a glance
    /// surface.
    public static func effectiveLink(record: HealthLink?, device: HealthDeviceEntry?) -> HealthEffectiveLink? {
        if let local = device?.localLink { return HealthEffectiveLink(link: HealthLink(raw: local), source: .device) }
        return record.map { HealthEffectiveLink(link: $0, source: .record) }
    }

    /// Whether to derive the tracker's figures from Apple Health on this
    /// device (25 §9.5 step 1).
    ///
    /// It gates the figures only. A `write` link's feed of its own
    /// deletions still runs: it reads this app's own samples and writes
    /// nothing off the device.
    public static func read(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, available: Bool, flags: HealthFlags) -> ReadDecision {
        guard let link, link.reads else { return .skip(.noRead) }
        guard available else { return .skip(.unavailable) }
        guard entry?.syncHere == true else { return .skip(.notSyncedHere) }
        guard !tracker.archived else { return .skip(.archived) }
        // No day is asked about here: the answer is whether `publish` would
        // copy a day on or after the consent day.
        if tracker.exists, case .agreed = copying(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
            return .read(toOutbox: true)
        }
        return .read(toOutbox: false)
    }

    /// Whether to save an entry the person logged into Apple Health
    /// (25 §9.5 step 6). `isAuto` is the entry's `auto`: a figure worked
    /// out from Apple Health is never saved back (20 §7.2 invariants 1
    /// and 3).
    ///
    /// The first hold wins: a link that saves nothing, a type the app may
    /// not save, a figure that was derived, an archived tracker, a device
    /// that does not sync it, a save type Apple Health was never asked
    /// for, one it refused.
    public static func save(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, isAuto: Bool, status: HealthSaveStatus) -> SaveDecision {
        guard let link, link.saves else { return .hold(.noSave) }
        // A link kept on the device is a sensitive type's, whatever it names.
        guard source == .record, HealthPolicy.maySave(link.metric ?? "") else { return .hold(.sensitive) }
        // Saving goes by the row as well as the metric: minutes of
        // mindfulness a day are read from sessions, and saving a typed
        // number as a session would make up its hours (20 §9). A link whose
        // row cannot be told saves nothing either.
        guard HealthMapping.row(for: link)?.canSave == true else { return .hold(.noSave) }
        guard !isAuto else { return .hold(.derived) }
        guard !tracker.archived else { return .hold(.archived) }
        guard entry?.syncHere == true else { return .hold(.notSyncedHere) }
        switch status {
        case .notDetermined: return .hold(.needsAccess)
        case .denied: return .hold(.notAllowed)
        case .allowed, .notApplicable: return .save
        }
    }

    /// Whether to copy one derived entry into the account (25 §9.5 steps
    /// 2 and 4). `day` is the entry's local day.
    ///
    /// The first hold wins, in this order: no link, a link that reads
    /// nothing, a tracker the store no longer has, an archived one, a
    /// sensitive or device-held link, copying switched off, a record that
    /// does not say `publish`, a device that does not sync the tracker, no
    /// copy consent on this device, a stale one, one given for another
    /// kind of repo. Then the day: from the consent day on it is copied;
    /// an earlier day only by the copy-past job, when the consent took
    /// earlier days and the day is inside what it took, as backfill.
    public static func publish(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                               tracker: HealthTrackerFacts, day: String, mode: PublishMode, flags: HealthFlags) -> PublishDecision {
        guard let link else { return .hold(.notLinked) }
        guard link.reads else { return .hold(.noRead) }
        guard tracker.exists else { return .hold(.notLinked) }
        guard !tracker.archived else { return .hold(.archived) }
        switch copying(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
        case .held(let reason):
            return .hold(reason)
        case .agreed(let consent):
            // Day keys are compared as text, so each has to be one.
            guard LocalDay.isValid(day) else { return .hold(.beforeFrom) }
            if day >= consent.from { return .publish(backfill: false) }
            guard mode == .copyPast, consent.copyPast, let pastFrom = consent.pastFrom, LocalDay.isValid(pastFrom),
                  day >= pastFrom
            else { return .hold(.beforeFrom) }
            return .publish(backfill: true)
        }
    }

    /// What a tracker's Apple Health section shows (25 §5.2).
    ///
    /// The first that applies: no link (or no tracker); no Apple Health on
    /// this device; a link this device does not sync; an archived tracker;
    /// Apple Health would ask again; active. The middle three follow
    /// `read`'s order, so `paused` is always a link this device syncs.
    ///
    /// `needsAccess` is `facts.request == .shouldRequest`, or a link that
    /// saves whose save type was never decided (`save` would hold with
    /// `needsAccess`). An `unknown` request status alone is not it: the
    /// app cannot say Apple Health needs to ask when it could not find out.
    ///
    /// `offer` is passed through for a tracker with no link, and dropped
    /// where nothing can be offered: no Apple Health here, or no tracker.
    public static func state(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                             tracker: HealthTrackerFacts, facts: HealthDeviceFacts, offer: HealthOffer, flags: HealthFlags) -> HealthLinkState {
        guard let link, tracker.exists else {
            return .notLinked(tracker.exists && facts.available ? offer : .noOffer)
        }
        let summary = summarize(link: link, source: source, entry: entry, tracker: tracker, flags: flags)
        guard facts.available else { return .unavailableHere(summary) }
        guard let entry, entry.syncHere else { return .elsewhere(summary) }
        guard !tracker.archived else { return .paused(summary) }

        let saving = save(link: link, source: source, entry: entry, tracker: tracker, isAuto: false, status: facts.save)
        if facts.request == .shouldRequest || saving == .hold(.needsAccess) { return .needsAccess(summary) }

        let limitedFrom = link.reads ? entry.limitedFrom.flatMap { LocalDay.isValid($0) ? $0 : nil } : nil
        return .active(HealthActiveLink(
            summary: summary, saving: savingState(saving, link: link, source: source), limitedFrom: limitedFrom,
            nothingYet: link.reads && !facts.hasFigures && limitedFrom == nil))
    }

    /// Whether a tracker's figures may be put in a post or an export
    /// (C-87): true for a tracker with no link, for a link that reads
    /// nothing, and for an everyday link in the record that copies its
    /// figures, which are public data already. A device-only figure never
    /// leaves.
    public static func mayLeaveDevice(link: HealthLink?, source: HealthLinkSource?, flags: HealthFlags) -> Bool {
        guard let link, link.reads else { return true }
        return !keptOnDevice(link, source) && flags.copying && link.publish == true
    }

    /// Whether a tracker's figures may show in a widget, a control, the
    /// Live Activity, Spotlight or an intent's answer (C-85): not those of
    /// a sensitive or device-held link, since those surfaces can be read
    /// without unlocking.
    public static func onGlanceSurfaces(link: HealthLink?, source: HealthLinkSource?) -> Bool {
        guard let link else { return true }
        return !keptOnDevice(link, source)
    }

    // MARK: - The parts the decisions share

    /// Whether the link is one that never leaves the device: a sensitive
    /// metric (one not on the allow-list, a link with none included), or a
    /// link that is not the record's. A link held on the device is there
    /// because it is sensitive, whatever its metric says.
    private static func keptOnDevice(_ link: HealthLink, _ source: HealthLinkSource?) -> Bool {
        source != .record || HealthPolicy.tier(of: link.metric ?? "") == .sensitive
    }

    private enum Copying {
        case held(HoldReason)
        case agreed(CopyConsent)
    }

    /// The publish gate's holds from `sensitive` to `repoChanged`, in
    /// order: everything that does not depend on the day or on the tracker
    /// being there and unarchived. `agreed` carries the consent the day is
    /// then held against.
    private static func copying(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                                tracker: HealthTrackerFacts, flags: HealthFlags) -> Copying {
        guard !keptOnDevice(link, source) else { return .held(.sensitive) }
        guard flags.copying else { return .held(.copyingOff) }
        guard link.publish == true else { return .held(.deviceOnly) }
        guard let entry, entry.syncHere else { return .held(.notSyncedHere) }
        // A consent with no day to copy from is no consent.
        guard let consent = entry.receipt?.copy, LocalDay.isValid(consent.from) else { return .held(.noConsentHere) }
        guard consent.wordsVersion >= flags.minimumWordsVersion else { return .held(.staleConsent) }
        // The record's `publishFrom` is the day copying was last turned on.
        // A consent from before it was given for a copying since turned off
        // (25 §9.3). Where the record holds something there that is no day,
        // nothing says this consent is recent enough.
        if link.has("publishFrom") {
            guard let publishFrom = link.publishFrom, LocalDay.isValid(publishFrom), consent.from >= publishFrom else {
                return .held(.staleConsent)
            }
        }
        guard consent.repo == tracker.repo else { return .held(.repoChanged) }
        return .agreed(consent)
    }

    private static func summarize(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                                  tracker: HealthTrackerFacts, flags: HealthFlags) -> HealthLinkSummary {
        HealthLinkSummary(preset: presetID(of: link), read: link.reads, save: link.saves,
                          figures: figures(link: link, source: source, entry: entry, tracker: tracker, flags: flags))
    }

    private static func presetID(of link: HealthLink) -> String {
        let metric = link.metric ?? ""
        return HealthMapping.row(for: link)?.id ?? HealthMapping.rows(metric: metric).first?.id ?? metric
    }

    /// Where the link's figures are. It reads the same holds as `publish`,
    /// less the tracker's own state: an archived tracker's figures are
    /// where they were.
    private static func figures(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                                tracker: HealthTrackerFacts, flags: HealthFlags) -> FiguresWhere {
        guard link.reads else { return .notApplicable }
        // The day the record says copying began, when it says one.
        let since = link.publishFrom.flatMap { LocalDay.isValid($0) ? $0 : nil }
        switch copying(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
        case .agreed(let consent): return .copied(since: since ?? consent.from)
        case .held(.sensitive): return .device(locked: true)
        case .held(.copyingOff), .held(.deviceOnly): return .device(locked: false)
        // Another device copies them. This one knows since when only from the record.
        case .held(.notSyncedHere): return since.map(FiguresWhere.copied(since:)) ?? .copiedElsewhere
        case .held: return .copiedElsewhere
        }
    }

    /// The `Saves to Apple Health` row, from what `save` says of an entry
    /// logged by hand.
    private static func savingState(_ decision: SaveDecision, link: HealthLink, source: HealthLinkSource?) -> SavingState {
        switch decision {
        case .save: .on
        case .hold(.notAllowed): .notAllowed
        // It does not save, or may not: locked for a type that never can.
        case .hold: keptOnDevice(link, source) ? .locked : .off
        }
    }
}
