// What one resync knows of the others, and of what changed while it was out
// (docs/ios/port/02-store.md §1.3, §2.10;
// `src/state/trackerStore.js#_resyncing`, `#_spacesMoved`, `#_spacesRead`):
// a launch hears which spaces there are at the same moment as it starts to
// read, and the app can come back to the front while a read is out. Neither
// is a reason to read the whole account twice.

struct Resyncs {
    /// The newest one out. One left hanging stops counting when the next
    /// begins.
    private(set) var out: (id: Int, began: Duration)?
    private var count = 0
    /// Which spaces there are changed while it was out.
    var spacesMoved = false
    /// The spaces the last load to land was read with (`spaceKey`); nil when
    /// none has landed, or when they weren't known yet.
    var spacesRead: String?
    /// The app came back to the front while it was out.
    var cameBack = false

    /// A new one, and its number.
    mutating func begin(at now: Duration) -> Int {
        count += 1
        out = (count, now)
        cameBack = false
        return count
    }

    /// Whether one is out that can still bring the account: past
    /// `StoreLimits.resyncStands`, the requests of a phone that slept are
    /// taken for lost.
    func stands(at now: Duration) -> Bool { out.map { now - $0.began < StoreLimits.resyncStands } ?? false }

    /// Whether `id` is still the newest one out.
    func isOut(_ id: Int) -> Bool { out?.id == id }

    /// `id` is over. False for one that had stopped counting.
    mutating func end(_ id: Int) -> Bool {
        guard isOut(id) else { return false }
        out = nil
        return true
    }
}
