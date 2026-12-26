// What the check-in's screen draws around an input (docs/ios/port/
// 11-screens-home-checkin.md §4.2 to §4.4, §4.6; `src/screens/checkin/
// Checkin.jsx`): the card's words and which of its buttons it has, the iPad's
// queue and context, and the words where there is nothing to ask. The engine
// decides which card is up; `CheckinFlow` has the sentences.

import Foundation

public extension CheckinFlow {
    /// "Evening check-in", what the screen is called; "Check-in" for one that
    /// isn't here.
    static func screenName(_ c: CheckinDef?) -> String {
        c.map { "\(Analytics.truthyString($0.raw["name"]) ?? "Your") check-in" } ?? "Check-in"
    }
}

// MARK: - The card

/// One card, but for its input.
public struct CheckinFace: Sendable {
    /// What the card is drawn from.
    public struct Reading: Sendable {
        public var item: SequenceItem
        public var occurrence: OccurrenceRecord?
        /// All of the tracker's.
        public var entries: [EntryRef]
        public var date: String
        public var today: String
        public var running: RunningClock?
        /// The iPad's card, which has room for a note beside a no.
        public var desktop: Bool
        /// A note waits for this card's answer.
        public var hasPendingNote: Bool
        public var partsState: PartsState

        public init(item: SequenceItem, occurrence: OccurrenceRecord?, entries: [EntryRef], date: String, today: String,
                    running: RunningClock? = nil, desktop: Bool = false, hasPendingNote: Bool = false,
                    partsState: PartsState = PartsState()) {
            self.item = item
            self.occurrence = occurrence
            self.entries = entries
            self.date = date
            self.today = today
            self.running = running
            self.desktop = desktop
            self.hasPendingNote = hasPendingNote
            self.partsState = partsState
        }
    }

    public let kind: CardKind
    public let name: String
    /// What this occurrence wrote for it.
    public let answered: [EntryRef]
    /// It was answered, said no to, or logged elsewhere: changing it here.
    public let reviewing: Bool
    /// Its own clock is running (one begun this morning isn't last night's).
    public let clockRunning: Bool
    public let offProfile: Bool
    /// "This week: 14.1 of 20 km".
    public let meta: String?
    public let question: String
    public let hint: String?
    /// The line under a phone's card.
    public let footHint: String?
    /// The real no ("No run today"); nil where it isn't offered.
    public let noLabel: String?
    /// A note can go with it.
    public let takesNote: Bool
    /// The card itself offers the note. A phone's card with a no has no room
    /// for it, and its undo strip offers it instead.
    public let showsNote: Bool
    public let noteLabel: String
    public let laterLabel: String

    public init(_ flow: CheckinFlow, _ r: Reading) {
        let t = r.item.tracker, status = r.item.status, kind = CheckinFlow.cardKind(t)
        let answered = flow.occurrenceEntries(r.occurrence, tracker: t, entries: r.entries)
        let catchUp = r.date != r.today
        let day = catchUp ? flow.weekdayName(r.date) : nil
        let no = CheckinFlow.noLabel(t, kind: kind, day: catchUp ? flow.dayWord(r.date, today: r.today) : nil)
        self.kind = kind
        self.answered = answered
        name = CheckinFlow.nameOf(t)
        reviewing = status != .ask
        clockRunning = flow.clockOnCard(r.running, uri: t.uri, date: r.date)
        offProfile = !Units.isString(t.value["visibility"], "public")
        meta = flow.cardMeta(t, kind: kind, entries: r.entries, date: r.date, partsState: r.partsState)
        question = flow.question(t, kind: kind, day: catchUp ? flow.dayWord(r.date, today: r.today) : nil)
        hint = switch status {
        case .skipped: "You said \((no ?? "not today").lowercased())."
        case .logged: "Logged \(day.map { "on \($0)" } ?? "earlier today"). Change it here if you like."
        case .ask, .answered: CheckinFlow.hint(kind, desktop: r.desktop, dayLabel: day)
        }
        if r.desktop {
            footHint = nil
        } else {
            let rows = reviewing ? answered.count
                : kind == .workout ? CheckinFlow.lastSessionBefore(r.entries, date: r.date, exclude: answered.map(\.rkey))?.rows.count ?? 0 : 0
            footHint = CheckinFlow.footHint(kind, t, rows: rows)
        }
        // A day logged elsewhere has a value, and Stop is a running clock's answer.
        noLabel = status == .skipped || status == .logged || (kind == .time && clockRunning) ? nil : no
        takesNote = CheckinFlow.takesNote(kind) && status != .skipped
        showsNote = takesNote && (r.desktop || noLabel == nil)
        noteLabel = status == .ask && r.hasPendingNote ? "Edit the note" : "Add a note"
        laterLabel = reviewing ? "Next" : "Later"
    }
}

// MARK: - The note sheet

/// The words round "Add a note" (`src/screens/checkin/NoteSheet.jsx`).
public struct CheckinNoteWords: Sendable, Hashable {
    /// "A note on Mood".
    public let title: String
    /// Said while the card isn't answered: the note rides the answer.
    public let description: String?
    public let save: String
    public let isPublic: Bool
    public let privacy: String

    public init(_ item: SequenceItem) {
        let t = item.tracker, pending = item.status == .ask
        // A real no keeps no note (D-2: a skip is never an entry).
        let dropsOnNo = CheckinFlow.noLabel(t, kind: CheckinFlow.cardKind(t), day: nil) != nil
        let name = t.value["name"]?.stringValue.map(JSText.trim) ?? ""
        title = "A note on \(name.isEmpty ? "this answer" : name)"
        description = !pending ? nil : dropsOnNo ? "It’s saved with your answer. Saying no drops it." : "It’s saved with your answer."
        save = pending ? "Keep the note" : "Save the note"
        isPublic = Units.isString(t.value["visibility"], "public")
        privacy = isPublic ? "The note is public, like the answer." : "The note is off your profile, like the answer."
    }
}

// MARK: - The iPad's queue

public struct CheckinQueueRow: Sendable, Hashable, Identifiable {
    public enum State: String, Sendable { case done, now, todo }

    /// The tracker's URI.
    public var id: String
    public var name: String
    public var color: TrackerLabel
    public var state: State
    /// A done card's answer: "8 of 8", "Later".
    public var reading: String?
}

public extension CheckinFlow {
    func queueRow(_ item: SequenceItem, current: SequenceItem?, occurrence: OccurrenceRecord?, entries: [EntryRef], date: String,
                  today: String, running: RunningClock?) -> CheckinQueueRow {
        let t = item.tracker
        var row = CheckinQueueRow(id: item.uri, name: Self.nameOf(t), color: TrackerLabels.colorIdOf(t), state: .todo)
        if item.uri == current?.uri {
            row.state = .now
        } else if item.status != .ask {
            let kind = Self.cardKind(t), mine = occurrenceEntries(occurrence, tracker: t, entries: entries)
            row.state = .done
            row.reading = answerReading(t, kind: kind, answer: AnswerInput(
                status: item.status == .skipped ? .skipped : .answered, entries: mine, allEntries: entries,
                previous: kind == .workout ? Self.lastSessionBefore(entries, date: date, exclude: mine.map(\.rkey)) : nil,
                running: clockOnCard(running, uri: t.uri, date: date), date: date, today: today)).value
        }
        return row
    }
}

// MARK: - This tracker's week and last note

public enum CheckinPanelKind: Sendable, Hashable {
    /// A rating's week, between its first and last answer.
    case line(WeekSeries, low: Double, high: Double)
    case bars(WeekSeries)
    case words
}

/// A panel beside the iPad's card.
public struct CheckinContextPanel: Sendable, Hashable, Identifiable {
    public var id: String { title }
    /// "Mood, this week", "Your note yesterday".
    public var title: String
    public var kind: CheckinPanelKind
    /// The note, or a yes or no's days.
    public var text: String?
    /// "Average 3.3. Yesterday: Good."
    public var note: String?
}

public extension CheckinFlow {
    /// Empty when there is nothing to say yet.
    func contextPanels(_ t: TrackerRef, kind: CardKind, entries: [EntryRef], date: String, today: String) -> [CheckinContextPanel] {
        var out: [CheckinContextPanel] = []
        let title = "\(Self.nameOf(t)), this week"
        switch kind {
        case .rating:
            let week = weekSeries(t, entries, date: date, today: today)
            out.append(CheckinContextPanel(title: title, kind: ratingLine(t, week), note: ratingWeekNote(t, week)))
        case .amount, .count, .time:
            let week = weekSeries(t, entries, date: date, today: today)
            if week.values.contains(where: { $0 != nil }) { out.append(CheckinContextPanel(title: title, kind: .bars(week))) }
        case .yesno:
            let week = weekSeries(t, entries, date: date, today: today), days = week.todayIndex
            if days > 0 {
                let kept = week.values.prefix(days).count { ($0 ?? 0) > 0 }
                out.append(CheckinContextPanel(title: title, kind: .words, text: "Done \(kept) of \(days) \(days == 1 ? "day" : "days") so far."))
            }
        case .note, .choice, .workout, .game, .project: break
        }
        if kind != .workout, let note = Self.lastNoteBefore(entries, date: date) {
            out.append(CheckinContextPanel(title: noteTitle(note.date, date: date), kind: .words, text: note.text))
        }
        return out
    }

    /// A rating's week as its line is drawn, on the card and beside it.
    func ratingLine(_ t: TrackerRef, _ week: WeekSeries) -> CheckinPanelKind {
        let options = Self.ratingOptions(t)
        return .line(week, low: Double(options.first?.value ?? 1), high: Double(options.last?.value ?? 5))
    }

    /// One of the week's figures: "Good", "42m", "5.9 km".
    func weekFigure(_ t: TrackerRef, kind: CardKind, _ v: Double) -> String {
        switch kind {
        case .rating: return ratingWord(t, v)
        case .time: return "\(jsNumberString(v))m"
        default:
            if let figure = Figures.measuredFigure(FigureHolder(t), v, viewer: viewer) { return figure }
            let unit = Self.unitOf(t), figure = JSFormat.formatFixed(v, 6, trim: true, locale: locale)
            return unit.isEmpty ? figure : "\(figure) \(unit)"
        }
    }
}

// MARK: - Nothing to ask

/// The words where a check-in has no card up, and what can be done about it.
public struct CheckinNotAsking: Sendable, Hashable {
    /// While its card can't be drawn yet.
    public static func opening(_ name: String) -> String { "Opening \(GoalText.jsLowerCase(name))" }

    public enum Press: Sendable, Hashable {
        /// Read the account again (busy while it does), or open it afresh.
        case tryAgain
        case home
        case checkins
        case setup
        /// Open the check-in: the summary's, with nothing answered yet.
        case start
    }

    public struct Button: Sendable, Hashable {
        public var label: String
        public var press: Press
        public var isPrimary: Bool
    }

    public var title: String
    public var text: String
    /// Something went wrong.
    public var alert: Bool
    /// It is said when it appears: nothing else says it.
    public var isLive: Bool
    /// It says a load failed, so the app's own toast stands aside.
    public var saysLoadFailed: Bool
    public var buttons: [Button]

    private init(_ title: String, _ text: String, alert: Bool = false, saysLoadFailed: Bool = false, _ buttons: [Button]) {
        self.title = title
        self.text = text
        self.alert = alert
        isLive = saysLoadFailed
        self.saysLoadFailed = saysLoadFailed
        self.buttons = buttons
    }

    /// - Parameter reminds: this device will remind you when it asks next.
    /// - Returns: nil while it is loading, or a card is up.
    public init?(_ phase: CheckinFlowEngine.Phase, _ nothing: CheckinFlowEngine.Nothing?, online: Bool, reminds: Bool, now: Date,
                 flow: CheckinFlow) {
        func only(_ label: String, _ press: Press) -> [Button] { [Button(label: label, press: press, isPrimary: true)] }
        switch phase {
        case .loading, .ready: return nil
        case .lost:
            // The store's toast says it couldn't be saved, and is what is heard.
            self.init("This check-in couldn’t be saved", "Try again, or leave and come back to it later.", alert: true,
                      only("Try again", .tryAgain))
        case .unloaded:
            self.init(Self.unloadedTitle, Self.unloadedText(online: online), alert: true, saysLoadFailed: true, Self.again(online: online))
        case .unread:
            self.init(Self.unreadTitle, Self.unreadText(online: online), alert: true, saysLoadFailed: true, Self.again(online: online))
        case .missing:
            self.init(Self.missingTitle, Self.missingText, only("See your check-ins", .checkins))
        case .empty:
            self.init("Nothing to ask in this check-in",
                      "Its trackers are archived, auto-tracked or gone. Choose what it asks in its settings.",
                      only("Change what it asks", .setup))
        case .nothing:
            if nothing?.paused == true {
                self.init("This check-in is paused", "It won’t ask until you resume it.", only("Open its settings", .setup))
            } else {
                self.init("Nothing to ask right now", Self.asksNext(nothing, reminds: reminds, now: now, flow: flow), only("Home", .home))
            }
        }
    }

    static let unloadedTitle = "Your trackers didn’t load"
    static let unreadTitle = "Your check-ins haven’t loaded yet"
    static let missingTitle = "This check-in isn’t here"
    static let missingText = "It may have been deleted."

    static func unloadedText(online: Bool) -> String {
        online ? "Check the connection and try again." : "They load when you’re back online."
    }

    static func unreadText(online: Bool) -> String {
        online ? "This device couldn’t read them just now." : "You’re offline, so this device can’t read them yet."
    }

    /// Offline, Try again could only fail.
    static func again(online: Bool) -> [Button] {
        (online ? [Button(label: "Try again", press: .tryAgain, isPrimary: true)] : [])
            + [Button(label: "Home", press: .home, isPrimary: !online)]
    }

    private static func asksNext(_ nothing: CheckinFlowEngine.Nothing?, reminds: Bool, now: Date, flow: CheckinFlow) -> String {
        if nothing?.logged == true { return "Everything it asks is logged today." }
        guard let at = nothing?.next, let time = flow.model.hhmm(at) else { return "There’s nothing more to ask today." }
        let day = flow.model.dayKey(at), today = flow.model.dayKey(now)
        let when = day == today ? "" : day == flow.model.addDays(today, 1) ? " tomorrow" : " on \(flow.weekdayName(day))"
        return "It asks next at \(time)\(when).\(reminds ? " This device will remind you." : "")"
    }
}
