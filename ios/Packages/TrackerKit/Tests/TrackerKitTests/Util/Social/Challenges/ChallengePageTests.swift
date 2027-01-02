// A challenge's page in words: `src/screens/challenge/Challenge.jsx`
// (docs/ios/port/13-screens-social-you.md §7.4, §7.6 to §7.8, §7.13, §20.1).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ChallengePageTests {
    typealias P = ChallengePage
    typealias B = GroupsBench

    static let me = B.ME
    static let run = SocialBench.T("number", "run", ["name": "Run", "inputMethod": "value", "unit": "km", "scale": 1], did: me)
    static let place = RepoRecord(uri: "at://\(me)/\(B.NS).challengeParticipant/p", rkey: "p", collection: "\(B.NS).challengeParticipant",
                                  value: ["challenge": .string(B.november.uri), "tracker": .string(run.uri)])
    static let status = GoalStatus(type: "reach", progress: 0.476, current: 47.6, target: 100, unit: "km")
    /// Mira's, 100 km from 1 to 31 October, today the 18th.
    static let october = B.with(B.november, ["name": "100 km in October", "startDate": "2026-10-01T11:00:00.000Z", "endDate": "2026-10-31T12:00:00.000Z"])
    static let over = B.with(october, ["endDate": "2026-10-10T11:00:00.000Z"])
    static let inGroup = B.with(october, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/c1")
    static let inviteOnly = B.with(october, ["allowlist": ["did:plc:mira"]])

    static func row(_ did: String, _ name: String, _ current: Double?) -> RankedRow { RankedRow(id: did, did: did, name: name, current: current, you: did == me) }
    static func board(_ rows: [RankedRow], _ c: ChallengeRef = october, kind: ChallengeBoard.Kind = .public) -> ChallengeBoard {
        ChallengeBoard(kind: kind, ranked: Groups.rankRows(rows, c.challenge), measure: .total, status: status, answered: true)
    }
    static let own = ChallengeBoard(kind: .own, measure: .total, status: status, answered: true)

    static func facts(_ c: ChallengeRef = october, _ board: ChallengeBoard = own, joined: Bool = true, tracker: TrackerRef? = run,
                      own: OwnRecordsState = .known, signedOut: Bool = false, online: Bool = true, live: Bool = false,
                      people: ChallengePeople.Reading.Count = .init(), reason: String = "", kind: String? = "log") -> P.Facts {
        P.Facts(challenge: c, board: board, participation: joined ? place : nil, tracker: joined ? tracker : nil, entries: joined && tracker != nil ? [] : nil,
                ownRecords: own, myDid: signedOut ? nil : me, signedOut: signedOut, online: online, appViewLive: live, people: people, mainReason: reason, mainKind: kind)
    }

    static func figure(_ f: P.Facts, _ viewer: UnitsViewer = B.metric) -> P.Figure { P.figure(f, now: B.NOW, cal: B.cal, locale: B.gb, viewer: viewer) }
    static func notice(_ f: P.Facts) -> P.Notice? { P.notice(f, now: B.NOW, cal: B.cal) }
    static func foot(_ f: P.Facts) -> P.Foot { P.foot(f, now: B.NOW, cal: B.cal) }
    static func standings(_ f: P.Facts, canNote: Bool = false) -> P.StandingsSection {
        P.standings(f, canNote: canNote, hrefFor: { "/profile/\($0)" }, now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
    }
    static func notes(_ f: P.Facts) -> [String] { standings(f).notes }

    // MARK: What it knows

    @Test func whatIsKnown() {
        #expect(!Self.facts().placeUnknown && Self.facts(joined: false, own: .failed).placeUnknown && !Self.facts(own: .failed).placeUnknown)
        #expect(Self.facts(tracker: nil).trackerGone && !Self.facts(tracker: nil, own: .wait).trackerGone, "gone only once your trackers have loaded")
        #expect(!Self.facts().owner && Self.facts(B.with(Self.october, [:], uri: B.autumn.uri)).owner)
        #expect(!Self.facts(Self.inviteOnly).counted && Self.facts(B.with(Self.inviteOnly, ["allowlist": .array([.string(Self.me)])])).counted)
        #expect(Self.facts(B.reading).countsDays && !Self.facts().countsDays)
    }

    /// The board's rows once two are on it, else the count, which knows them
    /// before anyone logs.
    @Test func howManyAreInIt() {
        let two = Self.board([Self.row("a", "A", 1), Self.row("b", "B", 2)])
        #expect(Self.facts(people: .init(count: 6, answered: true)).peopleIn == 6 && Self.facts(Self.october, two).peopleIn == 2 && Self.facts(Self.october, two, people: .init(count: 6)).peopleIn == 6)
        #expect(Self.facts(Self.october, Self.board([Self.row("a", "A", 1)])).peopleIn == nil && Self.facts(people: .init(count: 0, answered: true)).peopleIn == nil)
        // Others, for the owner's edit: nil while nothing can say.
        #expect(Self.facts(people: .init(count: 6, answered: true)).others == nil && Self.facts(live: true, people: .init(count: 6, answered: true)).others == 5)
        #expect(Self.facts(live: true).others == nil && Self.facts(joined: false, live: true, people: .init(count: 0, answered: true)).others == 0)
        let group = Self.board([Self.row("a", "A", 1), Self.row(Self.me, "Alex", 2)], kind: .group)
        #expect(Self.facts(Self.inGroup, group).others == 1)
        var partial = group
        partial.partial = true
        #expect(Self.facts(Self.inGroup, partial).others == nil)
    }

    // MARK: The head

    @Test func yourPlace() {
        let board = Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", 47.6), Self.row("did:plc:sam", "Sam", 12)])
        #expect(Self.figure(Self.facts(Self.october, board)) == .place(rank: "2nd", current: "47.6 km", gap: "4.4 km to 1st"))
        #expect(Self.figure(Self.facts(Self.october, Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", nil)]))) == .place(rank: "2nd", current: "", gap: ""), "nothing read is no figure")
        var days = Self.board([Self.row("did:plc:mira", "Mira", 9), Self.row(Self.me, "Alex", 1)], B.reading)
        days.measure = .days
        #expect(Self.figure(Self.facts(B.reading, days)) == .place(rank: "2nd", current: "1 day", gap: "8 days to 1st"))
    }

    @Test func yourOwnFigure() {
        #expect(Self.figure(Self.facts()) == .own(strong: "47.6", rest: "of 100 km"))
        #expect(Self.figure(Self.facts(joined: false)) == .nothing && Self.figure(Self.facts(tracker: nil)) == .nothing)
        #expect(Self.figure(Self.facts(B.november)) == .nothing, "before it starts nothing of yours counts")
        var loading = Self.own
        loading.loading = true
        #expect(Self.figure(Self.facts(Self.october, loading)) == .loading)
        var stopped = Self.own
        stopped.status?.stopped = ChallengeCountProblem(key: "hr", label: "Heart rate")
        #expect(Self.figure(Self.facts(Self.october, stopped)) == .nothing)
        #expect(P.daysWords(1) == "1 day" && P.daysWords(4.6) == "5 days" && P.daysWords(nil) == "0 days")
    }

    @Test func pace() {
        func pace(_ f: P.Facts) -> String { P.pace(f, now: B.NOW, words: B.words, locale: B.gb, viewer: B.metric) }
        #expect(!pace(Self.facts()).isEmpty && pace(Self.facts()) == ChallengeReadings.paceLine(Self.october.challenge, status: Self.status, lifecycle: .active, now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric))
        #expect(pace(Self.facts(joined: false)).isEmpty && pace(Self.facts(tracker: nil)).isEmpty && pace(Self.facts(Self.over)).isEmpty)
    }

    @Test func more() {
        #expect(P.menuLabel(owner: false, joined: true, report: true) == "More: leave or report the challenge")
        #expect(P.menuLabel(owner: true, joined: true, report: false) == "More: edit, leave or delete the challenge")
        #expect(P.menuLabel(owner: false, joined: false, report: true) == "More: report the challenge" && P.menuLabel(owner: false, joined: false, report: false).isEmpty)
    }

    // MARK: The line over everything, and the foot

    @Test func theLineOverEverything() {
        #expect(Self.notice(Self.facts()) == nil && Self.notice(Self.facts(joined: false)) == nil)
        #expect(Self.notice(Self.facts(Self.inviteOnly, joined: false)) == .line("This challenge is invite only. Its board counts only the people it invites."))
        #expect(Self.notice(Self.facts(Self.inviteOnly, joined: false, signedOut: true)) == .line(P.inviteOnly) && Self.notice(Self.facts(joined: false, signedOut: true)) == nil)
        #expect(Self.notice(Self.facts(kind: "unarchive")) == .line("Run is archived. Unarchive it to log again."))
        #expect(Self.notice(Self.facts(reason: "Your posts count for it.", kind: nil)) == .line("Your posts count for it."))
        #expect(Self.notice(Self.facts(Self.over, reason: "x", kind: nil)) == nil)
        // Your challenges didn't load.
        #expect(Self.notice(Self.facts(joined: false, own: .failed)) == .failed(ReadFailure(
            online: "Couldn’t load your challenges, so whether you’re in this one isn’t known yet.", offline: "Whether you’re in it shows when you’re back online.")))
        let withYou = Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", 47.6)])
        #expect(Self.notice(Self.facts(Self.october, withYou, joined: false, own: .offline)) == .failed(ReadFailure(
            online: "Couldn’t load your challenges, so the tracker you count it with isn’t known yet.", offline: "The tracker you count it with loads when you’re back online.")))
        #expect(Self.notice(Self.facts(joined: false, own: .wait)) == nil && Self.notice(Self.facts(Self.over, joined: false, own: .failed)) == nil)
    }

    @Test func theFoot() {
        #expect(Self.foot(Self.facts()) == P.Foot(main: true, invite: true))
        #expect(Self.foot(Self.facts(joined: false)) == P.Foot(join: .join))
        #expect(Self.foot(Self.facts(tracker: nil)) == P.Foot(join: .again, invite: true) && P.Join.again.label == "Join again")
        #expect(Self.foot(Self.facts(joined: false, own: .wait)).isEmpty, "Join could rewrite a place you hold")
        #expect(Self.foot(Self.facts(joined: false, own: .failed)) == P.Foot(retry: true) && Self.foot(Self.facts(joined: false, own: .offline)).isEmpty)
        #expect(Self.foot(Self.facts(Self.inviteOnly, joined: false)).isEmpty && Self.foot(Self.facts(Self.over)).isEmpty)
        #expect(Self.foot(Self.facts(joined: false, signedOut: true)).isEmpty)
        #expect(Self.foot(Self.facts(kind: nil)) == P.Foot(invite: true) && P.Foot(invite: true).inviteFull && !P.Foot(main: true, invite: true).inviteFull)
        // In a group only its owner adds people, with a connection, even once it is over.
        #expect(Self.foot(Self.facts(Self.inGroup)).invite && !Self.foot(Self.facts(Self.inGroup, online: false)).invite)
        // Nobody but a group's owner may: not in someone else's private group,
        // nor in an Atmosphere Group's space.
        for group in ["at:space/did:plc:mira/app.ethogram.group/3kgrp", "at:space/did:plc:crew/app.ethogram.group/3kcrew"] {
            let made = Self.facts(B.with(Self.october, [:], uri: "\(group)/\(B.ME)/\(B.NS).challenge/c1"))
            #expect(made.owner && made.inSpace && Self.foot(made) == P.Foot(main: true))
        }
    }

    // MARK: Standings

    @Test func aBoardsRows() {
        let rows = Groups.boardRows(Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", 26), Self.row("did:plc:x", "", nil)]).ranked,
                                    Self.october.challenge, hrefFor: { did, _ in "/profile/\(did)" }, locale: B.gb, viewer: B.metric)
        // A figure that couldn't be read is blank, with no bar.
        #expect(rows.map(\.name) == ["Mira", "You", "A member"] && rows.map(\.value) == ["52.0", "26.0", ""] && rows.map(\.fraction) == [1, 0.5, nil])
        #expect(rows.map(\.href) == ["/profile/did:plc:mira", nil, "/profile/did:plc:x"] && rows.map(\.rank) == [1, 2, 3])
        // Least wins: the bars measure how close to the least.
        let least = B.with(Self.october, ["goal": ["type": "limit", "basis": "value", "aggregation": "sum", "direction": "decrease", "targetValue": 1000]])
        let few = Groups.boardRows(Self.board([Self.row("a", "A", 10), Self.row("b", "B", 40)], least).ranked, least.challenge, locale: B.gb, viewer: B.metric)
        #expect(few.map(\.name) == ["A", "B"] && few.map(\.fraction) == [1, 0.25] && few.allSatisfy { $0.href == nil })
    }

    @Test func standingsWithABoard() {
        let two = Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", 26)])
        let shown = Self.standings(Self.facts(Self.october, two))
        #expect(shown.rows.count == 2 && shown.unit == "km" && shown.own == nil && shown.privacy == nil)
        #expect(shown.notes == ["Totals in km, from each person’s tracker for this challenge."])
        var partial = Self.board([Self.row("did:plc:mira", "Mira", 52), Self.row(Self.me, "Alex", 26)], Self.inGroup, kind: .group)
        partial.partial = true
        let group = Self.standings(Self.facts(Self.inGroup, partial), canNote: true)
        #expect(group.notes.last == "Some members’ hosts didn’t answer, so someone may be missing.")
        #expect(group.privacy == "Only the circle’s members can see these standings and notes." && Self.standings(Self.facts(Self.inGroup, partial)).privacy == "Only the circle’s members can see these standings.")
        let out = B.with(Self.inviteOnly, [:])
        #expect(Self.notes(Self.facts(out, two)).last == "It counts only the people it invites, so the board leaves you out.")
        var stopped = two
        stopped.status?.stopped = ChallengeCountProblem(key: "hr", label: "Heart rate")
        #expect(Self.notes(Self.facts(Self.october, stopped)).last == "Heart rate is private now, so Run doesn’t count here. Join again to count with another.")
        #expect(Self.notes(Self.facts(Self.over, stopped)).last == "Heart rate is private now, so Run doesn’t count here.")
    }

    @Test func standingsWithNoBoard() {
        let mine = Self.standings(Self.facts())
        #expect(mine.own?.strong == "47.6" && mine.own?.rest == "of 100 km" && mine.rows.isEmpty)
        #expect(mine.notes == ["Everyone’s standings show here once they’re online. Until then this is your own figure, from Run."])
        #expect(Self.notes(Self.facts(joined: false)) == ["Everyone’s standings show here once they’re online."])
        #expect(Self.notes(Self.facts(live: true)) == ["Nobody else has logged anything for it yet."] && Self.notes(Self.facts(joined: false, live: true)) == ["Nobody has logged anything for it yet."])
        #expect(Self.notes(Self.facts(B.november)) == ["The standings start when the challenge does."] && Self.standings(Self.facts(B.november)).own == nil)
        #expect(Self.notes(Self.facts(tracker: nil)) == ["The tracker you counted it with is gone, so nothing counts for you now. Join again to count with another."])
        #expect(Self.notes(Self.facts(Self.inviteOnly)) == ["It counts only the people it invites, so its board leaves you out."])
        #expect(Self.notes(Self.facts(Self.inGroup)) == ["Nobody has joined yet."])
        var loading = Self.own
        loading.loading = true
        #expect(Self.standings(Self.facts(Self.october, loading)).loading && Self.notes(Self.facts(Self.october, loading)).isEmpty)
    }

    /// A read that failed says so in place of a note, with your own figure's source.
    @Test func standingsThatFailed() {
        var failed = Self.own
        failed.failed = true
        failed.answered = false
        let people = ChallengePeople.Reading.Count(failed: true)
        let mine = Self.standings(Self.facts(Self.october, failed, people: people))
        #expect(mine.trouble == ReadFailure(online: "Couldn’t load everyone’s standings. This is your own figure, from Run.",
                                            offline: "Everyone’s standings need a connection. This is your own figure, from Run."))
        #expect(mine.notes.isEmpty && mine.countFailed == nil && mine.own != nil, "one line says it")
        #expect(Self.standings(Self.facts(Self.october, failed, joined: false)).trouble == ReadFailure(online: "Couldn’t load everyone’s standings.", offline: "Everyone’s standings need a connection."))
        #expect(Self.standings(Self.facts(Self.inGroup, failed)).trouble == ReadFailure(online: "Couldn’t load the circle’s standings.", offline: "The circle’s standings need a connection."))
        #expect(Self.standings(Self.facts(Self.inviteOnly, failed)).trouble == nil)
        // Only the count failed.
        #expect(Self.standings(Self.facts(people: people)).countFailed == ReadFailure(online: "Couldn’t load how many people are in it.", offline: "How many people are in it shows when you’re back online."))
    }

    // MARK: The notes

    /// `Challenge.jsx`' `canNote` and `noteLine`, `Notes.jsx`' line under the
    /// field.
    @Test func whoWritesANote() {
        func notes(_ f: P.Facts) -> P.NotesSection { P.notes(f, now: B.NOW, cal: B.cal) }
        let open = "Notes are public, like the challenge."
        #expect(notes(Self.facts()) == .init(canPost: true, fieldNote: open, line: ""))
        #expect(notes(Self.facts(B.with(Self.october, [:], uri: B.autumn.uri), joined: false)).canPost, "whoever made it")
        #expect(notes(Self.facts(online: false)).fieldNote == "\(open) Yours goes when you’re back online.")
        #expect(notes(Self.facts(Self.inGroup)).fieldNote != open)

        // Anyone else reads them, and is told how to write one while they can join.
        #expect(notes(Self.facts(joined: false)) == .init(canPost: false, fieldNote: open, line: "Join it to add a note."))
        for shut in [Self.facts(joined: false, signedOut: true), Self.facts(joined: false, own: .failed), Self.facts(Self.over, joined: false),
                     Self.facts(Self.inviteOnly, joined: false)] {
            #expect(!notes(shut).canPost && notes(shut).line.isEmpty)
        }
        #expect(P.noteMenu("Mira") == "More: Mira’s note")
    }

    // MARK: Leaving, deleting, and one that can't be shown

    @Test func leaving() {
        let kept = P.leave(Self.facts(), LeaveModel(copy: false, entries: 0), dropCopy: true)
        #expect(kept.ask == P.Ask(title: "Leave 100 km in October?", message: "You come off the board. Run and everything in it stay yours.", keep: "Stay in", go: "Leave", busy: "Leaving"))
        #expect(!kept.offersCopy && !kept.deletesCopy && kept.toast == "You left 100 km in October. Run and everything in it stay yours.")
        let copy = LeaveModel(copy: true, entries: 12, label: "Delete the copy too")
        let drops = P.leave(Self.facts(), copy, dropCopy: true)
        #expect(drops.ask.message == "You come off the board, and the copy made for it is deleted with everything logged in it. That can’t be undone." && drops.ask.go == "Leave and delete")
        #expect(drops.offersCopy && drops.deletesCopy && drops.toast == "You left 100 km in October. Your copy is deleted.")
        #expect(!P.leave(Self.facts(), copy, dropCopy: false).deletesCopy)
        let gone = P.leave(Self.facts(B.with(Self.october, ["name": ""]), tracker: nil), copy, dropCopy: true)
        #expect(gone.ask.title == "Leave this challenge?" && gone.ask.message == "You come off the board and it leaves your list." && !gone.offersCopy && !gone.deletesCopy && gone.toast == "You left the challenge.")
    }

    @Test func deleting() {
        let named = P.delete(Self.october.challenge), bare = P.delete(ChallengeValue(raw: [:]))
        #expect(named.ask == P.Ask(title: "Delete 100 km in October?", message: "It goes for everyone. The trackers people joined with stay theirs.", keep: "Keep it", go: "Delete", busy: "Deleting"))
        #expect(named.toast == "100 km in October is deleted." && bare.ask.title == "Delete this challenge?" && bare.toast == "The challenge is deleted.")
    }

    @Test func oneThatCantBeShown() {
        func shown(_ missing: Bool, members: Bool = false, joined: Bool = false, signedOut: Bool = false, online: Bool = true) -> P.Unavailable {
            P.unavailable(missing: missing, members: members, joined: joined, signedOut: signedOut, online: online)
        }
        #expect(shown(true) == P.Unavailable(title: "This challenge is gone", line: "It may have been deleted, or it is in a group or circle you are not in.", actions: [.groups], undoes: false))
        #expect(shown(true, joined: true).actions == [.remove] && !shown(true, joined: true).undoes)
        #expect(shown(false) == P.Unavailable(title: "This challenge can’t be reached", line: "Its host didn’t answer. It may load if you try again.", actions: [.retry], undoes: true))
        #expect(shown(false, joined: true).line == "Its host didn’t answer. Try again, or take it off your list if it doesn’t come back." && shown(false, joined: true).actions == [.retry, .remove])
        #expect(shown(false, online: false) == P.Unavailable(title: "This challenge isn’t on this device yet", line: "It needs a connection to load. It opens once you are back online.", actions: [.groups], undoes: true))
        #expect(shown(false, joined: true, online: false).line == "It needs a connection to load. You can still take it off your list." && shown(false, joined: true, online: false).actions == [.remove])
        // A visitor: nothing of theirs to clear, and the landing is the way on.
        #expect(shown(true, joined: true, signedOut: true) == P.Unavailable(title: "This challenge is gone", line: "It may have been deleted, or the link is wrong.", actions: [.home], undoes: false))
        #expect(shown(false, signedOut: true, online: false).title == "This challenge needs a connection" && shown(false, signedOut: true, online: false).line == "It opens once you’re back online.")
        #expect(shown(false, members: true, signedOut: true).title == "This challenge can’t be shown" && shown(false, members: true, signedOut: true).line == SpacesView.remoteSpaceWhy(.signedOut))
    }
}
