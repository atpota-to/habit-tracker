import XCTest

nonisolated final class ZZWalkUITests: XCTestCase {
    @MainActor private var pad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    @MainActor private func open(_ route: String, _ arguments: [String] = ["-social", "-spaces"], type: String = "L") -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", route,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory" + type] + arguments
        app.launch()
        return app
    }
    @MainActor private func shot(_ name: String) {
        Thread.sleep(forTimeInterval: 1.2)
        let data = XCUIScreen.main.screenshot().image.jpegData(compressionQuality: 0.85)
        try? data?.write(to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/rv-groups/ui/\(name)-\(pad ? "ipad" : "iphone").jpg"))
    }
    @MainActor private func tree(_ app: XCUIApplication, _ name: String) {
        try? app.debugDescription.write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/rv-groups/ui/\(name)-\(pad ? "ipad" : "iphone").txt", atomically: true, encoding: .utf8)
    }
    @MainActor private func any(_ app: XCUIApplication, _ words: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label BEGINSWITH %@", words)).firstMatch
    }
    @MainActor private func reach(_ app: XCUIApplication, _ e: XCUIElement) {
        for _ in 0 ..< 8 where !e.isHittable { app.swipeUp(velocity: .slow) }
    }

    @MainActor private func sheets(_ mark: String, type: String, rows: [String]) {
        let app = open("/settings", ["-social", "-spaces", "-stripe", "supporter", "-keyboard"], type: type)
        XCTAssertTrue(app.buttons["Pause check-ins"].firstMatch.waitForExistence(timeout: 60))
        shot("\(mark)-settings-top")
        for (i, row) in rows.enumerated() {
            let b = app.buttons[row].firstMatch
            reach(app, b)
            guard b.exists, b.isHittable else { XCTFail("no row \(row)"); continue }
            b.tap()
            shot("\(mark)-sheet\(i + 1)")
            if type == "L" { tree(app, "\(mark)-sheet\(i + 1)") }
            for out in ["Cancel", "Done", "Close"] where app.buttons[out].firstMatch.exists { app.buttons[out].firstMatch.tap(); break }
            Thread.sleep(forTimeInterval: 0.8)
        }
        shot("\(mark)-settings-end")
    }
    static let rows = ["Pause check-ins", "New trackers start as", "Who can like and reply", "Show my streak on my profile", "Post to Bluesky as you log",
                       "Theme", "Units", "Keyboard shortcuts", "Your data", "Agent access", "Support the app"]
    @MainActor func testSheets() { sheets("st", type: "L", rows: Self.rows) }
    @MainActor func testSheetsDark() {
        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        sheets("stdark", type: "L", rows: Self.rows)
    }
    @MainActor func testSheetsLargest() { sheets("stax", type: "AccessibilityXXXL", rows: Self.rows) }

    @MainActor func testPause() {
        let app = open("/settings", ["-spaces"])
        let row = app.buttons["Pause check-ins"].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 60))
        row.tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 10))
        any(app, "A day you pick").tap()
        shot("pause-2-pick")
        tree(app, "pause-2-pick")
        app.button("Pause check-ins", beside: app.buttons["Cancel"])?.tap()
        shot("pause-4-row")
        XCTAssertTrue(app.buttons["Cancel"].waitForNonExistence(timeout: 10))
        row.tap()
        shot("pause-5-paused-sheet")
        tree(app, "pause-5-paused-sheet")
        for out in ["Done", "Close", "Cancel"] where app.buttons[out].firstMatch.exists { app.buttons[out].firstMatch.tap(); break }
        shot("pause-6-after")
    }

    @MainActor func testGroupSheets() {
        let app = open("/friends/groups?group=at://did:plc:preview7harness7fixturez/space/to.atpota.tracker.group/3mvs7x7u722k2")
        let add = app.buttons["Add people"].firstMatch
        XCTAssertTrue(add.waitForExistence(timeout: 60))
        tree(app, "group")
        reach(app, add); add.tap(); shot("group-add")
        let field = app.searchFields["Who to add"].firstMatch
        field.tap(); field.typeText("mi"); shot("group-add-typed")
        tree(app, "group-add-typed")
        app.buttons["Cancel"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
        let remove = app.buttons["Remove Rowan from the group"].firstMatch
        reach(app, remove); remove.tap(); shot("group-remove"); app.buttons["Keep them"].firstMatch.tap(); Thread.sleep(forTimeInterval: 1)
        let delete = any(app, "Delete the group")
        reach(app, delete); shot("group-foot")
        if delete.exists { delete.tap(); shot("group-delete"); tree(app, "group-delete") }
    }

    @MainActor func testWhichWords() throws {
        let app = open("/profile", [])
        _ = any(app, "Edit your profile").waitForExistence(timeout: 60)
        Thread.sleep(forTimeInterval: 2)
        for step in 0 ..< 8 {
            if step > 0 { drag(app, by: -60) }
            var n = 0
            try app.performAccessibilityAudit(for: [.elementDetection]) { _ in n += 1; return true }
            print("WHICH step \(step): \(n) level card at \(any(app, "Level 9").frame)")
            shot("which-\(step)")
        }
    }

    @MainActor func testLargestAudits() throws {
        for (route, words) in [("/profile", "Edit your profile"), ("/achievements", "Achievements"), ("/settings", "Settings"), ("/settings/invites", "Invite friends"), ("/friends/groups", "Groups and challenges")] {
            let app = open(route, ["-social", "-spaces"], type: "AccessibilityXXXL")
            _ = any(app, words).waitForExistence(timeout: 60)
            Thread.sleep(forTimeInterval: 2)
            for step in 0 ..< 3 {
                if step > 0 { drag(app, by: -36) }
                try app.performAccessibilityAudit(for: [.elementDetection]) { issue in
                    print("LARGEST \(route) \(step): \(issue.compactDescription) | \(issue.detailedDescription) | \(issue.element?.debugDescription.prefix(120) ?? "none")")
                    return true
                }
            }
            shot("audit-largest-" + route.replacingOccurrences(of: "/", with: "_"))
        }
    }

    @MainActor func testAgain() {
        var app = open("/settings/invites", type: "AccessibilityXXXL")
        _ = any(app, "It carries").waitForExistence(timeout: 60); shot("again-invites-largest")
        app = open("/settings/blocked", ["-social"])
        let unblock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unblock '")).firstMatch
        _ = unblock.waitForExistence(timeout: 60)
        let f = unblock.frame
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX - 20, dy: f.midY))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -160, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        shot("again-swipe")
        tree(app, "again-swipe")
        app = open("challenge:Autumn kilometres")
        _ = any(app, "Add a note").waitForExistence(timeout: 60); tree(app, "again-challenge")
        guard pad else { return }
        app = open("/friends/groups/new", type: "AccessibilityXXXL")
        _ = any(app, "What will it count").waitForExistence(timeout: 60); shot("again-newch-largest")
        app = open("/profile", ["-spaces", "-first-load", "fail", "-cold"])
        _ = any(app, "Alex Rivera").waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 3); shot("again-fail-you")
        app = open("/settings/blocked", ["-spaces", "-offline"])
        _ = any(app, "Blocked accounts").waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 3); shot("again-off-blocked")
        app = open("/leaderboard", [])
        _ = any(app, "Leaderboard").waitForExistence(timeout: 60); Thread.sleep(forTimeInterval: 3); shot("again-none-leader")
    }

    @MainActor func testOthers() {
        var app = open("/settings", ["-referral", "Mira"])
        let row = app.buttons["You were invited"].firstMatch
        _ = row.waitForExistence(timeout: 60)
        reach(app, row); row.tap(); shot("referral"); tree(app, "referral")
        app = open("/settings", ["-spaces"])
        _ = app.buttons["Sign out"].waitForExistence(timeout: 60)
        reach(app, app.buttons["Sign out"].firstMatch); app.buttons["Sign out"].firstMatch.tap(); shot("signout")
        app = open("/settings/blocked", ["-social"])
        let unblock = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Unblock '")).firstMatch
        _ = unblock.waitForExistence(timeout: 60)
        tree(app, "blocked")
        let f = unblock.frame
        let from = app.coordinate(withNormalizedOffset: .zero).withOffset(CGVector(dx: f.minX - 20, dy: f.midY))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: -160, dy: 0)), withVelocity: .slow, thenHoldForDuration: 0.3)
        shot("blocked-swipe")
        XCUIDevice.shared.appearance = .dark
        shot("blocked-swipe-dark")
        XCUIDevice.shared.appearance = .light
        app = open("/settings/spaces"); Thread.sleep(forTimeInterval: 4); tree(app, "spaces")
        app = open("/settings/invites"); Thread.sleep(forTimeInterval: 4); tree(app, "invites")
        app = open("/achievements"); Thread.sleep(forTimeInterval: 4); tree(app, "achievements")
        app = open("/profile"); Thread.sleep(forTimeInterval: 4); tree(app, "you")
        app = open("challenge:Autumn kilometres"); Thread.sleep(forTimeInterval: 4); tree(app, "challenge")
        app = open("/leaderboard"); Thread.sleep(forTimeInterval: 4); tree(app, "leader")
        app = open("/friends/groups"); Thread.sleep(forTimeInterval: 4); tree(app, "groups")
    }

    @MainActor func testLandscape() {
        guard pad else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, route) in [("groups", "/friends/groups"), ("group", "/friends/groups?group=at://did:plc:preview7harness7fixturez/space/to.atpota.tracker.group/3mvs7x7u722k2"),
                              ("ch", "challenge:Autumn kilometres"), ("newch", "/friends/groups/new"), ("newgroup", "/friends/groups/new-group"),
                              ("you", "/profile"), ("ach", "/achievements"), ("leader", "/leaderboard"), ("settings", "/settings"),
                              ("blocked", "/settings/blocked"), ("spaces", "/settings/spaces"), ("invites", "/settings/invites")] {
            _ = open(route); Thread.sleep(forTimeInterval: 5); shot("land-\(name)")
        }
    }
}
