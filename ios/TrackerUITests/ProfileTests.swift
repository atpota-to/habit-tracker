// Someone's profile, the people on its lists, and what is done about them
// (docs/ios/port/13-screens-social-you.md §3 to §5), as a finger meets them.
// The words and the rules are ProfilePageTests', ProfileModelTests',
// ReportFormModelTests' and NotificationsPageModelTests'.

import XCTest

nonisolated final class ProfileTests: XCTestCase {
    @MainActor private func open(_ route: String, _ arguments: String...) -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-social", "-unread", "-route", route] + arguments
        app.launch()
        return app
    }

    /// Follow, the tabs, a block with its Undo, and a list of people.
    @MainActor func testAProfile() {
        let app = open("person:Mira")
        let following = app.buttons["Unfollow Mira Okafor"]
        XCTAssertTrue(following.waitForExistence(timeout: 60))
        following.tap()
        let follow = app.buttons["Follow Mira Okafor"]
        XCTAssertTrue(follow.waitForExistence(timeout: 5))
        follow.tap()
        XCTAssertTrue(following.waitForExistence(timeout: 5))

        app.buttons["Check-ins"].tap()
        XCTAssertTrue(app.buttons["Check-ins"].isSelected)
        app.buttons["Badges"].tap()
        XCTAssertTrue(app.staticTexts["The badge they wear"].waitForExistence(timeout: 20))
        app.buttons["Trackers"].firstMatch.tap()

        // The dots in the bar: the last thing in it.
        app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More: '")).firstMatch.tap()
        app.buttons["Block Mira Okafor"].tap()
        XCTAssertTrue(app.staticTexts["Block Mira Okafor?"].waitForExistence(timeout: 10))
        app.buttons["Block"].tap()
        XCTAssertTrue(app.staticTexts["Blocked Mira Okafor"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Unblock"].exists)
        XCTAssertFalse(following.exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(following.waitForExistence(timeout: 10), "followed again")

        app.buttons.matching(NSPredicate(format: "label ENDSWITH 'followers'")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Followers"].waitForExistence(timeout: 20))
        let ana = app.buttons["Follow Ana Ruiz"]
        XCTAssertTrue(ana.waitForExistence(timeout: 20))
        // Under a swipe, what the button does.
        app.staticTexts["Ana Ruiz"].firstMatch.swipeLeft()
        app.buttons["Follow"].firstMatch.tap()
        XCTAssertTrue(app.buttons["Unfollow Ana Ruiz"].waitForExistence(timeout: 10))
    }

    /// A report: a reason first, then it is sent, and the block it offers.
    @MainActor func testAReport() {
        let app = open("person:Mira")
        let more = app.navigationBars.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More: '")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 60))
        more.tap()
        app.buttons["Report Mira Okafor"].tap()
        XCTAssertTrue(app.staticTexts["Report Mira Okafor"].waitForExistence(timeout: 10))
        let send = app.buttons["Send report"]
        XCTAssertTrue(send.waitForExistence(timeout: 10))
        send.tap()
        XCTAssertTrue(app.staticTexts["Choose what’s wrong first."].waitForExistence(timeout: 5))
        app.buttons["Spam"].tap()
        XCTAssertTrue(app.staticTexts["Choose what’s wrong first."].waitForNonExistence(timeout: 5))
        send.tap()
        XCTAssertTrue(app.buttons["Done"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Block Mira Okafor"].exists, "the block it offers")
        app.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Done"].waitForNonExistence(timeout: 10))
    }

    /// A line opens what it is about; what was new counts no more once read.
    @MainActor func testNotifications() {
        let app = open("/notifications")
        let new = app.buttons.matching(NSPredicate(format: "label CONTAINS 'New'")).firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 60))
        new.tap()
        XCTAssertTrue(new.waitForNonExistence(timeout: 10), "it opened")
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.staticTexts["Notifications"].waitForExistence(timeout: 10))
        XCTAssertFalse(app.tabBars.buttons["You"].value.map { "\($0)".contains("new") } ?? false)
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("person:Mira", "Mira Okafor"), ("/notifications", "Notifications")] {
            let app = open(route)
            XCTAssertTrue(app.staticTexts[here].firstMatch.waitForExistence(timeout: 60))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // The system's own tab bar; and a handle is a name, whatever it is made of.
                return issue.element?.elementType == .tabBar || issue.element?.label.hasPrefix("@") == true
            }
        }
    }
}
