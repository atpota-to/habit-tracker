// What the link sheet says, step by step (docs/ios/port/25-health-opt-in.md
// §4): choosing, stopping, the copy confirmation, the explainer and the
// outcome, and the toasts of §5.3.
//
// THE COPY CONFIRMATION FOR A WORKOUT is worked out from the copy scope the
// receipt will hold, so its lines and what is agreed can't disagree.

import Foundation

/// A question's title and message.
public struct HealthConfirmWords: Sendable, Hashable {
    public var title: String
    public var message: String

    public init(title: String, message: String) {
        self.title = title
        self.message = message
    }
}

/// The same, with a line for each thing it says.
public struct HealthConfirmLines: Sendable, Hashable {
    public var title: String
    public var lines: [String]

    public init(title: String, lines: [String]) {
        self.title = title
        self.lines = lines
    }
}

extension HealthWords {
    // MARK: Choose (§4.2)

    public static func sheetTitle(tracker: String, takeOver: Bool, _ device: DeviceWord) -> String {
        takeOver ? "Use Apple Health on \(self.device(device))" : "Apple Health for \(named(tracker))"
    }

    public static let usesLegend = "What it uses"
    public static let usesLock = "Fixed once figures are copied in."
    public static let readTitle = "Fill it in from Apple Health"
    public static let saveTitle = "Save what you log here to Apple Health"
    public static let savesRow = "Saves to Apple Health"
    public static let fillsInRow = "Fills in from Apple Health"

    /// Under "Fill it in from Apple Health". `heartRate`: a workout tracker
    /// with one of its heart rate columns on.
    public static func readLine(_ p: HealthPreset, saves: Bool, hasManualEntries: Bool, heartRate: Bool,
                                _ device: DeviceWord) -> String {
        if p.isEvent {
            var line = "\(each(p, start: true)) in Apple Health shows here, from every app and device that adds it."
            if p.sport != nil {
                line += " You can still log \(plural(p)) by hand, and a \(noun(p)) already here isn’t added twice."
                return heartRate ? "\(line) \(heartRateStays(device))" : line
            }
            return hasManualEntries ? line + manualKept : line
        }
        let line = "\(each(p, start: true)) comes from Apple Health, from every app and device that adds it"
            + (saves ? "." : ", and you stop logging it by hand.")
        return hasManualEntries ? line + manualKept : line
    }

    private static let manualKept = " Days you logged by hand keep their entries."

    static func heartRateStays(_ device: DeviceWord) -> String {
        "Heart rate from Apple Health stays on \(self.device(device))."
    }

    /// The checkbox's lock while another tracker reads the sport here.
    public static func readTaken(_ p: HealthPreset, by reader: String, _ device: DeviceWord) -> String {
        "\(start(reader)) already fills in from your \(plural(p)) in Apple Health on \(self.device(device))."
    }

    /// The lock on `savesRow` · Off, for a sensitive type.
    public static func saveLock(_ p: HealthPreset) -> String {
        "Not for \(plural(p)). Log \(pronoun(p)) in Apple Health, and \(pronoun(p) == "it" ? "it shows" : "they show") here."
    }

    /// Once, only while it both fills in and saves.
    public static func bothNote(_ p: HealthPreset, copies: Bool, _ device: DeviceWord) -> String {
        let here = self.device(device)
        if p.isEvent {
            return "What you time here is saved in the tracker and in Apple Health. Sessions other apps add "
                + (copies ? "are copied in too." : "show on \(here) only.")
        }
        return "What you log here goes into Apple Health. The day shows Apple Health’s total, "
            + (copies ? "and that total is copied into the tracker."
                : "on \(here) only, so none of it goes into your account.")
    }

    public static let chooseBlocker = "Choose at least one to continue"
    public static let unchangedBlocker = "Nothing has changed"
    public static let cancel = "Cancel"
    public static let next = "Next"

    // MARK: Stop (§4.3)

    /// The step's title and message, from what is being turned off. `figuresGo`:
    /// it showed figures kept on this device only, and stops reading.
    public static func stopConfirm(_ stops: [HealthStop], _ p: HealthPreset, tracker: String, figuresGo: Bool,
                                   _ device: DeviceWord) -> HealthConfirmWords {
        let of = named(tracker), here = self.device(device)
        let title = switch stops.first {
        case .all, nil: "Stop using Apple Health for \(of)?"
        case .reading: "Stop filling in \(of) from Apple Health?"
        case .saving: "Stop saving \(of) to Apple Health?"
        case .copying: "Keep \(plural(p)) on \(here) from now on?"
        }
        var message = stops.map { stop in
            switch stop {
            case .all:
                "It stops filling in from Apple Health and stops saving to it. You log it by hand from now on."
            case .reading: "You log it by hand from now on."
            case .saving: "What you log from now on stays in the tracker only."
            case .copying: "New figures stop being copied into \(of). They show on \(here) only."
            }
        }.joined(separator: " ")
        if figuresGo {
            message += " The figures it showed from Apple Health leave the tracker, since they were never in your account. Apple Health keeps them."
        }
        return HealthConfirmWords(title: title, message: message)
    }

    public static let keepUsing = "Keep using it"

    public static func stopAction(_ stops: [HealthStop]) -> String {
        guard stops.count == 1 else { return "Stop" }
        return switch stops[0] {
        case .all: "Stop"
        case .reading: "Stop filling in"
        case .saving: "Stop saving"
        case .copying: "Stop copying"
        }
    }

    /// Over "Keep them" and "Delete them". A workout tracker counts only what
    /// this device copied, in its sport's words.
    public static func copiedLegend(_ n: Int, sport: String?, _ device: DeviceWord, locale: Locale) -> String {
        guard let sport else { return "The \(entries(n, locale)) it copied" }
        return "The \(workouts(n, sport, locale)) \(self.device(device)) copied"
    }

    public static let keepCopied = HealthCardWords(title: "Keep them",
                                                   description: "They stay in your account as they are.")

    /// `others`: a workout tracker's rows from a file or another device, which stay.
    public static func deleteCopied(others: Int, sport: String? = nil, locale: Locale) -> HealthCardWords {
        let line = "They leave your account. Apps that already read them may keep a copy."
        guard others > 0 else { return HealthCardWords(title: "Delete them", description: line) }
        let rows = sport.map { workouts(others, $0, locale) } ?? entries(others, locale)
        return HealthCardWords(title: "Delete them",
                               description: "\(line) \(rows) from files or another device \(others == 1 ? "stays" : "stay").")
    }

    /// The checkbox for what the app saved to Apple Health; `count` nil when
    /// it can't be read, `allowed` false once Apple Health no longer lets the
    /// app change them, which disables it.
    public static func removeSaved(count n: Int?, allowed: Bool, locale: Locale) -> HealthCardWords {
        HealthCardWords(
            title: "Also remove the \(n.map { entries($0, locale) } ?? "entries") this app saved to Apple Health",
            description: allowed ? "Left off, \(n == 1 ? "it stays" : "they stay") in Apple Health."
                : "Apple Health no longer lets this app change \(n == 1 ? "it" : "them"). You can remove \(n == 1 ? "it" : "them") in Apple Health.")
    }

    // MARK: The copy confirmation (§4.4)

    private static let entriesArePublic =
        "Entries are public data: any app can read them, though they stay off your profile and the feed."

    /// The consent, for anything but a workout tracker. In a space the view
    /// adds a privacy note, `privacyNote(repo)` then `SpaceCopy.notEncrypted`.
    public static func copyConfirm(_ p: HealthPreset, tracker: String, repo: HealthRepo, groupName: String?,
                                   takeOver: Bool, _ device: DeviceWord) -> HealthConfirmWords {
        HealthConfirmWords(title: copyTitle(p, tracker),
                           message: copyMessage(p, tracker, repo, groupName, takeOver: takeOver, device))
    }

    private static func copyTitle(_ p: HealthPreset, _ tracker: String) -> String {
        "Copy your \(plural(p)) into \(named(tracker))?"
    }

    private static func copyMessage(_ p: HealthPreset, _ tracker: String, _ repo: HealthRepo, _ groupName: String?,
                                    takeOver: Bool, _ device: DeviceWord) -> String {
        if takeOver {
            let copied = p.sport == nil ? "\(start(tracker))’s figures" : "\(start(tracker))’s \(plural(p))"
            let line = "\(copied) are copied into your account from another device. From now on \(self.device(device)) copies them too."
            return repo.isSpace ? line : "\(line) \(entriesArePublic)"
        }
        let line = "From today, \(each(p, start: false)) from Apple Health becomes an entry in \(named(tracker))"
        return switch repo {
        case .publicRepo: "\(line). \(entriesArePublic)"
        case .personalSpace: "\(line), in your private space."
        case .groupSpace: "\(line), in \(shared(groupName))."
        }
    }

    /// A group's space or a circle's, by its name.
    private static func shared(_ name: String?) -> String {
        let trimmed = JSText.trim(name ?? "")
        return trimmed.isEmpty ? "a private space you share" : "the private space \(trimmed)"
    }

    /// Who may ask for a space's data, before `SpaceCopy.notEncrypted`; nil in
    /// the public repo, whose message is the sentence.
    public static func privacyNote(_ repo: HealthRepo) -> String? {
        switch repo {
        case .publicRepo: nil
        case .personalSpace: "Only you can ask for it."
        case .groupSpace: "Only its members can ask for it."
        }
    }

    /// The same for a workout tracker: one in the public repo names your
    /// private space when a column or its route is kept there.
    public static func privacyNote(_ repo: HealthRepo, scope: HealthCopyScope, parts: PartsHere) -> String? {
        if repo.isSpace { return privacyNote(repo) }
        return parts == .writable && namesPart(scope) ? privacyNote(.personalSpace) : nil
    }

    private static func namesPart(_ scope: HealthCopyScope) -> Bool { !scope.part.isEmpty || scope.route == .part }

    /// Only in the public repo, for a tracker with a metric others see
    /// (`FieldPrivacy.metricShownToOthers`): it is worked out from every entry.
    public static func metricsLine(tracker: String) -> String {
        "Anyone who opens \(named(tracker)) sees the metrics worked out from them."
    }

    /// Whether a row's private part can be written on this device.
    /// `unavailable` only where it is known it can't be; a personal space
    /// still loading is `writable`, and the copy waits for it.
    public enum PartsHere: String, Sendable, Hashable { case writable, unavailable }

    /// The consent for a workout tracker. `heartRate`: one of its heart rate
    /// columns is on; `metrics`: `metricsLine` applies; `more`: origin
    /// `.scope`, agreeing to more of a copy already agreed to.
    public static func copyConfirmWorkout(_ p: HealthPreset, _ tracker: String, _ repo: HealthRepo,
                                          groupName: String? = nil, takeOver: Bool = false, more: Bool = false,
                                          scope: HealthCopyScope, heartRate: Bool, parts: PartsHere, metrics: Bool,
                                          system: UnitSystem, locale: Locale, _ device: DeviceWord) -> HealthConfirmLines {
        var lines: [String]
        if more {
            let line = "\(start(tracker)) now keeps more of each \(noun(p)). \(capitalized(plural(p))) from Apple Health that aren’t copied yet are copied this way."
            lines = [repo.isSpace ? line : "\(line) \(entriesArePublic)"]
        } else {
            lines = [copyMessage(p, tracker, repo, groupName, takeOver: takeOver, device)]
        }
        if !scope.entry.isEmpty { lines.append("The entry holds its \(columns(scope.entry)).") }
        if !scope.part.isEmpty {
            lines.append(parts == .writable ? "Your private space holds its \(columns(scope.part))."
                : "Private spaces aren’t available here, so the app doesn’t copy its \(columns(scope.part)).")
        }
        if heartRate { lines.append(heartRateStays(device)) }
        switch scope.route {
        case .off: break
        case .entry: lines.append("The entry also holds its route. \(TrackerForm.routePublicWords(system: system, locale: locale))")
        case .part:
            lines.append(parts == .writable ? "Your private space holds its route." : TrackerForm.routesUnavailableNote)
        }
        if metrics, !repo.isSpace { lines.append(metricsLine(tracker: tracker)) }
        return HealthConfirmLines(title: more ? "Copy more of each \(noun(p)) into \(named(tracker))?" : copyTitle(p, tracker),
                                  lines: lines)
    }

    /// "distance, moving time and elevation gain": columns by their labels.
    static func columns(_ keys: [String]) -> String {
        list(keys.compactMap { key in Workout.fields.first { $0.key.rawValue == key }?.label.lowercased() })
    }

    /// The box for the days this device already shows, which are copied while
    /// the app is open (26 §4).
    public static func copyPast(_ p: HealthPreset, count n: Int, from: String, _ c: Context) -> HealthCardWords {
        HealthCardWords(title: "Also copy the \(pastCount(n, p, c.dates.locale)) already here",
                        description: "From \(day(from, c)). Left off, copying starts today. \(whileOpen("copied", n))")
    }

    public static func keepOnDevice(_ device: DeviceWord) -> String { "Keep on \(self.device(device))" }
    public static let copyThem = "Copy them"
    /// Origin `.scope`'s way out: copying keeps waiting.
    public static let notNow = "Not now"

    // MARK: The explainer (§4.5)

    public static let explainerTitle = "Apple Health asks next"
    public static let continueLabel = "Continue"
    public static let continueHint = "Opens Apple Health’s request"

    /// What a workout tracker's request asks for beyond an everyday type's.
    public struct WorkoutAsk: Sendable, Hashable {
        /// The workouts themselves; false when only a type a change added is new.
        public var workouts: Bool
        /// The added columns' keys, for origin `.scope`; else empty.
        public var columns: [String]
        public var heartRate: Bool
        public var route: Bool
        /// Where its copies go, when it copies.
        public var scope: HealthCopyScope?
        public var parts: PartsHere

        public init(workouts: Bool, columns: [String] = [], heartRate: Bool, route: Bool, scope: HealthCopyScope? = nil,
                    parts: PartsHere = .writable) {
            self.workouts = workouts
            self.columns = columns
            self.heartRate = heartRate
            self.route = route
            self.scope = scope
            self.parts = parts
        }
    }

    /// What is said before Apple's sheet, a line at a time. `trackers` are the
    /// trackers' names, one but in first run. The view adds
    /// `SpaceCopy.notEncrypted` after the line that names a space.
    public static func explainer(_ ps: [HealthPreset], trackers: [String], read: Bool, save: Bool,
                                 where destination: HealthWhere, repo: HealthRepo, firstRun: Bool,
                                 workout: WorkoutAsk? = nil, _ c: Context) -> [HealthSentence] {
        guard let p = ps.first else { return [] }
        let tracker = trackers.first ?? "", here = device(c.device)
        var lines: [HealthSentence] = []
        // The first to ask is "It asks whether this app may", the rest "It also asks whether the app may".
        func ask(_ rest: String) {
            lines.append(HealthSentence((lines.isEmpty ? "It asks whether this app may " : "It also asks whether the app may ") + rest))
        }
        if read, let workout {
            if workout.workouts {
                ask("read your \(plural(p)). The app reads them only to fill in \(named(tracker)).")
            } else if !workout.columns.isEmpty {
                ask("read the \(columns(workout.columns)) of your \(plural(p)).")
            }
            if workout.heartRate { ask("read your heart rate during workouts. That stays on \(here).") }
            if workout.route {
                ask("read your workout routes. The app keeps only a simplified line, never the full track.")
            }
        } else if read, firstRun, ps.count > 1 {
            ask("read your \(list(ps.map(plural))). The app reads them only to fill in those trackers.")
        } else if read {
            ask("read your \(plural(p)). The app reads \(pronoun(p)) only to fill in \(named(tracker)).")
        }
        if save { ask("save what you log in \(named(tracker)).") }
        if read {
            lines.append(HealthSentence("It may then ask how much history to share. The tracker fills in only as far back as you allow."))
            lines.append(whereLine(p, tracker, destination, repo, workout, c))
        }
        lines.append(HealthSentence("You can change what the app does in \(firstRun ? "each" : "the") tracker’s settings, and what Apple Health allows in \(settingsPath)."))
        return lines
    }

    private static func whereLine(_ p: HealthPreset, _ tracker: String, _ destination: HealthWhere, _ repo: HealthRepo,
                                  _ workout: WorkoutAsk?, _ c: Context) -> HealthSentence {
        guard destination == .tracker else { return HealthSentence("What the app reads stays on \(device(c.device)).") }
        let copied = "\(each(p, start: true)) is copied into \(named(tracker))"
        if repo.isSpace { return HealthSentence("\(copied), in its private space.", namesSpace: true) }
        guard let scope = workout?.scope, workout?.parts == .writable, namesPart(scope) else {
            return HealthSentence("\(copied) as public data.")
        }
        return HealthSentence("\(copied) as public data. Some of it goes to your private space.", namesSpace: true)
    }

    // MARK: The outcome (§4.7)

    private static let unavailableTitle = "Apple Health isn’t available"
    public static let didNotAnswer = "Apple Health didn’t answer"

    public static func cannotUse(_ device: DeviceWord) -> String { "\(deviceStart(device)) can’t use Apple Health." }

    public static func outcomeTitle(_ outcome: HealthOutcome, name tracker: String, takeOver: Bool,
                                    _ device: DeviceWord) -> String {
        switch outcome {
        case .linked: "\(start(tracker)) uses Apple Health" + (takeOver ? " on \(self.device(device))" : "")
        case .restricted, .unavailable: unavailableTitle
        case .failed: didNotAnswer
        }
    }

    /// nil once it is linked: rows and notes say the rest.
    public static func outcomeMessage(_ outcome: HealthOutcome, name tracker: String, _ device: DeviceWord) -> String? {
        switch outcome {
        case .linked: nil
        case .restricted: "Apple Health is restricted on \(self.device(device)), so \(named(tracker)) can’t use it."
        case .unavailable: cannotUse(device)
        case .failed: "Nothing changed. Try again."
        }
    }

    public static let tryAgain = "Try again"
    public static let done = "Done"

    /// The first figure's row: today's, or a workout tracker's latest one.
    public static func figureTitle(_ p: HealthPreset) -> String { p.sport == nil ? "Today" : "Latest \(noun(p))" }
    public static let lastDays = "Last 7 days"

    /// It reads and shows nothing. Apple Health never says whether that is a
    /// refusal, so this doesn't either.
    public static func nothingYet(_ p: HealthPreset) -> String {
        p.sport == nil
            ? "Nothing from Apple Health yet. If you expected some, check that this app may read \(plural(p)) in \(settingsPath)."
            : "No \(plural(p)) from Apple Health yet. If one from today is missing, check that this app may read workouts in \(settingsPath)."
    }

    /// `from`: the first local day it shares.
    public static func limited(_ p: HealthPreset, from: String, _ c: Context) -> String {
        "Apple Health shares your \(plural(p)) from \(day(from, c)), so earlier days stay blank. To share more, change it in \(settingsPath)."
    }

    /// Under `savesRow` · "Not allowed", once it is linked.
    public static func savingRefused(_ p: HealthPreset, reads: Bool) -> String {
        saveNotAllowed(p) + (reads ? " It only fills in from there for now." : " What you log stays in the tracker.")
    }

    static func saveNotAllowed(_ p: HealthPreset) -> String {
        "Apple Health doesn’t allow saving \(plural(p)). To allow it, go to \(settingsPath)."
    }

    public static func savingValue(_ saving: SavingState) -> String {
        switch saving {
        case .off, .locked: "Off"
        case .on: "On"
        case .notAllowed: "Not allowed"
        }
    }

    /// The row while it copies, on the outcome.
    public static func copyingRow(_ p: HealthPreset) -> HealthRowWords {
        HealthRowWords(figuresTitle(p), "Copied in from today")
    }

    /// "Its figures", or a workout tracker's "Its runs".
    static func figuresTitle(_ p: HealthPreset) -> String { p.sport == nil ? "Its figures" : "Its \(plural(p))" }

    // MARK: Toasts (§5.3)

    /// A change that turned nothing off and asked nothing.
    public static let savedToast = "Saved."

    public static func stoppedToast(_ stops: [HealthStop], name tracker: String, _ device: DeviceWord) -> String {
        stops.map { stop in
            switch stop {
            case .all: "\(start(tracker)) no longer uses Apple Health."
            case .reading: "\(start(tracker)) no longer fills in from Apple Health."
            case .saving: "\(start(tracker)) no longer saves to Apple Health."
            case .copying: "Its figures stay on \(self.device(device)) from now on."
            }
        }.joined(separator: " ")
    }

    /// Added when the copied entries were deleted.
    public static func deletedEntries(_ n: Int, sport: String?, locale: Locale) -> String {
        " Deleted \(sport.map { workouts(n, $0, locale) } ?? entries(n, locale))."
    }

    /// Added once the samples the app saved are gone.
    public static func removedSamples(_ n: Int, locale: Locale) -> String {
        " Removed \(number(n, locale)) from Apple Health."
    }

    /// Some went and some didn't (Stop everything, over several trackers).
    public static func removedSome(_ n: Int, locale: Locale) -> String {
        "Removed \(number(n, locale)) from Apple Health, but couldn’t remove the rest. You can remove it in Apple Health."
    }

    public static let removeFailed = "Couldn’t remove what it saved to Apple Health. You can remove it in Apple Health."

    /// The consent couldn't be kept on this device, so nothing was turned on (§9.5).
    public static func notKept(_ device: DeviceWord) -> String {
        "Couldn’t save that on \(self.device(device)). Try again."
    }

    // MARK: Logging into Apple Health (20 §7.2)

    /// A day can't be made less than what other apps have in it.
    public static func holdsMore(_ tracker: String) -> String {
        "Apple Health already has more than that from other apps, so \(named(tracker)) stays as it is."
    }

    public static let notSaved = "Couldn’t save that to Apple Health. Try again."

    static func entries(_ n: Int, _ locale: Locale) -> String { count(n, "entry", "entries", locale) }

    /// "12 runs", "1 ride" (09 `workout.countWords`).
    static func workouts(_ n: Int, _ sport: String, _ locale: Locale) -> String {
        Workout.countWords(Double(n), Workout.sportEntry(sport), locale: locale)
    }
}
