import XCTest

nonisolated final class ScratchTreeUITests: XCTestCase {
    @MainActor func testTrees() {
        for group in ["data/MiniBars", "data/HBar", "tiles/Tile on a Board, phone", "tiles/Ledger, in a Card"] {
            let app = XCUIApplication()
            app.launchArguments = ["-gallery", group, "-scratchdump", "1"]
            app.launch()
            sleep(4)
            _ = app.debugDescription
            sleep(7)
        }
    }
}
