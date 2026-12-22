// The app opens (docs/ios/README.md S0.2). The accessibility audits of
// 10-design-system §11 (`AccessibilityAuditTests`, `GalleryAuditTests`) join it
// with the screens they walk.

import XCTest

/// `nonisolated`, with each test `@MainActor`: XCTestCase's initialisers are
/// nonisolated, so a subclass that takes this target's MainActor default can't
/// inherit them, and XCUIApplication is main-actor only.
nonisolated final class LaunchTests: XCTestCase {
    @MainActor func testTheAppOpens() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 30))
        XCTAssertTrue(app.staticTexts.firstMatch.waitForExistence(timeout: 30))
    }
}
