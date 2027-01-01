// The check-in's state and writes (docs/ios/port/11-screens-home-checkin.md
// §4.7, §4.2, §5; 00 §3.14; `src/hooks/useCheckinFlow.js`): which occurrence
// is open, the card up now, what an answer writes, Undo, what happened
// elsewhere that answers a card, and when the check-in is finished. The words
// and the order of the cards are `CheckinFlow`'s and `CheckinModel`'s.
//
// A VALUE WITH A LIST OF EFFECTS. The engine never calls the store. Every
// action takes the store as it is now (`Reading`) and returns what to do, in
// order (`Effect`: the store's own actions, this device's Later, and the way to
// the summary). The app performs the whole list, then hands back each effect's
// result with a fresh reading (`performed`), which may return more: an answer
// is its entries, then the occurrence that lists them, then the move to the
// next card. `CheckinFlowEffects.send` is that loop. An empty list means there
// is nothing more to do until the next action, or the next change in the store
// or the clock, which the app tells it with `.update`.
//
// ONE THING AT A TIME. While a list is out the engine takes no action (`busy`
// for one that writes an answer, a no, a note or an undo), and an `.update`
// only waits: the list's own `performed` reads the store again. The store's
// writes are made at once (02 §3), so the screen never sees it busy.
//
// THE READING IS NEVER KEPT. It shares the store's own arrays, and a copy held
// here would make the store's next write copy them whole.
//
// WHERE THE JS DIFFERS IN SHAPE. React ran these as effects after each render;
// `settle` runs them in the order declared there, over and over until none of
// them changes anything. A skip's undo plan is an answer's with nothing added,
// so one revert puts both back. `carriedUndo` brings `reopen` with the plan.

import Foundation

// MARK: - What rides between the check-in and its summary

/// How a check-in is opened (`location.state`). `card` is a tracker's URI: the
/// row of the summary that was tapped, or the answer being undone.
public struct CheckinStart: Sendable, Hashable {
    /// The occurrence to open; nil finds the right one.
    public var rkey: String?
    public var card: String?
    /// Opened from the summary: its card answered, or passed, goes back there.
    public var fromSummary: Bool
    /// The last answer, undone from the summary: reverted here, then asked
    /// again.
    public var undo: CarriedUndo?

    public init(rkey: String? = nil, card: String? = nil, fromSummary: Bool = false, undo: CarriedUndo? = nil) {
        self.rkey = rkey
        self.card = card
        self.fromSummary = fromSummary
        self.undo = undo
    }
}

/// The last action as it rides to the summary, whose Undo brings it back.
public struct CarriedUndo: Sendable, Hashable {
    public var plan: UndoPlan
    /// "Run: 5.9 km", as the strip said it.
    public var text: String
    /// "Run".
    public var name: String
    /// This action ended the check-in, so undoing it opens it again.
    public var reopen: Bool

    public init(plan: UndoPlan, text: String, name: String, reopen: Bool) {
        self.plan = plan
        self.text = text
        self.name = name
        self.reopen = reopen
    }
}

/// How to take back one answer, or one no.
public struct UndoPlan: Sendable, Hashable {
    /// How the occurrence stood on a card.
    public struct Before: Sendable, Hashable {
        public var answered: Bool
        public var skipped: Bool
        /// What it had written for the card, as it was.
        public var entries: [EntryRef]
        /// A number's day as it stood: one record, or more where another app
        /// wrote it too (D-59).
        public var day: [EntryRef]

        public init(answered: Bool = false, skipped: Bool = false, entries: [EntryRef] = [], day: [EntryRef] = []) {
            self.answered = answered
            self.skipped = skipped
            self.entries = entries
            self.day = day
        }
    }

    /// The clock a start stopped, and the session that logged.
    public struct StoppedClock: Sendable, Hashable {
        public var running: RunningClock
        public var rkey: String?

        public init(running: RunningClock, rkey: String? = nil) {
            self.running = running
            self.rkey = rkey
        }
    }

    /// The tracker.
    public var uri: String
    public var before: Before
    /// The rkeys of the entries it wrote.
    public var added: [String]
    /// The entries it changed in place, as they were.
    public var edited: [EntryRef]
    /// The entries it deleted.
    public var removed: [EntryRef]
    /// A number tracker's answer: one value a day.
    public var number: Bool
    /// It started this tracker's clock.
    public var clock: Bool
    public var stopped: StoppedClock?
    /// The step it ticked.
    public var milestone: String?

    public init(uri: String, before: Before = Before(), added: [String] = [], edited: [EntryRef] = [],
                removed: [EntryRef] = [], number: Bool = false, clock: Bool = false, stopped: StoppedClock? = nil,
                milestone: String? = nil) {
        self.uri = uri
        self.before = before
        self.added = added
        self.edited = edited
        self.removed = removed
        self.number = number
        self.clock = clock
        self.stopped = stopped
        self.milestone = milestone
    }
}

// MARK: - The engine

public struct CheckinFlowEngine: Sendable {
    public enum Phase: String, Sendable, CaseIterable {
        /// Waiting for this session's first load, then opening.
        case loading
        /// The first load failed with nothing on this device.
        case unloaded
        /// No such check-in in a check-ins record this device couldn't read.
        case unread
        /// The record was read, and it isn't there.
        case missing
        /// Its trackers are archived, auto-tracked or gone.
        case empty
        /// Nothing to ask now (`nothing` says why): the JS's `none`.
        case nothing = "none"
        case ready
        /// The server turned the occurrence down for good.
        case lost
    }

    /// Why there is nothing to ask.
    public struct Nothing: Sendable, Hashable {
        /// When it asks next.
        public var next: Date?
        public var paused: Bool
        /// Everything it asks is logged already.
        public var logged: Bool

        public init(next: Date? = nil, paused: Bool = false, logged: Bool = false) {
            self.next = next
            self.paused = paused
            self.logged = logged
        }
    }

    /// Which way the next card comes in.
    public enum Direction: String, Sendable { case forward, back }

    public struct Progress: Sendable, Hashable {
        public var total: Int
        /// The card's place, from 1.
        public var current: Int
        /// Each card's segment, in order: answered, said no to or logged.
        public var done: [Bool]

        public init(total: Int, current place: Int, done: [Bool]) {
            self.total = total
            current = place
            self.done = done
        }

        /// As VoiceOver hears it on the card: "Question 3 of 6".
        public var words: String { "Question \(current) of \(total)" }
    }

    public enum LastKind: String, Sendable { case answer, skip, later }

    /// The last action, for the strip and Undo. A Later's plan is only its
    /// tracker.
    public struct LastAction: Sendable, Hashable {
        public var kind: LastKind
        public var plan: UndoPlan
        public var undoable: Bool
        public var uri: String { plan.uri }

        public init(kind: LastKind, plan: UndoPlan, undoable: Bool = true) {
            self.kind = kind
            self.plan = plan
            self.undoable = undoable
        }
    }

    /// The undo strip.
    public struct Strip: Sendable, Hashable {
        /// "Mood: Good", "Run: no run today", "Garden log: saved for later".
        public var text: String
        public var name: String
        public var undoable: Bool
        /// The answer a note can be added to; nil for one that keeps none.
        public var noteItem: SequenceItem?

        public init(text: String, name: String, undoable: Bool, noteItem: SequenceItem? = nil) {
            self.text = text
            self.name = name
            self.undoable = undoable
            self.noteItem = noteItem
        }
    }

    /// What a card answers with. A payload of another kind than the card's
    /// writes nothing.
    public enum Answer: Sendable, Hashable {
        /// A rating, a count, an amount, or a yes/no's 1 or 0: a real number,
        /// a measured amount's as displayed, with `stored` when it is a figure
        /// the card offered (its start, a pick), written as it is.
        case number(Double, stored: Int? = nil)
        case note(String)
        case choice(String)
        /// A form's rows, whole.
        case rows([[JSONObject]])
        /// A length of time. `category`: nil leaves it, `""` is none.
        case time(seconds: Double, category: String? = nil)
        case startClock(category: String? = nil)
        case stopClock
        /// A project's step, by its id.
        case step(String)
    }

    public enum Action: Sendable {
        /// The store, this device's settings, the clock or the connection
        /// changed (or the screen opened).
        case update
        case answer(SequenceItem, Answer)
        /// The real no (D-2).
        case skip(SequenceItem)
        /// Later: only this device knows (D-2).
        case later(SequenceItem)
        case undo
        case back
        /// From a card you went back to: on to the head of the queue.
        case next
        /// Any card of this occurrence (the queue on iPad).
        case show(String)
        /// Written to the answer's entry; on a card not answered yet it waits
        /// and rides the answer.
        case saveNote(SequenceItem, String)
        /// The screen's Try again.
        case retry
    }

    /// One thing for the app to do: a store action of 02 §3 with its
    /// arguments, unless it says otherwise. A `note`, `category`, `endedAt`,
    /// `text`, `choice` or `fields` that is nil is left as it is; `""` clears
    /// it.
    public enum Effect: Sendable, Hashable {
        case startOccurrence(checkin: String, date: String, n: Int)
        case answerOccurrence(rkey: String, tracker: String, entryRkey: String?)
        case skipOccurrence(rkey: String, tracker: String)
        case unanswerOccurrence(rkey: String, tracker: String, reopen: Bool)
        case finishOccurrence(rkey: String)

        /// `op: .set`.
        case logNumber(TrackerRef, value: Int, date: String, note: String?)
        case editDay(TrackerRef, date: String, value: Int, note: String?)
        /// Its `removed` is what went: every record of the day, or with `own`
        /// only the one this app keeps.
        case clearDay(TrackerRef, date: String, own: Bool)
        case addListEntry(TrackerRef, text: String?, choice: String?, date: String)
        case editListEntry(TrackerRef, EntryRef, text: String?, choice: String?)
        case deleteListEntry(TrackerRef, EntryRef)
        case addRow(TrackerRef, fields: [JSONObject], date: String, note: String?)
        case editRow(TrackerRef, EntryRef, fields: [JSONObject]?, note: String?)
        case deleteRow(TrackerRef, EntryRef)
        case addTimeEntry(TrackerRef, startedAt: String, endedAt: String, seconds: Double, category: String?, note: String?)
        case editTimeEntry(TrackerRef, EntryRef, endedAt: String?, category: String?, note: String?)
        case deleteTimeEntry(TrackerRef, EntryRef)
        case restoreEntry(TrackerRef, EntryRef)
        case startClock(TrackerRef, category: String?, note: String?)
        case stopClock
        case cancelClock
        case restoreClock(RunningClock)
        case setClockNote(String)
        case toggleMilestone(TrackerRef, id: String)

        /// `CheckinDeviceStore.setLater`.
        case setLater(checkin: String, date: String, tracker: String, on: Bool)
        /// Load the account again (`refresh`). The screen's Try again is busy
        /// until that load is over, and its result is not waited for here.
        case refresh
        /// Go to the summary: today's is done and nothing is left.
        case showSummary(rkey: String?)
        /// The check-in is over, or a card reopened from the summary was
        /// answered or passed: go to the summary, with what Undo there undoes.
        case done(rkey: String, last: CarriedUndo?)
    }

    /// The store, this device and the clock, as they are now.
    public struct Reading: Sendable {
        /// The words, in the reader's units.
        public var flow: CheckinFlow
        public var now: Date
        /// `TrackerStore.status`, and when a load last came back this session.
        public var status: LoadStatus
        public var settledAt: Date?
        /// Whether the check-ins record was read, or confirmed absent.
        public var checkinsKnown: Bool
        /// False only when the device says it is offline.
        public var online: Bool
        /// `loadWait` has passed since the screen opened.
        public var waited: Bool
        public var checkins: CheckinsValue?
        public var records: [OccurrenceRecord]
        public var trackers: [TrackerRef]
        /// `HealthDeviceStore`'s entries, by tracker URI: one that fills in
        /// here is never asked.
        public var health: [String: HealthDeviceEntry]
        public var entriesByTracker: [String: [EntryRef]]
        public var running: RunningClock?
        /// `privatePartSpace() != nil`: a private column can be written here.
        public var partsWritable: Bool
        /// This device's times or window for the check-in.
        public var device: CheckinDevice?
        /// The trackers put off with Later, by a check-in's id and a day.
        public var laterFor: @Sendable (String, String) -> [String]
        /// Last night's occurrences this device let go (`HomeLetGo` keys).
        public var letGo: Set<String>

        public init(flow: CheckinFlow, now: Date, status: LoadStatus, settledAt: Date? = nil, checkinsKnown: Bool = false,
                    online: Bool = true, waited: Bool = false, checkins: CheckinsValue? = nil,
                    records: [OccurrenceRecord] = [], trackers: [TrackerRef] = [], health: [String: HealthDeviceEntry],
                    entriesByTracker: [String: [EntryRef]] = [:], running: RunningClock? = nil, partsWritable: Bool = false,
                    device: CheckinDevice? = nil,
                    laterFor: @escaping @Sendable (String, String) -> [String] = { _, _ in [] }, letGo: Set<String> = []) {
            self.flow = flow
            self.now = now
            self.status = status
            self.settledAt = settledAt
            self.checkinsKnown = checkinsKnown
            self.online = online
            self.waited = waited
            self.checkins = checkins
            self.records = records
            self.trackers = trackers
            self.health = health
            self.entriesByTracker = entriesByTracker
            self.running = running
            self.partsWritable = partsWritable
            self.device = device
            self.laterFor = laterFor
            self.letGo = letGo
        }

        /// The ones the check-in could ask on this device.
        var askable: [TrackerRef] { CheckinModel.askable(trackers, health: health) }
        func tracker(_ uri: String) -> TrackerRef? { trackers.first { same($0.uri, uri) } }
        func record(_ rkey: String?) -> OccurrenceRecord? {
            rkey.flatMap { rkey in records.first { $0.rkey.map { same($0, rkey) } ?? false } }
        }

        func entries(_ uri: String) -> [EntryRef] { entriesByTracker[uri] ?? [] }
        func entry(_ uri: String, _ rkey: String) -> EntryRef? { entries(uri).first { same($0.rkey, rkey) } }
    }

    /// Online, the check-in waits for this session's first load before it
    /// opens (a snapshot can be hours old). This caps the wait on a network
    /// that hangs: past it the snapshot is used, and the merge on sync keeps
    /// another device's answers.
    public static let loadWait: Duration = .seconds(8)

    // MARK: What the screen draws

    public let checkinId: String
    public let start: CheckinStart
    public private(set) var phase = Phase.loading
    /// Why, in `.nothing`.
    public private(set) var nothing: Nothing?
    /// The occurrence open.
    public private(set) var rkey: String?
    /// The check-in, as the store holds it.
    public private(set) var checkin: CheckinDef?
    public private(set) var occurrence: OccurrenceRecord?
    /// The day it is about, and today: they differ on last night's.
    public private(set) var date: String?
    public private(set) var today = ""
    /// What is done, in the check-in's order, then what is still to ask.
    public private(set) var sequence: [SequenceItem] = []
    /// The card up: one you went back to, else the first still to ask.
    public private(set) var current: SequenceItem?
    /// `current`'s place in `sequence`.
    public private(set) var index: Int?
    /// The card that peeks out behind it.
    public private(set) var nextAsk: SequenceItem?
    public private(set) var progress: Progress?
    public private(set) var strip: Strip?
    /// nil for the first card.
    public private(set) var enter: Direction?
    public private(set) var last: LastAction?
    /// Notes written before the answer, by tracker.
    public private(set) var pendingNotes: [String: String] = [:]

    /// The card up is done already: its foot says Next, not Later.
    public var reviewing: Bool { current.map { $0.status != .ask } ?? false }
    public var canBack: Bool { index.map { $0 > 0 } ?? false }
    /// An answer, a no, a note or an undo is being written.
    public var busy: Bool {
        switch work {
        case nil, .told?, .start?: false
        default: true
        }
    }

    // MARK: Kept between readings

    /// A card gone back to, by its tracker.
    private var view: String?
    /// Put off in this visit.
    private var sessionLater: [String] = []
    private var resolved = false
    private var resolvedAt: Date?
    /// The occurrence was started in this visit.
    private var startedHere = false
    private var finishing = false
    /// The card the summary reopened, until it is answered or passed.
    private var returnCard: String?
    private var hadOccurrence = false
    private var seeded = false
    private var linked: Set<Linked> = []
    private var undoneCarried = false
    /// The list that is out; nil when there is none.
    private var work: Work?

    private struct Linked: Hashable {
        var uri: CodeUnits
        var rkey: CodeUnits
    }

    /// What a list's results are for.
    private enum Work: Sendable {
        /// Nothing waits on them.
        case told
        case start
        /// An answer's entries.
        case write(Commit)
        /// The occurrence told of them.
        case mark(LastAction)
        case skip(LastAction)
        /// `clearing`: the strip goes with it.
        case undo(uri: String, clearing: Bool)
        case note
    }

    /// An answer being written.
    private struct Commit: Sendable {
        enum Kind: Sendable {
            /// One write that adds nothing to list.
            case plain
            /// One new entry.
            case adds
            /// One entry changed in place.
            case edits(EntryRef)
            /// A form's rows: how many were edited, added and deleted.
            case rows(edits: [EntryRef], adds: Int, removes: [EntryRef], changing: Bool)
            case stopClock
            case startClock(stopping: RunningClock?)
            /// A session's length changed; the answer's other sessions go.
            case length(EntryRef, rest: [EntryRef])
            case trimmed(EntryRef, rest: [EntryRef])
            case step(String)
        }

        var tracker: TrackerRef
        var before: UndoPlan.Before
        var kind: Kind
    }

    public init(checkin id: String, start: CheckinStart = CheckinStart()) {
        checkinId = id
        self.start = start
        let card = start.card.flatMap { $0.isEmpty ? nil : $0 }
        view = card
        returnCard = start.fromSummary ? card : nil
    }

    // MARK: In

    /// Takes an action, and returns what to do. A list that isn't empty is
    /// performed whole and handed to `performed`.
    public mutating func send(_ action: Action, _ reading: Reading) -> [Effect] {
        guard work == nil else { return [] }
        derive(reading)
        let out: [Effect]
        switch action {
        case .update: out = []
        case let .answer(item, answer): out = write(answer, for: item, reading)
        case let .skip(item): out = skip(item, reading)
        case let .later(item): out = later(item, reading)
        case .undo: out = undo(reading)
        case .back:
            if let index, index > 0 {
                view = sequence[index - 1].uri
                enter = .back
            }
            out = []
        case .next: out = next(reading)
        case let .show(uri):
            if let i = sequence.firstIndex(where: { same($0.uri, uri) }) {
                enter = i < index ?? -1 ? .back : .forward
                view = uri
            }
            out = []
        case let .saveNote(item, text): out = saveNote(text, for: item, reading)
        case .retry: out = retry()
        }
        return out.isEmpty ? settle(reading) : out
    }

    /// The list was performed: each effect's result, in its order (nil where
    /// the store did nothing), and the store as it is now.
    public mutating func performed(_ results: [OkResult?], _ reading: Reading) -> [Effect] {
        let done = work
        work = nil
        let out: [Effect]
        switch done {
        case .start?:
            if let rkey = results.first??.rkey {
                self.rkey = rkey
                phase = .ready
            } else {
                nothing = Nothing()
                phase = .nothing
            }
            out = []
        case let .write(commit)?: out = wrote(commit, results, reading)
        case let .mark(action)?: out = finish(action, reading)
        case var .skip(action)?:
            action.plan.removed = zip(action.plan.removed, results).flatMap { entry, result in
                result.map { $0.removed.isEmpty ? [entry] : $0.removed } ?? [entry]
            }
            out = finish(action, reading)
        case let .undo(uri, clearing)?:
            undone(uri, clearing: clearing)
            out = []
        case .told?, .note?, nil: out = []
        }
        return out.isEmpty ? settle(reading) : out
    }

    /// The note an answer carries (or will carry).
    public func note(for item: SequenceItem, _ reading: Reading) -> String {
        if item.status == .ask { return pendingNotes[item.uri] ?? "" }
        let t = reading.tracker(item.uri) ?? item.tracker
        let mine = reading.flow.occurrenceEntries(occurrence, tracker: t, entries: reading.entries(item.uri))
        if let entry = t.substrate == .dataset ? mine.first : mine.last { return Connections.text(entry.value["note"]) }
        return reading.flow.clockOnCard(reading.running, uri: item.uri, date: date) ? reading.running?.note ?? "" : ""
    }

    // MARK: What follows from the store

    /// Everything the screen draws, from the state and the store.
    private mutating func derive(_ r: Reading) {
        let model = r.flow.model
        checkin = r.checkins?.checkins?.first { $0.id.map { same($0, checkinId) } ?? false }
        occurrence = r.record(rkey)
        date = model.readOccurrence(occurrence)?.date
        today = model.dayKey(r.now)
        if let checkin, let occurrence {
            sequence = r.flow.sequenceFor(checkin, occurrence: occurrence, trackers: r.askable,
                                          entriesByTracker: r.entriesByTracker,
                                          later: date.map { r.laterFor(checkinId, $0) } ?? [], day: date)
        } else {
            sequence = []
        }
        place(r)
    }

    /// The card up, and what is drawn around it.
    private mutating func place(_ r: Reading) {
        index = viewed ?? head
        current = index.map { sequence[$0] }
        nextAsk = index.flatMap { i in sequence[(i + 1)...].first(where: asks) }
        progress = sequence.isEmpty ? nil : Progress(
            total: sequence.count,
            current: max(1, index.map { $0 + 1 } ?? sequence.count { $0.status != .ask }),
            done: sequence.map { $0.status != .ask })
        strip = strip(last, r, occurrence, date, today, sequence)
    }

    private var viewed: Int? { view.flatMap { uri in sequence.firstIndex { same($0.uri, uri) } } }
    private var head: Int? { sequence.firstIndex(where: asks) }

    /// Still to ask, and not put off in this visit.
    private func asks(_ item: SequenceItem) -> Bool {
        item.status == .ask && !sessionLater.contains { same($0, item.uri) }
    }

    /// The hook's effects, in its order, until none has anything to do.
    private mutating func settle(_ r: Reading) -> [Effect] {
        while true {
            derive(r)
            var out: [Effect] = []
            let phase = phase, rkey = rkey
            var again = false

            // The first load failed with nothing cached.
            if phase == .loading, r.status == .error {
                self.phase = .unloaded
                again = true
            }
            // Opened from a snapshot without this check-in, or its trackers:
            // look again when a load lands.
            if phase == .missing || phase == .empty, let at = r.settledAt, at != resolvedAt {
                resolved = false
                self.phase = .loading
                again = true
            }
            if phase == .unread, r.checkinsKnown || checkin != nil {
                resolved = false
                self.phase = .loading
                again = true
            }
            if !resolved, r.status == .ready, r.settledAt != nil || !r.online || r.waited {
                out += open(r)
                again = true
            }
            // The occurrence was here and is gone: the server turned its write
            // down for good, and the store undid it. Never retried by itself,
            // so a write that keeps being refused can't loop.
            if phase == .ready, rkey != nil {
                if occurrence != nil {
                    hadOccurrence = true
                } else if hadOccurrence, r.status == .ready {
                    hadOccurrence = false
                    self.rkey = nil
                    self.phase = .lost
                    again = true
                }
            }
            if phase == .ready, let occurrence, let rkey {
                let up = index != nil, before = last
                if seed(occurrence, r) { again = true }
                out += links(rkey, r)
                if !up { out += finishing(rkey, before, r) }
            }
            if phase == .ready, let rkey, let undo = start.undo, !undoneCarried {
                undoneCarried = true
                let effects = revert(undo.plan, .answer, rkey: rkey, reopen: undo.reopen, r)
                work = .undo(uri: undo.plan.uri, clearing: false)
                if effects.isEmpty, out.isEmpty { return performed([], r) }
                out += effects
            }

            if !out.isEmpty {
                if work == nil { work = .told }
                return out
            }
            if !again { return [] }
        }
    }

    /// Opens the occurrence, once.
    private mutating func open(_ r: Reading) -> [Effect] {
        resolved = true
        resolvedAt = r.settledAt
        // Only a record that was read can say it isn't there.
        guard let checkin else {
            phase = r.checkinsKnown ? .missing : .unread
            return []
        }
        let given = start.rkey.flatMap { $0.isEmpty ? nil : $0 }
        if given == nil, r.flow.sequenceFor(checkin, occurrence: nil, trackers: r.askable, entriesByTracker: r.entriesByTracker,
                                            later: [], day: today).isEmpty {
            phase = .empty
            return []
        }
        if let given, r.record(given) != nil {
            rkey = given
            phase = .ready
            return []
        }
        // Ranked as Home ranks: last night's, let go on this device, reads as
        // finished, so Start opens tonight's.
        let kept = HomeLetGo.letGoContext(records: r.records, laterFor: r.laterFor, letGo: r.letGo, now: r.now, cal: r.flow.model.cal)
        let context = FlowContext(device: r.device, records: kept.records, trackers: r.askable,
                                  entriesByTracker: r.entriesByTracker, laterFor: kept.laterFor,
                                  pausedUntil: r.checkins?.pausedUntil, pauses: r.checkins?.pauses)
        switch r.flow.resolveOccurrence(checkin, now: r.now, ctx: context) {
        case let .resume(rkey, _, _):
            self.rkey = rkey
            phase = .ready
            return []
        case let .start(date, n):
            startedHere = true
            work = .start
            return [.startOccurrence(checkin: checkinId, date: date, n: n)]
        case let .summary(rkey, _):
            return [.showSummary(rkey: rkey)]
        case let .none(next, logged):
            nothing = Nothing(next: next, paused: r.flow.model.isPaused(checkin, now: r.now, pausedUntil: r.checkins?.pausedUntil),
                              logged: logged)
            phase = .nothing
            return []
        }
    }

    /// Coming back to an occurrence under way: the strip offers the last
    /// answer written in it, found by its entries' times. Its undo takes the
    /// day to have been empty before, which holds for every card but a count
    /// (asked again after a log outside the check-in), so a count has none.
    private mutating func seed(_ occurrence: OccurrenceRecord, _ r: Reading) -> Bool {
        guard !seeded else { return false }
        seeded = true
        // A card reopened from the summary is about that card alone, and an
        // occurrence finished already has no answer that is still the last.
        guard last == nil, returnCard == nil, start.undo == nil, let read = r.flow.model.readOccurrence(occurrence), !read.finished
        else { return false }
        let cal = r.flow.model.cal
        let started = JSDate.parseMs(read.startedAt, cal: cal) ?? 0
        var best: (item: SequenceItem, at: Double, entries: [EntryRef])?
        for item in sequence where item.status == .answered {
            let mine = r.flow.occurrenceEntries(occurrence, tracker: item.tracker, entries: r.entries(item.uri))
            // A workout imported from a file and linked was never written
            // here: its Undo would delete the import.
            if item.tracker.substrate != .number, mine.contains(where: { $0.value["auto"] == .bool(true) }) { continue }
            let at = mine.reduce(0) { max($0, JSDate.parseMs($1.value["createdAt"]?.stringValue, cal: cal) ?? 0) }
            if at == 0 || at < started { continue }
            if best.map({ at > $0.at }) ?? true { best = (item, at, mine) }
        }
        guard let best else { return false }
        let number = best.item.tracker.substrate == .number
        last = LastAction(kind: .answer, plan: UndoPlan(uri: best.item.uri, added: number ? [] : best.entries.map(\.rkey), number: number),
                          undoable: CheckinFlow.cardKind(best.item.tracker) != .count)
        return true
    }

    /// What happened elsewhere, linked to this occurrence (D-19): the session
    /// of a clock started on a card, wherever it was stopped; a game played on
    /// its page that day; and the workouts imported from a file that day, every
    /// one no other occurrence of the day lists. A workout logged by hand on
    /// its page is left to the card.
    private mutating func links(_ rkey: String, _ r: Reading) -> [Effect] {
        guard let date, let read = r.flow.model.readOccurrence(occurrence) else { return [] }
        let listed = read.entries.map(CheckinModel.lastSegment)
        // Worked out only for a card that asks: most readings have none.
        var claimed: [String]?
        func taken() -> [String] {
            if claimed == nil { claimed = r.flow.claimedOn(r.records, checkinId: checkinId, date: date, except: rkey) }
            return claimed ?? []
        }
        var out: [Effect] = []
        for item in sequence {
            let found: [EntryRef]
            switch (CheckinFlow.cardKind(item.tracker), item.status) {
            case (.time, .answered):
                let mine = r.flow.occurrenceEntries(occurrence, tracker: item.tracker, entries: r.entries(item.uri))
                found = mine.count == 1 && !listed.contains { same($0, mine[0].rkey) } ? mine : []
            case (.game, .ask):
                found = CheckinFlow.gameSessionOn(r.entries(item.uri), date: date, exclude: taken()).map { [$0] } ?? []
            case (.workout, .ask) where Workout.isWorkout(item.tracker):
                let rows = CheckinFlow.importedRowsOn(r.entries(item.uri), date: date, exclude: taken() + listed)
                // One import answers one check-in: another asking for this
                // tracker too, that day, keeps it.
                found = rows.isEmpty ? [] : CheckinFlow.importedRowsOn(rows, date: date, exclude: others(rkey, date, r))
            default:
                found = []
            }
            for entry in found where linked.insert(Linked(uri: CodeUnits(item.uri), rkey: CodeUnits(entry.rkey))).inserted {
                out.append(.answerOccurrence(rkey: rkey, tracker: item.uri, entryRkey: entry.rkey))
            }
        }
        return out
    }

    /// The entries every other occurrence of a day lists.
    private func others(_ rkey: String, _ date: String, _ r: Reading) -> [String] {
        r.records.flatMap { record -> [String] in
            if let own = record.rkey, same(own, rkey) { return [] }
            guard let o = r.flow.model.readOccurrence(record), same(o.date, date) else { return [] }
            return o.entries.map(CheckinModel.lastSegment)
        }
    }

    /// Nothing is left but the cards put off in this visit: finish, and go to
    /// the summary.
    private mutating func finishing(_ rkey: String, _ last: LastAction?, _ r: Reading) -> [Effect] {
        guard !finishing, let read = r.flow.model.readOccurrence(occurrence) else { return [] }
        finishing = true
        let touched = !read.answered.isEmpty || !read.skipped.isEmpty
        // An anytime or count occurrence started in this visit with nothing
        // answered in it is no check-in.
        let kind = CheckinModel.normalizeSchedule(checkin?.schedule).kind
        let finish = sequence.contains { $0.status != .ask } && (touched || !(startedHere && (kind == .anytime || kind == .count)))
        let done = Effect.done(rkey: rkey, last: carried(last, reopen: finish && !read.finished, r))
        return finish ? [.finishOccurrence(rkey: rkey), done] : [done]
    }

    // MARK: Answers

    private mutating func write(_ answer: Answer, for item: SequenceItem, _ r: Reading) -> [Effect] {
        let kind = CheckinFlow.cardKind(item.tracker)
        guard let rkey, let date else { return [] }
        let t = r.tracker(item.uri) ?? item.tracker
        let before = before(item, t, rkey, r)
        let note = pendingNotes[item.uri].flatMap { $0.isEmpty ? nil : $0 }
        guard let (kept, effects) = writes(answer, kind, t, before, date: date, note: note, r) else { return [] }
        work = .write(Commit(tracker: t, before: before, kind: kept))
        return effects.isEmpty ? performed([], r) : effects
    }

    private func before(_ item: SequenceItem, _ t: TrackerRef, _ rkey: String, _ r: Reading) -> UndoPlan.Before {
        let record = r.record(rkey), read = r.flow.model.readOccurrence(record)
        func holds(_ list: [String]?) -> Bool { list?.contains { same($0, item.uri) } ?? false }
        return UndoPlan.Before(answered: holds(read?.answered), skipped: holds(read?.skipped),
                               entries: r.flow.occurrenceEntries(record, tracker: t, entries: r.entries(item.uri)),
                               day: r.entries(item.uri).filter { $0.value["date"]?.stringValue == date })
    }

    /// The store's own action for a kind (data-map §2.2, §2.3); nil refuses.
    private func writes(_ answer: Answer, _ kind: CardKind, _ t: TrackerRef, _ before: UndoPlan.Before, date: String,
                        note: String?, _ r: Reading) -> (Commit.Kind, [Effect])? {
        let editing = before.answered && !before.entries.isEmpty
        switch (kind, answer) {
        case let (.rating, .number(value, stored)), let (.count, .number(value, stored)), let (.yesno, .number(value, stored)),
             let (.amount, .number(value, stored)):
            // The no on an amount is the real no (D-2), never a 0.
            if kind == .amount, !(value > 0) { return nil }
            let prev = before.entries.first ?? CheckinFlow.dayEntry(r.entries(t.uri), date: date)
            guard let figure = stored ?? self.stored(value, kind, t, prev, r) else { return nil }
            // The day's total, never a delta (spec §5): a day already logged
            // is rewritten in place, an empty one is logged.
            return (.plain, [prev == nil ? .logNumber(t, value: figure, date: date, note: note)
                    : .editDay(t, date: date, value: figure, note: note)])

        case let (.note, .note(text)):
            if editing, let entry = before.entries.last { return (.edits(entry), [.editListEntry(t, entry, text: text, choice: nil)]) }
            return (.adds, [.addListEntry(t, text: text, choice: nil, date: date)])
        case let (.choice, .choice(choice)):
            if editing, let entry = before.entries.last { return (.edits(entry), [.editListEntry(t, entry, text: nil, choice: choice)]) }
            return (.adds, [.addListEntry(t, text: note, choice: choice, date: date)])

        case let (.workout, .rows(given)):
            let rows = given.filter { !$0.isEmpty }
            guard !rows.isEmpty else { return nil }
            // The store splits each row by its columns' visibility. Where a
            // private column can't be written here, new rows carry its values
            // once, so the store says once that it kept them out.
            let locks = FieldPrivacy.privateInputLocks(t, writable: r.partsWritable)
            func added(_ rows: [[JSONObject]], _ note: String?) -> [Effect] {
                RowLocks.lockedOnce(rows.map { $0.map(JSONValue.object) }, locks).enumerated().map { i, fields in
                    .addRow(t, fields: fields.compactMap(\.objectValue), date: date, note: i == 0 ? note : nil)
                }
            }
            guard editing else {
                return (.rows(edits: [], adds: rows.count, removes: [], changing: false), added(rows, note))
            }
            let change = CheckinFlow.rowChanges(before.entries, rows: rows.map { $0.map(FieldValue.init(raw:)) })
            return (.rows(edits: change.edit.map(\.entry), adds: change.add.count, removes: change.remove, changing: true),
                    change.edit.map { .editRow(t, $0.entry, fields: $0.fields.map(\.raw), note: nil) }
                        + added(change.add.map { $0.map(\.raw) }, nil)
                        + change.remove.map { .deleteRow(t, $0) })

        case (.time, .stopClock):
            // Only this card's clock: its session is dated by its start, so a
            // clock started this morning never answers last night's card.
            guard r.flow.clockOnCard(r.running, uri: t.uri, date: date) else { return nil }
            return (.stopClock, [.stopClock])
        case let (.time, .startClock(category)):
            // A clock started now can't belong to another day. Whatever clock
            // runs is stopped by this start, and its undo puts that one back.
            guard date == r.flow.model.dayKey(r.now) else { return nil }
            return (.startClock(stopping: r.running), [.startClock(t, category: Self.text(category), note: note)])
        case let (.time, .time(seconds, category)):
            let length = max(0, jsRound(seconds.isFinite ? seconds : 0))
            guard length > 0 else { return nil }
            if editing, let first = before.entries.first {
                let cal = r.flow.model.cal
                let began = [first.value["startedAt"], first.value["createdAt"]].lazy.compactMap { Self.text($0?.stringValue) }.first
                guard let at = JSDate.parseMs(began, cal: cal), let ended = ISOTime.string(ms: at + length * 1000) else { return nil }
                return (.length(first, rest: Array(before.entries.dropFirst())),
                        [.editTimeEntry(t, first, endedAt: ended, category: category, note: nil)])
            }
            let read = r.flow.model.readOccurrence(r.record(rkey))
            guard let at = r.flow.sessionTimes(date: date, seconds: length, now: r.now, startedAt: read?.startedAt) else { return nil }
            return (.adds, [.addTimeEntry(t, startedAt: ISOTime.string(at.startedAt), endedAt: ISOTime.string(at.endedAt),
                                          seconds: length, category: Self.text(category), note: note)])

        case let (.project, .step(id)):
            return id.isEmpty ? nil : (.step(id), [.toggleMilestone(t, id: id)])
        default:
            return nil
        }
    }

    /// A typed figure as the record keeps it: a measured amount's display
    /// number in the base unit, the day's own value, saved as it read, keeping
    /// its stored integer.
    private func stored(_ value: Double, _ kind: CardKind, _ t: TrackerRef, _ prev: EntryRef?, _ r: Reading) -> Int? {
        let holder = FigureHolder(t)
        guard kind == .amount, Figures.isMeasured(holder) else {
            return toStored(value.isNaN ? 0 : value, scale: Scale.clamp(t.value["scale"]))
        }
        let seed = prev.map { FigureSeed(stored: .double(jsNumber($0.value["value"]))) }
        return FigureHelpers.typedToStored(holder, value, seeds: [seed], viewer: r.flow.viewer)
    }

    /// An answer's entries were written: list them on the occurrence.
    private mutating func wrote(_ commit: Commit, _ results: [OkResult?], _ r: Reading) -> [Effect] {
        guard let rkey else { return [] }
        let t = commit.tracker
        let first = results.first ?? nil, ok = first?.ok ?? false
        var plan = UndoPlan(uri: t.uri, before: commit.before, number: t.substrate == .number)
        var undoable = true
        switch commit.kind {
        case .plain:
            guard ok else { return [] }
        case .adds:
            guard ok else { return [] }
            plan.added = [first?.rkey].compactMap(Self.text)
        case let .edits(entry):
            guard ok else { return [] }
            plan.edited = [entry]
        case let .rows(edits, adds, removes, changing):
            plan.edited = zip(edits, results).filter { $0.1?.ok ?? false }.map(\.0)
            plan.added = results.dropFirst(edits.count).prefix(adds).compactMap { $0?.ok == true ? Self.text($0?.rkey) : nil }
            plan.removed = removes
            guard changing || !plan.added.isEmpty else { return [] }
        case .stopClock:
            guard ok else { return [] }
            plan.added = [first?.rkey].compactMap(Self.text)
            // Its undo would run the clock on from now.
            undoable = false
        case let .startClock(stopping):
            guard let running = r.running, same(running.trackerUri, t.uri) else { return [] }
            plan.clock = true
            plan.stopped = stopping.map { UndoPlan.StoppedClock(running: $0, rkey: Self.text(first?.rkey)) }
        case let .length(entry, rest):
            guard ok else { return [] }
            if !rest.isEmpty {
                work = .write(Commit(tracker: t, before: commit.before, kind: .trimmed(entry, rest: rest)))
                return rest.map { .deleteTimeEntry(t, $0) }
            }
            plan.edited = [entry]
        case let .trimmed(entry, rest):
            plan.edited = [entry]
            plan.removed = rest
        case let .step(id):
            guard ok else { return [] }
            plan.milestone = id
        }
        let action = LastAction(kind: .answer, plan: plan, undoable: undoable)
        let marks: [Effect] = !plan.added.isEmpty
            ? plan.added.map { .answerOccurrence(rkey: rkey, tracker: t.uri, entryRkey: $0) }
            : commit.before.answered ? [] : [.answerOccurrence(rkey: rkey, tracker: t.uri, entryRkey: nil)]
        if marks.isEmpty { return finish(action, r) }
        work = .mark(action)
        return marks
    }

    /// An answer or a no is written: the strip, and on.
    private mutating func finish(_ action: LastAction, _ r: Reading) -> [Effect] {
        last = action
        pendingNotes[action.uri] = nil
        return moveOn(action.uri, action, r)
    }

    /// Back to the head of the queue, or to the summary when the card was
    /// reopened from it.
    private mutating func moveOn(_ uri: String, _ action: LastAction?, _ r: Reading) -> [Effect] {
        if let card = returnCard, same(card, uri), let rkey {
            returnCard = nil
            work = .told
            return [.done(rkey: rkey, last: carried(action, reopen: false, r))]
        }
        view = nil
        enter = .forward
        return []
    }

    private mutating func next(_ r: Reading) -> [Effect] {
        if let current, let card = returnCard, same(card, current.uri) { return moveOn(current.uri, nil, r) }
        view = nil
        enter = .forward
        return []
    }

    /// The real no (D-2): a skip, no entry. A card answered in this occurrence
    /// loses its entry; one logged outside the check-in has no real no.
    private mutating func skip(_ item: SequenceItem, _ r: Reading) -> [Effect] {
        guard let rkey, let date, item.status != .logged else { return [] }
        let t = r.tracker(item.uri) ?? item.tracker
        let before = before(item, t, rkey, r)
        // The entry goes first: a no beside an entry on its day reads as
        // logged.
        let removed = before.answered ? before.entries : []
        work = .skip(LastAction(kind: .skip, plan: UndoPlan(uri: t.uri, before: before, removed: removed)))
        return removed.compactMap { Self.removal(of: $0, t, date) } + [.skipOccurrence(rkey: rkey, tracker: t.uri)]
    }

    private mutating func later(_ item: SequenceItem, _ r: Reading) -> [Effect] {
        guard let date else { return [] }
        if !sessionLater.contains(where: { same($0, item.uri) }) { sessionLater.append(item.uri) }
        let action = LastAction(kind: .later, plan: UndoPlan(uri: item.uri))
        last = action
        let on = moveOn(item.uri, action, r)
        work = .told
        return [.setLater(checkin: checkinId, date: date, tracker: item.uri, on: true)] + on
    }

    // MARK: Undo

    private mutating func undo(_ r: Reading) -> [Effect] {
        guard let last, last.undoable, let rkey else { return [] }
        let effects = revert(last.plan, last.kind, rkey: rkey, reopen: false, r)
        if effects.isEmpty {
            undone(last.uri, clearing: true)
            return []
        }
        work = .undo(uri: last.uri, clearing: true)
        return effects
    }

    private mutating func undone(_ uri: String, clearing: Bool) {
        if clearing { last = nil }
        view = uri
        enter = .back
    }

    /// Takes one action back: the occurrence asks again, then the entries as
    /// they were, the clock, the step, and the occurrence as it stood.
    private mutating func revert(_ p: UndoPlan, _ kind: LastKind, rkey: String, reopen: Bool, _ r: Reading) -> [Effect] {
        if kind == .later {
            sessionLater.removeAll { same($0, p.uri) }
            return date.map { [.setLater(checkin: checkinId, date: $0, tracker: p.uri, on: false)] } ?? []
        }
        guard let t = r.tracker(p.uri), let date else { return [] }
        var out: [Effect] = [.unanswerOccurrence(rkey: rkey, tracker: p.uri, reopen: reopen)]
        if p.number {
            // Only what the answer wrote, then the day as it stood.
            out.append(.clearDay(t, date: date, own: true))
            out += p.before.day.map { .restoreEntry(t, $0) }
        } else {
            func remove(_ rkey: String) -> [Effect] {
                r.entry(p.uri, rkey).flatMap { Self.removal(of: $0, t, date) }.map { [$0] } ?? []
            }
            for rkey in p.added { out += remove(rkey) }
            // Changed in place: a delete and a put on the same rkey, which the
            // outbox folds into the put.
            for entry in p.edited { out += remove(entry.rkey) + [.restoreEntry(t, entry)] }
            for entry in p.removed { out.append(.restoreEntry(t, entry)) }
        }
        var running = r.running
        if p.clock, let clock = running, same(clock.trackerUri, p.uri) {
            out.append(.cancelClock)
            running = nil
        }
        if let stopped = p.stopped {
            // The clock this start stopped: its session out, the clock back.
            if let rkey = stopped.rkey, let other = r.tracker(stopped.running.trackerUri), let entry = r.entry(other.uri, rkey) {
                out.append(.deleteTimeEntry(other, entry))
            }
            if running == nil { out.append(.restoreClock(stopped.running)) }
        }
        if let step = p.milestone { out.append(.toggleMilestone(t, id: step)) }
        if p.before.answered {
            if p.number || p.before.entries.isEmpty {
                out.append(.answerOccurrence(rkey: rkey, tracker: p.uri, entryRkey: nil))
            } else {
                out += p.before.entries.map { .answerOccurrence(rkey: rkey, tracker: p.uri, entryRkey: $0.rkey) }
            }
        } else if p.before.skipped {
            out.append(.skipOccurrence(rkey: rkey, tracker: p.uri))
        }
        return out
    }

    /// Deletes one entry with its substrate's own action (data-map §2.3). A
    /// game's or a project's is not the check-in's to delete.
    private static func removal(of entry: EntryRef, _ t: TrackerRef, _ date: String) -> Effect? {
        switch t.substrate {
        case .number?: .clearDay(t, date: text(entry.value["date"]?.stringValue) ?? date, own: false)
        case .time?: .deleteTimeEntry(t, entry)
        case .list?: .deleteListEntry(t, entry)
        case .dataset?: .deleteRow(t, entry)
        default: nil
        }
    }

    // MARK: Notes and Try again

    private mutating func saveNote(_ text: String, for item: SequenceItem, _ r: Reading) -> [Effect] {
        let body = JSText.trim(text)
        // A card said no to keeps no note.
        if item.status == .skipped { return [] }
        if item.status == .ask {
            pendingNotes[item.uri] = body
            return []
        }
        let t = r.tracker(item.uri) ?? item.tracker
        let mine = r.flow.occurrenceEntries(r.record(rkey), tracker: t, entries: r.entries(item.uri))
        let effect: Effect?
        switch t.substrate {
        case .number?:
            effect = mine.first.flatMap { entry in
                guard let day = entry.value["date"]?.stringValue else { return nil }
                let value = jsNumber(entry.value["value"])
                return .editDay(t, date: day, value: value.isFinite ? JSONValue.safeInt(value) ?? 0 : 0, note: body)
            }
        case .list?: effect = mine.last.map { .editListEntry(t, $0, text: body, choice: nil) }
        case .dataset?: effect = mine.first.map { .editRow(t, $0, fields: nil, note: body) }
        case .time?:
            effect = mine.last.map { .editTimeEntry(t, $0, endedAt: nil, category: nil, note: body) }
                ?? (r.flow.clockOnCard(r.running, uri: t.uri, date: date) ? .setClockNote(body) : nil)
        default: effect = nil
        }
        guard let effect else { return [] }
        work = .note
        return [effect]
    }

    private mutating func retry() -> [Effect] {
        // Not loaded: read again. The card stays up meanwhile; a load that
        // lands opens the occurrence, one that fails leaves the card.
        if phase == .unloaded || phase == .unread {
            work = .told
            return [.refresh]
        }
        resolved = false
        startedHere = false
        finishing = false
        view = nil
        last = nil
        phase = .loading
        return []
    }

    // MARK: The strip

    /// The last action as it rides to the summary, in the store's words now.
    private func carried(_ l: LastAction?, reopen: Bool, _ r: Reading) -> CarriedUndo? {
        guard let l, l.undoable, l.kind != .later else { return nil }
        let record = r.record(rkey), model = r.flow.model
        return strip(l, r, record, model.readOccurrence(record)?.date, model.dayKey(r.now), []).map {
            CarriedUndo(plan: l.plan, text: $0.text, name: $0.name, reopen: reopen)
        }
    }

    private func strip(_ l: LastAction?, _ r: Reading, _ occurrence: OccurrenceRecord?, _ date: String?, _ today: String,
                       _ sequence: [SequenceItem]) -> Strip? {
        guard let l, let t = r.tracker(l.uri) else { return nil }
        let kind = CheckinFlow.cardKind(t), name = CheckinFlow.nameOf(t)
        let words: String
        switch l.kind {
        case .later:
            words = "saved for later"
        case .skip:
            let day = date.flatMap { same($0, today) || today.isEmpty ? nil : r.flow.dayWord($0, today: today) }
            words = CheckinFlow.lower(CheckinFlow.noLabel(t, kind: kind, day: day) ?? "Not today")
        case .answer:
            let entries = r.entries(t.uri)
            let mine = r.flow.occurrenceEntries(occurrence, tracker: t, entries: entries)
            var previous: (date: String, rows: [EntryRef])?
            if t.substrate == .dataset, let date { previous = CheckinFlow.lastSessionBefore(entries, date: date, exclude: mine.map(\.rkey)) }
            words = r.flow.answerReading(t, kind: kind, answer: AnswerInput(
                status: .answered, entries: mine, allEntries: entries, previous: previous,
                running: r.flow.clockOnCard(r.running, uri: t.uri, date: date), date: date, today: today)).strip
        }
        let keeps = l.kind == .answer && kind != .note && (CheckinFlow.takesNote(kind) || kind == .choice)
        return Strip(text: "\(name): \(words)", name: name, undoable: l.undoable,
                     noteItem: keeps ? sequence.first { same($0.uri, l.uri) }
                         ?? SequenceItem(uri: l.uri, tracker: t, status: .answered) : nil)
    }

    /// `s || undefined`.
    private static func text(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
}

/// `===` on two strings.
private func same(_ a: String, _ b: String) -> Bool { JSText.utf8Equal(a, b) }

// MARK: - The app's side

/// The store, this device and the router, as the check-in's screen gives them
/// to its engine. `perform` makes the effect's own call and returns what the
/// store said: `startOccurrence`'s `rkey` is the occurrence's (nil when it
/// couldn't start), `startClock`'s and `stopClock`'s the session logged, and
/// an action that returns nothing is `OkResult(ok: true)`.
@MainActor public protocol CheckinFlowEffects: AnyObject {
    var engine: CheckinFlowEngine { get set }
    func reading() -> CheckinFlowEngine.Reading
    func perform(_ effect: CheckinFlowEngine.Effect) -> OkResult?
}

public extension CheckinFlowEffects {
    /// Sends an action, and performs what it asks for until nothing is left.
    func send(_ action: CheckinFlowEngine.Action) {
        var effects = engine.send(action, reading())
        while !effects.isEmpty {
            let results = effects.map(perform)
            effects = engine.performed(results, reading())
        }
    }
}
