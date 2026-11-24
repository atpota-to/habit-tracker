// hooks/useUserLevel.js's module cache (03 §3.8, 00 C-38): other people's
// levels, read from the AppView once a DID and kept for the life of the
// process, so the same DID is not read again across cards and profiles.
// The feed fills it from its batched read (`primeUserLevels`); a chip or a
// profile's Badges tab reads one DID through it (`useUserLevel`).
//
// The one level cache (C-38): the services fill it off the main actor,
// and 13's `SocialCaches` reads levels through it for the views.
//
// What it keeps, as the hook keeps it:
// - an answer: a level, or nil for an account with no level row ("no
//   level yet" is known), never to be read again;
// - not a read that failed: `level(for:)` answers nil and calls `onError`,
//   and the next call reads again (`useUserLevel`'s `retry()`, its next
//   mount, coming back online);
// - nothing with no AppView: nil, with no read and nothing kept.
// There is no expiry, so no clock: the JS keeps every answer until the page
// is closed.
//
// Two calls for one DID at once each read it, as two of the hook's mounts
// do (the actor does not hold a call across its read); the later answer is
// the one kept.

import Foundation

public actor UserLevelCache {
    /// DID → its level, or nil for one known to have none. Keyed by the
    /// DID's code units, as the JS `Map` is.
    private var levels: [[UInt8]: UserLevel?] = [:]

    public init() {}

    /// `primeUserLevels(map)`: keeps each DID's level from a batched read
    /// (`LevelingService.loadLevels`). Only the DIDs in `levels` are set: a
    /// DID with no row stays unknown, and is read when it is asked for.
    public func prime(_ levels: [String: UserLevel]) {
        for (did, level) in levels { self.levels[Array(did.utf8)] = .some(level) }
    }

    /// What is kept for `did`: `.none` when it is unknown (never read, or
    /// its read failed), `.some(nil)` when it is known to have no level.
    /// An empty `did` is always unknown (`!!did && cache.has(did)`).
    public func cached(_ did: String) -> UserLevel?? {
        guard !did.isEmpty, let kept = levels[Array(did.utf8)] else { return .none }
        return .some(kept)
    }

    /// `useUserLevel(did)`'s level: the kept answer, else one read through
    /// `loader.loadLevel`, kept unless it failed.
    ///
    /// nil with no read for an empty `did` and for no AppView. A read that
    /// failed answers nil, calls `onError` once with its error and keeps
    /// nothing.
    public func level(for did: String, loader: LevelingService, onError: ReadErrorHandler? = nil) async -> UserLevel? {
        if case let .some(kept) = cached(did) { return kept }
        guard !did.isEmpty, loader.isConfigured else { return nil }
        let (level, error) = await loader.levelRead(did)
        if let error {
            onError?(error)
            return nil
        }
        levels[Array(did.utf8)] = .some(level)
        return level
    }
}
