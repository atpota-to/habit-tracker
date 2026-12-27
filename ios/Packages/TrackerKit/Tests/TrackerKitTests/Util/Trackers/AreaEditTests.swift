// AreaEdit against `src/hooks/useArea.js`, `src/screens/area/Area.jsx` and
// `AreaSheets.jsx`: the vectors of docs/ios/port/12-screens-trackers.md §3.4
// to §3.6.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct AreaEditTests {
    typealias X = AreasFixture

    static let gone = X.pub(.challenge, "3kgone", X.them)
    static let loading = X.pub(.challenge, "3kload", X.them)

    static func folder(_ members: [String], _ extra: JSONObject = [:]) -> FolderRef {
        FolderRef(uri: X.pub(.folder, "3kbody"), rkey: "3kbody", collection: TrackerCollection.folder.nsid,
                  value: ["name": "Body", "members": .array(members.map(JSONValue.string))].merging(extra) { $1 })
    }

    static func part(_ members: [String]) -> FolderPartRef {
        FolderPartRef(uri: X.inSpace(X.personal, .folderPart, "3kbody"), rkey: "3kbody", collection: TrackerCollection.folderPart.nsid, space: X.personal,
                      value: ["folder": .string(X.pub(.folder, "3kbody")), "members": .array(members.map(JSONValue.string))])
    }

    static let rows = [
        AreaChallenge(uri: X.ch, record: X.challenge(X.ch, "May ride")),
        AreaChallenge(uri: X.joined, record: nil),
        AreaChallenge(uri: gone, record: nil, isGone: true),
    ]

    static func area(_ members: [String], part held: [String]? = nil, extra: JSONObject = [:], trackers: [TrackerRef] = X.trackers,
                     loaded: Bool = true, privateRead: Bool = true) -> AreaEdit {
        let folder = folder(members, extra), part = held.map(part)
        let model = Areas.areaMembers(folder, part: part, trackers: trackers, challenges: rows.compactMap(\.record), privateRead: privateRead)
        return AreaEdit(folder, part: part, model: model, challenges: rows, loaded: loaded)
    }

    // MARK: - The page

    @Test func whatItDraws() {
        let a = Self.area([X.run.uri, X.ch, Self.loading, X.plan.uri, Self.gone])
        #expect(a.name == "Body" && a.description.isEmpty && !a.isEmpty)
        // A challenge with no row isn't drawn, and keeps its slot.
        #expect(a.drawn.map(\.uri) == [X.run.uri, X.ch, X.plan.uri, Self.gone])
        #expect(a.order == [X.run.uri, X.ch, Self.loading, X.plan.uri, Self.gone])
        #expect(a.reading == "2 trackers and 2 challenges")
        #expect(a.drawn.map(a.rowName) == ["Run", "May ride", "Race plan", "A challenge that’s gone"])
        #expect(Self.area([X.joined]).drawn.map(Self.area([X.joined]).rowName) == ["A challenge you joined"])
        #expect(a.privateLine == nil && a.unavailableLine(partsLoading: false) == nil)
        let none = Self.area([])
        #expect(none.isEmpty && none.reading.isEmpty)
        #expect(Self.area([], extra: ["name": "  "]).name == "Area")
    }

    @Test func itsPrivateMembers() {
        let order = [X.pulse.uri, X.run.uri, X.vo2.uri]
        let a = Self.area([X.run.uri], part: order)
        #expect(a.order == order && a.reading == "3 trackers")
        #expect(a.privateLine == "Resting pulse and VO2 max are kept in your private space. The area’s name is in the public record.")
        let one = Self.area([X.run.uri], part: [X.pulse.uri, X.run.uri], extra: ["description": " Why "])
        #expect(one.description == "Why")
        #expect(one.privateLine == "Resting pulse is kept in your private space. The area’s name and description are in the public record.")
        // Set aside while they can't be read here.
        let aside = Self.area([], part: [X.pulse.uri, X.vo2.uri], trackers: [], privateRead: false)
        #expect(!aside.isEmpty && aside.drawn.isEmpty && aside.reading.isEmpty)
        #expect(aside.unavailableLine(partsLoading: true) == "2 private trackers haven’t loaded yet.")
        #expect(aside.unavailableLine(partsLoading: false) == "2 private trackers aren’t available here.")
    }

    // MARK: - Its edits

    @Test func adding() {
        let a = Self.area([X.run.uri])
        #expect(a.add([X.water.uri, "", X.run.uri, X.plan.uri, X.water.uri]) == [X.run.uri, X.water.uri, X.plan.uri])
        #expect(a.add([X.run.uri]) == nil && a.add([]) == nil)
        let offered = [X.water, X.plan].map { AreaMember(uri: $0.uri, kind: .tracker, record: $0, isPrivate: false) }
        #expect(a.added([X.water.uri, X.plan.uri], offered: offered) == "Added Water and Race plan to Body.")
        // Any without a name: how many.
        #expect(a.added([X.water.uri, X.ch], offered: offered) == "Added 2 to Body.")
        let five = ["Run", "Swim", "Ride", "Row", "Walk"].enumerated().map { i, n in
            AreaMember(uri: "u\(i)", kind: .tracker, record: X.tracker(.number, "\(i)", n), isPrivate: false)
        }
        #expect(a.added(five.map(\.uri), offered: five) == "Added Run, Swim, Ride and 2 more to Body.")
    }

    @Test func removingAndUndo() throws {
        let a = Self.area([X.run.uri, X.water.uri, X.plan.uri])
        let r = try #require(a.remove(X.water.uri))
        #expect(r.order == [X.run.uri, X.plan.uri] && r.index == 1 && r.toast == "Removed Water from Body.")
        #expect(r.undone(r.order) == [X.run.uri, X.water.uri, X.plan.uri])
        // Held to the end of what is left by then; nothing when it is back.
        #expect(r.undone([]) == [X.water.uri])
        #expect(r.undone([X.plan.uri, X.water.uri]) == nil)
        #expect(a.remove("at://gone") == nil)
        #expect(Self.area([X.ch, Self.gone]).remove(Self.gone)?.toast == "Removed The challenge from Body.")
        #expect(Self.area([X.ch]).remove(X.ch)?.toast == "Removed May ride from Body.")
        let blank = X.tracker(.number, "3kblank", "")
        #expect(Self.area([blank.uri], trackers: [blank]).remove(blank.uri)?.toast == "Removed It from Body.")
        // Focus: the next row's Remove, else the one before, else Add.
        #expect(AreaEdit.focus(removed: 1, left: 2) == .remove(1))
        #expect(AreaEdit.focus(removed: 2, left: 2) == .remove(1))
        #expect(AreaEdit.focus(removed: 0, left: 0) == .add)
    }

    /// Among the members drawn; the ones that aren't keep their slots.
    @Test func moving() {
        let a = Self.area([X.run.uri, Self.loading, X.water.uri, X.plan.uri])
        let down = a.move(X.run.uri, up: false)
        #expect(down?.order == [X.water.uri, Self.loading, X.run.uri, X.plan.uri] && down?.said == "Run moved to 2 of 3.")
        #expect(a.move(X.plan.uri, up: true)?.said == "Race plan moved to 2 of 3.")
        #expect(a.move(X.run.uri, up: true) == nil && a.move(X.plan.uri, up: false) == nil)
        #expect(a.move(Self.loading, up: true) == nil && a.move("at://gone", up: true) == nil)
    }

    /// The same by hand: before the row it is dropped on, or last.
    @Test func dragging() {
        let a = Self.area([X.run.uri, Self.loading, X.water.uri, X.plan.uri])
        let last = a.drop(X.run.uri, before: nil)
        #expect(last?.order == [X.water.uri, Self.loading, X.plan.uri, X.run.uri] && last?.said == "Run moved to 3 of 3.")
        #expect(a.drop(X.run.uri, before: X.plan.uri) == a.move(X.run.uri, up: false))
        #expect(a.drop(X.plan.uri, before: X.run.uri)?.order == [X.plan.uri, Self.loading, X.run.uri, X.water.uri])
        // Where it was already, or beside nothing drawn.
        #expect(a.drop(X.run.uri, before: X.water.uri) == nil && a.drop(X.plan.uri, before: nil) == nil)
        #expect(a.drop(X.run.uri, before: X.run.uri) == nil && a.drop(X.run.uri, before: Self.loading) == nil)
        #expect(a.drop(Self.loading, before: nil) == nil)
    }

    /// Before a whole load a member the store doesn't hold may only be unread,
    /// so an edit keeps it.
    @Test func beforeAWholeLoad() {
        let part = [X.gone, X.run.uri]
        #expect(Self.area([X.run.uri, X.gone], part: part, loaded: false).remove(X.run.uri)?.order == [X.gone])
        #expect(Self.area([X.run.uri, X.gone], part: part).order == [X.run.uri])
    }

    // MARK: - Delete

    @Test func deleting() {
        func detail(_ a: AreaEdit) -> String { a.deleteQuestion.detail }
        #expect(detail(Self.area([X.run.uri, X.ch])) == "Its tracker stays, with everything logged. Only the area goes.")
        // The ones set aside count too.
        let some = Self.area([X.run.uri, X.water.uri], part: [X.run.uri, X.water.uri, X.pulse.uri], trackers: [X.run, X.water], privateRead: false)
        #expect(detail(some) == "Its 3 trackers stay, with everything logged. Only the area goes.")
        #expect(detail(Self.area([X.ch])) == "Only the area goes.")
        let q = some.deleteQuestion
        #expect(q.title == "Delete the Body area?" && q.keep == "Keep it" && q.go == "Delete area")
        #expect(some.deleted == "Deleted the Body area. Its trackers are still here.")
    }

    // MARK: - The sheets

    @Test func editingItsDetails() {
        var s = AreaDetailsState(Self.folder([], ["description": "Why"]))
        #expect(s.name == "Body" && s.description == "Why" && s.error == nil)
        s.name = " "
        #expect(s.save() == .stopped && s.error == "Give the area a name" && !s.isSaving)
        s.name = " Home "
        #expect(s.error == nil)
        s.description = "  "
        // An emptied description is taken off the record.
        #expect(s.save() == .write(name: "Home", description: "") && s.save() == .busy)
        s.finished()
        s.description = String(repeating: "y", count: 1500)
        #expect(s.save() == .write(name: "Home", description: String(repeating: "y", count: 1000)))
    }

    @Test func whatAddOffers() {
        let offered = Areas.areaCandidates(order: [X.run.uri], trackers: X.trackers, challenges: [X.challenge(X.ch, "May ride")], partSpace: X.personal)
        var s = AreaAddState()
        #expect(s.button(offered) == "Add" && s.add(offered) == nil)
        // In the order offered, whatever order they were ticked in.
        s.tick(X.ch, true)
        s.tick(X.water.uri, true)
        s.tick(X.pulse.uri, true)
        s.tick(X.pulse.uri, false)
        s.tick("at://gone", true)
        #expect(s.button(offered) == "Add 2" && s.picked(offered) == [X.water.uri, X.ch])
        #expect(s.add(offered) == [X.water.uri, X.ch] && s.isAdding && s.add(offered) == nil)
        func note(_ uri: String) -> String? { offered.first { $0.uri == uri }.flatMap { AreaAddState.words($0).note } }
        #expect(note(X.water.uri) == nil && note(X.pulse.uri) == "Private space" && note(X.ch) == "Challenge")
        #expect(AreaAddState.words(AreaMember(uri: "c", kind: .challenge, record: nil, isPrivate: false)).name == "A challenge")
        #expect(AreaAddState.words(AreaMember(uri: "t", kind: .tracker, record: nil, isPrivate: false)).name == "Untitled")
        s.query = " zz "
        #expect(s.noMatch == "Nothing matches “zz”.")
        #expect(AreaAddState.title("Body") == "Add to Body" && AreaAddState.legend("Body") == "Trackers and challenges to add to Body")
    }
}
