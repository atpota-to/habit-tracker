// Fields: their sizes and outlines as drawn, and the rules for a cap and its
// count (docs/ios/port/10-design-system.md §9.5).

import SwiftUI
import Testing
import TrackerKit

@testable import Tracker

@MainActor @Observable private final class Draft { var text = "Run today" }

@MainActor @Suite struct FieldTests {
    private let width = CGSize(width: 300, height: 1000)

    @Test func heights() throws {
        func height(_ field: some View) throws -> CGFloat { try Measured(field, in: width).size.height }
        let empty = Binding.constant("")
        // A label of 18, 6, a box of 52.
        #expect(try height(ConceptField(label: "Name", text: empty)) == 76)
        #expect(try height(ConceptField(label: "Name", hideLabel: true, text: empty)) == 52)
        #expect(try height(ConceptField(label: "Name", hideLabel: true, text: .constant("Run"), readOnly: true)) == 52)
        // 6 and a line of 18 for each message.
        #expect(try height(ConceptField(label: "Name", text: empty, hint: "A hint")) == 100)
        #expect(try height(ConceptField(label: "Name", text: empty, hint: "A hint", error: "Wrong")) == 124)
        #expect(try height(ConceptSearchField(text: empty)) == 52)
        #expect(try height(ConceptSearchField(text: empty, size: .sm)) == 44)
        #expect(try height(ConceptSearchField(text: .constant("mira"), size: .sm, onClear: {})) == 44)
    }

    /// "Starts" and "Ends", as the web has them on a phone 390 wide.
    @Test(arguments: ["en_US", "en_GB"])
    func twoDatesShareAPhonesLine(_ locale: String) throws {
        func height(_ width: CGFloat) throws -> CGFloat {
            let pair = FormPair {
                OptionalDateField(label: "Starts", day: .constant("2026-10-18"), start: .now).formShare(least: 150)
                OptionalDateField(label: "Ends", day: .constant("2026-11-16"), start: .now).formShare(least: 150)
            }
            return try Measured(pair.environment(\.locale, Locale(identifier: locale)), in: CGSize(width: width, height: 1000)).size.height
        }
        // A label of 18, 6, a target of 44; one over the other, twice that and 12.
        #expect(try height(350) == 68)
        #expect(try height(290) == 148)
    }

    /// At the largest text sizes a prompt that doesn't fit takes another line:
    /// the system would shrink it to fit one.
    @Test func aLongPromptWrapsWhereWordsAreLargest() throws {
        func height(_ prompt: String, _ size: DynamicTypeSize) throws -> CGFloat {
            let field = ConceptField(label: "Idea", hideLabel: true, text: .constant(""), prompt: prompt)
            return try Measured(field.dynamicTypeSize(size), in: CGSize(width: 320, height: 2000)).size.height
        }
        #expect(try height("Something else? Type it", .large) == height("Run", .large))
        #expect(try height("Something else? Type it", .accessibility5) > height("Run", .accessibility5) + 40)
    }

    /// And so do the words a field holds, which the system would cut.
    @Test func longWordsAreWholeWhereWordsAreLargest() throws {
        func height(_ words: String, _ size: DynamicTypeSize, kind: FieldKind = .text) throws -> CGFloat {
            let field = ConceptField(label: "Question", hideLabel: true, text: .constant(words), kind: kind)
            return try Measured(field.dynamicTypeSize(size), in: CGSize(width: 320, height: 2000)).size.height
        }
        #expect(try height("How many glasses of water?", .large) == height("Run", .large))
        #expect(try height("How many glasses of water?", .accessibility5) > height("Run", .accessibility5) + 40)
        // An address or a number keeps its one line.
        #expect(try height("https://example.com/a/long/address", .accessibility5, kind: .url) == height("Run", .accessibility5, kind: .url))
    }

    /// Its lines of 22 and 12 above and below, and never less than 87.
    @Test func textAreaGrows() throws {
        func height(_ text: String, minLines: Int = 3) throws -> CGFloat {
            try Measured(ConceptTextArea(label: "Note", hideLabel: true, text: .constant(text), minLines: minLines), in: width).size.height
        }
        #expect(try height("", minLines: 1) == 87)
        #expect(try height("") == 90)
        #expect(try height("a\nb\nc") == 90)
        #expect(try height("a\nb\nc\nd\ne") == 134)
    }

    /// A prompt is on as many lines as it takes, and the box makes room for it:
    /// the system cuts one at the end of its first line.
    @Test func aLongPromptIsWholeInATextArea() throws {
        func height(_ prompt: String) throws -> CGFloat {
            try Measured(ConceptTextArea(label: "Note", hideLabel: true, text: .constant(""), prompt: prompt), in: width).size.height
        }
        #expect(try height("How it went") == 90)
        #expect(try height("a\nb\nc\nd\ne") == 134)
        #expect(try Measured(NoteInput(text: .constant(""), label: "Note", hideLabel: true, prompt: "a\nb\nc\nd\ne"), in: width).size.height == 138)
    }

    /// A draft that was put in is typed on after, and a caret put in its words
    /// stays there.
    @Test func aDraftIsWrittenOn() async throws {
        let draft = Draft()
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let was = scene.keyWindow, window = UIWindow(windowScene: scene)
        window.rootViewController = UIHostingController(
            rootView: ConceptTextArea(label: "Message", text: Bindable(draft).text, startsTyping: true))
        window.makeKeyAndVisible()
        defer {
            window.isHidden = true
            was?.makeKey()
        }
        func settle(_ done: () -> Bool) async throws {
            for _ in 0..<250 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        }
        func field(_ view: UIView) -> UITextView? { view as? UITextView ?? view.subviews.lazy.compactMap(field).first }
        try await settle { field(window)?.isFirstResponder == true && field(window)?.selectedRange.location == 9 }
        let words = try #require(field(window))
        #expect(words.bounds.height < 44, "the blank lines under one line are the box's, which writes on")
        words.insertText(" n")
        try await settle { draft.text == "Run today n" }
        #expect(draft.text == "Run today n")

        words.resignFirstResponder()
        try await settle { !words.isFirstResponder }
        // SwiftUI hears of it a moment later. Then as a touch does it: the
        // keyboard first, and the caret where the finger is.
        try await Task.sleep(for: .milliseconds(200))
        words.becomeFirstResponder()
        words.selectedRange = NSRange(location: 3, length: 0)
        try await Task.sleep(for: .milliseconds(200))
        words.insertText("ning")
        try await settle { draft.text == "Running today n" }
        #expect(draft.text == "Running today n")
    }

    /// Writing Tools rewrite a journal's words and a note; a name, a unit or a
    /// figure has nothing to rewrite (22 §11.10).
    @Test func writingTools() async throws {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        func behaviour(_ field: some View) async throws -> UIWritingToolsBehavior? {
            let window = UIWindow(windowScene: scene)
            window.rootViewController = UIHostingController(rootView: field)
            window.isHidden = false
            defer { window.isHidden = true }
            func input(_ view: UIView) -> (any UITextInputTraits)? {
                if let text = view as? UITextView { return text }
                if let text = view as? UITextField { return text }
                return view.subviews.lazy.compactMap(input).first
            }
            for _ in 0..<100 where input(window) == nil { try await Task.sleep(for: .milliseconds(10)) }
            return try #require(input(window)).writingToolsBehavior
        }
        #expect(try await behaviour(ConceptTextArea(label: "Entry", text: .constant("Ran far"))) == .complete)
        #expect(try await behaviour(NoteInput(text: .constant("Ran far"), label: "Note")) == .complete)
        #expect(try await behaviour(ConceptField(label: "Name", text: .constant("Run"))) == UIWritingToolsBehavior.none)
        #expect(try await behaviour(ConceptField(label: "Goal", text: .constant("5"), kind: .number)) == UIWritingToolsBehavior.none)
    }

    @Test func outlines() throws {
        func field(_ make: (Binding<String>) -> ConceptField<EmptyView>) throws -> Painted {
            try Painted.inWindow(
                make(.constant("")).environment(\.colorScheme, .light), size: CGSize(width: 200, height: 52))
        }
        let (line, ink) = (NeutralTokens.lineField.light, NeutralTokens.ink.light)
        let surface = NeutralTokens.surface.light
        let plain = try field { ConceptField(label: "A", hideLabel: true, text: $0) }
        #expect(isNear(plain.colour(100, 0.5), line, within: 2))
        #expect(isNear(plain.colour(100, 1.5), surface, within: 1))
        let active = try field { ConceptField(label: "A", hideLabel: true, text: $0, active: true) }
        #expect(isNear(active.colour(100, 0.5), ink, within: 2))
        #expect(isNear(active.colour(100, 1.5), ink, within: 2))
        let off = try field { ConceptField(label: "A", hideLabel: true, text: $0, disabled: true) }
        #expect(isNear(off.colour(100, 0.5), NeutralTokens.line.light, within: 2))
        #expect(isNear(off.colour(100, 4), NeutralTokens.sunken.light, within: 1))
    }

    /// What is typed and its unit stand on one line.
    @Test func aUnitSharesTheValuesBaseline() throws {
        let painted = try Painted.inWindow(
            ConceptField(label: "Goal", hideLabel: true, text: .constant("HH"), unit: "HH")
                .environment(\.colorScheme, .light),
            size: CGSize(width: 200, height: 52))
        /// The lowest dark row between two columns.
        func foot(_ from: Double, _ to: Double) -> Double {
            var lowest = 0.0
            for y in stride(from: 6.0, to: 46, by: 0.25) {
                for x in stride(from: from, to: to, by: 0.25) where painted.colour(x, y).r < 150 { lowest = y }
            }
            return lowest
        }
        #expect(abs(foot(16, 50) - foot(150, 184)) <= 0.5)
    }

    @Test func names() {
        #expect(FieldLabel.name("Name", note: nil) == "Name")
        #expect(FieldLabel.name("Name", note: "optional") == "Name, optional")
        #expect(FieldHint.join("km", "Use a number, like 20.", nil) == "km. Use a number, like 20.")
        #expect(FieldHint.join(nil, nil, nil) == "")
    }

    @Test func cap() {
        func held(_ new: String, was old: String, _ max: Int = 5) -> String { TextCap.held(new, was: old, max: max) }
        #expect(held("abcde", was: "abcd") == "abcde")
        #expect(held("abcdef", was: "abcde") == "abcde")
        #expect(held("abcdefgh", was: "") == "abcde", "a paste is cut")
        // A review over the cap from another app: shorter is let through,
        // longer isn't, and nothing is lost of what was there.
        #expect(held("abcdefg", was: "abcdefgh") == "abcdefg")
        #expect(held("abcdefghi", was: "abcdefgh") == "abcdefgh")
        #expect(held("abcdefgX", was: "abcdefgh") == "abcdefgX")
        // Lengths are UTF-16 units, and no character is split.
        #expect(held("abcd\u{1F3C3}", was: "abcd") == "abcd")
        #expect(held("abc\u{1F3C3}", was: "abc") == "abc\u{1F3C3}")
        #expect(held("\u{1F469}\u{200D}\u{1F680}", was: "") == "\u{1F469}\u{200D}\u{1F680}", "five units, one character")
        #expect(held("a\u{1F469}\u{200D}\u{1F680}", was: "a") == "a")
    }

    /// Every ten, then each under ten.
    @Test func whichCountsAreSpoken() {
        #expect(!CharCount.isWorthHearing(left: 40, was: 41 - 1))
        #expect(CharCount.isWorthHearing(left: 40, was: 41))
        #expect(!CharCount.isWorthHearing(left: 38, was: 39))
        #expect(CharCount.isWorthHearing(left: 9, was: 10))
        #expect(CharCount.isWorthHearing(left: 3, was: 4))
        #expect(CharCount.isWorthHearing(left: 20, was: 55))
        #expect(!CharCount.isWorthHearing(left: 0, was: 0))
    }
}
