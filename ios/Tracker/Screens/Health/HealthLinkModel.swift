// The link sheet's life (docs/ios/port/25-health-opt-in.md §4, §9.4):
// `HealthLinkFlow` decides what comes next, and this carries it out: asks
// Apple Health, shows its sheet, writes the change, and gives each step its
// words. The same sheet serves a tracker's settings, the Apple Health screen,
// New tracker, which writes the change itself once the tracker is made, and
// first run, which only asks.

import HealthKit
import Observation
import SwiftUI
import TrackerKit

/// What a change to a tracker's Apple Health reads and writes through.
@MainActor struct HealthTools {
    let store: TrackerStore
    let spaces: SpaceStore
    let groups: AtGroupStore
    let toasts: ToastCenter
    let clock: any StoreClock
    /// nil where there is no Apple Health, as in most sample accounts.
    let engine: HealthEngine?

    var words: HealthWords.Context {
        HealthWords.Context(device: store.healthDeviceWord, dates: DateWords(locale: clock.locale, cal: clock.cal), spaces: spaces.supported,
                            today: clock.cal.dayKey(clock.now()))
    }
}

extension EnvironmentValues {
    /// Apple Health on this device, for the sheet that asks for it.
    @Entry var healthEngine: HealthEngine? = nil
}

@MainActor @Observable final class HealthLinkModel: Identifiable {
    /// What is being linked.
    enum Subject {
        /// One of the account's trackers, by its AT-URI.
        case tracker(String)
        /// One New tracker is about to make, as it will be. What was settled
        /// comes back, once: no change when Apple Health couldn't be used, and
        /// no outcome either when the sheet was put away.
        case draft(TrackerRef, finish: (HealthApply?, HealthOutcome?) -> Void)
        /// The trackers first run is about to make, by name. What was asked
        /// comes back.
        case firstRun([String], finish: (HealthReceipt?, HealthOutcome) -> Void)
    }

    /// What Apple's sheet is asked to show, each time it is.
    struct Ask: Equatable {
        var number = 0
        var read: Set<HKObjectType> = []
        var share: Set<HKSampleType> = []
    }

    private(set) var flow: HealthLinkFlow
    /// The step that is drawn: once closed, the last one, while the sheet goes.
    private(set) var page: HealthLinkFlow.Step
    /// Apple Health is being asked something that takes a moment.
    private(set) var isBusy = false
    private(set) var ask = Ask()
    private(set) var isClosed = false
    /// Counts what is felt: the outcome.
    private(set) var successes = 0
    /// Counts the presses of Next that were stopped.
    private(set) var stopped = 0
    /// The tracker's first days have been read, so "nothing yet" is so.
    private(set) var hasRead = false
    /// How far back, as it is drawn: made once for each answer, since a list
    /// can hold thousands, and kept while the sheet goes.
    private(set) var history: History?

    // The stop step's own answers.
    var keepsCopied = true
    var removesSaved = false
    /// What this app saved to Apple Health from it; nil until counted.
    private(set) var saved: HealthSaved?

    @ObservationIgnored let tools: HealthTools
    @ObservationIgnored private let subject: Subject
    /// What a workout tracker's settings added that Apple Health never was
    /// asked for (origin `.scope`).
    @ObservationIgnored private let added: HealthWorkoutReads?
    /// The tracker as it was last seen, should it go, and while the sheet does.
    @ObservationIgnored private var last: HealthStanding?
    @ObservationIgnored private var receipt: HealthReceipt?
    @ObservationIgnored private var isApplied = false
    /// The past workouts being read; it ends with the sheet.
    @ObservationIgnored private var reading: Task<Void, Never>?
    /// None of the tracker's past is copied while this is open (26 §5.3).
    @ObservationIgnored private var isHolding = false

    init(_ flow: HealthLinkFlow, _ subject: Subject, tools: HealthTools, added: HealthWorkoutReads? = nil) {
        self.flow = flow
        page = flow.step
        self.subject = subject
        self.tools = tools
        self.added = added
        if case .tracker(let uri) = subject {
            tools.store.holdHealthPast(uri)
            isHolding = true
        }
        let earlier = standing?.earlier
        self.flow.firstDayHere = earlier?.agreesFrom
        self.flow.pickedHere = earlier?.picked ?? []
        if flow.step == .confirmStop { countSaved() }
        drawHistory()
    }

    /// Its page may go without the sheet being closed.
    isolated deinit { letGo() }

    /// The sheet behind one of the section's buttons; nil when there is
    /// nothing to open it on any more.
    convenience init?(_ action: HealthSectionAction, for tracker: TrackerRef, tools: HealthTools) {
        let at = tools.store.healthStanding(tracker), device = tools.store.healthDeviceWord
        let flow: HealthLinkFlow? = switch action {
        case .use: Self.linking(at)
        case .change: at.choice.map { HealthLinkFlow(origin: .settings, original: $0, choice: $0, device: device) }
        case .stop: at.choice.map { .stopping($0, device: device) }
        case .copyHere: at.choice.map { .copyingHere($0, device: device) }
        case .askAgain: at.choice.map { .askingAgain($0, device: device) }
        case .useHere: at.choice.map { HealthLinkFlow(origin: .takeOver, original: nil, choice: $0, device: device) }
        // A new tracker is another page, and what is copied is asked of Apple
        // Health first (`scope`).
        case .newTracker, .reviewCopied: nil
        // Its first day is asked of Apple Health first too (`history`), and
        // stopping the past copies asks nothing.
        case .history, .stopPast: nil
        }
        guard let flow else { return nil }
        self.init(flow, .tracker(tracker.uri), tools: tools)
    }

    /// A first link: it fills in, on this device only, until told otherwise.
    private static func linking(_ at: HealthStanding) -> HealthLinkFlow? {
        guard case .link(let presets) = at.offer, let first = presets.first else { return nil }
        let choice = HealthChoice(preset: first, read: !at.facts.hasOtherReader, save: false, destination: .device, copyPast: false)
        return HealthLinkFlow(origin: .settings, original: nil, choice: choice, device: at.device)
    }

    /// After a workout tracker's settings were saved (§3.3), or from "Review
    /// what’s copied": nil when nothing new is copied or read.
    static func scope(of tracker: TrackerRef, tools: HealthTools) async -> HealthLinkModel? {
        let store = tools.store, at = store.healthStanding(tracker)
        guard at.isUsedHere, let reads = at.facts.reads else { return nil }
        let request = await store.healthDeviceFacts(for: tracker).request
        guard let flow = HealthLinkFlow.scopeStart(entry: at.entry, link: at.link, tracker: at.facts, request: request, flags: at.flags,
                                                   device: at.device) else { return nil }
        return HealthLinkModel(flow, .tracker(tracker.uri), tools: tools, added: request == .unnecessary ? nil : await store.healthReadsUnasked(reads))
    }

    /// The same after a Save, when that changed what a workout tracker keeps
    /// or reads: a name saved later doesn't ask again what "Not now" put off.
    static func widened(_ tracker: TrackerRef, from before: HealthTrackerFacts, tools: HealthTools) async -> HealthLinkModel? {
        let after = tools.store.healthStanding(tracker).facts
        guard after.scope != before.scope || after.reads != before.reads else { return nil }
        return await scope(of: tracker, tools: tools)
    }

    /// "Change how far back" or "Choose earlier runs" (26 §1.4). nil when the
    /// link went meanwhile, and when Apple Health didn't answer, which a toast
    /// says.
    static func history(of tracker: TrackerRef, tools: HealthTools) async -> HealthLinkModel? {
        let store = tools.store
        guard let choice = store.healthStanding(tracker).choice else { return nil }
        store.holdHealthPast(tracker.uri)
        defer { store.releaseHealthPast(tracker.uri) }
        let past = await store.healthPast(choice, for: tracker)
        guard let now = store.tracker(byUri: tracker.uri) else { return nil }
        let at = store.healthStanding(now)
        guard at.isUsedHere, at.choice == choice else { return nil }
        guard let past else {
            tools.toasts.push(HealthWords.pastNoAnswer, .error)
            return nil
        }
        return HealthLinkModel(.history(choice, past: past, held: copying(at), device: at.device), .tracker(tracker.uri), tools: tools)
    }

    /// The agreement this device copies under. nil too while copying waits for
    /// something, which the section's own button comes first for.
    private static func copying(_ at: HealthStanding) -> CopyConsent? {
        guard let copy = at.entry?.receipt?.copy else { return nil }
        let decision = HealthGate.publish(link: at.link, source: at.source, entry: at.entry, tracker: at.facts, day: copy.from, mode: .forward,
                                          flags: at.flags)
        if case .publish = decision { return copy }
        return nil
    }

    // MARK: What it is about

    var standing: HealthStanding? {
        switch subject {
        case .tracker(let uri):
            guard !isClosed, let tracker = tools.store.tracker(byUri: uri) else { return last }
            let at = tools.store.healthStanding(tracker)
            last = at
            return at
        case .draft(let tracker, _): return tools.store.healthStanding(tracker)
        case .firstRun: return nil
        }
    }

    var facts: HealthTrackerFacts {
        if let standing { return standing.facts }
        guard case .firstRun(let names, _) = subject else { return HealthTrackerFacts(uri: "", name: "", repo: .publicRepo) }
        return HealthTrackerFacts(uri: "", name: names.first ?? "", repo: .publicRepo)
    }

    /// What the choice is now; what it was where that is all there is.
    var preset: HealthPreset? { HealthPresets.preset(flow.choice.preset) ?? flow.presets.first }

    private var device: DeviceWord { tools.store.healthDeviceWord }
    private var cal: JSCalendar { tools.clock.cal }

    // MARK: Events

    func send(_ event: HealthFlowEvent) {
        let was = flow.step
        let effects = flow.send(event, now: tools.clock.now(), cal: cal, locale: tools.clock.locale, tracker: facts, flags: tools.store.healthFlags)
        for effect in effects {
            guard perform(effect) else { return finish() }
        }
        if flow.step != .closed { page = flow.step }
        drawHistory()
        guard flow.step != was, !isClosed else { return }
        if flow.step == .confirmStop { countSaved() }
        AccessibilityNotification.ScreenChanged().post()
    }

    /// Next, on the choices.
    func next() { Task { await askFirst() } }

    /// Apple Health says whether it would show its own sheet, which decides
    /// the next step. First run and New tracker make their choices on pages of
    /// their own, so they begin here.
    func askFirst() async {
        guard !isBusy else { return }
        isBusy = true
        let asks = flow.asks, answer: HealthAnswer
        if asks.read.isEmpty, asks.save.isEmpty {
            answer = HealthAnswer(request: .unnecessary)
        } else {
            answer = await said(asks)
        }
        // With a sheet of Apple's to come, it is asked after that one.
        let past = answer.request == .unnecessary ? await askPast() : nil
        isBusy = false
        guard flow.step == .choose, !isClosed else { return }
        send(.next(request: answer.request, save: answer.save, limitedFrom: answer.limitedFrom, past: past))
        if flow.blocker != nil { stopped += 1 }
    }

    private func said(_ asks: (read: [String], save: [String])) async -> HealthAnswer {
        let workouts = asks.read.contains(HealthMetric.workout.rawValue) ? facts.reads.map { [$0] } ?? [] : []
        return await tools.store.askHealth(read: Set(asks.read), save: Set(asks.save), workouts: workouts)
    }

    /// What How far back opens with, where this link has that step.
    private func askPast() async -> HealthPastStep? {
        guard flow.wantsPast, let tracker = standing?.tracker else { return nil }
        return await tools.store.healthPast(flow.choice, for: tracker)
    }

    /// Next or Save, on How far back.
    func choosePast() {
        send(.choosePast)
        if flow.blocker != nil { stopped += 1 }
    }

    /// Makes what How far back draws, and reads its list when that is wanted.
    private func drawHistory() {
        guard flow.step == .history, let step = flow.past else { return }
        // The day it opened on, past midnight too, as the flow has it.
        history = History(step, box: flow.pastBox, today: history?.today ?? cal.dayKey(tools.clock.now()), cal: cal)
        guard step.isReading, reading == nil, let tracker = standing?.tracker else { return }
        reading = Task { [weak self, store = tools.store] in
            let found = await store.healthPastWorkouts(for: tracker)
            guard !Task.isCancelled, let self else { return }
            reading = nil
            send(.pastRead(found))
        }
    }

    /// - Returns: false when nothing could be kept, and the rest isn't so.
    private func perform(_ effect: HealthFlowEffect) -> Bool {
        switch effect {
        case .requestAccess(let read, let save, let workouts): show(read: read, save: save, workouts)
        case .apply(let change):
            isApplied = true
            if case .draft(_, let finish) = subject { finish(change, flow.outcome ?? .linked(save: .notApplicable, limitedFrom: nil)) }
            guard case .tracker(let uri) = subject else { break }
            guard tools.store.applyHealth(change, to: uri) else { return false }
            if change.choice?.read == true { read(uri) }
        case .recordRequest(let receipt): self.receipt = receipt
        case .haptic(let intent): if intent == .success { successes += 1 }
        case .announce(let words): AccessibilityNotification.Announcement(words).post()
        case .toast(let words): tools.toasts.push(words, .success)
        case .close: finish()
        }
        return true
    }

    private func finish() {
        guard !isClosed else { return }
        isClosed = true
        letGo()
        switch subject {
        case .tracker: break
        case .draft(_, let finish): if !isApplied { finish(nil, flow.outcome) }
        case .firstRun(_, let finish): if let outcome = flow.outcome { finish(receipt, outcome) }
        }
    }

    /// What outlives no sheet: the list being read, and the hold on copying.
    private func letGo() {
        reading?.cancel()
        reading = nil
        guard isHolding, case .tracker(let uri) = subject else { return }
        isHolding = false
        tools.store.releaseHealthPast(uri)
    }

    /// The outcome says there is nothing yet only once it has looked.
    private func read(_ uri: String) {
        hasRead = false
        Task {
            await tools.store.readHealth(uri)
            hasRead = true
        }
    }

    private func countSaved() {
        guard case .tracker(let uri) = subject, flow.original?.save == true, saved == nil else { return }
        Task { saved = await tools.store.healthSaved(uri) }
    }

    // MARK: Apple's sheet

    /// The system's store shows it from the explainer (`HealthLinkSheet`); a
    /// test's has no sheet, and only answers.
    private func show(read: Set<String>, save: Set<String>, _ workouts: [HealthWorkoutReads]) {
        guard let engine = tools.engine, engine.system == nil else {
            guard tools.engine != nil else { return send(.systemFinished(.unavailable)) }
            ask = Ask(number: ask.number + 1, read: HealthTypes.read(read, workouts: workouts), share: HealthTypes.share(save))
            return
        }
        Task {
            do {
                try await engine.sync.requestAccess(read: read, save: save, workouts: workouts)
                await answered(.success(true))
            } catch {
                await answered(.failure(error))
            }
        }
    }

    /// Apple's sheet closed. That it did says nothing of what was allowed.
    func answered(_ result: Result<Bool, any Error>) async {
        guard flow.step == .waiting else { return }
        switch result {
        case .success(true):
            let answer = await said(flow.asks), past = await askPast()
            send(.systemFinished(.completed(save: answer.save, limitedFrom: answer.limitedFrom, past: past)))
        case .success(false): send(.systemFinished(.failed))
        case .failure(let error): send(.systemFinished(Self.result(of: error)))
        }
    }

    static func result(of error: any Error) -> HealthSystemResult {
        if case HealthSyncError.unavailable = error { return .unavailable }
        return switch (error as? HKError)?.code {
        case .errorHealthDataRestricted: .restricted
        case .errorHealthDataUnavailable: .unavailable
        default: .failed
        }
    }
}

// MARK: - The steps' words

extension HealthLinkModel {
    var title: String {
        switch page {
        case .choose: HealthWords.sheetTitle(tracker: facts.name, takeOver: flow.origin == .takeOver, device)
        case .confirmStop: stop.title
        case .confirmCopy: copy.title
        case .explain, .waiting: HealthWords.explainerTitle
        case .history: HealthWords.pastTitle
        case .outcome, .closed:
            HealthWords.outcomeTitle(flow.outcome ?? .failed, name: facts.name, takeOver: flow.origin == .takeOver, device)
        }
    }

    // MARK: Choose

    /// The presets it could be, when there is more than one.
    var candidates: [HealthPreset] {
        guard let tracker = standing?.tracker else { return [] }
        let all = HealthPresets.candidates(for: tracker)
        return all.count > 1 ? all : []
    }

    /// What it uses is another type's once figures are copied in.
    var isPresetFixed: Bool { flow.original != nil && facts.copiedCount > 0 }

    /// The record's choices, on a take-over: another device made them.
    var recordRows: [HealthRowWords] {
        guard let at = standing, let link = at.link else { return [] }
        let summary = HealthGate.summary(link: link, source: at.source, entry: at.entry, tracker: at.facts, flags: at.flags)
        let as_ = HealthActiveLink(summary: summary, saving: summary.save ? .on : .off, nothingYet: false)
        return HealthWords.section(.active(as_), tracker: at.facts, tools.words)?.rows ?? []
    }

    func readLine(_ p: HealthPreset) -> String {
        HealthWords.readLine(p, saves: flow.choice.save, hasManualEntries: facts.hasManualEntries, heartRate: facts.reads?.readsHeartRate == true, device)
    }

    /// Why it can't be filled in here: another tracker reads the sport.
    func readLock(_ p: HealthPreset) -> String? {
        facts.hasOtherReader ? HealthWords.readTaken(p, by: facts.readerName ?? "", device) : nil
    }

    /// Whether figures of this type may be copied at all.
    var offersCopy: Bool { preset.map { HealthPolicy.mayCopy($0.metric, flags: tools.store.healthFlags) } ?? false }

    // MARK: Stop

    var stop: HealthConfirmWords {
        HealthWords.stopConfirm(flow.stops, stoppedPreset, tracker: facts.name, figuresGo: flow.losesFigures, device)
    }

    private var stoppedPreset: HealthPreset {
        (flow.original?.preset).flatMap(HealthPresets.preset) ?? preset ?? HealthPresets.all[0]
    }

    /// The entries it copied, while what is stopped is what copies them.
    var stopsCopied: (legend: String, delete: HealthCardWords)? {
        guard facts.copiedCount > 0, flow.stops.contains(where: { $0 != .saving }) else { return nil }
        return (HealthWords.copiedLegend(facts.copiedCount, sport: facts.sport, device, locale: tools.clock.locale),
                HealthWords.deleteCopied(others: standing?.otherCopies ?? 0, sport: facts.sport, locale: tools.clock.locale))
    }

    /// What it saved, once counted and while saving is what stops.
    var stopsSaved: (words: HealthCardWords, canRemove: Bool)? {
        guard let saved, saved.count != 0, flow.stops.contains(where: { $0 == .all || $0 == .saving }) else { return nil }
        return (HealthWords.removeSaved(count: saved.count, allowed: saved.canRemove, locale: tools.clock.locale), saved.canRemove)
    }

    // MARK: Copy

    struct Copy: Equatable {
        var title: String
        var lines: [String]
        /// Who may ask for a space's data; the view adds that it isn't
        /// encrypted.
        var note: String?
        var past: HealthCardWords?
    }

    var copy: Copy {
        guard let preset, let at = standing else { return Copy(title: "", lines: []) }
        let repo = facts.repo, takesOver = flow.origin == .takeOver, more = flow.origin == .scope
        let group = at.tracker.spaceURI.map { tools.spaces.groupName($0, tools.groups) }.flatMap { $0.isEmpty ? nil : $0 }
        // A space's page is its members' own.
        let metrics = !repo.isSpace && (at.tracker.tracker.metrics ?? []).contains { FieldPrivacy.metricShownToOthers(at.tracker, $0) }
        let past = more ? nil : at.earlier.map {
            HealthWords.copyPast(preset, count: $0.count, from: $0.firstDay, tools.words)
        }
        if preset.sport != nil, let scope = facts.scope {
            let words = HealthWords.copyConfirmWorkout(
                preset, facts.name, repo, groupName: group, takeOver: takesOver, more: more, scope: scope,
                heartRate: facts.reads?.readsHeartRate == true, parts: parts, metrics: metrics, system: tools.store.unitsViewer.system,
                locale: tools.clock.locale, device)
            return Copy(title: words.title, lines: words.lines, note: HealthWords.privacyNote(repo, scope: scope, parts: parts), past: past)
        }
        let words = HealthWords.copyConfirm(preset, tracker: facts.name, repo: repo, groupName: group, takeOver: takesOver, device)
        return Copy(title: words.title, lines: [words.message] + (metrics ? [HealthWords.metricsLine(tracker: facts.name)] : []),
                    note: HealthWords.privacyNote(repo), past: past)
    }

    // MARK: How far back

    struct History {
        var step: HealthPastStep
        var cards: [HealthPastCard]
        var listed: [HealthPastWorkout]
        /// Of those, how many can be ticked, and are.
        var canTick: Int
        var ticked: Int
        /// The copy box; nil: none.
        var box: (from: String, count: Int)?
        let today: String

        init(_ step: HealthPastStep, box: (from: String, count: Int)?, today: String, cal: JSCalendar) {
            self.step = step
            self.box = box
            self.today = today
            cards = step.cards(today: today, cal: cal)
            listed = step.listed(today: today, cal: cal)
            canTick = listed.count(where: \.canTick)
            ticked = listed.count { step.isTicked($0) }
        }

        /// The card has a list of workouts under it.
        var hasList: Bool { step.sport != nil && step.range != .start }
        var waitsForList: Bool { hasList && step.found == nil && !step.hasFailed }
        /// The box's number while it is on.
        var boxCount: Int { step.copyPast ? box?.count ?? 0 : 0 }
    }

    /// Who can read what the box copies, as the copy step says it: in the
    /// public repo, in a space, or both for a row with a private part.
    var pastPrivacy: (publicly: String?, inSpace: String?) {
        let repo = facts.repo, scope = preset?.sport == nil ? nil : facts.scope
        let route = scope?.route == .entry ? TrackerForm.routePublicWords(system: tools.store.unitsViewer.system, locale: tools.store.unitsViewer.locale) : nil
        return (repo.isSpace ? nil : ["Copied figures are public data, like an unlisted link.", route].compactMap { $0 }.joined(separator: " "),
                scope.map { HealthWords.privacyNote(repo, scope: $0, parts: parts) } ?? HealthWords.privacyNote(repo))
    }

    /// Whether your private space can hold part of a row, as far as is known.
    private var parts: HealthWords.PartsHere { tools.store.partsState.reachable ? .writable : .unavailable }

    // MARK: The explainer

    var explainer: [HealthSentence] {
        let asks = flow.asks
        var names = [facts.name]
        if case .firstRun(let all, _) = subject { names = all }
        return HealthWords.explainer(
            flow.presets, trackers: names, read: !asks.read.isEmpty, save: !asks.save.isEmpty, where: flow.choice.copies ? .tracker : .device,
            repo: facts.repo, firstRun: flow.origin == .firstRun, workout: workoutAsk, tools.words)
    }

    private var workoutAsk: HealthWords.WorkoutAsk? {
        guard let reads = facts.reads, preset?.sport != nil else { return nil }
        let scope = flow.choice.copies ? facts.scope : nil
        if let added, !added.columns.isEmpty || added.route {
            let heart = [WorkoutKey.hr, .hrMax].map(\.rawValue)
            return .init(workouts: false, columns: added.columns.filter { !heart.contains($0) }, heartRate: added.readsHeartRate, route: added.route,
                         scope: scope, parts: parts)
        }
        return .init(workouts: true, heartRate: reads.readsHeartRate, route: reads.route, scope: scope, parts: parts)
    }

    // MARK: The outcome

    struct Outcome {
        var message: String?
        /// Its figures so far, once Apple Health has given one.
        var figureTitle = ""
        var figures: HealthFirstFigures?
        var rows: [HealthRowWords] = []
        var notes: [String] = []
        /// Still reading, so nothing is said of having none.
        var isReading = false
    }

    var outcome: Outcome {
        let result = flow.outcome ?? .failed
        var out = Outcome(message: HealthWords.outcomeMessage(result, name: facts.name, device))
        guard case .linked(let save, let limitedFrom) = result, let preset, let at = standing else { return out }
        if flow.choice.read {
            let store = tools.store, clock = tools.clock
            out.figureTitle = HealthWords.figureTitle(preset)
            // Until one has come from there, what is logged by hand would pass
            // for Apple Health's.
            if at.hasFigures {
                out.figures = HealthFirstFigures(at.tracker, entries: store.readEntries(for: at.tracker.uri), now: clock.now(), cal: clock.cal,
                                                 locale: clock.locale, viewer: store.unitsViewer, since: at.past?.firstDay)
            } else {
                out.isReading = !hasRead
            }
            // How far back said a limit, and had a first day to show.
            if flow.past == nil {
                if let from = limitedFrom ?? at.entry?.limitedFrom {
                    out.notes.append(HealthWords.limited(preset, from: from, tools.words))
                } else if !at.hasFigures, hasRead {
                    out.notes.append(HealthWords.nothingYet(preset))
                }
            }
        }
        if flow.choice.save {
            let isAllowed = save == .allowed
            out.rows.append(HealthRowWords(HealthWords.savesRow, HealthWords.savingValue(isAllowed ? .on : .notAllowed)))
            if !isAllowed { out.notes.append(HealthWords.savingRefused(preset, reads: flow.choice.read)) }
        }
        if flow.choice.copies {
            out.rows.append(HealthWords.copyingRow(preset, past: flow.past.flatMap { $0.copyPast ? $0 : nil }, tools.words))
        }
        return out
    }
}
