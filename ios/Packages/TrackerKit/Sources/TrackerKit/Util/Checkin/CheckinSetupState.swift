// The state behind a check-in's page (docs/ios/port/11-screens-home-checkin.md
// §7, §7.1, §7.2; `src/hooks/useCheckinSetup.js`): one draft of everything the
// page edits, written on one Save, and which of the page's states is up. The
// draft itself, its checks and its words are `CheckinSetup`'s.
//
// The app tells it what the store and this device hold (`update`), edits the
// draft (`edit`), and saves in three steps, since the store's writes wait on
// its own reads:
//
//     switch state.save() {
//     case .refused: focus the first of `state.errors`
//     case .write(let write):
//         let saved = await store.createCheckin(…)   // or updateCheckin
//         switch state.saved(saved.id, name: …, reading) {
//         case .refused: …
//         case .done(let done): device settings, then each question
//         }
//     }
//
// While nothing is unsaved the draft follows the stored check-in (an edit on
// another device, the store's load landing); once something is, it holds.
// Discard goes back to the check-in as it is stored now, not as it was when the
// page opened.

import Foundation

public struct CheckinSetupState: Sendable {
    public enum Status: String, Sendable, CaseIterable {
        case loading
        /// The check-ins record couldn't be read yet.
        case unloaded
        /// It was read, and this check-in isn't in it.
        case missing
        /// A new one past the 32.
        case full
        case ready
    }

    /// The store and this device, as they are now.
    public struct Reading: Sendable {
        public var checkins: CheckinsValue?
        /// Whether the check-ins record was read, or confirmed absent.
        public var known: Bool
        public var trackers: [TrackerRef]
        /// `HealthDeviceStore`'s entries, by tracker URI: one that fills in
        /// here is never asked.
        public var health: [String: HealthDeviceEntry]
        /// When a load last came back this session.
        public var settledAt: Date?
        /// False only when the device says it is offline.
        public var online: Bool
        /// `CheckinDeviceStore.settings(for:)`.
        public var settings: @Sendable (String) -> CheckinDevice

        public init(checkins: CheckinsValue?, known: Bool, trackers: [TrackerRef] = [], health: [String: HealthDeviceEntry],
                    settledAt: Date? = nil, online: Bool = true, settings: @escaping @Sendable (String) -> CheckinDevice = { _ in CheckinDevice() }) {
            self.checkins = checkins
            self.known = known
            self.trackers = trackers
            self.health = health
            self.settledAt = settledAt
            self.online = online
            self.settings = settings
        }
    }

    /// What Save writes to the record: `createCheckin`, or `updateCheckin(id,
    /// …)` with `paused`.
    public struct Write: Sendable, Hashable {
        /// nil makes a new one.
        public var id: String?
        public var name: String
        public var trackers: [String]
        public var schedule: CheckinSchedule
        /// nil for a new one.
        public var paused: Bool?

        public init(id: String?, name: String, trackers: [String], schedule: CheckinSchedule, paused: Bool?) {
            self.id = id
            self.name = name
            self.trackers = trackers
            self.schedule = schedule
            self.paused = paused
        }
    }

    public enum Start: Sendable, Hashable {
        /// The fields that stop it, or the form's own line (`"form"`). Empty
        /// when there is no draft, or a save is under way.
        case refused(DraftErrors)
        case write(Write)
    }

    /// The record is written; what is left goes to this device and to the
    /// trackers whose questions changed.
    public struct Saved: Sendable, Hashable {
        /// One question for `setTrackerPrompt`; `""` clears it.
        public struct Question: Sendable, Hashable {
            /// The tracker as the store holds it now.
            public var tracker: TrackerRef
            public var prompt: String

            public init(tracker: TrackerRef, prompt: String) {
                self.tracker = tracker
                self.prompt = prompt
            }
        }

        public var id: String
        public var name: String
        public var created: Bool
        /// `CheckinDeviceStore.setSettings`, where it `touches` anything.
        public var device: DeviceFromDraft
        public var questions: [Question]

        public init(id: String, name: String, created: Bool, device: DeviceFromDraft, questions: [Question]) {
            self.id = id
            self.name = name
            self.created = created
            self.device = device
            self.questions = questions
        }
    }

    public enum Outcome: Sendable, Hashable {
        case refused(DraftErrors)
        case done(Saved)
    }

    /// The store says this one in a toast, so the save bar doesn't repeat it.
    public static let notLoaded = "Your check-ins haven’t loaded yet. Try again in a moment."
    public static let full = "You have \(CheckinSetup.maxCheckins) check-ins, the most there can be. Delete one to make another."
    public static let deleted = "This check-in was deleted, on this device or another, so there’s nothing to save it to."
    /// The path's id for a new one.
    public static let newId = "new"

    // MARK: What the page draws

    public let id: String
    public var isNew: Bool { JSText.utf8Equal(id, Self.newId) }
    public private(set) var status = Status.loading
    public private(set) var draft: CheckinDraft?
    /// Every check-in, in the record's order.
    public private(set) var checkins: [CheckinDef] = []
    /// The one being set up, as it is stored.
    public private(set) var checkin: CheckinDef?
    public private(set) var trackersByUri: [String: TrackerRef] = [:]
    /// The device's Health entries, by tracker URI, for the rows.
    public private(set) var health: [String: HealthDeviceEntry] = [:]
    /// This device's settings for it.
    public private(set) var device = CheckinDevice()
    /// Something is unsaved.
    public private(set) var dirty = false
    /// By field, once a save was refused; kept up as the draft is mended.
    public private(set) var errors: DraftErrors = [:]
    /// The save bar's line; "" for none.
    public private(set) var formError = ""
    public private(set) var saving = false
    /// The name's placeholder: "Evening".
    public private(set) var nameHint = ""
    /// Of the draft's trackers: how many a card would ask, how many are gone.
    public private(set) var asked = 0
    public private(set) var missing = 0

    // MARK: Kept between readings

    /// What the draft started from.
    private var initial: CheckinDraft?
    /// The draft of the check-in as it is stored now.
    private var base: CheckinDraft?
    private var baseKey: String?
    private var suggest = ""
    private var known = false
    private var settled = false
    private var showErrors = false
    /// A new one was made: the page is on its way out.
    private var created = false
    /// The draft being saved.
    private var sent: CheckinDraft?

    public init(id: String) { self.id = id }

    /// The store, this device's settings or the connection changed, or the page
    /// opened.
    public mutating func update(_ r: Reading) {
        checkins = (r.checkins?.checkins ?? []).filter { $0.id != nil }
        checkin = isNew ? nil : checkins.first { JSText.utf8Equal($0.id ?? "", id) }
        trackersByUri = Dictionary(r.trackers.map { ($0.uri, $0) }) { $1 }
        health = r.health
        device = checkin == nil ? CheckinDevice() : r.settings(id)
        suggest = CheckinSetup.suggestTime(checkins.flatMap { r.settings($0.id ?? "").times ?? [] })
        base = isNew || checkin != nil ? CheckinSetup.draftFrom(checkin, device: device, suggest: suggest) : nil
        known = r.known
        settled = r.settledAt != nil || !r.online

        // `baseKey` says when the stored one means something new.
        let key = base.map { CheckinSetup.draftKey($0) }
        if key != baseKey {
            baseKey = key
            if let base, !created, draft == nil || !CheckinSetup.isDirty(draft, initial: initial, trackersByUri) {
                (initial, draft) = (base, base)
            }
        }
        derive()
    }

    /// Changes the draft, and takes the save bar's line down.
    public mutating func edit(_ change: (inout CheckinDraft) -> Void) {
        formError = ""
        if draft != nil { change(&draft!) }
        derive()
    }

    /// Discard: the check-in as it is stored now.
    public mutating func reset() {
        showErrors = false
        formError = ""
        (initial, draft) = (base, base)
        derive()
    }

    // MARK: Save

    /// Checks the draft: the write to make, or why there is none.
    public mutating func save() -> Start {
        guard let draft, !saving else { return .refused([:]) }
        let found = check(draft)
        if !found.isEmpty {
            showErrors = true
            derive()
            return .refused(found)
        }
        if isNew, known, checkins.count >= CheckinSetup.maxCheckins {
            formError = Self.full
            return .refused(["form": Self.full])
        }
        saving = true
        sent = draft
        formError = ""
        derive()
        return .write(Write(id: isNew ? nil : id, name: JSText.trim(draft.name), trackers: draft.trackers,
                            schedule: CheckinSetup.scheduleFromDraft(draft), paused: isNew ? nil : draft.paused))
    }

    /// The store's answer: the check-in it wrote, or a nil `id` when it wrote
    /// none (the record couldn't be read, the 32 filled up meanwhile, or this
    /// one went). `r` is the store after the write.
    public mutating func saved(_ id: String?, name: String = "", _ r: Reading) -> Outcome {
        let sent = sent
        self.sent = nil
        saving = false
        guard let id, let sent else {
            update(r)
            if !r.known { return .refused(["form": Self.notLoaded]) }
            let why = isNew ? Self.full : Self.deleted
            formError = why
            return .refused(["form": why])
        }
        let byUri = Dictionary(r.trackers.map { ($0.uri, $0) }) { $1 }
        let questions = CheckinSetup.promptChanges(sent, trackersByUri).map {
            Saved.Question(tracker: byUri[$0.tracker.uri] ?? $0.tracker, prompt: $0.prompt)
        }
        if isNew { created = true }
        let before = baseKey
        update(r)
        // What was saved stays up: `r` doesn't have this device's half yet. The
        // next update, once it has, takes the check-in as it is stored, when
        // that is something new.
        baseKey = before
        showErrors = false
        var clean = sent
        clean.prompts = [:]
        (initial, draft) = (clean, clean)
        derive()
        return .done(Saved(id: id, name: name, created: isNew, device: CheckinSetup.deviceFromDraft(sent), questions: questions))
    }

    // MARK: Derived

    private func check(_ d: CheckinDraft) -> DraftErrors {
        CheckinSetup.validateDraft(d, asked: asked, missing: missing, nameHint: nameHint)
    }

    private mutating func derive() {
        dirty = CheckinSetup.isDirty(draft, initial: initial, trackersByUri)
        (asked, missing) = CheckinSetup.trackerCounts(draft?.trackers ?? [], trackersByUri, health: health)
        let others = checkins.filter { c in checkin == nil || !JSText.utf8Equal(c.id ?? "", id) }.map { $0.name ?? "" }
        nameHint = CheckinSetup.suggestName(others, time: draft?.kind == "times" ? draft?.times.first ?? "" : suggest)
        errors = showErrors ? draft.map(check) ?? [:] : [:]
        status = if isNew {
            draft == nil ? .loading
                : known && checkins.count >= CheckinSetup.maxCheckins && !saving && !created ? .full : .ready
        } else if checkin == nil || draft == nil {
            known ? (checkin == nil ? .missing : .loading) : settled ? .unloaded : .loading
        } else {
            .ready
        }
    }
}
