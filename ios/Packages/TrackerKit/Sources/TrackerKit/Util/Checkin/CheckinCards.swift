// What a check-in's inputs hold while their card is up (docs/ios/port/
// 11-screens-home-checkin.md §4.5; `src/screens/checkin/CardInput.jsx`): an
// amount, a length of time, a count, and the words of the cards with nothing
// to type (last session's rows, a project's step, a game). The workout's form
// is `WorkoutForm`; what an answer writes is the engine's.
//
// A card starts from its day once, when it is drawn, and then keeps what the
// person set: a load that lands under it doesn't take the figure away.

import Foundation

// MARK: - An amount

/// An amount card. A measured amount is in the reader's unit; what it starts
/// on and its picks carry the stored integer they came from, so a figure
/// logged as it was offered is written exactly.
public struct AmountCard: Sendable, Hashable {
    /// A 0 was asked to be logged. "No" on an amount is the real no (D-2), so
    /// it writes nothing and says this instead.
    public static let zeroWords = "Set an amount above 0 first, or say no below."

    public var value: Double { didSet { if value > 0 { saysZero = false } } }
    public private(set) var saysZero = false
    public private(set) var picks: [QuickPick] = []
    /// "" for none.
    public private(set) var unit = ""
    /// "Run, in km".
    public private(set) var label = ""
    public private(set) var step = 1.0
    /// The places the figure shows.
    public private(set) var decimals = 0
    public private(set) var lower = 0.0
    /// nil for no end.
    public private(set) var upper: Double?

    private var holder: FigureHolder
    private var viewer: UnitsViewer
    /// The figures on offer with their stored integers, in `viewer`'s system.
    private var seeds: [FigureSeed] = []

    public init(_ flow: CheckinFlow, _ t: TrackerRef, entries: [EntryRef], date: String) {
        holder = FigureHolder(t)
        viewer = flow.viewer
        value = flow.amountStart(t, entries, date: date)
        read(flow, t, entries, date)
    }

    /// What the store has now. When the reader's units changed under the card,
    /// the figure moves into the new ones through its stored integer.
    public mutating func update(_ flow: CheckinFlow, _ t: TrackerRef, entries: [EntryRef], date: String) {
        let was = (system: viewer.system, seeds: seeds)
        holder = FigureHolder(t)
        viewer = flow.viewer
        read(flow, t, entries, date)
        guard Figures.isMeasured(holder), was.system != viewer.system, value.isFinite,
              let stored = FigureHelpers.typedToStored(holder, value, seeds: was.seeds, FigureOpts(system: was.system), viewer: viewer),
              let shown = Figures.storedToDisplayNumber(holder, Double(stored), viewer: viewer) else { return }
        // The same figure in other units: what was said of it still stands.
        let said = saysZero
        value = jsNumber(string: FigureHelpers.inputText(holder, shown, viewer: viewer))
        saysZero = said
    }

    /// Log was pressed: the answer to give, or nil for a 0, which says why.
    public mutating func log() -> CheckinFlowEngine.Answer? {
        guard value > 0 else {
            saysZero = true
            return nil
        }
        return .number(value, stored: storedAsOffered)
    }

    /// The stored integer the figure was offered with, while it still reads as
    /// it did.
    private var storedAsOffered: Int? {
        guard Figures.isMeasured(holder) else { return nil }
        let typed = FigureHelpers.inputText(holder, value, viewer: viewer)
        let hit = seeds.first { JSText.utf8Equal(FigureHelpers.inputText(holder, $0.display, viewer: viewer), typed) }
        return hit?.stored?.intValue
    }

    private mutating func read(_ flow: CheckinFlow, _ t: TrackerRef, _ entries: [EntryRef], _ date: String) {
        let entry = t.value["entry"]?.objectValue, name = CheckinFlow.nameOf(t)
        func bound(_ key: String) -> Double? { entry?[key]?.doubleValue }
        picks = flow.amountPicks(t, entries, date: date)
        step = flow.step(t)
        if Figures.isMeasured(holder) {
            unit = Figures.figureUnit(holder, viewer: viewer)
            decimals = Figures.figureDecimals(holder, viewer: viewer)
            func shown(_ stored: Double) -> Double? { Figures.storedToDisplayNumber(holder, stored, viewer: viewer) }
            lower = bound("min").flatMap(shown) ?? 0
            upper = bound("max").flatMap(shown)
            let start = flow.amountSeed(t, entries, date: date).map { [FigureSeed(stored: .int($0.stored), display: .double($0.display))] }
            seeds = (start ?? []) + picks.compactMap { pick in
                pick.stored.map { FigureSeed(stored: .int($0), display: .double(pick.value)) }
            }
        } else {
            unit = CheckinFlow.unitOf(t)
            let scale = Readings.Places(t.value["scale"])
            decimals = Int(scale.digits)
            lower = bound("min").map { $0 / pow(10, scale.raw) } ?? 0
            upper = bound("max").map { $0 / pow(10, scale.raw) }
            seeds = []
        }
        label = unit.isEmpty ? name : "\(name), in \(unit)"
    }
}

// MARK: - A count

public extension CheckinFlow {
    /// What a count card starts on: the day's own count, else 0.
    static func countStart(_ t: TrackerRef, _ e: [EntryRef], date: String) -> Double { realValue(t, dayEntry(e, date: date)) ?? 0 }

    /// One tap of a count's plus.
    static func countStep(_ t: TrackerRef) -> Double {
        let step = jsNumber(t.value["entry"]?.objectValue?["step"])
        return step > 0 ? step : 1
    }

    /// "of 8", beside the count; nil with no goal for the day.
    func countTarget(_ t: TrackerRef) -> String? {
        Self.dailyTarget(t).map { "of \(Readings.fmtShort($0, scale: Readings.Places(t.value["scale"]).raw, locale: locale, viewer: viewer))" }
    }

    /// "Water, glasses today".
    static func countLabel(_ t: TrackerRef) -> String {
        let unit = unitOf(t)
        return unit.isEmpty ? "\(nameOf(t)) today" : "\(nameOf(t)), \(unit) today"
    }

    /// "A line for garden log", in an empty note.
    static func notePrompt(_ t: TrackerRef) -> String {
        "A line for \(GoalText.jsLowerCase(Analytics.truthyString(t.value["name"]) ?? "today"))"
    }
}

// MARK: - A length of time

/// A time tracker's card: its clock, or a length typed in minutes.
public struct TimeCard: Sendable, Hashable {
    public enum Mode: Sendable, Hashable {
        /// What this check-in logged, kept or changed.
        case logged
        case amount
        case clock
    }

    /// What the card draws.
    public enum Face: Sendable, Hashable {
        /// This card's clock, running. "Since 19:40".
        case running(line: String, category: String?)
        case logged([RepeatCard.Row])
        /// `back` is nil on another day's card, where there is no clock.
        case amount(logLabel: String, back: Mode?)
        /// "42m today", "Nothing yet today".
        case clock(line: String)
    }

    /// Another tracker's clock, which starting this one would stop.
    public struct OtherClock: Sendable, Hashable {
        public var name: String
        public var seconds: Int

        public init(name: String, seconds: Int) {
            self.name = name
            self.seconds = seconds
        }
    }

    public static let minuteRange = 0.0 ... 1440
    public static let minuteStep = 5.0
    public static let minutePicks = [15.0, 30, 60].map { QuickPick(value: $0, label: DurationText.formatDurationPadded($0 * 60)) }

    /// "Reading, in minutes".
    public static func amountLabel(_ t: TrackerRef) -> String { "\(CheckinFlow.nameOf(t)), in minutes" }
    /// The way back from typing a length.
    public static func backLabel(_ to: Mode) -> String { to == .logged ? "Cancel" : "Use the clock instead" }

    public private(set) var mode: Mode
    public var minutes: Double
    public var category: String?

    /// - Parameter answered: the sessions this occurrence wrote.
    public init(_ flow: CheckinFlow, _ t: TrackerRef, answered: [EntryRef], date: String, today: String, reviewing: Bool,
                running: RunningClock?) {
        let mine = flow.clockOnCard(running, uri: t.uri, date: date), logged = reviewing && !answered.isEmpty
        let seconds = Self.seconds(answered)
        category = (mine ? running?.category : nil).flatMap(Self.filled)
            ?? Analytics.truthyString(answered.first?.value["choice"]) ?? CheckinFlow.categories(t).first
        mode = logged ? .logged : date != today ? .amount : .clock
        minutes = seconds > 0 ? jsRound(seconds / 60) : 30
    }

    /// The clock running now: its category is this card's.
    public mutating func follow(_ flow: CheckinFlow, _ t: TrackerRef, date: String, running: RunningClock?) {
        guard flow.clockOnCard(running, uri: t.uri, date: date), let own = running?.category.flatMap(Self.filled) else { return }
        category = own
    }

    public mutating func show(_ mode: Mode) { self.mode = mode }

    /// A length to log; nil for none.
    public var answer: CheckinFlowEngine.Answer? { minutes > 0 ? .time(seconds: minutes * 60, category: category) : nil }

    public func face(_ flow: CheckinFlow, _ t: TrackerRef, entries: [EntryRef], answered: [EntryRef], date: String, today: String,
                     reviewing: Bool, running: RunningClock?, other: OtherClock?) -> Face {
        if let running, flow.clockOnCard(running, uri: t.uri, date: date) {
            let began = flow.model.hhmm(JSDate.parseMs(running.startedAt, cal: flow.model.cal).map { Date(timeIntervalSince1970: $0 / 1000) })
            return .running(line: JSText.trim("Since \(began ?? "")"), category: running.category.flatMap(Self.filled) ?? category)
        }
        let logged = reviewing && !answered.isEmpty
        switch mode {
        case .logged:
            return .logged(answered.enumerated().map { i, e in
                let name = CheckinFlow.trimmed(e.value["choice"])
                return RepeatCard.Row(id: e.rkey.isEmpty ? "s\(i)" : e.rkey, name: name.isEmpty ? "Session" : name,
                                      detail: DurationText.formatDurationPadded(Self.seconds([e])))
            })
        case .amount:
            let verb = logged ? "Save" : "Log"
            return .amount(logLabel: minutes > 0 ? "\(verb) \(DurationText.formatDurationPadded(minutes * 60))" : verb,
                           back: logged ? .logged : date != today ? nil : .clock)
        case .clock:
            if let other { return .clock(line: "Starting it stops \(other.name) at \(DurationText.formatDurationPadded(Double(other.seconds))).") }
            let day = flow.dayWord(date, today: today), word = day.isEmpty ? "today" : day
            let total = Self.seconds(entries.filter { Units.isString($0.value["date"], date) })
            return .clock(line: total == 0 ? "Nothing yet \(word)" : "\(DurationText.formatDurationPadded(total)) \(word)")
        }
    }

    private static func seconds(_ e: [EntryRef]) -> Double { e.reduce(0) { $0 + Analytics.numberOr0($1.value["value"]) } }

    private static func filled(_ s: String) -> String? { s.isEmpty ? nil : s }
}

// MARK: - Rows to repeat or keep

/// A session read back on its card: last time's, to log again, or this
/// check-in's own, to keep.
public struct RepeatCard: Sendable, Hashable {
    public struct Row: Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var detail: String

        public init(id: String, name: String, detail: String) {
            self.id = id
            self.name = name
            self.detail = detail
        }
    }

    /// "Same as Thursday?", "What you logged".
    public var title: String
    public var rows: [Row]
    /// They are this check-in's own: the primary keeps them and moves on.
    public var keeps: Bool
    /// The rows as stored, what the form starts from and Same again writes.
    public var entries: [EntryRef]

    public static let ownTitle = "What you logged"
    public static func primary(keeps: Bool) -> String { keeps ? "Keep it" : "Log the same again" }
    public static func change(keeps: Bool) -> String { keeps ? "Change it" : "Change it first" }

    public var primary: String { Self.primary(keeps: keeps) }
    public var change: String { Self.change(keeps: keeps) }

    /// Same again: each row's fields as they are stored.
    public var answer: CheckinFlowEngine.Answer {
        .rows(entries.map { ($0.value["fields"]?.arrayValue ?? []).compactMap(\.objectValue) })
    }
}

public extension CheckinFlow {
    /// A form card's rows: its own once answered, else the last session's; nil
    /// with neither, where the form opens by itself.
    func repeatCard(_ t: TrackerRef, entries: [EntryRef], answered: [EntryRef], date: String, today: String,
                    reviewing: Bool) -> RepeatCard? {
        let keeps = reviewing && !answered.isEmpty
        let last = keeps ? (date, answered) : Self.lastSessionBefore(entries, date: date, exclude: answered.map(\.rkey))
        guard let (day, rows) = last else { return nil }
        return RepeatCard(title: keeps ? RepeatCard.ownTitle : sameAsTitle(day, today: today.isEmpty ? date : today),
                          rows: sessionRows(t, rows).map { RepeatCard.Row(id: $0.id, name: $0.name, detail: $0.detail) },
                          keeps: keeps, entries: rows)
    }
}

// MARK: - A line and one button

/// A card with nothing to type: a project's next step, a game.
public struct LineCard: Sendable, Hashable {
    public enum Press: Sendable, Hashable {
        /// Leave the answer as it is and go on.
        case keep
        /// The tracker's page.
        case open
        case step(id: String)
    }

    public var text: String
    public var button: String
    public var press: Press

    public init(text: String, button: String, press: Press) {
        self.text = text
        self.button = button
        self.press = press
    }
}

public extension CheckinFlow {
    /// A project's: its first step nobody ticked that no tracker ticks for you.
    static func projectCard(_ t: TrackerRef, steps: [MilestoneStatus], reviewing: Bool) -> LineCard {
        if reviewing { return LineCard(text: "A step is ticked off. Change steps on its page.", button: "Keep it", press: .keep) }
        let open = steps.filter { !$0.done && !$0.linked }
        guard let next = open.stableSorted(by: { order($0) < order($1) }).first else {
            return LineCard(text: "No step to tick off here. Its page has every step.", button: "Open \(nameOf(t))", press: .open)
        }
        let title = next.milestone.title ?? ""
        return LineCard(text: "Next step: \(title)", button: "Mark \(title) done", press: .step(id: next.milestone.id ?? ""))
    }

    /// A game's: its scores are kept on its page, and a match logged there
    /// answers the card (D-19).
    func gameCard(_ t: TrackerRef, date: String, today: String, reviewing: Bool) -> LineCard {
        let day = dayWord(date, today: today), word = day.isEmpty ? "today" : day
        if reviewing {
            let when = word == "today" || word == "yesterday" ? word : "on \(word)"
            return LineCard(text: "Played \(when). Scores are on its page.", button: "Keep it", press: .keep)
        }
        return LineCard(text: "Scores are kept on its page. A game you log there \(word == "today" ? "today" : "for \(word)") counts here.",
                        button: "Open \(Self.nameOf(t))", press: .open)
    }

    private static func order(_ s: MilestoneStatus) -> Double {
        let raw = s.milestone.raw["order"]
        return Units.isNullish(raw) ? 0 : jsNumber(raw)
    }
}
