// Why a record isn't here (docs/ios/port/05-utils-trackers.md §2.5.8, §5.5;
// `src/utils/trackerPage.js#missingState`, `#remoteReadFailure`). A failed load
// is never read as none: only a whole load may say a record is gone.
//
// Also a history line's types, ahead of `historyItems` (K2.5), because
// `EntryActions` takes one.

import Foundation
#if canImport(FoundationNetworking)
import FoundationNetworking
#endif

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

/// What fills an entry in, as a line of History says it: "" when you did.
public enum HistoryFlag: String, Sendable, CaseIterable {
    case none = "", automatic = "Automatic", imported = "Imported"
}

/// A stored route ready to draw.
public struct RouteDrawing: Sendable, Hashable {
    /// Google's encoded polyline.
    public var polyline: String
    /// "Route of the run on Saturday, 10.2 km".
    public var label: String
    /// It is kept in the private part (the JS's `private`).
    public var isPrivate: Bool

    public init(polyline: String, label: String, isPrivate: Bool) {
        self.polyline = polyline
        self.label = label
        self.isPrivate = isPrivate
    }
}

/// One line of a tracker's history (§2.5.6). `TrackerPage.historyItems`
/// makes them; `EntryActions` reads one's day.
public struct HistoryItem: Sendable, Hashable, Identifiable {
    /// The entry's rkey, else its day.
    public var id: String
    public var entry: EntryRef
    /// "YYYY-MM-DD".
    public var date: String
    /// "Today", "Thu 15".
    public var day: String
    /// The clock time the line shows; "" where the reading carries it.
    public var time: String
    /// The time that tells two entries of a day apart; "" for a number.
    public var at: String
    public var reading: String
    public var title: String
    public var text: String
    public var flag: HistoryFlag
    public var images: [EntryImage]
    public var route: RouteDrawing?

    public init(id: String, entry: EntryRef, date: String, day: String, time: String, at: String, reading: String,
                title: String, text: String, flag: HistoryFlag, images: [EntryImage], route: RouteDrawing? = nil) {
        self.id = id
        self.entry = entry
        self.date = date
        self.day = day
        self.time = time
        self.at = at
        self.reading = reading
        self.title = title
        self.text = text
        self.flag = flag
        self.images = images
        self.route = route
    }
}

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

    /// `sourceName(collection)`: what a connected tracker counts, "your Bluesky
    /// posts", or "another app" for a collection the app can't name. A
    /// check-in's setup says it too.
    public static func sourceName(_ collection: String?) -> String {
        Connections.knownSource(collection).map { "your \($0.name)" } ?? "another app"
    }

    /// `remoteReadFailure`: someone else's record whose public read threw. An
    /// answer of no is `.missing`: its PDS has no such record, the directory
    /// no such account, the handle resolves to nobody. No answer at all (the
    /// network, a server failing, a page that isn't JSON) is `.failed`.
    public static func remoteReadFailure(_ error: any Error) -> RemoteReadFailure {
        let (status, message): (Int?, String) = switch error {
        case let e as XRPCError: (e.status, e.message)
        case let e as HTTPStatusError: (e.status, e.message)
        default: (nil, String(describing: error))
        }
        if let answered = [status, statusNamed(in: message)].compactMap(\.self).first(where: { $0 != 0 }) {
            return isTransientStatus(answered) ? .failed : .missing
        }
        switch error {
        case is URLError, is CancellationError, is DecodingError, is OrderedJSON.ParseError: return .failed
        default: return .missing
        }
    }

    /// `/HTTP (\d{3})\b/`: the resolver's errors carry their status in words.
    private static func statusNamed(in message: String) -> Int? {
        var rest = Array(message.utf8)[...]
        let mark = Array("HTTP ".utf8)
        while let found = rest.firstRange(of: mark) {
            rest = rest[found.upperBound...]
            let digits = rest.prefix(3)
            guard digits.count == 3, digits.allSatisfy({ (0x30...0x39).contains($0) }) else { continue }
            if let next = rest.dropFirst(3).first, isWordByte(next) { continue }
            return digits.reduce(0) { $0 * 10 + Int($1 - 0x30) }
        }
        return nil
    }

    /// `\w`, as JS reads it.
    private static func isWordByte(_ b: UInt8) -> Bool {
        switch b {
        case 0x30...0x39, 0x41...0x5A, 0x5F, 0x61...0x7A: true
        default: false
        }
    }
}
