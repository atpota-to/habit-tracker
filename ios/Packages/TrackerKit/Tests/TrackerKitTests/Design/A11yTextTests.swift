// The words the primitives compose (docs/ios/port/10-design-system.md §9,
// §10, §13): §13's vectors, which Node printed from the web's functions and
// components at the commits it names, §9's quoted examples, and §10's
// strings checked against `src/ui/`'s own source.

import Foundation
import Testing
@testable import TrackerKit

struct A11yTextTests {
    static let enUS = Locale(identifier: "en-US")

    // MARK: People and time

    @Test(arguments: [
        ("Mira Okafor", "MO"), ("alexrivera.bsky.social", "AL"), ("@sam", "SA"), ("Jean-Luc Picard Jr", "JJ"),
        ("é", "É"), ("   ", ""), ("", ""), ("@", ""), ("@@sam", "@S"), (" @sam", "@S"), ("  mira\n okafor  ", "MO"),
        ("ß", "SS"),
        // The web drops the skin tone ("👍B"): intended (10 §9.5).
        ("👍🏽 Bob", "👍🏽B"),
    ])
    func initials(_ name: String, _ expected: String) {
        #expect(A11yText.initials(of: name) == expected)
    }

    @Test func initialsOfNobody() {
        #expect(A11yText.initials(of: nil) == "")
    }

    @Test(arguments: [
        (0, "0:00", "0 seconds"), (42, "0:42", "42 seconds"), (725, "12:05", "12 minutes 5 seconds"),
        (3972, "1:06:12", "1 hour 6 minutes 12 seconds"), (3600, "1:00:00", "1 hour"),
        (59.9, "0:59", "59 seconds"), (-5, "0:00", "0 seconds"),
        (86399, "23:59:59", "23 hours 59 minutes 59 seconds"), (61, "1:01", "1 minute 1 second"),
        (nil, "0:00", "0 seconds"), (Double.nan, "0:00", "0 seconds"), (3661, "1:01:01", "1 hour 1 minute 1 second"),
        (360000, "100:00:00", "100 hours"),
    ] as [(Double?, String, String)])
    func clock(_ seconds: Double?, _ drawn: String, _ spoken: String) {
        #expect(A11yText.formatElapsed(seconds: seconds) == drawn)
        #expect(A11yText.spokenDuration(seconds: seconds) == spoken)
    }

    @Test func timer() {
        #expect(A11yText.timerText(label: "Reading", seconds: 3960) == "Reading, 1 hour 6 minutes")
        #expect(A11yText.timerText(seconds: 0) == "Time, 0 seconds")
    }

    // MARK: Fields

    @Test(arguments: [(39, 40, true), (32, 40, true), (31, 40, false), (4, 5, true), (3, 5, false), (50, 40, true)])
    func countShows(_ length: Int, _ limit: Int, _ shows: Bool) {
        #expect(A11yText.countShows(length: length, max: limit) == shows)
        #expect(A11yText.countShows(length: length, max: limit, always: true))
    }

    @Test func countNeedsACap() {
        #expect(!A11yText.countShows(length: 10, max: nil, always: true))
        #expect(!A11yText.countShows(length: 10, max: 0, always: true))
    }

    @Test func charCount() {
        #expect(A11yText.charCountText(length: 39, max: 40) == "1 character left")
        #expect(A11yText.charCountText(length: 0, max: 40) == "40 characters left")
        #expect(A11yText.charCountText(length: 40, max: 40) == "0 characters left")
        #expect(A11yText.charCountText(length: 55, max: 40) == "0 characters left")
        // UTF-16 units, as maxLength counts.
        #expect(A11yText.charCountText(length: "👍🏽".utf16.count, max: 5) == "1 character left")
    }

    @Test func inputLabels() {
        #expect(A11yText.logLabel(value: "5.9", unit: "km") == "Log 5.9 km")
        #expect(A11yText.logLabel(value: "6", unit: "glasses") == "Log 6 glasses")
        #expect(A11yText.logLabel(value: "6", unit: nil) == "Log 6")
        #expect(A11yText.logLabel(value: "6", unit: "") == "Log 6")
        #expect(A11yText.amountText(value: "5.9", unit: "km") == "5.9 km")
        #expect(A11yText.lessLabel(step: "0.1", unit: "km") == "0.1 km less")
        #expect(A11yText.moreLabel(step: "0.1", unit: "km") == "0.1 km more")
        #expect(A11yText.lessLabel(step: "1", unit: nil) == "1 less")
        #expect(A11yText.removeLabel("5 km") == "Remove 5 km")
        #expect(A11yText.removeLabel(nil) == "Remove")
        #expect(A11yText.ratingAnswerLabel(value: 4, word: DesignStrings.ratingWords[3]) == "4, Good")
    }

    @Test(arguments: [
        (0, "No stars"), (nil, "No stars"), (Double.nan, "No stars"), (1, "½ star"), (2, "1 star"), (3, "1½ stars"),
        (4, "2 stars"), (5, "2½ stars"), (6, "3 stars"), (7, "3½ stars"), (8, "4 stars"), (9, "4½ stars"),
        (10, "5 stars"), (11, "No stars"), (-1, "No stars"), (2.4, "1 star"), (2.5, "1½ stars"), (3.5, "2 stars"),
        (0.5, "½ star"), (0.49, "No stars"), (10.4, "5 stars"), (10.5, "No stars"),
    ] as [(Double?, String)])
    func starText(_ v: Double?, _ expected: String) {
        #expect(A11yText.starText(v) == expected)
    }

    @Test func starTextOfAnInt() {
        #expect(A11yText.starText(7) == "3½ stars")
        #expect(A11yText.starText(Int?.none) == "No stars")
        #expect(A11yText.starText(Int?(1)) == "\u{BD} star")
    }

    // MARK: Structure and the shell

    @Test(arguments: [
        ("See all", "Groups and challenges", "See all, Groups and challenges"), ("All settings", "Settings", "All settings"),
        ("See all", "", "See all"), ("See all", nil, "See all"), ("Edit", "Settings", "Edit, Settings"),
        ("SEE SETTINGS", "settings", "SEE SETTINGS"), ("Settings", "All settings", "Settings, All settings"),
    ] as [(String, String?, String)])
    func sectionAction(_ label: String, _ title: String?, _ expected: String) {
        #expect(A11yText.sectionActionName(label: label, title: title) == expected)
    }

    @Test func structure() {
        #expect(A11yText.backLabel(to: "Friends") == "Back to Friends")
        #expect(A11yText.whatIsLabel() == "What is \(AppInfo.name)?")
        #expect(A11yText.whatIsLabel(appName: "Tally") == "What is Tally?")
        #expect(A11yText.emptyAnnouncement(title: "No trackers yet", message: "Make one, or pick from the ideas")
            == "No trackers yet. Make one, or pick from the ideas")
        #expect(A11yText.emptyAnnouncement(title: "No trackers yet", message: nil) == "No trackers yet")
        #expect(A11yText.emptyAnnouncement(title: nil, message: "") == "")
    }

    @Test func badges() {
        #expect([1, 3, 99, 100, 1234].map(A11yText.badgeText) == ["1", "3", "99", "99+", "99+"])
        #expect([-1, 0, 1, 3, 100].map(A11yText.badgeWords) == ["", "", "1 new", "3 new", "100 new"])
    }

    @Test func sidebarAndSteps() {
        #expect(A11yText.sidebarCheckinLabel(text: "6 to go", name: "Evening check-in") == "6 to go, Start Evening check-in")
        #expect(A11yText.sidebarCheckinLabel(text: "One is waiting", startLabel: "Answer now", name: "Midday")
            == "One is waiting, Answer now Midday")
        #expect(A11yText.stepPrefix(number: 1, done: true) + "What kind" == "Step 1, done: What kind")
        #expect(A11yText.stepPrefix(number: 2, done: false) + "Details" == "Step 2: Details")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: "An amount") == "What kind: An amount. Change it")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: nil) == "What kind. Change it")
        #expect(A11yText.stepAccessibilityName(title: "What kind", value: "", changeLabel: "Go back") == "What kind. Go back")
    }

    // MARK: Friends and levels

    @Test func feedFigures() {
        func likes(_ n: Int?) -> String? { A11yText.feedFigureText(count: n, one: "like", many: "likes") }
        func replies(_ n: Int?) -> String? { A11yText.feedFigureText(count: n, one: "reply", many: "replies") }
        #expect(likes(nil) == nil)
        #expect([0, 1, 4].map(likes) == ["0 likes", "1 like", "4 likes"])
        #expect([0, 1, 4].map(replies) == ["0 replies", "1 reply", "4 replies"])
        #expect([nil, 0, 1, 3].map(A11yText.likeLabel) == ["Like", "Like, 0 likes", "Like, 1 like", "Like, 3 likes"])
        #expect([nil, 0, 1].map(A11yText.repliesLabel) == ["Replies", "Replies, 0", "Replies, 1"])
        #expect(A11yText.replyLabel(to: "Mira") == "Reply to Mira")
        #expect(A11yText.replyLabel(to: nil) == "Reply")
        #expect(A11yText.standingText(rank: 3, name: DesignStrings.you, value: "47.6", unit: "km") == "Rank 3, You, 47.6 km")
        #expect(A11yText.standingText(rank: 1, name: "Mira", value: "52 km") == "Rank 1, Mira, 52 km")
        #expect(A11yText.standingText(rank: 4, name: "Mira", value: "", unit: "km") == "Rank 4, Mira")
    }

    @Test(arguments: [
        (9, "Committed", 340, 10, "en-US", "Level 9, Committed. 340 XP to 10."),
        (9, "Committed", 340, nil, "en-US", "Level 9, Committed. 340 XP to 10."),
        (3, "Sprout", 1140, nil, "en-US", "Level 3, Sprout. 1,140 XP to 4."),
        (3, "Sprout", 1140, nil, "de-DE", "Level 3, Sprout. 1.140 XP to 4."),
        (9, "", nil, nil, "en-US", "Level 9."), (9, nil, nil, nil, "en-US", "Level 9."),
        (12, "Dedicated", 0, 13, "en-US", "Level 12, Dedicated. 0 XP to 13."),
    ] as [(Int, String?, Int?, Int?, String, String)])
    func levelSummary(_ level: Int, _ title: String?, _ xp: Int?, _ next: Int?, _ locale: String, _ expected: String) {
        #expect(A11yText.levelSummary(level: level, title: title, xpToNext: xp, nextLevel: next,
                                      locale: Locale(identifier: locale)) == expected)
    }

    @Test func levelDrawnAndNamed() {
        #expect(A11yText.levelProgressText(level: 9, xpToNext: 340, nextLevel: 10, locale: Self.enUS) == "340 XP to 10")
        #expect(A11yText.levelProgressText(level: 3, xpToNext: 1140, locale: Self.enUS) == "1,140 XP to 4")
        #expect(A11yText.levelText(9) == "Level 9")
        let summary = "Level 9, Committed. 340 XP to 10."
        #expect(A11yText.levelLinkName(summary: summary, note: "23 days checked in")
            == "Level 9, Committed. 340 XP to 10. 23 days checked in.")
        #expect(A11yText.levelLinkName(summary: summary, note: nil) == summary)
        #expect(A11yText.levelLinkName(summary: summary, note: "") == summary)
    }

    // MARK: The check-in

    @Test func heroHeadlines() {
        #expect(A11yText.heroHeadline(state: .due, remaining: 6) == "6 to go")
        #expect(A11yText.heroHeadline(state: .upcoming, nextTime: "20:30") == "Next at 20:30")
        #expect(A11yText.heroHeadline(state: .upcoming) == "Nothing due")
        #expect(A11yText.heroHeadline(state: .upcoming, nextTime: "") == "Nothing due")
        #expect([0, 1, 3].map { A11yText.heroHeadline(state: .waiting, remaining: $0) }
            == ["One is waiting", "One is waiting", "3 are waiting"])
        #expect(A11yText.heroHeadline(state: .partial, done: 2, total: 3) == "2 of 3 today")
        #expect([0, 1, 2].map { A11yText.heroHeadline(state: .catchup, remaining: $0) }
            == ["One left from last night", "One left from last night", "2 left from last night"])
    }

    @Test func heroStart() {
        #expect(A11yText.HeroState.allCases.map(A11yText.heroStartLabel)
            == ["Start", "Start now", "Answer now", "Start", "Answer it now"])
    }

    @Test func progressAndQueue() {
        #expect(A11yText.progressValueText(current: 3, total: 6) == "Question 3 of 6")
        #expect(A11yText.progressValueText(current: 2, total: 4, noun: "Step") == "Step 2 of 4")
        #expect(A11yText.progressValueText(current: 0, total: 0) == "Question 1 of 1")
        #expect(A11yText.progressValueText(current: 9, total: 6) == "Question 6 of 6")
        #expect(A11yText.progressCountText(current: 3, total: 6) == "3 of 6")
        #expect(A11yText.queueDoneLabel(name: "Water", reading: "8 of 8") == "Water, 8 of 8. Change it")
        #expect(A11yText.queueDoneLabel(name: "Water", reading: nil) == "Water, Done. Change it")
        #expect(A11yText.queueDoneLabel(name: "Water", reading: "8 of 8", selectLabel: "Edit") == "Water, 8 of 8. Edit")
        #expect(A11yText.queueDoneText(name: "Water", reading: "8 of 8") == "Water 8 of 8, done")
        #expect(A11yText.queueDoneText(name: "Water", reading: nil) == "Water, done")
        #expect(A11yText.aboutLabel("Mood") == "About Mood")
    }

    // MARK: Charts

    private static let week = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"]
    private static let letters = ["M", "T", "W", "T", "F", "S", "S"]

    @Test func bars() {
        #expect(A11yText.barsText(values: [8, nil, 0, 2.5, 7, 6, nil], labels: Self.letters, longLabels: Self.week, pending: true)
            == "Monday 8, Tuesday nothing, Wednesday nothing, Thursday 2.5, Friday 7, Saturday 6, Sunday not yet")
        #expect(A11yText.barsText(values: [8, nil], labels: Self.letters) == "M 8, T nothing")
        #expect(A11yText.barsText(values: [8, nil], pending: true) == "Day 1 8, Day 2 not yet")
        // A short list of names falls back day by day.
        #expect(A11yText.barsText(values: [1, 2, 3], labels: ["M", "T"], longLabels: ["Monday"]) == "Monday 1, T 2, Day 3 3")
        #expect(A11yText.barsText(values: [nil, 4], today: 0, pending: true) == "Day 1 not yet, Day 2 4")
        #expect(A11yText.barsText(values: [5.9], format: { jsToFixed($0, 2) + " km" }) == "Day 1 5.90 km")
        #expect(A11yText.barsText(values: []) == "")
    }

    /// A line's 0 is a value; only no value is nothing.
    @Test func line() {
        #expect(A11yText.barsText(values: [3, 0, nil, nil], longLabels: Self.week, pending: true, zeroIsValue: true)
            == "Monday 3, Tuesday 0, Wednesday nothing, Thursday not yet")
    }

    @Test func boxes() {
        #expect(A11yText.dayBoxesText(days: [.done, .done, .done, .done, .done, .pending, .future])
            == "5 of 6 days done, today not yet")
        #expect(A11yText.dayBoxesText(days: [.done, .missed]) == "1 of 2 days done")
        #expect(A11yText.dayBoxesText(days: [.done, .todo, .todo]) == "1 of 3 steps done")
        #expect(A11yText.dayBoxesText(days: [.done, .todo], noun: "parts") == "1 of 2 parts done")
        #expect(A11yText.dayBoxesText(days: []) == "0 of 0 days done")
    }

    @Test func ringTrendAndShares() {
        #expect(A11yText.ringText(value: 5, max: 8, locale: Units.enUS) == "5 of 8 today")
        #expect(A11yText.ringText(value: 5, max: 8, unit: "glasses", locale: Units.enUS) == "5 of 8 glasses today")
        #expect(A11yText.ringText(value: 2.5, max: 8, unit: "", locale: Units.enUS) == "2.5 of 8 today")
        #expect(A11yText.trendText(values: [nil, 72, 71.9, 71.4, nil], format: { jsToFixed($0, 1) }) == "From 72.0 to 71.4")
        #expect(A11yText.trendText(values: [72]) == "From 72 to 72")
        #expect(A11yText.trendText(values: [nil]) == "No entries yet")
        #expect(A11yText.hbarText(segments: [
            HBarSegment(title: "Fiction", value: 145), HBarSegment(title: "Non-fiction", value: 75), HBarSegment(title: "Articles", value: 30),
        ]) == "Fiction 58%, Non-fiction 30%, Articles 12%")
        #expect(A11yText.hbarText(segments: [HBarSegment(title: "Fiction", value: 1)], total: 4) == "Fiction 25%")
        #expect(A11yText.routeName(nil) == "Route")
        #expect(A11yText.routeName("") == "Route")
        #expect(A11yText.routeName("Route of the run today") == "Route of the run today")
    }

    @Test func ordinals() {
        #expect([1, 2, 3, 4, 11, 12, 13, 21, 22, 23, 101, 111, 112].map(A11yText.ordinal)
            == ["1st", "2nd", "3rd", "4th", "11th", "12th", "13th", "21st", "22nd", "23rd", "101st", "111th", "112th"])
    }

    @Test func month() {
        #expect(A11yText.monthGridText(monthName: "October", done: [7, 2, 4], today: 18)
            == "October: entries on the 2nd, 4th, 7th. Today is the 18th")
        #expect(A11yText.monthGridText(monthName: nil, done: [], today: 0) == "no entries yet")
        #expect(A11yText.monthGridText(monthName: "October", done: [], today: nil) == "October: no entries yet")
        #expect(A11yText.monthGridText(monthName: "", done: [2, 2], today: nil) == "entries on the 2nd")
    }

    // MARK: The ledger

    private static let days = week.dropLast().map { A11yText.LedgerDay(short: String($0.prefix(3)), long: $0) }
        + [A11yText.LedgerDay(short: "Today", long: "Today", isToday: true)]

    @Test func ledgerRow() {
        #expect(A11yText.ledgerRowText(
            cells: [.value("8"), .value("7"), .done(), .note(), .nothing(), .future(), .partial("5")],
            days: Self.days, summary: "4 days at 8")
            == "Monday 8, Tuesday 7, Wednesday Done, Thursday A note, Friday Nothing, Saturday Not yet, Today 5, so far. This week: 4 days at 8")
        // A day with no cell is nothing; no summary says nothing.
        #expect(A11yText.ledgerRowText(cells: [.pending()], days: Array(Self.days.prefix(2)), summary: nil)
            == "Monday Still to come tonight, Tuesday Nothing")
        #expect(A11yText.ledgerRowText(cells: [], days: [], summary: "2 of 3", summaryLabel: "Last week") == "Last week: 2 of 3")
    }

    @Test func ledgerWords() {
        let own = LedgerWords(pending: "Still to come today")
        #expect(A11yText.ledgerCellText(.pending(), words: own) == "Still to come today")
        #expect(A11yText.ledgerCellText(.nothing(), words: own) == "Nothing")
        // A cell's own words: in place of the defaults, after a figure.
        #expect(A11yText.ledgerCellText(.done(sr: "Meditated")) == "Meditated")
        #expect(A11yText.ledgerCellText(.value("8", sr: ", the target")) == "8, the target")
        #expect(A11yText.ledgerCellText(.partial("5", sr: ", and counting")) == "5, and counting")
        #expect(A11yText.offProfileName("Mood", offProfile: true) == "Mood, off your profile")
        #expect(A11yText.offProfileName("Mood", offProfile: false) == "Mood")
    }

    // MARK: Tracker rows

    /// The gallery's `21-Tiles#MetricRows`.
    @Test func metricLines() {
        let run = TrackerRowDetails(lines: [
            .init(id: "month", label: "This month", text: "47.6 km"),
            .init(id: "longest", label: "Longest day", text: "12.1 km", target: "at least 10 km"),
        ])
        #expect(run.lines.map(A11yText.detailLineText) == ["This month 47.6 km", "Longest day 12.1 km · at least 10 km"])
        #expect(A11yText.trackerRowSpokenName(name: "Run", subtitle: "14.1 of 20 km this week", details: run)
            == "Run, 14.1 of 20 km this week, This month 47.6 km, Longest day 12.1 km, at least 10 km")

        let ride = TrackerRowDetails(lines: [
            .init(id: "week", label: "This week\u{2019}s distance", text: "41.3 km", target: "at least 60 km"),
            .init(id: "longest", label: "Longest ride", text: "52.4 km", target: ""),
            .init(id: "speed", label: "Speed", text: "24.6 km/h", target: "at least 25 km/h"),
        ], more: "and 2 more")
        #expect(ride.lines.map(A11yText.detailLineText)
            == ["This week\u{2019}s distance 41.3 km · at least 60 km", "Longest ride 52.4 km", "Speed 24.6 km/h · at least 25 km/h"])
        #expect(A11yText.trackerRowSpokenName(name: "Ride", subtitle: "2 sessions this week", details: ride)
            == "Ride, 2 sessions this week, This week\u{2019}s distance 41.3 km, at least 60 km, Longest ride 52.4 km, Speed 24.6 km/h, at least 25 km/h, and 2 more")
    }

    @Test func rowsWithNoLines() {
        #expect(A11yText.trackerRowSpokenName(name: "Weight", subtitle: "71.4 kg today", details: nil) == "Weight, 71.4 kg today")
        #expect(A11yText.trackerRowSpokenName(name: "Run", subtitle: nil, details: TrackerRowDetails(lines: [])) == "Run")
        #expect(A11yText.trackerRowSpokenName(name: "Run", subtitle: "", details: TrackerRowDetails(lines: [], more: "and 2 more")) == "Run")
    }

    // MARK: Strings

    /// The strings each file of `src/ui/` holds.
    private static let webStrings: [(file: String, strings: [String])] = {
        typealias D = DesignStrings
        let words = LedgerWords.default
        var out: [(file: String, strings: [String])] = []
        func add(_ file: String, _ strings: [String]) { out.append((file, strings)) }
        add("Swatches", [D.swatches, D.anyColour])
        add("AmountInput", [D.quickPicks])
        add("CountInput", [D.quickPicks, D.oneLess, D.oneMore])
        add("DayPicker", [D.dayLegend, D.today, D.yesterday, D.pickADay, D.whichDay])
        add("StarRating", [D.stars, "No stars"])
        add("SearchField", [D.search, D.clearSearch])
        add("Chip", [D.remove])
        add("Skeleton", [D.loading])
        add("Toast", [D.dismiss, D.errorPrefix, D.toastRegion])
        add("Sheet", [D.close])
        add("Inspector", [D.closePanel])
        add("Tile", [D.offProfileSuffix])
        add("Ledger", [D.thisWeek, words.nothing, words.done, words.note, words.pending, words.partial, words.future, words.offProfile])
        add("FeedCard", [D.feedOn, D.feedItems, D.like, D.replies, D.reply, D.repliesArePublic, D.more])
        add("Standings", [D.you, D.rank])
        add("Progress", [D.checkinProgress])
        add("CheckinHero", [D.heroQueue, D.orPress, D.catchUpTitle, D.answerItNow, D.letItGo])
        add("CheckinCard", [D.offYourProfile, D.back, D.addANote, D.later])
        add("RatingInput", D.ratingWords)
        add("RepeatForm", [D.logTheSameAgain, D.changeItFirst])
        add("YesNoInput", [D.yes, D.noNotToday])
        add("NoteInput", [D.log])
        add("ClockFace", [D.start, D.stop, D.category, D.timer])
        add("UndoStrip", [D.undo, D.addANote])
        add("CheckinQueue", [D.now, D.done, D.changeIt])
        add("StepList", [D.steps, D.changeIt])
        add("charts/RouteLine", [D.route])
        add("charts/TrendLine", ["No entries yet"])
        add("shell/navIcons", [D.home, D.trackers, D.friends, D.you])
        add("shell/TabBar", [D.places])
        add("shell/Sidebar", [D.newTracker, D.places, D.start])
        return out
    }()

    /// Each default is the web's own literal, in the file that holds it.
    @Test(.enabled(if: LexiconSet.insideRepo(), "outside a repo checkout: no src/ to read"))
    func stringsAreTheWebs() throws {
        #expect(Self.webStrings.count == 31)
        for (file, strings) in Self.webStrings {
            let source = try #require(UnitsParityTests.read("src/ui/\(file).jsx"))
            for text in strings { #expect(source.contains(text), "\(file): \(text)") }
        }
    }
}
