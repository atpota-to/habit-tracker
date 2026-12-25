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
        // The foot of the sheet: the first while there is something to buy, the
        // second once there is someone to thank.
        let foot = app.buttons.matching(NSPredicate(format: "label IN {'Restore purchases', 'Manage your support'}")).firstMatch
        XCTAssertTrue(foot.waitForExistence(timeout: 60))
        return app
    }

    /// The page opens over the sheet, which is still there after.
    @MainActor func testTheTermsOpenOverIt() throws {
        let app = open("-support-state", "offer")
        // The page behind has rows of the same names; only the sheet's can be
        // pressed.
        func link(_ name: String) -> XCUIElement? {
            app.links.matching(NSPredicate(format: "label == %@", name)).allElementsBoundByIndex.first { $0.isHittable }
        }
        XCTAssertNotNil(link("Privacy policy"))
        let terms = try XCTUnwrap(link("Terms of use"))
        terms.tap()
        // Safari's own, not the sheet's.
        let close = app.otherElements["TopBrowserBar"].buttons["Close"].firstMatch
        XCTAssertTrue(close.waitForExistence(timeout: 20))
        close.tap()
        XCTAssertTrue(terms.wait(for: \.isHittable, toEqual: true, timeout: 20))
        app.buttons["Not now"].tap()
        XCTAssertTrue(app.buttons["Restore purchases"].waitForNonExistence(timeout: 10))
    }

    @MainActor func testItPassesTheSystemsAudit() throws {
        try auditThemes(open("-support-state", "offer"), "support:offer", isSheet: true)
    }

    @MainActor func testItsOtherStatesPass() throws {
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
