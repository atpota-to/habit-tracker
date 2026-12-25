// What the on-device model suggests, as a finger meets it
// (docs/ios/port/22-foundation-models.md §11.2, §11.4, §12): Shape it, a typed
// idea in first run and a check-in question's Suggest, over the sample model
// (App/Preview/PreviewIntelligence.swift). How each fills a draft in is
// SuggestionTests'.

import XCTest

nonisolated final class SuggestionsUITests: XCTestCase {
    @MainActor private static var label: String {
        "Suggested by Apple Intelligence on this \(UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone")."
    }

    @MainActor private func open(_ model: String?, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + arguments
            + (model.map { ["-intelligence", $0] } ?? [])
        app.launch()
        return app
    }

    @MainActor private func says(_ words: String, in app: XCUIApplication) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }

    @MainActor private func bring(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: 900) }
    }

    @MainActor private func search(_ words: String, in app: XCUIApplication) {
        let search = app.searchFields["Search tracker ideas"]
        XCTAssertTrue(search.waitForExistence(timeout: 90))
        search.tap()
        search.typeText(words)
    }

    @MainActor func testShapeItFillsTheFlowIn() throws {
        let app = open("ready", "-fixture", "default", "-route", "/trackers/new")
        search("piano", in: app)
        let shape = app.buttons["Shape it"]
        XCTAssertTrue(shape.waitForExistence(timeout: 10))
        shape.tap()
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        XCTAssertEqual(name.value as? String, "Piano practice")
        XCTAssertTrue(says(Self.label, in: app).exists)
        try auditPage(app, "Shape it's details")
        // Nothing is made, and everything can be changed or left.
        app.buttons["Cancel the new tracker"].tap()
        XCTAssertTrue(app.staticTexts["Leave without making Piano practice?"].waitForExistence(timeout: 10))
    }

    /// Return shapes what no idea was found for.
    @MainActor func testWhyNothingWasShaped() {
        let app = open("busy", "-fixture", "default", "-route", "/trackers/new")
        search("zzz\n", in: app)
        XCTAssertTrue(says("Try again in a moment.", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Shape it"].isEnabled)
        XCTAssertTrue(app.staticTexts["What do you want to track?"].exists)
    }

    @MainActor func testATypedIdeaIsShapedInPlace() {
        let app = open("ready", "-fixture", "first-run")
        let own = app.textFields["Something else to track"].firstMatch
        XCTAssertTrue(own.waitForExistence(timeout: 90))
        own.tap()
        own.typeText("Language practice\n")
        XCTAssertTrue(app.staticTexts["1 picked"].waitForExistence(timeout: 5))
        XCTAssertTrue(says(Self.label, in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(app.switches["Language practice, time spent"].firstMatch.value as? String, "1")
    }

    @MainActor func testSuggestFillsTheQuestion() throws {
        let app = open("ready", "-fixture", "default", "-route", "/check-ins/evening")
        let suggest = app.buttons["Suggest a question for Run"], field = app.textFields["Question for Run"]
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 90))
        bring(suggest, in: app)
        suggest.tap()
        XCTAssertTrue(says(Self.label, in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(field.value as? String, "How far did you run today?")
        try auditPage(app, "Suggest", inAHeldRow: Self.label)
        // The next is another way to put it, and typing in it makes it theirs.
        suggest.tap()
        XCTAssertTrue(field.wait(for: \.isEnabled, toEqual: true, timeout: 5))
        let second = NSPredicate(format: "value == %@", "Did you get out for a run today?")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: second, object: field)], timeout: 10), .completed)
        field.tap()
        field.typeText(" Yes?")
        XCTAssertTrue(says(Self.label, in: app).waitForNonExistence(timeout: 5))
        XCTAssertTrue(app.buttons["Save changes"].exists)
    }

    /// The first suggestion brings the Save bar up, which must not cover it.
    @MainActor func testASuggestionIsNotUnderTheSaveBar() {
        let app = open("ready", "-fixture", "default", "-route", "/check-ins/evening")
        let suggest = app.buttons["Suggest a question for Run"]
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 90))
        // As low on the page as it can be pressed.
        for _ in 0..<40 where !(suggest.exists && suggest.isHittable) {
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.6))
            from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: -70)), withVelocity: .slow, thenHoldForDuration: 0.2)
        }
        suggest.tap()
        let label = says(Self.label, in: app), save = app.buttons["Save changes"]
        XCTAssertTrue(label.waitForExistence(timeout: 10) && save.waitForExistence(timeout: 5))
        // Clear of the bar's fade, too.
        let clear = expectation(for: NSPredicate { _, _ in MainActor.assumeIsolated { label.frame.maxY <= save.frame.minY - 32 } }, evaluatedWith: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [clear], timeout: 5), .completed, "\(label.frame) under \(save.frame)")
        XCTAssertTrue(app.textFields["Question for Run"].isHittable)
    }

    /// Without a model none of it is there, and nothing says so.
    @MainActor func testWithoutAModel() {
        for model in ["turnedOff", "notThisDevice", "preparing"] {
            let app = open(model, "-fixture", "default", "-route", "/trackers/new")
            search("piano", in: app)
            XCTAssertTrue(app.buttons["Cancel the new tracker"].exists)
            XCTAssertFalse(app.buttons["Shape it"].waitForExistence(timeout: 2), model)
            app.terminate()
        }
        let app = open(nil, "-fixture", "default", "-route", "/check-ins/evening")
        XCTAssertTrue(app.staticTexts["Evening check-in"].waitForExistence(timeout: 90))
        bring(app.textFields["Question for Run"], in: app)
        XCTAssertFalse(app.buttons["Suggest a question for Run"].exists)
    }
}
