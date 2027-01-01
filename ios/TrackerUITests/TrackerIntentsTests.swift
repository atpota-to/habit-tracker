// The intents through the system, as Siri and Shortcuts run them
// (docs/ios/port/21-appintents-siri.md §15): over the sample account, with its
// day moved to today, since an intent's day is the phone's.

import AppIntentsTesting
import XCTest

nonisolated final class TrackerIntentsTests: XCTestCase {
    private let definitions = IntentDefinitions(bundleIdentifier: "app.ethogram")

    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let day = Date.now.formatted(Date.ISO8601FormatStyle(timeZone: .current).year().month().day())
        let app = XCUIApplication()
        app.launchArguments = ["-fixture"] + arguments + ["-now", "\(day)T20:30"]
        app.launch()
        XCTAssertTrue(app.buttons["Trackers"].firstMatch.waitForExistence(timeout: 60))
        return app
    }

    @MainActor func testLogWater() async throws {
        _ = open("default")
        let water = try await definitions.entities["NumberTrackerEntity"].entities(matching: "Water")
        XCTAssertEqual(water.count, 1)
        let result = try await definitions.intents["LogValueIntent"].makeIntent(tracker: water[0], value: 3.0).run()
        let logged: Double = try result.value
        XCTAssertEqual(logged, 3)
    }

    /// Only yes or no trackers are offered to be marked done, and one that
    /// logs itself never is.
    @MainActor func testWhatIsOffered() async throws {
        _ = open("connected")
        let habits = try await definitions.entities["HabitEntity"].suggestedEntities()
        XCTAssertEqual(try Set(habits.map { try $0.name as String }), ["Meditate", "Stretch"])
        let numbers = try await definitions.entities["NumberTrackerEntity"].suggestedEntities()
        XCTAssertFalse(try numbers.contains { try $0.name as String == "Posts" })
    }

    /// Siri knows which tracker is on screen: the page's own, and nobody
    /// else's.
    @MainActor func testAPageNamesItsTracker() async throws {
        let app = open("default")
        let water = try await definitions.entities["TrackerEntity"].entities(matching: "Water")
        try await definitions.intents["OpenTrackerIntent"].makeIntent(target: water[0]).run()
        XCTAssertTrue(app.buttons["Edit Water"].waitForExistence(timeout: 20))
        let annotations = try await definitions.entities["TrackerEntity"].viewAnnotations()
        XCTAssertEqual(try annotations.map { try $0.entity.name as String }, ["Water"])
    }

    /// A widget's button for logging (21 §10.4, §10.5): the tracker's page
    /// with its log sheet up, ready to take a figure.
    @MainActor func testAWidgetsButtonOpensTheLogSheet() async throws {
        let app = open("default")
        let run = try await definitions.entities["TrackerEntity"].entities(matching: "Run")
        XCTAssertEqual(run.count, 1)
        try await definitions.intents["OpenLogSheetIntent"].makeIntent(tracker: run[0]).run()
        XCTAssertTrue(app.descendants(matching: .any)["Run in km"].firstMatch.waitForExistence(timeout: 20), "the log sheet")
    }

    @MainActor func testOpeningFromSiri() async throws {
        let app = open("default")
        try await definitions.intents["OpenFriendsIntent"].makeIntent().run()
        XCTAssertTrue(app.staticTexts["Friends’ check-ins are coming online"].waitForExistence(timeout: 20))
        try await definitions.intents["StartCheckinIntent"].makeIntent().run()
        XCTAssertTrue(app.buttons["Leave the check-in. Answers so far are saved"].waitForExistence(timeout: 20))
    }

    /// "Start a timer", with none named: the sample account has one, so it
    /// isn't asked which, and the app shows it running.
    @MainActor func testStartingTheUsualTimer() async throws {
        let app = open("default")
        XCTAssertFalse(app.buttons["Stop Reading"].exists)
        try await definitions.intents["StartTimerIntent"].makeIntent().run()
        XCTAssertTrue(app.buttons["Stop Reading"].waitForExistence(timeout: 20))
        // Left running, its Live Activity outlives the test. The system ends it
        // when the app is next installed, and starts the app to say so: just
        // before the next test does, whose arguments then never reach it.
        // The sample day stands still, so it ran for no time: it stops, nothing
        // is logged, and the intent has no session to give back.
        _ = try? await definitions.intents["StopTimerIntent"].makeIntent().run()
        XCTAssertTrue(app.buttons["Stop Reading"].waitForNonExistence(timeout: 20))
    }

    /// Settings ends with the way to them in the Shortcuts app, clear of the
    /// tab bar.
    @MainActor func testSettingsOpensShortcuts() {
        let app = open("default", "-route", "/settings")
        let link = app.buttons.matching(NSPredicate(format: "label ENDSWITH 'shortcuts' AND NOT label BEGINSWITH 'Keyboard'")).firstMatch
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.swipeUp() }
        XCTAssertTrue(link.isHittable)
        let picture = XCTAttachment(screenshot: app.screenshot())
        picture.lifetime = .keepAlways
        add(picture)
    }

    @MainActor func testSignedOut() async throws {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "signed-out"]
        app.launch()
        let offered = try await definitions.entities["TrackerEntity"].suggestedEntities()
        XCTAssertTrue(offered.isEmpty)
        do {
            try await definitions.intents["StopTimerIntent"].makeIntent().run()
            XCTFail("There is no account to stop one of")
        } catch {
            XCTAssertTrue("\(error)".contains("Open the app and sign in first."), "\(error)")
        }
    }
}
