// The two screens that ask about counting your Bluesky follows and blocks here
// (decision D-36; docs/ios/port/27-bluesky-graph.md §4;
// `src/hooks/useBskyGraph.js`): first run's profile step and Settings' sheet.
// The same pair of switches, each with how many there are; first run keeps the
// answers until Finish, and Settings applies each at once.

import Foundation
import Observation

@MainActor @Observable public final class BskyGraphModel {
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let watch = SocialWatch()
    /// The ask whose answer is wanted; any other's is dropped.
    @ObservationIgnored private var run = 0
    private var answer: (did: String, found: BskyGraph.Found)?
    private var tries = 0
    private var picks: [BskyGraph.Kind: Bool] = [:]
    @ObservationIgnored private var wasShown = false

    public init(_ store: TrackerStore) {
        self.store = store
    }

    // MARK: Reading

    private struct Ask: Equatable { var did: String?, online: Bool, tries: Int }

    /// Reads until it has an answer: again after a failure when the device
    /// comes back online, or at `retry()`.
    public func start() {
        guard !watch.isRunning else { return }
        watch.follow({ [weak self] () -> Ask? in
            self.map { Ask(did: $0.store.did, online: $0.store.sync.online, tries: $0.tries) }
        }) { [weak self] ask in
            if let self, let ask, let did = ask.did { read(did, online: ask.online) }
        }
    }

    public func stop() {
        watch.stop()
        run += 1
    }

    public func retry() { tries += 1 }

    private func read(_ did: String, online: Bool) {
        switch found {
        case .found, .nobody: return
        case .failed, .unavailable, nil: break
        }
        run += 1
        guard online else {
            answer = (did, .failed)
            return
        }
        let run = run
        answer = nil
        Task { [weak self, store] in
            let found = await store.findBskyGraph()
            guard let self, run == self.run, store.did == did else { return }
            answer = (did, found)
        }
    }

    /// nil while it is being read.
    private var found: BskyGraph.Found? { answer.flatMap { $0.did == store.did ? $0.found : nil } }

    private var lists: BskyGraph.Held? {
        if case .found(let read) = found { read } else { nil }
    }

    // MARK: First run

    /// Still reading: the step says so.
    public var isChecking: Bool { found == nil }

    /// The switches, once there is somebody to count.
    public var offers: [BskyGraph.Choice] {
        lists.map { BskyGraph.choices($0, store.graphSettings, locale: store.clock.locale) } ?? []
    }

    /// As picked; else as it is now, or on for an account that was never asked
    /// and has somebody in the list.
    public func isOn(_ kind: BskyGraph.Kind) -> Bool {
        let now = store.graphSettings
        return picks[kind] ?? (now.asked ? now.counts(kind) : lists?.list(kind)?.isEmpty == false)
    }

    public func pick(_ kind: BskyGraph.Kind, _ on: Bool) { picks[kind] = on }

    /// Under the switches; nil with none on.
    public var hint: String? { Self.hint(follows: isOn(.follow), blocks: isOn(.block)) }

    private static func hint(follows: Bool, blocks: Bool) -> String? { follows || blocks ? BskyGraph.hint(follows: follows) : nil }

    /// The step has shown the switches: only then does Finish write what they
    /// say.
    public func shown() {
        if !offers.isEmpty { wasShown = true }
    }

    /// Finish's write, when they were asked and change something.
    public func commit() async {
        let now = store.graphSettings, follows = isOn(.follow), blocks = isOn(.block)
        guard wasShown, follows != now.follows || blocks != now.blocks else { return }
        await store.setBskyGraph(follows: follows, blocks: blocks, read: lists)
    }

    // MARK: Settings

    /// What the sheet shows.
    public struct Sheet: Sendable, Hashable {
        public enum Content: Sendable, Hashable {
            case checking
            case nobody
            case choices([BskyGraph.Choice])
        }

        public var content: Content
        /// Under the switches; nil with none on.
        public var hint: String?
        /// Why the lists couldn't be read; one that is on can still be turned off.
        public var problem: String?
        public var canRetry: Bool
        /// The setting's public record is said once there is something to set.
        public var isPublic: Bool
    }

    public var sheet: Sheet {
        let now = store.graphSettings, online = store.sync.online, isFound = lists != nil
        let content: Sheet.Content = switch found {
        case nil where !now.isOn: .checking
        case .nobody where !now.isOn: .nobody
        default: .choices(BskyGraph.choices(lists ?? store.bsky, now, locale: store.clock.locale))
        }
        let hasFailed = found == .failed || (found == .unavailable && !now.isOn)
        return Sheet(content: content, hint: Self.hint(follows: now.follows, blocks: now.blocks),
                     problem: hasFailed ? (online ? BskyGraph.checkFailed : BskyGraph.offline) : nil, canRetry: hasFailed && online,
                     isPublic: now.isOn || isFound)
    }

    /// A switch was pressed: it applies at once.
    ///
    /// - Returns: false when it couldn't be saved (`BskyGraph.notChanged`).
    @discardableResult public func set(_ kind: BskyGraph.Kind, _ on: Bool) async -> Bool {
        let now = store.graphSettings
        return await store.setBskyGraph(follows: kind == .follow ? on : now.follows, blocks: kind == .block ? on : now.blocks, read: lists)
    }
}
