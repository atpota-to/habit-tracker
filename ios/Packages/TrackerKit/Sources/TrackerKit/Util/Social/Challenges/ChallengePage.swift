// A challenge's page in words (docs/ios/port/13-screens-social-you.md §7.4,
// §7.6 to §7.8, §7.13; `src/screens/challenge/Challenge.jsx`): what the head
// prints for you, what Standings says over an empty, partial or failed board,
// which buttons the foot has, and the questions before leaving and deleting.
//
// NOTHING OF YOURS UNTIL IT IS KNOWN. That you aren't in a challenge is proven
// only by your own records having loaded (`placeUnknown`): until then Join
// stays away (it would rewrite your place), and a failed load says so with Try
// again in Join's place. An empty public board is the truth only when the
// AppView is known to be up.
//
// A TRACKER THAT STOPPED COUNTING (its counted column went private) is treated
// as one that is gone: no figure of yours, no log action, Join again. The line
// that says why is Standings', once.

import Foundation

/// A read that failed, as its line says it: online with Try again, offline
/// with what brings it back.
public struct ReadFailure: Sendable, Hashable {
    public var online: String
    public var offline: String

    public init(online: String, offline: String) {
        self.online = online
        self.offline = offline
    }
}

public enum ChallengePage {
    // MARK: What the page knows

    /// Everything the page reads its words from.
    public struct Facts: Sendable {
        public var challenge: ChallengeRef
        /// In an Atmosphere Group's space, not a circle's.
        public var inAtGroup: Bool
        public var board: ChallengeBoard
        /// Your place in it, from your own records.
        public var participation: ParticipantRef?
        /// The tracker you count it with, if this device has it.
        public var tracker: TrackerRef?
        /// Its entries; nil with no tracker.
        public var entries: [EntryRef]?
        public var ownRecords: OwnRecordsState
        public var myDid: String?
        public var signedOut: Bool
        public var online: Bool
        /// The AppView has answered with something this session.
        public var appViewLive: Bool
        /// How many are in it, and whether that read failed.
        public var people: ChallengePeople.Reading.Count
        /// What stops the tracker's own main action, or `''`.
        public var mainReason: String
        /// The kind of the tracker's main action, nil with none.
        public var mainKind: String?

        public init(challenge: ChallengeRef, inAtGroup: Bool = false, board: ChallengeBoard, participation: ParticipantRef? = nil,
                    tracker: TrackerRef? = nil, entries: [EntryRef]? = nil, ownRecords: OwnRecordsState, myDid: String?,
                    signedOut: Bool = false, online: Bool = true, appViewLive: Bool = false,
                    people: ChallengePeople.Reading.Count = .init(), mainReason: String = "", mainKind: String? = nil) {
            self.challenge = challenge
            self.inAtGroup = inAtGroup
            self.board = board
            self.participation = participation
            self.tracker = tracker
            self.entries = entries
            self.ownRecords = ownRecords
            self.myDid = myDid
            self.signedOut = signedOut
            self.online = online
            self.appViewLive = appViewLive
            self.people = people
            self.mainReason = mainReason
            self.mainKind = mainKind
        }

        public var value: ChallengeValue { challenge.challenge }
        public var inSpace: Bool { challenge.spaceURI != nil }
        /// Which shared space it is in; nil for none.
        public var kind: GroupKind? { inAtGroup ? .group : inSpace ? .circle : nil }
        /// In a circle on your own account. Who is in anyone else's is
        /// theirs to say, and an Atmosphere Group takes people in on its own page.
        public var inYourGroup: Bool { SpaceURI.parse(challenge.spaceURI).map { JSText.utf8Equal($0.authority, myDid ?? "") } ?? false }
        public var joined: Bool { participation != nil }
        /// Not in it as far as this device knows, which proves nothing yet.
        public var placeUnknown: Bool { !joined && ownRecords != .known }
        /// The tracker you counted it with was deleted.
        public var trackerGone: Bool { joined && tracker == nil && ownRecords == .known }
        /// You made it.
        public var owner: Bool { Permalinks.splitAtUri(challenge.uri)?.did == myDid && myDid != nil }
        /// A public one that names who it counts, without you.
        public var counted: Bool { !Groups.notInvited(challenge, viewerDid: myDid) }
        /// Why your tracker stopped counting; `''` when it hasn't.
        public var stopped: String {
            joined && tracker != nil ? Challenge.stoppedWords(board.status, trackerName: Analytics.truthyString(tracker?.value["name"])) : ""
        }
        /// A streak, or a board of days logged, counts days and never the
        /// template's unit.
        public var countsDays: Bool {
            board.measure == .days || Units.isString(value.raw["goal"]?.objectValue?["type"], "streak")
        }
        /// "Run", or "Your tracker" with no name.
        public var trackerName: String { Analytics.truthyString(tracker?.value["name"]) ?? "Your tracker" }
        /// The same inside a sentence.
        var fromTracker: String { Analytics.truthyString(tracker?.value["name"]) ?? "your tracker" }
        /// How many are in it, for the head: the board's rows once two are on
        /// it, else the count, which knows them before anyone logs.
        public var peopleIn: Int? {
            let n = max(board.ranked.count > 1 ? board.ranked.count : 0, people.count ?? 0)
            return n > 0 ? n : nil
        }
        /// How many others are in it, for the owner's edit; nil while neither
        /// the board (a group) nor a live AppView can say.
        public var others: Int? {
            if inSpace { return board.loading || board.failed || board.partial ? nil : board.ranked.count { !$0.you } }
            guard appViewLive, people.answered else { return nil }
            return ChallengeEdit.othersJoined(people.count.map(Double.init), ownerIn: joined)
        }
    }

    /// "1 day", "5 days": a figure counted in days.
    public static func daysWords(_ n: Double?) -> String {
        let days = n.flatMap { $0.isFinite ? jsRound($0) : nil } ?? 0
        return "\(jsNumberString(days)) \(days == 1 ? "day" : "days")"
    }

    // MARK: The head

    /// Your figure in the head.
    public enum Figure: Sendable, Hashable {
        /// Not in it, before it starts, or nothing of yours counts.
        case nothing
        /// The board is still being read: the rank's shape holds the place.
        case loading
        /// "3rd", beside "47.6 km" over "4.4 km to 2nd".
        case place(rank: String, current: String, gap: String)
        /// "47.6" "of 100 km".
        case own(strong: String, rest: String)
    }

    public static func figure(_ f: Facts, now: Date, cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> Figure {
        let v = f.value, ranked = f.board.ranked
        if !f.stopped.isEmpty { return .nothing }
        if ranked.count > 1, let you = f.board.you {
            let unit = f.countsDays ? "" : Groups.challengeUnit(v, viewer: viewer)
            let own = Groups.fmtFor(v, kind: "reach", locale: locale, viewer: viewer)
            let days = f.countsDays
            func fmt(_ n: Double?) -> String { days ? daysWords(n) : own(n) }
            // A figure that couldn't be read is left out.
            let known = you.current.flatMap { $0.isFinite ? $0 : nil }
            let current = known.map { "\(fmt($0))\(unit.isEmpty ? "" : " \(unit)")" } ?? ""
            return .place(rank: Groups.ordinal(Double(you.rank)), current: current,
                          gap: Groups.gapWords(ranked, v, fmt: fmt, unit: unit, locale: locale, viewer: viewer))
        }
        guard f.joined, !f.trackerGone, Groups.phaseOf(v, now: now, cal: cal) != .upcoming else { return .nothing }
        // Your own figure would turn into a rank a moment later.
        if f.board.loading, ranked.isEmpty { return .loading }
        let mine = Groups.standingFor(v: v, status: f.board.status, entries: f.entries, now: now, cal: cal, locale: locale, viewer: viewer)
        return mine.map { .own(strong: $0.strong, rest: $0.rest) } ?? .nothing
    }

    /// Your pace toward its target while it runs, with you in it and counting;
    /// `''` for anything that isn't a total counting up.
    public static func pace(_ f: Facts, now: Date, words: DateWords, locale: Locale, viewer: UnitsViewer) -> String {
        guard f.joined, !f.trackerGone, f.stopped.isEmpty, !f.countsDays else { return "" }
        let phase = ChallengeLifecycle(Groups.phaseOf(f.value, now: now, cal: words.cal))
        return ChallengeReadings.paceLine(f.value, status: f.board.status, lifecycle: phase, now: now, cal: words.cal,
                                          locale: locale, viewer: viewer)
    }

    /// More's label, naming every choice behind it: "More: leave or report the
    /// challenge". `''` with nothing in it.
    public static func menuLabel(owner: Bool, joined: Bool, report: Bool) -> String {
        let words = [owner ? "edit" : nil, joined ? "leave" : nil, owner ? "delete" : nil, report ? "report" : nil].compactMap(\.self)
        return words.isEmpty ? "" : "More: \(JSFormat.orWords(words)) the challenge"
    }

    // MARK: The line over everything

    /// What the page says before the standings.
    public enum Notice: Sendable, Hashable {
        case line(String)
        /// Your challenges didn't load. The foot has the Try again.
        case failed(ReadFailure)
    }

    public static let inviteOnly = "This challenge is invite only. Its board counts only the people it invites."

    public static func notice(_ f: Facts, now: Date, cal: JSCalendar) -> Notice? {
        let open = Groups.joinable(f.value, now: now, cal: cal)
        // A visitor is told only that it is invite only: signing in may not let them in.
        if f.signedOut { return open && !f.counted ? .line(inviteOnly) : nil }
        if f.placeUnknown {
            guard Groups.phaseOf(f.value, now: now, cal: cal) != .ended, f.ownRecords == .failed || f.ownRecords == .offline else {
                return nil
            }
            // A row that is you proves you're in it: then only the tracker is unknown.
            return .failed(f.board.you != nil
                ? ReadFailure(online: "Couldn’t load your challenges, so the tracker you count it with isn’t known yet.",
                              offline: "The tracker you count it with loads when you’re back online.")
                : ReadFailure(online: "Couldn’t load your challenges, so whether you’re in this one isn’t known yet.",
                              offline: "Whether you’re in it shows when you’re back online."))
        }
        if wantsMain(f, now: now, cal: cal) {
            if f.mainKind == "unarchive" { return .line("\(f.trackerName) is archived. Unarchive it to log again.") }
            if f.mainKind == nil, !f.mainReason.isEmpty, f.tracker?.overLimit == nil { return .line(f.mainReason) }
        }
        return !f.joined && open && !f.counted ? .line(inviteOnly) : nil
    }

    // MARK: The foot

    public enum Join: String, Sendable {
        case join, again
        public var label: String { self == .again ? "Join again" : "Join" }
    }

    public struct Foot: Sendable, Hashable {
        /// The tracker's own main action is there.
        public var main: Bool
        public var join: Join?
        public var invite: Bool
        /// Your challenges didn't load: the store's own load again, where Join would be.
        public var retry: Bool

        public init(main: Bool = false, join: Join? = nil, invite: Bool = false, retry: Bool = false) {
            self.main = main
            self.join = join
            self.invite = invite
            self.retry = retry
        }

        public var isEmpty: Bool { !main && join == nil && !invite && !retry }
        /// Alone, Invite takes the whole width.
        public var inviteFull: Bool { !main && join == nil && !retry }
    }

    /// Whether the tracker's main action is worked out at all: joined with one
    /// that counts, in a challenge that isn't over.
    public static func wantsMain(_ f: Facts, now: Date, cal: JSCalendar) -> Bool {
        f.joined && f.tracker != nil && f.stopped.isEmpty && Groups.phaseOf(f.value, now: now, cal: cal) != .ended
    }

    public static func foot(_ f: Facts, now: Date, cal: JSCalendar) -> Foot {
        guard !f.signedOut else { return Foot() }
        let ended = Groups.phaseOf(f.value, now: now, cal: cal) == .ended
        var join: Join?
        if !f.placeUnknown, Groups.joinable(f.value, now: now, cal: cal), f.counted {
            join = !f.joined ? .join : f.trackerGone || !f.stopped.isEmpty ? .again : nil
        }
        return Foot(main: f.mainKind != nil && wantsMain(f, now: now, cal: cal), join: join,
                    // The web offers it to whoever made the challenge, in any group.
                    invite: f.inSpace ? f.owner && f.inYourGroup && f.online : !ended && (f.joined || f.owner),
                    retry: f.placeUnknown && f.ownRecords == .failed && !ended)
    }

    // MARK: Standings

    public struct StandingsSection: Sendable, Hashable {
        /// Nothing read yet, and nothing failed.
        public var loading: Bool
        public var rows: [GroupBoardRow]
        /// The figures' unit; "" for time and for days.
        public var unit: String
        /// Your own figure, where there is no board.
        public var own: Groups.Standing?
        /// The read that failed, in place of the notes.
        public var trouble: ReadFailure?
        public var notes: [String]
        /// How many are in it couldn't be read, so the head can't say.
        public var countFailed: ReadFailure?
        /// In a group: who can see this.
        public var privacy: String?

        public init(loading: Bool = false, rows: [GroupBoardRow] = [], unit: String = "", own: Groups.Standing? = nil,
                    trouble: ReadFailure? = nil, notes: [String] = [], countFailed: ReadFailure? = nil, privacy: String? = nil) {
            self.loading = loading
            self.rows = rows
            self.unit = unit
            self.own = own
            self.trouble = trouble
            self.notes = notes
            self.countFailed = countFailed
            self.privacy = privacy
        }
    }

    /// Your tracker takes no log past the free limit (D-43): said here, where
    /// the foot offers Support the app.
    private static func readOnly(_ f: Facts, now: Date, cal: JSCalendar) -> String? {
        guard wantsMain(f, now: now, cal: cal), let t = f.tracker, !t.tracker.isArchived, let limit = t.overLimit else { return nil }
        return LimitsWords.readOnly(limit, name: t.value["name"]?.stringValue)
    }

    /// The Standings section. `canNote`: you can leave notes on it.
    public static func standings(_ f: Facts, canNote: Bool = false, hrefFor: ((String) -> String?)? = nil, now: Date,
                                 cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> StandingsSection {
        var out = figures(f, canNote: canNote, hrefFor: hrefFor, now: now, cal: cal, locale: locale, viewer: viewer)
        if !out.loading, let words = readOnly(f, now: now, cal: cal) { out.notes.insert(words, at: 0) }
        return out
    }

    private static func figures(_ f: Facts, canNote: Bool, hrefFor: ((String) -> String?)?, now: Date,
                                cal: JSCalendar, locale: Locale, viewer: UnitsViewer) -> StandingsSection {
        let v = f.value, board = f.board, days = board.measure == .days
        let upcoming = Groups.phaseOf(v, now: now, cal: cal) == .upcoming
        var out = StandingsSection(unit: f.countsDays ? "" : Groups.challengeUnit(v, viewer: viewer))
        if f.inSpace {
            out.privacy = "Only the \((f.kind ?? .circle).word)’s members can see these standings\(canNote ? " and notes" : "")."
        }
        if board.loading, board.ranked.isEmpty, !board.failed {
            out.loading = true
            return out
        }
        // The head's "6 people" is the count's alone while the board has one row or none.
        if f.people.failed, !f.inSpace, board.ranked.count <= 1 {
            out.countFailed = ReadFailure(online: "Couldn’t load how many people are in it.",
                                          offline: "How many people are in it shows when you’re back online.")
        }
        let stopped = f.stopped, uncounted = f.joined && !f.counted
        let again = foot(f, now: now, cal: cal).join == .again
        let stoppedLine = stopped.isEmpty || !again ? stopped : "\(stopped) Join again to count with another."
        if !board.ranked.isEmpty {
            out.rows = Groups.boardRows(board.ranked, v, days: days, hrefFor: hrefFor.map { href in { did, _ in href(did) } },
                                        locale: locale, viewer: viewer)
            out.notes = [Groups.boardNote(v, days: days, viewer: viewer)]
            if board.partial { out.notes.append("Some members’ hosts didn’t answer, so someone may be missing.") }
            if uncounted { out.notes.append("It counts only the people it invites, so the board leaves you out.") }
            if !stoppedLine.isEmpty { out.notes.append(stoppedLine) }
            return out
        }
        // Before it starts nothing of yours counts, and a tracker that stopped has no figure.
        let nothingCounts = f.trackerGone || !stopped.isEmpty
        if !nothingCounts, !upcoming {
            let mine = Groups.standingFor(v: v, status: board.status, entries: f.entries, now: now, cal: cal, locale: locale, viewer: viewer)
            if f.joined { out.own = mine }
            out.trouble = failure(f)
            if out.trouble != nil {
                out.countFailed = nil
                return out
            }
            out.notes = [note(f, upcoming: false, stoppedLine: stoppedLine, standing: mine != nil)]
            return out
        }
        out.notes = [note(f, upcoming: upcoming, stoppedLine: stoppedLine, standing: false)]
        return out
    }

    private static func failure(_ f: Facts) -> ReadFailure? {
        guard f.board.failed else { return nil }
        if f.inSpace {
            let word = (f.kind ?? .circle).word
            return ReadFailure(online: "Couldn’t load the \(word)’s standings.", offline: "The \(word)’s standings need a connection.")
        }
        if f.joined, !f.counted { return nil }
        let online = "Couldn’t load everyone’s standings.", offline = "Everyone’s standings need a connection."
        guard f.joined else { return ReadFailure(online: online, offline: offline) }
        let own = " This is your own figure, from \(f.fromTracker)."
        return ReadFailure(online: online + own, offline: offline + own)
    }

    private static func note(_ f: Facts, upcoming: Bool, stoppedLine: String, standing: Bool) -> String {
        let soon = "The standings start when the challenge does."
        if f.trackerGone { return "The tracker you counted it with is gone, so nothing counts for you now. Join again to count with another." }
        if !stoppedLine.isEmpty { return stoppedLine }
        if f.inSpace { return upcoming ? soon : "Nobody has joined yet." }
        if f.joined, !f.counted { return "It counts only the people it invites, so its board leaves you out." }
        if upcoming { return soon }
        // Its own read answered and the AppView is known to be up: its board
        // only has people who logged inside the window.
        if f.appViewLive, f.board.answered, f.board.measure != nil {
            return f.joined && standing ? "Nobody else has logged anything for it yet." : "Nobody has logged anything for it yet."
        }
        let later = "Everyone’s standings show here once they’re online."
        return f.joined ? "\(later) Until then this is your own figure, from \(f.fromTracker)." : later
    }

    // MARK: Leaving and deleting

    /// A question before something that can't be taken back.
    public struct Ask: Sendable, Hashable {
        public var title: String
        public var message: String
        public var keep: String
        public var go: String
        public var busy: String

        public init(title: String, message: String, keep: String, go: String, busy: String) {
            self.title = title
            self.message = message
            self.keep = keep
            self.go = go
            self.busy = busy
        }
    }

    /// Leave, with what it says once done. `leaving.copy` offers the checkbox
    /// (`leaving.label`, `leaving.note`) unless the tracker is gone; `dropCopy`
    /// is whether it is ticked.
    public struct Leave: Sendable, Hashable {
        public var ask: Ask
        public var offersCopy: Bool
        /// The copy made for it goes too.
        public var deletesCopy: Bool
        public var toast: String

        public init(ask: Ask, offersCopy: Bool, deletesCopy: Bool, toast: String) {
            self.ask = ask
            self.offersCopy = offersCopy
            self.deletesCopy = deletesCopy
            self.toast = toast
        }
    }

    public static func leave(_ f: Facts, _ leaving: LeaveModel, dropCopy: Bool) -> Leave {
        let name = Analytics.truthyString(f.value.raw["name"])
        let drops = leaving.copy && dropCopy
        let message = f.trackerGone ? "You come off the board and it leaves your list."
            : drops ? "You come off the board, and the copy made for it is deleted with everything logged in it. That can’t be undone."
            : "You come off the board. \(f.trackerName) and everything in it stay yours."
        let left = "You left \(name ?? "the challenge")."
        let toast = f.trackerGone ? left
            : drops && f.tracker != nil ? "\(left) Your copy is deleted." : "\(left) \(f.trackerName) and everything in it stay yours."
        return Leave(ask: Ask(title: "Leave \(name ?? "this challenge")?", message: message, keep: "Stay in",
                              go: drops ? "Leave and delete" : "Leave", busy: "Leaving"),
                     offersCopy: leaving.copy && !f.trackerGone, deletesCopy: drops && f.tracker != nil, toast: toast)
    }

    public static func delete(_ v: ChallengeValue) -> (ask: Ask, toast: String) {
        let name = Analytics.truthyString(v.raw["name"])
        return (Ask(title: "Delete \(name ?? "this challenge")?",
                    message: "It goes for everyone. The trackers people joined with stay theirs.", keep: "Keep it", go: "Delete",
                    busy: "Deleting"),
                "\(name ?? "The challenge") is deleted.")
    }

    // MARK: One that can't be shown

    /// Why a challenge can't be shown, and the ways on from it.
    public struct Unavailable: Sendable, Hashable {
        public enum Action: Sendable, Hashable {
            /// Read it again.
            case retry
            /// Clear your own place in it.
            case remove
            /// On to Groups and challenges.
            case groups
            /// A visitor's way on: the landing.
            case home
        }

        public var title: String
        public var line: String
        public var actions: [Action]
        /// Clearing your place can be taken back: it may come back.
        public var undoes: Bool

        public init(title: String, line: String, actions: [Action], undoes: Bool) {
            self.title = title
            self.line = line
            self.actions = actions
            self.undoes = undoes
        }
    }

    /// `missing`: read, and not there. `members`: in a group's space, opened by
    /// a visitor. `joined`: you hold a place in it.
    public static func unavailable(missing: Bool, members: Bool = false, joined: Bool, signedOut: Bool, online: Bool) -> Unavailable {
        let joined = joined && !signedOut, gone = missing || members
        let title = members ? "This challenge can’t be shown"
            : gone ? "This challenge is gone"
            : online ? "This challenge can’t be reached"
            : signedOut ? "This challenge needs a connection" : "This challenge isn’t on this device yet"
        let line: String
        if members {
            line = SpacesView.remoteSpaceWhy(.signedOut)
        } else if gone {
            line = signedOut ? "It may have been deleted, or the link is wrong." : "It may have been deleted, or it is in a group or circle you are not in."
        } else if online {
            line = joined ? "Its host didn’t answer. Try again, or take it off your list if it doesn’t come back."
                : "Its host didn’t answer. It may load if you try again."
        } else if joined {
            line = "It needs a connection to load. You can still take it off your list."
        } else {
            line = signedOut ? "It opens once you’re back online." : "It needs a connection to load. It opens once you are back online."
        }
        let actions: [Unavailable.Action] = !gone && online ? (joined ? [.retry, .remove] : [.retry])
            : joined ? [.remove] : signedOut ? [.home] : [.groups]
        return Unavailable(title: title, line: line, actions: actions, undoes: !gone)
    }

    public static let removeLabel = "Remove it from your list"
    public static let removeBusy = "Removing"
    public static let removedToast = "It’s off your list."

    // MARK: The notes

    /// What the notes section offers, apart from the notes themselves.
    public struct NotesSection: Sendable, Hashable {
        /// You are in it, or made it: the field is there.
        public var canPost: Bool
        /// Under the field: who can see a note, and what waits offline.
        public var fieldNote: String
        /// In the field's place: how to get one. `""` where there is no way.
        public var line: String
    }

    public static func notes(_ f: Facts, now: Date, cal: JSCalendar) -> NotesSection {
        let canPost = !f.signedOut && (f.joined || f.owner)
        let privacy = GroupsNotes.notesPrivacy(visibility: f.value.raw["visibility"]?.stringValue, space: f.inSpace)
        let asks = !canPost && !f.signedOut && !f.placeUnknown && Groups.joinable(f.value, now: now, cal: cal) && f.counted
        return NotesSection(
            canPost: canPost,
            fieldNote: [privacy, f.online ? "" : "Yours goes when you’re back online."].filter { !$0.isEmpty }.joined(separator: " "),
            line: asks ? "Join it to add a note." : "")
    }

    public static let notesLoading = "Loading the notes"
    public static let notesFailed = ReadFailure(online: "Couldn’t load the notes.", offline: "The notes load when you’re back online.")
    public static let noteField = "Add a note"
    public static let notePost = "Post"
    public static let noteReport = "Report this note"

    /// More on someone else's note: "More: Mira’s note".
    public static func noteMenu(_ who: String) -> String { "More: \(who)’s note" }
}
