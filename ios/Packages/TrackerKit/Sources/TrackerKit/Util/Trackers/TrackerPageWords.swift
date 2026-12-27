// The words a tracker's page has for the tracker itself (docs/ios/port/
// 05-utils-trackers.md §2.5.1; `src/utils/trackerPage.js`): who can see it,
// which check-ins ask for it, what a list's entries are called, the line under
// a history whose private values aren't read, and the setup someone else
// copies from it.

import Foundation

/// Who can see a tracker, in the app's three words.
public enum VisibilityKind: String, Sendable, Hashable, CaseIterable {
    case `public`, offProfile = "off-profile", space
}

public struct VisibilityWords: Sendable, Hashable {
    public var kind: VisibilityKind
    /// "Public"; "A private space" is always shown with
    /// `SpaceCopy.notEncrypted` beside it.
    public var word: String

    public init(kind: VisibilityKind, word: String) {
        self.kind = kind
        self.word = word
    }
}

/// The check-ins that ask for a tracker, and the page's Asked in row.
public struct AskedIn: Sendable, Hashable {
    /// One of them: "Evening" for "Evening check-in", "" for one with no name.
    public struct Checkin: Sendable, Hashable, Identifiable {
        public var id: String
        public var name: String
        public var paused: Bool

        public init(id: String, name: String, paused: Bool) {
            self.id = id
            self.name = name
            self.paused = paused
        }
    }

    /// In the person's own order, the paused ones too.
    public var list: [Checkin]
    /// "Evening check-in", "Evening and Morning", "3 check-ins", "Not in a
    /// check-in"; "" for a tracker no check-in can ask for.
    public var words: String
    /// The one check-in the row opens; nil opens the list of them.
    public var href: String?
    /// No check-in can ever ask for it (it logs itself, or it is in a space),
    /// so the page has no row.
    public var never: Bool

    public init(list: [Checkin], words: String, href: String?, never: Bool) {
        self.list = list
        self.words = words
        self.href = href
        self.never = never
    }
}

/// What a list's entries are called.
public struct ListWords: Sendable, Hashable {
    public var one: String
    public var many: String
    /// The sentence for a list with nothing yet.
    public var none: String

    public init(one: String, many: String, none: String) {
        self.one = one
        self.many = many
        self.none = none
    }
}

extension TrackerPage {
    /// `inSpace(tracker)`: it lives in a permissioned repo.
    public static func inSpace(_ t: TrackerRef?) -> Bool { FieldPrivacy.inSpace(t) }

    /// `visibilityOf(tracker)`: anything not marked public reads off your
    /// profile, as a new tracker starts.
    public static func visibilityOf(_ t: TrackerRef) -> VisibilityWords {
        if inSpace(t) { return VisibilityWords(kind: .space, word: "A private space") }
        if Units.isString(t.value["visibility"], "public") { return VisibilityWords(kind: .public, word: "Public") }
        return VisibilityWords(kind: .offProfile, word: "Off your profile")
    }

    /// `privateHistoryNote(tracker, hold)`: the line under History while a
    /// form's private values aren't in its rows, by its private columns'
    /// names: "Heart rate is kept in your private space, which isn’t available
    /// here." nil when nothing waits, or none of them has a name.
    public static func privateHistoryNote(_ t: TrackerRef, hold: PartsHold?) -> String? {
        let why: String
        switch hold {
        case .loading?: why = "which hasn’t loaded yet"
        case .unavailable?: why = "which isn’t available here"
        case nil: return nil
        }
        let names = FieldPrivacy.privateFieldKeys(t)
            .map { JSText.trim(Connections.text(t.column($0)?["label"])) }
            .filter { !$0.isEmpty }
        guard !names.isEmpty else { return nil }
        return "\(andList(names)) \(names.count == 1 ? "is" : "are") kept in your private space, \(why)."
    }

    /// "A", "A and B", "A, B and C".
    static func andList(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.joined() }
        return "\(names.dropLast().joined(separator: ", ")) and \(last)"
    }

    /// `askedIn(tracker, checkins)`: the check-ins that ask for this tracker.
    /// A paused one asks for nothing, so it counts only when nothing else
    /// does. A tracker that logs itself is never asked for, whatever lists it:
    /// `device` is its entry in this device's Health links (nil for none), as
    /// `Connections.logsItself` reads it.
    public static func askedIn(_ t: TrackerRef, checkins: [CheckinDef], device: HealthDeviceEntry?) -> AskedIn {
        let list = checkins.compactMap { c -> AskedIn.Checkin? in
            guard let id = Analytics.truthyString(c.raw["id"]), case .array(let asked)? = c.raw["trackers"],
                  asked.contains(where: { Units.isString($0, t.uri) }) else { return nil }
            // "Morning check-in" and "Morning" both name the Morning check-in.
            let name = JSText.trim(ConnectionForm.withoutCheckin(JSText.trim(Connections.text(c.raw["name"]))))
            return AskedIn.Checkin(id: id, name: name, paused: c.raw["paused"] == .bool(true))
        }
        if Connections.logsItself(t, device: device) || inSpace(t) {
            return AskedIn(list: list, words: "", href: nil, never: true)
        }
        let active = list.filter { !$0.paused }
        let asking = active.isEmpty ? list : active
        let paused = active.isEmpty && !list.isEmpty
        let words: String
        switch asking.count {
        case 0:
            words = "Not in a check-in"
        case 1:
            words = (asking[0].name.isEmpty ? "A check-in" : "\(asking[0].name) check-in") + (paused ? ", paused" : "")
        case 2 where !paused && asking.allSatisfy { !$0.name.isEmpty }:
            words = "\(asking[0].name) and \(asking[1].name)"
        default:
            words = "\(asking.count) \(paused ? "paused check-ins" : "check-ins")"
        }
        return AskedIn(list: list, words: words, href: asking.count == 1 ? asking[0].id : nil, never: false)
    }

    /// `foreignCopy(record)`: someone else's tracker, ready to copy as your
    /// own (Track this too): the same setup, less what acts for its owner.
    /// Their sharing and who may reply go, their pinned units and where their
    /// routes go, each column's own visibility, and a step's link to one of
    /// their trackers, whose steps all start undone. `copyTracker` drops the
    /// dates and the visibility; duplicating your own tracker never comes here.
    public static func foreignCopy(_ record: JSONObject) -> JSONObject {
        var copy = record
        for key in ["share", "engagement", "unitOverride", "routes"] { copy[key] = nil }
        if case .array(let columns)? = copy["fields"] {
            let unpinned = columns.map { column -> JSONValue in
                guard case .object(var f) = column, !Units.isNullish(f["unitOverride"]) else { return column }
                f["unitOverride"] = nil
                return .object(f)
            }
            copy["fields"] = FieldPrivacy.stripForTemplate(unpinned).map(JSONValue.array)
        }
        if case .array(let steps)? = copy["milestones"] {
            copy["milestones"] = .array(steps.map { step in
                var s = step.objectValue ?? [:]
                for key in ["trackerUri", "done", "doneAt"] { s[key] = nil }
                s["done"] = false
                return .object(s)
            })
        }
        return copy
    }

    /// `listWords(tracker)`: a note a line, a journal's entries, a
    /// pick-a-word list's picks.
    public static func listWords(_ t: TrackerRef) -> ListWords {
        switch t.inputWord(or: "note") {
        case "choice": ListWords(one: "pick", many: "picks", none: "Nothing picked yet.")
        case "composer": ListWords(one: "entry", many: "entries", none: "No entries yet.")
        default: ListWords(one: "note", many: "notes", none: "No notes yet.")
        }
    }
}
