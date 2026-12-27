// Who can see a form's column, and where a workout's routes go
// (docs/ios/port/05-utils-trackers.md §2.3.25 to §2.3.27;
// `src/utils/trackerForm.js`, D-26 and D-28, P8.3 and P8.6). The rules are
// 08's `FieldPrivacy`; here they are the controls' choices and their words.
//
// Neither is offered on a tracker in a space, where everything is private
// already. A private choice where spaces don't work stays, marked
// unavailable, so it never reads as public.

import Foundation

/// A column's Who can see it, as drawn.
public struct ColumnChoice: Sendable, Hashable {
    /// What it reads, never more visible than its tracker; nil for a heart rate
    /// column nobody has picked for yet (D-33).
    public var value: FieldVisibility?
    public var options: [VisibilityChoice]
    /// The value can't be used on this device.
    public var unavailable: Bool

    public init(value: FieldVisibility?, options: [VisibilityChoice], unavailable: Bool = false) {
        self.value = value
        self.options = options
        self.unavailable = unavailable
    }
}

/// What a column's Who can see it is read against.
public struct ColumnPrivacy: Sendable, Hashable {
    /// The tracker's own, as drafted.
    public var visibility: TrackerVisibility?
    public var inSpace: Bool
    /// Spaces work here.
    public var privateOffered: Bool
    /// New tracker only: nobody has picked who can see the tracker yet.
    public var isOpen: Bool

    public init(visibility: TrackerVisibility?, inSpace: Bool = false, privateOffered: Bool = false, isOpen: Bool = false) {
        self.visibility = visibility
        self.inSpace = inSpace
        self.privateOffered = privateOffered
        self.isOpen = isOpen
    }

    /// `columnPrivacy(privacy, key)`: what one column's reads. New tracker asks
    /// about columns a step or two before it asks who can see the tracker, so
    /// until that is picked a workout's heart rate is asked as for a Public
    /// one: its answer can't lean on a default it was never shown (D-33).
    public func forColumn(_ key: String) -> ColumnPrivacy {
        guard isOpen, HealthData.isHeartKey(key) else { return self }
        var out = self
        (out.visibility, out.inSpace) = (.public, false)
        return out
    }
}

/// One of Routes' three cards.
public struct RouteOption: Sendable, Hashable, Identifiable {
    /// `off`, `public` or `private`.
    public var id: String
    public var title: String
    public var description: String?
    public var unavailable: Bool

    public init(id: String, title: String, description: String? = nil, unavailable: Bool = false) {
        self.id = id
        self.title = title
        self.description = description
        self.unavailable = unavailable
    }
}

/// A workout's Routes, as drawn.
public struct RouteChoice: Sendable, Hashable {
    public var value: String
    public var options: [RouteOption]
    public var unavailable: Bool

    public init(value: String, options: [RouteOption], unavailable: Bool = false) {
        self.value = value
        self.options = options
        self.unavailable = unavailable
    }
}

extension TrackerForm {
    // MARK: - A column's Who can see it (2.3.25)

    /// `COLUMN_VISIBILITY`: the three choices in the tracker's words. They
    /// never say "encrypted": `SpaceCopy.notEncrypted` is shown beside.
    public static let columnVisibility: [FieldVisibility: (title: String, description: String)] = {
        func title(_ v: FieldVisibility) -> String { FieldPrivacy.visibilityWords[v] ?? "" }
        func note(_ v: FieldVisibility) -> String { FieldPrivacy.privacyNotes[v] ?? "" }
        return [
            .public: (title(.public), TrackerVisibilityWords.public.description),
            .unlisted: (title(.unlisted), "Kept out of the feed, off your profile and out of posts. \(note(.unlisted))"),
            .private: (title(.private), "Kept in your private space. \(note(.private))"),
        ]
    }()

    /// The tracker a column's choice is read against, and the column.
    private static func reading(_ row: FieldDraftRow, _ visibility: TrackerVisibility?, _ inSpace: Bool)
        -> (holder: TrackerRef, column: ColumnRef) {
        var value: JSONObject = ["key": .string(row.key)]
        value["visibility"] = row.visibility.map(JSONValue.string)
        let holder = TrackerRef(uri: "", rkey: "", collection: Substrate.dataset.collection.nsid, space: inSpace ? "x" : nil,
                                value: visibility.map { ["visibility": .string($0.rawValue)] } ?? [:])
        return (holder, .column(FieldDef(raw: value)))
    }

    private static func isPrivate(_ row: FieldDraftRow) -> Bool { row.visibility == FieldVisibility.private.rawValue }

    /// `columnVisibilityChoice(row, privacy)`: a column's Who can see it, or
    /// nil where it isn't offered (in a space, or an unlisted tracker where
    /// spaces don't work: one choice is none). `privateOffered` is whether
    /// spaces work here; `stored` is the column's own as saved, whose private
    /// choice stays after moving off it.
    public static func columnVisibilityChoice(_ row: FieldDraftRow?, visibility: TrackerVisibility?, inSpace: Bool = false,
                                              privateOffered: Bool = false, stored: FieldVisibility? = nil) -> ColumnChoice? {
        guard let row else { return nil }
        let own = reading(row, visibility, inSpace)
        var offered = row
        if stored == .private, !isPrivate(row) { offered.visibility = FieldVisibility.private.rawValue }
        let options = FieldPrivacy.visibilityChoices(own.holder, spacesWork: privateOffered,
                                                     field: reading(offered, visibility, inSpace).column)
        guard !options.isEmpty else { return nil }
        // Nobody has picked yet: nothing is chosen, and Save or Next waits.
        let value = row.undecided ? nil : FieldPrivacy.fieldVisibility(own.holder, own.column)
        return ColumnChoice(value: value, options: options, unavailable: options.contains { $0.id == value && $0.unavailable })
    }

    /// `heartToPick(d, privacy)`: the first heart rate column still to be
    /// picked, where the choice is offered; nil when none is.
    public static func heartToPick(_ d: TrackerDraft, _ privacy: ColumnPrivacy) -> FieldDraftRow? {
        guard d.substrate == .dataset else { return nil }
        return (d.config.fields ?? []).first { row in
            let at = privacy.forColumn(row.key)
            return row.undecided && columnVisibilityChoice(row, visibility: at.visibility, inSpace: at.inSpace, privateOffered: at.privateOffered) != nil
        }
    }

    /// `withColumnVisibility(row, v)`: a row with its own; public is no key.
    /// Any of them answers an undecided one.
    public static func withColumnVisibility(_ row: FieldDraftRow, _ v: FieldVisibility) -> FieldDraftRow {
        var out = row
        out.visibility = v == .public ? nil : v.rawValue
        out.undecided = false
        return out
    }

    /// `pickColumnVisibility(row, v, privacy)`: a choice made. Choosing what
    /// the stored column reads already puts back what was stored, so going
    /// there and back leaves nothing to save.
    public static func pickColumnVisibility(_ row: FieldDraftRow, _ v: FieldVisibility, visibility: TrackerVisibility?,
                                            inSpace: Bool = false, privateOffered: Bool = false,
                                            stored: FieldVisibility? = nil) -> FieldDraftRow {
        if let stored {
            let was = withColumnVisibility(row, stored), own = reading(was, visibility, inSpace)
            if FieldPrivacy.fieldVisibility(own.holder, own.column) == v { return was }
        }
        return withColumnVisibility(row, v)
    }

    /// `COLUMN_MOVED_NOTE`: under a logged column moved between Public and Off
    /// your profile.
    public static let columnMovedNote = "Rows already logged keep their values where they are."

    /// `COLUMN_MOVED_UNKNOWN`: the same where it came from isn't known.
    public static let columnMovedUnknown = "Rows already logged keep their values where they are until you edit one."

    /// `columnMovedNote(from, to, { rows, name })`: under a logged column whose
    /// choice changed. A row's values move only when the row is edited, so a
    /// move into or out of A private space says where they stay and what an
    /// edit does: "The 15 rows already logged keep their Distance in the public
    /// record. Editing a row moves its Distance to your private space."
    public static func columnMovedNote(from: FieldVisibility?, to: FieldVisibility, rows: Int = 0,
                                       name: String = "") -> String {
        guard (from == .private) != (to == .private) else {
            return from == .public || from == .unlisted ? columnMovedNote : columnMovedUnknown
        }
        let into = to == .private, one = rows == 1
        let label = JSText.trim(name)
        let what = label.isEmpty ? (one ? "value" : "values") : label, its = label.isEmpty ? "value" : label
        let kept = into ? "in the public record" : "in your private space"
        let lead = one ? "The row already logged keeps its \(what)"
            : "\(rows > 0 ? "The \(rows) rows" : "Rows") already logged keep their \(what)"
        let does = into ? "moves its \(its) to your private space" : "puts its \(its) in the public record"
        return "\(lead) \(kept). Editing \(one ? "it" : "a row") \(does)."
    }

    /// `COLUMN_UNAVAILABLE_NOTE`: under a private column where spaces don't
    /// work.
    public static let columnUnavailableNote =
        "Private spaces aren’t available here, so its values can’t be logged on this device."

    /// `columnChoiceWords(id, chosen)`: what a column's card says. Every
    /// column has one, so a card says what it means only once chosen; a
    /// private one always says it isn't encrypted.
    public static func columnChoiceWords(_ id: FieldVisibility, chosen: Bool = false) -> String {
        let words = columnVisibility[id]?.description ?? ""
        return switch id {
        case .private: chosen ? "\(words) \(SpaceCopy.notEncrypted)" : SpaceCopy.notEncrypted
        case .unlisted: chosen ? words : ""
        case .public: ""
        }
    }

    /// `privateColumns(draft)`: the columns, as the record writes them, whose
    /// values a form outside a space keeps in the personal space.
    public static func privateColumns(_ d: TrackerDraft, system: UnitSystem) -> [JSONObject] {
        guard d.substrate == .dataset, Drafts.nonBlank(d.space) == nil else { return [] }
        return DatasetSchema.serializeFields(d.config.fields ?? [], system: system, withVisibility: true).map(\.raw)
            .filter { Units.isString($0["visibility"], FieldVisibility.private.rawValue) }
    }

    /// `columnsFollowingTracker(rows, privacy)`: the names of the columns that
    /// read Off your profile only because their tracker does, so making it
    /// Public makes them public too. `visibility` is what their choices were
    /// drawn against.
    public static func columnsFollowingTracker(_ rows: [FieldDraftRow], visibility: TrackerVisibility?, inSpace: Bool = false,
                                               privateOffered: Bool = false) -> [String] {
        rows.compactMap { row in
            let name = JSText.trim(row.label)
            guard !row.undecided, row.visibility.flatMap(FieldVisibility.init(rawValue:)) ?? .public == .public, !name.isEmpty,
                  columnVisibilityChoice(row, visibility: visibility, inSpace: inSpace, privateOffered: privateOffered)?.value
                    == .unlisted else { return nil }
            return name
        }
    }

    private static let countWords = ["No", "One", "Two", "Three", "Four", "Five", "Six", "Seven", "Eight", "Nine", "Ten"]

    /// `columnsFollowWords(names, visibility)`: under the tracker's Who can see
    /// it while it is Public: "Calories and Notes will be public too.", by
    /// count from four.
    public static func columnsFollowWords(_ names: [String], visibility: TrackerVisibility?) -> String {
        let list = names.filter { !$0.isEmpty }
        guard visibility == .public, let last = list.last else { return "" }
        let who = switch list.count {
        case 1: last
        case 2, 3: "\(list.dropLast().joined(separator: ", ")) and \(last)"
        case let n: "\(n < countWords.count ? countWords[n] : "\(n)") columns"
        }
        return "\(who) will be public too."
    }

    // MARK: - A workout's routes (2.3.27)

    /// `ROUTE_CHOICES`: `off` is no setting at all.
    public static let routeChoices: [(id: String, title: String)] = [
        ("off", "Off"), (RouteVisibility.public.rawValue, TrackerVisibilityWords.public.title),
        (RouteVisibility.private.rawValue, TrackerVisibilityWords.space.title),
    ]

    /// `ROUTES_MOVED_NOTES`: the routes already saved stay where they were.
    public static let routesMovedNotes: [RouteVisibility: String] = [
        .public: "Routes already saved stay in the public record.",
        .private: "Routes already saved stay in your private space.",
    ]

    /// `routeChoice(draft, privacy, { stored })`: a workout's Routes, or nil
    /// for anything else and in a space. A private space is there where spaces
    /// work, or while it is stored or chosen.
    public static func routeChoice(_ d: TrackerDraft, inSpace: Bool = false, privateOffered: Bool = false,
                                   stored: RouteVisibility? = nil, viewer: UnitsViewer) -> RouteChoice? {
        guard d.isWorkout, !inSpace, Drafts.nonBlank(d.space) == nil else { return nil }
        var options = routeChoices.map { RouteOption(id: $0.id, title: $0.title) }
        options[1].description = routePublicWords(system: viewer.system, locale: viewer.locale)
        options[2].description = "\(routePrivateWords) \(SpaceCopy.notEncrypted)"
        options[2].unavailable = !privateOffered
        if !privateOffered, stored != .private, d.config.routes != .private { options.removeLast() }
        return RouteChoice(value: d.config.routes?.rawValue ?? routeChoices[0].id, options: options,
                           unavailable: d.config.routes == .private && !privateOffered)
    }

    /// `setRoutes(draft, v)`: a Routes choice made; the same draft for a value
    /// it doesn't know and for one that isn't a workout.
    public static func setRoutes(_ d: TrackerDraft, _ v: String) -> TrackerDraft {
        let routes = RouteVisibility(rawValue: v)
        guard d.isWorkout, routes != nil || v == routeChoices[0].id else { return d }
        var out = d
        out.config.routes = routes
        return out
    }

    /// `routesMovedNote(from, to, { routed })`: under Routes moved off where
    /// they were stored, once some rows hold one; "" from Off.
    public static func routesMovedNote(from: String, to: String, routed: Int = 0) -> String {
        guard routed > 0, from != to else { return "" }
        return RouteVisibility(rawValue: from).flatMap { routesMovedNotes[$0] } ?? ""
    }
}
