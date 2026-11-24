import Foundation

// trackerStore.js's game sessions (02 §1.8's game rows, §2.9's game shape
// and helpers): a match is an entry at a fresh TID (many a day),
// `trackerKind: 'game'`, its rounds in `rounds` (`{ index, fields,
// oppFields? }`), `startedAt`, and once it is over `endedAt` and `result`;
// an optional `opponent`, and the player's scored total as `value`
// (`GameScoring.withGameTotal`). A round comes in as a `GameRound` and a
// result as a `GameResult` (00 C-7); the match is written as the object it
// is.
//
// A match is made in play and edited round by round under the same key, so
// the outbox keeps one op for it however many rounds are added before a
// flush. Each edit reads the match as the store holds it now (not the copy
// the caller passed), so edits made one after another build on each other.
// Every write replaces the row whole, its URI built afresh and its CID
// dropped, as `putGameSession` does.
//
// Only a new match refuses an archived tracker; the round edits, the end,
// the result and the opponent do not (02 §2.25 #4), and with no match held
// (signed out, nothing loaded) they answer `ok: false`.

public extension TrackerStore {
    /// `startGameSession(tracker, { opponent, date })`: a match started, in
    /// play (no rounds, no end), at a new key. The opponent is written
    /// trimmed when anything is left; `date` nil or empty is today.
    /// Refused with no account and for an archived tracker (with its toast
    /// and refusal). Answers the new key.
    @discardableResult
    func startGameSession(_ tracker: TrackerRef, opponent: String? = nil, date: String? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        let rkey = ids.tid()
        let now = ISOTime.string(clock.now())
        var record: JSONObject = [
            "$type": .string(TrackerCollection.entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.game.rawValue),
            "date": .string(entryDay(date)),
            "rounds": .array([]),
            "startedAt": .string(now),
            "visibility": Self.entryVisibility(tracker.value),
            "createdAt": .string(now),
        ]
        let name = JSText.trim(opponent ?? "")
        if !name.isEmpty { record["opponent"] = .string(name) }
        putGameSession(tracker, rkey: rkey, record: record)
        return OkResult(ok: true, rkey: rkey)
    }

    /// `addGameRound(tracker, session, round)`: a round added to the end of
    /// the match (`index` its place), the total following
    /// (`GameScoring.withRounds`: on a finished match whose result came
    /// from its scores, the result too). `ok: false` when the store holds
    /// no match at `session`'s key.
    @discardableResult
    func addGameRound(_ tracker: TrackerRef, session: EntryRef, round: GameRound) -> OkResult {
        guard let current = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        var rounds = Self.rounds(of: current)
        rounds.append(.object(Self.indexed(GameScoring.normalizeRound(round).raw, rounds.count)))
        putGameSession(tracker, rkey: session.rkey, record: GameScoring.withRounds(tracker, current: current, rounds: rounds))
        return OkResult(ok: true)
    }

    /// `editGameRound(tracker, session, index, round)`: the round at
    /// `index` replaced (an index past the end changes none, and the match
    /// is still written), the total and a derived result following.
    /// `ok: false` when the store holds no match at `session`'s key.
    @discardableResult
    func editGameRound(_ tracker: TrackerRef, session: EntryRef, index: Int, round: GameRound) -> OkResult {
        guard let current = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        let rounds = Self.rounds(of: current).enumerated().map { place, held in
            place == index ? .object(Self.indexed(GameScoring.normalizeRound(round).raw, place)) : held
        }
        putGameSession(tracker, rkey: session.rkey, record: GameScoring.withRounds(tracker, current: current, rounds: rounds))
        return OkResult(ok: true)
    }

    /// `deleteGameRound(tracker, session, index)`: the round at `index`
    /// taken out and the rest numbered again from 0, the total and a
    /// derived result following. `ok: false` when the store holds no match
    /// at `session`'s key.
    @discardableResult
    func deleteGameRound(_ tracker: TrackerRef, session: EntryRef, index: Int) -> OkResult {
        guard let current = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        let kept = Self.rounds(of: current).enumerated().filter { $0.offset != index }.map(\.element)
        // `{ ...r, index: i }`: a round that is no object spreads as the JS
        // spreads it (a string's units and a list's items under their
        // indexes, nothing of a number, a boolean or `null`).
        let rounds = kept.enumerated().map { place, held in JSONValue.object(Self.indexed(PostService.spread(held), place)) }
        putGameSession(tracker, rkey: session.rkey, record: GameScoring.withRounds(tracker, current: current, rounds: rounds))
        return OkResult(ok: true)
    }

    /// `endGameSession(tracker, session, { result })`: the match ended now,
    /// its total worked out and its result stamped (`GameScoring
    /// .stampResult`: `result` when one is picked; with none and the mode
    /// `derived`, the scores'). `ok: false` when the store holds no match
    /// at `session`'s key.
    @discardableResult
    func endGameSession(_ tracker: TrackerRef, session: EntryRef, result: GameResult? = nil) -> OkResult {
        guard var record = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        record["endedAt"] = .string(ISOTime.string(clock.now()))
        record = GameScoring.stampResult(tracker, GameScoring.withGameTotal(tracker, record), explicit: result)
        putGameSession(tracker, rkey: session.rkey, record: record)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: true }).catch(() => {})`
        // (trackerStore.js 2335): a finished match is the shareable datapoint.
        return OkResult(ok: true)
    }

    /// `setGameResult(tracker, session, result)`: a finished match's result
    /// corrected by hand. Only `result` changes (`endedAt`, the day and the
    /// total are kept, and nothing is shared): a result is written, nil
    /// takes it off (as the JS does for any word that is not `win`, `loss`
    /// or `draw`). `ok: false` when the store holds no match at `session`'s
    /// key.
    @discardableResult
    func setGameResult(_ tracker: TrackerRef, session: EntryRef, result: GameResult?) -> OkResult {
        guard var record = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        record["result"] = result.map { .string($0.rawValue) }
        putGameSession(tracker, rkey: session.rkey, record: record)
        return OkResult(ok: true)
    }

    /// `setGameOpponent(tracker, session, opponent)`: who a match was
    /// played against, corrected (a typo would split head to head). Written
    /// trimmed; nil or text that trims to nothing takes it off. `ok: false`
    /// when the store holds no match at `session`'s key.
    @discardableResult
    func setGameOpponent(_ tracker: TrackerRef, session: EntryRef, opponent: String?) -> OkResult {
        guard var record = currentSession(tracker, rkey: session.rkey) else { return OkResult(ok: false) }
        let name = JSText.trim(opponent ?? "")
        record["opponent"] = name.isEmpty ? nil : .string(name)
        putGameSession(tracker, rkey: session.rkey, record: record)
        return OkResult(ok: true)
    }

    /// `deleteGameSession(tracker, session)`: a match taken out (one in play
    /// abandoned, or a finished one deleted), here and on the PDS (in the
    /// tracker's space when it has one). Nothing with no account or for a
    /// session with no key.
    func deleteGameSession(_ tracker: TrackerRef, session: EntryRef) {
        guard !noAccount, !session.rkey.isEmpty else { return }
        dropEntry(tracker, rkey: session.rkey)
    }

    /// `cancelGameSession`: `deleteGameSession` by its other name.
    func cancelGameSession(_ tracker: TrackerRef, session: EntryRef) {
        deleteGameSession(tracker, session: session)
    }

    /// `logGameSession(tracker, { rounds, opponent, result, date })`: a past
    /// match logged in one go, at a new key: its rounds numbered from 0 (each
    /// as `GameScoring.normalizeRound` keeps it), started, ended and made
    /// now, the opponent trimmed, its total and its result stamped as
    /// `endGameSession` stamps them. `date` nil or empty is today.
    ///
    /// Refused with no account and for an archived tracker (with its toast
    /// and refusal). Answers the new key.
    @discardableResult
    func logGameSession(_ tracker: TrackerRef, rounds: [GameRound], opponent: String? = nil, result: GameResult? = nil,
                        date: String? = nil) -> OkResult {
        guard !noAccount else { return OkResult(ok: false) }
        if refuseArchived(tracker) { return OkResult(ok: false, refusal: .archived) }
        let rkey = ids.tid()
        let now = ISOTime.string(clock.now())
        var base: JSONObject = [
            "$type": .string(TrackerCollection.entry.nsid),
            "tracker": .string(tracker.uri),
            "trackerKind": .string(Substrate.game.rawValue),
            "date": .string(entryDay(date)),
            "rounds": .array(rounds.enumerated().map { place, round in .object(Self.indexed(GameScoring.normalizeRound(round).raw, place)) }),
            "startedAt": .string(now),
            "endedAt": .string(now),
            "visibility": Self.entryVisibility(tracker.value),
            "createdAt": .string(now),
        ]
        let name = JSText.trim(opponent ?? "")
        if !name.isEmpty { base["opponent"] = .string(name) }
        let record = GameScoring.stampResult(tracker, GameScoring.withGameTotal(tracker, base), explicit: result)
        putGameSession(tracker, rkey: rkey, record: record)
        // HOOK(3o): `maybeAutoShare(tracker, { isNew: true }).catch(() => {})`
        // (trackerStore.js 2399).
        return OkResult(ok: true, rkey: rkey)
    }
}

extension TrackerStore {
    /// `currentSession(trackerUri, rkey)`: the record of the match the store
    /// holds now at `rkey` in the tracker's list, or nil.
    func currentSession(_ tracker: TrackerRef, rkey: String) -> JSONObject? {
        (entriesByTracker[tracker.uri] ?? []).first { JSText.utf8Equal($0.rkey, rkey) }?.value
    }

    /// `putGameSession(tracker, rkey, record)`: the match at `rkey` written
    /// whole (the row replaced by `{ rkey, value }`, or appended), the list
    /// sorted `byEntryTime`, then the snapshot and the put.
    func putGameSession(_ tracker: TrackerRef, rkey: String, record: JSONObject) {
        let list = entriesByTracker[tracker.uri] ?? []
        let row = entryRow(rkey: rkey, record: record)
        let next = list.contains { JSText.utf8Equal($0.rkey, rkey) }
            ? list.map { JSText.utf8Equal($0.rkey, rkey) ? row : $0 }
            : list + [row]
        entriesByTracker[tracker.uri] = next.stableSorted(by: byEntryTime)
        persist()
        enqueuePut(TrackerCollection.entry.nsid, rkey: rkey, record: record)
    }

    /// `cur.value.rounds || []`: a match's rounds, a list or none.
    static func rounds(of record: JSONObject) -> [JSONValue] {
        record["rounds"]?.arrayValue ?? []
    }

    /// `{ index, ...round }`: a round with its place.
    static func indexed(_ round: JSONObject, _ index: Int) -> JSONObject {
        var out = round
        out["index"] = .int(index)
        return out
    }
}
