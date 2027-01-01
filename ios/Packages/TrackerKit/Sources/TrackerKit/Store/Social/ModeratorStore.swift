// What a moderator's page holds this session (docs/ios/port/28-moderation.md
// §5; `src/state/moderationStore.js`; web D-65): the queue as the server last
// gave it, and what was done since. In memory only: reports and a moderator's
// actions are never written to this device, so there is nothing here for a
// sign-out or Delete account to clear but the object itself
// (`SocialCaches.clear()` makes a new one).
//
// For one account at a time, a moderator (`AuthSession.moderator`); for
// anyone else it holds nothing and asks nothing. Whatever reads or acts asks
// whether the account may still write first, and again after it waited.
//
// A failed read keeps what was held and says it failed: an empty queue is
// only ever a whole answer.

import Foundation
import Observation

@MainActor @Observable public final class ModeratorStore {
    public enum Status: String, Sendable { case idle, loading, ready, error }

    /// Why a call didn't go through: the answer's status and code, both nil
    /// when nothing answered.
    public struct Failure: Sendable, Hashable {
        public var status: Int?
        public var code: String?

        public init(status: Int? = nil, code: String? = nil) {
            self.status = status
            self.code = code
        }

        public init(_ error: any Error) {
            let refusal = error as? XRPCError
            self.init(status: refusal?.status, code: refusal?.code)
        }

        /// The account changed, or may no longer write, while it was asked.
        static let notNow = Failure(status: 401)
    }

    /// What became of one thing asked.
    public struct Outcome: Sendable, Hashable {
        public var ok: Bool
        /// The action as the server now holds it.
        public var action: ModerationAction?
        public var already = false
        public var failure: Failure?

        public init(ok: Bool, action: ModerationAction? = nil, already: Bool = false, failure: Failure? = nil) {
            self.ok = ok
            self.action = action
            self.already = already
            self.failure = failure
        }
    }

    /// Whose queue this is; nil until someone asks.
    public private(set) var did: String?
    public private(set) var status = Status.idle
    /// The open reports.
    public private(set) var reports: [ModerationReport] = []
    /// What stands, newest first.
    public private(set) var standing: [ModerationAction] = []
    /// What moderators did, newest first.
    public private(set) var log: [ModerationAction] = []
    public private(set) var excerpts: [String: ModerationExcerpt] = [:]
    /// `standing`, to look up.
    public private(set) var index = StandingIndex.empty
    /// The last read's failure; what is held is from before it.
    public private(set) var error: Failure?
    /// When the queue was last read whole; nil until it has been.
    public private(set) var loadedAt: Date?
    /// `touched`: when this moderator last acted on each account this
    /// session. The pages' gate asks the index again about anything of theirs
    /// it was told before that (`ModeratedReads`).
    public private(set) var touched: [String: Date] = [:]

    @ObservationIgnored private let service: ModerationService
    @ObservationIgnored private let clock: any StoreClock
    @ObservationIgnored private let mayWrite: @MainActor (_ did: String) -> Bool
    /// The read under way, which whoever asks meanwhile shares.
    @ObservationIgnored private var reading: (id: Int, task: Task<Bool, Never>)?
    @ObservationIgnored private var asked = 0
    /// Up by one each time the account changes: an answer to an earlier one is dropped.
    @ObservationIgnored private var turn = 0

    public init(service: ModerationService, clock: any StoreClock, mayWrite: @escaping @MainActor (_ did: String) -> Bool) {
        self.service = service
        self.clock = clock
        self.mayWrite = mayWrite
    }

    /// `moderationEnabled`: there is a backend to ask.
    public var isEnabled: Bool { service.isEnabled }

    /// `resetModeration`: forget everything (a sign-out, a switch of account).
    public func reset() {
        turn += 1
        reading = nil
        guard did != nil || status != .idle else { return }
        clear(for: nil)
    }

    private func clear(for did: String?) {
        self.did = did
        status = .idle
        reports = []
        standing = []
        log = []
        excerpts = [:]
        index = .empty
        error = nil
        loadedAt = nil
        touched = [:]
    }

    private func bind(_ did: String) {
        guard self.did != did else { return }
        turn += 1
        reading = nil
        clear(for: did)
    }

    /// The queue held for `did`, or nothing: another account's is never read.
    public func holds(_ did: String?) -> Bool { did != nil && self.did == did }

    // MARK: Reading

    /// `refreshModeration`: read the queue again. True when it answered.
    @discardableResult public func refresh(as did: String?) async -> Bool {
        guard let did, !did.isEmpty, mayWrite(did) else { return false }
        bind(did)
        if let reading { return await reading.task.value }
        if loadedAt == nil { status = .loading }
        error = nil
        asked += 1
        let id = asked, turn = turn
        let task = Task { [service] in
            defer { if self.reading?.id == id { self.reading = nil } }
            do {
                let queue = try await service.loadQueue(as: did)
                guard self.turn == turn, self.mayWrite(did) else { return false }
                self.status = .ready
                self.reports = queue.reports
                self.standing = queue.standing
                self.log = queue.log
                self.excerpts = queue.excerpts
                self.index = Moderator.standingIndex(queue.standing)
                self.error = nil
                self.loadedAt = self.clock.now()
                return true
            } catch {
                if self.turn == turn {
                    self.status = self.loadedAt == nil ? .error : .ready
                    self.error = Failure(error)
                }
                return false
            }
        }
        reading = (id, task)
        return await task.value
    }

    /// `ensureModeration`: read it once a session; after a failure, the next
    /// call reads again.
    @discardableResult public func ensure(as did: String?) async -> Bool {
        guard let did, !did.isEmpty else { return false }
        if self.did == did, loadedAt != nil || reading != nil { return await reading?.task.value ?? true }
        return await refresh(as: did)
    }

    // MARK: What an action changes here

    /// `withAction`: the action, first in the log; standing, unless it was
    /// undone or only dismissed reports.
    private func take(_ action: ModerationAction) {
        if !action.did.isEmpty { touched[action.did] = clock.now() }
        log = [action] + log.filter { $0.id != action.id }
        var standing = standing.filter { $0.id != action.id }
        if action.isLive, action.action != "dismiss" {
            // An account has one level: a limit or a stop takes the other's place.
            if action.action != "hide" { standing = standing.filter { $0.action == "hide" || $0.did != action.did } }
            standing = [action] + standing
        }
        self.standing = standing
        index = Moderator.standingIndex(standing)
        // The reports it answered leave the queue; a stop answers everything
        // about the account (sql/038).
        guard action.isLive else { return }
        let left = reports.filter { report in
            if action.action == "stop" { return report.did != action.did }
            if let uri = action.uri, !uri.isEmpty { return report.uri != uri }
            return !(report.type == ReportType.account.rawValue && report.did == action.did)
        }
        if left.count != reports.count { reports = left }
    }

    private func send(_ ask: ModerationService.Ask, as did: String?) async -> Outcome {
        guard let did, !did.isEmpty, mayWrite(did) else { return Outcome(ok: false, failure: .notNow) }
        bind(did)
        let turn = turn
        do {
            let done = try await service.moderate(as: did, ask)
            guard self.turn == turn, mayWrite(did) else { return Outcome(ok: false, failure: .notNow) }
            if let action = done.action { take(action) }
            return Outcome(ok: true, action: done.action, already: done.already)
        } catch {
            return Outcome(ok: false, failure: Failure(error))
        }
    }

    // MARK: Acting

    /// `applyChoice`: a menu's choice on a target. Its `action` does it, its
    /// `lift` undoes the standing action of that id.
    public func apply(_ choice: ModeratorChoice, to target: ReportTarget?, as did: String?, note: String? = nil) async -> Outcome {
        if let id = choice.lift { return await lift(id, as: did) }
        guard let action = choice.action else { return Outcome(ok: false, failure: Failure()) }
        return await act(action, on: target, as: did, note: note)
    }

    /// Does `action` to `target`: a hide or a dismissal to the record it
    /// names, a limit or a stop to its account.
    public func act(_ action: String, on target: ReportTarget?, as did: String?, note: String? = nil) async -> Outcome {
        var target = target
        if action != "hide", action != "dismiss" {
            target?.type = ReportType.account.rawValue
            target?.uri = nil
        }
        guard let subject = Moderator.moderationSubject(target) else { return Outcome(ok: false, failure: Failure()) }
        return await send(.act(action: action, subject: subject, note: note), as: did)
    }

    /// `liftAction`: undo an action by its id; `reopen` puts the reports it
    /// closed back in the queue.
    public func lift(_ id: String, as did: String?, reopen: Bool = false) async -> Outcome {
        let outcome = await send(.lift(id: Moderator.idJSON(id), reopen: reopen), as: did)
        // Reports put back are the server's to list: read the queue again.
        if outcome.ok, reopen { Task { await self.refresh(as: did) } }
        return outcome
    }
}
