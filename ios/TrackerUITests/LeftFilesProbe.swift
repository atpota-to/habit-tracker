// TEMPORARY: never landed. Uses each file feature, and has the Mac list the app's containers after each step.
import AppIntentsTesting
import XCTest

nonisolated final class LeftFilesProbe: XCTestCase {
    private static let dir = (try? String(contentsOfFile: "/private/tmp/claude-501/s/285632413746/scratchpad/tmp/left-files/now", encoding: .utf8))?
        .trimmingCharacters(in: .whitespacesAndNewlines) ?? "/nowhere"
    private static let common = ["-real-places", "-spaces", "-social", "-accounts", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]

    private func mark(_ name: String) {
        let flow = self.name.components(separatedBy: " test").last?.trimmingCharacters(in: CharacterSet(charactersIn: "]() ")) ?? "x"
        let base = "\(Self.dir)/\(flow)-\(name)"
        XCTAssertTrue(FileManager.default.createFile(atPath: base + ".ready", contents: nil), "no mark at \(base)")
        let end = Date().addingTimeInterval(60)
        while !FileManager.default.fileExists(atPath: base + ".done"), Date() < end { Thread.sleep(forTimeInterval: 0.2) }
        print("PROBE marked \(flow)-\(name)")
    }

    private func pause(_ s: Double) { Thread.sleep(forTimeInterval: s) }

    @MainActor private func open(_ route: String, _ fixture: String = "private-fields", _ more: String...) -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + Self.common + more
        app.launch()
        return app
    }

    @MainActor private func shot(_ app: XCUIApplication, _ name: String) {
        try? app.screenshot().pngRepresentation.write(to: URL(filePath: "\(Self.dir)/\(name).png"))
    }

    @MainActor private func tap(_ e: XCUIElement, _ words: String, _ t: Double = 40) -> Bool {
        guard e.waitForExistence(timeout: t) else { print("PROBE missing \(words)"); return false }
        _ = settled(e)
        e.tap()
        return true
    }

    /// A tracker's Export, kept in Files, cancelled, then the app ended with the sheet up.
    @MainActor func testExport() {
        let app = open("settings:Ride/more")
        let csv = app.buttons["Export CSV"], json = app.buttons["Export JSON"], files = app.cells["Save to Files"]
        XCTAssertTrue(csv.waitForExistence(timeout: 60))
        pause(3)
        mark("0-before")
        _ = tap(csv, "csv"); XCTAssertTrue(files.waitForExistence(timeout: 60)); pause(2)
        mark("1-sheet-up")
        files.tap()
        let save = app.buttons["DOCPicker.actionButton"].firstMatch
        if save.waitForExistence(timeout: 60) { pause(2); save.tap() } else { print("PROBE no save"); shot(app, "export-nosave") }
        pause(5); shot(app, "export-saved")
        mark("2-saved")
        _ = tap(json, "json"); XCTAssertTrue(files.waitForExistence(timeout: 60)); pause(2)
        shot(app, "export-json")
        let away = app.otherElements["PopoverDismissRegion"].firstMatch
        if away.exists { app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.45)).tap() }
        if !files.waitForNonExistence(timeout: 6) {
            shot(app, "export-still")
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.57)).press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.98)))
        }
        XCTAssertTrue(files.waitForNonExistence(timeout: 10), "still up")
        pause(4)
        mark("3-cancelled")
        _ = tap(csv, "csv again"); _ = files.waitForExistence(timeout: 60); pause(1)
        app.terminate(); pause(2)
        mark("4-ended")
        let again = open("settings:Ride/more")
        XCTAssertTrue(again.buttons["Export CSV"].waitForExistence(timeout: 60)); pause(3)
        mark("5-again")
    }

    /// The share sheet's Copy: the file goes to the pasteboard.
    @MainActor func testExportCopy() {
        let app = open("settings:Ride/more")
        XCTAssertTrue(tap(app.buttons["Export CSV"], "csv", 60))
        XCTAssertTrue(app.cells["Save to Files"].waitForExistence(timeout: 60)); pause(2)
        let copy = app.cells["Copy"].firstMatch
        if copy.exists { copy.tap() } else { print("PROBE no Copy"); print(app.debugDescription) }
        pause(4)
        mark("1-copied")
    }

    @MainActor func testYourData() {
        for (sheet, button) in [("data", "Download"), ("agent", "Download SKILL.md")] {
            func up() -> (XCUIApplication, XCUIElement, XCUIElement) {
                let app = open("/settings", "private-fields", "-sheet", "setting:\(sheet)")
                let down = app.buttons[button].firstMatch, save = app.buttons["DOCPicker.actionButton"].firstMatch
                XCTAssertTrue(down.waitForExistence(timeout: 60)); pause(3)
                return (app, down, save)
            }
            var (app, down, save) = up()
            _ = tap(down, button); XCTAssertTrue(save.waitForExistence(timeout: 60)); pause(1)
            mark("\(sheet)-1-up")
            app.button("Cancel", beside: save)?.tap(); pause(3)
            mark("\(sheet)-2-cancelled")
            _ = tap(down, button); XCTAssertTrue(save.waitForExistence(timeout: 60)); pause(1)
            save.tap(); pause(4)
            shot(app, "\(sheet)-saved")
            mark("\(sheet)-3-saved")
            (app, down, save) = up()
            _ = tap(down, button); XCTAssertTrue(save.waitForExistence(timeout: 60)); pause(1)
            app.terminate(); pause(2)
            mark("\(sheet)-4-ended")
        }
    }

    /// A workout's file, from Files.
    @MainActor func testImport() {
        func choose(_ app: XCUIApplication, _ words: String) -> Bool {
            guard tap(app.buttons[words].firstMatch, words) else { return false }
            guard app.otherElements["Browse View (Picker)"].waitForExistence(timeout: 60) else { print("PROBE no picker"); return false }
            pause(3); return true
        }
        let app = open("detail:Running", "routes", "-sheet", "import:Running")
        XCTAssertTrue(choose(app, "Choose files"))
        shot(app, "import-picker")
        mark("1-picker-up")
        let cancel = app.buttons.matching(NSPredicate(format: "label == 'Cancel' OR label == 'Close'")).firstMatch
        if cancel.exists { cancel.tap() }
        pause(3); shot(app, "import-cancelled"); mark("2-cancelled")
        guard choose(app, "Choose files") else { return }
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS 'zebra-walk'")).firstMatch
        if !file.waitForExistence(timeout: 5) {
            for name in ["Browse", "On My iPhone"] { let b = app.descendants(matching: .any)[name].firstMatch; if b.exists { b.tap(); pause(2) } }
        }
        shot(app, "import-browse")
        guard file.waitForExistence(timeout: 10) else { print("PROBE no file"); print(app.debugDescription); return }
        file.tap(); pause(1)
        let openButton = app.buttons["Open"].firstMatch
        if openButton.exists { openButton.tap() }
        pause(4); shot(app, "import-read")
        mark("3-read")
        let go = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Import 1'")).firstMatch
        if go.exists { go.tap() } else { print("PROBE nothing to import") }
        pause(4); mark("4-imported")
        let third = open("detail:Running", "routes", "-sheet", "import:Running")
        XCTAssertTrue(choose(third, "Choose files"))
        third.terminate(); pause(2)
        mark("5-ended")
    }

    /// A journal's photos: picked and logged, picked and let go, ended in the middle.
    @MainActor func testPhotos() {
        func pick(_ app: XCUIApplication, _ button: String) -> Bool {
            let add = app.buttons[button].firstMatch
            if !add.isHittable { app.swipeUp() }
            guard tap(add, button) else { return false }
            guard tap(app.buttons["Choose photos"].firstMatch, "choose") else { return false }
            let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch
            guard photo.waitForExistence(timeout: 40) else { print("PROBE no photos"); return false }
            let done = app.buttons["Done"].firstMatch
            guard done.waitForExistence(timeout: 20) else { print("PROBE no Done"); print(app.debugDescription); return false }
            for _ in 0 ..< 4 where !done.isEnabled { pause(2); photo.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap(); pause(1) }
            done.tap()
            pause(5); return true
        }
        var app = open("/trackers", "default", "-sheet", "log:Garden log")
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 60)); pause(3)
        mark("0-before")
        XCTAssertTrue(pick(app, "Add photos")); shot(app, "photo-picked")
        mark("1-picked")
        let words = app.textViews.firstMatch
        if words.exists { words.tap(); words.typeText("zebra words") }
        app.buttons["Log it"].firstMatch.tap(); pause(6); shot(app, "photo-logged")
        mark("2-logged")
        app = open("/trackers", "default", "-sheet", "log:Garden log")
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 60)); pause(3)
        XCTAssertTrue(pick(app, "Add photos"))
        for name in ["Close", "Cancel"] where app.buttons[name].firstMatch.isHittable { app.buttons[name].firstMatch.tap(); break }
        pause(3); mark("3-let-go")
        app = open("/trackers", "default", "-sheet", "log:Garden log")
        XCTAssertTrue(app.buttons["Log it"].waitForExistence(timeout: 60)); pause(3)
        XCTAssertTrue(pick(app, "Add photos"))
        app.terminate(); pause(2); mark("4-ended")
        app = open("/profile", "default")
        XCTAssertTrue(tap(app.buttons["Edit your profile"].firstMatch, "edit", 60))
        XCTAssertTrue(tap(app.buttons["Choose a picture"].firstMatch, "choose"))
        let photo = app.images.matching(NSPredicate(format: "label BEGINSWITH 'Photo, '")).firstMatch
        if photo.waitForExistence(timeout: 40) { pause(1); photo.tap() }
        _ = app.buttons["Choose another picture"].waitForExistence(timeout: 30)
        mark("5-face-picked")
        if app.buttons["Save"].isEnabled { app.buttons["Save"].tap() }
        pause(5); mark("6-face-saved")
    }

    /// A post with its card's picture.
    @MainActor func testPost() {
        let app = open("/", "private-fields", "-sheet", "compose")
        let post = app.buttons["Post"].firstMatch
        XCTAssertTrue(post.waitForExistence(timeout: 60)); pause(4); shot(app, "post")
        mark("1-up")
        post.tap(); pause(5); mark("2-posted")
    }

    /// "Export my data", as Shortcuts runs it.
    @MainActor func testIntent() async throws {
        let app = open("/", "private-fields")
        XCTAssertTrue(app.buttons["Trackers"].firstMatch.waitForExistence(timeout: 60)); pause(3)
        mark("0-before")
        _ = try await IntentDefinitions(bundleIdentifier: "to.atpota.tracker").intents["ExportDataIntent"].makeIntent().run()
        pause(3); mark("1-run")
    }

    /// Pages seen, then home: what the app switcher keeps.
    @MainActor func testSwitcher() {
        let app = open("detail:Resting pulse", "private-fields")
        XCTAssertTrue(app.buttons["Edit Resting pulse"].waitForExistence(timeout: 60)); pause(3)
        XCUIDevice.shared.press(.home); pause(5)
        mark("1-home")
        app.activate(); pause(3)
        app.terminate(); pause(2); mark("2-ended")
    }

    /// A clock on the Lock Screen, stopped, and one the account is left with.
    @MainActor func testClock() {
        let app = open("detail:Reading", "private-fields")
        let start = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Start'")).firstMatch
        XCTAssertTrue(start.waitForExistence(timeout: 60)); pause(3)
        mark("0-before")
        _ = tap(start, "start"); pause(3); shot(app, "clock")
        XCUIDevice.shared.press(.home); pause(4); mark("1-going")
        app.activate(); pause(3)
        let stop = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Stop'")).firstMatch
        _ = tap(stop, "stop"); pause(3)
        XCUIDevice.shared.press(.home); pause(8); mark("2-stopped")
    }

    // MARK: Leaving

    @MainActor func testLeave1Switch() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Accounts"].firstMatch.waitForExistence(timeout: 60)); pause(4)
        mark("0-before")
        scroll(app, to: app.buttons["Accounts"].firstMatch); app.buttons["Accounts"].firstMatch.tap()
        let mira = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Mira'")).firstMatch
        XCTAssertTrue(tap(mira, "mira")); pause(8); shot(app, "switched")
        mark("1-switched")
        XCUIDevice.shared.press(.home); pause(4); mark("2-home")
    }

    @MainActor func testLeave2SignOut() {
        let app = open("/settings")
        XCTAssertTrue(app.buttons["Accounts"].firstMatch.waitForExistence(timeout: 60)); pause(4)
        let out = app.buttons["Sign out"].firstMatch
        for _ in 0 ..< 8 where !out.isHittable { app.swipeUp() }
        out.tap()
        let stay = app.buttons["Stay signed in"].firstMatch
        XCTAssertTrue(stay.waitForExistence(timeout: 20)); pause(1)
        mark("0-before")
        app.button("Sign out", beside: stay)?.tap(); pause(3); shot(app, "signout-1")
        pause(6); shot(app, "signout-2")
        mark("1-out")
        XCUIDevice.shared.press(.home); pause(5); mark("2-home")
    }

    @MainActor func testLeave3Delete() {
        let app = open("/settings/delete-account")
        XCTAssertTrue(app.staticTexts["Delete my whole account"].waitForExistence(timeout: 60)); pause(3)
        mark("0-before")
        let go = app.buttons["Delete my data"].firstMatch
        scroll(app, to: go); go.tap()
        XCTAssertTrue(tap(app.buttons["Delete it all"].firstMatch, "delete it all"))
        XCTAssertTrue(app.staticTexts["Your data is deleted"].waitForExistence(timeout: 120)); pause(3); shot(app, "deleted")
        mark("1-deleted")
        _ = tap(app.buttons["Done"].firstMatch, "done", 10); pause(3)
        XCUIDevice.shared.press(.home); pause(5); mark("2-home")
    }

    /// The ordinary app: nobody signed in, no server named.
    @MainActor func testLive() {
        let app = XCUIApplication()
        app.launch()
        pause(8); shot(app, "live"); mark("1-launched")
    }
}
