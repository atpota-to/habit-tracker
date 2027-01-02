// Every sentence the app says about Apple Health
// (docs/ios/port/25-health-opt-in.md §2 to §8). The link sheet's are in
// `HealthWords+Sheet.swift`, a tracker's section and the review screen's in
// `HealthWords+Section.swift`; this file has the constants, the presets'
// words and what New tracker, first run and the other surfaces say. A view
// composes none of its own.
//
// WHAT IS NEVER IN ONE: "encrypted" (a view adds `SpaceCopy.notEncrypted`
// after a sentence that names a space, where `HealthSentence.namesSpace` says
// so), "HealthKit", an exclamation mark or a long dash, and "private" outside
// "private space".
//
// A CONSENT SENTENCE IS VERSIONED. Changing what one of the copy
// confirmation's lines means bumps `consentVersion`, and every receipt given
// under older words then holds copying until the person agrees again.
//
// Counts are en-US ("1,234 rows"), as the web's `formatNum` prints them; a
// date is in the reader's locale (`Context.dates`).

import Foundation

/// A sentence, and whether the view says `SpaceCopy.notEncrypted` right after it.
public struct HealthSentence: Sendable, Hashable {
    public var text: String
    public var namesSpace: Bool

    public init(_ text: String, namesSpace: Bool = false) {
        self.text = text
        self.namesSpace = namesSpace
    }
}

/// A choice card, a checkbox or an empty state: its title and the line under it.
public struct HealthCardWords: Sendable, Hashable {
    public var title: String
    public var description: String

    public init(title: String, description: String) {
        self.title = title
        self.description = description
    }
}

/// A read row: what it is, its value, and why it can't be changed when it can't.
public struct HealthRowWords: Sendable, Hashable {
    public var title: String
    public var value: String
    public var lock: String?

    public init(_ title: String, _ value: String, lock: String? = nil) {
        self.title = title
        self.value = value
        self.lock = lock
    }
}

public enum HealthWords {
    /// What the words depend on: the device in hand, the reader's dates, and
    /// whether private spaces work for this account.
    public struct Context: Sendable {
        public var device: DeviceWord
        public var dates: DateWords
        public var spaces: Bool
        /// Today's local day key, which a day of another year is told from; ""
        /// where it isn't given.
        public var today: String

        public init(device: DeviceWord, dates: DateWords, spaces: Bool, today: String = "") {
            self.device = device
            self.dates = dates
            self.spaces = spaces
            self.today = today
        }
    }

    // MARK: Constants (§2.4)

    public static let name = "Apple Health"
    public static let settingsPath = "Settings › Privacy & Security › Health"
    public static let healthAppPath = "in Apple Health, tap Summary, then your picture or initials, then Apps"
    /// The copy confirmation's words. A receipt keeps the version it was given under.
    public static let consentVersion = 1

    public static func device(_ device: DeviceWord) -> String {
        switch device {
        case .iPhone: "this iPhone"
        case .iPad: "this iPad"
        }
    }

    // MARK: The presets (§2.5)

    private struct PresetWords {
        var title: String
        var description: String
        /// One of them, or the day's figure: "water", "run".
        var noun: String
        /// Them all, in "your …"; the noun when nil.
        var plural: String?
        /// "The app reads them", not "it".
        var them = false
        var save: String?
    }

    private static let presetWords: [String: PresetWords] = [
        "steps": PresetWords(title: "Steps", description: "Each day’s steps", noun: "steps", them: true),
        "distance": PresetWords(title: "Walking and running", description: "How far you walked or ran each day",
                                noun: "walking and running distance"),
        "activeEnergy": PresetWords(title: "Active energy", description: "Energy burned moving, each day",
                                    noun: "active energy"),
        "exerciseMinutes": PresetWords(title: "Exercise minutes", description: "Minutes of brisk activity each day",
                                       noun: "exercise minutes", them: true),
        "standHours": PresetWords(title: "Stand hours", description: "Hours in which you stood for a minute or more",
                                  noun: "stand hours", them: true),
        "flights": PresetWords(title: "Flights climbed", description: "Flights of stairs each day",
                               noun: "flights climbed", them: true),
        "weight": PresetWords(title: "Weight", description: "Your latest weight each day", noun: "weight",
                              save: "Each weight you log here goes into Apple Health too."),
        "bodyFat": PresetWords(title: "Body fat", description: "Your latest body fat each day", noun: "body fat",
                               save: "Each reading you log here goes into Apple Health too."),
        "sleep": PresetWords(title: "Sleep", description: "Hours asleep each night", noun: "sleep"),
        "mindfulMinutes": PresetWords(title: "Mindful minutes", description: "Minutes of mindfulness each day",
                                      noun: "mindful minutes", them: true),
        "meditated": PresetWords(title: "Meditated", description: "Yes on any day with mindful minutes",
                                 noun: "mindful minutes", them: true),
        "mindfulSessions": PresetWords(title: "Mindful sessions", description: "Each session, timed",
                                       noun: "mindful session", plural: "mindful sessions",
                                       save: "Each session you time here goes into Apple Health as mindful minutes."),
        "workouts": PresetWords(title: "Workouts", description: "Each workout, as a timed session", noun: "workout",
                                plural: "workouts",
                                save: "Sessions in the categories you match to a workout go into Apple Health as workouts."),
        "workedOut": PresetWords(title: "Worked out", description: "Yes on any day with a workout", noun: "workouts",
                                 them: true),
        "water": PresetWords(title: "Water", description: "How much you drank each day", noun: "water",
                             save: "Each amount you log here goes into Apple Health too."),
        "caffeine": PresetWords(title: "Caffeine", description: "Caffeine each day, in mg", noun: "caffeine",
                                save: "Each amount you log here goes into Apple Health too."),
        "brushedTeeth": PresetWords(title: "Brushed teeth", description: "Each time you brush", noun: "toothbrushing",
                                    save: "Each time you mark it here goes into Apple Health too."),
        "stateOfMind": PresetWords(title: "State of mind", description: "Your daily mood from Apple Health",
                                   noun: "state of mind"),
        "menstrualFlow": PresetWords(title: "Menstrual flow", description: "Each day’s flow", noun: "menstrual flow"),
        "menopause": PresetWords(title: "Menopause", description: "Your menopause stage", noun: "menopause stage"),
        "restingHeartRate": PresetWords(title: "Resting heart rate", description: "Each day’s resting heart rate",
                                        noun: "resting heart rate"),
        "hrv": PresetWords(title: "Heart rate variability", description: "Each day’s average, in ms",
                           noun: "heart rate variability"),
        "bloodPressure": PresetWords(title: "Blood pressure", description: "Each reading", noun: "blood pressure"),
        "alcoholicDrinks": PresetWords(title: "Alcoholic drinks", description: "Drinks each day",
                                       noun: "alcoholic drinks", them: true),
    ]

    private static func words(_ p: HealthPreset) -> PresetWords {
        if let id = p.sport {
            let sport = Workout.sportEntry(id)
            return PresetWords(title: sport.name, description: "Each \(sport.noun), with its distance and time",
                               noun: sport.noun, plural: sport.plural)
        }
        // A type a newer build linked: this one names none of it.
        return presetWords[p.id] ?? PresetWords(title: "Another type", description: "", noun: "figures", them: true)
    }

    public static func title(_ p: HealthPreset) -> String { words(p).title }
    public static func description(_ p: HealthPreset) -> String { words(p).description }
    /// "water", "run": in sentences about a day's figure, or one of them.
    public static func noun(_ p: HealthPreset) -> String { words(p).noun }
    /// "water", "runs": in sentences about them all.
    public static func plural(_ p: HealthPreset) -> String { words(p).plural ?? words(p).noun }
    /// Under "Save what you log here to Apple Health"; nil where nothing is saved.
    public static func saveLine(_ p: HealthPreset) -> String? { p.canSave ? words(p).save : nil }

    /// "it" or "them", for `plural`.
    static func pronoun(_ p: HealthPreset) -> String { words(p).plural != nil || words(p).them ? "them" : "it" }

    /// "Each day’s water" or "Each run".
    static func each(_ p: HealthPreset, start: Bool) -> String {
        (start ? "Each " : "each ") + (p.isEvent ? noun(p) : "day’s \(noun(p))")
    }

    /// The picker's headings.
    public static func groupHeading(_ group: HealthPresetGroup, _ device: DeviceWord) -> String {
        switch group {
        case .activity: "Activity"
        case .body: "Body"
        case .sleepAndMindfulness: "Sleep and mindfulness"
        case .workouts: "Workouts"
        case .foodAndDrink: "Food and drink"
        case .selfCare: "Self care"
        case .keptHere: "Kept on \(self.device(device)) only"
        }
    }

    /// Once, under the last heading.
    public static let keptHereNote = "The app never sends these anywhere or saves them to Apple Health."

    // MARK: Where its figures go (§2.2)

    public static let destinationLegend = "Where its figures go"

    /// The default; its badge is `defaultBadge`.
    public static func deviceCard(_ device: DeviceWord) -> HealthCardWords {
        HealthCardWords(title: "Only on \(self.device(device))",
                        description: "The app shows them here and never sends them anywhere.")
    }

    public static let defaultBadge = "Default"
    public static let copyCardTitle = "Copied into the tracker"

    /// The other card's description. In a space the view adds
    /// `SpaceCopy.notEncrypted`.
    public static func copyCard(_ p: HealthPreset, repo: HealthRepo) -> String {
        let becomes = "\(each(p, start: true)) becomes an entry in the tracker"
        return repo.isSpace ? "\(becomes), in its private space."
            : "\(becomes). Entries are public data, kept off your profile and the feed."
    }

    /// The row's lock in place of the cards, for a sensitive type.
    public static func destinationLock(_ p: HealthPreset) -> String {
        "Fixed for \(plural(p)). The app never sends \(pronoun(p)) anywhere."
    }

    // MARK: First run (§3.1)

    public static let firstRunTitle = "Fill some in from Apple Health?"
    public static let firstRunLede = "Optional. You can change it any time."
    public static let firstRunLegend = "From Apple Health"
    /// Once, while any row is ticked.
    public static let firstRunNote = "These fill in by themselves, so no check-in asks for them."

    /// A row, named as the idea it fills in is.
    public static func firstRunRow(_ p: HealthPreset) -> HealthCardWords {
        HealthCardWords(title: p.id == "meditated" ? "Meditation" : title(p), description: description(p))
    }

    public static func firstRunPrivacy(_ device: DeviceWord) -> String {
        "What Apple Health fills in stays on \(self.device(device))."
    }

    public static func firstRunStatus(_ count: Int) -> String {
        count == 0 ? "None from Apple Health" : "\(count) from Apple Health"
    }

    /// The setup step's line for the ones left out of the check-ins; nil for none.
    public static func firstRunLeft(_ names: [String]) -> String? {
        switch names.count {
        case 0: nil
        case 1: "\(names[0]) fills in from Apple Health, so it stays on Trackers."
        default: "\(list(names)) fill in from Apple Health, so they stay on Trackers."
        }
    }

    // MARK: New tracker (§3.2)

    public static let kindCard = HealthCardWords(title: "From Apple Health",
                                                 description: "Fills in from steps, sleep, workouts and more")
    public static let presetLegend = "What it reads"
    public static let presetBlocker = "Pick what it reads to continue"
    /// On what a link settles: the measure, a free-text unit and its places, a
    /// workout's sport.
    public static let filledInLock = "Fixed while it fills in from Apple Health."
    /// Before Create, on the tile.
    public static let previewLine = "Fills in from Apple Health once it’s made"

    /// Under Name, for a sensitive type in the public repo.
    public static func sensitiveNameNote(_ device: DeviceWord) -> String {
        "Its name and how it’s set up are public data. Only what Apple Health fills in stays on \(self.device(device))."
    }

    /// A sport's card, disabled while another tracker reads it here.
    public static func sportTaken(by reader: String) -> String {
        "\(start(reader)) already fills in from these."
    }

    /// Why no check-in may ask for it. Not for a workout tracker, which is
    /// logged by hand too.
    public static let checkinBlocked = "It fills in from Apple Health, so a check-in doesn’t ask for it."

    /// The toast once it is made. `outcome` is what Apple's sheet came to, nil
    /// when nothing was asked. This way in always fills in.
    public static func ready(_ p: HealthPreset, tracker: String, choice: HealthChoice, outcome: HealthOutcome?,
                             _ device: DeviceWord) -> String {
        let ready = "\(start(tracker)) is ready"
        switch outcome {
        case .restricted: return "\(ready) to log by hand. \(name) is restricted on \(self.device(device))."
        case .unavailable: return "\(ready) to log by hand. \(cannotUse(device))"
        case .failed: return "\(ready) to log by hand. \(didNotAnswer)."
        case .linked(.denied, _) where choice.save:
            return "\(ready). Apple Health didn’t allow saving, so it only fills in from there."
        case .linked, nil: break
        }
        guard choice.copies else { return "\(ready). It fills in from Apple Health on \(self.device(device))." }
        return p.sport == nil ? "\(ready). Its figures from Apple Health are copied in each day."
            : "\(ready). \(each(p, start: true)) from Apple Health is copied in."
    }

    // MARK: A challenge's Join (§3.5)

    public static func joinSuffix(_ device: DeviceWord) -> String {
        " Its figures from Apple Health stay on \(self.device(device)), so they count only once you copy them in."
    }

    /// `from` and `today` are local day keys: the day copying starts, said
    /// with its month in full, and with its year when that isn't this one.
    public static func joinCheckbox(_ p: HealthPreset, tracker: String, from: String, today: String, isGroup: Bool,
                                    _ dates: DateWords) -> HealthCardWords {
        let thisYear = from.utf8.prefix(4).elementsEqual(today.utf8.prefix(4))
        let day = date(from, thisYear ? .dayMonthLong : .dayMonthLongYear, dates)
        return HealthCardWords(
            title: "Copy my \(plural(p)) into \(named(tracker))",
            description: isGroup ? "\(each(p, start: true)) from \(day) goes into the challenge’s private space."
                : "\(each(p, start: true)) from \(day) becomes public data, like an unlisted link.")
    }

    public static func joinBlocker(_ p: HealthPreset, tracker: String) -> String {
        "Tick “Copy my \(plural(p))” to count \(named(tracker)), or pick a new tracker."
    }

    public static let joinElsewhere =
        "It fills in from Apple Health on another device. Join from there, or pick a new tracker."

    public static func joinNeedsAccess(tracker: String, _ device: DeviceWord) -> String {
        "Apple Health needs to ask \(self.device(device)) again. Do that in \(possessive(tracker)) settings, or pick a new tracker."
    }

    public static func joinSensitive(_ device: DeviceWord) -> String {
        "Its figures from Apple Health never leave \(self.device(device)), so it can’t count."
    }

    // MARK: Everywhere else (§3.6, §5.1, §7)

    /// The log sheet, an intent or Siri asked to log one that fills in.
    public static func logsItself(_ tracker: String) -> String {
        "\(start(tracker)) logs itself from Apple Health, so there’s nothing to log by hand."
    }

    /// An intent asked for a sensitive figure.
    public static func onlyInApp(_ tracker: String) -> String {
        "\(start(tracker)) shows its figures only in the app."
    }

    /// The page's rows about it.
    public static let countsRow = "Counts", figuresRow = "Its figures"
    /// The page's "Counts" row.
    public static func countsValue(_ p: HealthPreset) -> String { "\(name) · \(title(p))" }

    /// The page's "Its figures" row; nil when it only saves.
    public static func pageFigures(_ figures: FiguresWhere, _ device: DeviceWord) -> String? {
        switch figures {
        case .notApplicable: nil
        case .device: "On \(self.device(device)) only"
        case .waiting: waitingValue(device)
        case .copied: "Copied in"
        case .copiedElsewhere: "On another device"
        }
    }

    /// Under a workout row's heart rate while it is edited, when this device
    /// shows one from Apple Health (C-231).
    public static func heartRateNotFilled(_ device: DeviceWord) -> String {
        "Heart rate from Apple Health stays on \(self.device(device)), so it isn’t filled in here."
    }

    /// Posting to Bluesky, in a tracker's settings.
    public static func noPosts(copies: Bool, _ device: DeviceWord) -> String {
        copies ? "It logs itself from Apple Health, so there is nothing to post to Bluesky as you log."
            : "Its figures come from Apple Health and stay on \(self.device(device)), so nothing posts to Bluesky."
    }

    /// Added to the export note of a tracker whose figures stay here.
    public static func notInExport(_ device: DeviceWord) -> String {
        "Its figures from Apple Health stay on \(self.device(device)), so they aren’t in the file."
    }

    /// The toast after Duplicate, given the copy's name.
    public static func duplicated(_ copy: String) -> String {
        "Made \(named(copy)). The copy doesn’t use Apple Health."
    }

    /// Signing out, while this account's trackers use Apple Health here.
    public static func signOut(_ device: DeviceWord) -> String {
        "\(deviceStart(device)) stops reading Apple Health for this account and forgets which trackers use it here."
    }

    // MARK: Parts

    /// A tracker in a sentence; one with no name is "this tracker".
    static func named(_ tracker: String) -> String {
        let trimmed = JSText.trim(tracker)
        return trimmed.isEmpty ? "this tracker" : trimmed
    }

    /// The same at the start of a sentence. A name keeps its own case.
    static func start(_ tracker: String) -> String {
        JSText.trim(tracker).isEmpty ? "This tracker" : named(tracker)
    }

    static func deviceStart(_ device: DeviceWord) -> String { "T" + self.device(device).dropFirst() }

    static func possessive(_ tracker: String) -> String { "\(named(tracker))’s" }

    /// "steps, sleep and weight": every one of them.
    static func list(_ words: [String]) -> String { Library.namesText(words) }

    static func number(_ n: Int, _ locale: Locale) -> String { JSFormat.formatNum(Double(n), locale: locale) }

    static func count(_ n: Int, _ one: String, _ many: String, _ locale: Locale) -> String {
        "\(number(n, locale)) \(n == 1 ? one : many)"
    }

    /// A local day key as the reader writes a date; the key itself when it
    /// isn't a day.
    static func date(_ day: String, _ template: DateTemplate, _ dates: DateWords) -> String {
        dates.cal.parseLocal(day: day).map { dates.string($0, template) } ?? day
    }

    /// "5 Dec", with its year when that isn't this one.
    static func day(_ day: String, _ c: Context) -> String {
        let thisYear = c.today.isEmpty || day.utf8.prefix(4).elementsEqual(c.today.utf8.prefix(4))
        return date(day, thisYear ? .dayMonthShort : .monthDayYearShort, c.dates)
    }

    static func capitalized(_ word: String) -> String { word.prefix(1).uppercased() + word.dropFirst() }
}
