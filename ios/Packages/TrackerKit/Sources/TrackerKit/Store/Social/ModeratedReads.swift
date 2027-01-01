// Has a moderator taken this down? (docs/ios/port/28-moderation.md §5;
// `src/hooks/useModerated.js`; web D-64.) For a page read straight from
// someone's host (a tracker, a challenge, a profile's head), which the
// index's own rules can't reach.
//
// `stopped`: nothing of the account is shown to anyone else. `hidden`: one
// of the records is hidden for everyone (a check-in of a hidden tracker is).
// `known` is false until the index answered and stays false after a failure,
// with `failed`, so a page holds what it read until it can say (a failed
// read is never read as "nothing is hidden"). Your own things are never
// asked about: the person isn't told.
//
// The index is asked by an account's DID and a record's `at://<did>/…`
// address and no other way (`Moderator.probeKeys`), so a caller must have
// resolved a handle first. Given a handle, or an address that begins with
// one, this says nothing is known and never will: it holds the page rather
// than ask a question whose answer is always "not hidden". A record in a
// space isn't in the index and is left out.
//
// An account that is only kept off feeds reads as nothing here: its pages
// still open.
//
// Answers are kept ten minutes, so a page opened again doesn't ask again,
// and a hide reaches a page that is already open at its next visit. A
// moderator's own actions are laid over it at once (`ModeratorStore`): what
// stands in their list is down without asking, and an answer from before
// they last acted on that account (`touched`) is asked for again, since what
// they did may reach further than the one record (a tracker's check-ins).
// An answer is stamped with when it was ASKED, not when it landed: one on
// its way while a moderator acts is older than the action (00 C-325).
//
// `takenDown(viewerDid:uris:)` is the same question for a LIST of other
// people's records read from their hosts (the challenges you joined).

import Foundation
import Observation

@MainActor @Observable public final class ModeratedReads {
    /// `KEEP_MS`: how long an answer is kept.
    public nonisolated static let keepFor: TimeInterval = 10 * 60
    /// `MOST`: what the probe reads of each list (sql/038).
    nonisolated static let most = 200

    private struct Answer {
        var hit: Bool
        /// When it was asked.
        var at: Date
    }

    /// An account's DID or a record's address → what the index last said.
    private var answers: [String: Answer] = [:]
    /// The questions whose last read failed, and those being read.
    private var failed: Set<[String]> = []
    private var reading: Set<[String]> = []
    /// The read under way for a question, which whoever asks meanwhile shares.
    @ObservationIgnored private var inFlight: [[String]: Task<Bool, Never>] = [:]

    @ObservationIgnored private let service: ModerationService
    @ObservationIgnored private let clock: any StoreClock

    public init(service: ModerationService, clock: any StoreClock) {
        self.service = service
        self.clock = clock
    }

    /// `forgetModerated`: forget every answer.
    public func forget() {
        answers = [:]
        failed = []
    }

    // MARK: One key

    /// What stands in this moderator's own list is down without asking.
    private func stands(_ key: String, _ moderator: ModeratorStore?) -> Bool {
        guard let moderator else { return false }
        return key.hasPrefix("did:") ? moderator.index.accounts[key]?.action == "stop" : moderator.index.hidden[key] != nil
    }

    /// An answer not ten minutes old, asked since this moderator last acted
    /// on the account it is of.
    private func fresh(_ key: String, _ now: Date, _ moderator: ModeratorStore?) -> Bool {
        guard let answer = answers[key], now.timeIntervalSince(answer.at) < Self.keepFor else { return false }
        guard let touched = moderator?.touched[Moderator.probeOwner(key)] else { return true }
        return answer.at >= touched
    }

    private func said(_ key: String, _ now: Date, _ moderator: ModeratorStore?) -> Bool {
        stands(key, moderator) || (fresh(key, now, moderator) && answers[key]?.hit == true)
    }

    private func missing(_ keys: [String], _ now: Date, _ moderator: ModeratorStore?) -> [String] {
        keys.filter { !stands($0, moderator) && !fresh($0, now, moderator) }
    }

    /// Asks the index about what of `keys` isn't known. True when all of it
    /// now is. Two askers of one question at once share one read.
    private func read(_ keys: [String], _ moderator: ModeratorStore?) async -> Bool {
        if let running = inFlight[keys] { return await running.value }
        // Stamped with when it was ASKED.
        let at = clock.now()
        let ask = missing(keys, at, moderator)
        guard !ask.isEmpty else { return true }
        let task = Task { @MainActor [weak self] in await self?.fetch(keys, ask, at: at) ?? false }
        inFlight[keys] = task
        reading.insert(keys)
        let answered = await task.value
        inFlight[keys] = nil
        reading.remove(keys)
        return answered
    }

    private func fetch(_ keys: [String], _ ask: [String], at: Date) async -> Bool {
        do {
            var dids = Set<String>(), uris = Set<String>()
            for start in stride(from: 0, to: ask.count, by: Self.most) {
                let part = Array(ask[start ..< min(start + Self.most, ask.count)])
                let got = try await service.loadModerated(dids: part.filter { $0.hasPrefix("did:") }, uris: part.filter { $0.hasPrefix("at://") })
                dids.formUnion(got.dids)
                uris.formUnion(got.uris)
            }
            for key in ask { answers[key] = Answer(hit: dids.contains(key) || uris.contains(key), at: at) }
            failed.remove(keys)
            return true
        } catch {
            failed.insert(keys)
            return false
        }
    }

    // MARK: A page

    /// What is known now. Reading it in a view's body follows it.
    ///
    /// - Parameter moderator: the viewer's own queue, when they are a
    ///   moderator.
    public func state(viewerDid: String?, did: String?, uris: [String] = [], moderator: ModeratorStore? = nil) -> TakenDown {
        let probe = Moderator.probeKeys(viewerDid: viewerDid, did: did, uris: uris)
        // A handle can't be asked: nothing is known until it resolves.
        if probe.held { return TakenDown(known: false, stopped: false, hidden: false, failed: false, busy: true) }
        let keys = probe.keys
        guard !keys.isEmpty else { return .nothing }
        let now = clock.now()
        let known = missing(keys, now, moderator).isEmpty
        return TakenDown(
            known: known,
            stopped: known && (did.map { !$0.isEmpty && said($0, now, moderator) } ?? false),
            hidden: known && keys.contains { $0.hasPrefix("at://") && said($0, now, moderator) },
            failed: !known && failed.contains(keys),
            busy: !known && reading.contains(keys))
    }

    /// Asks the index about what isn't freshly answered. True when everything
    /// asked is now known; false for a failure, and for a handle, which is
    /// never asked.
    @discardableResult public func ask(viewerDid: String?, did: String?, uris: [String] = [], moderator: ModeratorStore? = nil) async -> Bool {
        let probe = Moderator.probeKeys(viewerDid: viewerDid, did: did, uris: uris)
        guard !probe.held else { return false }
        return await read(probe.keys, moderator)
    }

    // MARK: A list

    /// The records of a list that can be asked about: other people's public
    /// ones, each once, in order of address.
    nonisolated static func listed(viewerDid: String?, uris: [String]) -> [String] {
        let viewer = viewerDid.flatMap { $0.isEmpty ? nil : $0 }
        return Set(uris.filter { $0.hasPrefix("at://did:") && (viewer == nil || Moderator.probeOwner($0) != viewer) }).sorted()
    }

    /// Their owners, then the records.
    private nonisolated static func listKeys(_ records: [String]) -> [String] {
        var seen = Set<String>()
        return (records.map(Moderator.probeOwner) + records).filter { seen.insert($0).inserted }
    }

    /// `useTakenDown`: which of `uris` a moderator took down: hidden, or of
    /// an account that isn't shown. One it can't say about (not asked yet,
    /// or the index didn't answer) is NOT in it, so the list keeps it: the
    /// list is your own, you have seen what is in it, and the record's own
    /// page still asks before it draws. That is the one place a failed answer
    /// doesn't hold what it is about.
    public func takenDown(viewerDid: String?, uris: [String], moderator: ModeratorStore? = nil) -> Set<String> {
        let now = clock.now()
        return Set(Self.listed(viewerDid: viewerDid, uris: uris).filter {
            said($0, now, moderator) || said(Moderator.probeOwner($0), now, moderator)
        })
    }

    /// Whether everything of the list is answered, so a caller knows to ask.
    public func knowsList(viewerDid: String?, uris: [String], moderator: ModeratorStore? = nil) -> Bool {
        missing(Self.listKeys(Self.listed(viewerDid: viewerDid, uris: uris)), clock.now(), moderator).isEmpty
    }

    /// The list's last read failed, or one is under way: nothing to ask now.
    func listWaits(viewerDid: String?, uris: [String]) -> Bool {
        let keys = Self.listKeys(Self.listed(viewerDid: viewerDid, uris: uris))
        return failed.contains(keys) || reading.contains(keys)
    }

    /// Asks about a list's records and their owners.
    @discardableResult public func askList(viewerDid: String?, uris: [String], moderator: ModeratorStore? = nil) async -> Bool {
        await read(Self.listKeys(Self.listed(viewerDid: viewerDid, uris: uris)), moderator)
    }
}
