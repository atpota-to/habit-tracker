// What Agent access hands over (docs/ios/port/13-screens-social-you.md §12.11;
// `src/screens/settings/AgentSheet.jsx`): the instructions, or the same as a
// skill file, naming the account's host once it is known. Without it they say
// how to find it, so both work offline.

import Foundation
import Observation
import TrackerKit

@MainActor @Observable final class AgentSheetViewModel {
    enum Making { case copy, file }

    /// The looking up never holds a press for longer.
    nonisolated static let hostWait: Duration = .seconds(4)

    private(set) var making: Making?
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let handle: String?
    @ObservationIgnored private let wait: Duration
    @ObservationIgnored private let lookUp: @Sendable (_ did: String) async -> String?
    /// The host, asked for once a visit; an ask that found none is made again.
    @ObservationIgnored private var host: Task<String?, Never>?

    /// - Parameter lookUp: The host an account lives on; nil when it can't be told.
    init(store: TrackerStore, handle: String?, wait: Duration = AgentSheetViewModel.hostWait,
         lookUp: @escaping @Sendable (_ did: String) async -> String?) {
        self.store = store
        self.handle = handle
        self.wait = wait
        self.lookUp = lookUp
    }

    var isReady: Bool { store.status == .ready }

    /// "They name the 6 trackers you log by hand."; "" when there is nothing to say.
    var line: String {
        guard isReady else { return "" }
        let named = AgentInstructions.loggableTrackers(store.trackers).count
        let left = AgentInstructions.spaceTrackersLeftOut(store.trackers).count
        return [YouSettings.agentTrackersWords(named), YouSettings.agentSpaceWords(left)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Starts looking, as the sheet opens.
    func opened() { _ = asked() }

    /// The instructions, to be copied; nil when they can't be made now.
    func instructions() async -> String? { await make(.copy, AgentInstructions.build) }

    /// The skill file; nil when it can't be made now.
    func skillFile() async -> ExportFile? {
        await make(.file) { ExportFile(name: "SKILL.md", mime: "text/markdown", data: Data(AgentInstructions.skillFile($0).utf8)) }
    }

    private func make<Made>(_ which: Making, _ build: (AgentContext) -> Made) async -> Made? {
        guard isReady, making == nil else { return nil }
        making = which
        defer { making = nil }
        let did = store.did, endpoint = await asked()?.value
        // The account changed meanwhile: nothing of the one left is handed over.
        guard isReady, store.did == did else { return nil }
        return build(AgentContext(handle: handle, did: did, pdsEndpoint: endpoint, trackers: store.trackers, viewer: store.unitsViewer))
    }

    private func asked() -> Task<String?, Never>? {
        if let host { return host }
        guard let did = store.did else { return nil }
        let task = Task { [lookUp, wait] in
            let found = await Self.first(within: wait) { await lookUp(did) }
            if found == nil { self.host = nil }
            return found
        }
        host = task
        return task
    }

    /// What `ask` answers, or nil once `limit` has gone by. An `ask` that
    /// doesn't stop when it is told to isn't waited for.
    private nonisolated static func first(within limit: Duration, _ ask: @escaping @Sendable () async -> String?) async -> String? {
        let (answers, answer) = AsyncStream.makeStream(of: String?.self)
        let asking = Task { answer.yield(await ask()) }
        let timer = Task {
            try await Task.sleep(for: limit)
            answer.yield(nil)
        }
        defer {
            asking.cancel()
            timer.cancel()
        }
        for await found in answers { return found }
        return nil
    }
}
