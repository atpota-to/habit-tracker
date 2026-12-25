import XCTest

nonisolated final class TmpAuditTests: XCTestCase {
    @MainActor private func look(_ group: String, _ turned: Bool) throws {
        XCUIDevice.shared.orientation = turned ? .landscapeLeft : .portrait
        let app = XCUIApplication()
        app.launchArguments = ["-gallery", group, "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        XCTAssertTrue(app.scrollViews["gallery"].waitForExistence(timeout: 30))
        sleep(2)
        var count = 0
        try app.performAccessibilityAudit(for: .elementDetection) { issue in
            count += 1
            print("TMP \(group) \(turned): \(issue.compactDescription) | \(issue.detailedDescription) | \(String(describing: issue.element))")
            return false
        }
        print("TMP \(group) \(turned): \(count) issues")
        let shot = XCTAttachment(screenshot: app.screenshot()); shot.name = "\(group) \(turned) \(count)".replacingOccurrences(of: "/", with: "-"); shot.lifetime = .keepAlways
        add(shot)
    }
    override func tearDown() async throws { await MainActor.run { XCUIDevice.shared.orientation = .portrait } }
    @MainActor func testCardsTurned() throws { continueAfterFailure = true; try look("social/FeedCard", true) }
    @MainActor func testCards() throws { continueAfterFailure = true; try look("social/FeedCard", false) }
    @MainActor func testRoute() throws { continueAfterFailure = true; try look("social/FeedCard, a route", true) }
    @MainActor func testPad() throws { continueAfterFailure = true; try look("social/FeedCard on iPad", false) }
}
