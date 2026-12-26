// Words typed on the keyboard on screen, a tap for each letter
// (docs/ios/README.md "How to build, test and shoot it").
//
// To the app, `typeText` is a hardware keyboard, so an iPad puts its own away.
// UIKit is then sometimes told that an animation of that keyboard started twice
// and stopped once. XCTest counts those, and waits 60 s before every later step
// for an app that is idle. A tapped key leaves the keyboard alone.

import XCTest

extension XCUIApplication {
    /// Letters and spaces: the keyboard's first page has no others.
    @MainActor func tapKeys(_ words: String, file: StaticString = #filePath, line: UInt = #line) {
        guard keyboards.firstMatch.waitForExistence(timeout: 10) else {
            return XCTFail("no keyboard on screen: the simulator may have a hardware one connected", file: file, line: line)
        }
        for letter in words {
            let label = letter == " " ? "space" : String(letter)
            // A key is named by the letter it would write, so Shift changes it.
            if !keyboards.keys[label].exists { keyboards.buttons["shift"].firstMatch.tap() }
            keyboards.keys[label].tap()
        }
    }
}
