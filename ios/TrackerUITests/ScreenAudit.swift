// The system's accessibility audit of a screen (docs/ios/port/
// 10-design-system-shell.md §11), for the screens' own tests:
//
//     try auditPage(app, "detail:Darts")      a page, as it stands
//     try auditSheet(app, "End the match")    a sheet over one
//     try auditThemes(app, "/check-ins")      either, light and then dark
//     try assertReads(app, ["Water", "Move Water up"], "/check-ins/evening")
//     try assertFits(app, "/profile")         nothing past the page's side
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

    /// Fails for anything on the page that runs past its side, as a word can at
    /// the largest text. What stands in a row of its own that scrolls sideways
    /// is let be.
    @MainActor func assertFits(_ app: XCUIApplication, _ place: String) throws {
        let width = app.frame.width
        func check(_ element: any XCUIElementSnapshot, inPage: Bool = false) {
            let isScroll = element.elementType == .scrollView
            if isScroll, inPage { return }
            if [.button, .link, .switch, .textField, .searchField, .staticText].contains(element.elementType), !element.frame.isEmpty {
                XCTAssertGreaterThanOrEqual(element.frame.minX, -0.5, "\(place): \(element.label)")
                XCTAssertLessThanOrEqual(element.frame.maxX, width + 0.5, "\(place): \(element.label)")
            }
            for child in element.children { check(child, inPage: inPage || isScroll) }
        }
        check(try app.snapshot())
    }

    /// Down the page until this is on the screen: what stands far down a list
    /// isn't there at all until then.
    @MainActor func scroll(_ app: XCUIApplication, to element: XCUIElement) {
        for _ in 0..<12 where !(element.exists && element.isHittable) { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(element.exists, "\(element) is nowhere down the page")
    }

    /// The system's own: the tab bar, its keys, and on an iPad the strip of
    /// suggestions over them, whose places have no name while empty.
    @MainActor func isSystems(_ element: XCUIElement, in app: XCUIApplication) -> Bool {
        if [.tabBar, .key, .keyboard].contains(element.elementType) { return true }
        let strip = app.otherElements["SystemInputAssistantView"]
        return strip.exists && strip.frame.contains(element.frame)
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
<<<<<<< HEAD
                if self.isSystems(element, in: app) { return true }
                // How far along a check-in or a flow is: a bar 5 high, to be
                // read, with nothing there to press.
                if issue.auditType == .hitRegion { return element.label.hasSuffix(" progress") }
=======
                // The system's own.
                if [.tabBar, .key, .keyboard].contains(element.elementType) { return true }
                // How far along a check-in is: a bar 5 high, to be read, with
                // nothing there to press.
                if issue.auditType == .hitRegion {
                    return element.label == "Check-in progress"
                        || line.map { element.elementType == .staticText && element.label.hasPrefix($0) } ?? false
                }
>>>>>>> claude/ios-app-build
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
