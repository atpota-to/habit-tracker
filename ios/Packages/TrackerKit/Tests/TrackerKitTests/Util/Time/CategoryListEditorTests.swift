// A time tracker's categories edited in place:
// `src/screens/tracker/settings/CategoryEditor.jsx`
// (docs/ios/port/12-screens-trackers.md §10.5.3, §13).

import Testing
@testable import TrackerKit

@Suite struct CategoryListEditorTests {
    @Test func rowsKeepTheirIdsAndNames() {
        var words = ["Fiction", " ", "fiction "]
        var editor = CategoryListEditor(words: words)
        let rows = editor.rows(words)
        #expect(rows.map(\.name) == ["Fiction", "Category 2", "fiction"])
        #expect(rows.map(\.label) == ["Category 1", "Category 2", "Category 3"])
        #expect(rows.map(\.issue) == TimeTracking.categoryIssues(words))
        #expect(rows[0].issue.isEmpty && !rows[2].issue.isEmpty)
        words[0] = "Novels"
        #expect(editor.rows(words).map(\.id) == rows.map(\.id))
        // Another tracker's list.
        editor.fit(["A"])
        #expect(editor.rows(["A"]).map(\.id) == [rows[0].id])
    }

    @Test func addingAndReturn() {
        var words: [String] = []
        var editor = CategoryListEditor(words: words)
        #expect(CategoryListEditor.placeholder(words) == "Fiction")
        let first = editor.add(to: &words)
        #expect(first == 0 && words == [""])
        // Return on a blank row adds nothing.
        let blank = editor.submit(0, in: &words)
        #expect(blank == nil && words == [""])
        words[0] = "Fiction"
        let next = editor.submit(0, in: &words)
        #expect(next == 1 && words == ["Fiction", ""])
        // Return on a row that isn't the last adds nothing.
        let middle = editor.submit(0, in: &words)
        #expect(middle == nil)
        #expect(CategoryListEditor.placeholder(["fiction ", "NON-FICTION"]) == "Practice")
        #expect(CategoryListEditor.placeholder(["Fiction", "Non-fiction", "Practice", "Work"]) == "A category")
    }

    @Test func aFullListTakesNoMore() {
        var words = (1 ... 64).map { "C\($0)" }
        var editor = CategoryListEditor(words: words)
        let added = editor.add(to: &words)
        #expect(added == nil && words.count == 64)
        #expect(CategoryListEditor.fullNote == "That's 64, the most a tracker holds.")
        #expect(CategoryListEditor.fieldMax == 60)
    }

    @Test func aMovedRowTakesItsFieldAlong() {
        var words = ["Fiction", "", "Work"]
        var editor = CategoryListEditor(words: words)
        let ids = editor.rows(words).map(\.id)
        editor.move(ids[0], to: -1, in: &words)
        editor.move(ids[2], to: 3, in: &words)
        editor.move(99, to: 0, in: &words)
        #expect(words == ["Fiction", "", "Work"] && editor.rows(words).map(\.id) == ids)
        editor.move(ids[2], to: 1, in: &words)
        #expect(words == ["Fiction", "Work", ""] && editor.rows(words).map(\.id) == [ids[0], ids[2], ids[1]])
        // Dragged past more than one.
        editor.move(ids[1], to: 0, in: &words)
        #expect(words == ["", "Fiction", "Work"] && editor.rows(words).map(\.id) == [ids[1], ids[0], ids[2]])
        // A blank one is called by where it is.
        #expect(editor.rows(words).map(\.name) == ["Category 1", "Fiction", "Work"])
    }

    @Test func removingAndItsUndo() throws {
        var words = ["Fiction", "Practice", "Work"]
        var editor = CategoryListEditor(words: words)
        let ids = editor.rows(words).map(\.id)
        let removedResult = editor.remove(1, from: &words)
        let removed = try #require(removedResult)
        #expect(removed == .init(word: "Practice", index: 1) && removed.toast == "Removed Practice")
        #expect(words == ["Fiction", "Work"] && editor.rows(words).map(\.id) == [ids[0], ids[2]])
        #expect(CategoryListEditor.focus(after: 1, in: words) == 1)
        editor.restore(removed, into: &words)
        #expect(words == ["Fiction", "Practice", "Work"])
        let back = editor.rows(words).map(\.id)
        #expect(back[0] == ids[0] && back[2] == ids[2] && !ids.contains(back[1]))

        // The list is shorter when Undo comes: it goes at the end.
        let lastResult = editor.remove(2, from: &words)
        let last = try #require(lastResult)
        words = ["Fiction"]
        editor.fit(words)
        editor.restore(last, into: &words)
        #expect(words == ["Fiction", "Work"])
        // The name is there again: nothing to put back.
        editor.restore(last, into: &words)
        #expect(words == ["Fiction", "Work"] && editor.rows(words).count == 2)

        let blankAt = editor.add(to: &words)
        #expect(blankAt == 2)
        let blankResult = editor.remove(2, from: &words)
        let blank = try #require(blankResult)
        #expect(blank.toast == nil)
        let gone = editor.remove(9, from: &words)
        #expect(gone == nil)
        #expect(CategoryListEditor.focus(after: 2, in: words) == 1)
        #expect(CategoryListEditor.focus(after: 0, in: []) == nil)
    }

    @Test func theLineOverTheList() {
        #expect(CategoryListEditor.note(hint: nil, sessions: 0) == "")
        #expect(CategoryListEditor.note(hint: "What a session can be.", sessions: 0) == "What a session can be.")
        #expect(CategoryListEditor.note(hint: "What a session can be.", sessions: 3)
            == "What a session can be. Renaming one keeps past sessions under the old name.")
        #expect(CategoryListEditor.note(hint: nil, sessions: 1) == CategoryListEditor.renameNote)
    }
}
