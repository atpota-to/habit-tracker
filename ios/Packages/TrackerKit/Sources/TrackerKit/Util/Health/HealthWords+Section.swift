// What a tracker's Apple Health section says in each of its states, and the
// Apple Health screen (docs/ios/port/25-health-opt-in.md §3.7, §5, §6).
//
// THE SECTION is worked out whole from `HealthGate.state`: its rows, its notes
// and its buttons, so the settings page draws what it is given. A tracker with
// nothing to offer has none.

import Foundation

/// A button of the section.
public enum HealthSectionAction: String, Sendable, Hashable, CaseIterable {
    /// Opens the link sheet.
    case use
    /// New tracker, From Apple Health.
    case newTracker
    /// The link sheet, on what it is now.
    case change
    /// The link sheet's stop step.
    case stop
    /// The copy confirmation, in the take-over's words.
    case copyHere
    /// The copy confirmation, for what it would copy now.
    case reviewCopied
    /// The explainer, then Apple's sheet.
    case askAgain
    /// The link sheet, taking over from another device.
    case useHere
    /// The link sheet, on how far back (26 §1.4).
    case history
    /// Copies no more of the earlier days, at once.
    case stopPast
}

public struct HealthSectionNote: Sendable, Hashable {
    public enum Kind: String, Sendable, Hashable {
        case plain
        /// Off your profile's note.
        case offProfile
        /// A space's: the view adds `SpaceCopy.notEncrypted`.
        case space
    }
    public var kind: Kind
    public var text: String

    public init(_ text: String, kind: Kind = .plain) {
        self.text = text
        self.kind = kind
    }
}

public struct HealthSection: Sendable, Hashable {
    public var rows: [HealthRowWords]
    public var notes: [HealthSectionNote]
    public var actions: [HealthSectionAction]

    public init(rows: [HealthRowWords], notes: [HealthSectionNote] = [], actions: [HealthSectionAction] = []) {
        self.rows = rows
        self.notes = notes
        self.actions = actions
    }
}

extension HealthWords {
    // MARK: A tracker's section (§5.2, §3.7)

    /// On How it's logged, beside "Filled in from Apple Health".
    public static let howLogged = "Filled in from Apple Health"
    public static let howLoggedLock = "To log it by hand, stop it filling in from Apple Health."

    /// nil: no section.
    public static func section(_ state: HealthLinkState, tracker: HealthTrackerFacts, _ c: Context) -> HealthSection? {
        switch state {
        case .notLinked(let offer):
            return offered(offer, tracker, c)
        case .active(let link):
            return active(link, tracker, c)
        case .needsAccess(let s):
            return HealthSection(rows: [HealthRowWords(name, "Needs to ask again")],
                                 notes: [HealthSectionNote(needsToAsk(tracker.name, reads: s.read, c.device))],
                                 actions: [.askAgain])
        case .otherReader(let s, let reader):
            return readBy(reader, HealthPresets.known(s.preset), actions: [.stop], c)
        case .notRead:
            return HealthSection(rows: [HealthRowWords(name, notReadHere)], notes: [HealthSectionNote(cannotRead)],
                                 actions: [.stop])
        case .elsewhere(let s):
            return HealthSection(rows: [HealthRowWords(name, "On another device")], notes: elsewhere(s),
                                 actions: [.useHere])
        case .unavailableHere(let s):
            return HealthSection(rows: [HealthRowWords(name, "On an iPhone or iPad")], notes: elsewhere(s))
        case .paused:
            return HealthSection(rows: [HealthRowWords(name, tracker.pausedFor == .pastLimit ? pausedPastLimit : pausedArchived)])
        }
    }

    private static func offered(_ offer: HealthOffer, _ tracker: HealthTrackerFacts, _ c: Context) -> HealthSection? {
        let notUsed = HealthRowWords(name, "Not used")
        switch offer {
        case .noOffer: return nil
        case .link: return HealthSection(rows: [notUsed], actions: [.use])
        case .newTrackerOnly(let preset, let unit):
            return HealthSection(rows: [notUsed],
                                 notes: [HealthSectionNote(unitCannotMap(HealthPresets.known(preset), unit: unit))],
                                 actions: [.newTracker])
        case .otherReader(let reader):
            return readBy(reader, HealthPresets.known("workout-\(tracker.sport ?? "")"), actions: [], c)
        }
    }

    private static func readBy(_ reader: String, _ p: HealthPreset, actions: [HealthSectionAction],
                               _ c: Context) -> HealthSection {
        HealthSection(rows: [HealthRowWords(name, "Read by \(named(reader))")],
                      notes: [HealthSectionNote(notReaderNote(p, reader: reader, c.device))], actions: actions)
    }

    private static func active(_ link: HealthActiveLink, _ tracker: HealthTrackerFacts, _ c: Context) -> HealthSection {
        let s = link.summary, p = HealthPresets.known(s.preset)
        var rows = [HealthRowWords(fillsInRow, s.read ? title(p) : "Off")]
        var notes: [HealthSectionNote] = []
        // A type nothing can be saved as has no row, as on the sheet; a sensitive one says why.
        if link.saving != .off || p.canSave {
            rows.append(HealthRowWords(savesRow, savingValue(link.saving), lock: link.saving == .locked ? saveLock(p) : nil))
        }
        if let value = pastCopiesValue(link, p, c) ?? figuresValue(s.figures, c) {
            let locked = s.figures == .device(locked: true)
            rows.append(HealthRowWords(figuresTitle(p), value, lock: locked ? destinationLock(p) : nil))
        }
        if let history = historyValue(link, p, c) { rows.append(HealthRowWords("History", history)) }
        if link.saving == .notAllowed { notes.append(HealthSectionNote(saveNotAllowed(p))) }
        if let limit = limitNote(link, p, c) { notes.append(HealthSectionNote(limit)) }
        if link.nothingYet { notes.append(HealthSectionNote(nothingYet(p))) }
        if let left = link.past.flatMap({ pastLeft($0, p, c) }) { notes.append(HealthSectionNote(left)) }
        var actions: [HealthSectionAction] = [.change]
        if let past = link.past { actions += past.isCopying ? [.history, .stopPast] : [.history] }
        actions.append(.stop)
        var copies = true
        switch s.figures {
        case .notApplicable, .device: copies = false
        case .copied: break
        case .copiedElsewhere:
            notes.append(HealthSectionNote("On \(device(c.device)) they show here only."))
            actions.insert(.copyHere, at: 0)
        case .waiting:
            notes.append(HealthSectionNote(widenedNote(p, tracker: tracker.name, c.device)))
            actions.insert(.reviewCopied, at: 0)
        }
        if copies {
            notes.append(tracker.repo.isSpace ? HealthSectionNote("Only members can ask for them.", kind: .space)
                : HealthSectionNote("Copied figures are public data, like an unlisted link.", kind: .offProfile))
        }
        return HealthSection(rows: rows, notes: notes, actions: actions)
    }

    /// The `History` row (26 §1.4); nil when it reads nothing here.
    private static func historyValue(_ link: HealthActiveLink, _ p: HealthPreset, _ c: Context) -> String? {
        guard let past = link.past else { return link.limitedFrom.map { "From \(day($0, c))" } }
        if past.isAll, !past.isCut { return "Everything it shares" }
        let from = "From \(day(past.firstDay, c))"
        return p.sport == nil || past.picked == 0 ? from : "\(from), and \(pastCount(past.picked, p, earlier: true, c.dates.locale))"
    }

    /// Why there is less than was asked for. A range that begins inside a
    /// limited window has none: nothing chosen is missing.
    private static func limitNote(_ link: HealthActiveLink, _ p: HealthPreset, _ c: Context) -> String? {
        if let past = link.past {
            guard past.isCut else { return nil }
            if p.sport != nil { return limited(p, from: link.limitedFrom ?? past.firstDay, c) }
        } else if link.limitedFrom == nil { return nil }
        return "Earlier days stay blank. To share more, go to \(settingsPath)."
    }

    /// The `Its figures` row's value where older ones were copied in too (26
    /// §1.4), which are as public as the rest; nil for every other.
    private static func pastCopiesValue(_ link: HealthActiveLink, _ p: HealthPreset, _ c: Context) -> String? {
        guard case .copied = link.summary.figures, let copies = link.pastCopies else { return nil }
        guard p.sport != nil else { return "Copied in from \(day(copies.firstDay, c))" }
        return figuresValue(link.summary.figures, c).map { "\($0), and \(pastCount(copies.count, p, earlier: true, c.dates.locale))" }
    }

    /// The `Its figures` row's value; nil when it only saves.
    public static func figuresValue(_ figures: FiguresWhere, _ c: Context) -> String? {
        switch figures {
        case .notApplicable: nil
        case .device: "Only on \(device(c.device))"
        case .copied(let since): since.isEmpty ? "Copied in" : "Copied in since \(date(since, .dayMonthShort, c.dates))"
        case .copiedElsewhere: "Copied in from another device"
        case .waiting: waitingValue(c.device)
        }
    }

    static func waitingValue(_ device: DeviceWord) -> String { "Waiting on \(self.device(device))" }

    /// "Apple Health counts water in ml or fl oz, not glasses."
    public static func unitCannotMap(_ p: HealthPreset, unit: String) -> String {
        let counts = switch p.mapping?.dimension {
        case .volume: "ml or fl oz"
        case .mass: "kg or lb"
        case .distance: "km or mi"
        default: p.mapping?.unit ?? "other units"
        }
        return "Apple Health counts \(plural(p)) in \(counts), not \(unit). A new tracker from Apple Health can use it."
    }

    static func needsToAsk(_ tracker: String, reads: Bool, _ device: DeviceWord) -> String {
        "Apple Health needs to ask \(self.device(device)) again before \(named(tracker)) can "
            + (reads ? "fill in here." : "save to it from here.")
    }

    /// Copying waits for a new agreement (`widened`).
    public static func widenedNote(_ p: HealthPreset, tracker: String, _ device: DeviceWord) -> String {
        "\(start(tracker)) now keeps more of each \(noun(p)) than when you agreed, so new \(plural(p)) show on \(self.device(device)) only until you agree again."
    }

    /// Another tracker reads its sport here.
    public static func notReaderNote(_ p: HealthPreset, reader: String, _ device: DeviceWord) -> String {
        "Your \(plural(p)) from Apple Health fill in \(named(reader)) on \(self.device(device)), so they don’t fill in here."
    }

    /// What another device does with it (§3.7).
    private static func elsewhere(_ s: HealthLinkSummary) -> [HealthSectionNote] {
        var notes: [HealthSectionNote] = []
        switch s.figures {
        case .notApplicable: break
        case .device: notes.append(HealthSectionNote("Its figures from Apple Health show only on that device."))
        case .copied, .copiedElsewhere, .waiting:
            notes.append(HealthSectionNote("Its figures are copied in from another device."))
        }
        if s.save { notes.append(HealthSectionNote("What you log here goes into Apple Health from that device.")) }
        return notes
    }

    /// - Parameter preset: what it reads, which the last two say.
    public static func actionLabel(_ action: HealthSectionAction, _ device: DeviceWord, _ preset: HealthPreset? = nil) -> String {
        switch action {
        case .use: "Use Apple Health"
        case .newTracker: "New tracker from Apple Health"
        case .change: "Change it"
        case .stop: "Stop using Apple Health"
        case .copyHere: "Copy from \(self.device(device)) too"
        case .reviewCopied: "Review what’s copied"
        case .askAgain: "Use Apple Health again"
        case .useHere: "Use Apple Health on \(self.device(device))"
        case .history: preset?.sport == nil ? "Change how far back" : "Choose earlier \(pastPlural(preset))"
        case .stopPast: "Stop copying earlier \(pastPlural(preset))"
        }
    }

    /// Nothing reads it here: a type or a sport this build doesn't know.
    static let notReadHere = "Not read here"
    /// The same as a sentence, and why Next stays when a take-over would be of one.
    public static let cannotRead = "This version of the app can’t fill it in from Apple Health."

    // MARK: The Apple Health screen (§6)

    public static let emptyScreen = HealthCardWords(
        title: "No tracker uses Apple Health",
        description: "A tracker can fill in from steps, sleep, workouts and more, or save what you log.")

    public static func hereHeading(_ device: DeviceWord) -> String { "On \(self.device(device))" }
    public static let elsewhereHeading = "On other devices"
    public static let stopSwipe = "Stop"
    public static let useHereShort = "Use here"

    /// `useHereShort`'s label for VoiceOver.
    public static func useHereLabel(_ tracker: String, _ device: DeviceWord) -> String {
        "Use Apple Health for \(named(tracker)) on \(self.device(device))"
    }

    public static let allowsHeading = "What Apple Health allows"
    public static let allowsText =
        "Apple Health decides what this app may read and save. Stopping a tracker here doesn’t change that; only you can, in \(settingsPath), or in Apple Health: tap Summary, then your picture or initials, then Apps."

    public static let factsTitle = "How this app uses Apple Health"

    /// The disclosure's seven facts.
    public static func facts(_ c: Context) -> [HealthSentence] {
        let here = device(c.device)
        return [
            HealthSentence("It reads only the types you link to a tracker, and only to fill that tracker in."),
            HealthSentence("What it reads stays on \(here) unless you copy a tracker’s figures in. Copied figures are public data"
                               + (c.spaces ? ", or are kept in a private space where the tracker, a column or its routes say so." : "."),
                           namesSpace: c.spaces),
            HealthSentence("Reproductive health, state of mind, heart and blood pressure readings (heart rate during workouts too) and alcohol never leave \(here)."),
            HealthSentence("It saves to Apple Health only what you log, never a figure it read there."),
            HealthSentence("It never uses Apple Health data for ads or marketing, never sells it, and shares it only as you choose here."),
            HealthSentence("It keeps nothing from Apple Health in iCloud."),
            HealthSentence("It reads a workout’s route only when you turn routes on for that tracker, and keeps only a simplified line, never the full track. A public route is public for good once saved."),
        ]
    }

    /// A tracker's line: what it reads and saves, where its figures are, and
    /// what is in the way. `here` false: another device syncs it. `reader` is
    /// the tracker that reads its sport, for `notReader`; nil when none does.
    public static func reviewLine(_ s: HealthLinkSummary, status: HoldReason?, here: Bool, reader: String? = nil,
                                  _ c: Context) -> String {
        var uses: [String] = []
        if s.read { uses.append("Reads \(plural(HealthPresets.known(s.preset)))") }
        if s.save { uses.append(s.read ? "saves what you log" : "Saves what you log") }
        let figures: String? = switch s.figures {
        case .notApplicable: nil
        case .device: here ? "Only on \(device(c.device))" : "Only on that device"
        case .copied, .waiting: "Copied into the tracker"
        case .copiedElsewhere: "Copied in from another device"
        }
        let held: String? = switch status {
        case .needsAccess: "Needs to ask again"
        case .notAllowed: "Saving not allowed"
        case .archived: pausedArchived
        case .pastLimit: pausedPastLimit
        case .widened: "Copying waits"
        case .notReader: reader.map { "Read by \(named($0))" } ?? notReadHere
        default: nil
        }
        return [uses.joined(separator: ", "), figures, held].compactMap { $0 }.filter { !$0.isEmpty }
            .joined(separator: " · ")
    }

    private static let pausedArchived = "Paused while archived"
    /// Past the free limit (D-43).
    private static let pausedPastLimit = "Paused while read only"

    public static let stopEverything = "Stop everything"

    /// `trackers`: how many this account has linked.
    public static func stopEverythingConfirm(trackers n: Int) -> HealthConfirmWords {
        let message = n == 1
            ? "1 tracker stops using Apple Health. If it filled in from it, you log it by hand from now on."
            : "All \(n) trackers stop using Apple Health. Those that filled in from it are logged by hand from now on."
        return HealthConfirmWords(
            title: "Stop using Apple Health?",
            message: "\(message) What Apple Health allows this app stays as it is until you change it in \(settingsPath).")
    }

    /// Over "Keep them" and "Delete them", for them all.
    public static func copiedLegend(_ n: Int, trackers: Int, locale: Locale) -> String {
        "The \(entries(n, locale)) copied into \(JSFormat.pluralize(trackers, "tracker"))"
    }

    public static let elsewhereStays = "Anything linked only on another device stays linked there."
    public static let stoppedEverything = "None of your trackers use Apple Health now."
}
