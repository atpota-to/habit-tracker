// Private parts with nothing to belong to (docs/ios/port/02-store.md §2.10;
// `src/state/trackerStore.js#stillGone`).

/// The parts whose tracker or folder a load didn't find, and when each was
/// first found so.
///
/// A load reads the parts a little after the trackers and folders they name,
/// so one that stands alone may have been made with its tracker, on another
/// device, in between. Deleting it would lose the private value for good, so
/// it is deleted only when a load begun after the one that found it so finds
/// it so again.
struct StrayParts: Equatable {
    /// By the part's rkey, the newest load begun by the time it was found.
    private var seen: [String: Int] = [:]

    /// The ones of `found` to delete now. `load` is the one that found them,
    /// `newest` the last one begun. A part no longer found is forgotten.
    mutating func stillGone(_ found: [RepoRecord], load: Int, newest: Int) -> [RepoRecord] {
        let before = seen
        seen = [:]
        return found.filter { part in
            guard let rkey = PartBackstop.rkey(of: part) else { return false }
            let first = before[rkey] ?? newest
            seen[rkey] = first
            return load > first
        }
    }
}
