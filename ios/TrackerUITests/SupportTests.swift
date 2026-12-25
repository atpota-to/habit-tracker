// Support the app, as a finger meets it (docs/ios/port/
// 24-supporters-storekit.md §8, §10.3): what each button opens and what the
// sheet says after. Every state's words are SupportSheetModelTests', and what
// StoreKit says is AppStoreSupportTests'. Nothing here passes `-storekit`: a plan
// pressed in an app xcodebuild started reaches Apple's sandbox, not
// `Config/Tracker.storekit`.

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

    /// The page opens over the sheet, which is still there after.
    @MainActor func testTheTermsOpenOverIt() {
        let app = open("-support-state", "offer")
        let terms = app.links["Terms of use"]
        XCTAssertTrue(terms.waitForExistence(timeout: 10) && app.links["Privacy policy"].exists)
        terms.tap()
        // Safari's own, not the sheet's.
        let close = app.otherElements["TopBrowserBar"].buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        close.tap()
        XCTAssertTrue(terms.wait(for: \.isHittable, toEqual: true, timeout: 20))
        app.buttons["Not now"].tap()
        XCTAssertTrue(terms.waitForNonExistence(timeout: 10))
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        try auditThemes(open("-support-state", "offer"), "support:offer", isSheet: true)
        for state in ["active", "loading"] {
            let app = open("-support-state", state)
            try auditSheet(app, "support:\(state)")
            try assertFits(app, "support:\(state)")
        }
    }

    @MainActor func testTheLargestText() throws {
        let app = open("-support-state", "offer", size: "AccessibilityXXXL")
        // An iPad's sheet leaves the page's dimmed words showing round it, at
        // any text size, and the audit has no element for those.
        try auditSheet(app, "support:offer", covers: UIDevice.current.userInterfaceIdiom == .phone)
        try assertFits(app, "support:offer")
    }
}
