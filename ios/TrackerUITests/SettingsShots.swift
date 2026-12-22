// Scratch: every settings sheet and page, in both themes. Not committed.
import XCTest

nonisolated final class SettingsShots: XCTestCase {
    static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a515-settings/ui/"
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture"] + (arguments.first == "-fixture" ? Array(arguments.dropFirst()) : ["default"] + arguments) + ["-route", route]
        app.launch()
        return app
    }
    @MainActor private func shot(_ name: String, _ app: XCUIApplication, wait: Double = 0.8) {
        Thread.sleep(forTimeInterval: wait)
        let theme = ProcessInfo.processInfo.environment["THEME"] ?? "light"
        let pad = UIDevice.current.userInterfaceIdiom == .pad ? "ipad" : "iphone"
        let image = XCUIScreen.main.screenshot().image
        let size = CGSize(width: image.size.width / (pad == "ipad" ? 1.2 : 1), height: image.size.height / (pad == "ipad" ? 1.2 : 1))
        let format = UIGraphicsImageRendererFormat(); format.scale = 1.6
        let small = UIGraphicsImageRenderer(size: size, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        try? small.pngData()?.write(to: URL(filePath: Self.out + "\(name)-\(pad)-\(theme).png"))
    }
    override func setUp() async throws {
        await MainActor.run { XCUIDevice.shared.appearance = ProcessInfo.processInfo.environment["THEME"] == "dark" ? .dark : .light }
    }

    @MainActor func testSheets() {
        let app = open("/settings", "-stripe", "supporter")
        XCTAssertTrue(app.buttons["Pause check-ins"].waitForExistence(timeout: 60))
        shot("settings-top", app)
        for (row, name, out) in [
            ("Pause check-ins", "pause", "Cancel"), ("New trackers start as", "visibility", "Done"),
            ("Who can like and reply", "engagement", "Done"), ("Show my streak on my profile", "streak", "Done"),
            ("Post to Bluesky as you log", "autoshare", "Done"), ("Theme", "theme", "Done"), ("Units", "units", "Done"),
            ("Your data", "data", "Cancel"), ("Agent access", "agent", "Close"), ("Support the app", "support", "Done"),
        ] {
            guard app.buttons[row].firstMatch.waitForExistence(timeout: 5) else { XCTFail("no row \(row)"); continue }
            app.buttons[row].firstMatch.tap()
            let close = app.buttons[out].firstMatch
            guard close.waitForExistence(timeout: 10) else { XCTFail(row); shot("fail-\(name)", app); continue }
            shot("sheet-\(name)", app)
            close.tap()
            _ = close.waitForNonExistence(timeout: 10)
        }
        app.swipeUp(); app.swipeUp(); app.swipeUp()
        shot("settings-end", app)
        app.buttons["Sign out"].tap()
        _ = app.buttons["Stay signed in"].waitForExistence(timeout: 5)
        shot("sheet-signout", app)
        print("TREE \(app.debugDescription)")
    }

    @MainActor func testPages() {
        var app = open("/settings/spaces"); _ = app.staticTexts["Private spaces"].waitForExistence(timeout: 60); shot("spaces-off", app, wait: 1.5)
        app = open("/settings/spaces", "-spaces"); _ = app.staticTexts["Just you"].waitForExistence(timeout: 60); shot("spaces-on", app, wait: 1.5)
        app.swipeUp(); shot("spaces-on-end", app)
        app = open("/settings/spaces", "-fixture", "private-fields", "-spaces"); _ = app.staticTexts["Just you"].waitForExistence(timeout: 60); shot("spaces-fields", app, wait: 1.5)
        app = open("/settings/invites"); _ = app.staticTexts["Invite friends"].waitForExistence(timeout: 60); shot("invites", app, wait: 1.5)
        app = open("/settings/invites", "-social"); _ = app.staticTexts["Invite friends"].waitForExistence(timeout: 60); shot("invites-social", app, wait: 1.5)
        app.swipeUp(); shot("invites-social-end", app)
        app = open("/settings/invites", "-social", "error"); _ = app.staticTexts["Invite friends"].waitForExistence(timeout: 60); shot("invites-error", app, wait: 2.5)
        app = open("/settings/blocked", "-social"); _ = app.staticTexts["Blocked accounts"].waitForExistence(timeout: 60); shot("blocked", app, wait: 1.5)
        app = open("/settings/blocked"); _ = app.staticTexts["Blocked accounts"].waitForExistence(timeout: 60); shot("blocked-default", app, wait: 1.5)
        app = open("/settings/blocked", "-first-load", "fail", "-cold"); _ = app.buttons["Try again"].waitForExistence(timeout: 60); shot("blocked-failed", app, wait: 1.5)
        app = open("/settings/blocked", "-first-load", "hold", "-cold"); _ = app.staticTexts["Blocked accounts"].waitForExistence(timeout: 60); shot("blocked-loading", app, wait: 1.5)
        app = open("/settings", "-first-load", "fail", "-cold"); _ = app.buttons["Your data"].waitForExistence(timeout: 60); shot("settings-failed", app, wait: 1.5)
        app.buttons["Your data"].tap(); _ = app.buttons["Try again"].firstMatch.waitForExistence(timeout: 10); shot("data-failed", app)
        app = open("/settings"); _ = app.buttons["Your data"].waitForExistence(timeout: 60)
        for _ in 0..<5 where !app.buttons["Acknowledgements"].isHittable { app.swipeUp() }
        app.buttons["Acknowledgements"].tap(); shot("acknowledgements", app, wait: 1.5)
    }

    @MainActor func testInvites() {
        let app = open("/settings/invites", "-social", "-referrals", "3"); _ = app.staticTexts["Invite friends"].waitForExistence(timeout: 60); shot("invites-3", app, wait: 1.5)
        app.swipeUp(); shot("invites-3-end", app)
    }

    @MainActor func testReferral() {
        let app = open("/settings", "-referral", "Mira", "-social")
        let row = app.buttons["You were invited"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        for _ in 0..<6 where !row.isHittable { app.swipeUp() }
        shot("settings-invited", app)
        row.tap()
        XCTAssertTrue(app.buttons["No thanks"].waitForExistence(timeout: 10))
        shot("sheet-referral", app, wait: 1.5)
        app.buttons["Yes, they did"].tap()
        XCTAssertTrue(app.buttons["No thanks"].waitForNonExistence(timeout: 10))
        shot("referral-answered", app, wait: 0.5)
        let off = open("/settings", "-offline")
        _ = off.buttons["Pause check-ins"].waitForExistence(timeout: 60)
        shot("offline-settings", off, wait: 1)
        let invites = open("/settings/invites", "-social", "-offline"); _ = invites.staticTexts["Invite friends"].waitForExistence(timeout: 60); shot("offline-invites", invites, wait: 1.5)
        let blocked = open("/settings/blocked", "-social", "-offline"); _ = blocked.staticTexts["Blocked accounts"].waitForExistence(timeout: 60); shot("offline-blocked", blocked, wait: 1)
    }

    @MainActor func testLargest() {
        let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]
        func open(_ route: String, _ more: [String] = []) -> XCUIApplication {
            continueAfterFailure = true
            let app = XCUIApplication()
            app.launchArguments = ["-fixture", "default", "-route", route] + more + big
            app.launch()
            return app
        }
        var app = open("/settings")
        _ = app.buttons["Pause check-ins"].waitForExistence(timeout: 60)
        shot("large-settings", app, wait: 1)
        for (row, name, out) in [("Pause check-ins", "pause", "Cancel"), ("Who can like and reply", "engagement", "Done"), ("Your data", "data", "Cancel"), ("Agent access", "agent", "Close")] {
            for _ in 0..<8 where !app.buttons[row].firstMatch.isHittable { app.swipeUp() }
            app.buttons[row].firstMatch.tap()
            let close = app.buttons[out].firstMatch
            guard close.waitForExistence(timeout: 10) else { shot("fail-large-\(name)", app); continue }
            shot("large-\(name)", app)
            close.tap()
            _ = close.waitForNonExistence(timeout: 10)
        }
        for _ in 0..<8 { app.swipeUp() }
        shot("large-settings-end", app)
        app = open("/settings/spaces", ["-spaces"]); _ = app.staticTexts["Just you"].waitForExistence(timeout: 60); shot("large-spaces", app, wait: 1)
        app = open("/settings/blocked", ["-social"]); _ = app.staticTexts["Blocked accounts"].waitForExistence(timeout: 60); shot("large-blocked", app, wait: 1)
    }

    @MainActor func testExport() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Your data"].waitForExistence(timeout: 60))
        app.buttons["Your data"].tap()
        app.buttons["Download"].tap()
        shot("export", app, wait: 9)
        print("TREE \(app.debugDescription)")
        let save = app.buttons.matching(NSPredicate(format: "label IN {'Save', 'Move', 'Done', 'Export'}")).firstMatch
        if save.waitForExistence(timeout: 5) { save.tap() }
        shot("export-saved", app, wait: 3)
    }
}
