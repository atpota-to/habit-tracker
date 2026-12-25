// Support the app, as a finger meets it (docs/ios/port/
// 24-supporters-storekit.md §8, §10.3): what each button opens and what the
// sheet says after. Every state's words are SupportSheetModelTests', and what
// StoreKit says is AppStoreSupportTests'.

import StoreKitTest
import XCTest

nonisolated final class SupportTests: XCTestCase {
    /// Settings, with the sheet up.
    @MainActor private func open(_ arguments: String..., size: String = "L") -> XCUIApplication {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", "default", "-route", "/settings", "-sheet", "setting:support", "-stripe", "configured",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"] + arguments
        app.launch()
        XCTAssertTrue(app.buttons["Restore purchases"].firstMatch.waitForExistence(timeout: 60)
            || app.buttons["Manage your support"].firstMatch.exists)
        return app
    }

    /// The App Store the app buys from while this test runs: Xcode's, over
    /// `Config/Tracker.storekit`, which takes no money and asks nothing.
    @MainActor private func appStore() throws -> SKTestSession {
        let file = URL(filePath: #filePath).deletingLastPathComponent().appending(path: "../Config/Tracker.storekit").standardized
        let session = try SKTestSession(contentsOf: file)
        session.resetToDefaultState()
        session.disableDialogs = true
        session.clearTransactions()
        return session
    }

    @MainActor func testBuyingAPlanAndLookingAfterIt() throws {
        let session = try appStore()
        defer { session.clearTransactions() }
        let app = open("-storekit")
        let monthly = app.buttons["Support monthly, £2.99 a month"], yearly = app.buttons["Support yearly, £24.99 a year"]
        XCTAssertTrue(monthly.waitForExistence(timeout: 20) && yearly.exists)
        XCTAssertTrue(monthly.wait(for: \.isEnabled, toEqual: true, timeout: 20))
        yearly.tap()
        XCTAssertTrue(app.staticTexts["You’re a supporter. Thank you."].waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Yearly through the App Store. It renews on '")).firstMatch.exists)
        XCTAssertFalse(monthly.exists || app.buttons["Restore purchases"].exists)

        // Apple's own sheet over this one, and back.
        app.buttons["Manage your support"].tap()
        XCTAssertTrue(app.buttons["Manage your support"].wait(for: \.isHittable, toEqual: false, timeout: 20))
        add(XCTAttachment(screenshot: app.screenshot()))
    }

    /// The page opens over the sheet, which is still there after.
    @MainActor func testTheTermsOpenOverIt() {
        let app = open("-support-state", "offer")
        let terms = app.links["Terms of use"]
        XCTAssertTrue(terms.waitForExistence(timeout: 10) && app.links["Privacy policy"].exists)
        terms.tap()
        let done = app.buttons["Done"].firstMatch
        XCTAssertTrue(done.waitForExistence(timeout: 20))
        done.tap()
        XCTAssertTrue(terms.wait(for: \.isHittable, toEqual: true, timeout: 20))
        app.buttons["Not now"].tap()
        XCTAssertTrue(terms.waitForNonExistence(timeout: 10))
    }

    @MainActor func testItsAccessibility() throws {
        for (state, size) in [("offer", "L"), ("active", "L"), ("offer", "AccessibilityXXXL"), ("loading", "L")] {
            let app = open("-support-state", state, size: size)
            try auditSheet(app, "support:\(state) at \(size)", covers: size != "L")
            app.terminate()
        }
    }
}
