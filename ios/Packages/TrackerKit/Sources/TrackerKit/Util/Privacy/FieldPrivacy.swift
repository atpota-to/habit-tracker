// Private fields (docs/ios/port/08-utils-privacy-areas.md §1.1, §2.1, §3.2,
// vectors §5.1; `src/utils/fieldPrivacy.js`; D-26, P8.3): who sees each
// column of a form (a dataset tracker), and the two records a row with
// private values becomes. A wrong answer here publishes a private value, so
// this file ports the JS line by line.
//
//   EFFECTIVE   a column is never more visible than its tracker
//               (`fieldVisibility`, the one copy of the rule).
//   UNLISTED    the value stays in the public entry, but off the app's
//               broadcast surfaces (`broadcastFields`, `broadcastRows`).
//   PRIVATE     the value never enters a public record. The row is two
//               records: the public entry, and its part in the owner's
//               personal space with the same rkey (`splitRow`, `partFor`).
//               The part names the entry, never the reverse (the leak rule).
//
// JOINED ROWS. The owner's store joins each part to its entry
// (`joinEntryParts`), so the owner's screens read whole rows. A joined
// `RepoRecord` holds the merged `fields` in `value` and the part in `part`,
// with the entry's own `fields` as stored (`JoinedPart.entryFields`).
// `publicValue(of:)` and `unjoinRow` give the stored records back: every
// write that re-puts a row, and every broadcast surface, starts from those.
//
// ROUTES (P8.6). A route is placed by its tracker's setting, public (in the
// entry, trimmed) or private (in the part, never in the entry), by
// `splitRow`'s `route:` and `partFor`. An edit never moves one, and joining
// copies nothing of the part's into `value`.
//
// RAW READS. A `#fieldValue` is a `JSONValue` exactly as stored or typed, a
// column a lens over its raw object: keys compare by code unit (or as a JS
// `Map` compares any other value), `!== undefined` is a key's presence, and
// a list that isn't one is empty. Pure: no store, no clock but `now`.

import Foundation

/// A column, by its key in the form or as given (an editor's row, which may
/// not be in the form yet).
public enum ColumnRef: Sendable, Hashable, ExpressibleByStringLiteral {
    case key(String)
    case column(FieldDef)

    public init(stringLiteral value: String) { self = .key(value) }
}

/// A form's total, by its key or as given.
public enum RollupRef: Sendable, Hashable, ExpressibleByStringLiteral {
    case key(String)
    case rollup(RollupDef)

    public init(stringLiteral value: String) { self = .key(value) }
}

/// One choice of a column's Who can see it.
public struct VisibilityChoice: Sendable, Hashable, Identifiable {
    public let id: FieldVisibility
    public let word: String
    /// A private column where spaces don't work: its choice is shown, never
    /// offered.
    public let unavailable: Bool

    public init(id: FieldVisibility, word: String, unavailable: Bool = false) {
        self.id = id
        self.word = word
        self.unavailable = unavailable
    }
}

/// Why a row's route is written nowhere.
public enum RouteDropped: String, Sendable, Hashable, CaseIterable {
    /// Not a route's shape, a full track's extra keys included.
    case invalid
    /// The tracker is in a space, or a draft headed for one.
    case space
    /// Routes are public and this one isn't trimmed.
    case untrimmed
    /// Routes are private and the part can't be written.
    case unavailable
    /// Routes are off, or this isn't a workout.
    case off
}

/// A new row split in two, and where its route went.
public struct RowSplit: Sendable, Hashable {
    /// The public and off-your-profile values.
    public var entryFields: [JSONValue]
    /// The private ones.
    public var partFields: [JSONValue]
    /// At most one of the three is set, and none when no route was given.
    public var entryRoute: RouteValue?
    public var partRoute: RouteValue?
    public var routeDropped: RouteDropped?

    public init(entryFields: [JSONValue], partFields: [JSONValue], entryRoute: RouteValue? = nil,
                partRoute: RouteValue? = nil, routeDropped: RouteDropped? = nil) {
        self.entryFields = entryFields
        self.partFields = partFields
        self.entryRoute = entryRoute
        self.partRoute = partRoute
        self.routeDropped = routeDropped
    }
}

/// What an edit does with a row's part.
public enum PartAction: String, Sendable, Hashable {
    /// Write `partFields` as the part.
    case put
    /// The row had a part and keeps no private value.
    case delete
    /// Leave the part as it is.
    case keep
    /// No part either way (the JS's `'none'`).
    case noPart = "none"
}

/// An edit's split.
public struct Resplit: Sendable, Hashable {
    /// nil only when the edit gives no fields and the entry had none.
    public var entryFields: [JSONValue]?
    public var partFields: [JSONValue]
    public var part: PartAction

    public init(entryFields: [JSONValue]?, partFields: [JSONValue], part: PartAction) {
        self.entryFields = entryFields
        self.partFields = partFields
        self.part = part
    }
}

/// The route `partFor` writes.
public enum PartRouteChoice: Sendable, Hashable {
    /// The one the replaced part holds, if any (an edit never moves a route).
    case keepPrior
    /// None.
    case drop
    /// This one; a value that isn't a route's shape is none.
    case put(JSONValue)
}

/// A row's two stored records.
public struct UnjoinedRow: Sendable, Hashable {
    public var entry: JSONObject?
    public var part: JSONObject?

    public init(entry: JSONObject?, part: JSONObject?) {
        self.entry = entry
        self.part = part
    }
}

/// A column a figure reads, and who sees it in effect.
public struct ReadingInput: Sendable, Hashable {
    public var key: String
    public var label: String
    public var visibility: FieldVisibility

    public init(key: String, label: String, visibility: FieldVisibility) {
        self.key = key
        self.label = label
        self.visibility = visibility
    }
}

/// How private a total, a metric or a goal is: its most private input's
/// visibility, or its tracker's when it reads no column.
public struct Reading: Sendable, Hashable {
    public var visibility: FieldVisibility
    public var inputs: [ReadingInput]

    public init(visibility: FieldVisibility, inputs: [ReadingInput]) {
        self.visibility = visibility
        self.inputs = inputs
    }
}

/// Why a tracker can't count for a challenge: its goal reads a private
/// column.
public struct ChallengeCountProblem: Sendable, Hashable {
    /// The one code there is.
    public var code: String { "private" }
    /// The goal's key: the column's, or the total's.
    public let key: String
    public let label: String

    public init(key: String, label: String) {
        self.key = key
        self.label = label
    }
}

public enum FieldPrivacy {
    // MARK: The words (2.1.1, verbatim)

    /// `FIELD_VISIBILITIES`, least private first.
    public static let visibilities: [FieldVisibility] = [.public, .unlisted, .private]

    /// `FIELD_VISIBILITY_WORDS`: the control's words, the tracker's own three.
    public static let visibilityWords: [FieldVisibility: String] = [
        .public: "Public", .unlisted: "Off your profile", .private: "A private space",
    ]

    /// `FIELD_VISIBILITY_READING`: the same inside a sentence.
    public static let visibilityReading: [FieldVisibility: String] = [
        .public: "public", .unlisted: "off your profile", .private: "private",
    ]

    /// `FIELD_PRIVACY_NOTES`: the line beside a column that isn't public. A
    /// private one's is shown with `SpaceCopy.notEncrypted`.
    public static let privacyNotes: [FieldVisibility: String] = [
        .private: "Its name and goal stay in the public record.",
        .unlisted: "Its values are still in the public record.",
    ]

    /// `PRIVATE_LOCK_WORDS`: why a private column's input is locked.
    public static let lockWords: [PartsHold: String] = [
        .unavailable: "Kept in your private space, which isn\u{2019}t available here.",
        .loading: "Kept in your private space, which hasn\u{2019}t loaded yet.",
    ]

    /// `ROUTE_HOLD_WORDS`: why a private route isn't saved, or can't be
    /// drawn yet.
    public static let routeHoldWords: [PartsHold: String] = [
        .unavailable: "Routes are kept in your private space, which isn\u{2019}t available here, so no route is saved.",
        .loading: "Routes are kept in your private space, which hasn\u{2019}t loaded yet.",
    ]

    /// `PART_COLLECTION`: only ever in the owner's personal space.
    public static let partCollection = TrackerCollection.entryPart.nsid

    // MARK: A tracker and a column (2.1.2)

    /// A tracker kept in a space, or a draft headed for one.
    public static func inSpace(_ t: TrackerRef?) -> Bool {
        guard let t else { return false }
        return t.space?.isEmpty == false || SpaceURI.isSpace(t.uri)
    }

    /// `trackerVisibility(tracker)`: a tracker's visibility in the column's
    /// terms: private in a space (a draft's `visibility: 'space'` too),
    /// public only when it says so, else off your profile.
    public static func trackerVisibility(_ t: TrackerRef?) -> FieldVisibility {
        if inSpace(t) { return .private }
        let v = t?.value["visibility"]
        if Units.isString(v, "space") { return .private }
        return Units.isString(v, "public") ? .public : .unlisted
    }

    /// `ownFieldVisibility(field)`: a column's own, as stored; absent or
    /// unknown is public.
    public static func ownFieldVisibility(_ field: FieldDef?) -> FieldVisibility {
        guard let field else { return .public }
        return field.ownVisibility
    }

    /// `fieldVisibility(tracker, field)`: a column's effective visibility,
    /// never more visible than its tracker. A key with no column reads as
    /// the tracker.
    public static func fieldVisibility(_ t: TrackerRef?, _ field: ColumnRef?) -> FieldVisibility {
        visibility(t, column(t, field))
    }

    private static func visibility(_ t: TrackerRef?, _ column: FieldDef?) -> FieldVisibility {
        if inSpace(t) { return .private }
        return mostPrivate(trackerVisibility(t), ownFieldVisibility(column))
    }

    private static func rank(_ v: FieldVisibility) -> Int {
        switch v {
        case .public: 0
        case .unlisted: 1
        case .private: 2
        }
    }

    private static func mostPrivate(_ a: FieldVisibility, _ b: FieldVisibility) -> FieldVisibility {
        rank(b) > rank(a) ? b : a
    }

    /// `hasFieldVisibility(tracker)`: does any column say who sees it
    /// (outside a space)?
    public static func hasFieldVisibility(_ t: TrackerRef?) -> Bool {
        !inSpace(t) && columns(t).contains { ownFieldVisibility($0) != .public }
    }

    /// `privateFieldKeys(tracker)`: the columns whose values go in the
    /// private part, in the form's order; none in a space, where nothing
    /// splits.
    public static func privateFieldKeys(_ t: TrackerRef?) -> [String] {
        guard !inSpace(t) else { return [] }
        return columns(t).filter { ownFieldVisibility($0) == .private }.compactMap { text($0.raw["key"]) }
    }

    /// `hasPrivateColumns(tracker)`.
    public static func hasPrivateColumns(_ t: TrackerRef?) -> Bool {
        !privateFieldKeys(t).isEmpty
    }

    /// `routeVisibility(tracker)`: where a workout's routes go in effect;
    /// nil when they are off, it isn't a workout, or it is in a space or
    /// headed for one. Every route decision reads this.
    public static func routeVisibility(_ t: TrackerRef?) -> RouteVisibility? {
        trackerVisibility(t) == .private ? nil : Workout.routesOf(t)
    }

    /// `hasPrivateRoutes(tracker)`.
    public static func hasPrivateRoutes(_ t: TrackerRef?) -> Bool {
        routeVisibility(t) == .private
    }

    /// `writesParts(tracker)`: may a row of this tracker have a part? A
    /// blind part delete and a cascade key on it.
    public static func writesParts(_ t: TrackerRef?) -> Bool {
        hasPrivateColumns(t) || hasPrivateRoutes(t)
    }

    // MARK: The column control (2.1.3)

    /// `visibilityChoicesFor(tracker, { spacesWork, field })`: what a
    /// column's Who can see it offers, in order. Public only on a public
    /// tracker; A private space where spaces work. A column already private
    /// where they don't keeps its choice, marked `unavailable`, so it never
    /// silently reads public. Empty when the control isn't offered.
    public static func visibilityChoices(_ t: TrackerRef?, spacesWork: Bool = false,
                                         field: ColumnRef? = nil) -> [VisibilityChoice] {
        let own = trackerVisibility(t)
        guard own != .private else { return [] }
        func choice(_ id: FieldVisibility, unavailable: Bool = false) -> VisibilityChoice {
            VisibilityChoice(id: id, word: visibilityWords[id] ?? "", unavailable: unavailable)
        }
        var out: [VisibilityChoice] = []
        if own == .public { out.append(choice(.public)) }
        out.append(choice(.unlisted))
        if spacesWork {
            out.append(choice(.private))
        } else if field != nil, ownFieldVisibility(column(t, field)) == .private {
            out.append(choice(.private, unavailable: true))
        }
        return out.count >= 2 ? out : []
    }

    // MARK: Who reads a column (2.1.4)

    /// `fieldShownToOthers(tracker, field)`: does someone else opening the
    /// tracker read this column? A tracker in a space has no privacy per
    /// column: its members read every one.
    public static func fieldShownToOthers(_ t: TrackerRef?, _ field: ColumnRef?) -> Bool {
        inSpace(t) || ownFieldVisibility(column(t, field)) != .private
    }

    /// `fieldOnBroadcast(tracker, field)`: may a broadcast surface print this
    /// column? Its own visibility decides, not the effective one: whether
    /// the entry reaches the surface at all is that surface's own filter.
    public static func fieldOnBroadcast(_ t: TrackerRef?, _ field: ColumnRef?) -> Bool {
        !inSpace(t) && ownFieldVisibility(column(t, field)) == .public
    }

    // MARK: Splitting a row (2.1.5, 2.1.6)

    /// `splitRow(tracker, fields, { partKeys, route, partWritable })`: a
    /// row's values by each column's current visibility, order kept on each
    /// side. `partKeys` (what the row's part holds now) keeps a deleted
    /// column's value in the part, so it never moves public.
    ///
    /// `route` is a new row's (nil or `null`: none given), placed by the
    /// tracker's routes in effect: in the entry when they are public and it
    /// is trimmed, in the part when they are private and the part can be
    /// written, else nowhere, with the reason. It is copied to exactly
    /// `{ polyline, trimmed? }`.
    public static func splitRow(_ t: TrackerRef?, _ fields: [JSONValue]?, partKeys: [String]? = nil,
                                route: JSONValue? = nil, partWritable: Bool = true) -> RowSplit {
        var split = splitFields(t, fields, partKeys)
        guard !Units.isNullish(route) else { return split }
        guard WorkoutRoute.isRouteShape(route), case .object(let raw)? = route else {
            split.routeDropped = .invalid
            return split
        }
        if trackerVisibility(t) == .private {
            split.routeDropped = .space
            return split
        }
        switch routeVisibility(t) {
        case .public?:
            if WorkoutRoute.isPublicRoute(RouteValue(raw: raw)) {
                split.entryRoute = routeCopy(raw)
            } else {
                split.routeDropped = .untrimmed
            }
        case .private?:
            if partWritable {
                split.partRoute = routeCopy(raw)
            } else {
                split.routeDropped = .unavailable
            }
        case nil:
            split.routeDropped = .off
        }
        return split
    }

    /// A route as a record holds it: its polyline, and `trimmed` when it has
    /// one.
    private static func routeCopy(_ raw: JSONObject) -> RouteValue {
        var out: JSONObject = [:]
        out["polyline"] = raw["polyline"]
        out["trimmed"] = raw["trimmed"]
        return RouteValue(raw: out)
    }

    private static func splitFields(_ t: TrackerRef?, _ fields: [JSONValue]?, _ partKeys: [String]?) -> RowSplit {
        let list = fields ?? []
        let priv = Set(privateFieldKeys(t).map(CodeUnits.init))
        let held = inSpace(t) ? [] : Set((partKeys ?? []).map(CodeUnits.init))
        if priv.isEmpty, held.isEmpty { return RowSplit(entryFields: list, partFields: []) }
        let known = Set(columns(t).compactMap { $0.key.map(CodeUnits.init) })
        var entryFields: [JSONValue] = []
        var partFields: [JSONValue] = []
        for fv in list {
            if let key = fieldKey(fv).map(CodeUnits.init),
               priv.contains(key) || (!known.contains(key) && held.contains(key)) {
                partFields.append(fv)
            } else {
                entryFields.append(fv)
            }
        }
        return RowSplit(entryFields: entryFields, partFields: partFields)
    }

    /// `partKeysOf(row)`: the keys a joined row's part holds.
    public static func partKeys(of row: EntryRef?) -> [String] {
        (row?.part?.value["fields"]?.arrayValue ?? []).compactMap(fieldKey)
    }

    /// `resplitRow(tracker, fields, row, { writable })`: an edit's split,
    /// from the row as the store holds it and the edited `fields` (nil when
    /// only the note changes).
    ///
    /// `writable` says the part can be written: the personal space is known
    /// on this device and the parts were read whole this session. Without it
    /// nothing private moves: every private column's value, and every key
    /// the part holds, stays where it was, and only the other columns take
    /// the edit. A part holding a route is never deleted by an edit.
    public static func resplitRow(_ t: TrackerRef?, _ fields: [JSONValue]?, row: EntryRef?,
                                  writable: Bool = false) -> Resplit {
        let prior = unjoinRow(row)
        let priorEntry = prior.entry?["fields"]?.arrayValue
        let priorPart = prior.part?["fields"]?.arrayValue
        let holdsRoute = prior.part?["route"] != nil
        let keep: PartAction = priorPart == nil ? .noPart : .keep
        guard let fields else { return Resplit(entryFields: priorEntry, partFields: priorPart ?? [], part: keep) }
        let held = partKeys(of: row)
        if writable {
            let split = splitRow(t, fields, partKeys: held)
            let part: PartAction
            if !split.partFields.isEmpty {
                part = .put
            } else if let priorPart {
                // With no private value left, a part holding a route is put
                // with no fields, or kept when that is what it holds.
                part = !holdsRoute ? .delete : (priorPart.isEmpty ? .keep : .put)
            } else {
                part = .noPart
            }
            return Resplit(entryFields: split.entryFields, partFields: split.partFields, part: part)
        }
        let frozen = Set((privateFieldKeys(t) + held).map(CodeUnits.init))
        guard !frozen.isEmpty else { return Resplit(entryFields: fields, partFields: priorPart ?? [], part: keep) }
        func isFrozen(_ fv: JSONValue) -> Bool { fieldKey(fv).map { frozen.contains(CodeUnits($0)) } ?? false }
        let entryFields = SchemaOrder(columns(t)).sorted(fields.filter { !isFrozen($0) } + (priorEntry ?? []).filter(isFrozen))
        return Resplit(entryFields: entryFields, partFields: priorPart ?? [], part: keep)
    }

    // MARK: The part record (2.1.7)

    /// `isPersonalSpaceUri(uri, did)`: is `uri` (a space, or a record in
    /// one) the personal space of `did`, or of any account without one?
    public static func isPersonalSpaceURI(_ uri: String?, did: String? = nil) -> Bool {
        guard let p = SpaceURI.parse(uri), JSText.utf8Equal(p.type, SpaceType.personal.nsid),
              JSText.utf8Equal(p.skey, personalSkey) else { return false }
        guard let did, !did.isEmpty else { return true }
        return JSText.utf8Equal(p.authority, did)
    }

    /// `partRecordUri(personal, did, rkey)`: a part's own URI in the personal
    /// space; nil unless `personal` is `did`'s.
    public static func partRecordURI(personal: String?, did: String?, rkey: String?) -> String? {
        guard isPersonalSpaceURI(personal, did: did), let rkey, hasText(rkey) else { return nil }
        return SpaceURI.buildRecord(spaceUri: SpaceURI.spaceOf(personal) ?? personal, authorDid: did,
                                    collection: partCollection, rkey: rkey)
    }

    /// `partFor(entry, partFields, { did, trackerUri, now, prior, route })`:
    /// the part record for a row, or nil when there is nothing private to
    /// keep, or when it can't name its public entry and tracker (a part only
    /// ever names public records). `prior` is the part being replaced: its
    /// `createdAt` stays and `updatedAt` is stamped. A part holding only a
    /// route has `fields: []`.
    public static func partFor(entry: EntryRef?, partFields: [JSONValue]?, did: String? = nil,
                               trackerURI: String? = nil, now: Date, prior: JSONObject? = nil,
                               route: PartRouteChoice = .keepPrior) -> JSONObject? {
        let fields = (partFields ?? []).filter { fieldKey($0).map(hasText) ?? false }
        let given: JSONValue? = switch route {
        case .keepPrior: prior?["route"]
        case .drop: nil
        case .put(let value): value
        }
        let kept = WorkoutRoute.isRouteShape(given) ? given?.objectValue : nil
        if fields.isEmpty, kept == nil { return nil }
        let rkey = nonEmpty(entry?.rkey) ?? nonEmpty(SpaceURI.rkeyOf(entry?.uri))
        let entryUri: String?
        if let uri = entry?.uri, hasText(uri) {
            entryUri = uri
        } else if let did = nonEmpty(did), let rkey {
            entryUri = buildAtUri(did: did, collection: TrackerCollection.entry.nsid, rkey: rkey)
        } else {
            entryUri = nil
        }
        guard let entryUri, hasText(entryUri), !SpaceURI.isSpace(entryUri),
              let tracker = nonEmpty(trackerURI) ?? entry?.value["tracker"]?.stringValue, hasText(tracker),
              !SpaceURI.isSpace(tracker) else { return nil }
        let at = JSONValue.string(ISOTime.string(now))
        var record: JSONObject = ["$type": .string(partCollection), "entry": .string(entryUri),
                                  "tracker": .string(tracker), "fields": .array(fields)]
        if let kept { record["route"] = .object(routeCopy(kept).raw) }
        let made = prior?["createdAt"]
        record["createdAt"] = jsTruthy(made) ? made : at
        if prior != nil { record["updatedAt"] = at }
        return record
    }

    /// `isPartRow(part, { did })`: is this a well-formed part of `did`'s: in
    /// a personal space, naming a public entry with its own rkey and a
    /// public tracker, with a `fields` list? Anything else is ignored.
    public static func isPartRow(_ part: RepoRecord?, did: String? = nil) -> Bool {
        guard let part, part.value["fields"]?.arrayValue != nil,
              let tracker = text(part.value["tracker"]), let entry = text(part.value["entry"]),
              !SpaceURI.isSpace(tracker), !SpaceURI.isSpace(entry),
              let rkey = nonEmpty(part.rkey) ?? SpaceURI.rkeyOf(part.uri), hasText(rkey),
              let named = SpaceURI.rkeyOf(entry), JSText.utf8Equal(named, rkey) else { return false }
        if let did = nonEmpty(did),
           !JSText.utf8Equal(entry, buildAtUri(did: did, collection: TrackerCollection.entry.nsid, rkey: rkey)) {
            return false
        }
        let own = SpaceURI.parse(part.uri)
        if let collection = own?.collection, !JSText.utf8Equal(collection, partCollection) { return false }
        return isPersonalSpaceURI(nonEmpty(part.space) ?? own?.spaceUri, did: did)
    }

    // MARK: Joining (2.1.8)

    /// `publicValueOf(row)`: the exact public record a row was stored as.
    /// Every write that re-puts a row starts here.
    public static func publicValue(of row: EntryRef?) -> JSONObject? {
        guard let row else { return nil }
        guard let part = row.part else { return row.value }
        var value = row.value
        value["fields"] = part.entryFields.map(JSONValue.array)
        return value
    }

    /// `publicRow(row)`: a row as its public entry alone.
    public static func publicRow(_ row: EntryRef?) -> EntryRef? {
        row.map(asPublic)
    }

    private static func asPublic(_ row: EntryRef) -> EntryRef {
        guard let part = row.part else { return row }
        var out = row
        out.part = nil
        out.value["fields"] = part.entryFields.map(JSONValue.array)
        return out
    }

    /// `unjoinRow(row)`: a row's two records.
    public static func unjoinRow(_ row: EntryRef?) -> UnjoinedRow {
        UnjoinedRow(entry: publicValue(of: row), part: row?.part?.value)
    }

    /// `joinPart(entry, part, tracker)`: an entry joined with its part: the
    /// two `fields` merged by key (the part's value wins), in the form's
    /// column order when `tracker` is given. A malformed part gives the
    /// entry's public row. Nothing of the part's route goes into `value`;
    /// the owner reads it through `routeOf`.
    public static func joinPart(_ entry: EntryRef?, _ part: RepoRecord?, tracker: TrackerRef? = nil) -> EntryRef? {
        entry.map { join($0, part, order: tracker.map { SchemaOrder(columns($0)) }) }
    }

    private static func join(_ entry: EntryRef, _ part: RepoRecord?, order: SchemaOrder?) -> EntryRef {
        var row = asPublic(entry)
        guard let part, let partFields = part.value["fields"]?.arrayValue else { return row }
        let own = row.value["fields"]?.arrayValue
        let values = partFields.filter { fieldKey($0) != nil }
        row.part = JoinedPart(uri: part.uri, rkey: part.rkey, cid: part.cid, space: part.space, value: part.value,
                              entryFields: own)
        // A part holding only a route: nothing to merge.
        guard !values.isEmpty else { return row }
        let held = Set(values.compactMap { fieldKey($0).map(CodeUnits.init) })
        let merged = (own ?? []).filter { fv in fieldKey(fv).map { !held.contains(CodeUnits($0)) } ?? true } + values
        row.value["fields"] = .array(order?.sorted(merged) ?? merged)
        return row
    }

    /// `joinEntryParts(entriesByTracker, parts, { did, trackers })`: the
    /// owner's entries joined with their parts, and a row carrying a part
    /// `parts` no longer holds back to its public row. `parts` is the whole
    /// list the owner holds (after a held or failed read the last good one,
    /// never `[]`). Malformed parts and orphans are ignored; a tracker in a
    /// space never joins. `trackers` orders the merged fields.
    public static func joinEntryParts(_ entriesByTracker: [String: [EntryRef]], parts: [RepoRecord],
                                      did: String? = nil, trackers: [TrackerRef] = []) -> [String: [EntryRef]] {
        var byTracker: [CodeUnits: [CodeUnits: RepoRecord]] = [:]
        for part in parts where isPartRow(part, did: did) {
            guard let tracker = part.value["tracker"]?.stringValue,
                  let rkey = nonEmpty(part.rkey) ?? SpaceURI.rkeyOf(part.uri) else { continue }
            byTracker[CodeUnits(tracker), default: [:]][CodeUnits(rkey)] = part
        }
        var trackerOf: [CodeUnits: TrackerRef] = [:]
        for t in trackers where !t.uri.isEmpty { trackerOf[CodeUnits(t.uri)] = t }
        var out = entriesByTracker
        for (uri, rows) in entriesByTracker {
            let tracker = trackerOf[CodeUnits(uri)]
            let mine = SpaceURI.isSpace(uri) || inSpace(tracker) ? nil : byTracker[CodeUnits(uri)]
            guard mine != nil || rows.contains(where: { $0.part != nil }) else { continue }
            let order = tracker.map { SchemaOrder(columns($0)) }
            out[uri] = rows.map { row in
                if let part = mine?[CodeUnits(row.rkey)] { return join(row, part, order: order) }
                return asPublic(row)
            }
        }
        return out
    }

    // MARK: What each audience reads (2.1.9)

    /// `broadcastFields(tracker, fields)`: a row's values for a broadcast
    /// surface (the feeds, public profiles, posts, OG cards): only columns
    /// whose own visibility is public, and nothing of a tracker in a space.
    /// A key the form doesn't name stays.
    public static func broadcastFields(_ t: TrackerRef?, _ fields: [JSONValue]?) -> [JSONValue] {
        if inSpace(t) { return [] }
        return Audience.broadcast(t).fields(fields ?? [])
    }

    /// `broadcastValue(tracker, row)`: a row's record for a broadcast
    /// surface: its stored public value with `broadcastFields` applied, and
    /// its route only while the tracker's routes are public in effect and it
    /// is trimmed.
    public static func broadcastValue(_ t: TrackerRef?, _ row: EntryRef?) -> JSONObject? {
        row.map { Audience.broadcast(t).row($0).value }
    }

    /// `broadcastRows(tracker, rows)`: `broadcastValue` over a list, without
    /// the rows' parts.
    public static func broadcastRows(_ t: TrackerRef?, _ rows: [EntryRef]) -> [EntryRef] {
        let audience = Audience.broadcast(t)
        return rows.map(audience.row)
    }

    /// `viewerFields(tracker, fields, { owner })`: a row's values as a viewer
    /// reads them on the tracker's page: the owner everything, anyone else
    /// no private column (one made private after a row was written may still
    /// have its old value in the public entry).
    public static func viewerFields(_ t: TrackerRef?, _ fields: [JSONValue]?, owner: Bool = false) -> [JSONValue] {
        let list = fields ?? []
        return owner || inSpace(t) ? list : Audience.viewer(t).fields(list)
    }

    /// `viewerRows(tracker, rows, { owner })`: the same over rows: someone
    /// else's read their stored public values, without a route that isn't
    /// public.
    public static func viewerRows(_ t: TrackerRef?, _ rows: [EntryRef], owner: Bool = false) -> [EntryRef] {
        if owner { return rows }
        let audience = Audience.viewer(t)
        return rows.map(audience.row)
    }

    /// Who a tracker's rows are being cut down for: read off the tracker
    /// once, then applied row by row.
    private struct Audience {
        /// The keys of the columns this audience never reads, as a JS `Set`
        /// holds them.
        let hidden: Set<ColumnKey>
        /// Every value is dropped (a broadcast of a tracker in a space).
        let dropsAll: Bool
        let routesPublic: Bool

        static func broadcast(_ t: TrackerRef?) -> Audience {
            let spaced = inSpace(t)
            return Audience(hidden: spaced ? [] : keys(t) { $0 != .public }, dropsAll: spaced,
                            routesPublic: routeVisibility(t) == .public)
        }

        static func viewer(_ t: TrackerRef?) -> Audience {
            Audience(hidden: Set(privateFieldKeys(t).map { ColumnKey.value(.string(Array($0.utf8))) }), dropsAll: false,
                     routesPublic: routeVisibility(t) == .public)
        }

        private static func keys(_ t: TrackerRef?, _ isHidden: (FieldVisibility) -> Bool) -> Set<ColumnKey> {
            Set(columns(t).filter { isHidden(ownFieldVisibility($0)) }.compactMap { ColumnKey($0.raw["key"]) })
        }

        func fields(_ list: [JSONValue]) -> [JSONValue] {
            if dropsAll { return [] }
            if hidden.isEmpty { return list }
            return list.filter { fv in ColumnKey(of: fv).map { !hidden.contains($0) } ?? true }
        }

        /// The row without its part, its stored public value cut down.
        func row(_ row: EntryRef) -> EntryRef {
            var out = asPublic(row)
            if dropsAll || !hidden.isEmpty, let list = out.value["fields"]?.arrayValue {
                out.value["fields"] = .array(fields(list))
            }
            if let route = out.value["route"], !shows(route) { out.value["route"] = nil }
            return out
        }

        /// May a public entry's route be drawn for anyone but the owner?
        func shows(_ route: JSONValue?) -> Bool {
            routesPublic && WorkoutRoute.isPublicRoute(route.flatMap(RouteValue.init(json:)))
        }
    }

    // MARK: Routes: who reads one (2.1.10)

    /// `routeOf(row)`: the owner's route for a row: the part's (private,
    /// whole) first, else the public entry's. Never for a broadcast surface
    /// or another viewer.
    public static func routeOf(_ row: EntryRef?) -> RouteValue? {
        routeValue(row?.part?.value["route"]) ?? routeValue(row?.value["route"])
    }

    private static func routeValue(_ raw: JSONValue?) -> RouteValue? {
        WorkoutRoute.isRouteShape(raw) ? raw.flatMap(RouteValue.init(json:)) : nil
    }

    /// `routeIsPrivate(row)`: is the owner's route for this row kept in its
    /// part?
    public static func routeIsPrivate(_ row: EntryRef?) -> Bool {
        WorkoutRoute.isRouteShape(row?.part?.value["route"])
    }

    /// `broadcastRoute(tracker, row)`: a row's route for a broadcast surface:
    /// its public entry's, only while the tracker's routes are public in
    /// effect and it is trimmed.
    public static func broadcastRoute(_ t: TrackerRef?, _ row: EntryRef?) -> RouteValue? {
        // Joining never touches the entry's own `route`.
        let route = row?.value["route"]
        return isOnBroadcast(t, route) ? route.flatMap(RouteValue.init(json:)) : nil
    }

    private static func isOnBroadcast(_ t: TrackerRef?, _ route: JSONValue?) -> Bool {
        routeVisibility(t) == .public && WorkoutRoute.isPublicRoute(route.flatMap(RouteValue.init(json:)))
    }

    /// `viewerRoute(tracker, row, { owner })`.
    public static func viewerRoute(_ t: TrackerRef?, _ row: EntryRef?, owner: Bool = false) -> RouteValue? {
        owner ? routeOf(row) : broadcastRoute(t, row)
    }

    /// `refusesEntryRoute(tracker, record, { prior })`: the store's backstop
    /// at enqueue: does this public entry carry a route it may not? Not when
    /// it is the one its stored entry already carried (`prior`), and not a
    /// trimmed route of a tracker whose routes are public in effect. The
    /// JS compares the two routes' JSON text; here they compare by value
    /// (C-172).
    public static func refusesEntryRoute(_ t: TrackerRef?, record: JSONObject?, prior: JSONValue? = nil) -> Bool {
        guard let route = record?["route"] else { return false }
        if !Units.isNullish(prior), prior == route { return false }
        return !isOnBroadcast(t, route)
    }

    // MARK: Totals, metrics and goals (2.1.11)

    /// `rollupInputs(tracker, rollup)`: the columns a total reads, in its
    /// expression's order; none when it is gone or doesn't parse.
    public static func rollupInputs(_ t: TrackerRef?, _ rollup: RollupRef?) -> [FieldDef] {
        rollupColumns(t, total(t, rollup))
    }

    private static func rollupColumns(_ t: TrackerRef?, _ rollup: RollupDef?) -> [FieldDef] {
        let columns = columns(t)
        let ast = TrackerMetrics.ast(of: rollup, fields: columns)
        return Rollup.vars(ast).compactMap { find(columns, $0) }
    }

    /// `metricInputs(tracker, metric)`: the columns a metric reads (its
    /// column, a total's, a ratio's two) in column order; none for a count
    /// or the value.
    public static func metricInputs(_ t: TrackerRef?, _ metric: MetricDef?) -> [FieldDef] {
        guard let m = metric?.raw else { return [] }
        return inputs(t, basis: m["basis"], key: m["field"], over: m["over"])
    }

    /// `goalInputs(tracker)`: the tracker's own goal's.
    public static func goalInputs(_ t: TrackerRef?) -> [FieldDef] {
        goalInputs(t, goal: ownGoal(t))
    }

    /// `goalInputs(tracker, goal)`: the columns a goal bound to a column or a
    /// total reads; nil is no goal.
    public static func goalInputs(_ t: TrackerRef?, goal: Goal?) -> [FieldDef] {
        guard let g = goal?.raw else { return [] }
        return inputs(t, basis: g["basis"], key: g["key"], over: nil)
    }

    private static func ownGoal(_ t: TrackerRef?) -> Goal? {
        t?.value["goal"].flatMap(Goal.init(json:))
    }

    /// `inputsFor(tracker, basis, key, over)`: once each, in column order.
    private static func inputs(_ t: TrackerRef?, basis: JSONValue?, key: JSONValue?, over: JSONValue?) -> [FieldDef] {
        guard case .string(let basis)? = basis else { return [] }
        let found: [FieldDef?]
        switch basis {
        case "field": found = [column(t, raw: key)]
        case "rollup": found = rollupColumns(t, total(t, raw: key))
        case "ratio": found = [column(t, raw: key), column(t, raw: over)]
        default: return []
        }
        var seen = Set<ColumnKey>()
        let once = found.compactMap { $0 }.filter { f in ColumnKey(f.raw["key"]).map { seen.insert($0).inserted } ?? true }
        let order = SchemaOrder(columns(t))
        return once.stableSorted { order.place($0.raw["key"]) < order.place($1.raw["key"]) }
    }

    private static func reading(_ t: TrackerRef?, _ inputs: [FieldDef]) -> Reading {
        let read = inputs.map { ReadingInput(key: jsString($0.raw["key"]), label: label($0), visibility: visibility(t, $0)) }
        return Reading(visibility: read.isEmpty ? trackerVisibility(t) : read.map(\.visibility).reduce(.public, mostPrivate),
                       inputs: read)
    }

    /// `rollupVisibility(tracker, rollup)`: a total's most private input's.
    public static func rollupVisibility(_ t: TrackerRef?, _ rollup: RollupRef?) -> Reading {
        reading(t, rollupInputs(t, rollup))
    }

    /// `metricVisibility(tracker, metric)`: a metric's (a count reads as the
    /// tracker).
    public static func metricVisibility(_ t: TrackerRef?, _ metric: MetricDef?) -> Reading {
        reading(t, metricInputs(t, metric))
    }

    /// `goalVisibility(tracker)`: the tracker's own goal's.
    public static func goalVisibility(_ t: TrackerRef?) -> Reading {
        reading(t, goalInputs(t))
    }

    /// `goalVisibility(tracker, goal)`.
    public static func goalVisibility(_ t: TrackerRef?, goal: Goal?) -> Reading {
        reading(t, goalInputs(t, goal: goal))
    }

    private static func readsPrivate(_ t: TrackerRef?, _ inputs: [FieldDef]) -> Bool {
        !inSpace(t) && inputs.contains { ownFieldVisibility($0) == .private }
    }

    private static func readsOnlyPublic(_ t: TrackerRef?, _ inputs: [FieldDef]) -> Bool {
        !inSpace(t) && inputs.allSatisfy { ownFieldVisibility($0) == .public }
    }

    /// `metricReadsPrivate(tracker, metric)`: does it read a value kept in
    /// the owner's part? Never on a tracker in a space.
    public static func metricReadsPrivate(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool {
        readsPrivate(t, metricInputs(t, metric))
    }

    /// `goalReadsPrivate(tracker)`: the tracker's own goal.
    public static func goalReadsPrivate(_ t: TrackerRef?) -> Bool {
        readsPrivate(t, goalInputs(t))
    }

    /// `goalReadsPrivate(tracker, goal)`.
    public static func goalReadsPrivate(_ t: TrackerRef?, goal: Goal?) -> Bool {
        readsPrivate(t, goalInputs(t, goal: goal))
    }

    /// `metricShownToOthers(tracker, metric)`: may someone else's view show
    /// it?
    public static func metricShownToOthers(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool {
        !metricReadsPrivate(t, metric)
    }

    /// `metricOnBroadcast(tracker, metric)`: may a broadcast surface print it?
    public static func metricOnBroadcast(_ t: TrackerRef?, _ metric: MetricDef?) -> Bool {
        readsOnlyPublic(t, metricInputs(t, metric))
    }

    /// `goalOnBroadcast(tracker)`: may a broadcast surface print the tracker's
    /// goal, or fire a share trigger on it?
    public static func goalOnBroadcast(_ t: TrackerRef?) -> Bool {
        readsOnlyPublic(t, goalInputs(t))
    }

    /// `goalOnBroadcast(tracker, goal)`.
    public static func goalOnBroadcast(_ t: TrackerRef?, goal: Goal?) -> Bool {
        readsOnlyPublic(t, goalInputs(t, goal: goal))
    }

    /// `metricVisibilityWords(tracker, metric, name)`: the metric editor's
    /// one line, what makes the metric public or private: "Pace uses
    /// Distance and Moving time, and both are public", "Average heart rate
    /// uses Heart rate, which is private", "Rows this week counts rows,
    /// which are public". `name` defaults to the metric's label, then its
    /// suggested one. `""` in a space, off a form, and for a broken metric.
    public static func metricVisibilityWords(_ t: TrackerRef?, _ metric: MetricDef?, name: String? = nil) -> String {
        guard let metric, !inSpace(t), t?.substrate == .dataset,
              TrackerMetrics.metricProblem(t, metric) == nil else { return "" }
        let label = metric.raw["label"]
        let who = JSText.trim(nonEmpty(name) ?? (jsTruthy(label) ? jsString(label) : TrackerMetrics.suggestedLabel(t, metric)))
        if who.isEmpty { return "" }
        let read = metricVisibility(t, metric)
        let words = visibilityReading[read.visibility] ?? ""
        guard !read.inputs.isEmpty else { return "\(who) counts rows, which are \(words)" }
        let names = joined(read.inputs.map(\.label))
        if read.inputs.count == 1 { return "\(who) uses \(names), which is \(words)" }
        let most = read.inputs.filter { $0.visibility == read.visibility }.map(\.label)
        if most.count == read.inputs.count {
            let all = most.count == 2 ? "both" : most.count == 3 ? "all three" : "all"
            return "\(who) uses \(names), and \(all) are \(words)"
        }
        return "\(who) uses \(names), and \(joined(most)) \(most.count == 1 ? "is" : "are") \(words), so it is too"
    }

    /// "A", "A and B", "A, B and C".
    private static func joined(_ words: [String]) -> String {
        guard words.count > 1, let last = words.last else { return words.joined() }
        return "\(words.dropLast().joined(separator: ", ")) and \(last)"
    }

    // MARK: Challenges and records (2.1.12)

    /// `challengeCountProblem(tracker, goal)`: why this tracker can't count
    /// for a challenge with this goal, or nil when it can: the goal is bound
    /// to a private column, or to a total that reads one. A tracker in a
    /// space can (a group challenge reads its members' space).
    public static func challengeCountProblem(_ t: TrackerRef?, goal: Goal?) -> ChallengeCountProblem? {
        guard let g = goal?.raw, !inSpace(t),
              Units.isString(g["basis"], "field") || Units.isString(g["basis"], "rollup"),
              goalReadsPrivate(t, goal: goal) else { return nil }
        let key = g["key"]
        let word = jsTruthy(key) ? jsString(key) : ""
        let name: String
        if Units.isString(g["basis"], "field") {
            name = label(column(t, raw: key))
        } else {
            let own = total(t, raw: key)?.raw["label"]
            name = JSText.trim(jsTruthy(own) ? jsString(own) : word)
        }
        return ChallengeCountProblem(key: jsString(key), label: name.isEmpty ? word : name)
    }

    /// `canCountForChallenge(tracker, goal)`.
    public static func canCountForChallenge(_ t: TrackerRef?, goal: Goal?) -> Bool {
        challengeCountProblem(t, goal: goal) == nil
    }

    /// `stripForTemplate(fields)`: columns for a challenge's template,
    /// without `visibility`: a joiner's columns start at their own defaults.
    public static func stripForTemplate(_ fields: [JSONValue]?) -> [JSONValue]? {
        fields?.map(withoutVisibility)
    }

    private static func withoutVisibility(_ field: JSONValue) -> JSONValue {
        guard case .object(var f) = field, f["visibility"] != nil else { return field }
        f["visibility"] = nil
        return .object(f)
    }

    /// `cleanFieldPrivacy(substrate, record, { inSpace })`: a tracker
    /// record's column visibility made fit to write, by deletion only. A form
    /// outside a space keeps `unlisted` and `private` and drops anything
    /// else (absent means public); a form in a space, and every other
    /// substrate, drops it whole.
    public static func cleanFieldPrivacy(substrate: Substrate?, record: JSONObject?,
                                         inSpace: Bool = false) -> JSONObject? {
        guard var out = record else { return nil }
        let keepsOwn = substrate == .dataset && !inSpace
        func drops(_ field: JSONValue) -> Bool {
            guard let v = field.objectValue?["visibility"] else { return false }
            return !(keepsOwn && (Units.isString(v, "unlisted") || Units.isString(v, "private")))
        }
        for key in ["fields", "roundFields"] {
            guard let list = out[key]?.arrayValue, list.contains(where: drops) else { continue }
            out[key] = .array(list.map { drops($0) ? withoutVisibility($0) : $0 })
        }
        return out
    }

    // MARK: Inputs and holds (2.1.13)

    /// `privateInputLocks(tracker, { writable, loaded, row })`: the private
    /// columns whose input is locked in a row's form, with the reason.
    /// `writable` is false where the part can't be written; `loaded` is
    /// false while the parts of a row being edited aren't read whole. A new
    /// row needs only `writable`. A key the row's part holds locks too, even
    /// when its column is public now.
    public static func privateInputLocks(_ t: TrackerRef?, writable: Bool = false, loaded: Bool = true,
                                         row: EntryRef? = nil) -> InputLocks {
        if inSpace(t) { return .empty }
        let hold: PartsHold? = !writable ? .unavailable : row != nil && !loaded ? .loading : nil
        guard let hold, let words = lockWords[hold] else { return .empty }
        return InputLocks((privateFieldKeys(t) + partKeys(of: row)).map { InputLock(key: $0, words: words) })
    }

    /// `privatePartsHold(tracker, entries, { read, reachable })`: whether the
    /// owner's figures over a form's private columns can be worked out yet: a
    /// part not read is never read as none. nil when there is nothing to
    /// wait for, a row already carrying its part (the snapshot's) included.
    public static func privatePartsHold(_ t: TrackerRef?, entries: [EntryRef]?,
                                        state: PartsState = PartsState()) -> PartsHold? {
        hasPrivateColumns(t) ? hold(entries, state) : nil
    }

    /// `routeHold(tracker, entries, { read, reachable })`: the same for a
    /// workout's private routes, so a metric's tile never waits on a route.
    public static func routeHold(_ t: TrackerRef?, entries: [EntryRef]?,
                                 state: PartsState = PartsState()) -> PartsHold? {
        hasPrivateRoutes(t) ? hold(entries, state) : nil
    }

    private static func hold(_ entries: [EntryRef]?, _ state: PartsState) -> PartsHold? {
        if state.read || (entries ?? []).contains(where: { $0.part != nil }) { return nil }
        return state.reachable ? .loading : .unavailable
    }

    // MARK: Columns and keys

    /// `columnsOf(tracker)`: a form's columns, objects only. Another
    /// substrate has none; a holder without one (a draft, a feed card's
    /// tracker) is read by its fields.
    private static func columns(_ t: TrackerRef?) -> [FieldDef] {
        guard let t else { return [] }
        if let substrate = t.substrate, substrate != .dataset { return [] }
        return (t.value["fields"]?.arrayValue ?? []).compactMap(FieldDef.init(json:))
    }

    private static func find(_ columns: [FieldDef], _ key: String) -> FieldDef? {
        columns.first { Units.isString($0.raw["key"], key) }
    }

    private static func column(_ t: TrackerRef?, _ field: ColumnRef?) -> FieldDef? {
        switch field {
        case nil: nil
        case .column(let f)?: f
        case .key(let key)?: hasText(key) ? find(columns(t), key) : nil
        }
    }

    /// `columnOf(tracker, x)` over a stored value: an object is a column as
    /// given.
    private static func column(_ t: TrackerRef?, raw: JSONValue?) -> FieldDef? {
        switch raw {
        case .object(let f)?: FieldDef(raw: f)
        case .string(let key)?: column(t, .key(key))
        default: nil
        }
    }

    private static func total(_ t: TrackerRef?, _ rollup: RollupRef?) -> RollupDef? {
        switch rollup {
        case nil: return nil
        case .rollup(let r)?: return r
        case .key(let key)?:
            guard hasText(key) else { return nil }
            let list = (t?.value["rollups"]?.arrayValue ?? []).lazy.compactMap(RollupDef.init(json:))
            return list.first { Units.isString($0.raw["key"], key) }
        }
    }

    private static func total(_ t: TrackerRef?, raw: JSONValue?) -> RollupDef? {
        switch raw {
        case .object(let r)?: RollupDef(raw: r)
        case .string(let key)?: total(t, .key(key))
        default: nil
        }
    }

    /// `labelOf(field)`: its label, else its key, trimmed.
    private static func label(_ f: FieldDef?) -> String {
        guard let raw = f?.raw else { return "" }
        let name = jsTruthy(raw["label"]) ? raw["label"] : raw["key"]
        return jsTruthy(name) ? JSText.trim(jsString(name)) : ""
    }

    /// A `#fieldValue`'s key when it is a string (`""` included).
    private static func fieldKey(_ fv: JSONValue) -> String? {
        fv.objectValue?["key"]?.stringValue
    }

    private static func hasText(_ s: String) -> Bool { !JSText.trim(s).isEmpty }

    /// The string a value is, when it has text.
    private static func text(_ v: JSONValue?) -> String? {
        guard case .string(let s)? = v, hasText(s) else { return nil }
        return s
    }

    private static func nonEmpty(_ s: String?) -> String? {
        s?.isEmpty == false ? s : nil
    }

    /// A key as a JS `Map` compares it: a scalar by value, `undefined` as
    /// itself. An array or an object is no other one's equal, so it has none.
    private enum ColumnKey: Hashable {
        case missing
        case value(JSMapKey)

        init?(_ v: JSONValue?) {
            switch v {
            case nil:
                self = .missing
            case .array?, .object?:
                return nil
            case let v?:
                var objects = 0
                self = .value(JSMapKey(v, objects: &objects))
            }
        }

        /// `fv?.key`: a value that isn't an object has none.
        init?(of fv: JSONValue) { self.init(fv.objectValue?["key"]) }
    }

    /// `bySchema`: the order of a form's columns, read once and applied to
    /// many rows. A key the form doesn't name comes after every column's,
    /// keeping its place among the others.
    private struct SchemaOrder {
        private var at: [ColumnKey: Int] = [:]
        /// `order.size`, where a key no column has goes.
        private var size = 0

        init(_ columns: [FieldDef]) {
            // A `Map`: the last column of a key names its place.
            for (i, f) in columns.enumerated() {
                guard let key = ColumnKey(f.raw["key"]) else {
                    size += 1
                    continue
                }
                if at.updateValue(i, forKey: key) == nil { size += 1 }
            }
        }

        func place(_ key: JSONValue?) -> Int {
            ColumnKey(key).flatMap { at[$0] } ?? size
        }

        func sorted(_ fields: [JSONValue]) -> [JSONValue] {
            if size == 0 { return fields }
            let placed = fields.map { (field: $0, place: place($0.objectValue?["key"])) }
            return placed.stableSorted { $0.place < $1.place }.map(\.field)
        }
    }
}
