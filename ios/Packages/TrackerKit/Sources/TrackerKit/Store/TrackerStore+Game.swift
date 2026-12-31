// Matches (docs/ios/port/02-store.md §2.12; `src/state/trackerStore.js
// #startGameSession` to `#logGameSession`): a match is one entry from its start
// to its end, put again under its rkey with each round, so a live one syncs as
// one record. What its rounds make of its total and its result is
// `Pure/GameScoring.swift`'s.

import Foundation

public extension TrackerStore {
    /// Starts a match: an entry with no rounds and no end yet.
    @discardableResult
    func startGameSession(_ tracker: RepoRecord, opponent: String? = nil, date: String? = nil) -> OkResult {
        guard did != nil else { return OkResult(ok: false) }
        if let refusal = refuseReadOnly(tracker) { return OkResult(ok: false, refusal: refusal) }
        let rkey = ids.tid()
        var match = entryValue(tracker, .game, date: entryDay(date))
        match["startedAt"] = .string(nowIso)
        match["rounds"] = []
        match["opponent"] = JSONValue.trimmed(opponent)
        putEntry(tracker, rkey, match)
        return OkResult(ok: true, rkey: rkey)
    }

    /// Adds a round at the end.
    @discardableResult
    func addGameRound(_ tracker: RepoRecord, session: RepoRecord, round: GameRound) -> OkResult {
        changeRounds(tracker, session) { rounds in
            rounds.append(Self.storedRound(round, at: rounds.count))
        }
    }

    /// Scores one round again. An index the match doesn't have changes nothing.
    @discardableResult
    func editGameRound(_ tracker: RepoRecord, session: RepoRecord, index: Int, round: GameRound) -> OkResult {
        changeRounds(tracker, session) { rounds in
            if rounds.indices.contains(index) { rounds[index] = Self.storedRound(round, at: index) }
        }
    }

    /// Takes a round out; those after it move up one.
    @discardableResult
    func deleteGameRound(_ tracker: RepoRecord, session: RepoRecord, index: Int) -> OkResult {
        changeRounds(tracker, session) { rounds in
            if rounds.indices.contains(index) { rounds.remove(at: index) }
            for i in rounds.indices {
                var round = rounds[i].objectValue ?? [:]
                round["index"] = .int(i)
                rounds[i] = .object(round)
            }
        }
    }

    /// Ends a match now: won, lost or drawn as `result` says, else as its
    /// scores do when the tracker takes results from them.
    @discardableResult
    func endGameSession(_ tracker: RepoRecord, session: RepoRecord, result: GameResult? = nil) -> OkResult {
        let ended = changeMatch(tracker, session) { match in
            match["endedAt"] = .string(nowIso)
            match = GameScoring.stamped(tracker, GameScoring.withTotal(tracker, match), picked: result)
        }
        // A match is something to share once it is over.
        if ended.ok { maybeAutoShare(tracker, entry: session.rkey) }
        return ended
    }

    /// Corrects a match's result by hand, nil for none. It isn't a new match:
    /// when it ended stays.
    @discardableResult
    func setGameResult(_ tracker: RepoRecord, session: RepoRecord, result: GameResult?) -> OkResult {
        changeMatch(tracker, session) { $0["result"] = result.map { .string($0.rawValue) } }
    }

    /// Corrects who a match was against; blank for nobody.
    @discardableResult
    func setGameOpponent(_ tracker: RepoRecord, session: RepoRecord, opponent: String?) -> OkResult {
        changeMatch(tracker, session) { $0["opponent"] = JSONValue.trimmed(opponent) }
    }

    /// Deletes a match, over or still in play.
    func deleteGameSession(_ tracker: RepoRecord, session: RepoRecord) {
        guard did != nil, !session.rkey.isEmpty else { return }
        deleteEntry(tracker, session.rkey)
    }

    /// Abandons a match in play.
    func cancelGameSession(_ tracker: RepoRecord, session: RepoRecord) {
        deleteGameSession(tracker, session: session)
    }

    /// Logs a match already played, its rounds and all.
    @discardableResult
    func logGameSession(_ tracker: RepoRecord, rounds: [GameRound], opponent: String? = nil, result: GameResult? = nil,
                        date: String? = nil) -> OkResult {
        guard did != nil else { return OkResult(ok: false) }
        if let refusal = refuseReadOnly(tracker) { return OkResult(ok: false, refusal: refusal) }
        let rkey = ids.tid()
        var match = entryValue(tracker, .game, date: entryDay(date))
        match["startedAt"] = .string(nowIso)
        match["endedAt"] = .string(nowIso)
        match["rounds"] = .array(rounds.enumerated().map { Self.storedRound($1, at: $0) })
        match["opponent"] = JSONValue.trimmed(opponent)
        putEntry(tracker, rkey, GameScoring.stamped(tracker, GameScoring.withTotal(tracker, match), picked: result))
        maybeAutoShare(tracker, entry: rkey)
        return OkResult(ok: true, rkey: rkey)
    }
}

private extension TrackerStore {
    /// Changes a match as the store holds it, whatever copy the screen has.
    func changeMatch(_ tracker: RepoRecord, _ session: RepoRecord, _ change: (inout JSONObject) -> Void) -> OkResult {
        guard did != nil, var match = entry(session.rkey, of: tracker.uri)?.value else { return OkResult(ok: false) }
        change(&match)
        putEntry(tracker, session.rkey, match)
        return OkResult(ok: true)
    }

    /// Its rounds: the total follows them, and so does a finished match's
    /// result when it came from them.
    func changeRounds(_ tracker: RepoRecord, _ session: RepoRecord, _ change: (inout [JSONValue]) -> Void) -> OkResult {
        changeMatch(tracker, session) { match in
            var rounds = match["rounds"]?.arrayValue ?? []
            change(&rounds)
            match = GameScoring.withRounds(tracker, match, rounds: rounds)
        }
    }

    /// A round as the record holds it: its place, and only cells with a key.
    static func storedRound(_ round: GameRound, at index: Int) -> JSONValue {
        var out = GameScoring.normalizedRound(round.raw)
        out["index"] = .int(index)
        return .object(out)
    }
}
