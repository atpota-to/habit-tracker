// Scratch, never committed: pictures of an area's page in the states a tap leads to.
import XCTest

nonisolated final class ZZAreaPictures: XCTestCase {
    @MainActor private func open(_ route: String = "area:Body", _ arguments: [String] = ["-spaces"], fixture: String = "areas", large: Bool = false) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-now", "2026-10-18T20:20", "-route", route] + arguments
            + ["-UIPreferredContentSizeCategoryName", large ? "UICTContentSizeCategoryAccessibilityXXXL" : "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }
    @MainActor private func shot(_ name: String, after: Double = 1.2) {
        Thread.sleep(forTimeInterval: after)
        let one = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        one.name = name
        one.lifetime = .keepAlways
        add(one)
    }
    @MainActor private func press(_ app: XCUIApplication, _ words: String, line: UInt = #line) {
        let one = app.buttons[words].firstMatch
        XCTAssertTrue(one.waitForExistence(timeout: 20), words, line: line)
        if one.exists { one.tap() }
    }

    @MainActor private func walk(_ look: String) {
        XCUIDevice.shared.appearance = look == "dark" ? .dark : .light
        let app = open()
        XCTAssertTrue(app.buttons["Add 1 to Water"].waitForExistence(timeout: 90))
        shot("\(look)-page", after: 2)
        press(app, "More for Body"); shot("\(look)-more")
        press(app, "Edit details"); shot("\(look)-details", after: 2)
        let name = app.textFields["Name"].firstMatch
        if name.exists {
            name.tap(); name.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 4))
            press(app, "Save"); shot("\(look)-details-blank")
        }
        press(app, "Cancel")
        press(app, "More for Body"); press(app, "Delete area"); shot("\(look)-delete", after: 2)
        press(app, "Keep it")
        press(app, "Edit"); shot("\(look)-edit")
        press(app, "Add trackers and challenges"); shot("\(look)-add", after: 2)
        if app.switches["Reading"].firstMatch.exists {
            app.switches["Reading"].firstMatch.tap(); app.switches["Autumn kilometres, Challenge"].firstMatch.tap()
            shot("\(look)-add-ticked")
        }
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Add ' AND label MATCHES 'Add [0-9]+'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 1)
        press(app, "Remove Water"); shot("\(look)-edit-removed")
        press(app, "Done")
        app.swipeUp(); shot("\(look)-with-challenge")
    }

    @MainActor func testLight() { walk("light") }
    @MainActor func testDark() { walk("dark") }

    @MainActor func testLarge() {
        XCUIDevice.shared.appearance = .light
        let app = open(large: true)
        XCTAssertTrue(app.buttons["Add 1 to Water"].waitForExistence(timeout: 90))
        shot("large-page", after: 2)
        press(app, "Edit"); shot("large-edit")
        for _ in 0..<8 where !app.buttons["Add trackers and challenges"].isHittable { app.swipeUp() }
        shot("large-edit-end")
        press(app, "Add trackers and challenges"); shot("large-add", after: 2)
        press(app, "Cancel")
        press(app, "More for Body"); press(app, "Delete area"); shot("large-delete", after: 2)
        press(app, "Keep it")
        press(app, "More for Body"); press(app, "Edit details"); shot("large-details", after: 2)
    }

    /// EXPERIMENT: which rows can be dragged.
    @MainActor func testDrags() {
        XCUIDevice.shared.appearance = .light
        var said: [String] = []
        for (name, arguments) in [("asis", []), ("noswipe", ["-tryNoSwipe"]), ("norefresh", ["-tryNoRefresh"]), ("neither", ["-tryNoSwipe", "-tryNoRefresh"])] as [(String, [String])] {
            let app = open("area:Body", ["-spaces"] + arguments)
            _ = app.buttons["Add 1 to Water"].waitForExistence(timeout: 90)
            press(app, "Edit")
            func y(_ of: String) -> CGFloat { app.buttons["Remove \(of)"].firstMatch.frame.minY }
            func order() -> String { ["Run", "Strength", "Stretch", "Water"].sorted { y($0) < y($1) }.joined(separator: ",") }
            let labelled = { (words: String) in app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", words)).firstMatch }
            for (hold, speed) in [(0.8, 200.0), (1.5, 80.0)] {
                labelled("Water").press(forDuration: hold, thenDragTo: labelled("Run"), withVelocity: XCUIGestureVelocity(speed), thenHoldForDuration: 0.6)
                Thread.sleep(forTimeInterval: 1.5)
                said.append("DRAG \(name) hold \(hold) speed \(speed): \(order())")
            }
            labelled("Weight").swipeLeft()
            shot("drag-\(name)-swiped")
            app.terminate()
        }
        XCTFail(said.joined(separator: " | "))
    }

    /// Its other states.
    @MainActor func testStates() {
        XCUIDevice.shared.appearance = .light
        for (name, route, arguments) in [
            ("nospaces", "area:Body", ["-spaces", "off"]),
            ("held", "area:Body", ["-spaces", "-social", "-pds", "hold"]),
            ("offline", "area:Body", ["-spaces", "-offline"]),
            ("firstload-hold", "area:Body", ["-spaces", "-first-load", "hold"]),
            ("firstload-fail", "area:Body", ["-spaces", "-first-load", "fail"]),
            ("gone", "/profile/alexrivera.bsky.social/to.atpota.tracker.folder/nothere", ["-spaces"]),
        ] {
            let app = open(route, arguments)
            shot("state-\(name)", after: 8)
            app.terminate()
        }
    }
}
