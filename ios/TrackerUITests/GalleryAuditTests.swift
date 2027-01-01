// The system's accessibility audit over the design gallery (docs/ios/port/
// 10-design-system.md §11). A test a section, each opened by its launch
// argument and walked to its foot, since an audit sees only what is on screen:
//
//     app test -only-testing:TrackerUITests/GalleryAuditTests/testFields
//
// Contrast is asked for by name (`TEST_RUNNER_CONTRAST=1` before the command):
// the audit measures it for minutes on four cores, and goes on in the
// simulator after its test has ended or timed out. ContrastTests holds every
// token pair on each run.
//
// Hit regions, descriptions and traits are judged at the ordinary text
// size; whether words are cut, at the largest, where the page is already
// laid out for them. (At the ordinary size that check grows the text in place
// and counts as cut whatever the growth pushed off the screen.) That every role
// grows is TypographyTests'.
//
// To pass over an issue, name the element and say why in `expected`; never a
// whole kind of issue.

import XCTest

nonisolated final class GalleryAuditTests: XCTestCase {
    /// The longest page by far, of names and values: at the ordinary size only.
    @MainActor func testTokens() throws { try audit("tokens", "Tokens", atLargestSize: false) }
    @MainActor func testActions() throws { try audit("actions", "Actions") }
    @MainActor func testChoosing() throws { try audit("choosing", "Choosing") }
    @MainActor func testFields() throws { try audit("fields", "Fields") }
    @MainActor func testLists() throws { try audit("lists", "Lists and headers") }
    @MainActor func testOverlays() throws { try audit("overlays", "Overlays") }
    @MainActor func testData() throws { try audit("data", "Data display") }
    @MainActor func testTiles() throws { try audit("tiles", "Tiles, ledger and rows") }
    @MainActor func testCheckin() throws { try audit("checkin", "Check-in") }
    @MainActor func testSocial() throws { try audit("social", "Friends and You") }
    @MainActor func testShell() throws { try audit("shell", "Shell") }

    /// An issue the design accepts, with its reason beside it.
    @MainActor private func expected(
        _ issue: XCUIAccessibilityAuditIssue, _ element: XCUIElement, in section: String
    ) -> Bool {
        // A swatch's value and a chart's day letter. The audit samples pixels
        // and misreads a few words this small; their pairs are among the 520
        // ContrastTests holds to 4.5:1.
        if section == "tokens", issue.auditType == .contrast {
            return element.label.hasPrefix("#") || element.label.count == 1
        }
        if section == "actions", issue.auditType == .contrast {
            // A pick that can't be pressed is drawn fainter, as WCAG allows.
            if element.label == "80 kg" { return true }
            // Busy: the words are hidden and a spinner turns in their place.
            if ["Create Run", "Leave", "Done"].contains(element.label) { return true }
            // Buttons with a key hint, whose own patch the audit measures the
            // words against. Each pair alone is ContrastTests'.
            if ["Cancel", "Later", "Next: goal", "Log Run"].contains(element.label) { return true }
            // A one-digit pick, as small as a chart's day letter.
            return element.label.count == 1
        }
        // A line half gone in the fade at the edge of a box that scrolls.
        if section == "shell", issue.auditType == .contrast {
            return ["Time spent", "Notes", "A form", "A workout", "A project"].contains(element.label)
        }
        // A value too long for its line scrolls inside the field, as any does.
        if section == "fields", issue.auditType == .textClipped { return element.elementType == .textField }
        if section == "lists" {
            // Someone's handle, which is what they are called here.
            if issue.auditType == .sufficientElementDescription { return element.label.hasPrefix("@") }
            // One word wider than its column at this size: it breaks where it
            // must, and all of it is there. And a row with faces, whose
            // initials keep the size of their circle; the same row without
            // them passes.
            if issue.auditType == .textClipped {
                return element.label.hasPrefix("@rowanfromthegardenclub") || element.label == "3 people checked in today"
            }
        }
        // "@jonasberg.bsky.social": wider than its tile at this size, so it breaks
        // before a dot, and all of it is there.
        if section == "tiles", issue.auditType == .textClipped, element.label.hasPrefix("@") { return true }
        // A tracker's emoji on a tile's chip, 22 points whatever the text size,
        // as the chip keeps its 40. The audit is given the glyph's own bounds, 26
        // by 26, and calls a frame no larger than its words clipped, however the
        // chip is marked or boxed; a check-in card's, at 24, passes. The pictures
        // show each whole on its chip.
        if section == "tiles", issue.auditType == .textClipped, ["🏃", "💧", "🤸"].contains(element.label) { return true }
        // Words that wrap, in a frame as wide as their longest line to the
        // point, which the audit finds too narrow for it on some runs. The
        // pictures it keeps show every letter, and `wrappedWordsHaveRoom`,
        // `aCheckinsWordsWrapWhole` and `someoneElsesTracker` hold the room they take.
        if issue.auditType == .textClipped {
            let whole = [
                "actions": ["Start something together"], "tiles": ["Track this too", "Stretch every morning before work"],
                "checkin": [
                    "Next at 20:30", "One is waiting", "One left from last night", "Start now", "Answer now", "Answer it now",
                    "How was today, overall?",
                ],
            ]
            if whole[section, default: []].contains(element.label) { return true }
        }
        // A bar 5 high that is read and never pressed. A larger frame would
        // cover the words beside it.
        if section == "checkin" || section == "shell", issue.auditType == .hitRegion {
            return ["Check-in progress", "New tracker"].contains(element.label)
        }
        // A bar 8 or 10 high that is read and never pressed. A larger frame
        // would cover the words beside it.
        if section == "data", issue.auditType == .hitRegion { return ["Run this week", "Level 9"].contains(element.label) }
        return false
    }

    @MainActor private func audit(_ section: String, _ title: String, atLargestSize: Bool = true) throws {
        continueAfterFailure = true
        var kinds: XCUIAccessibilityAuditType = [.hitRegion, .sufficientElementDescription, .elementDetection, .trait]
        if ProcessInfo.processInfo.environment["CONTRAST"] == "1" { kinds.insert(.contrast) }
        try walk(section, title, size: "UICTContentSizeCategoryL", for: kinds)
        if atLargestSize {
            try walk(section, title, size: "UICTContentSizeCategoryAccessibilityXXXL", for: .textClipped)
        }
    }

    @MainActor private func walk(
        _ section: String, _ title: String, size: String, for kinds: XCUIAccessibilityAuditType
    ) throws {
        let app = XCUIApplication()
        app.launchArguments = ["-gallery", section, "-UIPreferredContentSizeCategoryName", size]
        app.launch()
        XCTAssertTrue(app.navigationBars[title].waitForExistence(timeout: 30), "\(section) opens at its page")
        let page = app.scrollViews["gallery"]
        XCTAssertTrue(page.waitForExistence(timeout: 10))

        // What is under the bar, or cut by the foot of the screen, is judged
        // on the screen that shows it whole.
        let whole = app.frame.inset(by: UIEdgeInsets(top: 120, left: 0, bottom: 60, right: 0))
        var seen = Set<String>()
        var foot = try foot(of: page)
        for _ in 0..<60 {
            var isNameless = false
            try audited(app, for: kinds) { issue in
                guard let element = issue.element else {
                    isNameless = true
                    return true
                }
                let frame = element.frame
                guard whole.minY <= frame.minY, frame.maxY <= whole.maxY, !self.expected(issue, element, in: section) else { return true }
                // Once each: a screen overlaps the one before it.
                let first = seen.insert("\(issue.auditType.rawValue) \(element.elementType.rawValue) \(element.label)").inserted
                if first { print("\(section) at \(size): \(issue.compactDescription), “\(element.label)” at \(frame)") }
                return !first
            }
            if isNameless { try lookAgain(app, for: kinds, in: "\(section) at \(size)") }
            guard foot > whole.maxY else { return }
            // In the right-hand margin, where there is nothing to press.
            let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.85))
            from.press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.25)),
                withVelocity: .fast, thenHoldForDuration: 0.1)
            let next = try self.foot(of: page)
            // The last screen, its foot over the home indicator.
            if next >= foot { return }
            foot = next
        }
        XCTFail("\(section) has no foot")
    }

    /// An issue with no element, which the audit reads off the picture: words
    /// it finds no element for. Half dissolved under the bar, or cut by the foot
    /// of the screen, a line that has one looks like that too, and stops when
    /// the page moves a little. One that stays is real. The page moves back the
    /// way it came, so nothing is passed unseen.
    @MainActor private func lookAgain(_ app: XCUIApplication, for kinds: XCUIAccessibilityAuditType, in place: String) throws {
        for _ in 0..<4 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.5)).press(
                forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.98, dy: 0.55)),
                withVelocity: .slow, thenHoldForDuration: 0.2)
            var isStill = false
            try audited(app, for: kinds) { issue in
                if issue.element == nil { isStill = true }
                // One with an element is judged where the walk stops.
                return true
            }
            if !isStill { return }
        }
        // The audit can't say where, so the screen is with the results.
        add(XCTAttachment(screenshot: app.screenshot()))
        XCTFail("\(place): words with no element, wherever the page stands")
    }

    /// The audit gives up on a busy Mac ("failed to complete in time"): it gets
    /// a second try.
    @MainActor private func audited(
        _ app: XCUIApplication, for kinds: XCUIAccessibilityAuditType,
        _ passOver: @escaping (XCUIAccessibilityAuditIssue) throws -> Bool
    ) throws {
        do {
            try app.performAccessibilityAudit(for: kinds, passOver)
        } catch let error as NSError where error.domain == "com.apple.xcode.xctest.accessibilityAudit" && error.code == -56 {
            try app.performAccessibilityAudit(for: kinds, passOver)
        }
    }

    /// Where the lowest words on a page end. The page's plain containers reach
    /// further, to the foot of the screen.
    @MainActor private func foot(of page: XCUIElement) throws -> CGFloat {
        func lowest(_ element: any XCUIElementSnapshot) -> CGFloat {
            let own = element.elementType == .staticText ? element.frame.maxY : 0
            return max(own, element.children.map(lowest).max() ?? 0)
        }
        return lowest(try page.snapshot())
    }
}
