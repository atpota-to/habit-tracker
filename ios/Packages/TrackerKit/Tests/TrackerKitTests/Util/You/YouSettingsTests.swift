// You and settings: `src/utils/youSettings.js`
// (docs/ios/port/05-utils-trackers.md §5.14; 13 §20.1, §20.2 A and §20.3 F;
// `scripts/check-you.mjs`), on the preview account at the artboards' moment.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct YouSettingsTests {
    static let cal = PreviewAccount.cal
    static let locale = PreviewAccount.locale
    static let now = PreviewAccount.now
    static let model = CheckinModel(cal: cal)

    static func prefs(_ raw: JSONObject) -> PreferencesValue { PreferencesValue(raw: raw) }

    static func leveling(_ input: LevelingInput, now: Date = now) -> LevelingSummary {
        Leveling(cal: cal).derive(input, now: now)
    }

    // MARK: Row values

    /// D16's rows read the account as the artboard prints them.
    @Test func theRows() throws {
        let alex = try PreviewAccount()
        let prefs = alex.state.preferences.map { PreferencesValue(raw: $0.value) }
        #expect(YouSettings.visibilityWord(prefs?.effectiveDefaultVisibility ?? .public) == "Off your profile")
        #expect(YouSettings.engagementWord(YouSettings.engagementOf(prefs)) == "People you follow")
        #expect(YouSettings.blockedWord(alex.state.blocks?.count ?? 0) == "2")
        let checkins = try CheckinsValue(raw: #require(alex.state.checkins?.value))
        #expect(YouSettings.checkinsWord(checkins.checkins?.count ?? 0) == "3")
        #expect(YouSettings.onOffWord(YouSettings.showStreakOf(prefs)) == "Off")
        let pause = YouSettings.pauseOf(checkins, now: Self.now, cal: Self.cal)
        #expect(YouSettings.pauseWord(pause, now: Self.now, cal: Self.cal, locale: Self.locale) == "Off")
        #expect(UnitSystem.allCases.contains(YouSettings.unitsOf(prefs, locale: Self.locale)))
    }

    @Test func defaultsAndEdges() {
        #expect(YouSettings.visibilityWord(.public) == "Public")
        #expect(YouSettings.engagementOf(nil) == .everyone && YouSettings.engagementOf(Self.prefs([:])) == .everyone)
        #expect(YouSettings.engagementOf(Self.prefs(["defaultEngagement": "nope"])) == .everyone)
        #expect(YouSettings.engagementWord(.nobody) == "No one")
        #expect(!YouSettings.showStreakOf(Self.prefs(["showStreak": "yes"])) && !YouSettings.showStreakOf(nil))
        #expect(YouSettings.showStreakOf(Self.prefs(["showStreak": true])))
        #expect(YouSettings.onOffWord(true) == "On")
        #expect(YouSettings.checkinsWord(0) == "None" && YouSettings.checkinsWord(4, known: false) == "")
        #expect(YouSettings.checkinsWord(-1) == "None")
        #expect(YouSettings.blockedWord(0) == "None")
        #expect(YouSettings.notificationsWord(0) == "" && YouSettings.notificationsWord(3) == "3 new")
        #expect(YouSettings.notificationsWord(-2) == "")
        #expect(YouSettings.themeWord(.dark) == "Dark")
        #expect(YouSettings.themeWord(Theme.choice("nonsense")) == "System")
    }

    @Test func theChoices() {
        let visibility = YouSettings.visibilityChoices()
        #expect(visibility.map(\.value) == [.public, .unlisted])
        #expect(visibility.map(\.title) == ["Public", "Off your profile"])
        #expect(visibility.map(\.badge) == ["Default", nil])
        #expect(visibility[1].description
            == "Kept out of the feed and off your profile. Still public data, like an unlisted link.")
        #expect(YouSettings.engagementChoices() == [
            SettingChoice(.everyone, "Everyone", "Anyone can like and reply."),
            SettingChoice(.followers, "Followers", "Only people who follow you."),
            SettingChoice(.following, "People you follow", "Only people you follow."),
            SettingChoice(.mutuals, "Mutuals", "Only people you follow who follow you back."),
            SettingChoice(.nobody, "No one", "No new likes or replies."),
        ])
        #expect(YouSettings.streakChoices().map(\.description) == [
            "Your check-in streak shows on your profile in this app.", "This app keeps it off your profile.",
        ])
        #expect(YouSettings.themeChoices().map(\.title) == ["System", "Light", "Dark"])
        #expect(YouSettings.themeChoices().map(\.title) == ThemePreference.allCases.map(YouSettings.themeWord))
        #expect(YouSettings.themeChoices()[0].description == "Follows this device’s light or dark setting.")
        #expect(YouSettings.shortcutChoices().map(\.value) == [true, false])
        #expect(YouSettings.shortcutChoices()[0].description == "Space starts a check-in on Home, N makes a tracker, "
            + "/ searches, and a check-in answers to 1 to 5, N and L.")
        #expect(YouSettings.autoShareChoices().map(\.title) == ["On", "Paused"])
    }

    /// The tracker-level choices, which New tracker and settings share (05 §2.3).
    @Test func theVisibilityWords() {
        #expect(TrackerForm.visibility.keys.sorted() == ["public", "space", "unlisted"])
        #expect(TrackerForm.visibility["public"]
            == TrackerVisibilityWords(title: "Public", description:
                "On your profile and in the feed. Like a Bluesky post, anyone can read it."))
        #expect(TrackerForm.visibility["unlisted"]?.title == "Off your profile")
        #expect(TrackerForm.visibility["space"]
            == TrackerVisibilityWords(title: "A private space", description:
                "Only you, or a group you pick. It can't be moved out later."))
    }

    /// No em dash, no exclamation mark, and never "private" or "encrypted"
    /// outside a space.
    @Test func copy() {
        func both<V>(_ choices: [SettingChoice<V>]) -> [String] { choices.flatMap { [$0.title, $0.description] } }
        let looks = Leveling.badges.map { YouSettings.badgeLook($0.id) }
        var texts = both(YouSettings.visibilityChoices()) + both(YouSettings.engagementChoices())
            + both(YouSettings.themeChoices()) + both(YouSettings.shortcutChoices())
            + both(YouSettings.autoShareChoices()) + both(YouSettings.streakChoices()) + both(YouSettings.unitsChoices())
        texts += YouSettings.pauseChoices(now: Self.now, cal: Self.cal, locale: Self.locale)
            .flatMap { [$0.title, $0.description] }
        texts += looks.flatMap { [$0.name, $0.how] }
        texts += [
            YouSettings.streakHonesty, YouSettings.streakHonestyFull, YouSettings.engagementScope,
            YouSettings.engagementSheetWords, YouSettings.signOutWarning(1), YouSettings.signOutWarning(3),
            YouSettings.signOutMessage(2, true, hasHealth: true), YouSettings.signOutClockWords, YouSettings.yourDataWords,
            YouSettings.updateCheckWords(true), YouSettings.updateCheckWords(false), YouSettings.updateCheckWords(nil),
            YouSettings.xpDifferenceWords(4000, 4160, locale: Self.locale),
            YouSettings.agentAccessWords, YouSettings.agentTrackersWords(7), YouSettings.agentSpaceWords(1),
            YouSettings.agentSpaceWords(2), YouSettings.unitsWord(.metric), YouSettings.unitsWord(.imperial),
        ]
        texts += Engagement.allCases.flatMap { [YouSettings.engagementAppliedWords($0, 1), YouSettings.engagementAppliedWords($0, 10)] }
        for text in texts {
            #expect(!text.isEmpty && !text.contains("—") && !text.contains("!"), "\(text)")
            #expect(text.range(of: #"\bprivate\b|\bencrypt"#, options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
        }
    }

    // MARK: Units

    @Test func units() {
        #expect(YouSettings.unitsOf(Self.prefs(["units": "imperial"]), locale: Self.locale) == .imperial)
        #expect(YouSettings.unitsOf(Self.prefs(["units": "metric"]), locale: Locale(identifier: "en_US")) == .metric)
        for prefs in [nil, Self.prefs([:]), Self.prefs(["units": "furlongs"])] {
            #expect(YouSettings.unitsOf(prefs, locale: Locale(identifier: "en_US")) == .imperial)
            #expect(YouSettings.unitsOf(prefs, locale: Locale(identifier: "de_DE")) == .metric)
        }
        #expect(YouSettings.unitsWord(.metric) == "Metric" && YouSettings.unitsWord(.imperial) == "Imperial")
        #expect(YouSettings.unitsChoices() == [
            SettingChoice(.metric, "Metric", "km, kg, °C"), SettingChoice(.imperial, "Imperial", "mi, lb, °F"),
        ])
        #expect(YouSettings.unitsChoices().map(\.value) == UnitSystem.allCases)
        for choice in YouSettings.unitsChoices() {
            let units = [MeasureDimension.distance, .mass, .temperature].map { $0.unit(choice.value).rawValue }
            #expect(choice.description.components(separatedBy: ", ") == units)
        }
    }

    // MARK: Pause

    @Test func pauseChoices() {
        let choices = YouSettings.pauseChoices(now: Self.now, cal: Self.cal, locale: Self.locale)
        #expect(choices.map(\.value) == [.tomorrow, .week, .fortnight, .pick])
        #expect(choices.map(\.title) == ["Tomorrow", "A week from now", "Two weeks from now", "A day you pick"])
        #expect(choices.map(\.day) == ["2026-10-19", "2026-10-25", "2026-11-01", ""])
        #expect(choices.map(\.description) == [
            "Back on Monday 19 October", "Back on Sunday 25 October", "Back on Sunday 1 November",
            "Check-ins come back that day.",
        ])
    }

    @Test func pauseEnds() {
        func end(_ choice: PauseChoice.Length?, _ day: String? = "") -> PauseEnd {
            YouSettings.pauseEnd(choice, pickedDay: day, now: Self.now, cal: Self.cal, locale: Self.locale)
        }
        #expect(end(.week) == .until(Self.cal.make(2026, 9, 25), words: "Sunday 25 October"))
        #expect(end(.tomorrow) == .until(Self.cal.make(2026, 9, 19), words: "Monday 19 October"))
        #expect(end(.pick) == .problem("Pick a day.") && end(.pick, nil) == .problem("Pick a day."))
        #expect(end(.pick, "2026-10-18") == .problem("Pick a day after today."))
        #expect(end(.pick, "2027-12-01") == .problem("Pick a day within a year."))
        #expect(end(.pick, "2026-02-30") == .problem("Pick a day."))
        #expect(end(nil) == .problem("Choose how long."))
        #expect(end(.pick, "2026-10-30") == .until(Self.cal.make(2026, 9, 30), words: "Friday 30 October"))
        #expect(end(.pick, "2027-10-19") == .until(Self.cal.make(2027, 9, 19), words: "Tuesday 19 October 2027")
            || end(.pick, "2027-10-19") == .until(Self.cal.make(2027, 9, 19), words: "Tuesday, 19 October 2027"))
        #expect(end(.pick, "2027-10-20") == .problem("Pick a day within a year."))
    }

    @Test func thePauseRow() {
        func word(_ until: String, now: Date = Self.now) -> String {
            let pause = YouSettings.pauseOf(CheckinsValue(raw: ["pausedUntil": .string(until)]), now: now, cal: Self.cal)
            return YouSettings.pauseWord(pause, now: now, cal: Self.cal, locale: Self.locale)
        }
        func midnight(_ y: Int, _ m0: Int, _ d: Int) -> String { ISOTime.string(Self.cal.make(y, m0, d)) }
        #expect(word(midnight(2026, 9, 19)) == "Until tomorrow")
        #expect(word(midnight(2026, 9, 26)) == "Until Mon 26 Oct")
        #expect(word(midnight(2026, 9, 1)) == "Off")
        #expect(word("garbage") == "Off")
        #expect(["Until Mon, 4 Jan 2027", "Until Mon 4 Jan 2027"].contains(word(midnight(2027, 0, 4))))
        // Tomorrow at nine is a day, not "tomorrow": check-ins come back that morning.
        #expect(["Until Mon 19 Oct", "Until Mon, 19 Oct"].contains(word("2026-10-19T08:00:00.000Z")))
        // Until this very moment is over.
        #expect(word(ISOTime.string(Self.now)) == "Off")
        #expect(YouSettings.pauseOf(nil, now: Self.now, cal: Self.cal) == PauseState())
        #expect(YouSettings.pauseWord(nil, now: Self.now, cal: Self.cal, locale: Self.locale) == "Off")
    }

    @Test func dayKeys() {
        #expect(YouSettings.dayAfterKey(Self.now, cal: Self.cal) == "2026-10-19")
        #expect(YouSettings.dayAfterKey(Self.now, 14, cal: Self.cal) == "2026-11-01")
        #expect(YouSettings.startOfDayKey("2026-10-25", cal: Self.cal) == Self.cal.make(2026, 9, 25))
        for bad in [nil, "", "2026-10-5", "2026-13-01", "2026-02-30", "2026-10-25\n", "٢٠٢٦-10-25", "2026/10/25"] {
            #expect(YouSettings.startOfDayKey(bad, cal: Self.cal) == nil, "\(bad ?? "nil")")
        }
        #expect(YouSettings.longDay(nil, now: Self.now, cal: Self.cal, locale: Self.locale) == "")
        #expect(YouSettings.shortDay(nil, now: Self.now, cal: Self.cal, locale: Self.locale) == "")
    }

    // MARK: The level card

    @Test func levelCard() throws {
        let level = try Self.leveling(PreviewAccount().levelingInput)
        #expect(level.xp == 2870)
        let card = YouSettings.levelCardProps(level, locale: Self.locale)
        #expect(card.level == 8 && card.title == "Committed" && card.xpToNext == 280 && card.nextLevel == 9)
        #expect(card.progress == 0.5130434782608696)
        #expect(card.label == "Level 8, Committed. 280 XP to 9.")
        #expect(YouSettings.levelNote(level, locale: Self.locale) == "2,870 XP in all · Dedicated at level 10")
    }

    @Test func levelCardFromXp() {
        func card(_ xp: Int) -> LevelCardModel { YouSettings.levelCardProps(Leveling.fromXp(xp), locale: Self.locale) }
        #expect(card(0) == LevelCardModel(level: 1, title: "Sprout", xpToNext: 100, nextLevel: 2, progress: 0,
                                          label: "Level 1, Sprout. 100 XP to 2."))
        #expect(card(12345).level == 21 && card(12345).xpToNext == Leveling.fromXp(12345).progress.toNext)
        #expect(card(12345).label == "Level 21, Unstoppable. 555 XP to 22.")
        #expect(card(21000).xpToNext == 1125 && card(21000).label == "Level 30, Legendary. 1,125 XP to 31.")
        #expect(YouSettings.levelCardProps(nil, locale: Self.locale) == LevelCardModel(
            level: 1, title: "", xpToNext: nil, nextLevel: 2, progress: 0, label: "Level 1."))
        #expect(YouSettings.levelCardProps(level: 3, title: nil, into: 50, span: 300, locale: Self.locale).label
            == "Level 3. 250 XP to 4.")
        // 13 §20.1.
        let nine = YouSettings.levelCardProps(level: 9, title: "Committed", into: 360, span: 700, locale: Self.locale)
        #expect(nine.xpToNext == 340 && nine.nextLevel == 10 && nine.progress == 0.5142857142857142)
        #expect(nine.label == "Level 9, Committed. 340 XP to 10.")
    }

    @Test func titlesAndNotes() throws {
        let nine = try #require(YouSettings.nextTitle(9)), one = try #require(YouSettings.nextTitle(1))
        #expect(nine == ("Dedicated", 10) && one == ("Habitual", 3))
        #expect(YouSettings.nextTitle(30) == nil)
        #expect(YouSettings.levelNote(Leveling.fromXp(999_999), locale: Self.locale) == "999,999 XP in all")
        #expect(YouSettings.levelNote(nil, locale: Self.locale) == "0 XP in all · Habitual at level 3")
    }

    @Test func yourStreak() throws {
        let alex = try PreviewAccount()
        let checkins = try CheckinsValue(raw: #require(alex.state.checkins?.value))
        let records = (alex.state.checkinRecords ?? []).map(OccurrenceRecord.init)
        func streak(_ config: CheckinsValue?, _ records: [OccurrenceRecord]) -> YourStreak? {
            YouSettings.yourStreak(config, records: records, now: Self.now, model: Self.model)
        }
        // Morning has run 24 days by Sunday evening; Evening 23, tonight to come.
        #expect(streak(checkins, records) == YourStreak(length: 24, unit: .day))
        #expect(streak(CheckinsValue(raw: ["checkins": []]), []) == nil)
        #expect(streak(nil, []) == nil)
        #expect(streak(checkins, []) == nil)
    }

    @Test func streakNotes() {
        #expect(YouSettings.streakNote(YourStreak(length: 23, unit: .day)) == "23 days checked in")
        #expect(YouSettings.streakNote(YourStreak(length: 1, unit: .day)) == "1 day checked in")
        #expect(YouSettings.streakNote(YourStreak(length: 6, unit: .week)) == "6 weeks checked in")
        #expect(YouSettings.streakNote(nil) == "" && YouSettings.streakNote(YourStreak(length: 0, unit: .day)) == "")
        #expect(YouSettings.streakHonesty.count <= 32)
        #expect(YouSettings.streakHonesty.contains("public") && YouSettings.streakHonestyFull.contains("public"))
    }

    /// Streak badges are for the longest streak there has been, so time takes
    /// none back; XP never depends on the clock.
    @Test func monthsLater() throws {
        let input = try PreviewAccount().levelingInput
        let then = Self.leveling(input), later = Self.leveling(input, now: Self.cal.make(2027, 2, 1, 12))
        #expect(then.stats?.bestStreak == 42 && later.stats?.bestStreak == 42 && later.xp == then.xp)
        #expect(then.earnedIds.contains("onFire") && later.earnedIds == then.earnedIds)
    }

    // MARK: Badges

    @Test func everyBadgeHasALook() {
        for badge in Leveling.badges {
            let look = YouSettings.badgeLook(badge.id)
            #expect(look.id == badge.id && !look.icon.isEmpty && look.color != .grey && look.how.hasSuffix("."))
            #expect(look.name.prefix(1) == look.name.prefix(1).uppercased())
            #expect(look.name.dropFirst() == look.name.dropFirst().lowercased())
        }
        #expect(YouSettings.badgeLook("onFire")
            == BadgeLook(id: "onFire", icon: "run", color: .brick, name: "On fire", how: "Keep a streak for 7 days."))
        #expect(YouSettings.badgeLook("nope")
            == BadgeLook(id: "nope", icon: "star", color: .grey, name: "A badge", how: ""))
    }

    @Test func theGallery() throws {
        let level = try Self.leveling(PreviewAccount().levelingInput), earned = level.earnedIds
        let gallery = YouSettings.badgeGallery(earned, equipped: "onFire", stats: level.stats, locale: Self.locale)
        #expect(gallery.earned.map(\.id) == ["firstSteps", "onFire", "unstoppable", "centurion", "collector", "finisher", "days10",
                                             "dedicated", "journal10", "hours10", "competitor"])
        // Node.
        #expect(gallery.wear.map(\.id) == ["firstSteps", "onFire", "unstoppable", "centurion", "collector", "finisher", "dedicated",
                                           "journal10", "hours10", "competitor"])
        #expect(gallery.locked.map { "\($0.id) \($0.along?.words ?? "-")" } == [
            "connected 3 of 5", "days100 58 of 100", "streak100 42 of 100", "journal50 15 of 50", "hours100 28 of 100", "project1 -",
            "comeback -", "goal1 -", "workouts10 -", "books1 -", "films1 -", "analyst -", "recruiter -",
        ])
        #expect(gallery.total == Leveling.badges.count)
        #expect(gallery.wearing?.id == "onFire" && gallery.lost == nil)
        let gone = YouSettings.badgeGallery(earned, equipped: "ambassador", locale: Self.locale)
        #expect(gone.wearing == nil && gone.lost?.id == "ambassador")
        for none in [YouSettings.badgeGallery([], equipped: "", locale: Self.locale), YouSettings.badgeGallery([], equipped: nil, locale: Self.locale)] {
            #expect(none.wearing == nil && none.lost == nil && none.earned.isEmpty)
        }
        #expect(YouSettings.stackOrder(gallery.earned, wearing: gallery.wearing).prefix(3)
            == ["onFire", "firstSteps", "unstoppable"])
        #expect(YouSettings.stackOrder(gallery.earned, wearing: nil).prefix(2) == ["firstSteps", "onFire"])
        #expect(YouSettings.stackOrder(gallery.earned, wearing: YouSettings.badgeLook("ambassador")).first == "firstSteps")
        #expect(YouSettings.badgesWord(7) == "7 badges" && YouSettings.badgesWord(1) == "1 badge")
        #expect(YouSettings.badgesWord(0) == "No badges yet")
    }

    /// Of a family, the furthest earned to wear and the next to earn, the
    /// nearest first (check-you).
    @Test func aFamilyOfBadges() {
        func of(_ stats: LevelStats, _ equipped: String = "") -> BadgeGallery {
            YouSettings.badgeGallery(Leveling.badges.filter { $0.test(stats) }.map(\.id), equipped: equipped, stats: stats, locale: Self.locale)
        }
        let g = of(LevelStats(entries: 40, activeDays: 34, bestStreak: 31, streakNow: 5, trackers: 4, comebackDays: 6, journalDays: 49))
        #expect(g.wear.map(\.id) == ["firstSteps", "unstoppable", "dedicated", "journal10"])
        #expect(of(LevelStats(entries: 40, bestStreak: 31), "onFire").wear.map(\.id) == ["firstSteps", "onFire", "unstoppable"], "the one worn stays there")
        #expect(g.locked.prefix(5).map { "\($0.id) \($0.along?.words ?? "")" }
            == ["journal50 49 of 50", "collector 4 of 5", "centurion 40 of 100", "days100 34 of 100", "streak100 5 of 100"])
        #expect(g.locked.first { $0.id == "comeback" }?.along == nil && g.locked.first { $0.id == "goal1" }?.along == nil)
        #expect(YouSettings.badgeGallery(Leveling.badges.map(\.id), equipped: nil, locale: Self.locale).locked.isEmpty)
        let names = Leveling.badges.map { YouSettings.badgeLook($0.id).name }
        #expect(Set(names).count == names.count)
    }

    @Test func whatACheckinEarned() {
        #expect(YouSettings.earnedWords(36, Leveling.fromXp(1885), locale: Self.locale) == EarnedWords(value: "36 XP", rule: "140 to level 7"))
        #expect(YouSettings.earnedWords(0, Leveling.fromXp(1885), locale: Self.locale) == nil)
    }

    // MARK: XP

    @Test func theBreakdown() throws {
        let level = try Self.leveling(PreviewAccount().levelingInput)
        let rows = YouSettings.xpRows(level.sources, locale: Self.locale)
        #expect(YouSettings.xpRowsTotal(rows) == level.xp)
        #expect(rows.first
            == XPRow(key: "day", title: "Logging", detail: "58 days, up to 40 XP each", xp: 2186, xpText: "2,186 XP"))
        #expect(rows.first { $0.key == "week" }?.detail == "8 weeks with 4 days logged × 30 XP")
        #expect(rows.first { $0.key == "tracker" }?.detail == "The first 5 of 10 trackers × 20 XP")
        #expect(rows.first { $0.key == "follow" }?.detail == "3 people followed × 6 XP")
        #expect(zip(rows, rows.dropFirst()).allSatisfy { $0.xp >= $1.xp })
        let like = YouSettings.xpRows([XPSource(key: "like", label: "Likes given", count: 1, xp: 2, each: 2)], locale: Self.locale)
        #expect(like.first?.detail == "1 like given × 2 XP")
        let app = YouSettings.xpRows([XPSource(key: "auto", label: "", count: 1, xp: 10)], locale: Self.locale)
        #expect(app == [XPRow(key: "auto", title: "From other apps", detail: "1 day logged for you, at half XP", xp: 10, xpText: "10 XP")])
        let steps = YouSettings.xpRows([XPSource(key: "milestone", label: "", count: 3, xp: 90, each: 30, of: 7)], locale: Self.locale)
        #expect(steps.first?.detail == "3 of 7 steps finished × 30 XP")
        let reached = [XPSource(key: "goal", label: "", count: 1, xp: 100, each: 100), XPSource(key: "checkpoint", label: "", count: 2, xp: 50, each: 25, of: 5)]
        #expect(YouSettings.xpRows(reached, locale: Self.locale).map { "\($0.title) / \($0.detail)" }
            == ["Goals reached / 1 goal × 100 XP", "Checkpoints reached / 2 of 5 checkpoints × 25 XP"])
        #expect(!YouSettings.reachedCut([reached[0], XPSource(key: "like", label: "", count: 1, xp: 2, of: 3)]) && YouSettings.reachedCut(reached))
        #expect(YouSettings.xpReachedNote
            == "Goals, checkpoints and finished projects earn for one a month on each tracker, and 3 a month in all.")
        #expect(YouSettings.xpDayNote == "The first tracker you log in a day earns 20 XP, and the next three 10, 6 and 4.")
        #expect(YouSettings.xpRows([], locale: Self.locale).isEmpty)
        #expect(YouSettings.xpRows([XPSource(key: "like", label: "Likes", count: 0, xp: 0)], locale: Self.locale).isEmpty)
        // A source this build doesn't know reads by its own label and weight.
        let other = YouSettings.xpRows([XPSource(key: "new", label: "", count: 2, xp: 10, each: 5),
                                        XPSource(key: "newer", label: "Newer", count: 1, xp: 1)], locale: Self.locale)
        #expect(other.map(\.title) == ["Other", "Newer"] && other.map(\.detail) == ["2 times × 5 XP", "1 time"])
    }

    /// The XP line for areas says area, never folder (D-27); the key stays.
    @Test func areasInTheBreakdown() throws {
        let alex = try PreviewAccount()
        let level = Self.leveling(alex.levelingInput)
        let rows = YouSettings.xpRows(level.sources, locale: Self.locale)
        #expect(alex.state.folders?.count == 2)
        #expect(rows.first { $0.key == "folder" }
            == XPRow(key: "folder", title: "Areas", detail: "2 areas × 8 XP", xp: 16, xpText: "16 XP"))
        #expect(level.sources.first { $0.key == "folder" }?.label == "Areas")
        let one = YouSettings.xpRows([XPSource(key: "folder", label: "Areas", count: 1, xp: 8, each: 8)], locale: Self.locale)
        #expect(one.first?.detail == "1 area × 8 XP")
        #expect(!rows.contains { "\($0.title) \($0.detail)".lowercased().contains("folder") })

        // A group owner's descriptor scores on its own line.
        let space = "at:space/\(alex.did)/app.ethogram.group/3crew"
        var input = alex.levelingInput
        input.folders.append(FolderRef(uri: "\(space)/\(alex.did)/app.ethogram.folder/3crew", rkey: "3crew",
                                       collection: "app.ethogram.folder", space: space,
                                       value: ["name": "Crew", "members": []]))
        let named = Self.leveling(input)
        #expect(named.stats?.groupNames == 1 && named.stats?.folders == 3 && named.xp == level.xp + 8)
        let namedRows = YouSettings.xpRows(named.sources, locale: Self.locale)
        #expect(namedRows.first { $0.key == "folder" }?.detail == "2 areas × 8 XP")
        #expect(namedRows.first { $0.key == "groupFolder" }
            == XPRow(key: "groupFolder", title: "Groups you named", detail: "1 group named × 8 XP", xp: 8, xpText: "8 XP"))
        #expect(YouSettings.xpRowsTotal(namedRows) == named.xp)
    }

    /// 13 §20.2 A: the tie at 8 goes by title.
    @Test func aTieInTheBreakdown() {
        let sources = Leveling.computeXp(LevelStats(trackers: 2, folders: 2, groupNames: 1, handDays: 2, handXp: 50)).sources
        let rows = YouSettings.xpRows(sources, locale: Self.locale)
        #expect(rows.map { "\($0.title) / \($0.detail) / \($0.xpText)" } == [
            "Logging / 2 days, up to 40 XP each / 50 XP", "Trackers / 2 trackers × 20 XP / 40 XP",
            "Areas / 1 area × 8 XP / 8 XP", "Groups you named / 1 group named × 8 XP / 8 XP",
        ])
    }

    @Test func whichTotalIsHigher() {
        func words(_ counted: Int, _ xp: Int) -> String { YouSettings.xpDifferenceWords(counted, xp, locale: Self.locale) }
        #expect(words(4160, 4160) == "" && words(0, 0) == "" && words(-5, 0) == "")
        // A server that is behind isn't counted, so there is nothing to say.
        #expect(words(4172, 4160) == "" && words(1200, 0) == "")
        #expect(words(4160, 4260) == "This device counts 4,160 XP. Your total, 4,260 XP, comes from the server, "
            + "which also sees what other people’s records add.")
        #expect(words(0, 5) == "This device counts 0 XP. Your total, 5 XP, comes from the server, "
            + "which also sees what other people’s records add.")
        #expect(words(1140, 1240).contains("Your total, 1,240 XP"))
    }

    // MARK: Who can like and reply, for every tracker

    @Test func useItForAll() {
        let words = YouSettings.engagementAppliedWords
        #expect(words(.everyone, 10) == "Anyone can like and reply on all 10 trackers now.")
        #expect(words(.everyone, 1) == "Anyone can like and reply on your tracker now.")
        #expect(words(.followers, 1) == "Only people who follow you can like and reply on your tracker now.")
        #expect(words(.followers, 2) == "Only people who follow you can like and reply on all 2 trackers now.")
        #expect(words(.following, 1) == "Only people you follow can like and reply on your tracker now.")
        #expect(words(.following, 10) == "Only people you follow can like and reply on all 10 trackers now.")
        #expect(words(.mutuals, 1) == "Only people you follow who follow you back can like and reply on your tracker now.")
        #expect(words(.mutuals, 2) == "Only people you follow who follow you back can like and reply on all 2 trackers now.")
        #expect(words(.nobody, 10) == "No one can like or reply on any of your 10 trackers now.")
        #expect(words(.nobody, 1) == "No one can like or reply on your tracker now.")
        #expect(words(.nobody, 0) == "No one can like or reply on any of your 0 trackers now.")
        #expect(words(.everyone, -1) == "Anyone can like and reply on all 0 trackers now.")
        #expect(words(Engagement.normalized("weird"), 3) == "Anyone can like and reply on all 3 trackers now.")
        for mode in Engagement.allCases {
            #expect(words(mode, 2).range(of: #"\buses?\b"#, options: .regularExpression) == nil)
        }
        #expect(YouSettings.engagementScope == "For new trackers" && YouSettings.engagementScope.count <= 32)
        #expect(YouSettings.engagementSheetWords
            == "New trackers start with this. Each tracker can change it in its own settings.")
    }

    @Test func whichTrackersItStamps() {
        func number(_ uri: String) -> TrackerRef {
            TrackerRef(uri: uri, rkey: "a", collection: "app.ethogram.number", value: [:])
        }
        let personal = "at:space/did:plc:x/app.ethogram.personal/self/did:plc:x/app.ethogram.number/b"
        let trackers = [number("at://did:plc:x/app.ethogram.number/a"), number(personal)]
        #expect(YouSettings.engagementTargets(trackers) { SpaceURI.isSpace($0.uri) }.map(\.uri) == [trackers[0].uri])
        #expect(YouSettings.engagementTargets(trackers).count == 2 && YouSettings.engagementTargets([]).isEmpty)
    }

    // MARK: Agent access, your data, the version

    @Test func agentAccess() {
        #expect([0, 1, 2, 7, 12, -1].map(YouSettings.agentTrackersWords) == [
            "", "They name the one tracker you log by hand.", "They name the 2 trackers you log by hand.",
            "They name the 7 trackers you log by hand.", "They name the 12 trackers you log by hand.", "",
        ])
        #expect([0, 1, 2, 12, -1].map(YouSettings.agentSpaceWords) == [
            "", "Your tracker in a space isn’t in them, because what an agent logs is public.",
            "Your 2 trackers in a space aren’t in them, because what an agent logs is public.",
            "Your 12 trackers in a space aren’t in them, because what an agent logs is public.", "",
        ])
        #expect(YouSettings.agentAccessWords == "Instructions for an AI agent, like Claude, to read your trackers and "
            + "log to them in your own account. The app isn’t in between.")
    }

    @Test func yourData() {
        #expect(YouSettings.yourDataWords == "Your trackers and entries, check-ins, areas, challenges, boards, follows, "
            + "likes, blocks, profile and settings as one file, saved to this device. Your replies aren’t in it yet. "
            + "Your account keeps it all; this is a copy.")
        #expect(!YouSettings.yourDataWords.contains("folder") && !YouSettings.yourDataWords.contains("everything"))
    }

    @Test func versionCheck() {
        #expect(YouSettings.updateCheckWords(true)
            == "A new version is ready. It opens the next time you come back to the app.")
        #expect(YouSettings.updateCheckWords(false) == "You have the latest version.")
        #expect(YouSettings.updateCheckWords(nil) == "Couldn’t check for a new version. Try again later.")
    }

    // MARK: Sign out

    static let deviceLine = "This device forgets your check-in times and anything saved for later. "
        + "Signing back in won’t bring them back."
    static let oneChange = "One change hasn’t synced yet. "
        + "It stays on this device and syncs the next time you sign in here."
    static let healthLine =
        "This iPhone stops reading Apple Health for this account and forgets which trackers use it here."

    @Test func signOutWarnings() {
        #expect(YouSettings.signOutWarning(0) == "" && YouSettings.signOutWarning(-1) == "")
        #expect(YouSettings.signOutWarning(1) == Self.oneChange)
        #expect(YouSettings.signOutWarning(3) == "3 changes haven’t synced yet. "
            + "They stay on this device and sync the next time you sign in here.")
        #expect(YouSettings.signOutWarning(1, unkept: 1)
            == "One change hasn’t synced yet. This device can’t keep it, and signing back in won’t bring it back.")
        #expect(YouSettings.signOutWarning(3, unkept: 3)
            == "3 changes haven’t synced yet. This device can’t keep them, and signing back in won’t bring them back.")
        #expect(YouSettings.signOutWarning(2, unkept: 1)
            == "\(Self.oneChange) This device can’t keep one more, and signing back in won’t bring it back.")
        #expect(YouSettings.signOutWarning(4, unkept: 2)
            == "\(YouSettings.signOutWarning(2)) This device can’t keep 2 more, and signing back in won’t bring them back.")
        #expect(YouSettings.signOutWarning(0, unkept: 2) == "" && YouSettings.signOutWarning(1, unkept: 0) == Self.oneChange)
    }

    @Test func whatTheDeviceKeeps() {
        let has = YouSettings.hasDeviceCheckinSettings
        #expect(has(["evening": ["times": ["20:30"]]], [:]))
        #expect(!has([:], [:]))
        #expect(!has(["evening": [:]], ["evening|2026-10-18": []]))
        #expect(has([:], ["evening|2026-10-18": ["at://x"]]))
        #expect(has(["evening": ["remind": false]], [:]))
    }

    @Test func signOutMessages() {
        let mira = AccountEntry(did: "did:plc:b", handle: "mira.test")
        #expect(YouSettings.signOutMessage(0, false) == "")
        #expect(YouSettings.signOutMessage(0, true) == Self.deviceLine)
        #expect(YouSettings.signOutDeviceLine == Self.deviceLine)
        #expect(YouSettings.signOutMessage(1, true) == "\(Self.oneChange) \(Self.deviceLine)")
        #expect(YouSettings.signOutMessage(2, false) == YouSettings.signOutWarning(2))
        #expect(YouSettings.signOutMessage(2, true, unkept: 1) == "\(YouSettings.signOutWarning(2, unkept: 1)) \(Self.deviceLine)")
        #expect(YouSettings.signOutMessage(2, false, next: nil) == YouSettings.signOutWarning(2))
        #expect(YouSettings.signOutMessage(0, false, next: mira) == "You’ll carry on as @mira.test.")
        #expect(YouSettings.signOutMessage(1, true, next: mira)
            == "\(Self.oneChange) \(Self.deviceLine) You’ll carry on as @mira.test.")
        #expect(YouSettings.signOutMessage(0, true, next: AccountEntry(did: "did:plc:z", displayName: "Zed"))
            == "\(Self.deviceLine) You’ll carry on as Zed.")
        #expect(YouSettings.signOutMessage(0, false, next: AccountEntry(did: "did:plc:z"))
            == "You’ll carry on as did:plc:z.")
        #expect(YouSettings.signOutMessage(0, false, next: AccountEntry(did: "did:plc:z", handle: "did:plc:z"))
            == "You’ll carry on as did:plc:z.")
    }

    @Test func aRefusedSignOutSaysWhy() {
        #expect(YouSettings.signOutClockWords
            == "The running clock is only on this device and can’t be saved yet. Sign out again to discard it.")
    }

    /// Swift only (C-236): the Health line after the device's, before the next
    /// account's.
    @Test func signOutWithHealth() {
        #expect(YouSettings.signOutMessage(0, false, hasHealth: true) == Self.healthLine)
        #expect(YouSettings.signOutMessage(1, true, hasHealth: true, next: AccountEntry(did: "did:plc:b", handle: "mira.test"))
            == "\(Self.oneChange) \(Self.deviceLine) \(Self.healthLine) You’ll carry on as @mira.test.")
    }

    // MARK: Names

    @Test func youName() {
        func name(_ profile: String?, handle: String?, bluesky: String? = nil) -> YouName {
            YouSettings.youName(profile.map { ProfileValue(raw: ["displayName": .string($0)]) },
                                session: ProfileSessionLite(handle: handle, displayName: bluesky))
        }
        #expect(name("Alex Rivera", handle: "alex.bsky.social") == YouName(name: "Alex Rivera", showHandle: true))
        #expect(name("", handle: "alex.bsky.social", bluesky: "Alex B") == YouName(name: "Alex B", showHandle: true))
        #expect(name(nil, handle: "alex.bsky.social") == YouName(name: "@alex.bsky.social", showHandle: false))
        #expect(name("  ", handle: "alex.bsky.social", bluesky: "Alex B")
            == YouName(name: "@alex.bsky.social", showHandle: false))
        #expect(name("Alex", handle: nil) == YouName(name: "Alex", showHandle: false))
        #expect(YouSettings.youName(nil, session: nil) == YouName(name: "You", showHandle: false))
    }

    @Test func blockedAccounts() {
        let did = "did:plc:preview7harness7blocked7two"
        let words = YouSettings.blockedAccountWords
        #expect(words(did, "mira.bsky.social", "Mira")
            == BlockedAccountWords(name: "Mira", sub: "@mira.bsky.social", who: "Mira", initials: nil))
        #expect(words(did, "mira.bsky.social", nil)
            == BlockedAccountWords(name: "@mira.bsky.social", sub: nil, who: "@mira.bsky.social", initials: nil))
        #expect(YouSettings.shortDid(did) == "did:plc:preview7…ed7two")
        #expect(words(did, "", "") == BlockedAccountWords(name: "did:plc:preview7…ed7two", sub: nil,
                                                         who: "did:plc:preview7…ed7two", initials: "PR"))
        #expect(words("did:plc:aaaaaaaaaaaaaaaaaaaaaaaaone", nil, nil).who
            != words("did:plc:aaaaaaaaaaaaaaaaaaaaaaaatwo", nil, nil).who)
        #expect(words(nil, nil, nil) == BlockedAccountWords(name: "", sub: nil, who: "", initials: "?"))
        #expect(YouSettings.shortDid("did:plc:short") == "did:plc:short" && YouSettings.shortDid(nil) == "")
    }
}
