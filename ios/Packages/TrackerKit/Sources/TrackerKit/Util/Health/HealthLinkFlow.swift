import Foundation

// The link sheet's state machine (25 §4, §9.4, §9.6 F1 to F12): one sheet
// for linking a tracker to Apple Health, changing what it does, taking it
// over on this device, stopping it, and first run's explainer.
//
// The flow is a value. The view sends it what the person did and what
// Apple Health answered, and draws the step it is on; the flow answers with
// effects for the app to carry out (ask Apple Health, write the change,
// play a haptic, announce, toast, close). Nothing here writes, asks or
// waits, and nothing here knows HealthKit (00 §6.3): types are named by
// their metric ids.
//
// The order of the steps (25 §4.1), each only where it applies: Choose;
// then the stop step, when anything is turned off; the copy step, when
// copying is new on this device; the explainer and Apple's sheet, when
// Apple Health would ask for a type the change adds; then the outcome, when
// the change adds a type, or else the sheet closes with a toast.
//
// Every way into `.closed` ends its effects with `.close`.
//
// The web has no such feature, so nothing here follows a JS file.

/// What the person did in the sheet, or what Apple Health answered.
public enum HealthFlowEvent: Sendable, Hashable {
    /// *What it uses* (`HealthPreset` id), the two checkboxes, *Where its
    /// figures go*, and the copy step's *Also copy the days already here*.
    case setPreset(String), setRead(Bool), setSave(Bool), setDestination(HealthWhere), setCopyPast(Bool)
    /// Choose's `Next`, with Apple Health's answer for the types this
    /// change adds (`HealthLinkFlow.requestRead`, `requestSave`; a throw is
    /// `unknown`).
    case next(request: HealthRequestStatus)
    /// The stop step's primary, with its radio (`Keep them`) and checkbox
    /// (`Also remove …`); `Keep using it`.
    case confirmStop(keepCopied: Bool, removeSaved: Bool), cancelStop
    /// The copy step's `Copy them` and `Keep on this iPhone`.
    case confirmCopy, keepOnDevice
    /// The explainer's `Continue`, and Apple's sheet's answer.
    case continueToSystem, systemFinished(HealthSystemResult)
    /// The outcome's `Try again` and `Done`; `Cancel`, or the sheet dragged
    /// away.
    case retry, done, cancel
}

/// What Apple's sheet came back with (25 §4.6).
public enum HealthSystemResult: Sendable, Hashable {
    /// The request completed, which is not that anything was granted:
    /// `save` is `HealthAccess.saveStatus` of the save types afterwards, and
    /// `limitedFrom` the first day Apple Health shares when the history
    /// was limited.
    case completed(save: HealthSaveStatus, limitedFrom: String?)
    case restricted, unavailable, failed
}

/// What the outcome step shows (25 §4.7).
public enum HealthOutcome: Sendable, Hashable {
    case linked(save: HealthSaveStatus, limitedFrom: String?)
    case restricted, unavailable, failed
}

/// The change to write, in one go (25 §4.1 `apply`, §9.5 step 7): the
/// device receipt first, then the record patch, then the stops' deletes
/// and the copy-past job.
public struct HealthApply: Sendable, Hashable {
    /// The link as chosen. nil takes the link off.
    public var choice: HealthChoice?
    /// Where the link is kept: the record for an everyday type, this
    /// device's file for a sensitive one (25 §9.3).
    public var linkIn: HealthLinkSource
    /// A new copy consent for this device. nil keeps what it holds.
    public var consent: CopyConsent?
    /// Copying stops: queued copies are purged and the record's `publish`
    /// and `publishFrom` go (25 §9.3, §9.5 step 5).
    public var stopCopying: Bool
    /// The stop's `Delete them`: the copied entries leave the account.
    public var deleteCopied: Bool
    /// The stop's `Also remove …`: the samples this app saved go.
    public var removeSaved: Bool
    /// What this device showed and asked Apple Health, when it asked. Its
    /// `copy` is nil: the consent is `consent`.
    public var receiptRequest: HealthReceipt?
    /// The first day Apple Health shares, when the person limited the
    /// history in Apple's sheet.
    public var limitedFrom: String?

    public init(choice: HealthChoice?, linkIn: HealthLinkSource, consent: CopyConsent? = nil, stopCopying: Bool = false,
                deleteCopied: Bool = false, removeSaved: Bool = false, receiptRequest: HealthReceipt? = nil,
                limitedFrom: String? = nil) {
        self.choice = choice
        self.linkIn = linkIn
        self.consent = consent
        self.stopCopying = stopCopying
        self.deleteCopied = deleteCopied
        self.removeSaved = removeSaved
        self.receiptRequest = receiptRequest
        self.limitedFrom = limitedFrom
    }
}

/// What the flow asks the app to do.
public enum HealthFlowEffect: Sendable, Hashable {
    /// Present Apple's sheet for these metric ids; the app maps them to
    /// HealthKit's types (25 §4.6).
    case requestAccess(read: Set<String>, save: Set<String>)
    case apply(HealthApply)
    /// First run: what was explained and asked, kept by first run's view
    /// model and written when it seeds the trackers (25 §3.1).
    case recordRequest(HealthReceipt)
    case haptic(HapticIntent), announce(String), toast(String), close
}

/// The link sheet (25 §4).
///
/// Make one with `init(origin:original:choice:tracker:words:)` for a link
/// to make or change (Choose first), `firstRun(_:words:)` for first run's
/// picks, `stopping(_:tracker:words:)` for *Stop using Apple Health* (the
/// stop step alone) and `askAgain(_:tracker:words:)` for *Use Apple Health
/// again*. Set the inputs below that the view model knows, then `send`.
public struct HealthLinkFlow: Sendable, Hashable {
    public enum Origin: String, Sendable, Hashable {
        case newTracker, settings, takeOver, firstRun
    }

    public enum Step: String, Sendable, Hashable {
        case choose, confirmStop, confirmCopy, explain, waiting, outcome, closed
    }

    public let origin: Origin
    public private(set) var step: Step
    /// The link as it is before this change (nil: none yet).
    public private(set) var original: HealthChoice?
    /// The link as chosen. Changed only through `send`, which keeps it to
    /// what the preset allows: a sensitive type never copies and nothing
    /// saves what Apple Health has no place for (F9).
    public private(set) var choice: HealthChoice
    /// Choose's blocker, announced: `Choose at least one to continue`, or
    /// `Nothing has changed`.
    public private(set) var blocker: String?
    public private(set) var outcome: HealthOutcome?

    // MARK: What the view model tells it

    /// The tracker's name, for the sentences the flow speaks.
    public var trackerName: String
    public var device: DeviceWord
    /// The locale the view's words are in.
    public var locale: Locale
    /// First run: the picks after `choice`, asked about in the same request.
    public private(set) var others: [HealthChoice]
    /// Whether this device holds a copy consent the gate accepts for the
    /// tracker (`FiguresWhere.copied` here). Left false, a link that copies
    /// asks for consent again: it can only ask more often, never less.
    public var consentHere = false
    /// The first day before today this device shows a figure for, which
    /// the copy step's *Also copy the days already here* starts from. nil:
    /// none, and the box is not offered.
    public var pastFrom: String?
    /// How many samples this app saved to Apple Health for the tracker, for
    /// the stop toast's `Removed {58}`. nil when the count could not be read.
    public var savedCount: Int?
    /// What Apple Health says of saving the choice's type now
    /// (`HealthAccess.saveStatus`), for an outcome reached without asking.
    public var saveStatus: HealthSaveStatus = .notApplicable

    // MARK: What it keeps between steps

    /// Ask for every type of the choice, not only those the change adds: a
    /// take-over, or Apple Health would ask again on this device.
    public private(set) var requestAll: Bool
    private var startedAtStop = false
    private var request: HealthRequestStatus?
    private var stopConfirmed = false
    private var copyDecided = false
    private var keepCopied = true
    private var removeSaved = false
    private var consent: CopyConsent?
    private var explainedAt: String?
    private var requestedAt: String?

    /// A link to make or change, starting at Choose. `original` is the
    /// tracker's link as it stands (nil for none), `choice` where Choose
    /// starts (the original, or New tracker's form).
    public init(origin: Origin, original: HealthChoice?, choice: HealthChoice, tracker: String, words: HealthWords.Context) {
        self.origin = origin
        self.step = .choose
        self.original = original.map { Self.normalized($0, copying: true) }
        // The copy step's box starts off (25 §4.4): only `setCopyPast` there
        // ticks it, whatever the choice came in with.
        var start = Self.normalized(choice, copying: true)
        start.copyPast = false
        self.choice = start
        self.trackerName = tracker
        self.device = words.device
        self.locale = words.dates.locale
        self.others = []
        self.requestAll = origin == .takeOver
    }

    /// First run's picks (25 §3.1): the explainer and Apple's sheet only.
    /// The step after them is first run's own, so the flow closes with
    /// `.recordRequest` and never writes a link: seeding does.
    public static func firstRun(_ picks: [HealthChoice], words: HealthWords.Context) -> HealthLinkFlow {
        let first = picks.first ?? HealthChoice(preset: "", read: false, save: false, destination: .device, copyPast: false)
        var flow = HealthLinkFlow(origin: .firstRun, original: nil, choice: first, tracker: "", words: words)
        flow.others = picks.dropFirst().map { normalized($0, copying: true) }
        return flow
    }

    /// *Stop using Apple Health* for a tracker (25 §5.2, §6's swipe): the
    /// stop step alone, which takes the link off. `Keep using it` closes.
    /// The flow opens on the stop step with no `send` to carry its
    /// `.warning`, so the view runs `openingEffects` as the sheet appears.
    public static func stopping(_ original: HealthChoice, tracker: String, words: HealthWords.Context) -> HealthLinkFlow {
        var off = original
        off.read = false
        off.save = false
        off.destination = .device
        off.copyPast = false
        var flow = HealthLinkFlow(origin: .settings, original: original, choice: off, tracker: tracker, words: words)
        flow.step = .confirmStop
        flow.startedAtStop = true
        return flow
    }

    /// *Use Apple Health again* (25 §5.2, `needsAccess`): the link as it is,
    /// with every one of its types asked for. Send `next` with Apple
    /// Health's answer for them straight away; it goes to the explainer.
    public static func askAgain(_ choice: HealthChoice, tracker: String, words: HealthWords.Context) -> HealthLinkFlow {
        var flow = HealthLinkFlow(origin: .settings, original: choice, choice: choice, tracker: tracker, words: words)
        flow.requestAll = true
        return flow
    }

    // MARK: What the steps show

    /// The metric ids this change asks Apple Health to read, in the picks'
    /// order: the types it adds, or every type of the choice for a
    /// take-over or an ask-again.
    public var requestRead: [String] {
        let picks = [choice] + others
        if origin == .firstRun || requestAll || original == nil {
            return Self.unique(picks.filter(\.read).map { Self.metric(of: $0.preset) })
        }
        guard let original, choice.read else { return [] }
        let changed = !original.read || Self.metric(of: original.preset) != Self.metric(of: choice.preset)
        return changed ? [Self.metric(of: choice.preset)] : []
    }

    /// The metric ids this change asks Apple Health to save, as
    /// `requestRead`. First run never saves.
    public var requestSave: [String] {
        guard origin != .firstRun, choice.save else { return [] }
        if requestAll { return [Self.metric(of: choice.preset)] }
        guard let original else { return [Self.metric(of: choice.preset)] }
        let changed = !original.save || Self.metric(of: original.preset) != Self.metric(of: choice.preset)
        return changed ? [Self.metric(of: choice.preset)] : []
    }

    /// What this change turns off, which picks the stop step's words and
    /// the toast after it (25 §4.3, §5.3). nil when nothing is.
    public var stopping: HealthWords.Stopping? {
        guard let original else { return nil }
        if !choice.read, !choice.save {
            if original.read, original.save { return .all }
            return original.read ? .reading : original.save ? .saving : nil
        }
        // Reading off ends copying with it, which the reading stop's own
        // words and its copied-entries radio cover.
        if original.read, !choice.read { return .reading }
        let savingStops = original.save && !choice.save
        let copyingStops = Self.copies(original) && !Self.copies(choice)
        if savingStops, copyingStops { return .savingAndCopying }
        if savingStops { return .saving }
        if copyingStops { return .copying }
        return nil
    }

    /// The effects of the step the flow opens on, for the view to run once
    /// as the sheet appears: the stop step's `.warning` (25 §4.3, §8) for a
    /// flow made by `stopping(_:tracker:words:)`, while it is still on that
    /// step; none for one that opens on Choose. A step reached through
    /// `send` comes with its own effects (F7).
    public var openingEffects: [HealthFlowEffect] {
        startedAtStop && step == .confirmStop ? [.haptic(.warning)] : []
    }

    /// The stop step's extra sentence: the tracker showed figures that
    /// stayed on this device and stops reading, so they leave it.
    public var figuresLeave: Bool {
        guard let original else { return false }
        return original.read && !Self.copies(original) && !choice.read
    }

    /// Whether copying is new on this device, so the copy step is shown:
    /// the choice copies, and the link did not, or this device holds no
    /// consent for it (25 §4.4).
    public var copyAdded: Bool {
        guard origin != .firstRun, Self.copies(choice) else { return false }
        guard let original else { return true }
        return !Self.copies(original) || !consentHere
    }

    /// Whether the copy step reads as a take-over: the tracker already
    /// copies, from another device (25 §4.4 *Take-over message*).
    public var copyTakesOver: Bool {
        original.map(Self.copies) ?? false
    }

    /// The presets of the explainer's read line: the choice's, and first
    /// run's other picks.
    public var presets: [HealthPreset] {
        ([choice] + others).compactMap { HealthPresets.preset($0.preset) }
    }

    // MARK: Events

    /// Takes one event and answers with what to do. An event the step does
    /// not take changes nothing and answers `[]`.
    public mutating func send(_ event: HealthFlowEvent, now: Date, cal: JSCalendar, tracker: HealthTrackerFacts,
                              flags: HealthFlags) -> [HealthFlowEffect] {
        switch (step, event) {
        case (.choose, .setPreset(let id)):
            guard edits, tracker.copiedCount == 0, HealthPresets.preset(id) != nil else { return [] }
            blocker = nil
            choice.preset = id
            choice = Self.normalized(choice, copying: true)
            return []
        case (.choose, .setRead(let on)):
            guard edits else { return [] }
            blocker = nil
            choice.read = on
            return []
        case (.choose, .setSave(let on)):
            guard edits, !on || Self.canSave(choice.preset) else { return [] }
            blocker = nil
            choice.save = on
            return []
        case (.choose, .setDestination(let destination)):
            guard edits, destination == .device || HealthPolicy.mayCopy(Self.metric(of: choice.preset), flags: flags) else { return [] }
            blocker = nil
            choice.destination = destination
            if destination == .device { choice.copyPast = false }
            return []
        case (.confirmCopy, .setCopyPast(let on)):
            guard !on || pastDay(today: cal.dayKey(now)) != nil else { return [] }
            choice.copyPast = on
            return []
        case (.choose, .next(let status)):
            return next(status, now: now, cal: cal, tracker: tracker, flags: flags)
        case (.confirmStop, .confirmStop(let keep, let remove)):
            keepCopied = keep
            removeSaved = remove
            stopConfirmed = true
            return proceed(now: now, cal: cal, tracker: tracker)
        case (.confirmStop, .cancelStop):
            guard !startedAtStop else { return close() }
            step = .choose
            return []
        case (.confirmCopy, .confirmCopy):
            consent = makeConsent(now: now, cal: cal, tracker: tracker)
            copyDecided = true
            return proceed(now: now, cal: cal, tracker: tracker)
        case (.confirmCopy, .keepOnDevice):
            // Copying chosen here goes back to the device (25 §4.1). In
            // take-over words the record already copies, from another
            // device: declining is for this device only, so the record is
            // left as it is (§9.3), and this device is *copying held*
            // (§5.2), with no consent.
            if !copyTakesOver { choice.destination = .device }
            choice.copyPast = false
            consent = nil
            copyDecided = true
            return proceed(now: now, cal: cal, tracker: tracker)
        case (.explain, .continueToSystem):
            step = .waiting
            requestedAt = ISOTime.string(now)
            return [.requestAccess(read: Set(requestRead), save: Set(requestSave))]
        case (.waiting, .systemFinished(let result)):
            return finished(result, tracker: tracker, cal: cal)
        case (.outcome, .retry):
            guard outcome == .failed else { return [] }
            step = .waiting
            outcome = nil
            requestedAt = ISOTime.string(now)
            return [.requestAccess(read: Set(requestRead), save: Set(requestSave))]
        case (.outcome, .done), (.outcome, .cancel), (.choose, .cancel), (.confirmStop, .cancel), (.confirmCopy, .cancel):
            return close()
        default:
            return []
        }
    }

    // MARK: Inside

    /// Whether Choose's controls change anything: a take-over shows the
    /// record's choices as read rows, and first run has no Choose.
    private var edits: Bool { origin != .takeOver && origin != .firstRun }

    private mutating func next(_ status: HealthRequestStatus, now: Date, cal: JSCalendar, tracker: HealthTrackerFacts,
                               flags: HealthFlags) -> [HealthFlowEffect] {
        choice = Self.normalized(choice, copying: flags.copying)
        choice.copyPast = false
        others = others.map { Self.normalized($0, copying: flags.copying) }
        guard ([choice] + others).contains(where: { $0.read || $0.save }) else {
            return block(HealthWords.chooseAtLeastOne)
        }
        if origin == .settings, !requestAll, let original, Self.same(original, choice) {
            return block(HealthWords.nothingChanged)
        }
        blocker = nil
        request = status
        stopConfirmed = false
        copyDecided = false
        keepCopied = true
        removeSaved = false
        consent = nil
        return proceed(now: now, cal: cal, tracker: tracker)
    }

    private mutating func block(_ words: String) -> [HealthFlowEffect] {
        blocker = words
        return [.announce(words)]
    }

    /// The next step after Choose, the stop step or the copy step.
    private mutating func proceed(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        if stopping != nil, !stopConfirmed {
            step = .confirmStop
            return [.haptic(.warning)]
        }
        if copyAdded, !copyDecided {
            step = .confirmCopy
            return []
        }
        // Apple Health is asked only for a type the change adds, and only
        // when it would show its sheet: `unknown` reads as it would.
        if addsTypes, request == .shouldRequest || request == .unknown {
            step = .explain
            explainedAt = ISOTime.string(now)
            return []
        }
        return linked(save: saveStatus, limitedFrom: nil, receipt: nil, tracker: tracker, cal: cal)
    }

    private mutating func finished(_ result: HealthSystemResult, tracker: HealthTrackerFacts, cal: JSCalendar) -> [HealthFlowEffect] {
        switch result {
        case .completed(let save, let limitedFrom):
            return linked(save: save, limitedFrom: limitedFrom.flatMap { LocalDay.isValid($0) ? $0 : nil },
                          receipt: receiptRequest, tracker: tracker, cal: cal)
        case .restricted:
            return notLinked(.restricted, title: HealthWords.outcomeRestricted(tracker: trackerName, words(cal)).title)
        case .unavailable:
            return notLinked(.unavailable, title: HealthWords.outcomeUnavailable(words(cal)).title)
        case .failed:
            return notLinked(.failed, title: HealthWords.outcomeFailed.title)
        }
    }

    /// The change is made: with what Apple Health said of saving, the
    /// limited window and the receipt when it was asked.
    private mutating func linked(save: HealthSaveStatus, limitedFrom: String?, receipt: HealthReceipt?, tracker: HealthTrackerFacts,
                                 cal: JSCalendar) -> [HealthFlowEffect] {
        let result = HealthOutcome.linked(save: save, limitedFrom: limitedFrom)
        switch origin {
        case .firstRun:
            outcome = result
            step = .closed
            return [.recordRequest(receipt ?? HealthReceipt(wordsVersion: HealthWords.consentVersion)), .close]
        case .newTracker:
            // New tracker makes the tracker and toasts its own words (25 §3.2).
            outcome = result
            step = .closed
            return [.apply(apply(receipt: receipt, limitedFrom: limitedFrom, tracker: tracker)), .close]
        case .settings, .takeOver:
            if addsTypes {
                outcome = result
                step = .outcome
                return [.apply(apply(receipt: receipt, limitedFrom: limitedFrom, tracker: tracker)), .haptic(.success),
                        .announce(HealthWords.outcomeTitle(tracker: trackerName, takeOver: origin == .takeOver, words(cal)))]
            }
            // It asked nothing: only removals or only copying (25 §4.7's foot).
            step = .closed
            guard changed else { return [.close] }
            // A stop alone toasts what stopped; one that came with copying
            // agreed to is a larger change, `Saved.` (§4.3's foot).
            let toast = stopping.flatMap { stopping -> String? in
                guard consent == nil else { return nil }
                return HealthWords.stopToast(stopping, tracker: trackerName, deleted: deletesCopied(tracker) ? tracker.copiedCount : 0,
                                             removed: removesSaved ? savedCount ?? 0 : 0, words(cal))
            } ?? HealthWords.saved
            return [.apply(apply(receipt: nil, limitedFrom: nil, tracker: tracker)), .toast(toast), .close]
        }
    }

    /// Apple Health did not answer with a link: nothing is written. First
    /// run and New tracker go on without one (25 §3.1, §3.2 step 3), but a
    /// failed request in New tracker shows the outcome, with `Try again`.
    private mutating func notLinked(_ result: HealthOutcome, title: String) -> [HealthFlowEffect] {
        outcome = result
        if origin == .firstRun || (origin == .newTracker && result != .failed) {
            step = .closed
            return [.close]
        }
        step = .outcome
        return [.announce(title)]
    }

    private mutating func close() -> [HealthFlowEffect] {
        step = .closed
        return [.close]
    }

    /// Whether the change adds a type for Apple Health to read or save,
    /// which is what gets an outcome.
    private var addsTypes: Bool { !requestRead.isEmpty || !requestSave.isEmpty }

    /// Whether there is anything to write at all.
    private var changed: Bool {
        guard let original else { return true }
        return requestAll || consent != nil || !Self.same(original, choice)
    }

    private func apply(receipt: HealthReceipt?, limitedFrom: String?, tracker: HealthTrackerFacts) -> HealthApply {
        let link = choice.direction == nil ? nil : choice
        let metric = Self.metric(of: (link ?? original ?? choice).preset)
        return HealthApply(
            choice: link, linkIn: HealthPolicy.linkLivesInRecord(metric) ? .record : .device, consent: consent,
            stopCopying: original.map(Self.copies) == true && !Self.copies(choice), deleteCopied: deletesCopied(tracker),
            removeSaved: removesSaved, receiptRequest: receipt, limitedFrom: limitedFrom)
    }

    /// `Delete them`: only where the stop step offered the radio, for a
    /// stop with copied entries there that ends reading or copying (every
    /// stop but saving's alone, 25 §4.3).
    private func deletesCopied(_ tracker: HealthTrackerFacts) -> Bool {
        guard !keepCopied, tracker.copiedCount > 0, let stopping else { return false }
        return stopping != .saving
    }

    /// `Also remove …`: only where saving stops.
    private var removesSaved: Bool {
        removeSaved && (original?.save ?? false) && !choice.save
    }

    /// What this device showed and asked, once Apple Health was asked.
    private var receiptRequest: HealthReceipt {
        HealthReceipt(explainedAt: explainedAt, wordsVersion: HealthWords.consentVersion, requestedRead: requestRead,
                      requestedSave: requestSave, requestedAt: requestedAt)
    }

    /// The copy step's consent (25 §4.4, §9.2): from today, and the earlier
    /// days this device shows when the box was ticked.
    private func makeConsent(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> CopyConsent {
        let today = cal.dayKey(now)
        let past = choice.copyPast ? pastDay(today: today) : nil
        // Agreeing to copy beside another device, the person read the
        // take-over sentence, wherever the sheet was opened from.
        return CopyConsent(confirmedAt: ISOTime.string(now), wordsVersion: HealthWords.consentVersion, from: today,
                           copyPast: past != nil, pastFrom: past, repo: tracker.repo, origin: copyTakesOver ? .takeOver : consentOrigin)
    }

    private var consentOrigin: ConsentOrigin {
        switch origin {
        case .newTracker: .newTracker
        case .settings: .settings
        case .takeOver: .takeOver
        case .firstRun: .firstRun
        }
    }

    /// `pastFrom`, when it is a day before today.
    private func pastDay(today: String) -> String? {
        guard let pastFrom, LocalDay.isValid(pastFrom), LocalDay.isValid(today), pastFrom < today else { return nil }
        return pastFrom
    }

    /// The words' context for the flow's own sentences, which name the
    /// tracker and the device.
    private func words(_ cal: JSCalendar) -> HealthWords.Context {
        HealthWords.Context(device: device, dates: DateWords(locale: locale, cal: cal), spaces: false)
    }

    // MARK: The choice's rules

    /// The metric a preset reads. An id that is no preset is taken as a
    /// metric, which the policy reads as sensitive unless it is an
    /// everyday one.
    static func metric(of preset: String) -> String {
        HealthPresets.preset(preset)?.metric ?? preset
    }

    /// Whether the person may save what they log for this preset: an
    /// everyday type with a place in Apple Health, and a row that saves
    /// (25 §2.5's save line).
    static func canSave(_ preset: String) -> Bool {
        HealthPolicy.maySave(metric(of: preset)) && HealthMapping.row(preset)?.canSave == true
    }

    /// The choice as the preset allows it: no saving where it cannot save,
    /// figures on the device where they cannot be copied (a sensitive type,
    /// copying switched off, a link that reads nothing), and no copy-past
    /// without copying.
    static func normalized(_ c: HealthChoice, copying: Bool) -> HealthChoice {
        var c = c
        if !canSave(c.preset) { c.save = false }
        let flags = HealthFlags(copying: copying, minimumWordsVersion: HealthWords.consentVersion)
        if !c.read || !HealthPolicy.mayCopy(metric(of: c.preset), flags: flags) { c.destination = .device }
        if c.destination == .device { c.copyPast = false }
        return c
    }

    static func copies(_ c: HealthChoice) -> Bool {
        c.read && c.destination == .tracker
    }

    /// Two choices that write the same link: the preset, the boxes and,
    /// for one that reads, where its figures go.
    static func same(_ a: HealthChoice, _ b: HealthChoice) -> Bool {
        JSText.utf8Equal(a.preset, b.preset) && a.read == b.read && a.save == b.save && (!a.read || a.destination == b.destination)
    }

    private static func unique(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        return ids.filter { seen.insert($0).inserted }
    }
}
