// A private group's page and Groups' own rows in words:
// `src/screens/groups/GroupPage.jsx`, `Groups.jsx`
// (docs/ios/port/13-screens-social-you.md §6.4, §6.6).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct GroupPageTests {
    typealias G = GroupPage
    typealias B = GroupsBench

    static let inGroup = B.with(B.autumn, [:], uri: "\(B.GROUP)/\(B.ME)/\(B.NS).challenge/c1")
    static let over = B.with(inGroup, ["endDate": "2026-10-10T11:00:00.000Z"])
    static let mira = PickedPerson(did: "did:plc:mira", handle: "mira.test", displayName: "Mira Okafor")
    static let sam = PickedPerson(did: "did:plc:sam", handle: "sam.test", displayName: "")

    static func ranked(_ rows: [(String, String, Double?)]) -> [RankedRow] {
        Groups.rankRows(rows.map { RankedRow(id: $0.0, did: $0.0, name: $0.1, current: $0.2, you: $0.0 == B.ME) }, inGroup.challenge)
    }
    static func foot(_ rows: [(String, String, Double?)], _ c: ChallengeRef = inGroup, loading: Bool = false, failed: Bool = false, partial: Bool = false,
                     asked: Bool = false) -> G.Foot {
        G.foot(c.challenge, ranked: ranked(rows), loading: loading, failed: failed, partial: partial, asked: asked, hrefFor: { did, _ in "/profile/\(did)" },
               now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
    }

    // MARK: The head

    @Test func whatItIsCalled() {
        #expect(G.name("Crew km") == "Crew km" && G.name("", descriptor: "Climbers") == "Climbers" && G.name("", descriptor: "") == "A private group")
        #expect(G.kicker(members: 4) == "Private group · 4 members" && G.kicker(members: 1) == "Private group · 1 member")
        #expect(G.kicker(members: nil) == "Private group" && G.kicker(members: 0) == "Private group")
    }

    /// Only its owner names it, and only once their own folder in it could have
    /// been read.
    @Test func nameItIsOffered() {
        #expect(G.unnamed(owner: true, label: "", descriptor: nil, storeReady: true) && G.unnamed(owner: true, label: "", descriptor: "", storeReady: true))
        #expect(!G.unnamed(owner: false, label: "", descriptor: nil, storeReady: true) && !G.unnamed(owner: true, label: "", descriptor: nil, storeReady: false))
        #expect(!G.unnamed(owner: true, label: "Crew", descriptor: nil, storeReady: true) && !G.unnamed(owner: true, label: "", descriptor: "Crew", storeReady: true))
    }

    @Test func aGroupThatIsntYours() {
        #expect(G.missingTitle(waiting: true) == "A private group" && G.missingTitle(waiting: false) == "This group isn’t open to you")
        #expect(G.missing.title == "It isn’t one of your groups" && G.missing.text == "It may have been deleted, or you were taken out of it.")
    }

    // MARK: A challenge's standings

    @Test func theStandings() throws {
        guard case .board(let rows, let unit, let line, let partial) = Self.foot([(B.ME, "", 47.6), ("did:plc:mira", "Mira", 55.4)]) else {
            Issue.record("two with a figure are a board")
            return
        }
        #expect(rows.map(\.name) == ["Mira", "You"] && rows.map(\.href) == ["/profile/did:plc:mira", nil] && unit == "km" && !partial)
        #expect(line == "103 km together. Totals in km, from each person’s tracker for this challenge.")
        guard case .board(_, _, _, true) = Self.foot([(B.ME, "", 47.6), ("did:plc:mira", "Mira", nil)], partial: true) else {
            Issue.record("one figure is enough, and a server that didn't answer is said")
            return
        }
    }

    @Test func tooFewToRank() {
        #expect(Self.foot([]) == .line("Nobody in the group has joined it yet."))
        #expect(Self.foot([(B.ME, "", 5)]) == .few("Only you so far. The standings show once someone else joins.", partial: false))
        #expect(Self.foot([("did:plc:mira", "Mira", 5)], partial: true) == .few("One member has joined so far.", partial: true))
        #expect(Self.foot([(B.ME, "", nil), ("did:plc:mira", "Mira", nil)]) == .few("Nobody has logged anything for it yet.", partial: false))
        #expect(Self.foot([], loading: true) == .loading && Self.foot([], failed: true) == .failed && Self.foot([], loading: true, failed: true) == .loading)
        #expect(Self.foot([(B.ME, "", 5)], loading: true) == .few("Only you so far. The standings show once someone else joins.", partial: false), "a reload keeps its rows")
    }

    /// An ended one is read only when asked.
    @Test func anEndedOneWaitsToBeAsked() {
        #expect(Self.foot([(B.ME, "", 5)], Self.over) == .ask && Self.foot([], Self.over, loading: true) == .ask)
        #expect(Self.foot([], Self.over, asked: true) == .line("Nobody in the group has joined it yet."))
        #expect(G.askSpoken("Autumn kilometres") == "See how Autumn kilometres ended" && G.standingsLoading("Autumn kilometres") == "Loading the standings for Autumn kilometres")
    }

    // MARK: The members

    @Test func whoMayReadTheMembers() {
        func says(known: Bool = false, loaded: Bool = true, failed: Bool = false, owner: Bool = false) -> G.Members {
            G.members(known: known, loaded: loaded, failed: failed, owner: owner)
        }
        #expect(says(known: true, loaded: false) == .list && says(known: true, failed: true) == .list && says(loaded: false, owner: true) == .loading)
        #expect(says(owner: true) == .failed && says(failed: true) == .failed && says() == .closed, "a failed read isn't the group's no")
    }

    @Test func aMembersRow() {
        #expect(G.memberRow(displayName: "Alex Rivera", handle: "alex.test", you: true) == ("You", ""))
        #expect(G.memberRow(displayName: "Mira Okafor", handle: "mira.test", you: false) == ("Mira Okafor", "@mira.test"))
        #expect(G.memberRow(displayName: "", handle: "sam.test", you: false) == ("@sam.test", "") && G.memberRow(displayName: "", handle: "", you: false) == ("A member", ""))
        #expect(G.removeSpoken("@sam.test") == "Remove @sam.test from the group")
    }

    // MARK: Removing and deleting

    @Test func removingSomeone() {
        let c = G.Confirm.remove(did: "did:plc:mira", name: "Mira Okafor"), ask = c.ask("Crew km")
        #expect(ask.title == "Remove Mira Okafor from Crew km?" && ask.keep == "Keep them" && ask.go == "Remove" && ask.busy == "Removing")
        #expect(ask.message == "They can’t open the group any more. What their apps have already synced can’t be recalled.")
        #expect(c.done("Crew km") == "Mira Okafor is out of Crew km." && c.offline == "Removing them needs a connection.")
        #expect(G.Confirm.remove(did: "x", name: "").ask("Crew km").title == "Remove them from Crew km?")
    }

    @Test func deletingIt() {
        let c = G.Confirm.delete(SpacesView.deleteGroupWords(trackers: [(name: "Run", entries: 12)])), ask = c.ask("Crew km")
        #expect(ask.title == "Delete Crew km?" && ask.go == "Delete it and 1 tracker" && ask.keep == "Keep it" && ask.busy == "Deleting")
        #expect(ask.message.hasPrefix("Your tracker in it, Run, goes too, with its 12 entries."))
        #expect(c.done("Crew km") == "Crew km is deleted." && c.offline == "Deleting the group needs a connection.")
    }

    // MARK: Adding people

    @Test func addingPeople() {
        var s = AddMembersState(waiting: [Self.mira, PickedPerson(did: "", handle: "gone.test", displayName: "")])
        #expect(s.people == [Self.mira], "someone without an account can't be added")
        s.pick([Self.mira, Self.sam])
        let offline = s.send(online: false)
        #expect(offline == .offline && !s.busy)
        let press = s.send(online: true), again = s.send(online: true)
        #expect(press == .add(["did:plc:mira", "did:plc:sam"]) && again == .ignored)
        s.close()
        #expect(s.people.count == 2, "closed while they go in, the answer still names them")
        let toast = s.added(["did:plc:mira", "did:plc:sam"], group: "Crew km")
        #expect(toast == "2 people are in Crew km now." && s == AddMembersState())
        let empty = s.send(online: true)
        #expect(empty == .ignored, "nobody is picked")
    }

    /// The web names the first picked; this names the one who went in
    /// (13 §19.1 item 26).
    @Test func theOneWhoWentInIsNamed() {
        var s = AddMembersState(waiting: [Self.mira, Self.sam])
        _ = s.send(online: true)
        let toast = s.added(["did:plc:sam"], group: "")
        #expect(toast == "@sam.test is in the group now.")
        s = AddMembersState(waiting: [Self.mira])
        _ = s.send(online: true)
        let none = s.added([], group: "Crew km")
        #expect(none.isEmpty && s.people.isEmpty && !s.busy, "the store said why; the sheet still closes")
        s.pick([Self.mira])
        s.close()
        #expect(s.people.isEmpty)
        #expect(AddMembersState.title("") == "Add people to the group" && AddMembersState.title("Crew km") == "Add people to Crew km")
    }

    // MARK: Naming it

    @Test func namingIt() {
        var s = NameGroupState()
        #expect(s.error == nil)
        let bare = s.save(online: false)
        #expect(bare == .fix && s.error == "Give the group a name.", "what is missing comes before the connection")
        s.edit("  Crew km ")
        #expect(s.error == nil)
        let offline = s.save(online: false)
        #expect(offline == .offline && !s.busy)
        let press = s.save(online: true), again = s.save(online: true)
        #expect(press == .save("Crew km") && again == .ignored && s.busy)
        s.done()
        #expect(!s.busy && NameGroupState.savedToast("Crew km") == "It’s called Crew km now.")
        s.edit(String(repeating: "a", count: 120))
        let long = s.save(online: true)
        #expect(long == .save(String(repeating: "a", count: 100)))
    }

    // MARK: Groups' rows

    @Test func anUnreadChallenge() {
        #expect(G.unread(gone: true, online: false) == ("A challenge that’s gone", "It was deleted. Open it to take it off your list."))
        #expect(G.unread(gone: false, online: true) == ("A challenge you joined", "Its host didn’t answer. Open it to try again or remove it."))
        #expect(G.unread(gone: false, online: false).text == "It needs a connection to load. Open it to remove it.")
    }

    @Test func aGroupsLine() {
        func line(_ members: Int?, _ c: ChallengeRef?, _ rows: [(String, String, Double?)] = [], loading: Bool = false) -> String {
            G.rowLine(members: members, challenge: c?.challenge, rows: Self.ranked(rows), challengesLoading: loading, now: B.NOW, cal: B.cal, locale: B.gb, viewer: B.metric)
        }
        #expect(line(4, Self.inGroup, [(B.ME, "", 47.6), ("did:plc:mira", "Mira", 55.4)]) == "4 members · 103 km together")
        #expect(line(4, Self.inGroup) == "4 members · Autumn kilometres" && line(4, Self.over) == "4 members", "an ended one isn't running")
        #expect(line(4, nil) == "4 members" && line(nil, nil) == "Nothing running yet" && line(nil, nil, loading: true).isEmpty)
        #expect(line(nil, Self.over).isEmpty)
    }

    @Test func startingSoon() {
        func meta(_ c: ChallengeRef, _ joined: Int) -> String { G.soonMeta(c.challenge, joined: joined, now: B.NOW, words: B.words) }
        #expect(meta(B.november, 12) == "Starts Sunday 1 November · 12 joined" && meta(B.november, 0) == "Starts Sunday 1 November")
        #expect(meta(B.november, 1250) == "Starts Sunday 1 November · 1.3k joined" && meta(Self.inGroup, 3) == "13 days left · 3 joined")
    }

    @Test func theStartLine() {
        #expect(G.startLine(spaces: true) == "A challenge with anyone on Bluesky, or a private group with people you invite.")
        #expect(G.startLine(spaces: false) == "A challenge with anyone on Bluesky.")
        #expect(G.startNote == "Run it with friends, in public or in a private group")
    }
}
