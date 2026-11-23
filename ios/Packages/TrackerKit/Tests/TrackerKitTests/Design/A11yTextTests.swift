import Foundation
import Testing
import TrackerKit

/// 10 §13 "Text that primitives compose": `A11yText` and `DesignStrings`.
/// Every inline vector of the section, then every row of
/// `js-design-text.json`: the words the web's own primitives render
/// (`ios/Tools/trackerkit-data/design-pure.mjs`). The charts' text
/// alternatives are checked beside their geometry, in `ChartGeometryTests`,
/// and the number inputs' in `StepValueTests`.
@Suite struct A11yTextTests {
    static let enUS = Locale(identifier: "en_US")

    // MARK: 10 §13's vectors

    @Test func initialsVectors() {
        #expect(A11yText.initials(of: "Mira Okafor") == "MO")
        #expect(A11yText.initials(of: "alexrivera.bsky.social") == "AL")
        #expect(A11yText.initials(of: "@sam") == "SA")
        #expect(A11yText.initials(of: "Jean-Luc Picard Jr") == "JJ")
        #expect(A11yText.initials(of: "é") == "É")
        #expect(A11yText.initials(of: "   ") == "")
        #expect(A11yText.initials(of: "") == "")
        // The grapheme form (10 §9.6): the web splits by code point and
        // drops the skin tone.
        #expect(A11yText.initials(of: "👍🏽 Bob") == "👍🏽B")
        // Only one "@", and only at the very start.
        #expect(A11yText.initials(of: "@@sam") == "@S")
        #expect(A11yText.initials(of: " @sam") == "@S")
    }

    @Test func elapsedVectors() {
        let rows: [(Double, String, String)] = [
            (0, "0:00", "0 seconds"), (42, "0:42", "42 seconds"), (725, "12:05", "12 minutes 5 seconds"),
            (3972, "1:06:12", "1 hour 6 minutes 12 seconds"), (3600, "1:00:00", "1 hour"),
            (86399, "23:59:59", "23 hours 59 minutes 59 seconds"),
        ]
        for (seconds, clock, spoken) in rows {
            #expect(A11yText.formatElapsed(seconds: seconds) == clock)
            #expect(A11yText.spokenDuration(seconds: seconds) == spoken)
            #expect(A11yText.formatElapsed(seconds: Int(seconds)) == clock)
            #expect(A11yText.spokenDuration(seconds: Int(seconds)) == spoken)
        }
        #expect(A11yText.formatElapsed(seconds: 59.9) == "0:59")
        #expect(A11yText.formatElapsed(seconds: -5) == "0:00")
        #expect(A11yText.formatElapsed(seconds: -5.5) == "0:00")
        // nil and NaN are 0, and so is what no clock can show.
        #expect(A11yText.formatElapsed(seconds: nil) == "0:00")
        #expect(A11yText.formatElapsed(seconds: .nan) == "0:00")
        #expect(A11yText.formatElapsed(seconds: .infinity) == "0:00")
        #expect(A11yText.spokenDuration(seconds: nil) == "0 seconds")
        // Singular only for 1.
        #expect(A11yText.spokenDuration(seconds: 3661) == "1 hour 1 minute 1 second")
        #expect(A11yText.spokenDuration(seconds: 7322) == "2 hours 2 minutes 2 seconds")
        #expect(A11yText.clockName(timerLabel: "Reading", seconds: 3960) == "Reading, 1 hour 6 minutes")
        #expect(A11yText.clockName(seconds: 0) == "Time, 0 seconds")
    }

    @Test func charCountVectors() {
        #expect(A11yText.countShows(length: 39, max: 40))
        #expect(A11yText.countShows(length: 32, max: 40))
        #expect(!A11yText.countShows(length: 31, max: 40))
        #expect(A11yText.countShows(length: 4, max: 5))
        #expect(!A11yText.countShows(length: 3, max: 5))
        // Never without a max; always with `always`.
        #expect(!A11yText.countShows(length: 5, max: nil))
        #expect(!A11yText.countShows(length: 5, max: nil, always: true))
        #expect(!A11yText.countShows(length: 0, max: 0, always: true))
        #expect(A11yText.countShows(length: 0, max: 40, always: true))
        #expect(A11yText.charCountText(length: 39, max: 40) == "1 character left")
        #expect(A11yText.charCountText(length: 0, max: 40) == "40 characters left")
        #expect(A11yText.charCountText(length: 40, max: 40) == "0 characters left")
        #expect(A11yText.charCountText(length: 45, max: 40) == "0 characters left")
        // The length is UTF-16 units, as maxLength counts on the web.
        #expect(A11yText.charCountText(length: "🙂 ok".utf16.count, max: 6) == "1 character left")
    }

    @Test func badgeVectors() {
        #expect(A11yText.badgeText(3) == "3")
        #expect(A11yText.badgeText(99) == "99")
        #expect(A11yText.badgeText(100) == "99+")
        #expect(A11yText.badgeWords(3) == "3 new")
        #expect(A11yText.badgeWords(0) == "")
        #expect(A11yText.badgeWords(-1) == "")
        // The words follow the item's name after ", ", with no space before the comma.
        #expect(A11yText.navItemName("You", badge: 3) == "You, 3 new")
        #expect(A11yText.navItemName("You", badge: 5, badgeLabel: "5 new notifications") == "You, 5 new notifications")
        #expect(A11yText.navItemName("You", badge: 0, badgeLabel: "0 new notifications") == "You")
    }

    @Test func feedVectors() {
        #expect(A11yText.feedFigureText(count: nil, one: "like", many: "likes") == nil)
        #expect(A11yText.feedFigureText(count: 0, one: "like", many: "likes") == "0 likes")
        #expect(A11yText.feedFigureText(count: 1, one: "like", many: "likes") == "1 like")
        #expect(A11yText.feedFigureText(count: 4, one: "like", many: "likes") == "4 likes")
        #expect(A11yText.feedFigureText(count: 0, one: "reply", many: "replies") == "0 replies")
        #expect(A11yText.feedFigureText(count: 1, one: "reply", many: "replies") == "1 reply")
        #expect(A11yText.feedFigureText(count: 4, one: "reply", many: "replies") == "4 replies")
        #expect(A11yText.likeLabel(count: nil) == "Like")
        #expect(A11yText.likeLabel(count: 1) == "Like, 1 like")
        #expect(A11yText.likeLabel(count: 3) == "Like, 3 likes")
        #expect(A11yText.repliesLabel(count: nil) == "Replies")
        #expect(A11yText.repliesLabel(count: 1) == "Replies, 1")
        #expect(A11yText.replyFieldName(replyTo: "Mira") == "Reply to Mira")
        #expect(A11yText.replyFieldName(replyTo: "Mira", fieldLabel: "Add a note") == "Add a note")
        #expect(A11yText.replyFieldName() == "Reply")
    }

    @Test func sectionActionVectors() {
        #expect(A11yText.sectionActionName(label: "See all", title: "Groups and challenges") == "See all, Groups and challenges")
        #expect(A11yText.sectionActionName(label: "All settings", title: "Settings") == "All settings")
        #expect(A11yText.sectionActionName(label: "See all", title: "") == "See all")
        #expect(A11yText.sectionActionName(label: "See all", title: nil) == "See all")
        #expect(A11yText.sectionActionName(label: "Edit", title: "Settings") == "Edit, Settings")
        #expect(A11yText.sectionActionName(label: "SEE SETTINGS", title: "settings") == "SEE SETTINGS")
        #expect(A11yText.sectionActionName(label: "Settings", title: "All settings") == "Settings, All settings")
    }

    /// The case is taken off as `toLowerCase()` takes it: a capital sigma
    /// that ends a word is "ς", any other "σ". Each answer is the web's
    /// (Section.jsx rendered; the same rows are in `js-design-text.json`).
    @Test func sectionActionReadsAFinalSigmaAsTheWebDoes() {
        // "ΟΔΟΣ ΑΛΦΑ" lowers to "οδος αλφα": it holds "οδος", and not "οδοσ".
        #expect(A11yText.sectionActionName(label: "ΟΔΟΣ ΑΛΦΑ", title: "οδος") == "ΟΔΟΣ ΑΛΦΑ")
        #expect(A11yText.sectionActionName(label: "ΟΔΟΣ ΑΛΦΑ", title: "οδοσ") == "ΟΔΟΣ ΑΛΦΑ, οδοσ")
        // "ΟΔΟΣΑ" lowers to "οδοσα" and the title "ΟΔΟΣ" to "οδος".
        #expect(A11yText.sectionActionName(label: "ΟΔΟΣΑ", title: "ΟΔΟΣ") == "ΟΔΟΣΑ, ΟΔΟΣ")
        #expect(A11yText.sectionActionName(label: "ΑΣ", title: "ας") == "ΑΣ")
        #expect(A11yText.sectionActionName(label: "ΑΣ", title: "ασ") == "ΑΣ, ασ")
        #expect(A11yText.sectionActionName(label: "Edit οδος", title: "ΟΔΟΣ") == "Edit οδος")
        #expect(A11yText.sectionActionName(label: "Edit οδοσ", title: "ΟΔΟΣ") == "Edit οδοσ, ΟΔΟΣ")
    }

    @Test func levelVectors() {
        let summary = A11yText.levelSummary(level: 9, title: "Committed", xpToNext: 340, nextLevel: 10, locale: Self.enUS)
        #expect(summary == "Level 9, Committed. 340 XP to 10.")
        #expect(A11yText.levelXPText(level: 9, xpToNext: 340, nextLevel: 10, locale: Self.enUS) == "340 XP to 10")
        #expect(A11yText.levelLinkName(summary: summary, note: "23 days checked in") == "Level 9, Committed. 340 XP to 10. 23 days checked in.")
        #expect(A11yText.levelLinkName(summary: summary, note: nil) == summary)
        #expect(A11yText.levelLinkName(summary: summary, note: "") == summary)
        // The next level falls back to level + 1.
        #expect(A11yText.levelSummary(level: 9, title: "Committed", xpToNext: 340, nextLevel: nil, locale: Self.enUS) == "Level 9, Committed. 340 XP to 10.")
        // The XP in the locale's digits, drawn and spoken alike.
        #expect(A11yText.levelSummary(level: 3, title: "Sprout", xpToNext: 1140, nextLevel: nil, locale: Self.enUS) == "Level 3, Sprout. 1,140 XP to 4.")
        #expect(A11yText.levelXPText(level: 3, xpToNext: 1140, nextLevel: nil, locale: Self.enUS) == "1,140 XP to 4")
        let german = Locale(identifier: "de_DE")
        #expect(A11yText.levelSummary(level: 3, title: "Sprout", xpToNext: 1140, nextLevel: nil, locale: german) == "Level 3, Sprout. 1.140 XP to 4.")
        // An empty title counts as none; no XP, no XP sentence; a 0 is printed.
        #expect(A11yText.levelSummary(level: 9, title: "", xpToNext: nil, nextLevel: nil, locale: Self.enUS) == "Level 9.")
        #expect(A11yText.levelSummary(level: 9, title: nil, xpToNext: nil, nextLevel: nil, locale: Self.enUS) == "Level 9.")
        #expect(A11yText.levelSummary(level: 12, title: "Dedicated", xpToNext: 0, nextLevel: 13, locale: Self.enUS) == "Level 12, Dedicated. 0 XP to 13.")
        #expect(A11yText.levelXPText(level: 9, xpToNext: nil, nextLevel: 10, locale: Self.enUS) == nil)
    }

    @Test func heroVectors() {
        #expect(A11yText.heroHeadline(state: "due", remaining: 6) == "6 to go")
        #expect(A11yText.heroHeadline(state: "upcoming", nextTime: "20:30") == "Next at 20:30")
        #expect(A11yText.heroHeadline(state: "upcoming") == "Nothing due")
        #expect(A11yText.heroHeadline(state: "waiting", remaining: 1) == "One is waiting")
        #expect(A11yText.heroHeadline(state: "waiting", remaining: 3) == "3 are waiting")
        #expect(A11yText.heroHeadline(state: "partial", done: 2, total: 3) == "2 of 3 today")
        #expect(A11yText.heroHeadline(state: "catchup", remaining: 1) == "One left from last night")
        #expect(A11yText.heroHeadline(state: "catchup", remaining: 2) == "2 left from last night")
        // The singular for any remaining of 1 or less, 0 too.
        #expect(A11yText.heroHeadline(state: "waiting", remaining: 0) == "One is waiting")
        #expect(A11yText.heroHeadline(state: "catchup", remaining: 0) == "One left from last night")
        // A word that is no state reads as due (05's `anytime` is one).
        #expect(A11yText.heroHeadline(state: "anytime", remaining: 4) == "4 to go")

        #expect(A11yText.heroStartLabel(state: "due") == "Start")
        #expect(A11yText.heroStartLabel(state: "upcoming") == "Start now")
        #expect(A11yText.heroStartLabel(state: "waiting") == "Answer now")
        #expect(A11yText.heroStartLabel(state: "partial") == "Start")
        #expect(A11yText.heroStartLabel(state: "catchup") == "Answer it now")
        #expect(A11yText.heroStartLabel(state: "anytime") == "Start")
        #expect(A11yText.heroKeyHint("Space") == "or press Space")
    }

    @Test func progressAndSidebarVectors() {
        #expect(A11yText.progressValueText(current: 3, total: 6) == "Question 3 of 6")
        #expect(A11yText.progressCountText(current: 3, total: 6) == "3 of 6")
        #expect(A11yText.progressValueText(current: 9, total: 6) == "Question 6 of 6")
        #expect(A11yText.progressValueText(current: 0, total: 0) == "Question 1 of 1")
        #expect(A11yText.sidebarCheckinLabel(text: "6 to go", name: "Evening check-in") == "6 to go, Start Evening check-in")
        #expect(A11yText.sidebarCheckinLabel(text: "One is waiting", startLabel: "Answer now", name: "Morning check-in")
            == "One is waiting, Answer now Morning check-in")
    }

    @Test func stepAndQueueVectors() {
        #expect(A11yText.stepReading(number: 1, done: true, title: "What kind") == "Step 1, done: What kind")
        #expect(A11yText.stepReading(number: 2, done: false, title: "Details") == "Step 2: Details")
        #expect(A11yText.stepPrefix(number: 1, done: true) == "Step 1, done: ")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: "An amount") == "What kind: An amount. Change it")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: nil) == "What kind. Change it")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: "An amount", changeLabel: "Go back") == "What kind: An amount. Go back")

        #expect(A11yText.queueDoneLabel(name: "Water", reading: "8 of 8") == "Water, 8 of 8. Change it")
        #expect(A11yText.queueDoneLabel(name: "Water", reading: nil) == "Water, Done. Change it")
        #expect(A11yText.queueDoneLabel(name: "Water", reading: "8 of 8", selectLabel: "Answer again") == "Water, 8 of 8. Answer again")
        // A row that cannot be reopened; with no reading the web says "Done" twice.
        #expect(A11yText.queueDoneText(name: "Water", reading: "8 of 8") == "Water 8 of 8, done")
        #expect(A11yText.queueDoneText(name: "Water", reading: nil) == "Water, done")
    }

    @Test func ordinalVectors() {
        let rows: [(Int, String)] = [
            (1, "1st"), (2, "2nd"), (3, "3rd"), (4, "4th"), (11, "11th"), (12, "12th"), (13, "13th"), (21, "21st"), (22, "22nd"),
            (23, "23rd"), (101, "101st"), (111, "111th"), (112, "112th"),
        ]
        for (n, want) in rows { #expect(A11yText.ordinal(n) == want) }
    }

    @Test func monthGridVectors() {
        #expect(A11yText.monthGridText(monthName: "October", done: [7, 2, 4], today: 18)
            == "October: entries on the 2nd, 4th, 7th. Today is the 18th")
        #expect(A11yText.monthGridText(monthName: nil, done: [], today: 0) == "no entries yet")
        #expect(A11yText.monthGridText(monthName: "October", done: [], today: nil) == "October: no entries yet")
        // Said once each, in order, whatever the caller hands over.
        #expect(A11yText.monthGridText(monthName: nil, done: Set([18, 5]), today: nil) == "entries on the 5th, 18th")
        #expect(A11yText.monthGridText(monthName: nil, done: [18, 18, 5], today: 18) == "entries on the 5th, 18th. Today is the 18th")
    }

    @Test func chartTextVectors() {
        // MiniBars: nothing for no value and for 0; not yet for today, pending.
        #expect(A11yText.barsText(values: [8, nil, 0], longLabels: ["Monday", "Tuesday", "Sunday"], pending: true)
            == "Monday 8, Tuesday nothing, Sunday not yet")
        #expect(A11yText.barsText(values: [8, nil, 0], longLabels: ["Monday", "Tuesday", "Sunday"]) == "Monday 8, Tuesday nothing, Sunday nothing")
        #expect(A11yText.barsText(values: [8, 2.5]) == "Day 1 8, Day 2 2.5")
        // Long names first, then the letters, then "Day n", name by name.
        #expect(A11yText.barsText(values: [1, 2, 3], labels: ["M", "T"], longLabels: ["Monday"]) == "Monday 1, T 2, Day 3 3")
        #expect(A11yText.barsText(values: [3960], format: { "\(Int($0 / 60))m" }) == "Day 1 66m")
        // MiniLine: a 0 is a value.
        #expect(A11yText.lineText(values: [0, nil], labels: ["M", "T"], pending: true) == "M 0, T not yet")
        #expect(A11yText.lineText(values: [3, nil, 4], today: 1, pending: true) == "Day 1 3, Day 2 not yet, Day 3 4")

        #expect(A11yText.dayBoxesText(days: [.done, .done, .done, .done, .done, .missed, .pending]) == "5 of 7 days done, today not yet")
        #expect(A11yText.dayBoxesText(days: [.done, .done, .done, .done, .done, .missed, .future]) == "5 of 6 days done")
        #expect(A11yText.dayBoxesText(days: [.done, .todo, .todo]) == "1 of 3 steps done")
        #expect(A11yText.dayBoxesText(days: [.done, .missed], noun: "sessions") == "1 of 2 sessions done")

        #expect(A11yText.ringText(value: 5, max: 8) == "5 of 8 today")
        #expect(A11yText.ringText(value: 5, max: 8, unit: "glasses") == "5 of 8 glasses today")
        #expect(A11yText.ringText(value: 2.5, max: 4) == "2.5 of 4 today")
        #expect(A11yText.ringCentre(value: 5, max: 8) == (value: "5", of: "/8"))

        #expect(A11yText.trendText(values: [72, nil, 71.4], format: { jsToFixed($0, 1) }) == "From 72.0 to 71.4")
        #expect(A11yText.trendText(values: [nil, 72, nil]) == "From 72 to 72")
        #expect(A11yText.trendText(values: [nil, nil]) == "No entries yet")

        #expect(A11yText.hbarText(segments: [("Fiction", 145), ("Non-fiction", 75), ("Articles", 30)]) == "Fiction 58%, Non-fiction 30%, Articles 12%")
        #expect(A11yText.hbarText(segments: [("Fiction", 1), ("Articles", 2)], total: 0) == "Fiction 0%, Articles 0%")
    }

    @Test func ledgerVectors() {
        let words = LedgerWords.default
        #expect([words.nothing, words.done, words.note, words.pending, words.partial, words.future, words.offProfile]
            == ["Nothing", "Done", "A note", "Still to come tonight", ", so far", "Not yet", ", off your profile"])
        #expect(A11yText.ledgerCellText(.value("8")) == "8")
        #expect(A11yText.ledgerCellText(.done()) == "Done")
        #expect(A11yText.ledgerCellText(.note()) == "A note")
        #expect(A11yText.ledgerCellText(.nothing()) == "Nothing")
        #expect(A11yText.ledgerCellText(.pending()) == "Still to come tonight")
        // A figure and its words are one run: no space before the comma.
        #expect(A11yText.ledgerCellText(.partial("5")) == "5, so far")
        #expect(A11yText.ledgerCellText(.future()) == "Not yet")
        // A cell's own words take the default's place.
        #expect(A11yText.ledgerCellText(.done(sr: "Ran")) == "Ran")
        #expect(A11yText.ledgerRowName("Mood", offProfile: true) == "Mood, off your profile")
        #expect(A11yText.ledgerRowName("Water", offProfile: false) == "Water")

        let cells: [LedgerCellContent] = [.value("8"), .value("7"), .nothing(), .done(), .partial("5")]
        let days = ["Monday", "Tuesday", "Wednesday", "Thursday", "Today"]
        #expect(A11yText.ledgerRowText(cells: cells, days: days, summary: "4 days at 8")
            == "Monday 8, Tuesday 7, Wednesday Nothing, Thursday Done, Today 5, so far. This week: 4 days at 8")
        // A day the row has no cell for reads as nothing; no summary, no sentence for it.
        #expect(A11yText.ledgerRowText(cells: [.value("8")], days: ["Monday", "Tuesday"], summary: nil) == "Monday 8, Tuesday Nothing")
        #expect(A11yText.ledgerRowText(cells: [], days: [], summary: "4 days at 8", summaryLabel: "Last week") == "Last week: 4 days at 8")
        var short = LedgerWords()
        short.future = "Later"
        #expect(A11yText.ledgerRowText(cells: [.future()], days: ["Sunday"], summary: "", words: short) == "Sunday Later")
    }

    @Test func smallNames() {
        #expect(A11yText.backLinkName("Friends") == "Back to Friends")
        #expect(A11yText.backLinkName("Friends", plain: true) == "Friends")
        #expect(A11yText.removeChipName(text: "5 km") == "Remove 5 km")
        #expect(A11yText.removeChipName(text: nil) == "Remove")
        #expect(A11yText.removeChipName(text: "5 km", removeLabel: "Take 5 km off") == "Take 5 km off")
        #expect(A11yText.fieldLabel("How precise", note: "fixed once you log") == "How precise · fixed once you log")
        #expect(A11yText.fieldLabel("Name", note: nil) == "Name")
        #expect(A11yText.emptyAnnouncement(title: "No trackers yet", message: "Make one, or pick from the ideas")
            == "No trackers yet. Make one, or pick from the ideas")
        #expect(A11yText.emptyAnnouncement(title: "No trackers yet", message: nil) == "No trackers yet")
        #expect(A11yText.errorToastText("Could not save") == "Error: Could not save")
        #expect(A11yText.ratingAnswerName(value: 4, word: "Good") == "4, Good")
        #expect(A11yText.standingsRowText(rank: 3, name: "You", value: "47.6", unit: "km") == "Rank 3, You, 47.6 km")
        #expect(A11yText.standingsRowText(rank: 1, name: "Mira Okafor", value: "52") == "Rank 1, Mira Okafor, 52")
        #expect(A11yText.amountValueText("5.9", unit: "km") == "5.9 km")
        #expect(A11yText.amountValueText("6", unit: nil) == "6")
        #expect(A11yText.nudgeName(stepText: "0.1", unit: "km", more: false) == "0.1 km less")
        #expect(A11yText.nudgeName(stepText: "1", unit: nil, more: true) == "1 more")
        #expect(A11yText.logLabel("5.9", unit: "km") == "Log 5.9 km")
        #expect(A11yText.logLabel("5.9", unit: nil) == "Log 5.9")
        #expect(A11yText.countUnitLine(unit: "glasses", target: "of 8") == "glasses of 8")
        #expect(A11yText.countUnitLine(unit: nil, target: "of 8") == "of 8")
        #expect(A11yText.countUnitLine(unit: nil, target: nil) == "")
    }

    // MARK: Against the web's primitives

    private struct Fixture: Decodable {
        var initials: [Initials]
        var elapsed: [Elapsed]
        var counts: [Count]
        var badges: [Badge]
        var sidebar: [Sidebar]
        var likes: [Counted]
        var replies: [Counted]
        var figures: [Figure]
        var replyFields: [ReplyField]
        var sections: [Section]
        var levels: [Level]
        var heroes: [Hero]
        var steps: [Step]
        var queue: [Queue]
        var ordinals: [Ordinal]
        var ledgerCells: [LedgerCellRow]
        var ledgerWords: [String: String]
        var ledgerNames: [LedgerNameRow]
        var ledgerMissing: [String]
        var strings: Strings

        struct Initials: Decodable { var name: String; var r: String }
        /// `s` is the seconds as the 16 hex digits of the double's bits.
        struct Elapsed: Decodable { var s: String?; var clock: String; var spoken: String }
        struct Count: Decodable { var length: Int; var max: Int?; var always: Bool; var shows: Bool; var text: String? }
        struct Badge: Decodable { var n: Int; var text: String; var words: String; var name: String; var labelled: String }
        struct Sidebar: Decodable { var name: String; var text: String; var startLabel: String?; var label: String }
        struct Counted: Decodable { var count: Int?; var label: String }
        struct Figure: Decodable { var count: Int?; var like: String?; var reply: String? }
        struct ReplyField: Decodable { var replyTo: String?; var fieldLabel: String?; var name: String }
        struct Section: Decodable { var label: String; var title: String?; var name: String }
        struct Level: Decodable {
            var level: Int
            var title: String?
            var xpToNext: Int?
            var nextLevel: Int?
            var note: String?
            var summary: String
            var linkName: String
            var drawn: String?
        }
        struct Hero: Decodable {
            var state: String?
            var remaining: Int
            var done: Int
            var total: Int
            var nextTime: String?
            var headline: String
            var start: String
        }
        struct Step: Decodable {
            var n: Int
            var title: String
            var value: String?
            var state: String?
            var back: Bool
            var changeLabel: String?
            var reading: String
            var name: String?
        }
        struct Queue: Decodable { var name: String; var reading: String?; var onSelect: Bool; var selectLabel: String?; var said: String }
        struct Ordinal: Decodable { var n: Int; var s: String }
        struct LedgerCellRow: Decodable {
            var cell: Spec?
            var said: String
            var reworded: String
            struct Spec: Decodable { var kind: String?; var text: String?; var sr: String? }
        }
        struct LedgerNameRow: Decodable { var name: String; var offProfile: Bool; var reworded: Bool?; var said: String }
        struct Strings: Decodable {
            var colour: String
            var swatchNames: [String]
            var quickPicks: String
            var oneLess: String
            var oneMore: String
            var log: String
            var day: String
            var dayChips: [String]
            var whichDay: String
            var labelNote: String
            var search: String
            var clearSearch: String
            var removeChip: [String]
            var backLink: [String]
            var loading: String
            var dismiss: String
            var errorToast: String
            var messages: String
            var close: String
            var closePanel: String
            var tileOffProfile: String
            var thisWeek: String
            var more: String
            var notePrefix: String
            var logged: String
            var reply: String
            var repliesArePublic: String
            var you: String
            var standingsRank: String
            var standingsValue: String
            var checkinProgress: String
            var queueLabel: String
            var orPress: String
            var catchUp: [String]
            var offYourProfile: String
            var cardFoot: [String]
            var rating: [String]
            var `repeat`: [String]
            var yesNo: [String]
            var start: String
            var stop: String
            var category: String
            var clockName: String
            var undo: [String]
            var queue: [String]
            var places: [String]
            var main: String
            var sidebarMain: String
            var newTracker: String
            var newTrackerKey: String
            var sidebarStart: String
            var steps: String
            var stepBack: String
        }
    }

    private static func load() throws -> Fixture {
        try JSCoreFixture.load("js-design-text")
    }

    /// The names whose initials differ from the web's on purpose (10 §9.6):
    /// a character is a whole grapheme here, where the web takes one code
    /// point and so drops a skin tone, splits a flag or a joined emoji, and
    /// leaves an accent written as its own code point behind (or picks it
    /// up as the second "letter").
    private static let graphemeInitials: [String: String] = [
        "👍🏽 Bob": "👍🏽B",
        "Bob 👍🏽": "B👍🏽",
        "👩‍👩‍👧 family": "👩‍👩‍👧F",
        "🇬🇧 uk": "🇬🇧U",
        "e\u{301}lan vital": "E\u{301}V",
        "x e\u{301}": "XE\u{301}",
        "a\u{308}b": "A\u{308}B",
        "i\u{307}stanbul": "I\u{307}S",
    ]

    @Test func initialsMatchTheWeb() throws {
        var rows = Mismatches()
        var apart: Set<String> = []
        for row in try Self.load().initials {
            let got = A11yText.initials(of: row.name)
            if let grapheme = Self.graphemeInitials.first(where: { $0.key.utf8.elementsEqual(row.name.utf8) })?.value {
                rows.checkText(got, grapheme, "the grapheme form of \"\(row.name)\"")
                // The difference is real: the web answered something else.
                #expect(!grapheme.utf8.elementsEqual(row.r.utf8), "\"\(row.name)\" no longer differs from the web's \(row.r)")
                apart.insert(row.name)
            } else {
                rows.checkText(got, row.r, "initialsOf(\"\(row.name)\")")
            }
        }
        #expect(apart.count == Self.graphemeInitials.count, "a name of the grapheme list is not in the fixture")
        rows.report("A11yText.initials")
    }

    @Test func theClockMatchesTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().elapsed {
            let seconds = try row.s.map(JSCoreFixture.double)
            let what = "\(seconds.map { "\($0)" } ?? "no") seconds"
            rows.checkText(A11yText.formatElapsed(seconds: seconds), row.clock, "formatElapsed of \(what)")
            rows.checkText(A11yText.spokenDuration(seconds: seconds), row.spoken, "spoken \(what)")
            // Whole seconds read the same through the Int form.
            if let s = seconds, s == s.rounded(), abs(s) < 1e15 {
                rows.checkText(A11yText.formatElapsed(seconds: Int(s)), row.clock, "formatElapsed of \(Int(s))")
                rows.checkText(A11yText.spokenDuration(seconds: Int(s)), row.spoken, "spoken \(Int(s))")
            }
        }
        rows.report("formatElapsed and spokenDuration")
    }

    @Test func theCharacterCountMatchesTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().counts {
            let what = "length \(row.length), max \(row.max.map { "\($0)" } ?? "none"), always \(row.always)"
            let shows = A11yText.countShows(length: row.length, max: row.max, always: row.always)
            rows.check(shows, row.shows, "countShows: \(what)")
            // CharCount draws its words only when it shows.
            let text = shows ? row.max.map { A11yText.charCountText(length: row.length, max: $0) } : nil
            rows.checkText(text, row.text, "CharCount: \(what)")
        }
        rows.report("countShows and charCountText")
    }

    @Test func badgesAndNavNamesMatchTheWeb() throws {
        let fixture = try Self.load()
        var rows = Mismatches()
        for row in fixture.badges {
            rows.checkText(A11yText.badgeText(row.n), row.text, "badgeText(\(row.n))")
            rows.checkText(A11yText.badgeWords(row.n), row.words, "badgeWords(\(row.n))")
            rows.checkText(A11yText.navItemName("You", badge: row.n), row.name, "a place with a badge of \(row.n)")
            let label = row.n == 1 ? "1 new notification" : "\(row.n) new notifications"
            rows.checkText(A11yText.navItemName("You", badge: row.n, badgeLabel: label), row.labelled, "a place with a labelled badge of \(row.n)")
        }
        for row in fixture.sidebar {
            rows.checkText(A11yText.sidebarCheckinLabel(text: row.text, startLabel: row.startLabel, name: row.name), row.label,
                           "the sidebar's check-in \(row.name)")
        }
        rows.report("badges and nav names")
    }

    @Test func feedCardNamesMatchTheWeb() throws {
        let fixture = try Self.load()
        var rows = Mismatches()
        for row in fixture.likes { rows.checkText(A11yText.likeLabel(count: row.count), row.label, "like, count \(row.count ?? -1)") }
        for row in fixture.replies { rows.checkText(A11yText.repliesLabel(count: row.count), row.label, "replies, count \(row.count ?? -1)") }
        for row in fixture.figures {
            rows.checkText(A11yText.feedFigureText(count: row.count, one: "like", many: "likes"), row.like, "a like figure of \(row.count ?? -1)")
            rows.checkText(A11yText.feedFigureText(count: row.count, one: "reply", many: "replies"), row.reply, "a reply figure of \(row.count ?? -1)")
        }
        for row in fixture.replyFields {
            rows.checkText(A11yText.replyFieldName(replyTo: row.replyTo, fieldLabel: row.fieldLabel), row.name,
                           "the reply field to \(row.replyTo ?? "nobody"), label \(row.fieldLabel ?? "none")")
        }
        rows.report("FeedCard's names")
    }

    @Test func sectionActionsMatchTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().sections {
            rows.checkText(A11yText.sectionActionName(label: row.label, title: row.title), row.name, "\"\(row.label)\" under \"\(row.title ?? "nothing")\"")
        }
        rows.report("sectionActionName")
    }

    @Test func levelCardMatchesTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().levels {
            let what = "level \(row.level), \(row.title ?? "no title"), \(row.xpToNext.map { "\($0)" } ?? "no") XP"
            let summary = A11yText.levelSummary(level: row.level, title: row.title, xpToNext: row.xpToNext, nextLevel: row.nextLevel, locale: Self.enUS)
            rows.checkText(summary, row.summary, "summary: \(what)")
            rows.checkText(A11yText.levelLinkName(summary: summary, note: row.note), row.linkName, "link name: \(what)")
            rows.checkText(A11yText.levelXPText(level: row.level, xpToNext: row.xpToNext, nextLevel: row.nextLevel, locale: Self.enUS), row.drawn,
                           "drawn: \(what)")
        }
        rows.report("levelSummary and levelLinkName")
    }

    @Test func checkinHeroMatchesTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().heroes {
            // CheckinHero's own default state is "due".
            let state = row.state ?? "due"
            let what = "\(state), \(row.remaining) remaining, \(row.done) of \(row.total), next \(row.nextTime ?? "none")"
            let headline = A11yText.heroHeadline(state: state, remaining: row.remaining, done: row.done, total: row.total, nextTime: row.nextTime)
            rows.checkText(headline, row.headline, "headline: \(what)")
            rows.checkText(A11yText.heroStartLabel(state: state), row.start, "Start: \(state)")
        }
        rows.report("heroHeadline and heroStartLabel")
    }

    @Test func stepsAndQueueMatchTheWeb() throws {
        let fixture = try Self.load()
        var rows = Mismatches()
        for row in fixture.steps {
            rows.checkText(A11yText.stepReading(number: row.n, done: row.state == "done", title: row.title), row.reading, "step \(row.n) \(row.title)")
            let name = row.back
                ? A11yText.stepAccessibilityName(title: row.title, value: row.value, changeLabel: row.changeLabel ?? DesignStrings.changeIt)
                : nil
            rows.checkText(name, row.name, "the way back to step \(row.n) \(row.title)")
        }
        for row in fixture.queue {
            if row.onSelect {
                rows.checkText(A11yText.queueDoneLabel(name: row.name, reading: row.reading, selectLabel: row.selectLabel), row.said,
                               "a done row to reopen, \(row.name)")
            } else if let reading = row.reading {
                rows.checkText(A11yText.queueDoneText(name: row.name, reading: reading), row.said, "a done row, \(row.name)")
            } else {
                // The one composed difference (10 §9.11): the web's row with
                // no reading says "Done" and then ", done".
                #expect(row.said == "\(row.name) \(DesignStrings.done), done")
                #expect(A11yText.queueDoneText(name: row.name, reading: nil) == "\(row.name), done")
            }
        }
        rows.report("StepList's and CheckinQueue's names")
    }

    @Test func ordinalsMatchTheWeb() throws {
        var rows = Mismatches()
        for row in try Self.load().ordinals { rows.checkText(A11yText.ordinal(row.n), row.s, "the ordinal of \(row.n)") }
        rows.report("A11yText.ordinal")
    }

    @Test func theLedgersHiddenWordsMatchTheWeb() throws {
        let fixture = try Self.load()
        var rows = Mismatches()
        let w = fixture.ledgerWords
        let reworded = LedgerWords(
            nothing: try #require(w["nothing"]), done: try #require(w["done"]), note: try #require(w["note"]),
            pending: try #require(w["pending"]), partial: try #require(w["partial"]), future: try #require(w["future"]),
            offProfile: try #require(w["offProfile"]))
        for row in fixture.ledgerCells {
            // A row with no cell for a day draws nothing there.
            let cell = row.cell.map { LedgerCellContent(kind: $0.kind, text: $0.text, sr: $0.sr) } ?? .nothing()
            let what = "a \(row.cell?.kind ?? "plain") cell \(row.cell?.text ?? ""), sr \(row.cell?.sr ?? "none")"
            rows.checkText(A11yText.ledgerCellText(cell), row.said, what)
            rows.checkText(A11yText.ledgerCellText(cell, words: reworded), row.reworded, "\(what), reworded")
        }
        for row in fixture.ledgerNames {
            let words = row.reworded == true ? reworded : .default
            rows.checkText(A11yText.ledgerRowName(row.name, offProfile: row.offProfile, words: words), row.said, "the row name \(row.name)")
        }
        for said in fixture.ledgerMissing { rows.checkText(A11yText.ledgerCellText(.nothing()), said, "a day the row has no cell for") }
        #expect(!fixture.ledgerMissing.isEmpty)
        rows.report("the ledger's words")
    }

    /// 10 §10: every default word, against what the primitive that says it
    /// renders with no word passed in.
    @Test func theFixedWordsAreTheWebs() throws {
        let s = try Self.load().strings
        var rows = Mismatches()
        func same(_ got: String, _ want: String, _ what: String) { rows.checkText(got, want, what) }
        func same(_ got: [String], _ want: [String], _ what: String) { rows.check(got, want, what) }

        same(DesignStrings.colour, s.colour, "Swatches' name")
        same(TrackerLabel.allCases.map(\.displayName), s.swatchNames, "the swatches' names")
        same(DesignStrings.quickPicks, s.quickPicks, "the picks' name")
        same(DesignStrings.oneLess, s.oneLess, "CountInput's minus nudge")
        same(DesignStrings.oneMore, s.oneMore, "CountInput's plus nudge")
        same(DesignStrings.log, s.log, "NoteInput's Log")
        same(DesignStrings.day, s.day, "DayPicker's legend")
        same([DesignStrings.today, DesignStrings.yesterday, DesignStrings.pickADay], s.dayChips, "DayPicker's chips")
        same(DesignStrings.whichDay, s.whichDay, "DayPicker's date field")
        same(A11yText.fieldLabel("How precise", note: "fixed once you log"), s.labelNote, "a label and its note")
        same(DesignStrings.search, s.search, "SearchField's name")
        same(DesignStrings.clearSearch, s.clearSearch, "SearchField's clear button")
        same([A11yText.removeChipName(text: "5 km"), A11yText.removeChipName(text: nil), A11yText.removeChipName(text: "5 km", removeLabel: "Take 5 km off")],
             s.removeChip, "a chip's remove button")
        same([A11yText.backLinkName("Friends"), A11yText.backLinkName("Friends", plain: true)], s.backLink, "BackLink's name")
        same(DesignStrings.loading, s.loading, "Loading")
        same(DesignStrings.dismiss, s.dismiss, "Toast's close button")
        same(A11yText.errorToastText("Could not save"), s.errorToast, "an error toast")
        same(DesignStrings.messages, s.messages, "the toast region's name")
        same(DesignStrings.close, s.close, "Sheet's close button")
        same(DesignStrings.closePanel, s.closePanel, "Inspector's close button")
        same(DesignStrings.offYourProfileSuffix, s.tileOffProfile, "Tile's hidden words")
        same(DesignStrings.thisWeek, s.thisWeek, "Ledger's summary head")
        same(DesignStrings.more, s.more, "FeedCard's more button")
        same("\(DesignStrings.notePrefix) Run ", s.notePrefix, "a note's prefix")
        same(DesignStrings.logged, s.logged, "FeedCard's items list")
        same(DesignStrings.reply, s.reply, "FeedReplies' send button")
        same(DesignStrings.repliesArePublic, s.repliesArePublic, "the line under the reply field")
        same(DesignStrings.you, s.you, "your avatar's word")
        same("\(DesignStrings.rank)3", s.standingsRank, "a standings rank")
        same("47.6 km", s.standingsValue, "a standings value and its unit")
        same(DesignStrings.checkinProgress, s.checkinProgress, "Progress's name")
        same(DesignStrings.inTheOrderItWillAsk, s.queueLabel, "the hero's queue")
        same(A11yText.heroKeyHint("Space"), s.orPress, "the hero's key hint")
        same([DesignStrings.oneLeftFromLastNight, DesignStrings.answerItNow, DesignStrings.letItGo], s.catchUp, "CheckinCatchUp's words")
        same(DesignStrings.offYourProfile, s.offYourProfile, "the card's pill")
        same([DesignStrings.back, DesignStrings.addANote, DesignStrings.later], s.cardFoot, "the card's foot")
        same(DesignStrings.ratingWords.enumerated().map { A11yText.ratingAnswerName(value: $0 + 1, word: $1) }, s.rating, "RatingInput's answers")
        same([DesignStrings.logTheSameAgain, DesignStrings.changeItFirst], s.repeat, "RepeatForm's buttons")
        same([DesignStrings.yes, DesignStrings.noNotToday], s.yesNo, "YesNoInput's answers")
        same(DesignStrings.start, s.start, "ClockFace's Start")
        same(DesignStrings.stop, s.stop, "ClockFace's Stop")
        same(DesignStrings.category, s.category, "the clock's picks")
        same(A11yText.clockName(seconds: 0), s.clockName, "the clock's name")
        same([DesignStrings.undo, DesignStrings.addANote], s.undo, "UndoStrip's buttons")
        same(["Water \(DesignStrings.done), done", "Mood \(DesignStrings.now)"], s.queue, "CheckinQueue's rows")
        same(DesignStrings.places, s.places, "the four places")
        same(DesignStrings.main, s.main, "TabBar's name")
        same(DesignStrings.main, s.sidebarMain, "the sidebar nav's name")
        same(DesignStrings.newTracker, s.newTracker, "the sidebar's New tracker")
        same(DesignStrings.newTrackerKey, s.newTrackerKey, "New tracker's key hint")
        same(A11yText.sidebarCheckinLabel(text: "t", name: "E"), s.sidebarStart, "the sidebar's check-in")
        same(DesignStrings.steps, s.steps, "StepList's name")
        same(A11yText.stepAccessibilityName(title: "What kind", value: nil), s.stepBack, "a done step's way back")
        rows.report("DesignStrings")
    }

    /// The words screens pass that 10 §10 still lists for a primitive.
    @Test func theWordsScreensPass() {
        #expect([DesignStrings.leave, DesignStrings.cancel, DesignStrings.esc] == ["Leave", "Cancel", "Esc"])
        #expect(DesignStrings.backTo == "Back to ")
        #expect(DesignStrings.errorPrefix == "Error: ")
        #expect(DesignStrings.labelNoteSeparator == " · ")
        #expect(DesignStrings.time == "Time")
    }
}
