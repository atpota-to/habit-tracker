// A check-in's summary (docs/ios/port/11-screens-home-checkin.md §5;
// `src/screens/checkin/CheckinDone.jsx`): every answer read back in the
// check-in's order, the streak, a challenge an answer counted in, who can see
// it, and the post it can be shared as. `CheckinFlow` has the sentences; this
// puts one evening's together.
//
// THE POST holds only what is already public (docs/OG.md): the answers of
// public trackers, a form's from its public columns alone, a route only when
// exactly one row has a public one, and the streak only while the account
// shows it (D-10). The rows on screen are the owner's and read whole.

import Foundation

public struct CheckinSummary: Sendable {
    /// What it is drawn from.
    public struct Reading: Sendable {
        public var checkin: CheckinDef
        public var occurrence: OccurrenceRecord
        public var records: [OccurrenceRecord]
        public var trackers: [TrackerRef]
        public var entriesByTracker: [String: [EntryRef]]
        /// This device's Later list for the occurrence.
        public var later: [String]
        /// How this device's streak is read: its settings and the pauses.
        public var streak: CheckinOptions
        public var running: RunningClock?
        public var now: Date
        public var partsState: PartsState
        public var desktop: Bool

        public init(checkin: CheckinDef, occurrence: OccurrenceRecord, records: [OccurrenceRecord], trackers: [TrackerRef],
                    entriesByTracker: [String: [EntryRef]], later: [String] = [], streak: CheckinOptions = CheckinOptions(),
                    running: RunningClock? = nil, now: Date, partsState: PartsState = PartsState(), desktop: Bool = false) {
            self.checkin = checkin
            self.occurrence = occurrence
            self.records = records
            self.trackers = trackers
            self.entriesByTracker = entriesByTracker
            self.later = later
            self.streak = streak
            self.running = running
            self.now = now
            self.partsState = partsState
            self.desktop = desktop
        }
    }

    public struct Row: Sendable, Hashable, Identifiable {
        public enum Kind: String, Sendable { case answered, skipped, later, open }

        public struct Route: Sendable, Hashable {
            public var polyline: String
            /// "Route of the run today".
            public var label: String
        }

        /// The tracker's URI.
        public var id: String { item.uri }
        public var item: SequenceItem
        public var card: CardKind
        public var name: String
        public var kind: Kind
        /// "5.9 km", "No run today", "Later, open till noon".
        public var value: String
        /// Dim, after it: "20.0 of 20 this week".
        public var extra: String?
        /// An answer nobody else's profile view of you shows.
        public var offProfile: Bool
        /// The newest route among its rows, a private one too: it is yours.
        public var route: Route?
    }

    public let name: String
    /// "Sunday 18 October".
    public let dateLine: String
    /// "That’s today."
    public let title: String
    /// "Five answered, one for later. Tap any to change it."
    public let line: String
    public let rows: [Row]
    public let streak: StreakWordsResult?
    public let privacy: PrivacySentence?

    private let flow: CheckinFlow
    private let reading: Reading
    private let date: String
    private let today: String

    /// nil for an occurrence record that names no day.
    public init?(_ flow: CheckinFlow, _ r: Reading) {
        guard let date = flow.model.readOccurrence(r.occurrence)?.date else { return nil }
        let today = flow.model.dayKey(r.now)
        (self.flow, reading, self.date, self.today) = (flow, r, date, today)
        name = CheckinFlow.screenName(r.checkin)
        dateLine = flow.longDate(date)
        title = date == today ? "That’s today." : "That’s \(flow.weekdayName(date))."
        let items = flow.sequenceFor(r.checkin, occurrence: r.occurrence, trackers: r.trackers, entriesByTracker: r.entriesByTracker,
                                     later: r.later, day: date, checkinOrder: true)
        let rows = items.map { Self.row($0, flow, r, date, today) }
        func count(_ kind: Row.Kind) -> Int { rows.count { $0.kind == kind } }
        self.rows = rows
        line = CheckinFlow.summaryLine(answered: count(.answered), skipped: count(.skipped), later: count(.later), open: count(.open),
                                       desktop: r.desktop)
        streak = CheckinFlow.streakWords(r.checkin, flow.model.streak(r.checkin, records: r.records, now: r.now, opts: r.streak))
        privacy = CheckinFlow.privacySentence(rows.filter { $0.kind == .answered }.map(\.item.tracker))
    }

    /// Something is still to ask: Carry on takes Share's place.
    public var hasOpen: Bool { rows.contains { $0.kind == .open } }

    /// The occurrence it sums up.
    public var rkey: String? { reading.occurrence.rkey }

    /// The last answer, while the summary can still take it back: on the
    /// occurrence it was `given` for, and not once its tracker has gone.
    public func undo(_ last: CarriedUndo?, given: String?) -> CarriedUndo? {
        guard let last, !last.text.isEmpty, isGiven(given), rows.contains(where: { $0.id == last.plan.uri }) else { return nil }
        return last
    }

    /// The occurrence it was opened for is the one it shows.
    public func isGiven(_ given: String?) -> Bool { given.map { JSText.utf8Equal($0, rkey ?? "") } ?? false }

    /// The trackers it answered, whose challenge the summary may name.
    public var answered: Set<String> { Set(rows.lazy.filter { $0.kind == .answered }.map(\.id)) }

    /// Its answers, as levels count what they earned (D-44).
    public var answers: Leveling.CheckinAnswers {
        let mine = rows.filter { $0.kind == .answered }.map(\.item.tracker), o = reading.occurrence
        let entries = mine.flatMap { flow.occurrenceEntries(o, tracker: $0, entries: reading.entriesByTracker[$0.uri] ?? []) }
        return Leveling.CheckinAnswers(uris: answered, rkeys: Set(entries.map(\.rkey)), since: o.value["startedAt"]?.stringValue,
                                       until: o.value["finishedAt"]?.stringValue)
    }

    // MARK: - Its rows

    private static func row(_ item: SequenceItem, _ flow: CheckinFlow, _ r: Reading, _ date: String, _ today: String) -> Row {
        let t = item.tracker, kind = CheckinFlow.cardKind(t)
        func row(_ state: Row.Kind, _ value: String, _ extra: String? = nil, _ route: Row.Route? = nil) -> Row {
            Row(item: item, card: kind, name: CheckinFlow.nameOf(t), kind: state, value: value, extra: extra,
                offProfile: state == .answered && !Units.isString(t.value["visibility"], "public"), route: route)
        }
        if item.status == .ask {
            return item.later ? row(.later, CheckinFlow.laterWords(r.checkin)) : row(.open, "Not asked yet")
        }
        let entries = r.entriesByTracker[t.uri] ?? [], mine = flow.occurrenceEntries(r.occurrence, tracker: t, entries: entries)
        let reading = flow.answerReading(t, kind: kind, answer: AnswerInput(
            status: item.status == .skipped ? .skipped : .answered, entries: mine, allEntries: entries,
            previous: kind == .workout ? CheckinFlow.lastSessionBefore(entries, date: date, exclude: mine.map(\.rkey)) : nil,
            running: flow.clockOnCard(r.running, uri: t.uri, date: date), date: date, today: today, pace: true, now: r.now,
            partsState: r.partsState))
        let polyline = Workout.isWorkout(t) ? mine.lazy.reversed().compactMap { FieldPrivacy.routeOf($0)?.polyline }.first : nil
        let route = polyline.map {
            Row.Route(polyline: $0, label: Workout.routeLabel(Workout.sportEntry(of: t), day: flow.dayWord(date, today: today)))
        }
        return row(item.status == .skipped ? .skipped : .answered, reading.value, reading.extra, route)
    }

    // MARK: - The post

    /// The summary as a post for the composer; nil when nothing was answered.
    ///
    /// - Parameter showsStreak: the account shows its streak on its profile.
    public func share(showsStreak: Bool, session: ShareSession?, links: AppLinks) -> SharePayload? {
        let viewer = flow.viewer.forOthers
        let flow = CheckinFlow(model: flow.model, words: flow.words, locale: viewer.locale, viewer: viewer)
        let answers = rows.filter { $0.kind == .answered }.map { row -> SummaryAnswer in
            let t = row.item.tracker, entries = reading.entriesByTracker[t.uri] ?? []
            let mine = flow.occurrenceEntries(reading.occurrence, tracker: t, entries: entries)
            guard t.substrate == .dataset else {
                // Without the pace, and a skip never gets here.
                let said = flow.answerReading(t, kind: row.card, answer: AnswerInput(
                    entries: mine, allEntries: entries, running: flow.clockOnCard(reading.running, uri: t.uri, date: date), date: date,
                    today: today))
                return SummaryAnswer(tracker: t, text: said.value, entries: mine)
            }
            // "Same as Thursday" says nothing on Bluesky, so a form says what its rows are.
            let routes = mine.compactMap { FieldPrivacy.broadcastRoute(t, $0)?.polyline }
            return SummaryAnswer(tracker: t, text: ShareText.datasetShareLine(t, rows: mine, locale: flow.locale, viewer: flow.viewer), entries: mine,
                                 route: routes.count == 1 ? routes[0] : nil)
        }
        return ShareText.checkinSummaryPayload(name: name, dateLabel: date == today ? "" : dateLine, answers: answers,
                                               streak: showsStreak ? streak?.value ?? "" : "", session: session, links: links)
    }

    // MARK: - A challenge

    /// The challenge an answer counted in, on one row.
    public struct Race: Sendable, Hashable {
        /// "Now 2nd in Autumn kilometres".
        public var title: String
        /// "53.5 km in October", or why it stopped counting.
        public var subtitle: String?
    }

    /// - Parameters:
    ///   - status: your own standing (`store.challengeSelfProgress`).
    ///   - ranked: its board; no rank is said until someone else is on it.
    public static func race(_ challenge: ChallengeRef, status: GoalStatus?, trackerName: String?, ranked: [RankedRow],
                            flow: CheckinFlow) -> Race {
        let v = challenge.challenge
        let title = CheckinFlow.raceTitle(Analytics.truthyString(challenge.value["name"]),
                                          rank: CheckinFlow.raceRank(ranked.map { ($0.rank, $0.you) }))
        if status?.stopped != nil {
            let why = Challenge.stoppedWords(status, trackerName: trackerName)
            return Race(title: title, subtitle: why.isEmpty ? nil : why)
        }
        guard let status else { return Race(title: title, subtitle: nil) }
        let said = ChallengeReadings.readingText(status, format: ChallengeReadings.readingFormat(v, status: status, locale: flow.locale,
                                                                                                  viewer: flow.viewer))
        let when = flow.challengePeriodWords(start: challenge.value["startDate"]?.stringValue, end: challenge.value["endDate"]?.stringValue)
        return Race(title: title, subtitle: said.isEmpty ? nil : "\(said) \(when)")
    }
}

// MARK: - Before there is one

/// Why the summary has nothing to sum up yet.
public enum CheckinSummaryState: Sendable, Hashable {
    /// The account, or the record that would name this check-in, is on its way.
    case loading
    /// A load failed, there is no such check-in, or nothing was checked in.
    case words(CheckinSummaryWords)
    case ready

    /// - Parameters:
    ///   - found: this check-in is in the record; `occurred`, it has an
    ///     occurrence to sum up.
    ///   - settled: a load came back this session.
    public init(status: LoadStatus, found: Bool, occurred: Bool, known: Bool, settled: Bool, online: Bool, name: String) {
        if status == .error {
            self = .words(CheckinSummaryWords(title: CheckinNotAsking.unloadedTitle, text: CheckinNotAsking.unloadedText(online: online),
                                              saysLoadFailed: true, buttons: CheckinNotAsking.again(online: online)))
        } else if status != .ready {
            self = .loading
        } else if !found, !known {
            self = settled || !online
                ? .words(CheckinSummaryWords(title: CheckinNotAsking.unreadTitle, text: CheckinNotAsking.unreadText(online: online),
                                             saysLoadFailed: true, buttons: CheckinNotAsking.again(online: online)))
                : .loading
        } else if !found {
            self = .words(CheckinSummaryWords(title: CheckinNotAsking.missingTitle, text: CheckinNotAsking.missingText, buttons: [
                CheckinNotAsking.Button(label: "See your check-ins", press: .checkins, isPrimary: true),
            ]))
        } else if !occurred {
            self = .words(CheckinSummaryWords(title: "Nothing checked in yet today", text: "When you answer it, every answer shows here.",
                                              buttons: [CheckinNotAsking.Button(label: "Start \(GoalText.jsLowerCase(name))", press: .start,
                                                                                isPrimary: true)]))
        } else {
            self = .ready
        }
    }
}

public struct CheckinSummaryWords: Sendable, Hashable {
    public var title: String
    public var text: String
    /// It says a load failed: the app's own toast stands aside, and it is read
    /// out when it appears.
    public var saysLoadFailed = false
    public var buttons: [CheckinNotAsking.Button]
}
