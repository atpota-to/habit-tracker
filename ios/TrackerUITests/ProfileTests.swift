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

    @MainActor private func anything(_ app: XCUIApplication, _ format: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
    }

    /// Follow, the tabs, a block with its Undo, and a list of people.
    @MainActor func testAProfile() {
        let app = open("person:Mira")
        let following = app.buttons["Following Mira Okafor. Unfollow"]
        XCTAssertTrue(following.waitForExistence(timeout: 90))
        following.tap()
        let follow = app.buttons["Follow Mira Okafor"]
        XCTAssertTrue(follow.waitForExistence(timeout: 20))
        follow.tap()
        XCTAssertTrue(following.waitForExistence(timeout: 20))

        app.buttons["Check-ins"].tap()
        XCTAssertTrue(app.buttons["Check-ins"].wait(for: \.isSelected, toEqual: true, timeout: 20))
        app.buttons["Badges"].tap()
        XCTAssertTrue(anything(app, "label == 'The badge they wear'").waitForExistence(timeout: 30))

        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More for Mira Okafor'")).firstMatch.tap()
        app.buttons["Block Mira Okafor"].tap()
        XCTAssertTrue(anything(app, "label == 'Block Mira Okafor?'").waitForExistence(timeout: 20))
        app.buttons["Block"].tap()
        XCTAssertTrue(anything(app, "label == 'You blocked Mira Okafor'").waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["Unblock"].exists)
        XCTAssertFalse(following.exists || follow.exists)
        app.buttons["Undo"].tap()
        XCTAssertTrue(following.waitForExistence(timeout: 20), "followed again")

        anything(app, "label MATCHES '[0-9]+ followers'").tap()
        let ana = app.buttons["Follow Ana Ruiz"]
        XCTAssertTrue(ana.waitForExistence(timeout: 30))
        // Under a swipe, what the button does.
        app.buttons["Ana Ruiz"].swipeLeft()
        let swiped = app.buttons["Follow"].firstMatch
        XCTAssertTrue(swiped.waitForExistence(timeout: 20))
        swiped.tap()
        XCTAssertTrue(app.buttons["Following Ana Ruiz. Unfollow"].waitForExistence(timeout: 20))
    }

    /// A report: a reason first, then it is sent, and the block it offers.
    @MainActor func testAReport() {
        let app = open("person:Mira")
        let more = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'More for Mira Okafor'")).firstMatch
        XCTAssertTrue(more.waitForExistence(timeout: 90))
        more.tap()
        app.buttons["Report Mira Okafor"].tap()
        let send = app.buttons["Send report"]
        XCTAssertTrue(send.waitForExistence(timeout: 20))
        send.tap()
        let asks = anything(app, "label CONTAINS 'Choose what’s wrong first.'")
        XCTAssertTrue(asks.waitForExistence(timeout: 20))
        app.buttons["Spam"].tap()
        XCTAssertTrue(asks.waitForNonExistence(timeout: 20))
        send.tap()
        let done = app.buttons["Done"]
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        XCTAssertTrue(anything(app, "label == 'Report sent'").exists)
        XCTAssertTrue(app.buttons["Block Mira Okafor"].exists, "the block it offers")
        done.tap()
        XCTAssertTrue(done.waitForNonExistence(timeout: 20))
    }

    /// A line opens what it is about; what was new counts no more once read.
    @MainActor func testNotifications() {
        let app = open("/notifications")
        let new = app.buttons.matching(NSPredicate(format: "value CONTAINS 'New'")).firstMatch
        XCTAssertTrue(new.waitForExistence(timeout: 90))
        // iPad's places are in its sidebar.
        let places = UIDevice.current.userInterfaceIdiom == .pad ? app.buttons : app.tabBars.buttons
        let you = places["You"].firstMatch
        XCTAssertTrue(you.wait(for: \.words, toEqual: "", timeout: 30), "read: \(you.words)")
        XCTAssertTrue(new.exists, "what was new says so until the page is left")
        new.tap()
        XCTAssertTrue(places["Friends"].firstMatch.wait(for: \.isSelected, toEqual: true, timeout: 20), "a thread opens under Friends")
        you.tap()
        XCTAssertTrue(anything(app, "label == 'Notifications'").waitForExistence(timeout: 20))
        XCTAssertTrue(new.waitForNonExistence(timeout: 20), "read")
        places["Friends"].firstMatch.tap()
        XCTAssertTrue(anything(app, "label == 'Your check-in'").waitForExistence(timeout: 20), "a place keeps the page open in it")
    }

    @MainActor func testTheyPassTheSystemsAudit() throws {
        for (route, here) in [("person:Mira", "Mira Okafor"), ("/notifications", "Notifications")] {
            let app = open(route)
            XCTAssertTrue(app.staticTexts[here].firstMatch.waitForExistence(timeout: 90))
            try app.performAccessibilityAudit(for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait]) { issue in
                XCTContext.runActivity(named: "\(route): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                // The system's own tab bar; and a handle is a name, whatever it is made of.
                return issue.element?.elementType == .tabBar || issue.element?.label.hasPrefix("@") == true
            }
        }
    }
}

extension XCUIElement {
    fileprivate var words: String { value as? String ?? "" }
}
