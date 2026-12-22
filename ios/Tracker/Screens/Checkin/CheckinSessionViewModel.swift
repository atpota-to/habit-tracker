// A check-in while its cards are up (docs/ios/port/11-screens-home-checkin.md
// §4.7; `src/hooks/useCheckinFlow.js`). TrackerKit's `CheckinFlowEngine`
// decides everything; this keeps it up with the store, this device, the clock
// and the network, performs what it asks for, and holds what only the screen
// has: the note sheet, and where the check-in goes when it is over.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class CheckinSessionViewModel: CheckinFlowEffects {
    var engine: CheckinFlowEngine
    /// The card whose note is being written.
    var noteItem: SequenceItem?

    let id: String
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let health: HealthDeviceStore?
    @ObservationIgnored private let toSummary: (_ rkey: String?, _ last: CarriedUndo?) -> Void
    /// The screen has waited `loadWait` for a load that hangs.
    private var hasWaited = false
    /// The summary has it now: nothing more is read or written.
    @ObservationIgnored private var isOver = false
    @ObservationIgnored private var loading: Task<Void, Never>?

    /// - Parameter toSummary: the check-in is over: show the occurrence's
    ///   summary, with what Undo there takes back.
    init(
        _ id: String, start: CheckinStart, store: TrackerStore, health: HealthDeviceStore? = nil,
        toSummary: @escaping (_ rkey: String?, _ last: CarriedUndo?) -> Void
    ) {
        self.id = id
        self.store = store
        self.health = health
        self.toSummary = toSummary
        engine = CheckinFlowEngine(checkin: id, start: start)
    }

    // MARK: - Keeping up

    func reading() -> CheckinFlowEngine.Reading {
        store.checkinReading(for: id, waited: hasWaited, health: health?.state.trackers ?? [:])
    }

    /// The store, this device, the minute or the connection changed, or the
    /// screen opened.
    func update() {
        guard !isOver else { return }
        send(.update)
    }

    /// Follows what the engine reads until the screen goes.
    func keepUp() async {
        for await _ in Observations({ [weak self] in self.map { _ = $0.reading() } }) { update() }
    }

    /// Past this wait a load that hangs is no longer waited for.
    func wait() async {
        try? await Task.sleep(for: CheckinFlowEngine.loadWait)
        guard !Task.isCancelled else { return }
        hasWaited = true
        update()
    }

    func perform(_ effect: CheckinFlowEngine.Effect) -> OkResult? {
        switch effect {
        case .refresh: loading = Task { [store] in await store.refresh() }
        case .showSummary(let rkey): leave(for: rkey, last: nil)
        case .done(let rkey, let last): leave(for: rkey, last: last)
        default: return store.perform(effect)
        }
        return nil
    }

    private func leave(for rkey: String?, last: CarriedUndo?) {
        isOver = true
        toSummary(rkey, last)
    }

    /// Try again. Over when the load it asked for is.
    func retry() async {
        send(.retry)
        await loading?.value
        loading = nil
    }

    // MARK: - What is drawn

    var flow: CheckinFlow { store.checkinFlow }
    var name: String { CheckinFlow.screenName(engine.checkin ?? store.checkin(byId: id)) }
    /// A card is up.
    var isAsking: Bool { engine.phase == .ready && engine.current != nil }
    var date: String { engine.date ?? engine.today }
    var running: RunningClock? { store.runningTimer }

    func entries(_ item: SequenceItem) -> [EntryRef] { store.entries(for: item.uri) }

    /// The card's words and buttons, but for its input.
    func face(_ item: SequenceItem, desktop: Bool) -> CheckinFace {
        CheckinFace(flow, CheckinFace.Reading(
            item: item, occurrence: engine.occurrence, entries: entries(item), date: date, today: engine.today,
            running: store.runningTimer, desktop: desktop, hasPendingNote: engine.pendingNotes[item.uri]?.isEmpty == false,
            partsState: store.partsState))
    }

    /// The iPad's left column.
    func queueTitle(now: Date) -> String { flow.queueTitle(date, today: engine.today, now: now) }
    var queue: [CheckinQueueRow] {
        let flow = flow
        return engine.sequence.map {
            flow.queueRow($0, current: engine.current, occurrence: engine.occurrence, entries: entries($0), date: date,
                          today: engine.today, running: store.runningTimer)
        }
    }

    // MARK: - What is pressed

    func answer(_ item: SequenceItem, _ answer: CheckinFlowEngine.Answer) { send(.answer(item, answer)) }

    /// The foot's last button: put it off, or go on from a card gone back to.
    func later(_ item: SequenceItem) { send(engine.reviewing ? .next : .later(item)) }

    // MARK: - The note

    /// What the note sheet opens with.
    func note(for item: SequenceItem) -> String { engine.note(for: item, reading()) }

    func saveNote(_ text: String, for item: SequenceItem) {
        noteItem = nil
        send(.saveNote(item, text))
    }
}
