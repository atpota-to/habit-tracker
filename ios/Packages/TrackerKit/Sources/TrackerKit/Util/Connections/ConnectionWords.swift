// The words From another app says, in a tracker's settings and in New tracker
// (docs/ios/port/12-screens-trackers.md §10.9; the web keeps them in
// `src/screens/tracker/settings/ConnectionFields.jsx` and
// `ConnectionSection.jsx`). What a connection itself reads as is
// `ConnectionForm`; what a save says is `ConnectionEditorState.Write`.

import Foundation

public enum ConnectionWords {
    // MARK: - Where it counts from

    public static let source = "Where it counts from"
    /// Once it has counted days.
    public static let sourceFixed = "Fixed once it has counted. To count something else, make a new tracker from another app."
    public static let pickSource = "Pick where it counts from"
    public static let search = "Search your records"
    public static let searchExample = "Search: posts, plays"
    public static let readingSources = "Reading what's in your account"
    public static let sourcesOffline = "You're offline, so what's in your account can't be listed. Type a collection name, or come back online."
    public static let sourcesFailed = "Couldn't list what's in your account. Type a collection name, or try again."
    public static let noSources = "Nothing from another app is in your account yet. If you use one, type its collection name."
    public static let noSourceMatch = "Nothing matches. Type its collection name instead."
    public static let chooseAnother = "Choose another"
    public static let typedTitle = "Type a collection name"
    public static let typedDetail = "For an app that isn't listed"
    public static let typedLabel = "Collection name"
    public static let typedExample = "app.bsky.feed.post"
    public static let typedHint = "Its records are named like app.bsky.feed.post."
    public static let typeTheName = "Type the collection name"

    // MARK: - What it counts

    public static let counts = "What it counts"
    public static let field = "The field it reads"
    public static let fieldHint = "A dot path for a field inside, like embed.external.uri."

    /// The field's placeholder: a play's on either of teal.fm's collections
    /// (the web's `isPlays`, in `ConnectionFields.jsx`). A play's artists are
    /// a list of objects, read through (`Connections.getByPath`).
    public static func fieldExample(_ metric: ConnectionMetric, _ source: KnownSource) -> String {
        if metric == .sum { return "duration" }
        let plays = JSText.utf8Equal(source.collection, "fm.teal.feed.play")
            || JSText.utf8Equal(source.collection, "fm.teal.alpha.feed.play")
        return plays ? "artists.artistName" : "langs"
    }

    /// New ones and a total with no field, once a save or Next was tried; the
    /// hint stands in when nil.
    public static func fieldError(_ field: String?, tried: Bool) -> String? {
        tried && JSText.trim(field ?? "").isEmpty ? "Choose the field it reads" : nil
    }

    // MARK: - Suggest fields

    public static let suggest = "Suggest fields"
    public static let suggestOffline = "Needs a connection"
    public static func suggesting(_ source: KnownSource) -> String { "Reading a few \(source.many)" }
    public static func suggestFailed(_ source: KnownSource) -> String { "Couldn't read your \(source.many). Try again." }
    public static func fields(_ source: KnownSource) -> String { "Fields in your \(source.many)" }
    public static func noFields(_ metric: ConnectionMetric, _ source: KnownSource) -> String {
        metric == .sum ? "No number fields in these \(source.many)." : "No fields to count in these \(source.many)."
    }
    public static func dates(_ source: KnownSource) -> String { "Dates in your \(source.many)" }
    public static func noDates(_ source: KnownSource) -> String { "No dates in these \(source.many)." }

    // MARK: - Conditions and dates

    public static let refine = "Conditions and dates"
    public static func onlyWhen(_ source: KnownSource) -> String { "Count a \(source.one) only when" }
    public static let addCondition = "Add a condition"
    public static func condition(_ index: Int) -> String { "Condition \(index + 1)" }
    public static func removeCondition(_ index: Int) -> String { "Remove condition \(index + 1)" }
    public static let conditionField = "Field"
    public static let conditionFieldExample = "embed.$type"
    public static let conditionTest = "Test"
    public static let conditionValue = "Value"
    public static let conditionValueExample = "app.bsky.embed.external"

    /// Under the conditions: none, or that every one has to match.
    public static func conditionsNote(_ count: Int, _ source: KnownSource) -> String? {
        count == 0 ? "No conditions: every \(source.one) counts." : count > 1 ? "Every condition has to match." : nil
    }

    /// A half-filled condition's problem, under the field it is about.
    public struct ConditionErrors: Sendable, Hashable {
        public var field: String?
        public var value: String?

        public init(field: String? = nil, value: String? = nil) {
            self.field = field
            self.value = value
        }
    }

    public static func conditionErrors(_ row: ConditionRow, tried: Bool) -> ConditionErrors {
        let why = tried ? ConnectionForm.conditionError(row) : ""
        guard !why.isEmpty else { return ConditionErrors() }
        return JSText.trim(row.path).isEmpty ? ConditionErrors(field: why) : ConditionErrors(value: why)
    }

    /// The date it counts on when none is given.
    public static func usualDate(_ source: KnownSource) -> String {
        source.dateField.isEmpty ? Connections.usualDateField(source.collection) : source.dateField
    }

    /// Whether the conditions show as the form opens: there are some, or it
    /// counts on another date.
    public static func opensRefined(_ draft: ConnectionDraft) -> Bool {
        let date = draft.dateField ?? ""
        return draft.filters.contains { !JSText.trim($0.path).isEmpty }
            || (!date.isEmpty && !JSText.utf8Equal(date, usualDate(ConnectionForm.sourceOf(draft.collection))))
    }

    /// They show whatever was folded while one stops the save.
    public static func mustRefine(_ draft: ConnectionDraft, tried: Bool) -> Bool {
        tried && draft.filters.contains { !ConnectionForm.conditionError($0).isEmpty }
    }

    public static let date = "The date it counts on"
    public static func dateHint(_ source: KnownSource) -> String {
        "The field that puts each \(source.one) on a day. Left blank, it's \(usualDate(source))."
    }

    // MARK: - The preview

    public static let preview = "Preview"
    public static let previewOffline = "The preview needs a connection. It counts once you're back online."
    public static func previewFailed(_ source: KnownSource) -> String { "Couldn't read your \(source.many)." }
    public static func previewReading(_ source: KnownSource) -> String { "Reading your \(source.many)" }
    public static let lastWeek = "Last 7 days"

    // MARK: - Bring in past history

    /// The checkbox under the preview.
    public struct PastOffer: Sendable, Hashable {
        public var label: String
        public var detail: String
        public var isOn: Bool
        public var isEnabled: Bool

        public init(label: String, detail: String, isOn: Bool, isEnabled: Bool) {
            self.label = label
            self.detail = detail
            self.isOn = isOn
            self.isEnabled = isEnabled
        }
    }

    /// What New tracker offers, and a tracker connected for the first time or
    /// to another source: `counted` when its days were counted before.
    public static func bringInPast(_ facts: PreviewFacts?, isOn: Bool, counted: Bool = false, online: Bool) -> PastOffer {
        let days = days(facts)
        return offer("Bring in past history", counted ? "Counts \(days) before today too. Without it, the days it counted keep their count."
            : "Adds \(days) before today too. Without it, it counts from today on.", isOn: isOn, online: online)
    }

    /// What changing a connected tracker offers; nil once its past was brought
    /// in and it still counts the same way.
    public static func bringInPast(_ facts: PreviewFacts?, connectedAt: String?, backfilledAt: String?, changed: Bool, isOn: Bool, online: Bool,
                                   dates: Dates) -> PastOffer? {
        let days = days(facts), since = dates.shortDate(connectedAt)
        guard !(backfilledAt ?? "").isEmpty else {
            return offer("Bring in past history", "Adds \(days) before it was connected\(since.isEmpty ? "" : " on \(since)").", isOn: isOn, online: online)
        }
        guard changed else { return nil }
        return offer("Bring in past history again", "Counts \(days) before \(since.isEmpty ? "it was connected" : since) again, the new way.",
                     isOn: isOn, online: online)
    }

    /// What the section in a tracker's settings offers under its open form.
    public static func bringInPast(_ at: ConnectionStanding, _ state: ConnectionEditorState, _ facts: PreviewFacts?, online: Bool,
                                   dates: Dates) -> PastOffer? {
        guard at.isConnected, !ConnectionForm.changesSource(at.connection, state.draft) else {
            return bringInPast(facts, isOn: state.importsPast, counted: at.isAgain, online: online)
        }
        return bringInPast(facts, connectedAt: at.connection?.connectedAt, backfilledAt: at.connection?.backfilledAt, changed: state.isChanged(at),
                           isOn: state.importsPast, online: online, dates: dates)
    }

    private static func offer(_ label: String, _ detail: String, isOn: Bool, online: Bool) -> PastOffer {
        PastOffer(label: label, detail: online ? detail : "Bringing in past history needs a connection. You can do it later from its settings.",
                  isOn: isOn && online, isEnabled: online)
    }

    private static func days(_ facts: PreviewFacts?) -> String {
        switch facts?.past ?? 0 {
        case 0: "the days"
        case 1: "the one day"
        case let n: "the \(n) days"
        }
    }

    // MARK: - The section in a tracker's settings

    public static let row = "Count records from another app"

    /// Whether one that isn't connected can be.
    public static func standing(_ at: ConnectionStanding) -> String {
        if at.isAgain { return "Disconnected" }
        return at.offer.can ? "Not connected" : at.offer.why == "rating" ? "Not for a rating" : "Only before you log"
    }

    /// The button that opens the form; nil where only a new tracker can.
    public static func connect(_ at: ConnectionStanding) -> String? {
        at.offer.can ? at.isAgain ? "Connect it again" : "Connect it" : nil
    }

    public static let newTracker = "New tracker from another app"

    /// Under what a connected one counts.
    public static func connected(online: Bool) -> String {
        "It logs itself, so there’s nothing to log by hand. It catches up each time you open the app."
            + (online ? "" : " Bringing in past history needs a connection, and you're offline.")
    }

    /// The same for one that counts records naming its owner, which only the
    /// web does (`Connections.isLinked`, 00's I-171).
    public static let connectedOnWeb =
        "It logs itself, so there’s nothing to log by hand. It catches up when you open \(AppInfo.name) in a browser, not here."

    public static let change = "Change it"
    public static let bringIn = "Bring in past history"
    public static let bringingIn = "Bringing in past history"
    public static let disconnect = "Disconnect"

    public static func confirmDisconnect(_ name: String) -> SettingsWords.Question {
        SettingsWords.Question(title: "Disconnect \(name)?", detail: "What it has counted stays. From now on you log it by hand.",
                               keep: "Keep it connected", go: "Disconnect")
    }

    /// The lines under the open form: what connecting it stops, or what a
    /// change to one connected counts again.
    public static func notes(_ at: ConnectionStanding, _ state: ConnectionEditorState, checkins: [CheckinDef], device: HealthDeviceEntry?,
                             cal: JSCalendar, locale: Locale) -> [String] {
        let notes: [String]
        if at.isConnected {
            notes = ConnectionForm.changesSource(at.connection, state.draft) ? [] : [ConnectionForm.recountWords(at.connection, state.draft, cal: cal, locale: locale)]
        } else {
            let asked = TrackerPage.askedIn(at.tracker, checkins: checkins, device: device).list.filter { !$0.paused }
            notes = [ConnectionForm.checkinStopWords(asked.map(\.name)),
                     jsTruthy(at.tracker.value["goal"]?.objectValue?["type"]) ? "Its goal stays and measures what it counts from now on." : ""]
        }
        return notes.filter { !$0.isEmpty }
    }

    /// Its precision is offered with a total, and said wherever the days kept
    /// fix it at anything but whole numbers.
    public static func asksPrecision(_ at: ConnectionStanding, _ state: ConnectionEditorState) -> Bool {
        (state.draft?.metricRaw ?? "count") == "sum" || (at.scaleFixed && state.saveScale(at) > 0)
    }

    /// What fixes the precision; nil while it can be chosen.
    public static func precisionLock(_ at: ConnectionStanding, dates: Dates) -> String? {
        guard at.scaleFixed else { return nil }
        let since = dates.shortDate(at.connection?.connectedAt)
        return at.isConnected && !since.isEmpty ? "fixed by the days before \(since)" : "fixed by the days it counted"
    }

    public static func save(_ at: ConnectionStanding) -> String { at.isConnected ? "Save the connection" : "Connect it" }
    public static func saving(_ at: ConnectionStanding) -> String { at.isConnected ? "Saving" : "Connecting" }
    /// Under the form, offline and not connected yet.
    public static let startsOnline = "You're offline. It starts counting once you're back online."
}
