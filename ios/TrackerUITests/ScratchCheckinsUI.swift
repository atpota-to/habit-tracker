// Scratch, never committed: pictures of what only a finger brings up.
import XCTest

nonisolated final class ScratchCheckinsUI: XCTestCase {
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 0.7)
        let png = XCUIScreen.main.screenshot().pngRepresentation
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        try? png.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a53-checkins/ui-\(name)-\(device).png"))
    }

    @MainActor func testPictures() {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/check-ins"]
        app.launch()
        _ = app.buttons["Change the order"].waitForExistence(timeout: 60)
        app.buttons["Change the order"].tap()
        shot("order")
        let from = app.staticTexts["Evening"].firstMatch, to = app.staticTexts["Mood"].firstMatch
        from.press(forDuration: 0.8, thenDragTo: to, withVelocity: 200, thenHoldForDuration: 0.4)
        shot("order-after-drag")
        app.buttons["Done"].tap()
        app.buttons["New check-in"].tap()
        _ = app.buttons["Create check-in"].waitForExistence(timeout: 10)
        app.buttons["Create check-in"].tap()
        shot("name-error")
        app.typeText("Lunch")
        app.buttons["Create check-in"].tap()
        shot("trackers-error")
        app.navigationBars.buttons.firstMatch.tap()
        shot("leave")
        app.buttons["Keep editing"].firstMatch.tap()
        shot("stayed")
        let random = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'At random moments'")).firstMatch
        for _ in 0..<12 where !(random.exists && random.isHittable) { app.swipeUp(velocity: 900) }
        random.tap()
        shot("random")
        let count = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'A number of times'")).firstMatch
        for _ in 0..<4 where !(count.exists && count.isHittable) { app.swipeUp(velocity: 500) }
        count.tap()
        shot("count")
        app.terminate()
        app.launchArguments = ["-fixture", "default", "-route", "/check-ins/evening"]
        app.launch()
        let delete = app.buttons["Delete this check-in"]
        _ = app.staticTexts["Evening check-in"].waitForExistence(timeout: 60)
        for _ in 0..<14 where !(delete.exists && delete.isHittable) { app.swipeUp(velocity: 1200) }
        shot("evening-end")
        delete.tap()
        shot("delete")
    }
}
