// TEMPORARY, never landed: what left-files did not try.
import XCTest

nonisolated final class LeftCheckProbe: XCTestCase {
    private static let dir = (try? String(contentsOfFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/left-files-check/now", encoding: .utf8))?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "/nowhere"
    private static let common = ["-real-places", "-spaces", "-social", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]

    private func mark(_ name: String, _ wait: Double = 120) {
        let flow = self.name.components(separatedBy: " test").last?.trimmingCharacters(in: CharacterSet(charactersIn: "]() ")) ?? "x"
        let base = "\(Self.dir)/\(flow)-\(name)"
        XCTAssertTrue(FileManager.default.createFile(atPath: base + ".ready", contents: nil), "no mark at \(base)")
        let end = Date().addingTimeInterval(wait)
        while !FileManager.default.fileExists(atPath: base + ".done"), Date() < end { Thread.sleep(forTimeInterval: 0.2) }
        print("PROBE marked \(flow)-\(name)")
    }

    private func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    @MainActor private func open(_ route: String, _ fixture: String = "private-fields", _ more: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + Self.common + more
        app.launch()
        return app
    }

    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        try? app.screenshot().pngRepresentation.write(to: URL(filePath: "\(Self.dir)/\(name).png"))
    }

    @MainActor private func signOut(_ app: XCUIApplication) {
        let out = app.buttons["Sign out"].firstMatch
        for _ in 0 ..< 8 where !out.isHittable { app.swipeUp() }
        out.tap()
        let stay = app.buttons["Stay signed in"].firstMatch
        XCTAssertTrue(stay.waitForExistence(timeout: 20)); pause(1)
        app.button("Sign out", beside: stay)?.tap(); pause(6)
    }

    /// Nobody else on this phone.
    @MainActor func testOnlySignOut() {
        var app = open("detail:Resting pulse")
        XCTAssertTrue(app.buttons["Edit Resting pulse"].waitForExistence(timeout: 60)); pause(4)
        XCUIDevice.shared.press(.home); pause(4)
        app = open("/settings")
        XCTAssertTrue(app.buttons["Theme"].firstMatch.waitForExistence(timeout: 60) || app.buttons["Sign out"].firstMatch.exists); pause(4)
        mark("0-before", 400)
        signOut(app); shot(app, "only-out")
        mark("1-out", 60)
        XCUIDevice.shared.press(.home); pause(5); mark("2-home", 400)
    }

    @MainActor func testOnlyDelete() {
        let app = open("/settings/delete-account")
        XCTAssertTrue(app.staticTexts["Delete my whole account"].waitForExistence(timeout: 60)); pause(3)
        let go = app.buttons["Delete my data"].firstMatch
        scroll(app, to: go); go.tap()
        let all = app.buttons["Delete it all"].firstMatch
        XCTAssertTrue(all.waitForExistence(timeout: 20)); _ = settled(all); all.tap()
        XCTAssertTrue(app.staticTexts["Your data is deleted"].waitForExistence(timeout: 120)); pause(3); shot(app, "only-deleted")
        mark("1-deleted", 60)
        app.buttons["Done"].firstMatch.tap(); pause(3); shot(app, "only-done")
        XCUIDevice.shared.press(.home); pause(5); mark("2-home", 400)
    }

    /// What was typed and not saved, as the app goes away and is ended there.
    @MainActor func testDrafts() {
        var app = open("/trackers", "private-fields", "-sheet", "log:Garden log")
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 60)); pause(3)
        let box = app.textViews.firstMatch.exists ? app.textViews.firstMatch : app.textFields.firstMatch
        box.tap(); pause(1); app.typeText("zebra draft"); pause(1); shot(app, "draft")
        XCUIDevice.shared.press(.home); pause(5); mark("1-home")
        app.terminate(); pause(2)
        app = open("/trackers"); pause(5)
        let search = app.buttons["Search"].firstMatch
        if search.exists { search.tap(); pause(1); app.typeText("zebra search") } else { print("PROBE no search") }
        shot(app, "search")
        XCUIDevice.shared.press(.home); pause(5); mark("2-search-home")
        app.terminate(); pause(2); mark("3-ended")
    }

    /// Another account that was here, forgotten.
    @MainActor func testForget() {
        let app = open("/settings", "private-fields", "-accounts")
        func sheet() {
            let row = app.buttons["Accounts"].firstMatch
            XCTAssertTrue(row.waitForExistence(timeout: 60)); pause(3)
            scroll(app, to: row); row.tap(); pause(2)
        }
        sheet()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mira'")).firstMatch.tap(); pause(8); shot(app, "forget-mira")
        XCUIDevice.shared.press(.home); pause(4); mark("0-as-mira")
        app.activate(); pause(3)
        app.tabBars.buttons["You"].firstMatch.tap(); pause(3); shot(app, "forget-you")
        let settings = app.buttons["Settings"].firstMatch
        if settings.exists { settings.tap(); pause(2) }
        sheet()
        app.buttons.matching(NSPredicate(format: "label CONTAINS 'Alex'")).firstMatch.tap(); pause(8); shot(app, "forget-alex")
        app.tabBars.buttons["You"].firstMatch.tap(); pause(3)
        if settings.exists { settings.tap(); pause(2) }
        sheet()
        app.switches["Edit"].tap(); pause(1)
        let mira = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sign out of @mira'")).firstMatch
        if mira.exists { mira.tap(); _ = mira.waitForNonExistence(timeout: 10) }
        let forget = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Forget @mira'")).firstMatch
        XCTAssertTrue(forget.waitForExistence(timeout: 10)); forget.tap(); pause(3); shot(app, "forget-gone")
        XCUIDevice.shared.press(.home); pause(4); mark("1-forgotten")
    }

    /// Widgets on the Home Screen, then signed out of.
    @MainActor func testWidgets() {
        let format = DateFormatter(); format.locale = Locale(identifier: "en_US_POSIX"); format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss"
        let now = format.string(from: .now)
        let app = open("/settings", "private-fields", "-now", now)
        XCTAssertTrue(app.buttons["Theme"].firstMatch.waitForExistence(timeout: 60)); pause(4)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home); pause(2)
        mark("0-no-widget", 200)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72)).press(forDuration: 2.5); pause(2)
        shot(home, "widgets-1")
        let edit = home.buttons["Edit"].firstMatch
        if edit.waitForExistence(timeout: 5) { edit.tap(); pause(1); shot(home, "widgets-2") }
        let add = home.buttons["Add Widget"].firstMatch
        guard add.waitForExistence(timeout: 5) else { print("PROBE no Add Widget"); print(home.debugDescription); return }
        add.tap(); pause(3); shot(home, "widgets-3")
        let search = home.searchFields.firstMatch
        guard search.waitForExistence(timeout: 10) else { print("PROBE no search"); print(home.debugDescription); return }
        search.tap(); pause(1); search.typeText("App name"); pause(3); shot(home, "widgets-4")
        let cell = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'App name'")).allElementsBoundByIndex.first { $0.isHittable && $0.elementType != .searchField }
        guard let cell else { print("PROBE no app"); print(home.debugDescription); return }
        cell.tap(); pause(3); shot(home, "widgets-5")
        let put = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).allElementsBoundByIndex.last
        guard let put else { print("PROBE no put"); print(home.debugDescription); return }
        put.tap(); pause(3)
        let done = home.buttons["Done"].firstMatch
        if done.waitForExistence(timeout: 5) { done.tap() }
        pause(8); shot(home, "widgets-6")
        mark("1-placed", 200)
        app.activate(); pause(3)
        signOut(app); XCUIDevice.shared.press(.home); pause(12); shot(home, "widgets-7")
        mark("2-signed-out", 200)
    }

    /// What the scene keeps of a private page.
    @MainActor func testState() {
        let app = open("detail:Resting pulse")
        XCTAssertTrue(app.buttons["Edit Resting pulse"].waitForExistence(timeout: 60)); pause(4)
        XCUIDevice.shared.press(.home); pause(5); mark("1-private-page-home")
        app.terminate(); pause(3); mark("2-ended")
    }

    /// The phone's own search, before and after leaving.
    @MainActor func testSpotlight() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Theme"].firstMatch.waitForExistence(timeout: 60)); pause(8)
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        func search(_ words: String, _ name: String) {
            XCUIDevice.shared.press(.home); pause(2)
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4)).press(forDuration: 0.05, thenDragTo: home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)))
            pause(2)
            let spotlight = XCUIApplication(bundleIdentifier: "com.apple.Spotlight")
            let field = [spotlight.textFields.firstMatch, spotlight.searchFields.firstMatch, home.textFields.firstMatch, home.searchFields.firstMatch].first { $0.waitForExistence(timeout: 3) }
            guard let field else { print("PROBE no field"); shot(home, name); return }
            field.tap(); pause(1); field.typeText(words); pause(5); shot(home, name)
            for (n, a) in [("spotlight", spotlight), ("springboard", home)] {
                let found = a.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS[c] %@", words)).allElementsBoundByIndex.map { "\($0.elementType.rawValue):\($0.label.prefix(80))" }
                print("PROBE \(name) in \(n): \(found)")
            }
            XCUIDevice.shared.press(.home); pause(1); XCUIDevice.shared.press(.home); pause(1)
        }
        search("Resting pulse", "spot-1-in")
        app.activate(); pause(3)
        signOut(app)
        search("Resting pulse", "spot-2-out")
    }
}
