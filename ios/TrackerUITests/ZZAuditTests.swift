// NOT COMMITTED.
import XCTest
nonisolated final class ZZAuditTests: XCTestCase {
    @MainActor private func look(_ target: String, _ size: String, _ kinds: XCUIAccessibilityAuditType, _ tag: String, steps: Int) throws {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-gallery", target, "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        XCTAssertTrue(app.scrollViews["gallery"].waitForExistence(timeout: 30))
        sleep(8)
        for step in 0..<steps {
            var found: [String] = []
            try app.performAccessibilityAudit(for: kinds) { issue in
                found.append(issue.element.map { "“\($0.label)” \($0.elementType.rawValue) \($0.frame)" } ?? "nameless")
                return true
            }
            print("ZZ \(tag) \(step): \(found.count) \(found)")
            try? app.screenshot().pngRepresentation.write(
                to: URL(filePath: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/a42-lists/zz-\(tag)-\(step).png"))
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.6)).press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)),
                withVelocity: .slow, thenHoldForDuration: 0.2)
        }
    }
    @MainActor func testOut() throws { try look("social/FeedCard, signed out", "UICTContentSizeCategoryL", .elementDetection, "out", steps: 5) }
    @MainActor func testFeed() throws { try look("social/FeedCard", "UICTContentSizeCategoryL", .elementDetection, "feed", steps: 7) }
    @MainActor func testRow() throws {
        try look("lists/Static rows and card rows", "UICTContentSizeCategoryAccessibilityXXXL", .textClipped, "row", steps: 8)
    }
}
