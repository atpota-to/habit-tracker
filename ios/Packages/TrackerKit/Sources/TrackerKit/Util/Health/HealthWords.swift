import Foundation

// Every sentence the Apple Health opt-in shows (25 §2 to §8), so a view
// never composes copy and the tests can read all of it (25 §2.4, §9.4,
// §9.6 W1 to W13).
//
// One function or constant per row of 25's copy tables, in the spec's
// order. The rules of 25 §2.4 hold for every string: sentence case, no
// exclamation mark, no dash, curly apostrophes, `Apple Health` and never
// the framework's name, and "private" only in "private space".
// `SpaceCopy.notEncrypted` is never produced here: a view appends the one
// shared sentence wherever 25 puts it beside a space.
//
// A placeholder for the tracker is its name as the person wrote it (`{Water}`),
// `This tracker` where it has none. A placeholder for the data is the
// preset's noun (`{water}`; `noun`, `dataName`). A day is a local day key,
// written by `Context.dates` (`{12 Oct}` is `.dayMonthShort`, `{1 November}`
// `.dayMonthLong`). A function that names the device, a day or spaces
// takes a `Context`; the rest take only what they say.
//
// The web has no such feature, so nothing here follows a JS file.

public enum HealthWords {
    /// What a sentence needs beyond its own arguments: the device it is
    /// read on, how days are written, and whether this device's account
    /// can use spaces (25 §6's second fact).
    ///
    /// Not `Hashable`: `DateWords` is not.
    public struct Context: Sendable {
        public var device: DeviceWord
        public var dates: DateWords
        public var spaces: Bool

        public init(device: DeviceWord, dates: DateWords, spaces: Bool) {
            self.device = device
            self.dates = dates
            self.spaces = spaces
        }
    }

    /// A choice card or a checkbox: its title and the line under it.
    public struct Card: Sendable, Hashable {
        public var title: String
        public var description: String

        public init(title: String, description: String) {
            self.title = title
            self.description = description
        }
    }

    /// A read row: `Saves to Apple Health` · `On`.
    public struct Row: Sendable, Hashable {
        public var label: String
        public var value: String

        public init(label: String, value: String) {
            self.label = label
            self.value = value
        }

        /// The row as one VoiceOver element (25 §8): `Saves to Apple
        /// Health, Not allowed`.
        public var accessibilityLabel: String { label + ", " + value }
    }

    /// A sheet's or a state's title and message. 25 §9.4's sketch returns
    /// a tuple; a tuple is not `Hashable` (00 §6.4 pitfall 6).
    public struct TitleAndMessage: Sendable, Hashable {
        public var title: String
        public var message: String

        public init(title: String, message: String) {
            self.title = title
            self.message = message
        }
    }

    /// What a stop turns off (25 §4.3, §5.3), which picks its title,
    /// message, button and toast.
    public enum Stopping: String, Sendable, Hashable, CaseIterable {
        /// Reading and saving: the link goes.
        case all
        /// Reading: it is logged by hand from now on.
        case reading
        /// Saving to Apple Health.
        case saving
        /// Copying into the tracker: new figures stay on this device.
        case copying
        /// Saving and copying, in one change that keeps reading: §4.3's
        /// two rows joined (Build corrections).
        case savingAndCopying
    }

    // MARK: - §2.4 The fixed words

    public static let name = "Apple Health"

    /// The version of the consent sentences. A copy consent records it, and
    /// the gate holds one given under an older version (`HealthFlags`).
    /// Bump it when a consent sentence changes meaning (25 §9.5).
    public static let consentVersion = 1

    /// `this iPhone` / `this iPad`.
    public static func device(_ device: DeviceWord) -> String {
        switch device {
        case .iPhone: "this iPhone"
        case .iPad: "this iPad"
        }
    }

    /// Where Apple Health's permission is changed. Unverified on iOS 27's
    /// labels (25 §12 item 1): change it here only.
    public static let settingsPath = "Settings › Privacy & Security › Health"

    /// The same in the Apple Health app (iPhone User Guide, iOS 27).
    public static let healthAppPath = "in Apple Health, " + healthAppSteps

    // MARK: - §2.2 Where its figures go

    public static let defaultBadge = "Default"

    /// The device card's title, and every row that says the figures stay
    /// here: `Only on this iPhone`.
    public static func onlyHere(_ c: Context) -> String {
        "Only on " + device(c.device)
    }

    public static func deviceCard(_ c: Context) -> Card {
        Card(title: onlyHere(c), description: "The app shows them here and never sends them anywhere.")
    }

    /// The copy card's title, and the review line's figures part.
    public static let copiedIntoTracker = "Copied into the tracker"

    /// The copy card's description, for the tracker's repo (W1, W2). For a
    /// space the view appends `SpaceCopy.notEncrypted`.
    public static func copyCard(_ p: HealthPreset, repo: HealthRepo) -> String {
        switch repo {
        case .publicRepo:
            each(p) + " becomes an entry in the tracker. Entries are public data, kept off your profile and the feed."
        case .personalSpace, .groupSpace:
            each(p) + " becomes an entry in the tracker, in its private space."
        }
    }

    /// Both cards: the device's, then the copy card for the tracker's repo.
    public static func whereCards(_ p: HealthPreset, repo: HealthRepo, _ c: Context) -> [Card] {
        [deviceCard(c), Card(title: copiedIntoTracker, description: copyCard(p, repo: repo))]
    }

    // MARK: - §2.5 The presets

    public static func presetTitle(_ p: HealthPreset) -> String { words(p).title }

    public static func presetDescription(_ p: HealthPreset) -> String { words(p).description }

    /// A preset's card in the picker and in *What it uses*.
    public static func presetCard(_ p: HealthPreset) -> Card {
        Card(title: presetTitle(p), description: presetDescription(p))
    }

    /// 25 §2.5's "Noun in sentences": what `each` reads before it
    /// (`each workout`, `each day’s steps`).
    public static func noun(_ p: HealthPreset) -> String { words(p).noun }

    /// The data in every other sentence (`read your workouts`, `Reads
    /// water`): the noun, and an event preset's in the plural, since one
    /// workout is not what a tracker reads.
    public static func dataName(_ p: HealthPreset) -> String { words(p).plural ?? words(p).noun }

    /// The line under *Save what you log here to Apple Health*, or nil for
    /// a preset the person may not save (25 §2.5's empty and `never` cells).
    public static func saveLine(_ p: HealthPreset) -> String? { words(p).saveLine }

    /// A group's heading in the picker.
    public static func groupHeading(_ g: HealthPresetGroup, _ c: Context) -> String {
        switch g {
        case .activity: "Activity"
        case .body: "Body"
        case .sleepAndMindfulness: "Sleep and mindfulness"
        case .workouts: "Workouts"
        case .foodAndDrink: "Food and drink"
        case .selfCare: "Self care"
        case .keptHere: "Kept on " + device(c.device) + " only"
        }
    }

    /// The line under the last heading, once.
    public static let keptHereNote = "The app never sends these anywhere or saves them to Apple Health."

    // MARK: - §3.1 First run

    public static let firstRunTitle = "Fill some in from Apple Health?"
    public static let firstRunLede = "Optional. You can change it any time."
    /// The checkbox list's legend, hidden.
    public static let firstRunLegend = "From Apple Health"

    /// A pick's row: the pick's own name (`Meditation`) over its preset's
    /// description.
    public static func firstRunRow(_ p: HealthPreset, pick: String) -> Card {
        Card(title: pick, description: presetDescription(p))
    }

    /// Once, while any row is on.
    public static let firstRunNote = "These fill in by themselves, so no check-in asks for them."

    /// The step's privacy sentence (`PrivacyNote(kind: .device)`).
    public static func firstRunPrivacy(_ c: Context) -> String {
        "What Apple Health fills in stays on " + device(c.device) + "."
    }

    /// The foot's status: `2 from Apple Health`, `None from Apple Health`.
    public static func firstRunStatus(ticked: Int) -> String {
        ticked > 0 ? "\(ticked) from Apple Health" : "None from Apple Health"
    }

    /// The setup step's line for the picks that fill in from Apple Health
    /// and so stay on Trackers (`FirstRun.joinSentence`, 25 §3.1, §11.5).
    /// `""` for none.
    public static func firstRunJoin(_ picks: [String]) -> String {
        let named = picks.filter { !$0.isEmpty }
        guard !named.isEmpty else { return "" }
        return named.count == 1
            ? listWords(named) + " fills in from Apple Health, so it stays on Trackers."
            : listWords(named) + " fill in from Apple Health, so they stay on Trackers."
    }

    // MARK: - §3.2 New tracker

    /// Step 1's card under *From another app*.
    public static let newTrackerCard = Card(title: "From Apple Health", description: "Fills in from steps, sleep, workouts and more")

    /// Step 2's radio group.
    public static let whatItReadsLegend = "What it reads"

    /// The note under `Name` for a sensitive preset, outside a space.
    public static func sensitiveNameNote(_ c: Context) -> String {
        "Its name and how it’s set up are public data. Only what Apple Health fills in stays on " + device(c.device) + "."
    }

    /// The save checkbox with the preset's save line, or nil for a preset
    /// the person may not save (§3.2, §4.2 item 3).
    public static func saveCheckbox(_ p: HealthPreset) -> Card? {
        saveLine(p).map { Card(title: saveTitle, description: $0) }
    }

    public static let saveTitle = "Save what you log here to Apple Health"

    public static let unitLabel = "Unit"

    /// The read row for a unit with no choice: `Unit` · `steps`.
    public static func unitRow(_ unit: String) -> Row {
        Row(label: unitLabel, value: unit)
    }

    /// The lock under the unit (§3.2), and under the unit and precision of
    /// the tracker's settings (§5.1).
    public static let fixedWhileFilling = "Fixed while it fills in from Apple Health."

    /// Step 2's blocker with no preset picked.
    public static let pickBlocker = "Pick what it reads to continue"

    /// Step 4's check-in choice, blocked.
    public static let checkinBlocked = "It fills in from Apple Health, so a check-in doesn’t ask for it."

    public static let whereLegend = "Where its figures go"

    /// The read row in place of the cards for a sensitive preset.
    public static func sensitiveWhereRow(_ c: Context) -> Row {
        Row(label: whereLegend, value: onlyHere(c))
    }

    /// Its lock.
    public static func sensitiveWhereLock(_ p: HealthPreset) -> String {
        "Fixed for " + dataName(p) + ". The app never sends it anywhere."
    }

    /// The toast after Create: it fills in here, or its figures are copied.
    public static func readyToast(tracker: String, copying: Bool, _ c: Context) -> String {
        copying
            ? named(tracker) + " is ready. Its figures from Apple Health are copied in each day."
            : named(tracker) + " is ready. It fills in from Apple Health on " + device(c.device) + "."
    }

    /// The toast after Create where Apple Health is restricted.
    public static func readyRestrictedToast(tracker: String, _ c: Context) -> String {
        named(tracker) + " is ready to log by hand. Apple Health is restricted on " + device(c.device) + "."
    }

    /// The toast after Create with both boxes on and saving refused.
    public static func readySavingRefusedToast(tracker: String) -> String {
        named(tracker) + " is ready. Apple Health didn’t allow saving, so it only fills in from there."
    }

    /// The preview rail's tile before Create.
    public static let previewTile = "Fills in from Apple Health once it’s made"

    // MARK: - §3.4 Settings and You

    /// The `appleHealth` row's value: `Not used`, `1 tracker`, `3 trackers`,
    /// and nil while the store is not ready. `HealthReview.settingsValue`
    /// gives it (W10).
    public static func settingsValue(linkedCount: Int?) -> String? {
        guard let linkedCount else { return nil }
        return linkedCount > 0 ? JSFormat.pluralize(linkedCount, "tracker") : notUsed
    }

    public static let notUsed = "Not used"

    // MARK: - §3.5 A challenge's Join sheet

    /// Appended to a device-only tracker's card description, with its
    /// leading space.
    public static func joinSuffix(_ c: Context) -> String {
        " Its figures from Apple Health stay on " + device(c.device) + ", so they count only once you copy them in."
    }

    /// The card's checkbox: `Copy my steps into Steps`, and what it agrees
    /// to from `from`, the day copying would start.
    public static func joinCheckbox(_ p: HealthPreset, tracker: String, from: String, isGroup: Bool, _ c: Context) -> Card {
        let start = each(p) + " from " + day(from, .dayMonthLong, c)
        return Card(
            title: "Copy my " + dataName(p) + " into " + named(tracker, start: false),
            description: isGroup ? start + " goes into the group’s space." : start + " becomes public data, like an unlisted link.")
    }

    /// The foot's reason while the card is chosen and its box unticked.
    public static func joinBlocker(_ p: HealthPreset, tracker: String) -> String {
        "Tick “Copy my " + dataName(p) + "” to count " + named(tracker, start: false) + ", or pick a new tracker."
    }

    /// A tracker another device syncs, or one on a device with no Apple
    /// Health: disabled.
    public static let joinElsewhere = "It fills in from Apple Health on another device. Join from there, or pick a new tracker."

    /// A tracker Apple Health would ask about again: disabled.
    public static func joinNeedsAccess(tracker: String, _ c: Context) -> String {
        "Apple Health needs to ask " + device(c.device) + " again. Do that in " + possessive(tracker)
            + " settings, or pick a new tracker."
    }

    /// A sensitive preset's tracker: disabled.
    public static func joinSensitive(_ c: Context) -> String {
        "Its figures from Apple Health never leave " + device(c.device) + ", so it can’t count."
    }

    // MARK: - §3.6 Siri, Shortcuts, widgets

    /// The refusal for a hand entry on a tracker that fills in from Apple
    /// Health: 12's `refusalFor` sentence with Apple Health as its source,
    /// one sentence for the log sheet, intents and Siri.
    public static func logsItself(tracker: String) -> String {
        named(tracker) + " logs itself from Apple Health, so there’s nothing to log by hand."
    }

    /// An intent's dialog for a sensitive link's tracker.
    public static func onlyInApp(tracker: String) -> String {
        named(tracker) + " shows its figures only in the app."
    }

    // MARK: - §3.7 A second device

    /// The row of a link this device does not sync: `On another device`,
    /// or `On an iPhone or iPad` where this device has no Apple Health.
    public static func elsewhereRow(available: Bool) -> Row {
        Row(label: name, value: available ? "On another device" : "On an iPhone or iPad")
    }

    public static let elsewhereDeviceOnlyNote = "Its figures from Apple Health show only on that device."
    public static let elsewhereCopyingNote = "Its figures are copied in from another device."
    public static let elsewhereSavingNote = "What you log here goes into Apple Health from that device."

    /// The notes under that row for a link: where its figures are, then
    /// whether it saves.
    public static func elsewhereNotes(_ s: HealthLinkSummary) -> [String] {
        var notes: [String] = []
        switch s.figures {
        case .notApplicable: break
        case .device: notes.append(elsewhereDeviceOnlyNote)
        case .copied, .copiedElsewhere: notes.append(elsewhereCopyingNote)
        }
        if s.save { notes.append(elsewhereSavingNote) }
        return notes
    }

    /// The take-over action, and the link sheet's take-over title.
    public static func useHere(_ c: Context) -> String {
        "Use Apple Health on " + device(c.device)
    }

    // MARK: - §4.2 Choose

    /// `Apple Health for Water`; `Apple Health for this tracker` when it
    /// has no name. A take-over's title is `useHere`.
    public static func chooseTitle(tracker: String) -> String {
        "Apple Health for " + named(tracker, start: false)
    }

    public static let whatItUsesLegend = "What it uses"

    /// The read row once copied entries exist.
    public static func whatItUsesRow(_ p: HealthPreset) -> Row {
        Row(label: whatItUsesLegend, value: presetTitle(p))
    }

    public static let whatItUsesLock = "Fixed once figures are copied in."

    public static let fillTitle = "Fill it in from Apple Health"

    /// The *Fill it in* checkbox. `saving`: the save box is on, so the
    /// person goes on logging it. `hasManualEntries`: days logged by hand
    /// keep their entries.
    public static func fillCheckbox(_ p: HealthPreset, saving: Bool, hasManualEntries: Bool) -> Card {
        var description: String
        if p.isEvent {
            description = "Each " + noun(p) + " in Apple Health shows here, from every app and device that adds it."
        } else if saving {
            description = each(p) + " comes from Apple Health, from every app and device that adds it."
        } else {
            description = each(p) + " comes from Apple Health, from every app and device that adds it, and you stop logging it by hand."
        }
        if hasManualEntries { description += " Days you logged by hand keep their entries." }
        return Card(title: fillTitle, description: description)
    }

    /// The read row in place of the save box for a sensitive preset.
    public static let sensitiveSaveRow = Row(label: savesLabel, value: "Off")

    /// Its lock.
    public static func sensitiveSaveLock(_ p: HealthPreset) -> String {
        "Not for " + dataName(p) + ". Log it in Apple Health, and it shows here."
    }

    /// The note, once, with both boxes on.
    public static func bothNote(_ p: HealthPreset, where destination: HealthWhere, _ c: Context) -> String {
        switch (p.isEvent, destination) {
        case (false, .device):
            "What you log here goes into Apple Health. The day shows Apple Health’s total, on " + device(c.device)
                + " only, so none of it goes into your account."
        case (false, .tracker):
            "What you log here goes into Apple Health. The day shows Apple Health’s total, and that total is copied into the tracker."
        case (true, .device):
            "What you time here is saved in the tracker and in Apple Health. Sessions other apps add show on " + device(c.device) + " only."
        case (true, .tracker):
            "What you time here is saved in the tracker and in Apple Health. Sessions other apps add are copied in too."
        }
    }

    /// Take-over shows the record's choices as read rows: what it fills in
    /// from, whether it saves, and where its figures are.
    public static func takeOverRows(_ s: HealthLinkSummary, _ c: Context) -> [Row] {
        var rows = [fillsInRow(s), savesRow(s.save ? .on : .off)]
        if let figures = figuresRow(s.figures, c) { rows.append(figures) }
        return rows
    }

    public static let changeIt = "Change it"
    public static let cancel = "Cancel"
    public static let next = "Next"

    /// Next with both boxes off.
    public static let chooseAtLeastOne = "Choose at least one to continue"
    /// Next with the choice as it was (settings).
    public static let nothingChanged = "Nothing has changed"

    // MARK: - §4.3 Stop confirmations

    /// The stop step's title and message. `figuresLeave`: the tracker read
    /// figures that stayed on this device and stops reading, so they leave
    /// it (ignored for saving and copying, which keep reading).
    public static func stopConfirm(_ stopping: Stopping, _ p: HealthPreset, tracker: String, figuresLeave: Bool,
                                   _ c: Context) -> TitleAndMessage {
        let leave = " The figures it showed from Apple Health leave the tracker, since they were never in your account. Apple Health keeps them."
        switch stopping {
        case .all:
            return TitleAndMessage(
                title: "Stop using Apple Health for " + named(tracker, start: false) + "?",
                message: "It stops filling in from Apple Health and stops saving to it. You log it by hand from now on."
                    + (figuresLeave ? leave : ""))
        case .reading:
            return TitleAndMessage(
                title: "Stop filling in " + named(tracker, start: false) + " from Apple Health?",
                message: "You log it by hand from now on." + (figuresLeave ? leave : ""))
        case .saving:
            return TitleAndMessage(title: "Stop saving " + named(tracker, start: false) + " to Apple Health?", message: savingStops)
        case .copying:
            return TitleAndMessage(title: keepHereTitle(p, start: true, c) + "?", message: copyingStops(tracker: tracker, c))
        case .savingAndCopying:
            return TitleAndMessage(
                title: "Stop saving " + named(tracker, start: false) + " to Apple Health, and " + keepHereTitle(p, start: false, c) + "?",
                message: savingStops + " " + copyingStops(tracker: tracker, c))
        }
    }

    /// `Keep water on this iPhone from now on`, the copying row's title
    /// (`keep` after `and`).
    private static func keepHereTitle(_ p: HealthPreset, start: Bool, _ c: Context) -> String {
        (start ? "Keep " : "keep ") + dataName(p) + " on " + device(c.device) + " from now on"
    }

    private static let savingStops = "What you log from now on stays in the tracker only."

    private static func copyingStops(tracker: String, _ c: Context) -> String {
        "New figures stop being copied into " + named(tracker, start: false) + ". They show on " + device(c.device) + " only."
    }

    /// The legend of the copied entries' radio group: `The 214 entries it
    /// copied`.
    public static func copiedLegend(count: Int) -> String {
        "The " + entries(count) + " it copied"
    }

    /// The radio's first choice, chosen by default.
    public static let keepCopied = Card(title: "Keep them", description: "They stay in your account as they are.")
    public static let deleteCopied = Card(
        title: "Delete them", description: "They leave your account. Apps that already read them may keep a copy.")

    /// The checkbox for the samples this app saved, off. `count` nil: the
    /// count could not be read. `allowed` false: Apple Health no longer
    /// lets the app change them, and the box is disabled.
    public static func removeSavedCheckbox(count: Int?, allowed: Bool) -> Card {
        let title = count.map { "Also remove the " + entries($0) + " this app saved to Apple Health" }
            ?? "Also remove the entries this app saved to Apple Health"
        return Card(
            title: title,
            description: allowed
                ? "Left off, they stay in Apple Health."
                : "Apple Health no longer lets this app change them. You can remove them in Apple Health.")
    }

    public static let keepUsingIt = "Keep using it"

    /// The stop step's primary button.
    public static func stopButton(_ stopping: Stopping) -> String {
        switch stopping {
        case .all: "Stop"
        case .reading: "Stop filling in"
        case .saving: "Stop saving"
        case .copying: "Stop copying"
        case .savingAndCopying: "Stop saving and copying"
        }
    }

    // MARK: - §4.4 Copy confirmation

    /// The copy step's title and message (W3). `groupName` names a group's
    /// space; `takeOver`: the tracker already copies from another device.
    public static func copyConfirm(_ p: HealthPreset, tracker: String, repo: HealthRepo, groupName: String?, takeOver: Bool,
                                   _ c: Context) -> TitleAndMessage {
        let target = named(tracker, start: false)
        let message: String
        if takeOver {
            let sentence = possessive(tracker, start: true) + " figures are copied into your account from another device. From now on "
                + device(c.device) + " copies them too."
            message = repo == .publicRepo ? sentence + " " + publicEntries : sentence
        } else {
            let start = "From today, " + each(p, start: false) + " from Apple Health becomes an entry in " + target
            switch repo {
            case .publicRepo: message = start + ". " + publicEntries
            case .personalSpace: message = start + ", in your private space."
            case .groupSpace: message = start + ", in the " + groupSpaceName(groupName) + " space."
            }
        }
        return TitleAndMessage(title: "Copy your " + dataName(p) + " into " + target + "?", message: message)
    }

    /// The privacy note of a space, before the not-encrypted sentence the
    /// view appends. nil for the public repo, whose message is its
    /// sentence.
    public static func copyPrivacyNote(repo: HealthRepo) -> String? {
        switch repo {
        case .publicRepo: nil
        case .personalSpace: "Only you can ask for it."
        case .groupSpace: "Only the group’s members can ask for it."
        }
    }

    /// The checkbox to copy the days this device already shows, off:
    /// `count` days (sessions, for an event preset) from the day `from`.
    public static func copyPastCheckbox(_ p: HealthPreset, count: Int, from: String, _ c: Context) -> Card {
        let what = p.isEvent ? JSFormat.pluralize(count, "session") : JSFormat.pluralize(count, "day")
        return Card(
            title: "Also copy the " + what + " already here",
            description: "From " + day(from, .dayMonthShort, c) + ". Left off, copying starts today.")
    }

    public static func keepOnDevice(_ c: Context) -> String {
        "Keep on " + device(c.device)
    }

    public static let copyThem = "Copy them"

    // MARK: - §4.5 The explainer

    public static let explainerTitle = "Apple Health asks next"

    /// The explainer's lines, in order, each only where it applies (W4).
    /// `ps` are the presets it asks about and `trackers` their trackers'
    /// names; several (first run) read as a list. `read` and `save` are
    /// what this change asks for; `destination` and `repo` say where the
    /// figures go. For a copy into a space the view appends
    /// `SpaceCopy.notEncrypted` after the line that ends `private space.`
    public static func explainer(_ ps: [HealthPreset], trackers: [String], read: Bool, save: Bool, where destination: HealthWhere,
                                 repo: HealthRepo, firstRun: Bool, _ c: Context) -> [String] {
        let tracker = named(trackers.first ?? "", start: false)
        var lines: [String] = []
        if read, let first = ps.first {
            lines.append(ps.count > 1
                ? "It asks whether this app may read your " + listWords(ps.map(dataName)) + ". The app reads them only to fill in those trackers."
                : "It asks whether this app may read your " + dataName(first) + ". The app reads it only to fill in " + tracker + ".")
        }
        if save {
            lines.append(read
                ? "It also asks whether the app may save what you log in " + tracker + "."
                : "It asks whether this app may save what you log in " + tracker + ".")
        }
        if read {
            lines.append("It may then ask how much history to share. The tracker fills in only as far back as you allow.")
            if destination == .device || ps.isEmpty {
                lines.append("What the app reads stays on " + device(c.device) + ".")
            } else if let first = ps.first {
                lines.append(repo == .publicRepo
                    ? each(first) + " is copied into " + tracker + " as public data."
                    : each(first) + " is copied into " + tracker + ", in its private space.")
            }
        }
        lines.append("You can change what the app does in " + (firstRun ? "each tracker’s settings" : "the tracker’s settings")
            + ", and what Apple Health allows in " + settingsPath + ".")
        return lines
    }

    public static let continueButton = "Continue"
    /// `Continue`'s accessibility hint.
    public static let continueHint = "Opens Apple Health’s request"

    // MARK: - §4.7 Outcome

    /// The outcome's title, which is also announced: `Water uses Apple
    /// Health` (`… on this iPhone` after a take-over).
    public static func outcomeTitle(tracker: String, takeOver: Bool, _ c: Context) -> String {
        named(tracker) + " uses Apple Health" + (takeOver ? " on " + device(c.device) : "")
    }

    /// The first figure after the sheet: `Today` · `1,250 mL`, as the
    /// caller formats it.
    public static func todayRow(_ figure: String) -> Row {
        Row(label: "Today", value: figure)
    }

    /// The `MiniBars` label.
    public static let lastSevenDays = "Last 7 days"

    /// A link that reads and has nothing yet: refused and empty look the
    /// same (W5). Also under a tracker page's head (§7).
    public static func nothingYet(_ p: HealthPreset) -> String {
        "Nothing from Apple Health yet. If you expected some, check that this app may read " + dataName(p) + " in "
            + settingsPath + "."
    }

    /// A limited history window from the day `from` (W6).
    public static func limited(_ p: HealthPreset, from: String, _ c: Context) -> String {
        "Apple Health shares your " + dataName(p) + " from " + day(from, .dayMonthShort, c)
            + ", so earlier days stay blank. To share more, change it in " + settingsPath + "."
    }

    /// The note under `Saves to Apple Health` · `Not allowed` (§5.2).
    public static func notAllowed(_ p: HealthPreset) -> String {
        "Apple Health doesn’t allow saving " + dataName(p) + ". To allow it, go to " + settingsPath + "."
    }

    /// The outcome's note when saving was refused: `notAllowed`, then what
    /// the tracker still does. `alsoReads`: it fills in from Apple Health.
    public static func saveRefused(_ p: HealthPreset, alsoReads: Bool) -> String {
        notAllowed(p) + (alsoReads ? " It only fills in from there for now." : " What you log stays in the tracker.")
    }

    /// The outcome's row once copying is on.
    public static let copiedFromTodayRow = Row(label: figuresLabel, value: "Copied in from today")

    /// Restricted: nothing is written.
    public static func outcomeRestricted(tracker: String, _ c: Context) -> TitleAndMessage {
        TitleAndMessage(
            title: notAvailableTitle,
            message: "Apple Health is restricted on " + device(c.device) + ", so " + named(tracker, start: false) + " can’t use it.")
    }

    /// This device has no Apple Health: nothing is written.
    public static func outcomeUnavailable(_ c: Context) -> TitleAndMessage {
        TitleAndMessage(title: notAvailableTitle, message: capitalized(device(c.device)) + " can’t use Apple Health.")
    }

    /// The request failed: nothing is written, and `Try again` asks again.
    public static let outcomeFailed = TitleAndMessage(title: "Apple Health didn’t answer", message: "Nothing changed. Try again.")

    public static let tryAgain = "Try again"
    public static let done = "Done"

    /// The toast for a change that asked nothing and stopped nothing.
    public static let saved = "Saved."

    // MARK: - §5.1 and §5.2 A tracker's Apple Health section

    /// The section's title, and the rows of a tracker with no link.
    public static let sectionTitle = name

    /// *How it's logged* while it fills in, and its lock.
    public static let howLoggedValue = "Filled in from Apple Health"
    public static let howLoggedLock = "To log it by hand, stop it filling in from Apple Health."

    /// Not linked: `Apple Health` · `Not used`, and its action.
    public static let notUsedRow = Row(label: name, value: notUsed)
    public static let useAppleHealth = "Use Apple Health"

    public static let fillsInLabel = "Fills in from Apple Health"
    public static let savesLabel = "Saves to Apple Health"
    public static let figuresLabel = "Its figures"

    /// `Fills in from Apple Health` · `Water`, or `Off` for a link that
    /// only saves.
    public static func fillsInRow(_ s: HealthLinkSummary) -> Row {
        Row(label: fillsInLabel, value: s.read ? HealthPresets.preset(s.preset).map(presetTitle) ?? "On" : "Off")
    }

    /// `Saves to Apple Health` · `On` / `Off` / `Not allowed`. A locked
    /// row reads `Off`, with `sensitiveSaveLock` under it.
    public static func savesRow(_ saving: SavingState) -> Row {
        switch saving {
        case .on: Row(label: savesLabel, value: "On")
        case .off, .locked: Row(label: savesLabel, value: "Off")
        case .notAllowed: Row(label: savesLabel, value: "Not allowed")
        }
    }

    /// `Its figures` · `Only on this iPhone` / `Copied in since 12 Oct` /
    /// `Copied in from another device`. nil for a link that reads nothing.
    public static func figuresRow(_ figures: FiguresWhere, _ c: Context) -> Row? {
        switch figures {
        case .notApplicable: nil
        case .device: Row(label: figuresLabel, value: onlyHere(c))
        case .copied(let since): Row(label: figuresLabel, value: "Copied in since " + day(since, .dayMonthShort, c))
        case .copiedElsewhere: Row(label: figuresLabel, value: "Copied in from another device")
        }
    }

    /// A limited window: `History` · `From 21 Sep`.
    public static func historyRow(from: String, _ c: Context) -> Row {
        Row(label: "History", value: "From " + day(from, .dayMonthShort, c))
    }

    /// The note under the history row.
    public static let limitedNote = "Earlier days stay blank. To share more, go to " + settingsPath + "."

    /// Copied into the public repo (`PrivacyNote(kind: .offProfile)`).
    public static let copiedPublicNote = "Copied figures are public data, like an unlisted link."
    /// Copied into a space, before the not-encrypted sentence.
    public static let copiedSpaceNote = "Only members can ask for them."

    public static let stopUsing = "Stop using Apple Health"

    /// The record copies and this device holds no consent, or an older one.
    public static func heldNote(_ c: Context) -> String {
        "On " + device(c.device) + " they show here only."
    }

    public static func copyFromHereToo(_ c: Context) -> String {
        "Copy from " + device(c.device) + " too"
    }

    /// Apple Health would ask again: the row, its note and its action.
    public static let needsAccessRow = Row(label: name, value: "Needs to ask again")

    public static func needsAccessNote(tracker: String, _ c: Context) -> String {
        "Apple Health needs to ask " + device(c.device) + " again before " + named(tracker, start: false) + " can fill in here."
    }

    public static let useAgain = "Use Apple Health again"

    /// *Not linked, unit cannot map*'s note: `Apple Health counts water in
    /// mL or fl oz, not glasses. A new tracker from Apple Health can use
    /// it.` The units are those New tracker offers for the preset. nil
    /// where there is nothing to name: a preset with no unit, or a tracker
    /// with none. Nothing shows the row until the owner rules on which
    /// preset such a tracker is about (§12, *A tracker whose unit cannot
    /// map*); the words wait here for it.
    public static func unitCannotMap(_ p: HealthPreset, trackerUnit: String) -> String? {
        let units = (HealthMapping.row(p.id)?.units ?? []).filter(\.offered).map(\.unit)
        let theirs = JSText.trim(trackerUnit)
        guard !units.isEmpty, !theirs.isEmpty else { return nil }
        return "Apple Health counts " + noun(p) + " in " + orWords(units) + ", not " + theirs + ". A new tracker from Apple Health can use it."
    }

    /// Archived.
    public static let pausedRow = Row(label: name, value: "Paused while archived")

    // MARK: - §5.3 Stopping, and its toasts

    /// The toast after a stop, with what else went: `deleted` copied
    /// entries and `removed` samples, each only when more than none.
    public static func stopToast(_ stopping: Stopping, tracker: String, deleted: Int, removed: Int, _ c: Context) -> String {
        var toast: String
        switch stopping {
        case .all: toast = named(tracker) + " no longer uses Apple Health."
        case .reading: toast = named(tracker) + " no longer fills in from Apple Health."
        case .saving: toast = named(tracker) + " no longer saves to Apple Health."
        case .copying: toast = "Its figures stay on " + device(c.device) + " from now on."
        case .savingAndCopying:
            toast = named(tracker) + " no longer saves to Apple Health. Its figures stay on " + device(c.device) + " from now on."
        }
        if deleted > 0 { toast += " Deleted " + entries(deleted) + "." }
        if removed > 0 { toast += " Removed \(removed) from Apple Health." }
        return toast
    }

    /// The error toast when removing the saved samples failed.
    public static let removeFailedToast = "Couldn’t remove what it saved to Apple Health. You can remove it in Apple Health."

    // MARK: - §6 The Apple Health screen

    public static let reviewTitle = name

    /// No tracker uses Apple Health, and the action under it.
    public static let reviewEmpty = TitleAndMessage(
        title: "No tracker uses Apple Health",
        message: "A tracker can fill in from steps, sleep, workouts and more, or save what you log.")
    public static let newTrackerFromHealth = "New tracker from Apple Health"

    /// The two headings.
    public static func onThisDevice(_ c: Context) -> String {
        "On " + device(c.device)
    }

    public static let onOtherDevices = "On other devices"

    /// A row's swipe action; its accessibility action is `stopUsing`.
    public static let stopSwipe = "Stop"

    /// An other-device row's action, and its accessibility label.
    public static let useHereButton = "Use here"

    public static func useHereLabel(tracker: String, _ c: Context) -> String {
        "Use Apple Health for " + named(tracker, start: false) + " on " + device(c.device)
    }

    public static let allowsHeading = "What Apple Health allows"

    public static let allowsText = "Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in "
        + settingsPath + ", or in Apple Health: " + healthAppSteps + "."

    /// The disclosure's title.
    public static let howHeading = "How this app uses Apple Health"

    /// The disclosure's six facts. With spaces, the view appends
    /// `SpaceCopy.notEncrypted` after the second.
    public static func facts(_ c: Context) -> [String] {
        let here = device(c.device)
        return [
            "It reads only the types you link to a tracker, and only to fill that tracker in.",
            "What it reads stays on " + here + " unless you copy a tracker’s figures in. Copied figures are public data"
                + (c.spaces ? ", or stay in the tracker’s private space." : "."),
            "Reproductive health, state of mind, heart and blood pressure readings and alcohol never leave " + here + ".",
            "It saves to Apple Health only what you log, never a figure it worked out.",
            "It never uses Apple Health data for ads or marketing, never sells it, and shares it only as you choose here.",
            "It keeps nothing from Apple Health in iCloud.",
        ]
    }

    public static let stopEverythingButton = "Stop everything"

    /// *Stop everything*'s title and message, for `count` trackers.
    public static func stopEverything(count: Int) -> TitleAndMessage {
        let start = count == 1
            ? "1 tracker stops using Apple Health. If it filled in from Apple Health, it’s logged by hand from now on."
            : "All \(count) trackers stop using Apple Health. Those that filled in from it are logged by hand from now on."
        return TitleAndMessage(
            title: "Stop using Apple Health?",
            message: start + " What Apple Health allows this app stays as it is until you change it in " + settingsPath + ".")
    }

    /// The legend of its copied entries' radio group.
    public static func stopEverythingCopiedLegend(entries count: Int, trackers: Int) -> String {
        "The " + entries(count) + " copied into " + JSFormat.pluralize(trackers, "tracker")
    }

    public static let linkedElsewhereStays = "Anything linked only on another device stays linked there."

    /// The toast after it.
    public static let nothingUsesToast = "Nothing uses Apple Health now."

    /// A review row's subtitle (W7 to W9): what it reads, whether it
    /// saves, where its figures are, and a status, joined with ` · `.
    /// `here`: a row this device syncs; another device's row says `that
    /// device` for `this iPhone`. `status` adds `Needs to ask again`,
    /// `Saving not allowed` or `Paused while archived`; any other reason
    /// adds nothing.
    public static func reviewLine(_ s: HealthLinkSummary, status: HoldReason?, here: Bool, _ c: Context) -> String {
        var parts: [String] = []
        let reads = s.read ? HealthPresets.preset(s.preset).map { "Reads " + dataName($0) } ?? "Reads from Apple Health" : nil
        switch (reads, s.save) {
        case (let reads?, true): parts.append(reads + ", saves what you log")
        case (let reads?, false): parts.append(reads)
        case (nil, true): parts.append("Saves what you log")
        case (nil, false): break
        }
        switch s.figures {
        case .notApplicable: break
        case .device: parts.append(here ? onlyHere(c) : "Only on that device")
        case .copied: parts.append(copiedIntoTracker)
        case .copiedElsewhere: parts.append("Copied in from another device")
        }
        switch status {
        case .needsAccess: parts.append("Needs to ask again")
        case .notAllowed: parts.append("Saving not allowed")
        case .archived: parts.append("Paused while archived")
        default: break
        }
        return parts.joined(separator: " · ")
    }

    /// A review row as VoiceOver reads it (§8): `Water, Reads water, saves
    /// what you log · Only on this iPhone`.
    public static func reviewRowLabel(tracker: String, line: String) -> String {
        named(tracker) + ", " + line
    }

    // MARK: - §7 Every other surface

    /// The tracker page's about rows: `Counts` · `Apple Health · Steps`.
    public static func aboutCountsRow(_ p: HealthPreset) -> Row {
        Row(label: "Counts", value: name + " · " + presetTitle(p))
    }

    /// `Its figures` · `On this iPhone only` / `Copied in` / `On another
    /// device`. `here`: this device syncs the tracker. nil for a link
    /// that reads nothing.
    public static func aboutFiguresRow(_ figures: FiguresWhere, here: Bool, _ c: Context) -> Row? {
        if case .notApplicable = figures { return nil }
        guard here else { return Row(label: figuresLabel, value: "On another device") }
        if case .device = figures { return Row(label: figuresLabel, value: "On " + device(c.device) + " only") }
        return Row(label: figuresLabel, value: "Copied in")
    }

    /// A check-in's setup, why it does not ask a tracker that fills in
    /// (04 `CheckinSetup.notAskedWhy`): the connected row's words with
    /// Apple Health as its source, beside it in the same list, where New
    /// tracker's step 4 says `checkinBlocked`.
    public static let checkinSetupWhy = "Logs itself from Apple Health, so a check-in doesn’t ask it"

    /// *Posting to Bluesky* for a tracker whose figures stay here.
    public static func sharingDeviceOnly(_ c: Context) -> String {
        "Its figures come from Apple Health and stay on " + device(c.device) + ", so nothing posts to Bluesky."
    }

    /// *Posting to Bluesky* for one that copies: 12's connected sentence
    /// with Apple Health as its source.
    public static let sharingCopying = "It logs itself from Apple Health, so there is nothing to post to Bluesky as you log."

    /// Appended to the export note for a device-only tracker, or in place
    /// of the nothing-to-export note when it has no stored entries.
    public static func exportNote(_ c: Context) -> String {
        "Its figures from Apple Health stay on " + device(c.device) + ", so they aren’t in the file."
    }

    /// The toast after duplicating a linked tracker, `copyName` the copy's.
    public static func duplicatedToast(copyName: String) -> String {
        "Made " + named(copyName, start: false) + ". The copy doesn’t use Apple Health."
    }

    /// The sign-out sheet's line when this device has links.
    public static func signOutLine(_ c: Context) -> String {
        capitalized(device(c.device)) + " stops reading Apple Health for this account and forgets which trackers use it here."
    }

    /// The sheet's error toast when the receipt did not reach the device
    /// file, so nothing was turned on (25 §9.5 step 7).
    public static func receiptNotSaved(_ c: Context) -> String {
        "Couldn’t save that on " + device(c.device) + ". Try again."
    }

    // MARK: - The parts the sentences share

    private static let healthAppSteps = "tap Summary, then your picture or initials, then Apps"

    private static let publicEntries = "Entries are public data: any app can read them, though they stay off your profile and the feed."

    private static let notAvailableTitle = "Apple Health isn’t available"

    /// `Each day’s steps` / `Each workout`, and lower case inside a
    /// sentence.
    private static func each(_ p: HealthPreset, start: Bool = true) -> String {
        (start ? "Each " : "each ") + (p.isEvent ? "" : "day’s ") + noun(p)
    }

    /// The tracker's name trimmed, or `This tracker` (`this tracker` inside
    /// a sentence) where it has none, as `refusalFor` reads one.
    private static func named(_ tracker: String, start: Bool = true) -> String {
        let name = JSText.trim(tracker)
        return name.isEmpty ? (start ? "This tracker" : "this tracker") : name
    }

    /// `Water’s`.
    private static func possessive(_ tracker: String, start: Bool = false) -> String {
        named(tracker, start: start) + "’s"
    }

    private static func groupSpaceName(_ groupName: String?) -> String {
        let name = JSText.trim(groupName ?? "")
        return name.isEmpty ? "group’s" : name + " group’s"
    }

    /// `1 entry`, `214 entries`.
    private static func entries(_ count: Int) -> String {
        JSFormat.pluralize(count, "entry", "entries")
    }

    /// `this iPhone` at the start of a sentence.
    private static func capitalized(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.uppercased() + text.dropFirst()
    }

    /// A day key in words. A key that is no day is written as it is, so a
    /// bad record shows itself rather than a made-up day.
    private static func day(_ key: String, _ template: DateTemplate, _ c: Context) -> String {
        c.dates.cal.parseLocal(day: key).map { c.dates.string($0, template) } ?? key
    }

    // MOVE(2n2): belongs in Util/Home/HomeModel.swift as `HomeModel.listWords` (05 §2.36,
    // homeModel.js#listWords). Here until 2n2 lands; 2n2 moves it and points this file at it.
    /// homeModel.js#listWords: `Water, Run and Mood`, empty names left out,
    /// `""` for none.
    static func listWords(_ names: [String]) -> String {
        let n = names.filter { !$0.isEmpty }
        guard n.count > 1, let last = n.last else { return n.first ?? "" }
        return n.dropLast().joined(separator: ", ") + " and " + last
    }

    /// `mL or fl oz`, `km, mi or m`: `listWords` with `or`.
    private static func orWords(_ names: [String]) -> String {
        guard names.count > 1, let last = names.last else { return names.first ?? "" }
        return names.dropLast().joined(separator: ", ") + " or " + last
    }

    // MARK: - §2.5's table

    private struct PresetWords {
        let title: String
        let description: String
        let noun: String
        /// An event preset's noun in the plural, for the sentences that do
        /// not read `each`.
        let plural: String?
        let saveLine: String?

        init(_ title: String, _ description: String, _ noun: String, plural: String? = nil, save: String? = nil) {
            self.title = title
            self.description = description
            self.noun = noun
            self.plural = plural
            self.saveLine = save
        }
    }

    private static let byPreset: [String: PresetWords] = [
        "steps": PresetWords("Steps", "Each day’s steps", "steps"),
        "distance": PresetWords("Walking and running", "How far you walked or ran each day", "walking and running distance"),
        "activeEnergy": PresetWords("Active energy", "Energy burned moving, each day", "active energy"),
        "exerciseMinutes": PresetWords("Exercise minutes", "Minutes of brisk activity each day", "exercise minutes"),
        "standHours": PresetWords("Stand hours", "Hours in which you stood for a minute or more", "stand hours"),
        "flights": PresetWords("Flights climbed", "Flights of stairs each day", "flights climbed"),
        "weight": PresetWords("Weight", "Your latest weight each day", "weight",
                              save: "Each weight you log here goes into Apple Health too."),
        "bodyFat": PresetWords("Body fat", "Your latest body fat each day", "body fat",
                               save: "Each reading you log here goes into Apple Health too."),
        "sleep": PresetWords("Sleep", "Hours asleep each night", "sleep"),
        "mindfulMinutes": PresetWords("Mindful minutes", "Minutes of mindfulness each day", "mindful minutes"),
        "meditated": PresetWords("Meditated", "Yes on any day with mindful minutes", "mindful minutes"),
        "mindfulSessions": PresetWords("Mindful sessions", "Each session, timed", "mindful session", plural: "mindful sessions",
                                       save: "Each session you time here goes into Apple Health as mindful minutes."),
        "workouts": PresetWords("Workouts", "Each workout, as a timed session", "workout", plural: "workouts",
                                save: "Sessions in the categories you match to a workout go into Apple Health as workouts."),
        "workedOut": PresetWords("Worked out", "Yes on any day with a workout", "workouts"),
        "water": PresetWords("Water", "How much you drank each day", "water",
                             save: "Each amount you log here goes into Apple Health too."),
        "caffeine": PresetWords("Caffeine", "Caffeine each day, in mg", "caffeine",
                                save: "Each amount you log here goes into Apple Health too."),
        "brushedTeeth": PresetWords("Brushed teeth", "Each time you brush", "toothbrushing",
                                    save: "Each time you mark it here goes into Apple Health too."),
        "stateOfMind": PresetWords("State of mind", "Your daily mood from Apple Health", "state of mind"),
        "menstrualFlow": PresetWords("Menstrual flow", "Each day’s flow", "menstrual flow"),
        "menopause": PresetWords("Menopause", "Your menopause stage", "menopause stage"),
        "restingHeartRate": PresetWords("Resting heart rate", "Each day’s resting heart rate", "resting heart rate"),
        "hrv": PresetWords("Heart rate variability", "Each day’s average, in ms", "heart rate variability"),
        "bloodPressure": PresetWords("Blood pressure", "Each reading", "blood pressure"),
        "alcoholicDrinks": PresetWords("Alcoholic drinks", "Drinks each day", "alcoholic drinks"),
    ]

    /// A preset's words. Every preset of `HealthPresets.all` has a row (a
    /// test holds it); a preset with none would read as Apple Health's own.
    private static func words(_ p: HealthPreset) -> PresetWords {
        byPreset[p.id] ?? PresetWords(name, name, name)
    }
}

/// The flags the app runs with: copying as `FeatureFlags.healthCopying`
/// says, and receipts of the current consent words only. Declared here,
/// beside the words version it reads (25 §9.4, Build corrections).
public extension HealthFlags {
    static let shipping = HealthFlags(copying: FeatureFlags.healthCopying, minimumWordsVersion: HealthWords.consentVersion)
}
