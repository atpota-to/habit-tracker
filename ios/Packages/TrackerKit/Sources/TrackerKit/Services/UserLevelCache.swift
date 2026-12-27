// Services/UserLevelCache.swift (owner 03; docs/ios/port/03-services.md §3.8;
// the module cache of `src/hooks/useUserLevel.js`): the levels already read,
// so one person's chip on ten cards is one read.

import Foundation
import Synchronization

public actor UserLevelCache {
    /// A nil value: they are known to have none.
    private var levels: [String: UserLevel?] = [:]
    /// The copy the screens read, on the main actor.
    private nonisolated let shown = Mutex<(@MainActor @Sendable ([String: UserLevel]) -> Void)?>(nil)

    public init() {}

    /// `primeUserLevels`: keeps a page's levels, and what the screens read has
    /// them once this returns. Someone the page didn't find stays unknown.
    public func prime(_ levels: [String: UserLevel]) async {
        for (did, level) in levels { self.levels.updateValue(level, forKey: did) }
        guard let shown = shown.withLock({ $0 }) else { return }
        await shown(levels)
    }

    /// Whom to tell of a page's levels, in the place of who was told before.
    nonisolated func tell(_ shown: @escaping @MainActor @Sendable ([String: UserLevel]) -> Void) {
        self.shown.withLock { $0 = shown }
    }

    /// nil: not known. `.some(nil)`: known to have none.
    public func cached(_ did: String) -> UserLevel?? {
        levels[did]
    }

    /// Someone's level, read when it isn't known. What the AppView answers is
    /// kept for the life of the app, a "none yet" too, but never a read that
    /// failed: `cached` still says unknown after one, which is how a caller
    /// tells it from "none", and asking again reads again.
    public func level(for did: String, loader: LevelingService) async -> UserLevel? {
        if let known = levels[did] { return known }
        guard !did.isEmpty, loader.isConfigured else { return nil }
        let (level, error) = await loader.readLevel(did)
        // Another card's read may have landed while this one failed.
        guard error == nil else { return levels[did] ?? nil }
        levels.updateValue(level, forKey: did)
        return level
    }

    /// At an account change, with everything else the session kept of people.
    public func removeAll() {
        levels = [:]
    }
}
