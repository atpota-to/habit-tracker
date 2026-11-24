import Foundation

// hooks/useGameMatch.js minus the writes (12 §8.4, §13): what a game
// tracker's page keeps between its store calls, and the words those calls
// toast. Two values, as the hook has two scopes:
//
// - `GameMatchState` is one hook's `busy`. Each part of the page that calls
//   `useGameMatch` on the web has its own: the top (the scorecard, the
//   rounds, the Cricket board), the foot and `MatchSheet`. So each of their
//   view models holds its own value, and a round saving at the top does not
//   hold up an End pressed in the foot.
// - `GameDiscardHolds` is the hook module's `discardToasts`, one map for the
//   whole app, by tracker. The app keeps one value of it for as long as it
//   runs (`GameMatchViewModel`'s, on the main actor), so a page opened
//   again still takes down the Undo a page before it left up.
//
// A view model makes the calls in the order the hook makes them (`state` its
// own `GameMatchState`, `holds` the app's `GameDiscardHolds`):
//
//   every write    `guard state.startWrite() else { return { ok: false } }`,
//                  then the call, then `state.finishWrite()` however it
//                  ended (`run`). The hook answers the call's own answer, or
//                  `{ ok: true }` for none.
//   start          inside the write, before `startGameSession`: dismiss the
//                  toast `holds.forgetDiscard(uri)` answers.
//   deleteRound    `removedRound(current, index:)` before the call; when it
//                  answers `ok` and a round was removed, toast
//                  `roundDeletedWords(index:)`, whose Undo (outside any
//                  write) reads the match again and, when it is still
//                  there, makes `restoreOps(now, removed:, index:)` in
//                  order: `.edit` through `editGameRound(t, now, index,
//                  round)`, `.add` through `addGameRound(t, now, round)`.
//   end            `endGameSession(t, session, result:)`; when it answers
//                  `ok`, toast `endWords(t, current)` over the match as it
//                  is after the end.
//   discard        the match as it is now (`current`), or `{ ok: false }`
//                  when it is gone; `deleteGameSession`; dismiss the toast
//                  `holds.forgetDiscard(uri)` answers; push
//                  `discardedWords`, whose Undo calls
//                  `holds.discardUndone(uri)` and then `restoreEntry(t,
//                  kept)`; `holds.holdDiscard(uri, toast:)` with the pushed
//                  toast's id; and `GameDiscardHolds.discardHold` later,
//                  `holds.discardExpired(uri, toast:)`. Answers `{ ok: true }`.
//   dropDiscardUndo  (the start sheet opening; not a write) dismiss the
//                  toast `holds.forgetDiscard(uri)` answers.
//
// A write that runs on after its page has closed (the web's hook goes on
// past an unmount) finishes on its own view model's `state` and still
// toasts and holds through the app's `holds`.
//
// The discard Undo is held for `discardHold`, 6 s, as the JS's timer holds
// it, though the toast itself stays 8 s (a toast with a button stays at
// least `ToastCenter.actionTTL`): a match started in the last 2 s does not
// take the old toast down. That is the web's behaviour, kept.

/// One part's writes, one at a time: the `busy` of one `useGameMatch` call
/// (the page's top, its foot, `MatchSheet`), with the matches and the words
/// every part reads.
public struct GameMatchState: Sendable, Hashable {
    /// A write is running (`busy`).
    public private(set) var busy = false

    public init() {}

    // MARK: - One write at a time (`run`)

    /// Starts a write: true, and `busy`, when none runs; false while one
    /// does, and the caller answers `{ ok: false }` without writing.
    public mutating func startWrite() -> Bool {
        if busy { return false }
        busy = true
        return true
    }

    /// The write has ended, however it ended.
    public mutating func finishWrite() {
        busy = false
    }

    // MARK: - The matches

    /// `live`: the match in play (`liveMatchRkey`), or nil.
    public static func live(_ entries: [EntryRef]) -> EntryRef? {
        guard let rkey = GameModel.liveMatchRkey(entries) else { return nil }
        return entries.first { JSText.utf8Equal($0.rkey, rkey) }
    }

    /// `current(session)`: the match as the store holds it now, by its
    /// record key, or nil when it is gone.
    public static func current(_ entries: [EntryRef], _ session: EntryRef?) -> EntryRef? {
        guard let session else { return nil }
        return entries.first { JSText.utf8Equal($0.rkey, session.rkey) }
    }

    /// The round `deleteRound(session, index)` takes out, read before it
    /// does: the `index`th of the match's rounds in play order, or nil when
    /// there is none there (or what is there is `null`, `0`, `false` or
    /// `""`, which the JS does not count as a round). A round that is no
    /// object is an empty one, as the JS's Undo writes it back.
    public static func removedRound(_ session: EntryRef?, index: Int) -> GameRound? {
        let rounds = roundsInPlayOrder(session?.value["rounds"]?.arrayValue ?? [])
        guard rounds.indices.contains(index), jsTruthy(rounds[index]) else { return nil }
        return GameRound(raw: rounds[index].objectValue ?? [:])
    }

    /// The writes the Undo of a deleted round makes, over the match as it is
    /// when Undo is pressed: `restoreRoundOps(now.value.rounds, removed,
    /// index)`. A round of `now` that is no object is an empty one, as the
    /// JS reads it.
    public static func restoreOps(_ now: EntryRef, removed: GameRound, index: Int) -> [RoundRestoreOp] {
        let rounds = (now.value["rounds"]?.arrayValue ?? []).map { GameRound(raw: $0.objectValue ?? [:]) }
        return Scorecard.restoreRoundOps(current: rounds, removed: removed, index: index)
    }

    // MARK: - The words

    /// `Match discarded` (info, 6 s), with Undo.
    public static let discardedWords = ToastWords("Match discarded", .info, ttl: .milliseconds(6000), action: "Undo")

    /// `Round 3 deleted` (info, 6 s), with Undo. `index` counts from 0.
    public static func roundDeletedWords(index: Int) -> ToastWords {
        ToastWords("Round \(index == .max ? index : index + 1) deleted", .info, ttl: .milliseconds(6000), action: "Undo")
    }

    /// How a match ended, over the match as it is once ended (success,
    /// 3.5 s): `Won 112 to 98 against Sam`, `Drew 3 to 3`, `Match over, 72`
    /// (no result), `Match over`. The opponent is named only beside a
    /// result. `done` is nil when the match is gone.
    ///
    /// A result this app does not know is left out of the words, as the JS
    /// leaves out what `RESULT_WORD` has no word for (narrower: the JS
    /// finds a function there for `constructor` and the other members of
    /// `Object.prototype`, and prints it).
    public static func endWords(_ t: TrackerRef, _ done: EntryRef?, locale: Locale) -> ToastWords {
        let value = done?.entry
        let score = Scorecard(locale: locale).matchTotals(t, value).line
        let opponent = JSText.trim(jsTruthyText(done?.value["opponent"]) ?? "")
        let result = done?.value["result"]
        let decided = jsTruthy(result)
        let how = decided ? GameResult(rawValue: jsString(result)).flatMap { GameModel.resultWord[$0] } : "Match over\(score.isEmpty ? "" : ",")"
        let parts = [how ?? "", score, !opponent.isEmpty && decided ? "against \(opponent)" : ""]
        return ToastWords(parts.filter { !$0.isEmpty }.joined(separator: " "), .success, ttl: .milliseconds(3500))
    }

    // MARK: - The foot's words (GameFoot.jsx)

    /// The foot's end button asks how the match ended (`EndSheet`) before it
    /// ends it: a game whose results you pick (`resultMode` `manual`).
    public static func endAsks(_ t: TrackerRef) -> Bool {
        GameModel.resultModeOf(t) == "manual"
    }

    /// The end button over the match in play: `End the match` when it asks
    /// (`endAsks`), else what `GameModel.endButton` names from the scores
    /// (`End as a win`, `End the match`).
    public static func endLabel(_ t: TrackerRef, _ live: EntryRef) -> String {
        if endAsks(t) { return "End the match" }
        return GameModel.endButton(resultMode: GameModel.resultModeOf(t), picked: nil, derived: GameModel.derivedResult(t, live.entry)).label
    }

    /// `EndSheet`'s description: `112 to 98 against Sam`, the score alone,
    /// `against Sam` alone, or nil for neither.
    public static func endSheetLine(_ t: TrackerRef, _ session: EntryRef?, locale: Locale) -> String? {
        let line = Scorecard(locale: locale).matchTotals(t, session?.entry).line
        let opponent = JSText.trim(jsTruthyText(session?.value["opponent"]) ?? "")
        let words = [line, opponent.isEmpty ? "" : "against \(opponent)"].filter { !$0.isEmpty }.joined(separator: " ")
        return words.isEmpty ? nil : words
    }

    /// The foot's polite status: `A match against Sam is in play.`, `A match
    /// is in play.` (an opponent with no name, or one named `Them`, which
    /// reads as none), or `""` with no match in play.
    public static func playingLine(_ live: EntryRef?) -> String {
        guard let live else { return "" }
        let name = Scorecard.oppName(live.entry)
        return JSText.utf8Equal(name, "Them") ? "A match is in play." : "A match against \(name) is in play."
    }

    /// `Log a past one`'s label: `Log a past one: a match of Darts` (`the
    /// game` unnamed).
    public static func logPastLabel(_ t: TrackerRef) -> String {
        "Log a past one: a match of \(jsTruthyText(t.value["name"]) ?? "the game")"
    }
}

/// The one held `Match discarded` Undo per tracker: `useGameMatch.js`'s
/// module-level `discardToasts`, shared by every part and every page, so
/// the app keeps one value of it (the header says where). A tracker's URI
/// is ASCII, so the map is a dictionary.
public struct GameDiscardHolds: Sendable, Hashable {
    /// How long a discard's Undo is held for a start to take down: the
    /// JS's `setTimeout(…, 6000)`.
    public static let discardHold: Duration = .milliseconds(6000)

    /// The open `Match discarded` toast's id, by tracker URI.
    public private(set) var discardToasts: [String: Int] = [:]

    public init() {}

    /// `forgetDiscard(uri)`: lets go of the tracker's held discard toast and
    /// answers its id, for the caller to dismiss; nil when none is held (or
    /// there is no URI).
    public mutating func forgetDiscard(_ uri: String?) -> Int? {
        guard let uri, !uri.isEmpty, let id = discardToasts[uri], id != 0 else { return nil }
        discardToasts[uri] = nil
        return id
    }

    /// The `Match discarded` toast just pushed for the tracker (its id).
    public mutating func holdDiscard(_ uri: String, toast id: Int) {
        discardToasts[uri] = id
    }

    /// Its Undo was pressed: the toast goes by itself, and the hold with it.
    public mutating func discardUndone(_ uri: String) {
        discardToasts[uri] = nil
    }

    /// `discardHold` has passed since the toast `id` was pushed: let it go,
    /// unless a newer one is held.
    public mutating func discardExpired(_ uri: String, toast id: Int) {
        if discardToasts[uri] == id { discardToasts[uri] = nil }
    }
}
