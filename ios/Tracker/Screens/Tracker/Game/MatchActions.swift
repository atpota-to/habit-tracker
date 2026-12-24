// A match's writes with their words (docs/ios/port/12-screens-trackers.md
// §8.4; `src/hooks/useGameMatch.js`), each made at once through the store: the
// page, the foot, the board's inspector and a match's sheet all score through
// here. How a match ended is always said, and a round or a match that went has
// Undo.

import Observation
import TrackerKit

@MainActor @Observable final class MatchActions {
    /// One write runs at a time.
    private(set) var state = GameMatchState()
    @ObservationIgnored private var discards = HeldDiscards()
    /// The match started just now, until its scorecard takes it.
    @ObservationIgnored private var started: String?
    @ObservationIgnored private let store: TrackerStore
    @ObservationIgnored private let toasts: ToastCenter
    @ObservationIgnored private let clock: any StoreClock

    /// How long an Undo is on offer.
    private static let undo: Duration = .seconds(6)

    init(store: TrackerStore, toasts: ToastCenter, clock: any StoreClock) {
        self.store = store
        self.toasts = toasts
        self.clock = clock
    }

    // MARK: - The match

    /// The match in play, nil with none.
    func live(_ t: TrackerRef) -> EntryRef? {
        let entries = store.entries(for: t.uri)
        return GameModel.liveMatchRkey(entries).flatMap { rkey in entries.first { JSText.utf8Equal($0.rkey, rkey) } }
    }

    /// A match as the store has it now; nil once it is gone.
    func match(_ rkey: String, of t: TrackerRef) -> EntryRef? {
        store.entries(for: t.uri).first { JSText.utf8Equal($0.rkey, rkey) }
    }

    /// Starts a match, which moves on from one discarded before it: an Undo
    /// after this would bring a second match into play.
    @discardableResult
    func start(_ t: TrackerRef, against opponent: String? = nil) -> OkResult {
        write {
            dropDiscardUndo(of: t)
            let begun = store.startGameSession(t, opponent: opponent)
            if begun.ok { started = live(t)?.rkey }
            return begun
        }
    }

    /// Whether `rkey` is the match started just now, once: its scorecard takes
    /// focus for the first round.
    func takeStarted(_ rkey: String) -> Bool {
        guard started == rkey else { return false }
        started = nil
        return true
    }

    /// Takes the "Match discarded · Undo" toast down: the sheet that starts the
    /// next one opens over it.
    func dropDiscardUndo(of t: TrackerRef) {
        if let toast = discards.forget(t.uri) { toasts.dismiss(toast) }
    }

    /// Ends a match, as `result` says or as its scores do, and says how it went.
    @discardableResult
    func end(_ t: TrackerRef, _ session: EntryRef, as result: GameResult? = nil) -> OkResult {
        write {
            let ended = store.endGameSession(t, session: session, result: result)
            if ended.ok {
                toasts.push(GameMatchState.endedWords(t, match(session.rkey, of: t)?.entry, locale: clock.locale), .success,
                            ttl: GameMatchState.endedTTL)
            }
            return ended
        }
    }

    /// Deletes a match, with Undo until another starts.
    @discardableResult
    func discard(_ t: TrackerRef, _ session: EntryRef) -> OkResult {
        write {
            guard let kept = match(session.rkey, of: t) else { return OkResult(ok: false) }
            store.deleteGameSession(t, session: kept)
            let uri = t.uri
            dropDiscardUndo(of: t)
            // The toast's own id, which its Undo has to let go of.
            let id = Held()
            id.toast = toasts.push(GameMatchState.discardedWords, .info, ttl: Self.undo, action: ToastAction(label: "Undo") { [self] in
                if let toast = id.toast { discards.release(toast, for: uri) }
                store.restoreEntry(t, entry: kept)
            })
            if let toast = id.toast {
                if let last = discards.hold(toast, for: uri) { toasts.dismiss(last) }
            }
            return OkResult(ok: true)
        }
    }

    private final class Held { var toast: Int? }

    // MARK: - Its rounds

    @discardableResult
    func addRound(_ t: TrackerRef, _ session: EntryRef, _ round: GameRound) -> OkResult {
        write { store.addGameRound(t, session: session, round: round) }
    }

    @discardableResult
    func editRound(_ t: TrackerRef, _ session: EntryRef, at index: Int, _ round: GameRound) -> OkResult {
        write { store.editGameRound(t, session: session, index: index, round: round) }
    }

    /// Deletes a round. Undo puts it back where it was; those scored since stay
    /// after it.
    @discardableResult
    func deleteRound(_ t: TrackerRef, _ session: EntryRef, at index: Int) -> OkResult {
        write {
            let removed = GameMatchState.round(match(session.rkey, of: t)?.entry, at: index)
            let deleted = store.deleteGameRound(t, session: session, index: index)
            if deleted.ok, let removed {
                toasts.push(GameMatchState.roundDeletedWords(index: index), .info, ttl: Self.undo, action: ToastAction(label: "Undo") { [self] in
                    restore(removed, at: index, in: session.rkey, of: t)
                })
            }
            return deleted
        }
    }

    private func restore(_ round: GameRound, at index: Int, in rkey: String, of t: TrackerRef) {
        guard let now = match(rkey, of: t) else { return }
        for op in Scorecard.restoreRoundOps(current: now.entry.rounds ?? [], removed: round, index: index) {
            switch op {
            case .edit(let index, let round): store.editGameRound(t, session: now, index: index, round: round)
            case .add(let round): store.addGameRound(t, session: now, round: round)
            }
        }
    }

    // MARK: - Correcting one

    /// Changes how a finished match went; it keeps its end and its day.
    @discardableResult
    func setResult(_ t: TrackerRef, _ session: EntryRef, _ result: GameResult?) -> OkResult {
        write { store.setGameResult(t, session: session, result: result) }
    }

    @discardableResult
    func setOpponent(_ t: TrackerRef, _ session: EntryRef, _ name: String) -> OkResult {
        write { store.setGameOpponent(t, session: session, opponent: name) }
    }

    private func write(_ change: () -> OkResult) -> OkResult {
        guard state.begin() else { return OkResult(ok: false) }
        defer { state.finish() }
        return change()
    }
}
