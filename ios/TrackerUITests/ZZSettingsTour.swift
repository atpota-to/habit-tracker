import XCTest

nonisolated final class ZZSettingsTour: XCTestCase {
    @MainActor private func open(_ route: String, _ fixture: String = "default", _ more: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-route", route, "-fixture", fixture] + more
        app.launch()
        _ = app.staticTexts.firstMatch.waitForExistence(timeout: 60)
        return app
    }

    @MainActor private func snap(_ name: String) {
        Thread.sleep(forTimeInterval: 0.6)
        let png = XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.7)
        try? png?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a59-settings/tour/\(name).jpg"))
    }

    @MainActor private func pages(_ app: XCUIApplication, _ name: String, _ count: Int) {
        for i in 0..<count {
            snap("\(name)-\(i)")
            if i < count - 1 {
                app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.78))
                    .press(forDuration: 0.02, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.12)), withVelocity: .fast, thenHoldForDuration: 0.1)
            }
        }
    }

    @MainActor func test1Page() {
        let app = open("settings:Run")
        pages(app, "run", 5)
    }

    @MainActor func test2Save() {
        let app = open("settings:Run")
        let name = app.textFields["Name"]
        XCTAssertTrue(name.waitForExistence(timeout: 60))
        name.tap()
        name.typeText(" club")
        snap("save-keyboard")
        app.buttons["Return"].firstMatch.tap()
        snap("save-bar")
        app.navigationBars.buttons.firstMatch.tap()
        snap("save-leave")
        if app.buttons["Keep editing"].exists { app.buttons["Keep editing"].tap() }
        app.buttons["Save changes"].firstMatch.tap()
        snap("save-saved")
    }

    @MainActor func test3Metrics() {
        let app = open("settings:Strength/metrics", "metrics")
        let row = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Heaviest'")).firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        snap("metrics-open")
        app.buttons["Add a metric"].firstMatch.tap()
        snap("metrics-add")
        pages(app, "metrics-after", 2)
    }

    @MainActor func test4Connection() {
        let app = open("settings:Links shared/connection", "connected")
        let connect = app.buttons["Connect it"].firstMatch
        XCTAssertTrue(connect.waitForExistence(timeout: 60))
        connect.tap()
        Thread.sleep(forTimeInterval: 2)
        snap("conn-sources")
        let posts = app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH 'Bluesky posts'")).firstMatch
        if posts.waitForExistence(timeout: 10) { posts.tap() }
        Thread.sleep(forTimeInterval: 3)
        pages(app, "conn-form", 3)
    }

    @MainActor func test5More() {
        let app = open("settings:Run/more")
        let csv = app.buttons["Export CSV"].firstMatch
        XCTAssertTrue(csv.waitForExistence(timeout: 60))
        app.buttons["Delete Run"].firstMatch.tap()
        snap("more-delete")
        app.buttons["Keep it"].firstMatch.tap()
        csv.tap()
        Thread.sleep(forTimeInterval: 3)
        snap("more-share")
    }

    @MainActor func test6Goal() {
        let app = open("settings:Books/goal", "pace")
        _ = app.staticTexts["Goal"].firstMatch.waitForExistence(timeout: 60)
        pages(app, "goal", 4)
    }

    @MainActor func test7Steps() {
        let app = open("settings:Kitchen reno/input")
        _ = app.staticTexts["How you log it"].firstMatch.waitForExistence(timeout: 60)
        pages(app, "steps", 2)
        let link = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Link'")).firstMatch
        if link.exists { link.tap(); snap("steps-link") }
    }

    @MainActor func test8Columns() {
        let app = open("settings:Strength/input", "private-fields", "-spaces")
        _ = app.staticTexts["How you log it"].firstMatch.waitForExistence(timeout: 60)
        pages(app, "columns", 4)
    }

    @MainActor func test9Game() {
        let app = open("settings:Cribbage/input", "legacy-extra,metrics")
        _ = app.staticTexts["How you log it"].firstMatch.waitForExistence(timeout: 60)
        pages(app, "game", 3)
    }
}
