// Trackers suggested from the other apps an account already uses
// (docs/ios/port/05-utils-trackers.md §2.28a; web D-45;
// `src/utils/appSuggestions.js`): the songs teal.fm or Rocksky scrobbled, the
// books finished in Bookhive, what Popfeed logged, the links saved in Semble,
// the articles published with standard.site. First run and New tracker's From
// another app offer them.
//
// A collection being in the repo proves little: an app is tried once, and an
// import writes years of old records in a day. So a suggestion goes by the
// dates inside the newest records (a play's `playedTime`, a book's
// `finishedAt`), and one with nothing recent isn't offered.
//
// One is a first-run idea (`FirstRunIdea.suggestion`). Its preset's connection
// is what From another app would store for the same source, so the tracker is
// no special kind; Books and Films are the library trackers (D-31).

import Foundation

/// What an idea suggested from another app's records says beside its name.
public struct AppSuggestion: Sendable, Hashable {
    public enum Key: String, Sendable, Hashable, CaseIterable {
        case music, books, films, episodes, links, articles
    }

    /// How far back its tracker starts.
    public enum Past: Sendable, Hashable {
        /// Everything already there, as New tracker's "Count the books you’ve
        /// already finished".
        case all
        /// Each past day is a record written to the account, so a stream
        /// starts with a few.
        case days(Int)
    }

    public let key: Key
    /// "teal.fm".
    public let app: String
    /// The one of its collections in use now.
    public let collection: String
    /// Books or Films, whose tracker is that kind.
    public let library: LibraryID?
    public let past: Past
    /// How many in the last `window` days; `more` when the read stopped before
    /// leaving them, so there were others.
    public let count: Int
    public let more: Bool
    public let window: Int
    /// "214 in the last 7 days · teal.fm", "9 finished in the last year · Bookhive".
    public let description: String
}

/// How far back a tracker made from a suggestion is counted.
public enum SeedPast: Sendable, Hashable {
    case all
    /// From this local day on.
    case from(String)
}

/// The newest records of one collection: their values, newest written first;
/// `capped` when there were more.
public struct OtherAppRead: Sendable, Hashable {
    public var records: [JSONValue]
    public var capped: Bool

    public init(records: [JSONValue], capped: Bool) {
        self.records = records
        self.capped = capped
    }
}

public enum AppSuggestions {
    /// `SUGGESTIONS_SHOWN`: rows before "Show n more".
    public static let shownAtFirst = 3
    /// `PAST_DAYS`.
    public static let pastDays = 30

    // MARK: The catalogue

    struct Source: Sendable {
        let collection: String
        let app: String
        /// The field its day comes from.
        let dateField: String
        /// The conditions a record must meet, as a connection stores them.
        var filters: [JSONValue] = []
        /// Pages of a hundred to read.
        let pages: Int
    }

    struct Entry: Sendable {
        let key: AppSuggestion.Key
        let label: String
        let icon: String
        let unit: String
        let color: String
        var verb = ""
        /// Days, shortest first: the figure reads over the first holding
        /// anything, and with nothing in the last it isn't offered.
        let windows: [Int]
        let past: AppSuggestion.Past
        /// In order of preference.
        let sources: [Source]
        var library: LibraryID?
    }

    /// `APP_SUGGESTIONS`, in the order rows show.
    ///
    /// teal.fm keeps plays in two collections, and Rocksky writes its own
    /// scrobble, usually with a teal.fm play beside it. They are one
    /// suggestion: two trackers counting the same listening would be noise.
    static let catalogue: [Entry] = {
        func library(_ id: LibraryID, _ key: AppSuggestion.Key, icon: String, color: String, verb: String, pages: Int) -> Entry {
            let info = Library.info(id)
            return Entry(key: key, label: info.name, icon: icon, unit: info.many, color: color, verb: verb, windows: [365], past: .all,
                         sources: [Source(collection: info.collection, app: info.app,
                                          dateField: info.connection["dateField"]?.stringValue ?? "createdAt",
                                          filters: info.connection["filters"]?.arrayValue ?? [], pages: pages)],
                         library: id)
        }
        return [
            Entry(key: .music, label: "Songs played", icon: "\u{1F3B5}", unit: "plays", color: "plum", windows: [7, 30],
                  past: .days(pastDays), sources: [
                      Source(collection: "fm.teal.feed.play", app: "teal.fm", dateField: "playedTime", pages: 3),
                      Source(collection: "fm.teal.alpha.feed.play", app: "teal.fm", dateField: "playedTime", pages: 3),
                      Source(collection: "app.rocksky.scrobble", app: "Rocksky", dateField: "createdAt", pages: 3),
                  ]),
            library(.books, .books, icon: "\u{1F4DA}", color: "kraft", verb: "finished", pages: 3),
            library(.films, .films, icon: "\u{1F3AC}", color: "slate", verb: "watched", pages: 2),
            Entry(key: .episodes, label: "Episodes watched", icon: "\u{1F4FA}", unit: "episodes", color: "brick", windows: [30, 90],
                  past: .days(pastDays), sources: [
                      Source(collection: Library.info(.films).collection, app: "Popfeed", dateField: "experiencedOn",
                             filters: [["path": "creativeWorkType", "op": "eq", "equals": "tv_episode"]], pages: 2),
                  ]),
            // A Semble card is a link or a note on one; only the links count.
            Entry(key: .links, label: "Links saved", icon: "\u{1F516}", unit: "links", color: "moss", windows: [30, 90],
                  past: .days(pastDays), sources: [
                      Source(collection: "network.cosmik.card", app: "Semble", dateField: "createdAt",
                             filters: [["path": "type", "op": "eq", "equals": "URL"]], pages: 1),
                  ]),
            Entry(key: .articles, label: "Articles published", icon: "\u{270D}\u{FE0F}", unit: "articles", color: "mustard",
                  windows: [90, 365], past: .days(pastDays), sources: [
                      Source(collection: "site.standard.document", app: "standard.site", dateField: "publishedAt", pages: 1),
                  ]),
        ]
    }()

    // MARK: What to read

    /// A collection to read, and how many pages of it.
    public struct Read: Sendable, Hashable {
        public let collection: String
        public let pages: Int
    }

    /// `suggestionReads(collections)`: of the repo's own collections, the ones
    /// the catalogue reads, each once and as deep as its deepest source. None
    /// for an account with only Bluesky, which so costs one request.
    public static func reads(_ collections: [String]) -> [Read] {
        let have = Set(collections.map { CodeUnits(JSText.trim($0)) })
        var out: [Read] = []
        for source in catalogue.flatMap(\.sources) where have.contains(CodeUnits(source.collection)) {
            if let at = out.firstIndex(where: { $0.collection == source.collection }) {
                out[at] = Read(collection: source.collection, pages: max(out[at].pages, source.pages))
            } else {
                out.append(Read(collection: source.collection, pages: source.pages))
            }
        }
        return out
    }

    // MARK: What they suggest

    private struct Reading {
        let count: Int
        let more: Bool
        let window: Int
        /// Which of the entry's windows it is.
        let index: Int
    }

    /// `readingOf(src, read, windows, today)`: one source over the first
    /// window holding a record that meets its conditions; nil with none in any.
    private static func reading(_ source: Source, _ read: OtherAppRead?, _ windows: [Int], today: String, cal: JSCalendar) -> Reading? {
        guard let read else { return nil }
        let filters = source.filters.isEmpty ? nil : JSONValue.array(source.filters)
        let days = read.records.compactMap { record -> String? in
            guard record.objectValue != nil, Connections.matchesFilters(record, filters),
                  let day = Connections.recordLocalDate(record, dateField: source.dateField, cal: cal),
                  !day.isEmpty, !Analytics.precedes(today, day) else { return nil }
            return day
        }
        guard !days.isEmpty else { return nil }
        // Newest written first, so the last one read is where the read stopped:
        // if even it is inside the window, older ones in it went unread.
        let tail = Connections.recordLocalDate(read.records.last, dateField: source.dateField, cal: cal)
        for (index, window) in windows.enumerated() {
            guard let start = GoalPace.addDays(today, 1 - window, cal: cal) else { continue }
            let count = days.count { !Analytics.precedes($0, start) }
            guard count > 0 else { continue }
            return Reading(count: count, more: read.capped && tail.map { !Analytics.precedes($0, start) } != false,
                           window: window, index: index)
        }
        return nil
    }

    private static func connection(_ entry: Entry, _ source: Source) -> JSONObject {
        if let library = entry.library { return Library.info(library).connection }
        var out: JSONObject = ["collection": .string(source.collection), "metric": "count", "dateField": .string(source.dateField)]
        if !source.filters.isEmpty { out["filters"] = .array(source.filters) }
        return out
    }

    private static func windowWords(_ days: Int) -> String {
        days == 365 ? "in the last year" : "in the last \(days) days"
    }

    /// `suggestionsFrom(reads, { now })`: an account's suggestions, in the
    /// catalogue's order. A collection that wasn't read, or couldn't be, isn't
    /// in `reads` and suggests nothing: nothing here says an app is unused. Of
    /// several sources, the one with something in the shortest window, the
    /// first listed on a tie.
    public static func suggestions(_ reads: [String: OtherAppRead], now: Date, cal: JSCalendar, locale: Locale) -> [FirstRunIdea] {
        let today = cal.dayKey(now)
        return catalogue.compactMap { entry in
            var best: (source: Source, reading: Reading)?
            for source in entry.sources {
                guard let found = reading(source, reads[source.collection], entry.windows, today: today, cal: cal),
                      found.index < best?.reading.index ?? .max else { continue }
                best = (source, found)
            }
            guard let (source, found) = best, let preset = OnboardingPreset(raw: [
                "substrate": "number", "inputMethod": "value", "name": .string(entry.label), "icon": .string(entry.icon),
                "unit": .string(entry.unit), "color": .string(entry.color), "connection": .object(connection(entry, source)),
            ]) else { return nil }
            let figure = JSFormat.formatNum(Double(found.count), locale: locale) + (found.more ? "+" : "")
            let what = entry.verb.isEmpty ? figure : "\(figure) \(entry.verb)"
            let suggestion = AppSuggestion(
                key: entry.key, app: source.app, collection: source.collection, library: entry.library, past: entry.past,
                count: found.count, more: found.more, window: found.window,
                description: "\(what) \(windowWords(found.window)) · \(source.app)")
            return FirstRunIdea(id: "app:\(entry.key.rawValue)", label: entry.label, note: "counts itself", preset: preset,
                                slot: .evening, asked: false, suggestion: suggestion)
        }
    }

    // MARK: What is counted already

    private static func conditions(_ filters: [JSONValue]) -> [String] {
        filters.map { raw in
            let f = raw.objectValue ?? [:], op = Connections.text(f["op"])
            return [Connections.text(f["path"]), op.isEmpty ? "eq" : op, Connections.present(f["equals"]).map(jsString) ?? ""]
                .joined(separator: "\u{0}")
        }.sorted { Analytics.precedes($0, $1) }
    }

    /// `trackedSuggestion(idea, trackers)`: the live tracker that counts what
    /// it would: any collection of its kind, as a count, under the same
    /// conditions (a Films tracker doesn't stand for Episodes watched, in the
    /// same diary). nil for none, and for an ordinary idea.
    public static func tracked(_ idea: FirstRunIdea?, _ trackers: [TrackerRef]) -> TrackerRef? {
        guard let key = idea?.suggestion?.key, let family = catalogue.first(where: { $0.key == key })?.sources else { return nil }
        return trackers.first { tracker in
            guard !jsTruthy(tracker.value["archivedAt"]), let held = tracker.value["connection"]?.objectValue,
                  jsTruthy(held["collection"]), Connections.metricText(held) == "count" else { return false }
            let mine = conditions(held["filters"]?.arrayValue ?? [])
            return family.contains { JSText.utf8Equal($0.collection, jsString(held["collection"])) && conditions($0.filters) == mine }
        }
    }

    // MARK: The section

    /// `SUGGESTIONS_TITLE`.
    public static let title = "From your other apps"
    /// `SUGGESTIONS_NOTE`: what the rows are, and that nothing new is read.
    public static let note = "Each counts itself, from records already in your account."
    /// `moreSuggestionsWords(n)`.
    public static func moreWords(_ n: Int) -> String { "Show \(n) more" }

    /// `shownSuggestions(list, { all, picked })`: the first three, and any
    /// picked one past them (a pick is never folded away); all of them once
    /// `all`. `hidden` is how many are behind "Show n more".
    public static func shown(_ list: [FirstRunIdea], all: Bool = false, picked: [String] = []) -> (shown: [FirstRunIdea], hidden: Int) {
        guard !all, list.count > shownAtFirst else { return (list, 0) }
        let shown = list.enumerated().filter { $0.offset < shownAtFirst || picked.contains($0.element.id) }.map(\.element)
        return (shown, list.count - shown.count)
    }

    // MARK: How far back

    /// `pastLine(ideas)`: how far back the picked ones start, where who can
    /// see each is asked, since each past day is an entry seen as its tracker
    /// is: "Books starts with everything already there, Songs played and Links
    /// saved with your last 30 days." Empty with none picked.
    public static func pastLine(_ ideas: [FirstRunIdea]) -> String {
        let items = ideas.filter { $0.suggestion != nil }
        let whole = items.filter { $0.suggestion?.past == .all }, recent = items.filter { $0.suggestion?.past != .all }
        func names(_ list: [FirstRunIdea]) -> String { FriendsFeed.listWords(list.map(\.label)) }
        func starts(_ list: [FirstRunIdea]) -> String { "\(names(list)) \(list.count == 1 ? "starts" : "start")" }
        let days = "your last \(pastDays) days", everything = "everything already there"
        if items.isEmpty { return "" }
        if recent.isEmpty { return "\(starts(whole)) with \(everything)." }
        if whole.isEmpty { return "\(starts(recent)) with \(days)." }
        return "\(starts(whole)) with \(everything), \(names(recent)) with \(days)."
    }

    /// `pastFor(idea, now)`: how far back its tracker is counted; nil for an
    /// ordinary idea.
    public static func past(of idea: FirstRunIdea, now: Date, cal: JSCalendar) -> SeedPast? {
        switch idea.suggestion?.past {
        case .all?: .all
        case .days(let n)?: GoalPace.addDays(cal.dayKey(now), -n, cal: cal).map(SeedPast.from)
        case nil: nil
        }
    }

    // MARK: New tracker's draft

    /// `draftWithSuggestion(draft, s, before)`: the draft counting it: its
    /// connection as the form edits it, and its name, unit and emoji where
    /// nothing was given yet or what the last pick (`before`) filled in is
    /// still there. nil for an ordinary idea, and for Books and Films, which
    /// are kinds of their own (`TrackerForm.pickKind`).
    public static func draft(_ draft: TrackerDraft, with idea: FirstRunIdea, before: FirstRunIdea? = nil) -> TrackerDraft? {
        guard let suggestion = idea.suggestion, suggestion.library == nil else { return nil }
        let was = before?.preset.raw ?? [:], now = idea.preset.raw
        func takes(_ held: String, _ key: String) -> String? {
            let mine = JSText.trim(held).isEmpty || was[key]?.stringValue.map { JSText.utf8Equal($0, held) } == true
            return mine ? now[key]?.stringValue : nil
        }
        var out = draft
        out.connection = ConnectionForm.editableConnection(now["connection"]?.objectValue.map(ConnectionConfig.init(raw:))).config
        if let name = takes(draft.name, "name") { out.name = name }
        if let unit = takes(draft.config.unit ?? "", "unit") { out.config.unit = unit }
        if let icon = takes(draft.icon, "icon") { out.icon = icon }
        return out
    }

    /// `draftMatchesSuggestion(draft, s)`: it still counts what `idea` filled in.
    public static func matches(_ draft: TrackerDraft, _ idea: FirstRunIdea) -> Bool {
        guard idea.suggestion != nil, let held = draft.connection, jsTruthy(held.raw["collection"]) else { return false }
        return !ConnectionForm.definitionChanged(idea.preset.raw["connection"]?.objectValue.map(ConnectionConfig.init(raw:)), held)
    }

    /// `sameLabel(a, b)`: "Songs played" is a catalogue idea too, so only one
    /// of them is offered.
    public static func sameLabel(_ a: FirstRunIdea, _ b: FirstRunIdea) -> Bool {
        func norm(_ s: String) -> String { JSText.collapseWS(GoalText.jsLowerCase(JSText.trim(s))) }
        return JSText.utf8Equal(norm(a.label), norm(b.label))
    }
}
