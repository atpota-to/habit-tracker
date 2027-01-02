// Joining a challenge (docs/ios/port/06-utils-social.md §2.8 "Joining", §3.7;
// vectors §5.13; `src/utils/groups.js`, decision D-3): your compatible tracker
// by default, else a copy set up like everyone's, each with why, and the one
// privacy sentence.
//
// WHAT CAN COUNT is `Challenge.compatibleTrackers`, which holds the gates: a
// public challenge takes a public tracker, a group's one from its own space,
// and never one whose counted column is private. This file only words it.
//
// A COPY INSIDE A SPACE NEVER JOINS A CHECK-IN: check-ins are public records.

import Foundation

/// One of your trackers that can count as it is.
public struct JoinOption: Sendable, Hashable, Identifiable {
    /// The tracker's URI.
    public var value: String
    public var tracker: TrackerRef
    public var title: String
    public var description: String
    public var id: String { value }

    public init(value: String, tracker: TrackerRef, title: String, description: String) {
        self.value = value
        self.tracker = tracker
        self.title = title
        self.description = description
    }
}

/// The check-in a copy would join.
public struct JoinCheckin: Sendable, Hashable {
    public var id: String
    /// nil when it has none: "Add it to a check-in".
    public var name: String?

    public init(id: String, name: String?) {
        self.id = id
        self.name = name
    }
}

/// The join sheet, in words.
public struct JoinModel: Sendable, Hashable {
    public var options: [JoinOption]
    /// The choice it opens on: the first option's URI, else `copyValue`.
    public var defaultValue: String
    public var copyTitle: String
    public var copyDescription: String
    /// nil in a space, and with no check-ins.
    public var checkin: JoinCheckin?
    /// Why a copy can't be made: no room for another tracker (D-43). Someone
    /// else's challenge has none, since its copy counts toward no limit.
    public var copyRefusal: String?

    /// The value of the choice that makes a fresh copy.
    public static let copyValue = "copy"

    public init(options: [JoinOption], defaultValue: String, copyTitle: String, copyDescription: String,
                checkin: JoinCheckin? = nil) {
        self.options = options
        self.defaultValue = defaultValue
        self.copyTitle = copyTitle
        self.copyDescription = copyDescription
        self.checkin = checkin
    }
}

/// A tracker page's main action, as `actionWords` reads it.
public struct ActionMain: Sendable, Hashable {
    public var kind: String?
    public var label: String?

    public init(kind: String? = nil, label: String? = nil) {
        self.kind = kind
        self.label = label
    }
}

public extension Groups {
    /// `value.name || 'this tracker'`.
    private static func nameOf(_ tracker: TrackerRef?) -> String {
        Analytics.truthyString(tracker?.value["name"]) ?? "this tracker"
    }

    /// Is the challenge open to join today (not over)?
    static func joinable(_ v: ChallengeValue?, now: Date, cal: JSCalendar) -> Bool {
        guard let v, jsTruthy(v.raw["substrate"]), !Units.isString(v.raw["substrate"], "game") else { return false }
        return phaseOf(v, now: now, cal: cal) != .ended
    }

    /// Is a public challenge invite only, without you on its list? Its board
    /// counts only the people on the allowlist (sql/020), so joining would put
    /// you on no board. A group's challenge is its members: no list to be on.
    static func notInvited(_ c: ChallengeRef?, viewerDid: String?) -> Bool {
        if SpaceURI.spaceOf(c?.uri) != nil { return false }
        let allow = c?.value["allowlist"]?.arrayValue ?? []
        guard !allow.isEmpty else { return false }
        guard let viewerDid, !viewerDid.isEmpty else { return true }
        return !allow.contains { Units.isString($0, viewerDid) }
    }

    /// The main action's words on a challenge page, naming the tracker where
    /// the tracker page's own words don't (its name is that page's title):
    /// "Start Reading", "Add a note to Garden log", "Unarchive Run". "Log Run",
    /// "Mark Tiles done", "Add a book" and "Log a film" already say what they
    /// act on.
    static func actionWords(_ main: ActionMain?, name: String?) -> String {
        guard let label = main?.label, !label.isEmpty else { return "" }
        let n = JSText.trim(name ?? "")
        if n.isEmpty || JSText.includes(label, n) || ["milestone", "support", "library"].contains(main?.kind) { return label }
        switch (main?.kind, label) {
        case ("start"?, _), ("stop"?, _), ("unarchive"?, _): return "\(label) \(n)"
        case (_, "Add a note"): return "Add a note to \(n)"
        case (_, "Pick one"): return "Pick one for \(n)"
        case (_, "Write an entry"): return "Write in \(n)"
        default: return "\(label): \(n)"
        }
    }

    /// Why your tracker can count (D14): "What you log in Run from 1 October
    /// counts, so you log once. It's public and uses km, so it qualifies." A
    /// measured challenge matches on what is measured, whatever unit each
    /// person reads ("It's public and measures distance"), so no viewer.
    /// `kind`: which shared space the challenge is in, where it is in one.
    static func qualifyWords(_ c: ChallengeRef?, tracker: TrackerRef?, kind: GroupKind? = nil, words: DateWords, cal: JSCalendar) -> String {
        let v = c?.challenge
        let start = saidDay(startDay(v), cal: cal)
        let subject = Subject(v)
        let how: String
        if let dimension = subject.measure.flatMap({ Figures.measureFor(subject.holder, $0) })?.dimension {
            how = " and measures \(dimension.label.lowercased())"
        } else {
            let unit = subject.ownUnit
            how = unit.isEmpty ? " and is set up the same way" : " and uses \(unit)"
        }
        let whereWords = SpaceURI.spaceOf(c?.uri) == nil ? "It’s public" : "It’s in this \((kind ?? .circle).word)"
        let from = start.isEmpty ? "" : " from \(dayMonth(start, words: words, cal: cal))"
        return "What you log in \(nameOf(tracker))\(from) counts, so you log once. \(whereWords)\(how), so it qualifies."
    }

    /// "Starts empty, set up exactly like everyone else's." plus the tracker
    /// the check-in it would join already asks for (D14).
    static func copyWords(alsoAsks: String = "") -> String {
        let base = "Starts empty, set up exactly like everyone else’s."
        return alsoAsks.isEmpty ? base : "\(base) Your check-in would ask for it as well as \(alsoAsks)."
    }

    /// What the board shows of you, in a few words: "October km", "your km".
    private static func boardScope(_ v: ChallengeValue?, _ words: DateWords, _ cal: JSCalendar, _ viewer: UnitsViewer) -> String {
        let c = Subject(v)
        if c.type == "streak" { return "your days" }
        let what = c.isDuration ? "time" : c.unit(viewer)
        if what.isEmpty { return "your progress" }
        return wholeMonth(v, cal: cal) ? "\(monthOf(startDay(v), words: words, cal: cal)) \(what)" : "your \(what)"
    }

    /// The one privacy sentence of the join sheet. In a space the members see
    /// it, and the screen adds the not-encrypted sentence.
    static func joinSentence(_ c: ChallengeRef?, words: DateWords, cal: JSCalendar, viewer: UnitsViewer) -> String {
        let scope = boardScope(c?.challenge, words, cal, viewer)
        if SpaceURI.spaceOf(c?.uri) != nil {
            return "Joining shows your name and \(scope) to the other members. Leave any time; what you log stays yours."
        }
        return "Joining is public: your name and \(scope) show on the board. Leave any time; what you log stays yours."
    }

    /// The join sheet: the trackers that can count as they are, the default
    /// choice (the first of them, else a copy) and the check-in a copy would
    /// join: the one that already asks for a compatible tracker (so the sheet
    /// can say it would ask twice), else the first.
    static func joinModel(_ c: ChallengeRef, trackers: [TrackerRef], spaceOf: ((String?, String?) -> String?)? = nil,
                          checkins: [CheckinDef] = [], kind: GroupKind? = nil, words: DateWords, cal: JSCalendar) -> JoinModel {
        let compatible = Challenge.compatibleTrackers(c, trackers: trackers, spaceOf: spaceOf)
        let options = compatible.map { t in
            JoinOption(value: t.uri, tracker: t, title: "Your \(nameOf(t)) tracker",
                       description: qualifyWords(c, tracker: t, kind: kind, words: words, cal: cal))
        }
        var checkin: JoinCheckin?
        var alsoAsks = ""
        if SpaceURI.spaceOf(c.uri) == nil {
            let list = checkins.filter { $0.id != nil }
            let uris = Set(compatible.map(\.uri))
            let holding = list.first { $0.trackers?.contains(where: uris.contains) == true }
            if let pick = holding ?? list.first, let id = pick.id {
                checkin = JoinCheckin(id: id, name: pick.name.flatMap { $0.isEmpty ? nil : $0 })
            }
            if let asked = holding?.trackers {
                alsoAsks = nameOf(compatible.first { asked.contains($0.uri) })
            }
        }
        return JoinModel(options: options, defaultValue: options.first?.value ?? JoinModel.copyValue,
                         copyTitle: "A new tracker for this", copyDescription: copyWords(alsoAsks: alsoAsks), checkin: checkin)
    }

    /// "Add it to the Evening check-in".
    static func checkinWords(_ checkin: JoinCheckin?) -> String {
        let n = JSText.trim(checkin?.name ?? "")
        return n.isEmpty ? "Add it to a check-in" : "Add it to the \(n) check-in"
    }
}
