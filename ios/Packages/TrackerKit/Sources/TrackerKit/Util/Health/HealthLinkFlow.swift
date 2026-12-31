// The link sheet's steps (docs/ios/port/25-health-opt-in.md §4, §9.4):
// choosing, stopping, agreeing to copy, the explainer, Apple's sheet and what
// came of it. Pure: the sheet sends what the person did and what Apple Health
// answered, draws `step`, and carries out the effects.
//
// NOTHING IS WRITTEN UNTIL THE END. Every step only gathers; the one `.apply`
// effect carries the whole change, after Apple Health has answered when it had
// to be asked. Cancelling, a refusal to start and Apple Health being
// restricted leave everything as it was.
//
// THE ORDER is what §4.1 draws: anything turned off is confirmed first, then
// copying (a consent, §4.4), then the explainer and Apple's sheet, and only
// when a type is new here and Apple Health would ask. A change that added
// nothing to read or save ends with a toast instead of an outcome.
//
// HOW FAR BACK (26 §1) comes last, since Apple Health tells nothing before it
// was asked, and only where reading is new here and it shares something from
// before the start. Its box is a consent of its own, for the past alone:
// left off, what was agreed a step before stands word for word.
//
// The explainer has no way out but Apple's sheet, as the HIG asks of a
// pre-alert screen: `.cancel` does nothing there.

import Foundation

/// What Apple's sheet came to. It never says what was refused to a read.
public enum HealthSystemResult: Sendable, Hashable {
    /// `past`: what `TrackerStore.healthPast` gave, while the flow wanted it.
    case completed(save: HealthSaveStatus, limitedFrom: String?, past: HealthPastStep? = nil), restricted, unavailable, failed
}

/// What the last step says (§4.7).
public enum HealthOutcome: Sendable, Hashable {
    case linked(save: HealthSaveStatus, limitedFrom: String?), restricted, unavailable, failed
}

/// Something being turned off (§4.3), in the order a message says them.
public enum HealthStop: String, Sendable, Hashable, CaseIterable {
    /// Reading and saving, both.
    case all
    case reading, saving, copying
}

public enum HealthFlowEvent: Sendable, Hashable {
    case setPreset(String), setRead(Bool), setSave(Bool), setDestination(HealthWhere), setCopyPast(Bool)
    /// Next. The sheet asks Apple Health first: whether it would show its own
    /// sheet for what this choice adds, and, for when it wouldn't, what it
    /// already allows. `past` as in `HealthSystemResult.completed`, when
    /// Apple Health would ask nothing.
    case next(request: HealthRequestStatus, save: HealthSaveStatus = .notApplicable, limitedFrom: String? = nil,
              past: HealthPastStep? = nil)
    case confirmStop(keepCopied: Bool, removeSaved: Bool), cancelStop
    /// `notNow` is origin `.scope`'s way out of the copy step.
    case confirmCopy, keepOnDevice, notNow
    case continueToSystem, systemFinished(HealthSystemResult), retry, done, cancel
    /// How far back (26 §1.2): a card, and the date row's day.
    case setRange(HealthPastRange), setDay(String)
    /// The list's: one workout by its rkey, or all that are listed.
    case tick(String, Bool), tickAll(Bool)
    /// The list `HealthPastStep.isReading` asked for; nil when it couldn't be read.
    case pastRead([HealthPastWorkout]?)
    /// Next or Save, on that step.
    case choosePast
}

/// One change to write (§9.5): the receipt first, then the record, then the
/// copying.
public struct HealthApply: Sendable, Hashable {
    /// nil unlinks.
    public var choice: HealthChoice?
    /// The record (everyday) or this device's file (sensitive). A link in the
    /// other place, from the type it was before, goes.
    public var linkIn: HealthLinkSource
    /// The record's link stays as it is, whatever `choice` says: this device
    /// joins in with it, asks again, or agrees to more, and what it chose for
    /// itself is no other device's business.
    public var keepsRecord: Bool
    /// A new copy consent for this device.
    public var consent: CopyConsent?
    public var stopCopying: Bool
    /// Delete the entries it copied; else they stay.
    public var deleteCopied: Bool
    /// Delete what the app saved to Apple Health.
    public var removeSaved: Bool
    /// What was asked, when Apple Health was; its `copy` is nil, and
    /// `consent` goes there.
    public var receiptRequest: HealthReceipt?
    /// The first whole local day shared, when that is limited. nil clears what
    /// the device keeps only with a `receiptRequest`; without one Apple Health
    /// wasn't asked, and nil says nothing.
    public var limitedFrom: String?
    /// How far back, or which past workouts (26 §3.1); nil says nothing.
    public var past: HealthPastChoice?

    public init(choice: HealthChoice?, linkIn: HealthLinkSource, keepsRecord: Bool = false, consent: CopyConsent? = nil,
                stopCopying: Bool = false, deleteCopied: Bool = false, removeSaved: Bool = false,
                receiptRequest: HealthReceipt? = nil, limitedFrom: String? = nil, past: HealthPastChoice? = nil) {
        self.choice = choice
        self.linkIn = linkIn
        self.keepsRecord = keepsRecord
        self.consent = consent
        self.stopCopying = stopCopying
        self.deleteCopied = deleteCopied
        self.removeSaved = removeSaved
        self.receiptRequest = receiptRequest
        self.limitedFrom = limitedFrom
        self.past = past
    }
}

public enum HealthFlowEffect: Sendable, Hashable {
    /// Show Apple's sheet for these metric ids and workout trackers' reads.
    case requestAccess(read: Set<String>, save: Set<String>, workouts: [HealthWorkoutReads])
    case apply(HealthApply)
    /// First run: kept until the trackers it was asked for are made.
    case recordRequest(HealthReceipt)
    case haptic(HapticIntent), announce(String), toast(String)
    /// The sheet goes; `step` is `.closed`.
    case close
}

public struct HealthLinkFlow: Sendable, Hashable {
    /// `scope`: a workout tracker whose settings now copy, or read, more.
    public enum Origin: String, Sendable, Hashable { case newTracker, settings, takeOver, firstRun, scope }
    public enum Step: String, Sendable, Hashable {
        case choose, confirmStop, confirmCopy, explain, waiting, history, outcome, closed
    }

    public var origin: Origin
    public var step: Step
    /// How it stands on this device before; nil when Apple Health isn't used here.
    public var original: HealthChoice?
    public var choice: HealthChoice
    public var device: DeviceWord
    /// Why Next stayed.
    public var blocker: String?
    public var outcome: HealthOutcome?
    /// The first day of figures already shown here, before today: the copy
    /// step offers those days, and a consent to copy them starts there. nil
    /// where there are none, and then `copyPast` agrees to no day.
    public var firstDayHere: String?
    /// The past workouts shown here, by rkey, which the copy step's own box
    /// agrees to beside the days from `firstDayHere`.
    public var pickedHere: Set<String> = []
    /// How far back: while `step` is `.history`, and on the outcome after it;
    /// else nil.
    public var past: HealthPastStep?

    /// First run's other presets, after `choice`.
    private var others: [HealthChoice] = []
    /// The step it opened on: with no Choose behind it, "Keep using it" closes.
    private var opening: Step = .choose
    /// Ask for everything `choice` uses again, not only what it adds.
    private var asksAgain = false
    /// The consent origin `.scope` renews: its days stay as they were agreed.
    private var renewing: CopyConsent?

    // What the steps gathered.
    private var request: HealthRequestStatus = .unknown
    private var known: HealthOutcome = .linked(save: .notApplicable, limitedFrom: nil)
    private var keepCopied = true
    private var removeSaved = false
    private var consent: CopyConsent?
    private var explainedAt: String?
    /// How far back, as Apple Health's answer brought it, until its step opens.
    private var offered: HealthPastStep?
    /// What was asked, while that step is answered.
    private var asked: HealthReceipt?
    /// This device's consent before, which a later change's box adds to.
    private var held: CopyConsent?
    /// How the reader writes a count, from the event at hand.
    private var locale = Units.enUS

    public init(origin: Origin, original: HealthChoice?, choice: HealthChoice, device: DeviceWord) {
        self.origin = origin
        self.step = .choose
        self.original = original
        self.choice = choice
        self.device = device
    }

    /// First run: the presets of the ideas ticked, all asked for at once.
    /// Their figures stay on this device; nil when none is ticked.
    public static func firstRun(_ presets: [HealthPreset], device: DeviceWord) -> HealthLinkFlow? {
        let choices = presets.map {
            HealthChoice(preset: $0.id, read: true, save: false, destination: .device, copyPast: false)
        }
        guard let first = choices.first else { return nil }
        var flow = HealthLinkFlow(origin: .firstRun, original: nil, choice: first, device: device)
        flow.others = Array(choices.dropFirst())
        return flow
    }

    /// "Stop using Apple Health": opens on the stop step, with nothing chosen.
    public static func stopping(_ original: HealthChoice, device: DeviceWord) -> HealthLinkFlow {
        var choice = original
        choice.read = false
        choice.save = false
        var flow = HealthLinkFlow(origin: .settings, original: original, choice: choice, device: device)
        flow.open(on: .confirmStop)
        return flow
    }

    /// "Use Apple Health again" (§5.2): this device has to be asked again for
    /// what the tracker already uses, so it opens on the explainer.
    public static func askingAgain(_ choice: HealthChoice, device: DeviceWord) -> HealthLinkFlow {
        var flow = HealthLinkFlow(origin: .settings, original: choice, choice: choice, device: device)
        // A link that does nothing in this build has nothing to ask for.
        guard choice.direction != nil else { return flow }
        flow.asksAgain = true
        flow.request = .shouldRequest
        flow.open(on: .explain)
        return flow
    }

    /// "Copy from this iPhone too" (§5.2): it reads here already, and another
    /// device copies. Opens on the copy step, in the take-over's words.
    public static func copyingHere(_ choice: HealthChoice, device: DeviceWord) -> HealthLinkFlow {
        var (here, both) = (choice, choice)
        here.destination = .device
        both.destination = .tracker
        var flow = HealthLinkFlow(origin: .takeOver, original: here, choice: both, device: device)
        flow.request = .unnecessary
        flow.open(on: .confirmCopy)
        return flow
    }

    /// "Change how far back" or "Choose earlier runs" (26 §1.4): opens on that
    /// step, for what is linked already. `held` is this device's consent.
    public static func history(_ choice: HealthChoice, past: HealthPastStep, held: CopyConsent?, device: DeviceWord) -> HealthLinkFlow {
        var flow = HealthLinkFlow(origin: .settings, original: choice, choice: choice, device: device)
        flow.past = past
        flow.held = held
        flow.open(on: .history)
        return flow
    }

    /// Origin `.scope`, after a workout tracker's settings are saved (§3.3) or
    /// from "Review what’s copied": the copy step when this device copies and
    /// its receipt no longer covers what the tracker would, else the explainer
    /// when Apple Health would ask for a type the change added. nil when
    /// neither applies.
    public static func scopeStart(entry: HealthDeviceEntry?, link: HealthLink?, tracker: HealthTrackerFacts,
                                  request: HealthRequestStatus, flags: HealthFlags,
                                  device: DeviceWord) -> HealthLinkFlow? {
        guard let entry, entry.syncHere, let link, tracker.scope != nil, tracker.exists, tracker.pausedFor == nil,
              link.direction == .read || link.direction == .both, HealthGate.fillsIn(link, tracker) else { return nil }
        let hold = HealthGate.copyHold(link: link, source: .record, entry: entry, tracker: tracker, flags: flags)
        guard hold == .widened || request != .unnecessary else { return nil }
        let preset = HealthPresets.preset(of: link, trackerURI: tracker.uri, sport: tracker.sport)
        let choice = HealthChoice(link: link, preset: preset.id)
        var flow = HealthLinkFlow(origin: .scope, original: choice, choice: choice, device: device)
        flow.asksAgain = true
        flow.request = request
        flow.renewing = entry.receipt?.copy
        flow.open(on: hold == .widened ? .confirmCopy : .explain)
        return flow
    }

    private mutating func open(on step: Step) {
        self.step = step
        opening = step
    }

    // MARK: What the steps draw

    /// What Next would turn off (§4.3), in the message's order. Reading's
    /// stop says copying's too.
    public var stops: [HealthStop] {
        guard let was = original?.settled else { return [] }
        let now = choice.settled
        if was.direction == .both, now.direction == nil { return [.all] }
        var out: [HealthStop] = []
        if was.read, !now.read { out.append(.reading) }
        if was.save, !now.save { out.append(.saving) }
        if was.copies, now.read, !now.copies { out.append(.copying) }
        return out
    }

    /// Do figures only this device has leave the tracker? The stop step says so.
    public var losesFigures: Bool {
        guard let was = original?.settled else { return false }
        return was.read && !was.copies && !choice.read
    }

    /// Every preset it is about: one, but in first run.
    public var presets: [HealthPreset] {
        ([choice] + others).compactMap { HealthPresets.preset($0.preset) }
    }

    /// The metric ids it would ask to read and to save: only what this change
    /// adds, unless it is asking again.
    public var asks: (read: [String], save: [String]) {
        let was = asksAgain ? nil : original
        var read: [String] = [], save: [String] = []
        for c in [choice] + others {
            guard let metric = HealthPresets.preset(c.preset)?.metric else { continue }
            let same = was?.preset == c.preset
            if c.read, !(same && was?.read == true), !read.contains(metric) { read.append(metric) }
            if c.save, !(same && was?.save == true), !save.contains(metric) { save.append(metric) }
        }
        return (read, save)
    }

    /// Does this link have the step How far back (26 §1.1's first two
    /// conditions)? `TrackerStore.healthPast` is asked only when it does.
    public var wantsPast: Bool {
        guard [.newTracker, .settings, .takeOver].contains(origin), !asksAgain, choice.read else { return false }
        guard let original, original.read else { return true }
        return original.preset != choice.preset
    }

    /// The step's copy box: from which day, and how many workouts (0 for days
    /// and sessions). nil: no box, since this device doesn't copy it, or what
    /// is chosen has nothing earlier that isn't agreed to.
    public var pastBox: (from: String, count: Int)? { uncovered.map { ($0.from, $0.picked.count) } }

    private var uncovered: (from: String, picked: Set<String>)? {
        guard step == .history, choice.settled.copies, HealthPresets.preset(choice.preset)?.isSensitive == false,
              let consent = consent ?? held else { return nil }
        return past?.uncovered(by: consent)
    }

    /// Does the change copy where it didn't, so it has to be agreed?
    private var addsCopying: Bool {
        let now = choice.settled
        guard now.copies else { return false }
        guard let was = original?.settled else { return true }
        return !was.copies || was.preset != now.preset
    }

    // MARK: Events

    /// What the person did, or Apple Health answered. An event that doesn't
    /// belong to the step does nothing.
    public mutating func send(_ event: HealthFlowEvent, now: Date, cal: JSCalendar, locale: Locale, tracker: HealthTrackerFacts,
                              flags: HealthFlags) -> [HealthFlowEffect] {
        self.locale = locale
        switch (step, event) {
        case (.choose, .setPreset(let id)): setPreset(id, tracker: tracker)
        case (.choose, .setRead(let on)):
            guard !on || !tracker.hasOtherReader else { return [] }
            choice.read = on
            blocker = nil
        case (.choose, .setSave(let on)):
            guard !on || HealthPresets.preset(choice.preset)?.canSave == true else { return [] }
            choice.save = on
            blocker = nil
        case (.choose, .setDestination(let to)):
            guard to == .device || mayCopy(flags) else { return [] }
            choice.destination = to
            blocker = nil
        case (.choose, .setCopyPast(let on)), (.confirmCopy, .setCopyPast(let on)):
            choice.copyPast = on

        case (.choose, .next(let request, let save, let limitedFrom, let past)):
            self.request = request
            offered = past
            known = .linked(save: choice.save ? save : .notApplicable, limitedFrom: choice.read ? limitedFrom : nil)
            // A take-over starts from the record, which may copy what this build can't.
            if addsCopying, !mayCopy(flags) { choice.destination = .device }
            return next(now: now, cal: cal, tracker: tracker)

        case (.confirmStop, .confirmStop(let keepCopied, let removeSaved)):
            self.keepCopied = keepCopied
            self.removeSaved = removeSaved
            return afterStop(now: now, cal: cal, tracker: tracker)
        case (.confirmStop, .cancelStop), (.confirmStop, .cancel):
            if opening == .choose { step = .choose } else { return close() }

        case (.confirmCopy, .confirmCopy) where choice.copies && mayCopy(flags):
            consent = newConsent(now: now, cal: cal, tracker: tracker)
            return afterCopy(now: now, cal: cal, tracker: tracker)
        case (.confirmCopy, .keepOnDevice) where origin != .scope:
            choice.destination = .device
            choice.copyPast = false
            // Already so on this device, and nothing else asked for: nothing to write.
            if stops.isEmpty, !adds, original?.settled == choice.settled { return close() }
            return afterCopy(now: now, cal: cal, tracker: tracker)
        case (.confirmCopy, .notNow) where origin == .scope, (.confirmCopy, .cancel), (.choose, .cancel):
            return close()

        case (.explain, .continueToSystem):
            explainedAt = ISOTime.string(now)
            step = .waiting
            return [ask(tracker)]
        case (.waiting, .systemFinished(let result)):
            return finished(result, now: now, tracker: tracker)

        case (.history, .setRange(let range)):
            return change { step in
                guard step.cards(today: step.today, cal: step.cal).contains(where: { $0.range == range }) else { return }
                step.range = range
            }
        case (.history, .setDay(let day)) where CheckinModel.number(ofDay: day) != nil:
            return change { $0.day = $0.clamped(day, cal: $0.cal) }
        case (.history, .tick(let rkey, let on)):
            _ = change { step in
                if step.found?.contains(where: { $0.rkey == rkey && $0.canTick }) == true { step.ticks[rkey] = on }
            }
        case (.history, .tickAll(let on)) where past?.found != nil:
            var ticked = 0
            _ = change { step in
                for w in step.listed where w.canTick {
                    step.ticks[w.rkey] = on
                    if on { ticked += 1 }
                }
            }
            return [.announce(HealthWords.pastTicked(ticked, HealthPresets.known(choice.preset), locale: locale))]
        case (.history, .setCopyPast(let on)):
            // Only while the box is there to be ticked.
            _ = change { $0.copyPast = on }
        case (.history, .pastRead(let found)):
            return read(found)
        case (.history, .retry) where past?.hasFailed == true:
            _ = change { step in
                step.hasFailed = false
                step.isReading = step.wantsList
            }
        case (.history, .choosePast):
            return choosePast(now: now, tracker: tracker, flags: flags)
        case (.history, .done) where past?.first == nil, (.history, .cancel):
            return close()

        case (.outcome, .retry) where outcome == .failed:
            // The explainer was shown already.
            outcome = nil
            step = .waiting
            return [ask(tracker)]
        case (.outcome, .done), (.outcome, .cancel):
            return close()
        default:
            break
        }
        return []
    }

    private mutating func setPreset(_ id: String, tracker: HealthTrackerFacts) {
        // Fixed once figures are copied in: they'd be another type's.
        guard let preset = HealthPresets.preset(id), tracker.copiedCount == 0 || original == nil else { return }
        choice.preset = id
        if !preset.canSave { choice.save = false }
        if preset.isSensitive { choice.destination = .device }
        blocker = nil
    }

    private func mayCopy(_ flags: HealthFlags) -> Bool {
        HealthPolicy.mayCopy(HealthPresets.preset(choice.preset)?.metric ?? "", flags: flags)
    }

    private var adds: Bool {
        let (read, save) = asks
        return !read.isEmpty || !save.isEmpty
    }

    private var wouldAsk: Bool { adds && request != .unnecessary }

    /// Why this device can't fill the tracker in with what is chosen, which a
    /// take-over takes from the record: another tracker reads its sport here,
    /// or this build knows no such type or sport. nil when it can.
    private func cannotRead(_ tracker: HealthTrackerFacts) -> String? {
        guard choice.read else { return nil }
        guard let preset = HealthPresets.preset(choice.preset) else { return HealthWords.cannotRead }
        return tracker.hasOtherReader ? HealthWords.readTaken(preset, by: tracker.readerName ?? "", device) : nil
    }

    // MARK: From step to step

    private mutating func next(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        blocker = nil
        let on = ([choice] + others).contains { $0.direction != nil }
        if !on {
            blocker = HealthWords.chooseBlocker
        } else if origin == .settings, original?.settled == choice.settled {
            blocker = HealthWords.unchangedBlocker
        } else {
            blocker = cannotRead(tracker)
        }
        if let blocker { return [.announce(blocker)] }
        if !stops.isEmpty {
            step = .confirmStop
            return []
        }
        return afterStop(now: now, cal: cal, tracker: tracker)
    }

    private mutating func afterStop(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        if addsCopying {
            step = .confirmCopy
            return []
        }
        return afterCopy(now: now, cal: cal, tracker: tracker)
    }

    private mutating func afterCopy(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        // Another tracker may have taken the sport since Next, or since the sheet opened here.
        if let reason = cannotRead(tracker) {
            blocker = reason
            return [.announce(reason)]
        }
        blocker = nil
        if wouldAsk {
            step = .explain
            return []
        }
        return settle(asked: nil, now: now, tracker: tracker)
    }

    // MARK: How far back (26 §1.2)

    /// Everything else is settled: that is asked where there is a past to
    /// choose from, and else the change is written.
    private mutating func settle(asked: HealthReceipt?, now: Date, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        guard wantsPast, let offered, offered.first != nil else { return finish(asked: asked, now: now, tracker: tracker) }
        self.asked = asked
        past = offered
        step = .history
        return []
    }

    /// Changes the step, and what follows from it: the box goes off when it was
    /// ticked for less or isn't there any more, and the list is wanted, or
    /// said again, when another card or day changes what it has.
    private mutating func change(_ body: (inout HealthPastStep) -> Void) -> [HealthFlowEffect] {
        guard var next = past else { return [] }
        blocker = nil
        let was = (range: next.range, firstDay: next.firstDay)
        body(&next)
        let moved = next.range != was.range || next.firstDay != was.firstDay
        if Analytics.precedes(next.firstDay, was.firstDay) { next.copyPast = false }
        if moved {
            next.isReading = next.wantsList
            next.hasFailed = false
        }
        past = next
        if uncovered == nil { past?.copyPast = false }
        return moved ? announced : []
    }

    /// How many the list has, for a screen reader.
    private var announced: [HealthFlowEffect] {
        guard let past, past.sport != nil, past.range != .start, past.found != nil else { return [] }
        return [.announce(HealthWords.pastFound(past.listed.count, HealthPresets.known(choice.preset), locale: locale))]
    }

    /// The list, or that it couldn't be read. An answer that comes after the
    /// first card was chosen is kept for when another is.
    private mutating func read(_ found: [HealthPastWorkout]?) -> [HealthFlowEffect] {
        guard past?.sport != nil, found != nil || past?.isReading == true else { return [] }
        _ = change { step in
            step.found = found ?? step.found
            step.hasFailed = found == nil
            step.isReading = false
        }
        return found == nil ? [] : announced
    }

    /// Next, or Save on a later change.
    private mutating func choosePast(now: Date, tracker: HealthTrackerFacts, flags: HealthFlags) -> [HealthFlowEffect] {
        guard let past, past.first != nil, !past.wantsList else { return [] }
        let chosen = past.choice
        let box = past.copyPast && mayCopy(flags) ? uncovered : nil
        // Another tracker may have taken the sport while the list was read.
        blocker = opening == .history && chosen == nil && box == nil ? HealthWords.unchangedBlocker : cannotRead(tracker)
        if let blocker { return [.announce(blocker)] }
        if let box, let agreed = consent ?? held {
            consent = HealthPast.renewed(agreed, from: box.from, picked: box.picked, confirmedAt: ISOTime.string(now))
        }
        // What isn't chosen isn't agreed to either.
        if let chosen { consent = consent.map { HealthPast.cut($0, to: chosen) } }
        return finish(asked: asked, now: now, tracker: tracker)
    }

    private func ask(_ tracker: HealthTrackerFacts) -> HealthFlowEffect {
        let (read, save) = asks
        let workout = read.contains(HealthMetric.workout.rawValue) ? tracker.reads : nil
        return .requestAccess(read: Set(read), save: Set(save), workouts: workout.map { [$0] } ?? [])
    }

    /// The consent as it is agreed now (§9.2). Origin `.scope` agrees to more
    /// of the same copying, so its days stay.
    private func newConsent(now: Date, cal: JSCalendar, tracker: HealthTrackerFacts) -> CopyConsent {
        let today = cal.dayKey(now)
        var c = CopyConsent(metric: HealthPresets.known(choice.preset).metric, sport: tracker.sport,
                            confirmedAt: ISOTime.string(now),
                            wordsVersion: HealthWords.consentVersion, from: today, copyPast: false, repo: tracker.repo,
                            origin: consentOrigin, scope: tracker.scope)
        if let renewing {
            c.from = renewing.from
            c.copyPast = renewing.copyPast
            c.pastFrom = renewing.pastFrom
            c.pastCopiedAt = renewing.pastCopiedAt
            c.picked = renewing.picked
            c.pastDone = renewing.pastDone
            c.pastDeleted = renewing.pastDeleted
        } else if choice.copyPast {
            if let first = firstDayHere, !HealthGate.isOnOrAfter(first, today) {
                c.copyPast = true
                c.pastFrom = first
            }
            // By name: not every workout since the oldest of them.
            if tracker.sport != nil, !pickedHere.isEmpty { c.picked = pickedHere }
        }
        return c
    }

    private var consentOrigin: ConsentOrigin {
        switch origin {
        case .newTracker: .newTracker
        case .settings: .settings
        case .takeOver: .takeOver
        case .firstRun: .firstRun
        case .scope: .scope
        }
    }

    private mutating func finished(_ result: HealthSystemResult, now: Date, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        switch result {
        case .completed(let save, let limitedFrom, let past):
            offered = past
            let (read, saved) = asks
            known = .linked(save: choice.save || others.contains(where: \.save) ? save : .notApplicable,
                            limitedFrom: limitedFrom)
            let receipt = HealthReceipt(explainedAt: explainedAt, wordsVersion: HealthWords.consentVersion,
                                        requestedRead: read, requestedSave: saved, requestedAt: ISOTime.string(now))
            return settle(asked: receipt, now: now, tracker: tracker)
        case .restricted: outcome = .restricted
        case .unavailable: outcome = .unavailable
        case .failed: outcome = .failed
        }
        // Nothing is written. A tracker being made goes on without a link, and
        // first run without them; either may still try again after a failure.
        if origin == .firstRun || (origin == .newTracker && outcome != .failed) { return close() }
        step = .outcome
        return [.announce(HealthWords.outcomeTitle(outcome ?? .failed, name: tracker.name, takeOver: origin == .takeOver,
                                                   device))]
    }

    /// Writes the change, and says so: the outcome when Apple Health reads or
    /// saves something new here, else a toast.
    private mutating func finish(asked: HealthReceipt?, now: Date, tracker: HealthTrackerFacts) -> [HealthFlowEffect] {
        outcome = known
        if origin == .firstRun {
            return (asked.map { [.recordRequest($0)] } ?? []) + close()
        }
        let stopped = stops
        let change = HealthFlowEffect.apply(apply(asked: asked, stopped: stopped))
        if origin == .newTracker { return [change] + close() }
        if asked != nil || (adds && !asksAgain) {
            step = .outcome
            return [change, .haptic(.success),
                    .announce(HealthWords.outcomeTitle(known, name: tracker.name, takeOver: origin == .takeOver, device))]
        }
        outcome = nil
        return [change, .toast(toast(stopped, tracker))] + close()
    }

    private func apply(asked: HealthReceipt?, stopped: [HealthStop]) -> HealthApply {
        let settled = choice.settled
        let metric = HealthPresets.known(choice.preset).metric
        let copied = original?.settled.copies == true
        // The entries go only with the copying, the samples only with the saving.
        let endsFilling = stopped.contains { $0 != .saving }
        let endsSaving = stopped.contains(.all) || stopped.contains(.saving)
        var limitedFrom: String?
        if case .linked(_, let from) = known { limitedFrom = from }
        return HealthApply(choice: settled.direction == nil ? nil : settled,
                           linkIn: HealthPolicy.linkLivesInRecord(metric) ? .record : .device,
                           keepsRecord: origin == .takeOver || asksAgain || opening == .history, consent: consent,
                           stopCopying: copied && !settled.copies && origin != .takeOver,
                           deleteCopied: endsFilling && !keepCopied, removeSaved: endsSaving && removeSaved,
                           receiptRequest: asked, limitedFrom: limitedFrom, past: past?.choice)
    }

    /// The samples removed aren't said here: that ends later, and can fail
    /// (`HealthWords.removedSamples`).
    private func toast(_ stopped: [HealthStop], _ tracker: HealthTrackerFacts) -> String {
        guard !stopped.isEmpty else { return HealthWords.savedToast }
        let deletes = !keepCopied && stopped.contains { $0 != .saving }
        return HealthWords.stoppedToast(stopped, name: tracker.name, device)
            + (deletes ? HealthWords.deletedEntries(tracker.copiedCount, sport: tracker.sport, locale: locale) : "")
    }

    private mutating func close() -> [HealthFlowEffect] {
        step = .closed
        past = nil
        return [.close]
    }
}
