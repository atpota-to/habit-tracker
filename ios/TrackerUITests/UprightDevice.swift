// The simulator stood upright before a run's first test (docs/ios/port/
// 10-design-system-shell.md §11). A run that was cut short in a test that turns
// the device leaves it on its side, and the next one would start there: a phone
// would draw another layout, with most of each page past the fold. The tests
// that turn it put it back themselves.
//
// The bundle's principal class (`project.yml`), which XCTest makes when it
// loads the bundle.

import XCTest

@objc(UprightDevice) nonisolated final class UprightDevice: NSObject, XCTestObservation {
    override init() {
        super.init()
        XCTestObservationCenter.shared.addTestObserver(self)
    }

    /// XCTest calls this on the main thread, before the test's `setUp`.
    func testCaseWillStart(_ testCase: XCTestCase) {
        XCTestObservationCenter.shared.removeTestObserver(self)
        MainActor.assumeIsolated { XCUIDevice.shared.orientation = .portrait }
    }
}
