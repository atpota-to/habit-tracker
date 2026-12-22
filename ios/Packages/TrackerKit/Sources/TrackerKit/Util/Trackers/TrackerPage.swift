// Why a record isn't here (docs/ios/port/05-utils-trackers.md §2.5.8, §5.5;
// `src/utils/trackerPage.js#missingState`). A failed load is never read as
// none: only a whole load may say a record is gone.

import Foundation

/// The store's own fields a screen reads an absence from (02): `loadedAt` is
/// set only by a load whose every read answered, `settledAt` by any load that
/// came back, partial and failed ones too. A snapshot sets neither.
public struct LoadFacts: Sendable, Hashable {
    /// nil reads as a load still out.
    public var status: LoadStatus?
    public var loadedAt: Date?
    public var settledAt: Date?

    public init(status: LoadStatus?, loadedAt: Date?, settledAt: Date?) {
        self.status = status
        self.loadedAt = loadedAt
        self.settledAt = settledAt
    }
}

/// Why one of your own records is not in the store.
public enum MissingState: String, Sendable, CaseIterable {
    /// The load is still out.
    case wait
    /// A whole load came back without it.
    case gone
    /// Nothing whole has loaded on this device, and it is offline.
    case offline
    /// The load failed, or came back in part.
    case failed
}

/// Why someone else's record didn't come: something answered no, or nothing
/// answered (so Try again can help).
public enum RemoteReadFailure: String, Sendable, CaseIterable { case missing, failed }

public enum TrackerPage {
    /// `missingState`: only `.gone` may say the record is not there.
    public static func missingState(_ facts: LoadFacts, online: Bool) -> MissingState {
        if facts.status == .error { return online ? .failed : .offline }
        guard facts.status == .ready else { return .wait }
        if facts.loadedAt != nil { return .gone }
        if !online { return .offline }
        // A load that came back failed or partial proves nothing by absence.
        return facts.settledAt != nil ? .failed : .wait
    }
}
