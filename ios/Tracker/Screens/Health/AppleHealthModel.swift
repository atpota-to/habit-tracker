// What the Apple Health screen shows and does (docs/ios/port/
// 25-health-opt-in.md §6): `HealthReview`'s rows over this account's trackers,
// one tracker's stop or take-over through the link sheet, and stopping them
// all.

import Observation
import SwiftUI
import TrackerKit

@MainActor @Observable final class AppleHealthModel {
    /// What stopping everything would leave to choose.
    struct StopAll: Identifiable {
        let id = UUID()
        var trackers: Int
        /// The entries copied in, and the trackers they are in.
        var copied: Int
        var copiedInto: Int
        /// A workout tracker's rows from files or other devices, which stay.
        var others: Int
        /// What this app saved to Apple Health; nil when it couldn't be read.
        var saved: Int?
        var canRemove: Bool
    }

    /// By tracker URI: what this device says of it, once asked.
    private(set) var facts: [String: HealthDeviceFacts] = [:]
    var sheet: HealthLinkModel?
    var stopAll: StopAll?
    /// What was saved is being counted.
    private(set) var isCounting = false
    var keepsCopied = true
    var removesSaved = false
    @ObservationIgnored let tools: HealthTools

    init(_ tools: HealthTools) { self.tools = tools }

    private var store: TrackerStore { tools.store }

    // MARK: The rows

    var rows: (here: [HealthReview.Row], elsewhere: [HealthReview.Row]) {
        // Asked, not remembered, so a change shows as it is made.
        HealthReview.rows(trackers: store.trackers, device: store.healthDevice.state, facts: facts, flags: store.healthFlags, words: tools.words)
    }

    func tracker(_ row: HealthReview.Row) -> TrackerRef? { store.tracker(byUri: row.id) }

    /// What every row's status is read from.
    func ask() async {
        var said: [String: HealthDeviceFacts] = [:]
        for tracker in store.healthTrackers { said[tracker.uri] = await store.healthDeviceFacts(for: tracker) }
        facts = said
    }

    // MARK: One of them

    func open(_ action: HealthSectionAction, _ uri: String) {
        sheet = store.tracker(byUri: uri).flatMap { HealthLinkModel(action, for: $0, tools: tools) }
    }

    // MARK: All of them

    func askToStopAll() {
        guard !isCounting else { return }
        isCounting = true
        Task {
            let standings = store.healthTrackers.map(store.healthStanding)
            let copying = standings.filter { $0.facts.copiedCount > 0 }, saving = standings.filter { $0.choice?.save == true }
            var saved: Int? = 0
            for one in saving {
                let count = await store.savedToHealth(one.tracker.uri)
                saved = saved.flatMap { sum in count.map { sum + $0 } }
            }
            let metrics = Set(saving.compactMap(\.link?.metric))
            let status = metrics.isEmpty ? .notApplicable : await store.askHealth(read: [], save: metrics).save
            keepsCopied = true
            removesSaved = false
            stopAll = StopAll(trackers: standings.count, copied: copying.map(\.facts.copiedCount).reduce(0, +), copiedInto: copying.count,
                              others: copying.map(\.otherCopies).reduce(0, +), saved: saved, canRemove: status == .allowed)
            isCounting = false
        }
    }

    func stopEverything() {
        store.stopHealthEverywhere(deleteCopied: !keepsCopied, removeSaved: removesSaved)
        stopAll = nil
        tools.toasts.push(HealthWords.stoppedEverything)
    }
}
