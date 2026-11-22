import XCTest

// The scaffold's UI test (S0.2): the app launches. The accessibility audits
// of 10 §11 join this target with the screens.
final class LaunchTests: XCTestCase {
    @MainActor
    func testAppLaunches() {
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
    }
}
