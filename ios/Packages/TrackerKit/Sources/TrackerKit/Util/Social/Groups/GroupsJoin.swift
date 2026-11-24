import Foundation

// utils/groups.js, joining (06 §2.8 "Joining", §3.7; decision D-3, D14's
// sheet): whether a challenge can be joined, the trackers of yours that can
// count for it as they are, the copy a join makes otherwise, and the one
// privacy sentence. The tracker matching is `Challenge.compatibleTrackers`.
//
// Where this is narrower than the JS, on purpose: a check-in's `trackers`
// that is neither a list nor a string holds no tracker (the JS throws on a
// number or an object), and a `name` that is not a string is read as its
// text.

/// A tracker of yours that can count for a challenge as it is (joinModel's
/// options): its URI, the tracker, "Your Run tracker" and why it qualifies.
public struct JoinOption: Sendable, Hashable {
    public var value: String
    public var tracker: TrackerRef
    public var title: String
    public var description: String

    public init(value: String, tracker: TrackerRef, title: String, description: String) {
        self.value = value
        self.tracker = tracker
        self.title = title
        self.description = description
    }
}

/// The check-in a copy made by joining would join: its id and name.
public struct JoinCheckin: Sendable, Hashable {
    public var id: String
    public var name: String

    public init(id: String, name: String) {
        self.id = id
        self.name = name
    }
}

/// The join sheet's model (joinModel).
public struct JoinModel: Sendable, Hashable {
    public var options: [JoinOption]
    /// The first option's URI, or `copy`.
    public var defaultValue: String
    /// "A new tracker for this".
    public var copyTitle: String
    public var copyDescription: String
    /// Nil inside a space (check-ins are public) and when you have none.
    public var checkin: JoinCheckin?

    public init(options: [JoinOption], defaultValue: String, copyTitle: String, copyDescription: String, checkin: JoinCheckin?) {
        self.options = options
        self.defaultValue = defaultValue
        self.copyTitle = copyTitle
        self.copyDescription = copyDescription
        self.checkin = checkin
    }
}

/// A challenge page's main action, as actionWords reads it: its kind
/// (`start`, `stop`, `unarchive`, `milestone`, `sheet`, …) and its label.
public struct ActionMain: Sendable, Hashable {
    public var kind: String?
    public var label: String?

    public init(kind: String? = nil, label: String? = nil) {
        self.kind = kind
        self.label = label
    }
}

public extension Groups {
    /// joinable: is the challenge open to join today? It counts something,
    /// has not ended (by local days) and is not a game's.
    static func joinable(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Bool {
        guard let substrate = v?.raw["substrate"], jsTruthy(substrate) else { return false }
        return phaseOf(v, now: now, cal: cal) != .ended && !names(substrate, "game")
    }

    /// notInvited: is a public challenge invite only, without you on its
    /// list? Its board counts only the people on the allowlist (sql/020), so
    /// joining would put you on no board. A group's challenge is its members
    /// (no allowlist check); signed out (`viewerDid` nil) is on no list.
    static func notInvited(_ c: ChallengeRef?, viewerDid: String?) -> Bool {
        if isInSpace(c) { return false }
        let allow = c?.value["allowlist"]?.arrayValue ?? []
        guard !allow.isEmpty else { return false }
        guard let viewerDid, !viewerDid.isEmpty else { return true }
        return !allow.contains { $0.stringValue.map { JSText.utf8Equal($0, viewerDid) } ?? false }
    }

    /// actionWords: the main action's words on a challenge page, naming the
    /// tracker where its own words don't: "Start Reading", "Stop Reading",
    /// "Add a note to Garden log", "Unarchive Run". "Log Run" and "Mark Tiles
    /// done" already say what they act on.
    static func actionWords(_ main: ActionMain?, name: String?) -> String {
        guard let main, let label = main.label, !label.isEmpty else { return "" }
        let n = JSText.trim(name ?? "")
        if n.isEmpty || JSText.includes(label, n) || main.kind == "milestone" { return label }
        if main.kind == "start" || main.kind == "stop" || main.kind == "unarchive" { return "\(label) \(n)" }
        if label == "Add a note" { return "Add a note to \(n)" }
        if label == "Pick one" { return "Pick one for \(n)" }
        if label == "Write an entry" { return "Write in \(n)" }
        return "\(label): \(n)"
    }

    /// qualifyWords: why your tracker can count (D14): "What you log in Run
    /// from 1 October counts, so you log once. It’s public and uses km, so it
    /// qualifies."
    static func qualifyWords(_ c: ChallengeRef?, tracker: TrackerRef?, words: DateWords) -> String {
        let v = ChallengeValue(raw: c?.value ?? [:])
        let start = dayOf(value: v.raw["startDate"])
        let u = unitOf(v)
        let where_ = isInSpace(c) ? "It’s in this group" : "It’s public"
        let how = u.isEmpty ? " and is set up the same way" : " and uses \(u)"
        let from = start.isEmpty ? "" : " from \(dayMonth(start, words: words))"
        return "What you log in \(trackerName(tracker))\(from) counts, so you log once. \(where_)\(how), so it qualifies."
    }

    /// copyWords: "Starts empty, set up exactly like everyone else’s.", and
    /// the check-in it would join when that check-in already asks for a
    /// tracker that counts (D14).
    static func copyWords(alsoAsks: String = "") -> String {
        let base = "Starts empty, set up exactly like everyone else’s."
        return alsoAsks.isEmpty ? base : "\(base) Your check-in would ask for it as well as \(alsoAsks)."
    }

    /// joinSentence: the one privacy sentence of the join sheet. Public:
    /// "Joining is public: your name and November km show on the board. …";
    /// in a group the members see it (the screen adds the not-encrypted
    /// sentence).
    static func joinSentence(_ c: ChallengeRef?, words: DateWords) -> String {
        let scope = boardScope(ChallengeValue(raw: c?.value ?? [:]), words: words)
        if isInSpace(c) {
            return "Joining shows your name and \(scope) to the group’s members. Leave any time; what you log stays yours."
        }
        return "Joining is public: your name and \(scope) show on the board. Leave any time; what you log stays yours."
    }

    /// joinModel: the trackers that can count as they are (D-3), the default
    /// choice (the first of them, else `copy`), and the check-in a copy would
    /// join: the one that already asks for a compatible tracker (so the sheet
    /// can say it would ask twice), else the first. A copy inside a space
    /// never joins a check-in.
    ///
    /// `checkins` are the setup's check-ins; one without a string `id` is
    /// passed over. `spaceOf` is `Challenge.compatibleTrackers`'.
    static func joinModel(_ c: ChallengeRef, trackers: [TrackerRef], spaceOf: ((String?, String?) -> String?)? = nil,
                          checkins: [CheckinDef] = [], words: DateWords) -> JoinModel {
        let compatible = Challenge.compatibleTrackers(c, trackers: trackers, spaceOf: spaceOf)
        let options = compatible.map { t in
            JoinOption(value: t.uri, tracker: t, title: "Your \(trackerName(t)) tracker", description: qualifyWords(c, tracker: t, words: words))
        }
        var checkin: JoinCheckin?
        var alsoAsks = ""
        if !isInSpace(c) {
            let list = checkins.filter { $0.raw["id"]?.stringValue != nil }
            let holding = list.first { ck in compatible.contains { asks(ck, $0.uri) } }
            if let pick = holding ?? list.first, let id = pick.raw["id"]?.stringValue {
                checkin = JoinCheckin(id: id, name: jsTruthyText(pick.raw["name"]) ?? "your")
                if let holding, let asked = compatible.first(where: { asks(holding, $0.uri) }) {
                    alsoAsks = trackerName(asked)
                }
            }
        }
        return JoinModel(options: options, defaultValue: options.first.map(\.value).flatMap(nonEmpty) ?? "copy",
                         copyTitle: "A new tracker for this", copyDescription: copyWords(alsoAsks: alsoAsks), checkin: checkin)
    }

    /// checkinWords: "Add it to the Evening check-in", or "Add it to a
    /// check-in".
    static func checkinWords(_ checkin: JoinCheckin?) -> String {
        let n = JSText.trim(checkin?.name ?? "")
        return n.isEmpty ? "Add it to a check-in" : "Add it to the \(n) check-in"
    }

    // MARK: - Underneath

    /// `!!spaceOfUri(challenge?.uri)`.
    private static func isInSpace(_ c: ChallengeRef?) -> Bool {
        !(SpaceURI.spaceOf(c?.uri) ?? "").isEmpty
    }

    /// nameOf: `t?.value?.name || 'this tracker'`.
    private static func trackerName(_ t: TrackerRef?) -> String {
        jsTruthyText(t?.value["name"]) ?? "this tracker"
    }

    /// `(c.trackers || []).includes(uri)`: a list by its strings, a string
    /// by its text.
    private static func asks(_ checkin: CheckinDef, _ uri: String) -> Bool {
        switch checkin.raw["trackers"] {
        case .array(let list)?: return list.contains { $0.stringValue.map { JSText.utf8Equal($0, uri) } ?? false }
        case .string(let text)?: return JSText.includes(text, uri)
        default: return false
        }
    }

    /// boardScope: what the board shows of you, in a few words: "your
    /// days", "October time", "November km", "your km", "your progress".
    private static func boardScope(_ v: ChallengeValue, words: DateWords) -> String {
        let u = unitOf(v)
        if names(goal(v)?["type"], "streak") { return "your days" }
        let month = wholeMonth(v, cal: words.cal) ? monthOf(dayOf(value: v.raw["startDate"]), words: words) : nil
        if names(v.raw["substrate"], "time") { return month.map { "\($0) time" } ?? "your time" }
        if !u.isEmpty { return month.map { "\($0) \(u)" } ?? "your \(u)" }
        return "your progress"
    }
}
