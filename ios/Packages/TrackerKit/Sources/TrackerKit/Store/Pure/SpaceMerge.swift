// The records of an account's spaces joined to those of its public repo
// (docs/ios/port/02-store.md §2.10; `src/state/trackerStore.js#mergeSpaceData`,
// `#withHeldSpaceRecords`), in two pure steps round the reads: `plan` says
// whether there is a space to read, `merge` takes what the reads gave.
//
// A read that failed is never an empty space (architecture rule 9): what the
// store holds of that collection stays, and the load is partial, until it has
// failed `StoreLimits.spaceFailLimit` loads in a row; the entries of a tracker
// that is there stay for as long as they can't be read. The private parts
// stand apart: a part read that fails holds the parts for as long as it does,
// never makes the load partial, and never counts toward taking a tracker's
// absence as true.

import Foundation

public enum SpaceMerge {
    /// What `SpaceStore` knows as a load merges.
    public struct Facts: Sendable, Hashable {
        public enum Support: Sendable, Hashable {
            /// The probe is still out, or got no answer.
            case unknown
            /// Spaces don't work here.
            case off
            case on
        }

        public var support: Support
        /// Every space the account has records in (`allSpaceUris()`), each
        /// once.
        public var spaces: [String]
        /// The listing of them failed: a space missing from it proves nothing.
        public var listingFailed: Bool

        public init(support: Support, spaces: [String] = [], listingFailed: Bool = false) {
            self.support = support
            self.spaces = spaces
            self.listingFailed = listingFailed
        }
    }

    /// Loads in a row whose reads of a space failed, by space: the store's, for
    /// the session.
    public struct Streaks: Sendable, Hashable {
        private var counts: [String: Int] = [:]

        public init() {}

        /// Counts one load's read of `space`. → how many have now failed.
        mutating func note(_ space: String, failed: Bool) -> Int {
            let n = failed ? (counts[space] ?? 0) + 1 : 0
            counts[space] = n == 0 ? nil : n
            return n
        }
    }

    public struct Merged: Sendable, Equatable {
        public var slices: RecordSlices
        /// A folder or tracker read failed: the load doesn't prove an absence.
        public var partial = false
        /// The personal space's row parts were read whole.
        public var partsRead = false
        /// Its area parts were, or there is no personal space to hold one.
        public var folderPartsRead = false
        /// By space, the tracker collections read whole in it.
        public var trackersRead: [String: Set<String>] = [:]
        /// The spaces whose entries were read whole: in any other, one that
        /// isn't here says nothing.
        public var entriesRead: Set<String> = []

        init(_ slices: RecordSlices) {
            self.slices = slices
        }
    }

    public enum Plan: Sendable, Equatable {
        /// Nothing to read: this is the load's.
        case done(Merged)
        /// Read each of these spaces whole, then `merge`.
        case read([String])
    }

    /// - Parameters:
    ///   - base: what the public repo's reads gave.
    ///   - held: what the store has now.
    public static func plan(base: RecordSlices, held: RecordSlices, facts: Facts) -> Plan {
        switch facts.support {
        case .unknown:
            // Dropping the space records now would empty every private tracker
            // from the screen until the probe answers.
            return .done(Merged(keepingSpaceRecords(base, held)))
        case .on where !facts.spaces.isEmpty:
            return .read(facts.spaces)
        case .on where !facts.listingFailed:
            var merged = Merged(base)
            merged.folderPartsRead = true
            return .done(merged)
        case .on, .off:
            var merged = Merged(base)
            merged.slices.folderParts += held.folderParts.filter { $0.spaceURI != nil }
            return .done(merged)
        }
    }

    /// `SPACE_TRACKER_COLLECTIONS`: a space's trackers are read whole once each
    /// of these is.
    static let trackerCollections = Set(Substrate.allCases.map(\.collection.nsid))

    /// `bundles`: every space `plan` asked for, in its order.
    public static func merge(base: RecordSlices, held: RecordSlices, facts: Facts, bundles: [SpaceBundle],
                             did: String, streaks: inout Streaks) -> Merged {
        let part = TrackerCollection.entryPart.nsid, folderPart = TrackerCollection.folderPart.nsid
        let folder = TrackerCollection.folder.nsid
        let trackers = trackerCollections
        var out = Merged(base)
        for bundle in bundles {
            let failed = Set(bundle.failed)
            let failedParts = failed.intersection([part, folderPart])
            let streak = streaks.note(bundle.space, failed: failed.count > failedParts.count)
            // Failing load after load: take the space as it read, but for its
            // parts.
            let accepted = streak >= StoreLimits.spaceFailLimit
            let holding = accepted ? failedParts : failed
            func kept(_ slice: [RepoRecord]) -> [RepoRecord] {
                slice.filter { holding.contains($0.collection) && $0.isIn(bundle.space) }
            }
            out.trackersRead[bundle.space] = trackers.subtracting(failed)
            if !failed.contains(TrackerCollection.entry.nsid) { out.entriesRead.insert(bundle.space) }
            if !accepted, failed.contains(folder) || !failed.isDisjoint(with: trackers) { out.partial = true }

            out.slices.trackers += bundle.trackers + kept(held.trackers)
            out.slices.folders += bundle.folders + kept(held.folders)
            out.slices.challenges += bundle.challenges + kept(held.challenges)
            out.slices.participations += bundle.participations + kept(held.participations)
            out.slices.entryParts += bundle.parts + kept(held.entryParts)
            out.slices.folderParts += bundle.folderParts + kept(held.folderParts)
            if FieldPrivacy.isPersonalSpaceURI(bundle.space, did: did) {
                if !failed.contains(part) { out.partsRead = true }
                if !failed.contains(folderPart) { out.folderPartsRead = true }
            }
            if failed.contains(TrackerCollection.entry.nsid) {
                // However many loads fail to read them, the entries of a
                // tracker that is there are never none: its next tap would
                // write over the day it holds.
                let isHeld = { (tracker: String) in !accepted || out.slices.trackers.contains { $0.uri == tracker } }
                for (tracker, entries) in held.entriesByTracker
                where SpaceURI.spaceOf(tracker).map({ JSText.utf8Equal($0, bundle.space) }) == true && isHeld(tracker) {
                    out.slices.entriesByTracker[tracker] = entries
                }
            }
            out.slices.entriesByTracker.merge(bundle.entriesByTracker) { _, read in read }
        }
        out.slices.trackers = out.slices.trackers.stableSorted(by: byNewest)
        if !facts.spaces.contains(where: { FieldPrivacy.isPersonalSpaceURI($0, did: did) }) {
            // Spaces work and none is the personal one: no area part can be,
            // unless it is only that the listing failed.
            if facts.listingFailed {
                out.slices.folderParts += held.folderParts.filter { $0.spaceURI != nil }
            } else {
                out.folderPartsRead = true
            }
        }
        return out
    }

    /// `withHeldSpaceRecords`: `base` and the space records the store holds.
    public static func keepingSpaceRecords(_ base: RecordSlices, _ held: RecordSlices) -> RecordSlices {
        func kept(_ slice: [RepoRecord]) -> [RepoRecord] { slice.filter { $0.spaceURI != nil } }
        var out = base
        out.trackers = (base.trackers + kept(held.trackers)).stableSorted(by: byNewest)
        for (tracker, entries) in held.entriesByTracker where SpaceURI.isSpace(tracker) {
            out.entriesByTracker[tracker] = entries
        }
        out.folders += kept(held.folders)
        out.challenges += kept(held.challenges)
        out.participations += kept(held.participations)
        out.entryParts += kept(held.entryParts)
        out.folderParts += kept(held.folderParts)
        return out
    }
}

private extension RepoRecord {
    func isIn(_ space: String) -> Bool {
        spaceURI.map { JSText.utf8Equal($0, space) } == true
    }
}
