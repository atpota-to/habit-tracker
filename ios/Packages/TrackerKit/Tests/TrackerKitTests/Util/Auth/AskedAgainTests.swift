import Testing

@testable import TrackerKit

/// Words that ask for a second press before something is lost.
@Suite struct AskedAgainTests {
    private static let came = ContinuousClock.now
    private static func after(_ seconds: Double) -> ContinuousClock.Instant { came + .seconds(seconds) }

    /// The second half of a double press answers nothing: nobody has read them.
    @Test(arguments: [(0, false), (0.15, false), (0.45, false), (0.6, true), (59.9, true), (60, false), (-3600, false)])
    func aPressAnswersWordsThatWereRead(seconds: Double, isAnswered: Bool) {
        #expect(AskedAgain("a", at: Self.came).isAnswered(for: "a", at: Self.after(seconds)) == isAnswered)
        #expect(!AskedAgain("a", at: Self.came).isAnswered(for: "b", at: Self.after(seconds)))
    }

    /// Pressed too soon, the same words stay up, and have been since they came.
    @Test func theSameWordsHaveBeenUpSinceTheyCame() {
        let first = AskedAgain("a", at: Self.came)
        let second = AskedAgain("a", at: Self.after(0.3), after: first)
        #expect(second.isAnswered(for: "a", at: Self.after(0.7)))
        // A minute later they are said anew, and another account's always are.
        #expect(!AskedAgain("a", at: Self.after(60), after: first).isAnswered(for: "a", at: Self.after(60.3)))
        #expect(!AskedAgain("b", at: Self.after(0.5), after: first).isAnswered(for: "b", at: Self.after(0.9)))
    }
}
