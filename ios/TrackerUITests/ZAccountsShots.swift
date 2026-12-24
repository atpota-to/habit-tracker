// Scratch: never committed.
import XCTest

nonisolated final class ZAccountsShots: XCTestCase {
    @MainActor private func shoot(_ name: String, _ theme: String) {
        Thread.sleep(forTimeInterval: 0.9)
        let device = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let shot = XCUIScreen.main.screenshot(), file = "\(name)-\(device)-\(theme).png"
        try? shot.pngRepresentation.write(to: URL(fileURLWithPath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a517-accounts/\(file)"))
        let kept = XCTAttachment(screenshot: shot)
        kept.name = file
        kept.lifetime = .keepAlways
        add(kept)
    }

    @MainActor private func open(_ arguments: String...) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-accounts", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"] + arguments
        app.launch()
        return app
    }

    @MainActor private func account(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch
    }

    @MainActor private func walk(_ theme: String) {
        var app = open("-social", "-route", "/settings", "-sheet", "accounts")
        _ = app.switches["Edit"].waitForExistence(timeout: 90)
        shoot("list", theme)
        app.switches["Edit"].tap()
        shoot("edit", theme)
        app.switches["Done"].tap()
        app.buttons["Add an account"].tap()
        _ = app.buttons["Back"].waitForExistence(timeout: 10)
        shoot("add", theme)
        app.buttons["Continue"].tap()
        shoot("problem", theme)
        app.textFields["Your handle"].typeText("samlee.bsky.social\n")
        _ = app.buttons["Not you?"].waitForExistence(timeout: 20)
        shoot("found", theme)

        app = open("-offline", "-route", "/settings")
        let units = app.buttons["Units"].firstMatch
        _ = units.waitForExistence(timeout: 60)
        units.tap()
        app.buttons["Imperial"].firstMatch.tap()
        app.buttons["Done"].tap()
        app.buttons["Accounts"].firstMatch.tap()
        _ = app.switches["Edit"].waitForExistence(timeout: 10)
        account("Jonas Berg", in: app).tap()
        shoot("offline", theme)
        account("Mira Okafor", in: app).tap()
        shoot("switching", theme)
        _ = app.buttons["Stay"].waitForExistence(timeout: 15)
        shoot("pending", theme)
        app.buttons["Stay"].tap()
        shoot("stayed", theme)
    }

    @MainActor func testLight() {
        XCUIDevice.shared.appearance = .light
        walk("light")
    }

    @MainActor func testDark() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        walk("dark")
    }

    @MainActor func testLargest() {
        XCUIDevice.shared.appearance = .light
        let size = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-accounts", "-social", "-route", "/settings", "-sheet", "accounts"] + size
        app.launch()
        _ = app.switches["Edit"].waitForExistence(timeout: 90)
        shoot("list-ax5", "light")
        app.switches["Edit"].tap()
        shoot("edit-ax5", "light")
        app.switches["Done"].tap()
        app.buttons["Add an account"].tap()
        let field = app.textFields["Your handle"]
        _ = field.waitForExistence(timeout: 10)
        field.tap()
        field.typeText("samlee.bsky.social\n")
        _ = app.buttons["Not you?"].waitForExistence(timeout: 20)
        shoot("found-ax5", "light")
    }
}
