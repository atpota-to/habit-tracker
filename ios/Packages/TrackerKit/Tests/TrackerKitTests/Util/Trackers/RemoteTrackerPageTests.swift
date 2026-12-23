// RemoteTrackerPage against `RemoteTracker.jsx` (run by Node 22 over a drawing
// stub) and docs/ios/port/12-screens-trackers.md §9.2 and §9.3.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct RemoteTrackerPageTests {
    typealias Page = RemoteTrackerPage

    static let run = PageBench.record("number", "run", ["name": "Run", "inputMethod": "value"], did: "did:plc:mira")
    static let space = "at://did:plc:mira/space/to.atpota.tracker.group/3kcrew"
    static let crewKm = RepoRecord(uri: "\(space)/did:plc:mira/to.atpota.tracker.number/km", rkey: "km",
                                   collection: "to.atpota.tracker.number", space: space, value: ["name": "Crew km"])
    static let mira = PersonRef(did: "did:plc:mira", handle: "mira.test", name: "Mira")

    static func state(_ read: Page.Read, isMine: Bool = false, youBlocked: Bool = false, eitherBlocked: Bool = false,
                      blocks: BlockSet.BlockedBy = .init(), person: PersonRef = mira, inSpace: Bool = false, online: Bool = true) -> Page.State {
        Page.state(read, isMine: isMine, youBlocked: youBlocked, eitherBlocked: eitherBlocked, blocks: blocks, person: person,
                   inSpace: inSpace, online: online)
    }

    private func card(_ state: Page.State) -> (why: MissingRecord.Why, title: String, line: String, again: Page.Again?)? {
        guard case .missing(let record, let again) = state else { return nil }
        #expect(record.announced)
        return (record.why, record.title, record.line, again)
    }

    /// Whoever is blocked, whatever else is so.
    @Test func aBlockComesFirst() {
        for read in [Page.Read.loading, .ready(Self.run), .missing, .failed, .offline, .space(.refused)] {
            #expect(Self.state(read, youBlocked: true) == .blockedByYou(who: "Mira"))
            #expect(Self.state(read, youBlocked: true, eitherBlocked: true) == .blockedByYou(who: "Mira"))
            #expect(Self.state(read, eitherBlocked: true) == .blockedByThem)
        }
        #expect(Self.state(.loading, youBlocked: true, person: PersonRef(did: "did:plc:mira", handle: "mira.test")) == .blockedByYou(who: "@mira.test"))
        #expect(Self.state(.loading, youBlocked: true, person: PersonRef(did: "did:plc:mira")) == .blockedByYou(who: "this account"))
        // Nobody blocks themselves.
        #expect(Self.state(.ready(Self.run), isMine: true, youBlocked: true, eitherBlocked: true) == .page(Self.run))
    }

    /// §9.2's table.
    @Test func whyItCantBeShown() throws {
        let unread = BlockSet.BlockedBy(known: false), failed = BlockSet.BlockedBy(known: false, failed: true)
        typealias Row = (Page.State, MissingRecord.Why, String, String, Page.Again?)
        let connection = "This tracker needs a connection", didnt = "This tracker didn’t load", cant = "This tracker can’t be shown"
        let rows: [Row] = [
            (Self.state(.ready(Self.run), blocks: failed, online: false), .offline, connection, "It opens once you’re back online.", nil),
            (Self.state(.ready(Self.run), blocks: failed), .failed, didnt, "The server didn’t answer. Check the connection and try again.", .blocks),
            (Self.state(.offline, online: false), .offline, connection, "It opens once you’re back online.", nil),
            (Self.state(.failed), .failed, didnt, "Its owner’s server didn’t answer. Try again in a moment.", .record),
            (Self.state(.missing), .gone, "This tracker is gone", "It may have been deleted, or the link is wrong.", nil),
            (Self.state(.ready(PageBench.record("gizmo", "x", ["name": "X"]))), .gone, "This tracker is gone",
             "It isn’t a kind of tracker this app can show.", nil),
            (Self.state(.ready(PageBench.record("number", "x", [:]))), .gone, "This tracker is gone", "It isn’t a kind of tracker this app can show.", nil),
            (Self.state(.space(.offline), inSpace: true, online: false), .offline, connection,
             "It’s kept in a private space. Opening it needs a connection.", nil),
            (Self.state(.space(.error), inSpace: true), .failed, didnt,
             "It’s kept in a private space, and it couldn’t be read just now. Try again later.", .record),
            (Self.state(.space(.partial), inSpace: true), .failed, didnt,
             "It’s kept in a private space, and its owner’s server didn’t answer. Try again later.", .record),
            (Self.state(.space(.unsupported), inSpace: true), .gone, cant,
             "It’s kept in a private space, and private spaces aren’t available on this account.", nil),
            (Self.state(.space(.personal), inSpace: true), .gone, cant,
             "It’s kept in someone’s own private space, which only they can open.", nil),
            (Self.state(.space(.refused), inSpace: true), .gone, cant,
             "It’s kept in a private space, and only its members can open it. This account isn’t one of them.", nil),
            (Self.state(.space(.signin), inSpace: true), .gone, cant, "It’s kept in a private space. Sign in again to open it.", nil),
            (Self.state(.space(.signedOut), inSpace: true), .gone, cant,
             "It’s kept in a private space, which only its members can open once signed in.", nil),
            (Self.state(.space(.missing), inSpace: true), .gone, cant,
             "It isn’t in the private space any more. Its owner may have deleted it.", nil),
        ]
        for (state, why, title, line, again) in rows {
            let card = try #require(card(state))
            #expect(card.why == why && card.title == title && card.line == line && card.again == again, "\(title) \(line)")
        }
        // Nothing of theirs shows until the block read has answered; what can't be shown needn't wait.
        #expect(Self.state(.ready(Self.run), blocks: unread) == .loading && Self.state(.loading) == .loading)
        #expect(card(Self.state(.missing, blocks: unread))?.why == .gone)
        #expect(Self.state(.ready(Self.run)) == .page(Self.run))
    }

    // MARK: Track this too

    private func copying(_ t: TrackerRef, yours: [TrackerRef] = [], inYourGroup: Bool = false, own: OwnRecordsState = .known,
                         signedIn: Bool = true) -> Page.Copying {
        Page.copying(t, yours: yours, inYourGroup: inYourGroup, own: own, signedIn: signedIn)
    }

    @Test func yourOwnCopy() {
        let copies = "Track this too makes your own copy: the same setup, none of their entries."
        #expect(copying(Self.run) == .offer(note: copies, waits: nil, isLoading: false))
        #expect(copying(Self.run, own: .wait) == .offer(note: copies, waits: TrackThisToo.waits(.wait), isLoading: true))
        for own in [OwnRecordsState.failed, .offline] {
            let waits = TrackThisToo.waits(own)
            #expect(copying(Self.run, own: own) == .offer(note: waits?.toast ?? "", waits: waits, isLoading: false))
        }
        // The one that names it, held already, whatever else is still to come.
        let other = PageBench.record("number", "a", ["source": ["uri": "at://did:plc:b/x/y"]]), copy = PageBench.record("number", "b", ["source": ["uri": .string(Self.run.uri)]])
        #expect(copying(Self.run, yours: [Self.run, other, copy], own: .failed) == .have(copy))
        #expect(copying(Self.run, yours: [copy], signedIn: false) == .notOffered && copying(Self.run, signedIn: false) == .notOffered)
    }

    @Test func aCopyOfOneInASpaceStaysInIt() {
        #expect(copying(Self.crewKm) == .notOffered)
        #expect(copying(Self.crewKm, inYourGroup: true) == .offer(
            note: "Track this too makes your own copy in this group: the same setup, none of their entries.", waits: nil, isLoading: false))
        #expect(copying(Self.crewKm, yours: [PageBench.record("number", "b", ["source": ["uri": .string(Self.crewKm.uri)]])]) != .notOffered)
    }
}
