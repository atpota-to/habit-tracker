// Words typed on the keyboard on screen, a tap for each letter.
//
// `typeText` is a hardware keyboard to the app, so an iPad puts its own away in
// the middle of showing it. Now and then UIKit is told that an animation of that
// keyboard's bar started twice and stopped once; XCTest counts those, so every
// later step waits its 60 s for an app that is idle (ios/Tools/README.md).

import XCTest

extension XCUIApplication {
    /// Letters and spaces only: the first plane of the keyboard has no others.
    @MainActor func tapKeys(_ words: String, file: StaticString = #filePath, line: UInt = #line) {
        guard keyboards.firstMatch.waitForExistence(timeout: 10) else {
            return XCTFail("no keyboard on screen", file: file, line: line)
        }
        for letter in words {
            let label = letter == " " ? "space" : String(letter)
            // The keys say their letters as Shift has them.
            if !keyboards.keys[label].exists { keyboards.buttons["shift"].firstMatch.tap() }
            keyboards.keys[label].tap()
        }
    }
}
