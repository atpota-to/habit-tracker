// The checks every Health figure passes (docs/ios/port/25-health-opt-in.md
// §2, §9.4, §9.5): whether this device reads for a tracker, whether a figure
// may be copied into the tracker's record, whether a logged entry may be saved
// to Apple Health, and what the tracker's section says. Pure: the store asks
// before it queries, before it enqueues, and again as the outbox drains.
//
// COPYING IS AGREED PER DEVICE AND PER DAY. `publish` lets one day's figure go
// only when everything holds: an everyday type, a link in the record that says
// to publish, this device syncing it, and a receipt here for that very type,
// new enough, for the repo the tracker is in, covering that day and (a workout)
// every column and route it would write. The order of the holds is a contract the
// vectors test. What the caller can't say (where the link came from, what a
// workout tracker copies) holds too.
//
// READING NEVER WAITS FOR IT. A figure held from copying still shows on this
// device: `read` says `read(toOutbox: false)`.

import Foundation

/// Where a tracker's link is kept.
public enum HealthLinkSource: String, Sendable, Hashable { case record, device }

/// "this iPhone" or "this iPad".
public enum DeviceWord: String, Sendable, Hashable, Codable { case iPhone, iPad }

/// Would Apple Health ask? `unknown` when it couldn't say, which an explainer
/// treats as yes and a tracker's section doesn't.
public enum HealthRequestStatus: String, Sendable, Hashable { case shouldRequest, unnecessary, unknown }

/// What Apple Health lets the app save; `notApplicable` where nothing is.
public enum HealthSaveStatus: String, Sendable, Hashable { case notApplicable, notDetermined, denied, allowed }

/// What the gates and the link sheet read about one tracker.
public struct HealthTrackerFacts: Sendable, Hashable {
    public var uri: String
    public var name: String
    /// The store still has it.
    public var exists: Bool
    public var archived: Bool
    /// Past the free limit (D-43): read only, so it waits as an archived one
    /// does.
    public var pastLimit: Bool
    public var repo: HealthRepo
    /// It holds entries logged by hand.
    public var hasManualEntries: Bool
    /// The stored entries that came from Apple Health; a workout tracker's
    /// are the ones this device copied.
    public var copiedCount: Int
    /// `HealthCopyScope.of(tracker:)` now; nil for anything but a workout tracker.
    public var scope: HealthCopyScope?
    /// `HealthCopyScope.reads(tracker:)`, likewise.
    public var reads: HealthWorkoutReads?
    /// A workout tracker's stored sport.
    public var sport: String?
    /// A workout tracker's: the URI of the tracker that reads its sport on
    /// this device (`HealthWorkouts.reader`), itself or another; nil when none
    /// does, as for a sport this build doesn't know.
    public var reader: String?
    /// That tracker's name, when it's another.
    public var readerName: String?

    public init(uri: String, name: String, exists: Bool = true, archived: Bool = false, pastLimit: Bool = false, repo: HealthRepo,
                hasManualEntries: Bool = false, copiedCount: Int = 0, scope: HealthCopyScope? = nil,
                reads: HealthWorkoutReads? = nil, sport: String? = nil, reader: String? = nil,
                readerName: String? = nil) {
        self.uri = uri
        self.name = name
        self.exists = exists
        self.archived = archived
        self.pastLimit = pastLimit
        self.repo = repo
        self.hasManualEntries = hasManualEntries
        self.copiedCount = copiedCount
        self.scope = scope
        self.reads = reads
        self.sport = sport
        self.reader = reader
        self.readerName = readerName
    }

    /// What the record itself says; the counts and the reader are the
    /// caller's, from the store.
    public init(tracker t: TrackerRef, hasManualEntries: Bool, copiedCount: Int, reader: TrackerRef?) {
        self.init(uri: t.uri, name: t.tracker.name, archived: t.tracker.isArchived, pastLimit: t.overLimit != nil, repo: HealthRepo(tracker: t),
                  hasManualEntries: hasManualEntries, copiedCount: copiedCount, scope: HealthCopyScope.of(tracker: t),
                  reads: HealthCopyScope.reads(tracker: t), sport: Workout.storedSportOf(t), reader: reader?.uri,
                  readerName: reader.flatMap { JSText.utf8Equal($0.uri, t.uri) ? nil : $0.tracker.name })
    }

    /// Why nothing is read, saved or copied for it whatever its link says; nil
    /// while it takes logs.
    public var pausedFor: HoldReason? { archived ? .archived : pastLimit ? .pastLimit : nil }

    /// Another workout tracker reads this one's sport on this device.
    public var hasOtherReader: Bool {
        guard sport != nil, let reader else { return false }
        return !JSText.utf8Equal(reader, uri)
    }
}

/// What this device says about one tracker's types.
public struct HealthDeviceFacts: Sendable, Hashable {
    public var available: Bool
    public var request: HealthRequestStatus
    public var save: HealthSaveStatus
    /// It shows at least one figure from Apple Health.
    public var hasFigures: Bool
    public var device: DeviceWord

    public init(available: Bool, request: HealthRequestStatus, save: HealthSaveStatus, hasFigures: Bool,
                device: DeviceWord) {
        self.available = available
        self.request = request
        self.save = save
        self.hasFigures = hasFigures
        self.device = device
    }
}

/// Why something waits. The order is fixed: new reasons go last.
public enum HoldReason: String, Sendable, Hashable, CaseIterable {
    case notLinked, noRead, noSave, unavailable, notSyncedHere, archived, sensitive, copyingOff
    case deviceOnly, noConsentHere, staleConsent, repoChanged, beforeFrom, derived, needsAccess, notAllowed
    case widened, notReader, pastLimit
}

/// The daily sync, or the job that copies the days already here.
public enum PublishMode: String, Sendable, Hashable { case forward, copyPast }

/// `toOutbox`: may today's figure be copied as well as shown?
public enum ReadDecision: Sendable, Hashable { case read(toOutbox: Bool), skip(HoldReason) }
public enum SaveDecision: Sendable, Hashable { case save, hold(HoldReason) }
public enum PublishDecision: Sendable, Hashable { case publish(backfill: Bool), hold(HoldReason) }

/// Where a link's figures are.
public enum FiguresWhere: Sendable, Hashable {
    /// It only saves.
    case notApplicable
    /// This device alone; `locked` when they can't be anywhere else.
    case device(locked: Bool)
    /// Copied into the tracker since this local day (`""` when the record
    /// doesn't say).
    case copied(since: String)
    /// Copied in by another device; this one hasn't been asked, or agreed to
    /// something else.
    case copiedElsewhere
    /// Copied since that day, and waiting here for a new agreement (`widened`).
    case waiting(since: String)
}

public enum SavingState: String, Sendable, Hashable { case off, on, notAllowed, locked }

public struct HealthLinkSummary: Sendable, Hashable {
    /// A `HealthPresets` id, or the metric's own for one this build has none for.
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

public struct HealthActiveLink: Sendable, Hashable {
    public var summary: HealthLinkSummary
    public var saving: SavingState
    public var limitedFrom: String?
    /// It reads and shows nothing: refused, or nothing there. Never said with
    /// a limited history, which means reading was allowed.
    public var nothingYet: Bool
    /// How far back it goes here; nil when it reads nothing here.
    public var past: HealthPastStanding?
    /// The copies from before `FiguresWhere.copied`'s day; nil when it has none.
    public var pastCopies: HealthPastCopies?

    public init(summary: HealthLinkSummary, saving: SavingState, limitedFrom: String? = nil, nothingYet: Bool,
                past: HealthPastStanding? = nil, pastCopies: HealthPastCopies? = nil) {
        self.summary = summary
        self.saving = saving
        self.limitedFrom = limitedFrom
        self.nothingYet = nothingYet
        self.past = past
        self.pastCopies = pastCopies
    }
}

/// What a tracker with no link could do.
public enum HealthOffer: Sendable, Hashable {
    /// Nothing: no section.
    case noOffer
    /// These presets.
    case link([String])
    /// It counts what this preset reads in a unit Apple Health's figure
    /// doesn't convert to (water in glasses).
    case newTrackerOnly(preset: String, unit: String)
    /// Another workout tracker reads its sport here.
    case otherReader(name: String)
}

/// A tracker's Apple Health section, one case per state of §5.2.
public enum HealthLinkState: Sendable, Hashable {
    case notLinked(HealthOffer)
    case unavailableHere(HealthLinkSummary)
    case elsewhere(HealthLinkSummary)
    case needsAccess(HealthLinkSummary)
    case active(HealthActiveLink)
    case paused(HealthLinkSummary)
    case otherReader(HealthLinkSummary, name: String)
    /// Synced here, and nothing reads it: a workout tracker of a sport this
    /// build doesn't know, or a type it doesn't know.
    case notRead(HealthLinkSummary)
}

public enum HealthGate {
    /// The link in force on this device: the record's, else a sensitive one
    /// kept here. A record's link with no metric is none.
    public static func effectiveLink(record: HealthLink?,
                                     device: HealthDeviceEntry?) -> (link: HealthLink, source: HealthLinkSource)? {
        if let record, record.metric?.isEmpty == false { return (record, .record) }
        if let local = device?.link, local.metric?.isEmpty == false { return (local, .device) }
        return nil
    }

    // MARK: Reading

    /// May this device query Apple Health for this tracker, and copy today's
    /// figure? `today` is a local day key. A link that only saves still
    /// follows its own samples' deletions; that reads nothing of the person's.
    public static func read(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, available: Bool, today: String,
                            flags: HealthFlags) -> ReadDecision {
        guard let link, reads(link) else { return .skip(.noRead) }
        guard available else { return .skip(.unavailable) }
        guard entry?.syncHere == true else { return .skip(.notSyncedHere) }
        if let paused = tracker.pausedFor { return .skip(paused) }
        guard fillsIn(link, tracker) else { return .skip(.notReader) }
        let copied = publish(link: link, source: source, entry: entry, tracker: tracker, day: today, mode: .forward,
                             flags: flags)
        if case .publish = copied { return .read(toOutbox: true) }
        return .read(toOutbox: false)
    }

    // MARK: Saving

    /// May this entry be saved to Apple Health? `isAuto`: the app worked it
    /// out, which is never saved back.
    public static func save(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                            tracker: HealthTrackerFacts, isAuto: Bool, status: HealthSaveStatus) -> SaveDecision {
        guard let link, saves(link) else { return .hold(.noSave) }
        guard source == .record, HealthPolicy.maySave(link.metric ?? "") else { return .hold(.sensitive) }
        guard preset(link, tracker).canSave else { return .hold(.noSave) }
        guard !isAuto else { return .hold(.derived) }
        if let paused = tracker.pausedFor { return .hold(paused) }
        guard entry?.syncHere == true else { return .hold(.notSyncedHere) }
        switch status {
        case .notDetermined: return .hold(.needsAccess)
        case .denied: return .hold(.notAllowed)
        case .notApplicable, .allowed: return .save
        }
    }

    /// Does a tracker that fills in from Apple Health take what is logged by
    /// hand as well, on this device (25 §9.5 step 8)? Its link saves too, so
    /// what is typed goes there. `Connections.logsItself` is true of it all the
    /// same: a check-in never asks for it.
    public static func takesInput(_ t: TrackerRef, device: HealthDeviceEntry?) -> Bool {
        guard let device, let (link, source) = effectiveLink(record: t.tracker.health, device: device),
              link.direction == .both else { return false }
        return save(link: link, source: source, entry: device,
                    tracker: HealthTrackerFacts(tracker: t, hasManualEntries: false, copiedCount: 0, reader: nil),
                    isAuto: false, status: device.savesHere ? .allowed : .denied) == .save
    }

    // MARK: Copying

    /// May this day's figure be written into the tracker's record?
    /// `backfill` marks a day before the consent day.
    ///
    /// - Parameter rkey: the entry's, which a past workout is agreed to by (26
    ///   §4). It opens nothing else: not a day, nor anything held before.
    public static func publish(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                               tracker: HealthTrackerFacts, day: String, mode: PublishMode, rkey: String? = nil,
                               flags: HealthFlags) -> PublishDecision {
        guard let link else { return .hold(.notLinked) }
        guard reads(link) else { return .hold(.noRead) }
        guard tracker.exists else { return .hold(.notLinked) }
        if let paused = tracker.pausedFor { return .hold(paused) }
        let copy: CopyConsent
        switch consent(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
        case .failure(let held): return .hold(held.reason)
        case .success(let c): copy = c
        }
        if isOnOrAfter(day, copy.from) { return .publish(backfill: false) }
        if mode == .copyPast {
            if copy.copyPast, let first = copy.pastFrom, isOnOrAfter(day, first) { return .publish(backfill: true) }
            if let rkey, copy.picked?.contains(rkey) == true { return .publish(backfill: true) }
        }
        return .hold(.beforeFrom)
    }

    private struct Held: Error { var reason: HoldReason }

    /// The consent this device copies under, or the first thing missing:
    /// every check of `publish` but the day.
    private static func consent(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                                tracker: HealthTrackerFacts, flags: HealthFlags) -> Result<CopyConsent, Held> {
        func held(_ reason: HoldReason) -> Result<CopyConsent, Held> { .failure(Held(reason: reason)) }
        guard isEveryday(link, source) else { return held(.sensitive) }
        guard flags.copying else { return held(.copyingOff) }
        guard link.publish == true else { return held(.deviceOnly) }
        guard let entry, entry.syncHere else { return held(.notSyncedHere) }
        // One for another type is none: the link, or a workout tracker's sport, has changed since, here or on
        // another device.
        guard let copy = entry.receipt?.copy, JSText.utf8Equal(copy.metric, link.metric ?? ""), copy.sport == tracker.sport else {
            return held(.noConsentHere)
        }
        guard copy.wordsVersion >= flags.minimumWordsVersion else { return held(.staleConsent) }
        // Copying was turned off, and on again somewhere, since this device agreed.
        if let turnedOn = link.publishFrom, !isOnOrAfter(copy.from, turnedOn) { return held(.staleConsent) }
        guard copy.repo == tracker.repo else { return held(.repoChanged) }
        if tracker.scope != nil || tracker.sport != nil {
            guard let now = tracker.scope, copy.scope?.covers(now) == true else { return held(.widened) }
        }
        return .success(copy)
    }

    /// Why this device wouldn't copy new figures of a tracker it reads, nil
    /// when it would: `publish`'s answer for the consent day.
    static func copyHold(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                         tracker: HealthTrackerFacts, flags: HealthFlags) -> HoldReason? {
        switch consent(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
        case .success: nil
        case .failure(let held): held.reason
        }
    }

    // MARK: What the section says

    public static func state(link: HealthLink?, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                             tracker: HealthTrackerFacts, facts: HealthDeviceFacts, offer: HealthOffer,
                             flags: HealthFlags) -> HealthLinkState {
        guard let link, tracker.exists else { return .notLinked(offer) }
        let summary = summary(link: link, source: source, entry: entry, tracker: tracker, flags: flags)
        if tracker.pausedFor != nil { return .paused(summary) }
        guard facts.available else { return .unavailableHere(summary) }
        guard entry?.syncHere == true else { return .elsewhere(summary) }
        if summary.read, !fillsIn(link, tracker) {
            return tracker.hasOtherReader ? .otherReader(summary, name: tracker.readerName ?? "") : .notRead(summary)
        }
        if (summary.read || summary.save) && facts.request == .shouldRequest
            || summary.save && facts.save == .notDetermined {
            return .needsAccess(summary)
        }
        let limitedFrom = summary.read ? entry?.limitedFrom : nil
        return .active(HealthActiveLink(summary: summary, saving: saving(link, source, summary, facts.save),
                                        limitedFrom: limitedFrom,
                                        nothingYet: summary.read && !facts.hasFigures && limitedFrom == nil))
    }

    /// A link in a line: what it reads and saves, and where its figures are.
    public static func summary(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                               tracker: HealthTrackerFacts, flags: HealthFlags) -> HealthLinkSummary {
        let preset = preset(link, tracker)
        return HealthLinkSummary(preset: preset.id, read: reads(link),
                                 save: saves(link) && isEveryday(link, source) && preset.canSave,
                                 figures: figures(link: link, source: source, entry: entry, tracker: tracker,
                                                  flags: flags))
    }

    private static func figures(link: HealthLink, source: HealthLinkSource?, entry: HealthDeviceEntry?,
                                tracker: HealthTrackerFacts, flags: HealthFlags) -> FiguresWhere {
        guard reads(link) else { return .notApplicable }
        guard isEveryday(link, source) else { return .device(locked: true) }
        guard flags.copying, link.publish == true else { return .device(locked: false) }
        let since = link.publishFrom ?? entry?.receipt?.copy?.from ?? ""
        guard entry?.syncHere == true else { return .copied(since: since) }
        return switch copyHold(link: link, source: source, entry: entry, tracker: tracker, flags: flags) {
        case nil: .copied(since: since)
        case .widened: .waiting(since: since)
        default: .copiedElsewhere
        }
    }

    private static func saving(_ link: HealthLink, _ source: HealthLinkSource?, _ summary: HealthLinkSummary,
                               _ status: HealthSaveStatus) -> SavingState {
        guard isEveryday(link, source) else { return .locked }
        guard summary.save else { return .off }
        return status == .denied ? .notAllowed : .on
    }

    // MARK: Other surfaces

    /// May a figure of this tracker leave the device by the person's own hand
    /// (a post, a share card, a file)? Yes when no figure is Apple Health's,
    /// or when the person copies them into the record anyway.
    public static func mayLeaveDevice(link: HealthLink?, source: HealthLinkSource?, flags: HealthFlags) -> Bool {
        guard let link, link.direction != .write else { return true }
        return isEveryday(link, source) && flags.copying && link.publish == true
    }

    /// May its figures be on a widget, a control, the Live Activity, Spotlight
    /// or in Siri's answer, which can be read without unlocking?
    public static func onGlanceSurfaces(link: HealthLink?, source: HealthLinkSource?) -> Bool {
        guard let link else { return true }
        return isEveryday(link, source)
    }

    // MARK: Rules

    private static func reads(_ link: HealthLink) -> Bool { link.direction == .read || link.direction == .both }

    private static func saves(_ link: HealthLink) -> Bool { link.direction == .write || link.direction == .both }

    /// What the link is on this tracker: a record may say to save what only
    /// ever reads (a workout tracker's rows, mindful minutes).
    private static func preset(_ link: HealthLink, _ tracker: HealthTrackerFacts) -> HealthPreset {
        HealthPresets.preset(of: link, trackerURI: tracker.uri, sport: tracker.sport)
    }

    /// An everyday type in the record. A sensitive one is held whichever
    /// place names it: a record's from an older build is moved into the file
    /// at the next save.
    private static func isEveryday(_ link: HealthLink, _ source: HealthLinkSource?) -> Bool {
        source == .record && HealthPolicy.tier(of: link.metric ?? "") == .everyday
    }

    /// Can a link that reads fill this tracker in on this device? Only with a
    /// type this build knows, and a workout tracker only when it is the one
    /// that reads its sport here; none reads a sport this build doesn't know.
    static func fillsIn(_ link: HealthLink, _ tracker: HealthTrackerFacts) -> Bool {
        guard HealthMetric(rawValue: link.metric ?? "") != nil else { return false }
        guard tracker.sport != nil || tracker.scope != nil else { return true }
        return tracker.reader.map { JSText.utf8Equal($0, tracker.uri) } ?? false
    }

    /// Local day keys (`YYYY-MM-DD`) in date order are in byte order.
    static func isOnOrAfter(_ day: String, _ from: String) -> Bool {
        !day.utf8.lexicographicallyPrecedes(from.utf8)
    }
}
