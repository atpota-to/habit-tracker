// The system's accessibility audit of a screen (docs/ios/port/
// 10-design-system-shell.md §11), for the screens' own tests:
//
//     try auditPage(app, "detail:Darts")      a page, as it stands
//     try auditSheet(app, "End the match")    a sheet over one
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
    @MainActor func auditPage(_ app: XCUIApplication, _ place: String) throws {
        // On a little, further, then back past where it stood, for the end of a page.
        for step in [0, -36, -36, 108, 36] {
<<<<<<< HEAD
            if step != 0 { nudge(app, by: CGFloat(step)) }
=======
            if step != 0 { drag(app, by: CGFloat(step)) }
>>>>>>> claude/ios-app-build
            if try audit(app, for: [.elementDetection, .hitRegion, .sufficientElementDescription, .trait], place) { return }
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

    /// False when it found words with no element.
    @MainActor private func audit(_ app: XCUIApplication, for kinds: XCUIAccessibilityAuditType, _ place: String) throws -> Bool {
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
                return [.tabBar, .key, .keyboard].contains(element.elementType)
            }
        }
        do { try look() } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            // A busy Mac's audit gives up ("failed to complete in time").
            try look()
        }
        return isWhole
    }

<<<<<<< HEAD
    /// Moves the page, by the margin on its right, where there is nothing to press.
    @MainActor private func nudge(_ app: XCUIApplication, by points: CGFloat) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.985, dy: 0.5))
=======
    /// Moves the page by so many points, down when they are positive, with
    /// nothing left over to carry it on. By its middle: at the right edge a drag
    /// can take hold of the scroll indicator, which goes the other way, and far.
    @MainActor func drag(_ app: XCUIApplication, by points: CGFloat, from height: CGFloat = 0.5) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: height))
>>>>>>> claude/ios-app-build
        from.press(forDuration: 0.05, thenDragTo: from.withOffset(CGVector(dx: 0, dy: points)), withVelocity: .slow, thenHoldForDuration: 0.2)
    }
}
