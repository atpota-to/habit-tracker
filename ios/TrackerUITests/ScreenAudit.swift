// The system's accessibility audit of a screen (docs/ios/port/
// 10-design-system-shell.md §11), for the screens' own tests:
//
//     try auditPage(app, "detail:Darts")      a page, as it stands
//     try auditSheet(app, "End the match")    a sheet over one
//     try auditThemes(app, "/check-ins")      either, light and then dark
//     try assertReads(app, ["Water", "Move Water up"], "/check-ins/evening")
//
// The audit reads words off the picture too, and says "Potentially inaccessible
// text", with no element, for any it can't place. A line half dissolved over a
// foot, blurred under the bar or cut by the edge of the screen looks like that,
// and so do a page's words round a sheet. Contrast is left to TrackerKit's
// ContrastTests: that check misreads words over an edge that fades.

import XCTest

extension XCTestCase {
    /// Fails for whatever the audit finds. Words it finds no element for are
    /// looked at again with the page moved a little: one that stays is real.
    /// - Parameter line: How a line of words starts in a row that is held to
    ///   move it. The audit takes each such line for a control, too low to
    ///   press, when the whole row is what is held.
    @MainActor func auditPage(_ app: XCUIApplication, _ place: String, inAHeldRow line: String? = nil) throws {
        // On a little, further, then back past where it stood, for the end of a page.
        for step in [0, -36, -36, 108, 36] {
            if step != 0 { drag(app, by: CGFloat(step)) }
            if try audit(app, for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait], place, inAHeldRow: line) { return }
        }
        // The audit can't say where, so the screen is with the results.
        add(XCTAttachment(screenshot: app.screenshot()))
        XCTFail("\(place): words with no element, wherever the page stands")
    }

    /// A sheet at the ordinary text size, where the page's words show round it;
    /// or, with `covers`, one that hides the page, whose own words all have to
    /// be read.
    @MainActor func auditSheet(_ app: XCUIApplication, _ place: String, covers: Bool = false) throws {
        guard covers else {
            _ = try audit(app, for: [.hitRegion, .sufficientElementDescription, .trait], place)
            return
        }
        XCTAssertTrue(try audit(app, for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait], place),
                      "\(place): words with no element")
    }

    /// A page, or a sheet over one, light and then dark: the app follows the
    /// system's theme, so one launch does for both.
    @MainActor func auditThemes(_ app: XCUIApplication, _ place: String, isSheet: Bool = false) throws {
        let device = XCUIDevice.shared
        defer { device.appearance = .light }
        for (theme, name) in [(XCUIDevice.Appearance.light, "light"), (.dark, "dark")] {
            device.appearance = theme
            if isSheet { try auditSheet(app, "\(place), \(name)") } else { try auditPage(app, "\(place), \(name)") }
        }
    }

    /// Fails unless the screen names these one after another, which is the order
    /// VoiceOver goes in. Each is how a name starts; others may come between.
    @MainActor func assertReads(_ app: XCUIApplication, _ names: [String], _ place: String) throws {
        var read: [String] = []
        func walk(_ element: any XCUIElementSnapshot) {
            if !element.label.isEmpty { read.append(element.label) }
            element.children.forEach(walk)
        }
        walk(try app.snapshot())
        var next = 0
        for name in names {
            guard let at = read[next...].firstIndex(where: { $0.hasPrefix(name) }) else {
                return XCTFail("\(place): \(name) isn't read after \(names.prefix { $0 != name }.last ?? "the start"): \(read)")
            }
            next = at + 1
        }
    }

    /// False when it found words with no element.
    @MainActor private func audit(
        _ app: XCUIApplication, for kinds: XCUIAccessibilityAuditType, _ place: String, inAHeldRow line: String? = nil
    ) throws -> Bool {
        var isWhole = true
        func look() throws {
            isWhole = true
            try app.performAccessibilityAudit(for: kinds) { issue in
                XCTContext.runActivity(named: "\(place): \(issue.compactDescription) \(issue.element?.debugDescription ?? "")") { _ in }
                guard let element = issue.element else {
                    isWhole = false
                    return true
                }
                // The system's own.
                if [.tabBar, .key, .keyboard].contains(element.elementType) { return true }
                // How far along a flow is: a bar 5 high, to be read, with
                // nothing there to press.
                if issue.auditType == .hitRegion {
                    return ["Check-in progress", "New tracker progress"].contains(element.label)
                        || line.map { element.elementType == .staticText && element.label.hasPrefix($0) } ?? false
                }
                // A handle is a name, whatever it is made of.
                return issue.auditType == .sufficientElementDescription && element.label.hasPrefix("@")
            }
        }
        do { try look() } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            // A busy Mac's audit gives up ("failed to complete in time").
            try look()
        }
        return isWhole
    }

    /// Moves the page by so many points, down when they are positive, with
    /// nothing left over to carry it on. By its middle: at the right edge a drag
    /// can take hold of the scroll indicator, which goes the other way, and far.
    @MainActor func drag(_ app: XCUIApplication, by points: CGFloat, from height: CGFloat = 0.5) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height))
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: points)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
}
