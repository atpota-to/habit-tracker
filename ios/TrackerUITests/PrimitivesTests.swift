// What a press and the keyboard do to the primitives, and what VoiceOver
// reads, over the design gallery's examples (docs/ios/port/
// 10-design-system.md §9). The audits are GalleryAuditTests'.

import XCTest

nonisolated final class PrimitivesTests: XCTestCase {
    @MainActor private func open(_ section: String, _ group: String) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = [
            "-gallery", "\(section)/\(group)", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()
        return app
    }

    // MARK: Actions

    @MainActor func testABusyButtonKeepsItsNameAndIgnoresAPress() {
        let app = open("actions", "States")
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 30))
        XCTAssertEqual(save.value as? String ?? "", "")
        save.tap()
        XCTAssertTrue(app.staticTexts["Saves so far: 1"].waitForExistence(timeout: 5))
        XCTAssertEqual(save.value as? String, "Saving")
        save.tap()
        XCTAssertTrue(app.staticTexts["Saves so far: 1"].exists, "the second press did nothing")
        XCTAssertTrue(save.wait(for: \.valueText, toEqual: "", timeout: 10))
    }

    @MainActor func testATargetRunsAnActionOrOpensAPage() {
        let app = open("actions", "Where a press leads")
        XCTAssertTrue(app.buttons["Press"].waitForExistence(timeout: 30))
        app.buttons["Press"].tap()
        XCTAssertTrue(app.staticTexts["Presses so far: 1"].waitForExistence(timeout: 5))
        app.buttons["Open"].tap()
        XCTAssertTrue(app.staticTexts["A page further in"].waitForExistence(timeout: 5))
    }

    @MainActor func testAPickGroupChoosesOne() {
        let app = open("actions", "On a check-in card")
        let ten = app.buttons["10 km"].firstMatch
        XCTAssertTrue(ten.waitForExistence(timeout: 30))
        XCTAssertTrue(app.buttons["5.9 km, reaches 20"].firstMatch.isSelected)
        ten.tap()
        XCTAssertTrue(ten.isSelected)
        XCTAssertFalse(app.buttons["5.9 km, reaches 20"].firstMatch.isSelected)
    }

    // MARK: Fields

    @MainActor func testReturnGoesToTheNextFieldAndACapHolds() {
        let app = open("fields", "The details")
        let name = app.textFields["Name"].firstMatch
        let asks = app.textFields["What the check-in asks"].firstMatch
        XCTAssertTrue(name.waitForExistence(timeout: 30))
        // The box takes the tap, not only its words.
        name.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
        name.typeText("ning now")
        XCTAssertEqual(name.value as? String, "Runni", "five at the most")
        name.typeText("\n")
        asks.typeText("!")
        XCTAssertTrue((asks.value as? String ?? "").contains("!"), "the screen's own focus reached the field")
    }

    @MainActor func testClearKeepsTheFocus() {
        let app = open("fields", "Search")
        let people = app.searchFields["Find people"].firstMatch
        XCTAssertTrue(people.waitForExistence(timeout: 30))
        XCTAssertEqual(people.value as? String, "mira")
        app.buttons["Clear search"].firstMatch.tap()
        XCTAssertFalse(app.buttons["Clear search"].exists)
        people.typeText("sam")
        XCTAssertEqual(people.value as? String, "sam")
    }
}

extension XCUIElement {
    fileprivate var valueText: String { value as? String ?? "" }
}
