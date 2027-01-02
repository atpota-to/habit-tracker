// A circle's page (the code's private group, C-336), and Groups' own rows, in words
// (docs/ios/port/13-screens-social-you.md §6.4 to §6.6, §20;
// `src/screens/groups/GroupPage.jsx`, `Groups.jsx`): what the head calls it,
// what stands under each of its challenges, the members a reader may see, and
// the sheets that add people, name it, remove someone and delete it.
//
// Every write here goes over the network at once, never through the outbox, so
// offline each control stays in reach and says why.

import Foundation

public enum GroupPage {
    // MARK: The head

    static let nameless = GroupKind.namelessCircle

    /// `descriptor`: the name its owner's own folder in it holds, which stands
    /// in until the label read lands.
    public static func name(_ label: String, descriptor: String? = nil) -> String {
        nonEmpty(label) ?? nonEmpty(descriptor) ?? nameless
    }

    /// Yours, and it never got a name: Name it is offered.
    public static func unnamed(owner: Bool, label: String, descriptor: String?, storeReady: Bool) -> Bool {
        owner && label.isEmpty && nonEmpty(descriptor) == nil && storeReady
    }

    /// "Circle · 4 members".
    public static func kicker(members: Int?) -> String {
        guard let members, members > 0 else { return GroupKind.circle.title }
        return "\(GroupKind.circle.title) · \(Groups.memberWords(members))"
    }

    /// A group that isn't one of yours, and the page while that is found out.
    public static func missingTitle(waiting: Bool) -> String { waiting ? nameless : "This circle isn’t open to you" }
    public static let missing = (title: "It isn’t one of your circles", text: "It may have been deleted, or you were taken out of it.")
    public static let loading = "Loading the circle"

    // MARK: Its challenges

    public static func challengesLabel(_ kind: GroupKind) -> String { "The \(kind.word)’s challenges" }
    public static func challengesLoading(_ kind: GroupKind) -> String { "Loading the \(kind.word)’s challenges" }
    public static let challengesFailed = ReadFailure(online: "Couldn’t load its challenges.", offline: "Its challenges need a connection.")
    public static let noChallenges = "Nothing running yet."
    public static func startOne(_ kind: GroupKind) -> String { "Start one in this \(kind.word)" }

    public static let askLabel = "See how it ended"
    public static func askSpoken(_ name: String) -> String { "See how \(name) ended" }
    public static func standingsLoading(_ name: String) -> String { "Loading the standings for \(name)" }
    public static let standingsFailed = ReadFailure(online: "Couldn’t load its standings.", offline: "Its standings need a connection.")

    /// Under a challenge's row.
    public enum Foot: Sendable, Hashable {
        /// It has ended, and its standings are read only when asked for.
        case ask
        case loading, failed
        case line(String)
        /// Two or more with a figure between them, the line under them, and
        /// whether a member's server didn't answer.
        case board([GroupBoardRow], unit: String, line: String, partial: Bool)
        /// Too few to rank, in a line.
        case few(String, partial: Bool)
    }

    public static let partial = "Some members’ servers didn’t answer, so someone may be missing."

    /// `asked`: See how it ended was pressed.
    public static func foot(_ v: ChallengeValue, ranked: [RankedRow], loading: Bool, failed: Bool, partial: Bool, asked: Bool,
                            hrefFor: ((String, RankedRow) -> String?)? = nil, now: Date, cal: JSCalendar, locale: Locale,
                            viewer: UnitsViewer) -> Foot {
        if Groups.phaseOf(v, now: now, cal: cal) == .ended, !asked { return .ask }
        guard let first = ranked.first else {
            return loading ? .loading : failed ? .failed : .line("Nobody has joined it yet.")
        }
        if ranked.count == 1 {
            return .few(first.you ? "Only you so far. The standings show once someone else joins." : "One member has joined so far.", partial: partial)
        }
        let rows = Groups.boardRows(ranked, v, hrefFor: hrefFor, locale: locale, viewer: viewer)
        guard rows.contains(where: { !$0.value.isEmpty }) else { return .few("Nobody has logged anything for it yet.", partial: partial) }
        let unit = Units.isString(v.raw["substrate"], "time") ? "" : Groups.challengeUnit(v, viewer: viewer)
        return .board(rows, unit: unit, line: SpacesView.boardLine(ranked, v, locale: locale, viewer: viewer), partial: partial)
    }

    // MARK: Its members

    public enum Members: Sendable, Hashable { case loading, failed, closed, list }

    /// `known`: the list is here. `loaded`: a read of it has come back.
    /// `failed`: that read failed. A whole one that found none is the group's
    /// own no, except to its owner, whose host always has one.
    public static func members(known: Bool, loaded: Bool, failed: Bool, owner: Bool) -> Members {
        known ? .list : !loaded ? .loading : failed || owner ? .failed : .closed
    }

    public static let membersLoading = "Loading the members"
    public static let membersFailed = ReadFailure(online: "Couldn’t load the members.", offline: "The members need a connection.")
    public static let membersClosed = "Only the circle’s owner can see who’s in it."
    public static let notOwner = "Only the circle’s owner can add or remove people."
    public static let changeOffline = "Changing who’s in it needs a connection."
    public static let ownerWord = "Owner"

    /// A member's row; you are "You", with no handle under it.
    public static func memberRow(displayName: String, handle: String, you: Bool) -> (title: String, subtitle: String) {
        if you { return ("You", "") }
        let title = nonEmpty(displayName) ?? (handle.isEmpty ? "A member" : "@\(handle)")
        return (title, displayName.isEmpty || handle.isEmpty ? "" : "@\(handle)")
    }

    public static func moreFor(_ name: String) -> String { "More for \(name)" }
    public static func removeFrom(_ kind: GroupKind) -> String { "Remove from \(kind.word)" }
    public static let note = "Only members can open a circle."
    public static let deleteOffline = "Deleting the circle needs a connection."

    // MARK: Removing and deleting

    /// What the confirm asks about.
    public enum Confirm: Sendable, Hashable {
        case remove(did: String, name: String)
        /// `trackers`: yours in it, which go with it.
        case delete(DeleteGroupWords)

        /// Why it waits offline: a line in the sheet, and a press's toast.
        public var offline: String {
            switch self {
            case .remove: "Removing them needs a connection."
            case .delete: GroupPage.deleteOffline
            }
        }

        /// `group`: its name. `kind`: which of the two it is.
        public func ask(_ group: String, kind: GroupKind = .circle) -> ChallengePage.Ask {
            switch self {
            case .remove(_, let name):
                ChallengePage.Ask(title: "Remove \(name.isEmpty ? "them" : name) from \(group)?",
                                  message: "They can’t open the \(kind.word) any more. What their apps have already synced can’t be recalled.",
                                  keep: "Keep them", go: "Remove", busy: "Removing")
            case .delete(let words):
                ChallengePage.Ask(title: "Delete \(group)?", message: words.description, keep: "Keep it", go: words.button, busy: "Deleting")
            }
        }

        /// Said once it is done.
        public func done(_ group: String) -> String {
            switch self {
            case .remove(_, let name): "\(name) is out of \(group)."
            case .delete: "\(group) is deleted."
            }
        }
    }

    // MARK: Groups' own rows

    /// A joined challenge whose record isn't here: gone, hidden by a moderator
    /// (web D-66: nothing of it is drawn, its name neither), or not reachable
    /// just now.
    public static func unread(gone: Bool, down: Bool = false, online: Bool) -> (title: String, text: String) {
        if down { return ("A challenge that isn’t shown", "It was hidden by a moderator. Open it to take it off your list.") }
        if gone { return ("A challenge that’s gone", "It was deleted. Open it to take it off your list.") }
        return ("A challenge you joined", online ? "Its host didn’t answer. Open it to try again or remove it."
            : "It needs a connection to load. Open it to remove it.")
    }

    /// The line under a group's name, "" for none: its members and its running
    /// challenge's combined total, or that challenge's name. `rows`: that
    /// challenge's board.
    public static func rowLine(members: Int?, challenge v: ChallengeValue?, rows: [RankedRow], challengesLoading: Bool, now: Date,
                               cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> String {
        guard let v else {
            let line = Groups.groupLine(members: members)
            return !line.isEmpty || challengesLoading ? line : "Nothing running yet"
        }
        let running = Groups.phaseOf(v, now: now, cal: cal) == .ended ? "" : Analytics.truthyString(v.raw["name"]) ?? ""
        return Groups.groupLine(members: members, together: Groups.togetherWords(rows, v, locale: locale, viewer: viewer), running: running)
    }

    /// A public challenge under Starting soon: "Starts Sunday, 1 November · 12 joined".
    public static func soonMeta(_ v: ChallengeValue, joined: Int, now: Date, words: DateWords) -> String {
        let start = Groups.saidDay(Groups.startDay(v), cal: words.cal)
        let when = Groups.phaseOf(v, now: now, cal: words.cal) == .upcoming && !start.isEmpty
            ? "Starts \(Groups.longDay(start, words: words, cal: words.cal))" : Groups.whenWords(v, now: now, cal: words.cal)
        return [when, joined > 0 ? "\(Groups.joinedCount(Double(joined), locale: words.locale)) joined" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    public static let noGroups = "No circles yet. Start something together and keep it to a circle."
    public static let noneYet = (title: "No challenges yet", text: "Start one with friends, or open one someone shares with you.")

    /// Under Friends' Start a challenge, with none to show.
    public static let startNote = "Run it with friends, in public or in a circle"

    /// Over the rail's Start something together.
    public static func startLine(spaces: Bool) -> String {
        spaces ? "A challenge with anyone on Bluesky, or in a circle with people you add." : "A challenge with anyone on Bluesky."
    }
}

// MARK: - Adding people

public struct AddMembersState: Sendable, Hashable {
    public private(set) var people: [PickedPerson]
    public private(set) var busy = false

    /// `waiting`: whom New group couldn't add.
    public init(waiting: [PickedPerson] = []) { people = waiting.filter { !$0.did.isEmpty } }

    public mutating func pick(_ people: [PickedPerson]) { self.people = people }

    public enum Press: Sendable, Hashable {
        /// Already adding, or nobody is picked.
        case ignored
        case offline
        /// Add them one at a time, then `added`.
        case add([String])
    }

    public mutating func send(online: Bool) -> Press {
        guard !busy, !people.isEmpty else { return .ignored }
        guard online else { return .offline }
        busy = true
        return .add(people.map(\.did))
    }

    /// The accounts that went in. Whatever happened the sheet closes and the
    /// picks go; the toast, "" when nobody was added.
    public mutating func added(_ dids: [String], group: String) -> String {
        defer { self = AddMembersState() }
        return Self.toast(dids, of: people, group: group.isEmpty ? "the circle" : group)
    }

    /// Closed: the picks go.
    public mutating func close() { if !busy { people = [] } }

    /// "Mira Okafor is in Crew now.": the one who went in is named, whoever was
    /// picked first.
    static func toast(_ added: [String], of people: [PickedPerson], group: String) -> String {
        guard let first = added.first else { return "" }
        let who = people.first { $0.did == first }?.name ?? ""
        return "\(added.count == 1 ? "\(who.isEmpty ? "A member" : who) is" : "\(added.count) people are") in \(group) now."
    }

    public static func title(_ group: String) -> String { "Add people to \(group.isEmpty ? "the circle" : group)" }
    public static let line = "They can open the circle and everything in it, and join its challenges."
    public static let button = "Add them"
    public static let busyLabel = "Adding"
    public static let offline = "Adding people needs a connection."
}

// MARK: - Naming it

/// Name a circle of yours that has none: making it stopped before its name.
public struct NameGroupState: Sendable, Hashable {
    public private(set) var name: String
    public private(set) var tried = false
    public private(set) var busy = false

    public init(_ name: String = "") { self.name = name }

    public mutating func edit(_ name: String) { self.name = name }

    /// The field's error, once Save was pressed with nothing.
    public var error: String? { tried && JSText.trim(name).isEmpty ? "Give the circle a name." : nil }

    public enum Press: Sendable, Hashable {
        case ignored
        /// Marked: focus goes to the field.
        case fix
        case offline
        case save(String)
    }

    public mutating func save(online: Bool) -> Press {
        guard !busy else { return .ignored }
        let clean = JSText.trim(name)
        guard !clean.isEmpty else {
            tried = true
            return .fix
        }
        guard online else { return .offline }
        busy = true
        return .save(JSText.utf16Prefix(clean, SpacesView.groupNameMax))
    }

    public mutating func done() { busy = false }

    public static let title = "Name the circle"
    public static let button = "Save the name"
    public static let busyLabel = "Saving"
    public static let offline = "Naming it needs a connection."
    public static func savedToast(_ name: String) -> String { "It’s called \(name) now." }
}

private func nonEmpty(_ s: String?) -> String? { s.flatMap { $0.isEmpty ? nil : $0 } }
