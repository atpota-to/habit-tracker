// WordsEditorState against `src/screens/tracker/settings/WordsEditor.jsx`
// (docs/ios/port/12-screens-trackers.md §10.5.2).

import Testing
@testable import TrackerKit

@Suite struct WordsEditorStateTests {
    @Test func addingAWord() {
        var s = WordsEditorState()
        #expect(!s.canAdd)
        #expect(s.add(to: ["Pasta"]) == nil && s.error.isEmpty)
        s.type("  Curry ")
        #expect(s.canAdd)
        #expect(s.add(to: ["Pasta"]) == ["Pasta", "Curry"])
        #expect(s.text.isEmpty && s.error.isEmpty)
    }

    @Test func aWordThatIsThere() {
        var s = WordsEditorState()
        s.type(" Pasta ")
        #expect(s.add(to: ["Pasta"]) == nil)
        #expect(s.error == "Pasta is already there." && s.text == " Pasta ")
        // Typing takes the error away.
        s.type("Past")
        #expect(s.error.isEmpty)
    }

    @Test func aFullList() {
        var s = WordsEditorState()
        s.type("One more")
        #expect(s.add(to: (1 ... DraftLimits.maxCategories).map { "Word \($0)" }) == nil)
        #expect(s.error == "That list is full.")
    }

    @Test func theFieldHolds80() {
        var s = WordsEditorState()
        s.type(String(repeating: "a", count: 90))
        #expect(s.text.count == 80)
    }

    /// Focus goes to the next Remove, else the one before, else the field.
    @Test func removing() {
        let words = ["Pasta", "Curry", "Soup"]
        #expect(WordsEditorState.remove(0, from: words) == (["Curry", "Soup"], 0))
        #expect(WordsEditorState.remove(2, from: words) == (["Pasta", "Curry"], 1))
        #expect(WordsEditorState.remove(0, from: ["Pasta"]) == ([], nil))
        #expect(WordsEditorState.remove(5, from: words) == (words, nil))
        #expect(WordsEditorState.removeLabel("Soup") == "Remove Soup")
    }

    /// The example is never a word the list has, whatever its case.
    @Test func theExample() {
        #expect(WordsEditorState.example(WordsEditorState.wordExamples, words: []) == "Pasta")
        #expect(WordsEditorState.example(WordsEditorState.wordExamples, words: ["pasta", "CURRY"]) == "Salad")
        #expect(WordsEditorState.example(WordsEditorState.choiceExamples, words: ["Squat"]) == "Bench")
        #expect(WordsEditorState.example(["Soup"], words: ["soup"]) == nil)
    }
}
