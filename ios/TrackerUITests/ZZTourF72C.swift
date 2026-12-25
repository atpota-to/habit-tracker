import XCTest

/// Scratch, never committed: flows walked, a picture of each step in both themes.
nonisolated final class ZZTourF72C: XCTestCase {
    @MainActor private var isPad: Bool { UIDevice.current.userInterfaceIdiom == .pad }
    private static let out = "/private/tmp/claude-501/s/285632413746/scratchpad/shots/f72-c/flow/"
    @MainActor private static var app = XCUIApplication()
    private static let mine = "did:plc:preview7harness7fixturez"
    private static let group = "/friends/groups?group=at://did:plc:preview7harness7fixturez/space/to.atpota.tracker.group/3mvs7x7u722k2"

    @MainActor @discardableResult private func open(_ route: String, _ arguments: [String] = ["-social"], fixture: String = "default") -> XCUIApplication {
        continueAfterFailure = true
        let app = XCUIApplication()
        app.launchArguments = ["-fixture", fixture, "-route", route] + arguments
        XCUIDevice.shared.appearance = .light
        app.launch()
        Self.app = app
        return app
    }

    @MainActor private func shot(_ name: String, _ theme: String) {
        let png = XCUIScreen.main.screenshot().pngRepresentation
        try? png.write(to: URL(fileURLWithPath: Self.out + name + (isPad ? "-ipad-" : "-iphone-") + theme + ".png"))
    }

    /// Light, then dark, of the same moment.
    @MainActor private func snap(_ name: String, settle: UInt32 = 700_000, dark: Bool = true) {
        usleep(settle)
        shot(name, "light")
        guard dark else { return }
        XCUIDevice.shared.appearance = .dark
        usleep(600_000)
        shot(name, "dark")
        XCUIDevice.shared.appearance = .light
        usleep(200_000)
    }

    @MainActor private func any(_ words: String, _ how: String = "CONTAINS") -> XCUIElement {
        Self.app.descendants(matching: .any).matching(NSPredicate(format: "label \(how) %@", words)).firstMatch
    }

    @MainActor @discardableResult private func wait(_ words: String, _ seconds: Double = 40, line: UInt = #line) -> Bool {
        let there = any(words).waitForExistence(timeout: seconds)
        XCTAssertTrue(there, "no \(words)", line: line)
        return there
    }

    @MainActor @discardableResult private func press(_ label: String, line: UInt = #line) -> Bool {
        let app = Self.app
        for query in [app.buttons[label], app.switches[label]] where query.firstMatch.exists { return tap(query.firstMatch, label, line) }
        let starts = app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND elementType IN %@", label,
            [XCUIElement.ElementType.button, .switch, .link, .radioButton, .menuItem, .toggle].map(\.rawValue))).firstMatch
        if starts.waitForExistence(timeout: 10) { return tap(starts, label, line) }
        let exact = any(label, "==")
        if exact.exists { return tap(exact, label, line) }
        XCTFail("no \(label)", line: line)
        return false
    }

    @MainActor private func tap(_ element: XCUIElement, _ label: String, _ line: UInt) -> Bool {
        for _ in 0 ..< 10 where !element.isHittable { usleep(200_000) }
        for _ in 0 ..< 6 where !element.isHittable { down(by: 0.3) }
        guard element.isHittable else { XCTFail("not hittable: \(label)", line: line); return false }
        element.tap()
        return true
    }

    @MainActor private func down(by share: CGFloat = 0.5, x: CGFloat = 0.6) {
        let app = Self.app
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.74))
        from.press(forDuration: 0.05, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: x, dy: 0.74 - share)), withVelocity: .default, thenHoldForDuration: 0.12)
    }

    @MainActor private func type(_ words: String, into label: String, line: UInt = #line) {
        let field = Self.app.descendants(matching: .any).matching(NSPredicate(
            format: "label BEGINSWITH %@ AND elementType IN %@", label,
            [XCUIElement.ElementType.textField, .textView, .searchField].map(\.rawValue))).firstMatch
        guard field.waitForExistence(timeout: 10) else { return XCTFail("no field \(label)", line: line) }
        field.tap()
        usleep(400_000)
        Self.app.typeText(words)
    }

    @MainActor private func pages(_ name: String, _ count: Int) {
        for page in 1 ... count {
            down()
            snap("\(name)-p\(page)", settle: 500_000)
        }
    }

    // MARK: Friends

    @MainActor func testFriends() {
        open("/friends")
        wait("Mira Okafor")
        press("All"); wait("Tomas Kral"); snap("fr-all"); pages("fr-all", 2)
        open("/friends")
        wait("Mira Okafor")
        press("Discover"); wait("Track this too"); snap("fr-disc"); pages("fr-disc", 2)
        open("/friends"); wait("Mira Okafor"); press("Discover"); wait("Track this too")
        press("Kind"); snap("fr-disc-kind")
        press("A form"); snap("fr-disc-form", settle: 1_200_000)
        type("zzzz", into: "Search"); snap("fr-disc-none", settle: 1_500_000)
    }

    @MainActor func testFriendsFind() {
        open("/friends"); wait("Mira Okafor")
        press("Invite someone from Bluesky"); snap("fr-invite")
        Self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.9)).tap(); usleep(500_000)
        press("More: "); snap("fr-more")
        Self.app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.95)).tap(); usleep(500_000)
        if !isPad { press("Find people"); snap("fr-find-open") }
        type("m", into: "Find people"); snap("fr-find-one", dark: false)
        Self.app.typeText("ira"); wait("@miraokafor"); snap("fr-find-mira")
        Self.app.typeText("qqqq"); snap("fr-find-none", settle: 1_500_000)
    }

    @MainActor func testReplies() {
        open(isPad ? "/friends" : "activity:Mira/Run"); wait("Mira Okafor")
        if isPad { press("Replies, 1"); wait("Same loop tomorrow"); snap("rep-open") }
        type("Well run. The canal floods at the bend by the lock every time it rains, so well done for going at all.", into: "Reply to Mira"); snap("rep-typed")
        press("Reply"); wait("The canal floods"); snap("rep-sent", settle: 1_200_000)
        for n in 1 ... 3 { Self.app.typeText("One more, number \(n)"); press("Reply"); usleep(700_000) }
        snap("rep-more", settle: 1_200_000)
    }

    @MainActor func testDiscoverTake() {
        open("/friends"); wait("Mira Okafor"); press("Discover"); wait("Track this too")
        press("Track this too"); snap("take-toast", settle: 900_000)
    }

    /// All and Discover where the feed is held, refuses, has nobody, isn't there or can't be reached.
    @MainActor func testFriendsStates() {
        for (name, arguments) in [("err", ["-social", "error"]), ("hold", ["-social", "hold"]), ("empty", ["-social", "empty"]), ("dark", []), ("off", ["-social", "-offline"])] {
            open("/friends", arguments); _ = Self.app.buttons["Discover"].firstMatch.waitForExistence(timeout: 40)
            press("All"); snap("fs-\(name)-all", settle: 1_500_000, dark: name == "err")
            press("Discover"); snap("fs-\(name)-disc", settle: 1_500_000, dark: name == "err")
        }
    }

    private static let big = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL"]

    /// What is typed and its button over the keys, at the largest text.
    @MainActor func testBigTyping() {
        open("activity:Mira/Run", ["-social"] + Self.big); wait("Reply")
        type("Well run", into: "Reply to Mira"); snap("big-rep-typed", settle: 1_200_000)
        open("challenge:Autumn kilometres", ["-social", "-spaces"] + Self.big); wait("Standings")
        type("See you there", into: "Add a note"); snap("big-note-typed", settle: 1_200_000)
        press("Post"); snap("big-note-sent", settle: 1_500_000)
        open("/friends", ["-social"] + Self.big); wait("Mira"); pages("big-fr", 2)
    }

    /// Offline, once the read has given up (7 s of tries).
    @MainActor func testOffline() {
        open("/friends", ["-social", "-offline"]); _ = Self.app.buttons["Discover"].firstMatch.waitForExistence(timeout: 40)
        press("All"); snap("fs-off-all", settle: 11_000_000)
        press("Following"); snap("fs-off-fol", settle: 2_000_000)
    }

    /// Names typed and entered at once, on a hardware keyboard: every letter kept.
    @MainActor func testTypedFast() {
        open("/profile/edit"); wait("Edit profile"); type(" of the northern quarter", into: "Name")
        let name = Self.app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Name'")).firstMatch
        XCTAssertEqual(name.value as? String, "Alex Rivera of the northern quarter")
        open("/friends/groups/new-group", ["-social", "-spaces"]); wait("New group"); type("Sunday swims in the lido", into: "Name")
        XCTAssertEqual(Self.app.textFields.matching(NSPredicate(format: "label BEGINSWITH 'Name'")).firstMatch.value as? String, "Sunday swims in the lido")
    }

    // MARK: A profile

    @MainActor func testProfile() {
        open("person:Mira"); wait("32.1")
        press("More for Mira Okafor"); snap("pr-more")
        press("Block Mira Okafor"); wait("Block"); snap("pr-block")
        press("Block"); snap("pr-blocked", settle: 1_500_000)
        press("Unblock"); snap("pr-unblocked", settle: 1_500_000)
    }

    @MainActor func testProfileMore() {
        open("person:Mira"); wait("32.1"); pages("pr", 2)
        open("person:Mira"); wait("32.1")
        press("More for Mira Okafor"); press("Report Mira Okafor"); wait("Report"); snap("pr-report")
        press("Spam"); snap("pr-report-picked")
        press("Send"); snap("pr-report-sent", settle: 1_500_000)
        open("person:Mira"); wait("32.1")
        press("More for Mira Okafor"); press("Invite to a challenge"); wait("Start something together"); snap("pr-invite")
        open("person:Priya"); wait("Priya"); snap("pr-priya", settle: 2_000_000); press("Follow"); snap("pr-priya-followed", settle: 900_000)
    }

    // MARK: Groups and challenges

    @MainActor func testGroups() {
        open("/friends/groups", ["-social", "-spaces"]); wait("Crew 400 km"); snap("gr"); pages("gr", 2)
        open(Self.group, ["-social", "-spaces"]); wait("Crew 400 km"); snap("gp", settle: 1_500_000); pages("gp", 2)
        open(Self.group, ["-social", "-spaces"]); wait("Crew 400 km")
        press("Add people"); snap("gp-add"); type("pri", into: "Who to add"); snap("gp-add-typed", settle: 1_500_000)
        open(Self.group, ["-social", "-spaces"]); wait("Crew 400 km")
        press("Remove "); snap("gp-remove")
        open(Self.group, ["-social", "-spaces"]); wait("Crew 400 km")
        press("Delete the group"); snap("gp-delete")
    }

    @MainActor func testChallenge() {
        open("challenge:Autumn kilometres", ["-social", "-spaces"]); wait("Standings"); snap("ch", settle: 1_500_000); pages("ch", 2)
        type("See you all on Sunday", into: "Add a note"); snap("ch-note")
        open("challenge:Autumn kilometres", ["-social", "-spaces"]); wait("Standings")
        press("More: "); snap("ch-more")
        open("challenge:Autumn kilometres", ["-social", "-spaces"]); wait("Standings")
        press("Share this challenge"); snap("ch-share", settle: 1_500_000)
        open("challenge:Autumn kilometres", ["-social", "-spaces", "-challenge-sheet", "invite"]); wait("Invite"); type("pri", into: "Who to invite"); snap("ch-invite-typed", settle: 1_500_000)
        open("challenge:Autumn kilometres", ["-social", "-spaces", "-challenge-sheet", "edit"]); wait("Edit"); pages("ch-edit", 2)
    }

    @MainActor func testChallengeOthers() {
        open("challenge:100 km in November"); wait("November"); snap("ca", settle: 1_500_000); pages("ca", 1)
        press("Join"); wait("Count"); snap("ca-join", settle: 1_200_000); press("Join"); snap("ca-joined", settle: 1_500_000)
        press("More: "); snap("ca-more")
    }

    @MainActor func testNewChallenge() {
        open("/friends/groups/new", ["-social", "-spaces"]); wait("One of my trackers"); press("One of my trackers"); snap("nc-1"); press("Run"); snap("nc-1b")
        press("Next: the rules"); snap("nc-2"); pages("nc-2", 1); press("Most km"); snap("nc-2b")
        type("Winter miles", into: "Name"); snap("nc-2c")
        press("Next: who"); snap("nc-3"); pages("nc-3", 1); press("Create Winter miles"); snap("nc-4", settle: 2_000_000)
        pages("nc-4", 1)
    }

    @MainActor func testNewGroup() {
        open("/friends/groups/new-group", ["-social", "-spaces"]); wait("New group"); snap("ng-1")
        type("Sunday swims", into: "Name"); snap("ng-2"); type("pri", into: "Who’s in it"); snap("ng-3", settle: 1_500_000)
        press("Priya Nair"); snap("ng-4", settle: 900_000)
        press("Create Sunday swims"); snap("ng-5", settle: 2_500_000)
    }

    // MARK: You

    @MainActor func testYou() {
        open("/profile", ["-social", "-spaces", "-unread"]); wait("Alex Rivera"); pages("you", 2)
        open("/profile/edit"); wait("Edit profile"); pages("ed", 1)
        open("/profile/edit"); wait("Edit profile"); type(" the third", into: "Name"); snap("ed-typed"); press("Cancel"); snap("ed-leave", settle: 900_000)
        open("/achievements"); wait("Level"); pages("ac", 3)
        open("/leaderboard"); wait("XP"); pages("lb", 1)
        open("/notifications", ["-social", "-unread"]); wait("Notifications"); snap("no", settle: 1_500_000); pages("no", 2)
    }

    // MARK: What VoiceOver has

    /// Every element with a name, in order: its kind, label, value and frame.
    @MainActor private func tree(_ name: String) {
        guard let root = try? Self.app.snapshot() else { return XCTFail("no tree \(name)") }
        var lines: [String] = []
        func walk(_ node: any XCUIElementSnapshot, _ depth: Int) {
            let f = node.frame, value = (node.value as? String) ?? ""
            let isControl = [.button, .link, .textField, .switch, .searchField, .textView, .toggle, .menuItem].contains(node.elementType)
            if !node.label.isEmpty || !value.isEmpty || isControl {
                let small = isControl && node.isEnabled && (f.width < 43.5 || f.height < 43.5) ? " SMALL" : ""
                lines.append(String(repeating: " ", count: min(depth, 12)) + "\(node.elementType.rawValue) \"\(node.label)\"" + (value.isEmpty ? "" : " = \"\(value)\"")
                    + " [\(Int(f.minX)),\(Int(f.minY)),\(Int(f.width)),\(Int(f.height))]" + (node.isSelected ? " selected" : "") + (node.isEnabled ? "" : " disabled") + small)
            }
            for child in node.children { walk(child, depth + 1) }
        }
        walk(root, 0)
        try? lines.joined(separator: "\n").write(toFile: "/private/tmp/claude-501/s/285632413746/scratchpad/shots/f72-c/tree/\(name)-\(isPad ? "ipad" : "iphone").txt", atomically: true, encoding: .utf8)
    }

    @MainActor func testTrees() {
        for (name, route) in [("friends", "/friends"), ("act", "activity:Mira/Run"), ("prof", "person:Mira"), ("profci", "person:Mira/check-ins"), ("profb", "person:Mira/badges"), ("folw", "person:Mira/followers"), ("notes", "/notifications"), ("groups", "/friends/groups"), ("group", Self.group), ("ch", "challenge:Autumn kilometres"), ("ca", "challenge:100 km in November"), ("you", "/profile"), ("ach", "/achievements"), ("leader", "/leaderboard"), ("settings", "/settings"), ("blocked", "/settings/blocked"), ("spaces", "/settings/spaces"), ("invites", "/settings/invites"), ("edit", "/profile/edit"), ("newch", "/friends/groups/new"), ("newgroup", "/friends/groups/new-group")] {
            open(route, ["-social", "-spaces"]); usleep(3_500_000); tree(name)
        }
    }

    @MainActor func testSheetTrees() {
        for sheet in ["invite", "edit", "leave", "delete"] {
            open("challenge:Autumn kilometres", ["-social", "-spaces", "-challenge-sheet", sheet]); usleep(3_500_000); tree("ch-" + sheet)
        }
        open("challenge:100 km in November", ["-social", "-spaces", "-challenge-sheet", "join"]); usleep(3_500_000); tree("ch-join")
        for row in ["pause", "visibility", "engagement", "streak", "autoShare", "theme", "units", "data", "agent"] {
            open("/settings", ["-social", "-spaces", "-sheet", "setting:" + row]); usleep(3_500_000); tree("s-" + row)
        }
        open("/settings", ["-accounts", "-sheet", "accounts"]); usleep(3_500_000); tree("s-accounts")
        open("/settings", ["-stripe", "configured", "-sheet", "setting:support"]); usleep(3_500_000); tree("s-support")
    }

    /// What only shows on a turned iPad.
    @MainActor func testTurned() {
        guard isPad else { return }
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        for (name, route) in [("friends", "/friends"), ("spaces", "/settings/spaces"), ("invites", "/settings/invites"), ("you", "/profile"), ("settings", "/settings"), ("ch", "challenge:Autumn kilometres"), ("groups", "/friends/groups"), ("prof", "person:Mira")] {
            open(route, ["-social", "-spaces"]); usleep(1_500_000); snap("land-" + name)
        }
        open("/profile", ["-social", "-first-load", "hold"]); usleep(1_500_000); snap("land-youhold")
    }

    @MainActor func testInvites() {
        open("/settings", ["-social", "-referral", "mira"]); wait("Check-ins"); press("You were invited"); snap("se-referral", settle: 1_200_000)
        press("Yes, they did"); snap("se-referral-yes", settle: 1_200_000)
        open("challenge:Autumn kilometres", ["-social", "-spaces", "-challenge-sheet", "invite"]); wait("Invite"); type("pri", into: "Who to invite"); snap("ch-invite-typed", settle: 1_500_000)
        press("Priya Nair"); snap("ch-invite-picked"); press("Write the post"); snap("ch-invite-post", settle: 1_500_000)
    }

    @MainActor func testSettings() {
        open("/settings", ["-social", "-spaces"]); wait("Check-ins"); pages("se", 2)
        press("Sign out"); snap("se-signout", settle: 900_000)
        open("/settings/invites"); wait("Invite friends"); pages("iv", 1)
        open("/settings/spaces", ["-social", "-spaces"]); wait("Just you"); pages("sp", 1)
        open("/settings/blocked"); wait("Blocked accounts"); press("Unblock"); snap("bl-un", settle: 900_000)
        open("/settings", ["-social", "-spaces"]); wait("Check-ins")
        press("Pause check-ins"); press("A day you pick"); snap("se-pauseday", settle: 900_000)
        open("/settings", ["-social", "-spaces"]); wait("Check-ins")
        press("Who can like and reply"); press("No one"); snap("se-noone", settle: 900_000)
    }
}
