import Foundation
import Testing
import TrackerKit

/// The record lenses of `Model/Records/` (01 §2.3 to §2.8, §4.7) and the
/// named lenses of `RepoRecord` (00 §3.3).
///
/// The tables here list every property of every record lens beside the
/// JSON key it reads, in the form `DefLensTests` lists the shared defs.
/// They are what three suites check a lens by: this one (each property
/// reads and writes its own key; the keys, kinds and defaults are the
/// lexicon files' own, read where they are, 00 C-51; the web's own records
/// read whole), `LensRoundTripTests` (01 §6.13) and `LexiconFixtureTests`
/// (01 §6.14). A property added to a lexicon has no row here until someone
/// gives its lens an accessor, and those suites fail until then.
@Suite struct RecordLensTests {
    typealias Prop = DefLensTests.Prop
    typealias Def = DefLensTests.Def

    private static func prop<L: LexiconObject, T: JSONConvertible & Equatable>(
        _ key: String, _ path: WritableKeyPath<L, T?>, _ sample: T
    ) -> Prop<L> {
        DefLensTests.prop(key, path, sample)
    }

    private static func choice<L: LexiconObject, T: LexEnum>(_ key: String, _ path: WritableKeyPath<L, T?>, _ sample: T) -> Prop<L> {
        DefLensTests.choice(key, path, sample)
    }

    private static func prop<L: LexiconObject, T: JSONConvertible & Equatable>(
        _ key: String, _ path: WritableKeyPath<L, T>, _ sample: T, fallback: T
    ) -> Prop<L> {
        DefLensTests.prop(key, path, sample, fallback: fallback)
    }

    /// `$type`, which every record lens reads as `lexType`.
    private static func typeKey<L: LexiconRecord>(_ lens: L.Type = L.self) -> Prop<L> {
        prop("$type", \L.lexType, L.collection.nsid)
    }

    private static let uri = "at://did:plc:abc/to.atpota.tracker.number/3kabc"
    private static let other = "at://did:plc:abc/to.atpota.tracker.time/3kdef"
    private static let created = "2026-10-01T08:00:00.000Z"
    private static let updated = "2026-10-20T19:30:00.000Z"
    private static let blob: JSONObject = ["$type": "blob", "ref": ["$link": "bafkreiabc"], "mimeType": "image/jpeg", "size": 12345]
    private static let health: JSONObject = ["metric": "steps", "direction": "read", "linkedAt": "2026-10-01T08:00:00.000Z"]

    // MARK: The record lenses

    static func tracker() -> Def<TrackerValue> {
        let shared: [Prop<TrackerValue>] = [
            prop("$type", \.lexType, "to.atpota.tracker.number"),
            prop("name", \.name, "Run", fallback: ""),
            prop("description", \.descriptionText, "Along the canal, before work."),
            prop("prompt", \.prompt, "Did you run today?"),
            choice("inputMethod", \.inputMethod, .value),
            prop("color", \.color, "moss"),
            prop("icon", \.icon, "🏃"),
            prop("goal", \.goal, Goal(raw: ["type": "reach", "aggregation": "sum", "targetValue": 4000])),
            prop("source", \.source, TrackerSource(raw: ["uri": .string(other), "did": "did:plc:xyz"])),
            prop("share", \.share, ShareConfig(raw: ["enabled": true, "every": 3, "trigger": "goal"])),
            choice("engagement", \.engagement, .followers),
            choice("visibility", \.visibility, .public),
            prop("archivedAt", \.archivedAt, "2026-10-21T07:00:00.000Z"),
            prop("createdAt", \.createdAt, created),
            prop("updatedAt", \.updatedAt, updated),
            prop("reminders", \.reminders, [Reminder(raw: ["time": "07:30", "daysOfWeek": [1, 3]])]),
        ]
        let number: [Prop<TrackerValue>] = [
            prop("unit", \.unit, "km"),
            prop("scale", \.scale, 1),
            prop("rating", \.rating, RatingDef(raw: ["min": 1, "max": 5])),
            prop("presets", \.presets, [Preset(raw: ["id": "3kp", "label": "5 km", "value": 50])]),
            prop("entry", \.entryConfig, EntryConfig(raw: ["step": 5])),
            prop("connection", \.connection, ConnectionConfig(raw: ["collection": "app.bsky.feed.post", "metric": "count"])),
        ]
        let others: [Prop<TrackerValue>] = [
            prop("categories", \.categories, ["Writing", "Reading"]),
            prop("vocabulary", \.vocabulary, ["Sow", "Weed"]),
            prop("fields", \.fields, [FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number"])]),
            prop("rollups", \.rollups, [RollupDef(raw: ["key": "volume", "expr": "reps * weight"])]),
            choice("format", \.format, .solo),
            choice("entryMode", \.entryMode, .cricket),
            prop("roundFields", \.roundFields, [FieldDef(raw: ["key": "score", "label": "Score", "type": "number"])]),
            prop("scoring", \.scoring, ScoringRule(raw: ["key": "score", "aggregation": "last"])),
            choice("resultMode", \.resultMode, .manual),
            prop("milestones", \.milestones, [Milestone(raw: ["id": "3km", "title": "Order the tiles", "done": true])]),
            prop("startDate", \.startDate, "2026-09-01T00:00:00.000Z"),
            prop("targetDate", \.targetDate, "2026-12-01T00:00:00.000Z"),
            // 00 C-8: the object as it is held. `JSONObject` is no
            // `JSONConvertible`, so the row is spelled out.
            Prop(
                key: "health", sample: .object(health), fallback: nil, isEnum: false,
                read: { $0.healthRaw.map(JSONValue.object) },
                write: { lens, set in lens.healthRaw = set ? health : nil }),
        ]
        return Def(name: "main", declaredIn: Substrate.order.map(\.collection), props: shared + number + others, offLexicon: ["health"])
    }

    static func entry() -> Def<EntryValue> {
        let first: [Prop<EntryValue>] = [
            typeKey(),
            prop("tracker", \.tracker, uri),
            choice("trackerKind", \.trackerKind, .game),
            prop("date", \.date, "2026-10-20"),
            prop("value", \.value, 84),
            prop("choice", \.choice, "Writing"),
            prop("startedAt", \.startedAt, "2026-10-20T18:00:00.000Z"),
            prop("endedAt", \.endedAt, "2026-10-20T18:45:00.000Z"),
            prop("fields", \.fields, [FieldValue(raw: ["key": "reps", "value": 10]), FieldValue(raw: ["key": "lift", "choice": "Squat"])]),
            prop("rounds", \.rounds, [GameRound(raw: ["index": 0, "fields": [["key": "score", "value": 60]]])]),
        ]
        let rest: [Prop<EntryValue>] = [
            prop("opponent", \.opponent, "Sam"),
            choice("result", \.result, .draw),
            prop("title", \.title, "First frost"),
            prop("note", \.note, "Planted tomatoes"),
            prop("images", \.images, [EntryImage(raw: ["image": .object(blob), "alt": "A tomato plant in a pot"])]),
            choice("visibility", \.visibility, .public),
            prop("auto", \.auto, true),
            prop("backfill", \.backfill, true),
            prop("createdAt", \.createdAt, created),
        ]
        return Def(
            name: "main", declaredIn: [.entry], props: first + rest,
            defaults: ["visibility": EntryValue().effectiveVisibility.json])
    }

    static func folder() -> Def<FolderValue> {
        Def(
            name: "main", declaredIn: [.folder],
            props: [
                typeKey(),
                prop("name", \.name, "Mornings", fallback: ""),
                prop("description", \.descriptionText, "What the day starts with."),
                prop("members", \.members, [uri, other]),
                prop("color", \.color, "slate"),
                prop("icon", \.icon, "☀️"),
                choice("visibility", \.visibility, .public),
                prop("archivedAt", \.archivedAt, "2026-10-21T07:00:00.000Z"),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ],
            defaults: ["visibility": FolderValue().effectiveVisibility.json])
    }

    static func challenge() -> Def<ChallengeValue> {
        Def(
            name: "main", declaredIn: [.challenge],
            props: [
                typeKey(),
                prop("name", \.name, "October miles", fallback: ""),
                prop("description", \.descriptionText, "A hundred kilometres before the clocks change."),
                choice("substrate", \.substrate, .dataset),
                prop("goal", \.goal, Goal(raw: ["type": "reach", "aggregation": "sum", "targetValue": 1000])),
                prop("template", \.template, ChallengeTemplate(raw: ["inputMethod": "value", "unit": "km", "scale": 1])),
                prop("startDate", \.startDate, "2026-10-01T00:00:00.000Z"),
                prop("endDate", \.endDate, "2026-10-31T23:59:59.000Z"),
                prop("allowlist", \.allowlist, ["did:plc:abc", "did:plc:xyz"]),
                prop("icon", \.icon, "🏃"),
                choice("visibility", \.visibility, .unlisted),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ],
            defaults: ["visibility": ChallengeValue().effectiveVisibility.json])
    }

    static func participant() -> Def<ChallengeParticipantValue> {
        Def(
            name: "main", declaredIn: [.challengeParticipant],
            props: [
                typeKey(),
                prop("challenge", \.challenge, "at://did:plc:xyz/to.atpota.tracker.challenge/3kch"),
                prop("tracker", \.tracker, uri),
                choice("trackerKind", \.trackerKind, .dataset),
                choice("joinedVia", \.joinedVia, .bind),
                prop("displayName", \.displayName, "Alex Rivera"),
                prop("createdAt", \.createdAt, created),
            ])
    }

    static func comment() -> Def<CommentValue> {
        Def(
            name: "main", declaredIn: [.comment],
            props: [
                typeKey(),
                prop("subject", \.subject, "at://did:plc:xyz/to.atpota.tracker.entry/p253xkuz3ucjy"),
                prop("subjectDid", \.subjectDid, "did:plc:xyz"),
                prop("subjectCollection", \.subjectCollection, "to.atpota.tracker.entry"),
                prop("text", \.text, "Nice one.", fallback: ""),
                choice("visibility", \.visibility, .unlisted),
                prop("createdAt", \.createdAt, created),
            ],
            defaults: ["visibility": CommentValue().effectiveVisibility.json])
    }

    static func follow() -> Def<FollowValue> {
        Def(name: "main", declaredIn: [.follow], props: [typeKey(), prop("subject", \.subject, "did:plc:xyz"), prop("createdAt", \.createdAt, created)])
    }

    static func block() -> Def<BlockValue> {
        Def(name: "main", declaredIn: [.block], props: [typeKey(), prop("subject", \.subject, "did:plc:xyz"), prop("createdAt", \.createdAt, created)])
    }

    static func like() -> Def<LikeValue> {
        Def(
            name: "main", declaredIn: [.like],
            props: [
                typeKey(),
                prop("subject", \.subject, "at://did:plc:xyz/to.atpota.tracker.entry/p253xkuz3ucjy"),
                prop("subjectDid", \.subjectDid, "did:plc:xyz"),
                prop("subjectCollection", \.subjectCollection, "to.atpota.tracker.entry"),
                prop("createdAt", \.createdAt, created),
            ])
    }

    static func dashboard() -> Def<DashboardValue> {
        Def(
            name: "main", declaredIn: [.dashboard],
            props: [
                typeKey(),
                prop("title", \.title, "This autumn", fallback: ""),
                prop("description", \.descriptionText, "Running and sleep, side by side."),
                prop("widgets", \.widgets, ["at://did:plc:abc/to.atpota.tracker.dashboard.widget/3kw1", "at://did:plc:abc/to.atpota.tracker.dashboard.widget/3kw2"]),
                prop("color", \.color, "plum"),
                prop("icon", \.icon, "📈"),
                choice("visibility", \.visibility, .public),
                prop("archivedAt", \.archivedAt, "2026-10-21T07:00:00.000Z"),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ],
            defaults: ["visibility": DashboardValue().effectiveVisibility.json])
    }

    static func widget() -> Def<DashboardWidgetValue> {
        Def(
            name: "main", declaredIn: [.dashboardWidget],
            props: [
                typeKey(),
                prop("dashboard", \.dashboard, "at://did:plc:abc/to.atpota.tracker.dashboard/3kd"),
                prop("tracker", \.tracker, uri),
                choice("type", \.type, .bar),
                prop("title", \.title, "Kilometres a week"),
                prop("config", \.config, WidgetConfig(raw: ["rangeDays": 90, "period": "week", "aggregation": "sum", "showGoal": true])),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ])
    }

    static func preferences() -> Def<PreferencesValue> {
        let layout = QuickLogLayout(raw: ["items": [["type": "tracker", "uri": .string(uri), "size": "square"]], "removed": [.string(other)]])
        let none = PreferencesValue()
        return Def(
            name: "main", declaredIn: [.preferences],
            props: [
                typeKey(),
                choice("hand", \.hand, .left),
                choice("theme", \.theme, .dark),
                choice("scheme", \.scheme, .gold),
                choice("uiStyle", \.uiStyle, .anisota),
                prop("quickLog", \.quickLog, layout),
                prop("navOrder", \.navOrder, [.profile, .trackers, .feed]),
                prop("onboardedAt", \.onboardedAt, "2026-10-01T08:05:00.000Z"),
                choice("defaultEngagement", \.defaultEngagement, .mutuals),
                choice("defaultVisibility", \.defaultVisibility, .public),
                prop("showStreak", \.showStreak, true),
                prop("haptics", \.haptics, false),
                prop("autoShareEnabled", \.autoShareEnabled, false),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ],
            offLexicon: ["autoShareEnabled"],
            defaults: [
                "hand": none.effectiveHand.json, "theme": none.effectiveTheme.json, "scheme": none.effectiveScheme.json,
                "uiStyle": none.effectiveUIStyle.json, "defaultEngagement": none.effectiveDefaultEngagement.json,
                "defaultVisibility": none.effectiveDefaultVisibility.json, "showStreak": .bool(none.effectiveShowStreak),
                "haptics": .bool(none.effectiveHaptics), "autoShareEnabled": .bool(none.effectiveAutoShareEnabled),
            ],
            websOwnDefaults: ["autoShareEnabled"])
    }

    static func progress() -> Def<ProgressValue> {
        Def(
            name: "main", declaredIn: [.progress],
            props: [
                typeKey(),
                prop("equippedBadge", \.equippedBadge, "streak-30"),
                prop("claimedLevel", \.claimedLevel, 7),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ])
    }

    static func referral() -> Def<ReferralValue> {
        Def(
            name: "main", declaredIn: [.referral],
            props: [typeKey(), prop("referrer", \.referrer, "did:plc:xyz"), prop("via", \.via, "link"), prop("createdAt", \.createdAt, created)])
    }

    static func profile() -> Def<ProfileValue> {
        var banner = blob
        banner["ref"] = ["$link": "bafkreibanner"]
        return Def(
            name: "main", declaredIn: [.profile],
            props: [
                typeKey(),
                prop("displayName", \.displayName, "Alex Rivera"),
                prop("description", \.descriptionText, "Runs, reads, grows tomatoes."),
                prop("avatar", \.avatar, BlobRef(raw: blob)),
                prop("banner", \.banner, BlobRef(raw: banner)),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ])
    }

    static func timer() -> Def<TimerValue> {
        Def(
            name: "main", declaredIn: [.timer],
            props: [
                typeKey(),
                prop("tracker", \.tracker, other),
                prop("startedAt", \.startedAt, "2026-10-20T18:00:00.000Z"),
                prop("category", \.category, "Writing"),
                prop("note", \.note, "Chapter two"),
                prop("createdAt", \.createdAt, "2026-10-20T18:00:00.000Z"),
            ])
    }

    static func checkins() -> Def<CheckinsValue> {
        let evening = CheckinDef(raw: ["id": "evening", "name": "Evening", "trackers": [.string(uri)], "schedule": ["kind": "times", "count": 1]])
        return Def(
            name: "main", declaredIn: [.checkins],
            props: [
                typeKey(),
                prop("checkins", \.checkins, [evening]),
                prop("pausedUntil", \.pausedUntil, "2026-11-01T00:00:00.000Z"),
                prop("pauses", \.pauses, [PauseStretch(raw: ["start": "2026-10-10T08:00:00.000Z", "end": "2026-10-12T08:00:00.000Z"])]),
                prop("createdAt", \.createdAt, created),
                prop("updatedAt", \.updatedAt, updated),
            ])
    }

    static func occurrence() -> Def<CheckinOccurrenceValue> {
        Def(
            name: "main", declaredIn: [.checkin],
            props: [
                typeKey(),
                prop("checkin", \.checkin, "evening"),
                prop("date", \.date, "2026-10-20"),
                prop("n", \.n, 2),
                prop("answered", \.answered, [uri]),
                prop("skipped", \.skipped, [other]),
                prop("entries", \.entries, ["at://did:plc:abc/to.atpota.tracker.entry/3kent"]),
                prop("startedAt", \.startedAt, "2026-10-20T20:20:00.000Z"),
                prop("finishedAt", \.finishedAt, "2026-10-20T20:24:00.000Z"),
                prop("createdAt", \.createdAt, "2026-10-20T20:20:00.000Z"),
                prop("updatedAt", \.updatedAt, "2026-10-20T20:24:00.000Z"),
            ])
    }

    /// The 18 record lenses: one for the six tracker collections, and one
    /// for each of the other 17.
    static func records() -> [any LensTable] {
        [
            tracker(), entry(), folder(), challenge(), participant(), comment(), follow(), like(), block(), dashboard(), widget(),
            preferences(), progress(), referral(), profile(), timer(), checkins(), occurrence(),
        ]
    }

    // MARK: The defs whose lenses sit with the record lenses

    static func template() -> Def<ChallengeTemplate> {
        Def(
            name: "template", declaredIn: [.challenge],
            props: [
                choice("inputMethod", \.inputMethod, .rating),
                prop("unit", \.unit, "km"),
                prop("scale", \.scale, 1),
                prop("rating", \.rating, RatingDef(raw: ["min": 1, "max": 5])),
                prop("vocabulary", \.vocabulary, ["Sow", "Weed"]),
                prop("categories", \.categories, ["Writing", "Reading"]),
                prop("fields", \.fields, [FieldDef(raw: ["key": "reps", "label": "Reps", "type": "number"])]),
                prop("rollups", \.rollups, [RollupDef(raw: ["key": "volume", "expr": "reps * weight"])]),
                prop("milestones", \.milestones, [Milestone(raw: ["id": "3km", "title": "Order the tiles", "done": false])]),
                prop("icon", \.icon, "🏃"),
            ],
            offLexicon: ["icon"],
            defaults: ["scale": .int(ChallengeTemplate().effectiveScale)])
    }

    static func config() -> Def<WidgetConfig> {
        Def(
            name: "config", declaredIn: [.dashboardWidget],
            props: [
                prop("rangeDays", \.rangeDays, 90),
                choice("period", \.period, .month),
                choice("aggregation", \.aggregation, .mean),
                choice("stat", \.stat, .best),
                prop("showGoal", \.showGoal, true),
                prop("color", \.color, "kraft"),
                choice("basis", \.basis, .rollup),
                prop("fieldKey", \.fieldKey, "volume"),
            ],
            offLexicon: ["basis", "fieldKey"])
    }

    static func quickLog() -> Def<QuickLogLayout> {
        let square = QuickLogTrackerItem(raw: ["type": "tracker", "uri": .string(uri), "size": "square", "tap": "done"])
        let folder = QuickLogFolderItem(raw: ["type": "folder", "id": "3kf", "name": "AM", "items": [["type": "tracker", "uri": .string(other), "size": "full"]]])
        return Def(
            name: "quickLog", declaredIn: [.preferences],
            props: [
                prop("items", \.items, [.tracker(square), .folder(folder)]),
                prop("removed", \.removed, ["at://did:plc:abc/to.atpota.tracker.list/3kghi"]),
            ])
    }

    static func trackerItem() -> Def<QuickLogTrackerItem> {
        Def(
            name: "trackerItem", declaredIn: [.preferences],
            props: [
                prop("type", \.type, QuickLogTrackerItem.wireType),
                prop("uri", \.uri, uri),
                choice("size", \.size, .square),
                prop("tap", \.tap, "done"),
                prop("presetId", \.legacyPresetId, "3kp"),
            ],
            offLexicon: ["type", "presetId"],
            defaults: ["size": QuickLogTrackerItem().effectiveSize.json])
    }

    static func folderItem() -> Def<QuickLogFolderItem> {
        Def(
            name: "folderItem", declaredIn: [.preferences],
            props: [
                prop("type", \.type, QuickLogFolderItem.wireType),
                prop("id", \.id, "3kf"),
                prop("name", \.name, "AM"),
                prop("icon", \.icon, "☀️"),
                prop("items", \.items, [QuickLogTrackerItem(raw: ["type": "tracker", "uri": .string(uri), "size": "square"])]),
            ],
            offLexicon: ["type"])
    }

    static func checkinDef() -> Def<CheckinDef> {
        Def(
            name: "checkin", declaredIn: [.checkins],
            props: [
                prop("id", \.id, "evening"),
                prop("name", \.name, "Evening"),
                prop("trackers", \.trackers, [uri, other]),
                prop("schedule", \.schedule, CheckinSchedule(raw: ["kind": "times", "count": 2, "days": [1, 2, 3, 4, 5]])),
                prop("paused", \.paused, true),
                prop("pauses", \.pauses, [PauseStretch(raw: ["start": "2026-10-10T08:00:00.000Z"])]),
            ],
            defaults: ["paused": .bool(CheckinDef().effectivePaused)])
    }

    static func pause() -> Def<PauseStretch> {
        Def(
            name: "pause", declaredIn: [.checkins],
            props: [
                prop("start", \.start, "2026-10-10T08:00:00.000Z"),
                prop("end", \.end, "2026-10-12T08:00:00.000Z"),
            ])
    }

    static func schedule() -> Def<CheckinSchedule> {
        Def(
            name: "schedule", declaredIn: [.checkins],
            props: [
                choice("kind", \.kind, .random),
                prop("count", \.count, 3),
                choice("period", \.period, .week),
                prop("days", \.days, [1, 3, 5]),
            ],
            defaults: [
                "kind": CheckinSchedule().effectiveKind.json, "count": .int(CheckinSchedule().effectiveCount),
                "period": CheckinSchedule().effectivePeriod.json,
            ],
            // The lexicon requires a kind and gives no default: reading
            // none as `anytime` is the web's.
            websOwnDefaults: ["kind"])
    }

    /// The eight defs of the lexicons that `DefLensTests` leaves to this
    /// suite.
    static func defs() -> [any LensTable] {
        [template(), config(), quickLog(), trackerItem(), folderItem(), checkinDef(), pause(), schedule()]
    }

    // MARK: Finding a lens's table

    /// The table of the record lens for a collection.
    static func table(of collection: TrackerCollection) throws -> any LensTable {
        try #require(records().first { $0.collections.contains(collection) }, "no record lens is listed for \(collection.nsid)")
    }

    /// The table of the lens for a def of the lexicons (`goal` for
    /// `#goal`), here or in `DefLensTests`.
    static func table(ofDef name: String) throws -> any LensTable {
        let all = DefLensTests.all().compactMap { $0 as? any LensTable } + defs()
        return try #require(all.first { $0.name == name }, "no lens is listed for #\(name)")
    }

    /// The table of `BlobRef`: a blob is a type of the lexicon language,
    /// with no def to find it by.
    static func blobTable() -> any LensTable {
        DefLensTests.blobRef()
    }

    /// Checks a record's value, or an object inside one, at every depth:
    /// the lens for it has an accessor for every key it holds, and each
    /// accessor reads what is held. The lexicon says which lens an object
    /// inside is read by (a `ref`, a list of them, a blob).
    ///
    /// `besides` names keys to pass over, by lexicon and def
    /// (`entry#main`): ones a fixture holds that no lens should read.
    ///
    /// Returns how many objects were checked.
    @discardableResult
    static func checkDeep(
        _ held: JSONObject, def: String = "main", of lexicon: LexiconFiles.Lexicon, at path: String, besides: [String: Set<String>] = [:]
    ) throws -> Int {
        let lens: any LensTable
        if def == "main" {
            lens = try Self.table(of: try #require(TrackerCollection(nsid: lexicon.id), "\(lexicon.id) is no collection"))
        } else {
            lens = try Self.table(ofDef: def)
        }
        lens.checkHolds(held, at: path, besides: besides["\(lexicon.name)#\(def)"] ?? [])
        var seen = 1
        let properties = lexicon.properties(of: def)

        func walk(_ value: JSONValue, _ schema: JSONObject, _ path: String) throws {
            switch schema["type"]?.stringValue {
            case "ref":
                guard let object = value.objectValue, let ref = schema["ref"]?.stringValue else { return }
                seen += try checkDeep(object, def: String(ref.dropFirst()), of: lexicon, at: path, besides: besides)
            case "union":
                // The one union of the lexicons: a Quick Log item, told
                // apart on the wire by `type` (01 §2.11).
                #expect(schema["refs"] == ["#trackerItem", "#folderItem"], "\(path): a union this walk does not know")
                guard let object = value.objectValue else { return }
                seen += try checkDeep(object, def: object["type"] == "folder" ? "folderItem" : "trackerItem", of: lexicon, at: path, besides: besides)
            case "array":
                guard let items = value.arrayValue, let item = schema["items"]?.objectValue else { return }
                for (index, element) in items.enumerated() {
                    try walk(element, item, "\(path)[\(index)]")
                }
            case "blob":
                // `ref` has no accessor of its own: the lens reads the CID
                // out of it.
                guard let object = value.objectValue else { return }
                blobTable().checkHolds(object, at: path, besides: ["ref"])
                #expect(BlobRef(raw: object).cid != nil, "\(path): a blob with no CID")
                seen += 1
            default:
                break
            }
        }

        for (key, value) in held.sorted(by: { $0.key < $1.key }) {
            if let schema = properties[key]?.objectValue {
                try walk(value, schema, "\(path).\(key)")
            } else if key == "share", let object = value.objectValue {
                // Beyond its lexicon on a number, a list and a dataset,
                // and `#share` all the same (01 §2.10).
                try Self.table(ofDef: "share").checkHolds(object, at: "\(path).share")
                seen += 1
            }
        }
        return seen
    }

    /// The keys a lexicon declares that `held` lacks, as paths, in the
    /// record and in every object inside it that the lexicon gives a def
    /// (a list has to hold at least one item, and a union one of each
    /// kind, in the union's order). Empty for a whole record.
    static func missingKeys(in held: JSONObject, def: String = "main", of lexicon: LexiconFiles.Lexicon, at path: String = "") -> [String] {
        var missing: [String] = []

        func inside(_ value: JSONValue, _ ref: String?, _ path: String) {
            guard let ref, let object = value.objectValue else {
                missing.append("\(path) (no object)")
                return
            }
            missing += missingKeys(in: object, def: String(ref.dropFirst()), of: lexicon, at: path)
        }

        func walk(_ value: JSONValue, _ schema: JSONObject, _ path: String) {
            switch schema["type"]?.stringValue {
            case "ref":
                inside(value, schema["ref"]?.stringValue, path)
            case "array":
                guard let item = schema["items"]?.objectValue else { return }
                guard let items = value.arrayValue, !items.isEmpty else {
                    missing.append("\(path) (no items)")
                    return
                }
                if item["type"] == "union" {
                    let refs = (item["refs"]?.arrayValue ?? []).compactMap(\.stringValue)
                    if items.count != refs.count { missing.append("\(path) (not one of each kind)") }
                    for (index, (element, ref)) in zip(items, refs).enumerated() {
                        inside(element, ref, "\(path)[\(index)]")
                    }
                } else {
                    for (index, element) in items.enumerated() {
                        walk(element, item, "\(path)[\(index)]")
                    }
                }
            default:
                break
            }
        }

        for (key, schema) in lexicon.properties(of: def).sorted(by: { $0.key < $1.key }) {
            guard let value = held[key] else {
                missing.append("\(path).\(key)")
                continue
            }
            if let schema = schema.objectValue { walk(value, schema, "\(path).\(key)") }
        }
        return missing
    }

    // MARK: The tests: every lens against its table and its lexicon

    /// Every property of every record lens: nil (or its fallback) for a
    /// missing key, its value for a value of its kind, nil for any other
    /// kind with the value left where it is; a setter writes its own key
    /// and nil removes it; keys the lens does not know stay.
    @Test func everyPropertyReadsAndWritesItsOwnKey() throws {
        let records = Self.records()
        let defs = Self.defs()
        #expect(records.count == 18 && defs.count == 8)
        for lens in records + defs {
            try lens.checkReadsAndWrites()
        }
    }

    /// Every record lens against `lexicons/*.json`: an accessor for each
    /// property its lexicon declares and for no other key but the ones the
    /// web writes beyond it, a sample of the kind each is declared as, and
    /// the lexicon's own defaults. Between them the 18 lenses read all 23
    /// collections.
    @Test(.lexicons) func everyRecordLensIsItsLexicon() throws {
        let lexicons = try LexiconFiles.all()
        let records = Self.records()
        for lens in records {
            try lens.checkAgainstMain(lexicons)
        }
        let read = records.flatMap(\.collections)
        #expect(read.count == Set(read).count, "a collection has two record lenses")
        #expect(Set(read) == Set(TrackerCollection.allCases))
    }

    /// The eight defs this suite has, each against its def in the lexicons
    /// as `DefLensTests` checks the other nineteen.
    @Test(.lexicons) func everyDefOfTheRecordLensesIsItsLexiconDef() throws {
        let lexicons = try LexiconFiles.all()
        let defs = Self.defs()
        for lens in defs {
            lens.checkAgainst(lexicons)
        }
        #expect(Set(defs.compactMap(\.name)) == DefLensTests.defsOfTheRecordLenses)
    }

    /// The tracker lens serves six lexicons with six sets of defaults:
    /// what it reads for a missing key is each lexicon's own.
    @Test(.lexicons) func aTrackersDefaultsAreItsLexicons() throws {
        let lexicons = try LexiconFiles.all()
        let empty = TrackerValue()
        for substrate in Substrate.order {
            let lexicon = try LexiconFiles.lexicon(of: substrate.collection, in: lexicons)
            var declared: JSONObject = [:]
            for (key, schema) in lexicon.properties(of: "main") {
                if let value = schema.objectValue?["default"] { declared[key] = value }
            }
            var read: JSONObject = ["visibility": empty.effectiveVisibility.json]
            if let method = empty.effectiveInputMethod(substrate) { read["inputMethod"] = method.json }
            if substrate == .number { read["scale"] = .int(empty.effectiveScale) }
            if substrate == .game {
                read["format"] = empty.effectiveFormat.json
                read["entryMode"] = empty.effectiveEntryMode.json
            }
            #expect(read == declared, "\(substrate)")
            // 01 §4.7: `Kinds.allowedKeys` is what each lexicon declares, and `$type`.
            #expect(Kinds.allowedKeys[substrate] == Set(lexicon.properties(of: "main").keys).union(["$type"]), "\(substrate)")
        }
        #expect(Set(Kinds.allowedKeys.keys) == Set(Substrate.allCases))
        // No lexicon declares `engagement`'s default, or a game's result
        // mode: both are the web's readings.
        #expect(empty.effectiveEngagement == .everyone)
        #expect(empty.effectiveResultMode == .derived)
    }

    // MARK: The web's own records

    /// 01 §2.10: what the web writes beyond the lexicons is what the
    /// tables list as beyond them, at the top of a record and inside it.
    @Test func whatTheWebWritesBeyondTheLexicons() throws {
        let web = try JSRecordsFixture.load()
        #expect(web.records.count == 23)
        var nested: [String: Set<String>] = [:]
        for whole in web.records {
            let collection = try #require(TrackerCollection(nsid: whole.id))
            let table = try Self.table(of: collection)
            let top = Set(whole.beyond.filter { !$0.contains(".") })
            for key in top {
                #expect(whole.record[key] != nil, "\(whole.id) has no \(key)")
            }
            if collection.substrate == nil {
                #expect(top == table.offLexicon, "\(whole.id)")
            } else {
                // `share` is beyond three tracker lexicons and declared by
                // the other three; `health` is this app's own.
                #expect(top.isSubset(of: ["share"]), "\(whole.id)")
                #expect(table.offLexicon == ["health"])
            }
            for path in whole.beyond where path.contains(".") {
                let parts = path.split(separator: ".").map(String.init)
                nested[parts[parts.count - 2], default: []].insert(parts[parts.count - 1])
            }
        }
        // `quickLog.items.type` and `quickLog.items.items.type`: the two kinds of item.
        #expect(nested == ["share": ["trigger"], "template": ["icon"], "config": ["basis", "fieldKey"], "items": ["type"]])
        #expect(try Self.table(ofDef: "share").offLexicon == ["trigger"])
        #expect(Self.template().offLexicon == ["icon"])
        #expect(Self.config().offLexicon == ["basis", "fieldKey"])
        // `presetId` is read from older records and written by nothing.
        #expect(Self.trackerItem().offLexicon == ["type", "presetId"])
        #expect(Self.folderItem().offLexicon == ["type"])
    }

    /// Every record of the web's own sample accounts (the preview account
    /// in every variant and in its two spaces, and the check-tracker-models
    /// fixture), at every depth: the lens has an accessor for each key the
    /// record holds, and reads what is held. So nothing in a record shaped
    /// as the web shapes it is out of a lens's reach, or read as another
    /// kind.
    @Test(.lexicons) func everyRecordOfTheWebsSampleAccounts() throws {
        let lexicons = try LexiconFiles.all()
        var objects = 0
        var perCollection: [TrackerCollection: Int] = [:]
        for (place, record, fixturesOwn) in try Self.sampleRecords() {
            let collection = try #require(record.trackerCollection, "\(place) is of \(record.collection)")
            let lexicon = try LexiconFiles.lexicon(of: collection, in: lexicons)
            objects += try Self.checkDeep(record.value, of: lexicon, at: place, besides: fixturesOwn)
            perCollection[collection, default: 0] += 1
        }
        #expect(objects > 8000)
        // Five collections have no record in any of the fixtures.
        let missing = Set(TrackerCollection.allCases).subtracting(perCollection.keys)
        #expect(missing.isSubset(of: [.comment, .like, .referral, .timer]), "\(missing)")
    }

    /// The records of the preview fixtures and of `models-fixture.json`,
    /// each with where it was found, and with the keys its fixture holds
    /// that no writer of the web's puts in a record and no lens reads
    /// (`checkDeep`'s `besides`). The fixtures are written by hand, and
    /// three such keys are in them.
    static func sampleRecords() throws -> [(String, RepoRecord, [String: Set<String>])] {
        func fixture(_ name: String) throws -> JSONObject {
            let url = try #require(Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"), "\(name).json")
            return try #require(try TrackerJSON.decode(Data(contentsOf: url)).objectValue)
        }
        let slices: [(String, TrackerCollection?)] = [
            ("trackers", nil), ("folders", .folder), ("challenges", .challenge), ("participations", .challengeParticipant),
            ("follows", .follow), ("likes", .like), ("blocks", .block), ("dashboards", .dashboard), ("widgets", .dashboardWidget),
            ("checkinRecords", .checkin), ("preferences", .preferences), ("progress", .progress), ("referral", .referral),
            ("profile", .profile), ("checkins", .checkins),
        ]
        var found: [(String, RepoRecord, [String: Set<String>])] = []
        let files = [
            "preview-utc-2026-10-18T2020", "preview-london-2026-10-18T0900", "preview-london-2026-10-18T1400",
            "preview-london-2026-10-18T2020", "preview-london-2026-10-18T2040", "preview-london-2026-10-18T2114",
        ]
        for file in files {
            let variants = try #require(try fixture(file)["variants"]?.objectValue)
            for (variant, held) in variants.sorted(by: { $0.key < $1.key }) {
                let did = try #require(held.objectValue?["did"]?.stringValue)
                let snapshot = try #require(held.objectValue?["snapshot"]?.objectValue)
                var lists: [(String, String?, [JSONValue])] = []
                for (slice, collection) in slices {
                    switch snapshot[slice] {
                    case .array(let records)?: lists.append((slice, collection?.nsid, records))
                    case .object?: lists.append((slice, collection?.nsid, [snapshot[slice] ?? .null]))
                    default: break
                    }
                }
                for (trackerUri, entries) in (snapshot["entriesByTracker"]?.objectValue ?? [:]).sorted(by: { $0.key < $1.key }) {
                    lists.append(("entriesByTracker[\(trackerUri)]", TrackerCollection.entry.nsid, entries.arrayValue ?? []))
                }
                for (slice, collection, records) in lists {
                    for (position, item) in records.enumerated() {
                        let place = "\(file) \(variant).\(slice)[\(position)]"
                        let envelope = try #require(item.objectValue, "\(place)")
                        found.append((place, try RepoRecord(persisted: envelope, defaultCollection: collection ?? "the.default", did: did), [:]))
                    }
                }
            }
        }
        // The space records stamp `updatedAt` on an entry, which has none
        // (01 §3.8), and put a `color` in a template, which is no template
        // key.
        let spacesOwn: [String: Set<String>] = ["entry#main": ["updatedAt"], "challenge#template": ["color"]]
        let repos = try #require(try fixture("preview-space-london-2026-10-18T2020")["space"]?.objectValue?["repos"]?.objectValue)
        for (space, authors) in repos.sorted(by: { $0.key < $1.key }) {
            for (author, held) in (authors.objectValue ?? [:]).sorted(by: { $0.key < $1.key }) {
                for (collection, records) in (held.objectValue ?? [:]).sorted(by: { $0.key < $1.key }) {
                    for (position, item) in (records.arrayValue ?? []).enumerated() {
                        var envelope = try #require(item.objectValue)
                        envelope["space"] = .string(space)
                        let record = try RepoRecord(persisted: envelope, defaultCollection: collection, did: author)
                        found.append(("\(space) \(author) \(collection)[\(position)]", record, spacesOwn))
                    }
                }
            }
        }
        // check-tracker-models' sixteen trackers, a game among them, with
        // entries held as the JS holds an optimistic one: `{ rkey, value }`.
        let models = try fixture("models-fixture")
        let did = "did:plc:test"
        for (position, item) in (models["trackers"]?.arrayValue ?? []).enumerated() {
            found.append(("models-fixture trackers[\(position)]", try RepoRecord(persisted: try #require(item.objectValue), defaultCollection: "the.default", did: did), [:]))
        }
        for (trackerUri, entries) in (models["entriesByTracker"]?.objectValue ?? [:]).sorted(by: { $0.key < $1.key }) {
            for (position, item) in (entries.arrayValue ?? []).enumerated() {
                // The match in play carries its `rkey` inside its value too.
                let record = try RepoRecord(persisted: try #require(item.objectValue), defaultCollection: TrackerCollection.entry.nsid, did: did)
                found.append(("models-fixture entriesByTracker[\(trackerUri)][\(position)]", record, ["entry#main": ["rkey"]]))
            }
        }
        return found
    }

    /// What `charts.js#widgetConfig` writes for every kind of chart, of a
    /// plain tracker and of a dataset's rows, field and rollup: every key
    /// is one the lens reads, as written.
    @Test func aChartsConfigAsTheWebWritesIt() throws {
        let web = try JSRecordsFixture.load()
        #expect(web.widgetConfigs.count >= 30)
        let table = Self.config()
        var keys = Set<String>()
        for row in web.widgetConfigs {
            table.checkHolds(row.config, at: "widgetConfig(\(row.args))")
            keys.formUnion(row.config.keys)
            let config = WidgetConfig(raw: row.config)
            if row.args["isDataset"] == true, row.args["type"] != "distribution" {
                let source = try #require(row.args["source"]?.stringValue)
                #expect(config.basis?.rawValue == source.split(separator: ":").first.map(String.init), "\(row.args)")
                #expect(config.fieldKey == source.split(separator: ":").dropFirst().first.map(String.init), "\(row.args)")
            } else {
                #expect(config.basis == nil && config.fieldKey == nil, "\(row.args)")
            }
        }
        // The editor never writes a colour; the lexicon declares one.
        #expect(keys == table.keys.subtracting(["color"]))

        // 01 §2.10: a chart's type the lexicon does not list.
        var widget = DashboardWidgetValue(raw: ["type": "distribution"])
        #expect(widget.type == .distribution)
        widget.type = .heatmap
        #expect(widget.raw == ["type": "heatmap"])
        #expect(DashboardWidgetValue(raw: ["type": "pie"]).type == nil)
    }

    /// `challenge.js#buildTemplate` of a tracker: its template keys, and
    /// its icon when it has one.
    @Test func aTemplateLiftedOffATracker() throws {
        let web = try JSRecordsFixture.load()
        #expect(ChallengeTemplate.templateKeys == web.templateKeys)
        #expect(Set(Self.template().keys) == Set(web.templateKeys).union(["icon"]))
        #expect(web.templates.count >= 7)
        for row in web.templates {
            Self.template().checkHolds(row.template, at: "buildTemplate(\(row.value))")
            #expect(Set(row.template.keys).isSubset(of: Set(ChallengeTemplate.templateKeys).union(["icon"])))
            // The keys copied are the tracker's own, as the tracker lens reads them.
            let tracker = TrackerValue(raw: row.value)
            let template = ChallengeTemplate(raw: row.template)
            #expect(template.inputMethod == tracker.inputMethod && template.unit == tracker.unit && template.scale == tracker.scale)
            #expect(template.rating == tracker.rating && template.vocabulary == tracker.vocabulary && template.categories == tracker.categories)
            #expect(template.fields == tracker.fields && template.rollups == tracker.rollups && template.milestones == tracker.milestones)
            #expect(template.icon == tracker.icon.flatMap { $0.isEmpty ? nil : $0 })
        }
        #expect(web.templates.contains { $0.template["icon"] != nil } && web.templates.contains { $0.template["icon"] == nil })
        #expect(ChallengeTemplate(raw: ["scale": "2"]).effectiveScale == 0)
        #expect(ChallengeTemplate(raw: ["scale": 9]).effectiveScale == 6)
    }

    // MARK: Readings, against the web's own

    /// `engagement.js#effectiveEngagement`: the tracker's own mode, or
    /// everyone.
    @Test func whoCanLikeAndReply() throws {
        let rows = try JSRecordsFixture.load().engagement
        #expect(rows.count >= 20)
        #expect(Set(rows.map(\.mode)) == Set(Engagement.allCases.map(\.rawValue)))
        for row in rows {
            let tracker = TrackerValue(raw: row.value)
            #expect(tracker.effectiveEngagement.rawValue == row.mode, "\(row.value)")
            #expect(tracker.raw == row.value)
        }
    }

    /// `game.js#resultModeOf`: the tracker's own mode, else derived for a
    /// versus game and none for a solo one. Where the record holds
    /// something that is none of the three modes, the JS hands it on and
    /// the lens reads the format's.
    @Test func whereAMatchsResultComesFrom() throws {
        let web = try JSRecordsFixture.load()
        #expect(web.resultMode.count >= 50 && web.resultModeCoerced.count >= 50)
        #expect(Set(web.resultMode.map(\.mode)) == Set(GameResultMode.allCases.map(\.rawValue)))
        for row in web.resultMode {
            #expect(TrackerValue(raw: row.value).effectiveResultMode.rawValue == row.mode, "\(row.value)")
        }
        for row in web.resultModeCoerced {
            let game = TrackerValue(raw: row.value)
            #expect(game.resultMode == nil, "\(row.value)")
            #expect(row.js == row.value["resultMode"], "\(row.value)")
            #expect(game.effectiveResultMode == (row.value["format"] == "solo" ? GameResultMode.none : GameResultMode.derived), "\(row.value)")
        }
        // A missing mode is not the mode `none` (00 §6.4 pitfall 2).
        #expect(TrackerValue(raw: ["format": "versus"]).effectiveResultMode != GameResultMode.none)
        #expect(TrackerValue(raw: ["resultMode": "none"]).effectiveResultMode == GameResultMode.none)
        #expect(TrackerValue(raw: ["format": "solo"]).effectiveFormat == .solo)
        #expect(TrackerValue(raw: ["format": "duel", "entryMode": "x01"]).effectiveFormat == .versus)
        #expect(TrackerValue(raw: ["format": "duel", "entryMode": "x01"]).effectiveEntryMode == .generic)
        #expect(TrackerValue(raw: ["entryMode": "cricket"]).effectiveEntryMode == .cricket)
    }

    /// `checkin.js#normalizeSchedule`: an unknown kind is `anytime`, the
    /// count is held to 1...24, an unknown period is `day`; and `days`
    /// reads the whole numbers of the list.
    @Test func aScheduleAsTheWebReadsIt() throws {
        let rows = try JSRecordsFixture.load().schedules
        #expect(rows.count >= 60)
        #expect(Set(rows.map(\.kind)) == Set(ScheduleKind.allCases.map(\.rawValue)))
        #expect(Set(rows.map(\.period)) == Set(SchedulePeriod.allCases.map(\.rawValue)))
        #expect(Set(rows.map(\.count)).isSuperset(of: [1, 2, 23, 24]))
        for row in rows {
            // What is not an object is no schedule: the setup reads none.
            let schedule = row.schedule.flatMap { CheckinSchedule(json: $0) } ?? CheckinSchedule()
            let held = row.schedule.map { "\($0)" } ?? "undefined"
            #expect(schedule.effectiveKind.rawValue == row.kind, "\(held)")
            #expect(schedule.effectiveCount == row.count, "\(held)")
            #expect(schedule.effectivePeriod.rawValue == row.period, "\(held)")
            // The JS keeps the ISO weekdays of the list, each once, in order.
            #expect(Set((schedule.days ?? []).filter { (1...7).contains($0) }).sorted() == row.days, "\(held)")
        }

        // A kind this app does not know stays, and `kindRaw` has it.
        var later = CheckinSchedule(raw: ["kind": "hourly", "count": 3, "future": true])
        #expect(later.kind == nil && later.kindRaw == "hourly" && later.effectiveKind == .anytime)
        #expect(later.raw == ["kind": "hourly", "count": 3, "future": true])
        later.kindRaw = "fortnightly"
        #expect(later.raw["kind"] == "fortnightly")
        later.kind = .count
        #expect(later.kindRaw == "count" && later.raw == ["kind": "count", "count": 3, "future": true])
        later.kindRaw = nil
        #expect(!later.has("kind") && later.effectiveKind == .anytime)
        #expect(CheckinSchedule(raw: ["kind": 5]).kindRaw == nil)

        // `paused === true`.
        #expect(CheckinDef(raw: ["paused": true]).effectivePaused)
        for value in [false, 1, "true", .null] as [JSONValue] {
            #expect(!CheckinDef(raw: ["paused": value]).effectivePaused, "\(value)")
        }
        #expect(!CheckinDef().effectivePaused)
    }

    /// The preferences record as the web reads it: `defaultVisibilityOf`,
    /// `engagementOf` and `showStreakOf` (youSettings.js), and the theme,
    /// haptics and posting as the app's own code reads them.
    @Test func preferencesAsTheWebReadsThem() throws {
        let rows = try JSRecordsFixture.load().preferences
        #expect(rows.count >= 100)
        for row in rows {
            let preferences = PreferencesValue(raw: row.value)
            #expect(preferences.effectiveDefaultVisibility.rawValue == row.defaultVisibility, "\(row.value)")
            #expect(preferences.effectiveDefaultEngagement.rawValue == row.defaultEngagement, "\(row.value)")
            #expect(preferences.effectiveShowStreak == row.showStreak, "\(row.value)")
            #expect(preferences.effectiveHaptics == row.haptics, "\(row.value)")
            #expect(preferences.effectiveAutoShareEnabled == row.autoShare, "\(row.value)")
            #expect(preferences.effectiveTheme.rawValue == row.theme, "\(row.value)")
            #expect(preferences.raw == row.value)
        }
        // Each reading has rows on both sides.
        #expect(Set(rows.map(\.defaultVisibility)) == ["public", "unlisted"])
        #expect(Set(rows.map(\.defaultEngagement)) == Set(Engagement.allCases.map(\.rawValue)))
        #expect(Set(rows.map(\.theme)) == Set(ThemePreference.allCases.map(\.rawValue)))
        for flag in [\JSRecordsFixture.PreferencesRow.showStreak, \.haptics, \.autoShare] {
            #expect(Set(rows.map { $0[keyPath: flag] }) == [true, false])
        }
        // The three no setting reads (D-12): the lexicon's defaults.
        let odd = PreferencesValue(raw: ["hand": "both", "scheme": "sepia", "uiStyle": 5])
        #expect(odd.effectiveHand == .right && odd.effectiveScheme == .sky && odd.effectiveUIStyle == .default)
        let set = PreferencesValue(raw: ["hand": "left", "scheme": "aurora", "uiStyle": "anisota"])
        #expect(set.effectiveHand == .left && set.effectiveScheme == .aurora && set.effectiveUIStyle == .anisota)
        // A tab this app does not know is left out of the typed list.
        #expect(PreferencesValue(raw: ["navOrder": ["feed", "store", 5, "profile"]]).navOrder == [.feed, .profile])
    }

    /// `ev.trackerKind || 'number'` (feedItem.js): an entry that does not
    /// say its tracker's substrate is a number entry.
    @Test func anEntrysSubstrate() throws {
        let web = try JSRecordsFixture.load()
        #expect(Set(web.entrySubstrate.map(\.substrate)) == Set(Substrate.allCases.map(\.rawValue)))
        for row in web.entrySubstrate {
            #expect(EntryValue(raw: row.value).substrateOrNumber.rawValue == row.substrate, "\(row.value)")
        }
        // A truthy value that is no substrate: the JS hands it on, and
        // here it is a number entry.
        #expect(web.entrySubstrateCoerced.count >= 10)
        for row in web.entrySubstrateCoerced {
            let entry = EntryValue(raw: row.value)
            #expect(entry.trackerKind == nil && entry.substrateOrNumber == .number, "\(row.value)")
        }
    }

    // MARK: The Quick Log

    /// One item of the layout, in the shape `normalizeQuickLog` gives it.
    private static func normalized(_ item: QuickLogTrackerItem) -> JSONValue {
        var out: JSONObject = ["type": "tracker", "uri": .string(item.uri ?? ""), "size": item.effectiveSize.json]
        if let tap = item.effectiveTap { out["tap"] = .string(tap) }
        return .object(out)
    }

    private static func normalized(_ item: QuickLogItem) -> JSONValue {
        switch item {
        case .tracker(let tracker):
            return normalized(tracker)
        case .folder(let folder):
            var out: JSONObject = ["type": "folder", "items": .array((folder.items ?? []).map(normalized))]
            out["id"] = folder.id.map(JSONValue.string)
            out["name"] = folder.name.map(JSONValue.string)
            out["icon"] = folder.icon.map(JSONValue.string)
            return .object(out)
        }
    }

    /// `quicklog.js#normalizeQuickLog`: the typed `items` are the items
    /// the web keeps, of the kind it reads each as, with its size and its
    /// tap; `removed` keeps its strings. The raw layout is untouched.
    @Test func theQuickLogAsTheWebReadsIt() throws {
        let web = try JSRecordsFixture.load()
        #expect(web.quickLog.count >= 10)
        var trackers = 0, folders = 0, taps = 0
        for row in web.quickLog {
            let layout = try #require(QuickLogLayout(json: row.stored), "\(row.stored)")
            let items = layout.items ?? []
            #expect(items.map(Self.normalized) == row.items, "\(row.stored)")
            #expect((layout.removed ?? []).map(JSONValue.string) == row.removed, "\(row.stored)")
            #expect(layout.json == row.stored)
            for item in items {
                switch item {
                case .tracker(let tracker):
                    trackers += 1
                    taps += tracker.effectiveTap == nil ? 0 : 1
                case .folder(let folder):
                    folders += 1
                    #expect(folder.type == QuickLogFolderItem.wireType)
                }
                // An item is written back as it was read.
                #expect(QuickLogItem(json: item.json) == item)
            }
        }
        #expect(trackers >= 20 && folders >= 5 && taps >= 5)

        // A layout that is not an object has nothing in it.
        for row in web.quickLogWholes {
            #expect(row.items.isEmpty && row.removed.isEmpty)
            #expect(QuickLogLayout(json: row.stored) == nil, "\(row.stored)")
            #expect(PreferencesValue(raw: ["quickLog": row.stored]).quickLog == nil, "\(row.stored)")
        }

        // A tap that is not a string: the JS keeps the value, which names
        // no action, and the lens reads none.
        #expect(!web.quickLogCoerced.isEmpty)
        for row in web.quickLogCoerced {
            let items = try #require(QuickLogLayout(json: row.stored)?.items)
            #expect(items.count == row.items.count)
            for (item, js) in zip(items, row.items) {
                guard case .tracker(let tracker) = item else {
                    Issue.record("\(item) is not a tracker")
                    continue
                }
                #expect(js.objectValue?["tap"] != nil && js.objectValue?["tap"]?.stringValue == nil, "\(js)")
                #expect(tracker.effectiveTap == nil, "\(tracker.raw)")
                #expect(tracker.uri == js.objectValue?["uri"]?.stringValue)
            }
        }
    }

    /// The parts of a Quick Log item the fixture's rows do not reach.
    @Test func aQuickLogItem() {
        // What is no item.
        for value in [.null, 5, "at://a/b/c", [], [["uri": "at://a/b/c"]], [:], ["uri": 5], ["type": "tracker"], ["size": "square"]] as [JSONValue] {
            #expect(QuickLogItem(json: value) == nil, "\(value)")
            #expect(QuickLogTrackerItem(json: value) == nil, "\(value)")
        }
        // A folder needs nothing but its type, and a `uri` does not make it a tracker.
        guard case .folder(let bare)? = QuickLogItem(json: ["type": "folder"]) else {
            Issue.record("a folder with nothing in it is a folder")
            return
        }
        #expect(bare.id == nil && bare.name == nil && bare.icon == nil && bare.items == nil)
        if case .folder? = QuickLogItem(json: ["type": "folder", "uri": "at://a/b/c"]) {} else { Issue.record("a folder with a uri is a folder") }
        // `init(raw:)` takes any object: a lens over what is there.
        #expect(QuickLogTrackerItem(raw: ["size": "square"]).uri == nil)
        #expect(QuickLogTrackerItem(raw: ["size": "square"]).effectiveSize == .square)
        #expect(QuickLogTrackerItem().effectiveSize == .full)
        #expect(QuickLogTrackerItem(raw: ["size": "large"]).effectiveSize == .full)

        // The words on the wire.
        #expect(QuickLogTrackerItem.wireType == "tracker" && QuickLogFolderItem.wireType == "folder")
        var item = QuickLogTrackerItem()
        item.type = QuickLogTrackerItem.wireType
        item.uri = "at://a/b/c"
        item.size = .square
        item.tap = "done"
        #expect(item.raw == ["type": "tracker", "uri": "at://a/b/c", "size": "square", "tap": "done"])
        #expect(QuickLogItem.tracker(item).json == .object(item.raw))
        #expect(QuickLogItem(json: .object(item.raw)) == .tracker(item))

        // Writing the typed list drops what was no item, and keeps each
        // item's own keys.
        var layout = QuickLogLayout(raw: [
            "items": [["uri": "at://a/b/c", "future": 1], "junk", ["type": "folder", "id": "f", "items": [["uri": "at://d/e/f"], ["size": "full"]], "future": [1]]],
            "removed": ["at://x/y/z", 5],
            "future": true,
        ])
        #expect(layout.items?.count == 2)
        let read = layout.items
        layout.items = read
        layout.removed = layout.removed
        #expect(layout.raw == [
            "items": [["uri": "at://a/b/c", "future": 1], ["type": "folder", "id": "f", "items": [["uri": "at://d/e/f"], ["size": "full"]], "future": [1]]],
            "removed": ["at://x/y/z"],
            "future": true,
        ])
        // Inside a folder, the children are read as the top level's
        // trackers are: only those with a `uri`.
        guard case .folder(var folder)? = layout.items?.last else {
            Issue.record("the second item is a folder")
            return
        }
        #expect(folder.items?.map(\.uri) == ["at://d/e/f"])
        folder.items = folder.items
        #expect(folder.raw["items"] == [["uri": "at://d/e/f"]])
    }

    // MARK: A tracker

    @Test func aTrackersReadings() {
        // JS `!!value.archivedAt`.
        #expect(TrackerValue(raw: ["archivedAt": "2026-10-21T07:00:00.000Z"]).isArchived)
        #expect(!TrackerValue().isArchived)
        for (value, archived) in [("", false), (.null, false), (0, false), (false, false), (1, true), (true, true), ([], true)] as [(JSONValue, Bool)] {
            #expect(TrackerValue(raw: ["archivedAt": value]).isArchived == archived, "\(value)")
            #expect(FolderValue(raw: ["archivedAt": value]).isArchived == archived, "\(value)")
            #expect(DashboardValue(raw: ["archivedAt": value]).isArchived == archived, "\(value)")
        }

        // The input method: the record's own, else the one its lexicon gives.
        let empty = TrackerValue()
        #expect(Substrate.order.map { empty.effectiveInputMethod($0) } == [nil, .clock, nil, .form, .scorecard, nil])
        let counter = TrackerValue(raw: ["inputMethod": "counter"])
        #expect(Substrate.order.map { counter.effectiveInputMethod($0) } == Array(repeating: .counter, count: 6))
        // One enum for every substrate's methods (01 §2.11 item 3): a list
        // tracker cloned with `value` reads `.value`.
        #expect(TrackerValue(raw: ["inputMethod": "value"]).effectiveInputMethod(.list) == .value)
        #expect(TrackerValue(raw: ["inputMethod": "hologram"]).effectiveInputMethod(.time) == .clock)
        #expect(TrackerValue(raw: ["inputMethod": "timer"]).inputMethod == .timer)       // retired, still legal

        // The scale is `clampScale(v.scale)`.
        #expect(TrackerValue(raw: ["scale": 2]).effectiveScale == 2)
        #expect(TrackerValue(raw: ["scale": "2"]).effectiveScale == 0)
        #expect(TrackerValue(raw: ["scale": 2.9]).effectiveScale == 2)
        #expect(TrackerValue(raw: ["scale": 2.9]).scale == nil)
        #expect(TrackerValue(raw: ["scale": 9]).effectiveScale == 6)
        #expect(TrackerValue(raw: ["scale": -1]).effectiveScale == 0)
        #expect(empty.effectiveScale == 0)

        #expect(empty.effectiveVisibility == .unlisted)
        #expect(TrackerValue(raw: ["visibility": "public"]).effectiveVisibility == .public)
        #expect(TrackerValue(raw: ["visibility": "private"]).effectiveVisibility == .unlisted)
        #expect(empty.raw.isEmpty)                                    // a reading writes nothing
    }

    /// `milestonesRaw` is the list as it is held; `milestones` the steps
    /// that are objects (01 §3.9, §6.12's `stripLinkedDone` rows).
    @Test func aProjectsSteps() {
        let rows: JSONValue = [
            ["id": "a", "title": "A", "done": true, "doneAt": "X"],
            ["id": "b", "title": "B", "trackerUri": "U", "done": true, "doneAt": "Y", "order": 1],
            "junk",
            .null,
        ]
        var project = TrackerValue(raw: ["name": "Kitchen", "milestones": rows])
        #expect(project.milestonesRaw == rows.arrayValue)
        #expect(project.milestones?.map(\.id) == ["a", "b"])
        #expect(project.milestones?.map(\.isLinked) == [false, true])
        #expect(TrackerValue(raw: ["milestones": "none"]).milestonesRaw == nil)
        #expect(TrackerValue().milestonesRaw == nil && TrackerValue().milestones == nil)
        #expect(TrackerValue(raw: ["milestones": []]).milestonesRaw == [])
        // The typed setter writes the objects it read.
        project.milestones = project.milestones
        #expect(project.milestonesRaw?.count == 2)
    }

    @Test func stampingARecordsType() {
        var tracker = TrackerValue(raw: ["name": "Run", "$type": "something.else"])
        #expect(tracker.lexType == "something.else")
        for substrate in Substrate.order {
            tracker.stampType(substrate)
            #expect(tracker.lexType == substrate.collection.nsid)
            #expect(tracker.raw == ["name": "Run", "$type": .string("to.atpota.tracker.\(substrate.rawValue)")])
        }

        var entry = EntryValue(raw: ["value": 1])
        #expect(entry.lexType == nil)
        entry.stampType()
        #expect(entry.raw == ["value": 1, "$type": "to.atpota.tracker.entry"])
        var widget = DashboardWidgetValue()
        widget.stampType()
        #expect(widget.lexType == "to.atpota.tracker.dashboard.widget")
        // The two collections one letter apart.
        var setup = CheckinsValue()
        setup.stampType()
        var occurrence = CheckinOccurrenceValue()
        occurrence.stampType()
        #expect(setup.lexType == "to.atpota.tracker.checkins" && occurrence.lexType == "to.atpota.tracker.checkin")
        #expect(CheckinsValue.collection == .checkins && CheckinOccurrenceValue.collection == .checkin)
    }

    /// 00 C-8: the tracker's `health` object is reachable as it is held,
    /// stays through an edit of another key, and is no lexicon's.
    @Test func theHealthKey() {
        var tracker = TrackerValue(raw: ["name": "Steps", "health": .object(Self.health)])
        #expect(tracker.healthRaw == Self.health)
        tracker.name = "Steps a day"
        #expect(tracker.raw["health"] == .object(Self.health))
        #expect(tracker.merged(with: ["unit": "steps"]).healthRaw == Self.health)
        tracker.healthRaw = ["metric": "water", "direction": "both", "future": [1, .null]]
        #expect(tracker.raw["health"] == ["metric": "water", "direction": "both", "future": [1, .null]])
        tracker.healthRaw = nil
        #expect(!tracker.has("health"))
        #expect(tracker.raw == ["name": "Steps a day"])
        // Only an object is a link.
        #expect(TrackerValue(raw: ["health": "steps"]).healthRaw == nil)
        #expect(TrackerValue(raw: ["health": .null]).healthRaw == nil)
        #expect(TrackerValue().healthRaw == nil)
        for substrate in Substrate.order {
            #expect(Kinds.allowedKeys[substrate]?.contains("health") == false)
        }
    }

    // MARK: An entry

    /// 01 §3.7 (R15): what an entry holds goes by its substrate, and a
    /// dataset row has no `value` key at all.
    @Test func anEntrysValueGoesByItsSubstrate() {
        let tracker = Self.uri
        let number = EntryValue(raw: ["tracker": .string(tracker), "trackerKind": "number", "date": "2026-10-20", "value": 84, "visibility": "public"])
        #expect(number.hasValueKey && number.value == 84 && number.substrateOrNumber == .number)

        let off = EntryValue(raw: ["trackerKind": "number", "value": 0])        // a toggle that is off
        #expect(off.hasValueKey && off.value == 0)

        let session = EntryValue(raw: [
            "trackerKind": "time", "value": 2700, "choice": "Writing", "startedAt": "2026-10-20T18:00:00.000Z", "endedAt": "2026-10-20T18:45:00.000Z",
        ])
        #expect(session.value == 2700 && session.choice == "Writing" && session.substrateOrNumber == .time)

        let page = EntryValue(raw: ["trackerKind": "list", "value": 1, "note": "Planted tomatoes"])
        #expect(page.value == 1 && page.title == nil && page.images == nil)

        var row = EntryValue(raw: ["trackerKind": "dataset", "fields": [["key": "reps", "value": 10], ["key": "weight", "value": 625]]])
        #expect(!row.hasValueKey && row.value == nil)
        #expect(row.fields?.map(\.key) == ["reps", "weight"])
        // An edit of a row never brings a value in.
        row.note = "Felt strong"
        row.fields = (row.fields ?? []) + [FieldValue(raw: ["key": "lift", "choice": "Squat"])]
        #expect(!row.hasValueKey)
        #expect(row.raw.keys.sorted() == ["fields", "note", "trackerKind"])
        // And the key can be taken out again: nil removes, it does not write 0 or null.
        var page2 = page
        page2.value = nil
        #expect(!page2.hasValueKey && page2.raw == ["trackerKind": "list", "note": "Planted tomatoes"])
        // A `null` there is a key that is there.
        #expect(EntryValue(raw: ["value": .null]).hasValueKey)
        #expect(EntryValue(raw: ["value": .null]).value == nil)

        let match = EntryValue(raw: [
            "trackerKind": "game", "rounds": [], "startedAt": "2026-10-20T19:00:00.000Z", "opponent": "Sam",
        ])
        #expect(match.rounds == [] && match.endedAt == nil && match.result == nil && !match.hasValueKey)
        #expect(EntryValue(raw: ["result": "forfeit"]).result == nil)

        // No trackerKind: a number entry, to a reader.
        #expect(EntryValue(raw: ["value": 3]).substrateOrNumber == .number)
        #expect(EntryValue().effectiveVisibility == .unlisted)
        #expect(EntryValue(raw: ["visibility": "public"]).effectiveVisibility == .public)
        // A connection's entry.
        let auto = EntryValue(raw: ["value": 4, "auto": true, "backfill": true, "createdAt": "2026-10-20T12:00:00.000Z"])
        #expect(auto.auto == true && auto.backfill == true)
        #expect(EntryValue(raw: ["auto": 1]).auto == nil)
    }

    // MARK: The other records

    /// Where the lexicon's default is not `unlisted`: a challenge and a
    /// comment are public unless they say otherwise.
    @Test func whatIsPublicByDefault() {
        #expect(ChallengeValue().effectiveVisibility == .public)
        #expect(CommentValue().effectiveVisibility == .public)
        #expect(ChallengeValue(raw: ["visibility": "unlisted"]).effectiveVisibility == .unlisted)
        #expect(CommentValue(raw: ["visibility": "unlisted"]).effectiveVisibility == .unlisted)
        #expect(ChallengeValue(raw: ["visibility": "secret"]).effectiveVisibility == .public)
        #expect(FolderValue().effectiveVisibility == .unlisted && DashboardValue().effectiveVisibility == .unlisted)
        #expect(FolderValue(raw: ["visibility": "public"]).effectiveVisibility == .public)
        #expect(DashboardValue(raw: ["visibility": "public"]).effectiveVisibility == .public)
    }

    /// 01 §2.11 item 2: a challenge of a game is read as one, though the
    /// lexicon's list leaves `game` out.
    @Test func aChallengeReadsEverySubstrate() {
        for substrate in Substrate.allCases {
            #expect(ChallengeValue(raw: ["substrate": .string(substrate.rawValue)]).substrate == substrate)
            #expect(ChallengeParticipantValue(raw: ["trackerKind": .string(substrate.rawValue)]).trackerKind == substrate)
        }
        #expect(ChallengeValue(raw: ["substrate": "habit"]).substrate == nil)
        // A challenge with no goal only tracks together.
        #expect(ChallengeValue(raw: ["name": "Read more"]).goal == nil)
        #expect(ChallengeValue(raw: ["goal": ["type": "reach"]]).goal?.isActive == true)
        // The names that fall back to "".
        #expect(ChallengeValue().name == "" && FolderValue().name == "" && DashboardValue().title == "" && CommentValue().text == "")
        #expect(TrackerValue().name == "")
    }

    /// A profile's pictures are blobs, read apart by `BlobRef`.
    @Test func aProfilesPictures() {
        var profile = ProfileValue(raw: ["displayName": "Alex", "avatar": .object(Self.blob), "banner": ["ref": "bafkreibare"]])
        #expect(profile.avatar?.cid == "bafkreiabc" && profile.avatar?.mimeType == "image/jpeg")
        #expect(profile.banner?.cid == "bafkreibare")
        #expect(ProfileValue(raw: ["avatar": "bafkreiabc"]).avatar == nil)
        // Removing a picture removes the key (`saveProfile` with a null).
        profile.banner = nil
        #expect(profile.raw == ["displayName": "Alex", "avatar": .object(Self.blob)])
    }

    // MARK: RepoRecord's named lenses (00 §3.3)

    /// Each named lens reads the record's value and writes back into it.
    @Test func theNamedLenses() {
        let held: JSONObject = ["name": "x", "subject": "did:plc:xyz", "futureKey": [1, .null], "createdAt": "2026-10-01T08:00:00.000Z"]
        var collections: [TrackerCollection] = []

        func check<V: LexiconObject>(_ path: WritableKeyPath<RepoRecord, V>, of collection: TrackerCollection) {
            var record = RepoRecord(uri: "at://did:plc:abc/\(collection.nsid)/3kabc", rkey: "3kabc", collection: collection.nsid, value: held)
            let before = record
            #expect(record[keyPath: path].raw == held, "\(V.self)")
            #expect(record[keyPath: path] == record.lens(V.self))
            // An edit through the lens lands in the value, beside what was there.
            var lens = record[keyPath: path]
            lens.raw["added"] = 7
            record[keyPath: path] = lens
            var want = held
            want["added"] = 7
            #expect(record.value == want, "\(V.self)")
            // Nothing else of the envelope moves.
            record.value = held
            #expect(record == before)
            collections.append(collection)
        }
        func fixed<V: LexiconRecord>(_ path: WritableKeyPath<RepoRecord, V>) {
            check(path, of: V.collection)
        }

        for substrate in Substrate.order {
            check(\.tracker, of: substrate.collection)
        }
        fixed(\.entry)
        fixed(\.folder)
        fixed(\.challenge)
        fixed(\.participant)
        fixed(\.comment)
        fixed(\.follow)
        fixed(\.like)
        fixed(\.block)
        fixed(\.dashboard)
        fixed(\.widget)
        fixed(\.occurrence)
        fixed(\.checkins)
        fixed(\.preferences)
        fixed(\.progress)
        fixed(\.referral)
        fixed(\.profile)
        fixed(\.timer)
        // 18 lenses, a collection each but the tracker's six. `occurrence`
        // is the collection `checkin`, and `checkins` the setup.
        let others: [TrackerCollection] = [
            .entry, .folder, .challenge, .challengeParticipant, .comment, .follow, .like, .block, .dashboard, .dashboardWidget, .checkin,
            .checkins, .preferences, .progress, .referral, .profile, .timer,
        ]
        #expect(collections == Substrate.order.map(\.collection) + others)
        #expect(Set(collections) == Set(TrackerCollection.allCases))
    }

    /// 00 §3.3's porting rule: `ref.value.<prop>` is written
    /// `ref.tracker.<prop>`, in place.
    @Test func editingARecordThroughItsLens() {
        var record = RepoRecord(
            uri: Self.uri, rkey: "3kabc", collection: TrackerCollection.number.nsid,
            value: ["name": "Run", "unit": "km", "scale": 1, "goal": ["type": "reach", "targetValue": 4000, "futureGoalKey": "x"], "futureKey": 1])
        #expect(record.tracker.name == "Run" && record.tracker.effectiveScale == 1 && record.tracker.goal?.isActive == true)
        record.tracker.unit = "mi"
        record.tracker.goal?.targetValue = 5000
        record.tracker.prompt = nil
        #expect(record.value == [
            "name": "Run", "unit": "mi", "scale": 1, "goal": ["type": "reach", "targetValue": 5000, "futureGoalKey": "x"], "futureKey": 1,
        ])
        record.tracker.goal = nil
        record.tracker.stampType(.number)
        #expect(record.value == ["name": "Run", "unit": "mi", "scale": 1, "futureKey": 1, "$type": "to.atpota.tracker.number"])

        var entry = RepoRecord(
            uri: "at://did:plc:abc/to.atpota.tracker.entry/3kent", rkey: "3kent", collection: TrackerCollection.entry.nsid,
            value: ["tracker": .string(Self.uri), "trackerKind": "dataset", "fields": [["key": "reps", "value": 10]]])
        entry.entry.note = "Felt strong"
        #expect(!entry.entry.hasValueKey)
        #expect(entry.value["note"] == "Felt strong" && entry.value.count == 4)
        // The wrong lens finds what it shares with the record and no more.
        #expect(entry.tracker.name == "" && entry.timer.tracker == Self.uri && entry.follow.subject == nil)
    }
}

// MARK: - What the tests ask of a lens's table

/// A lens's table, without the lens's type: `DefLensTests.Def`, for a
/// shared def and for a record alike. A record's is named `main`, and
/// `collections` are the lexicons whose records it reads.
protocol LensTable: DefLensTests.Checked {
    var collections: [TrackerCollection] { get }
    /// The JSON keys the lens has an accessor for.
    var keys: Set<String> { get }
    /// The ones of them no lexicon declares.
    var offLexicon: Set<String> { get }
    /// Checks that the lens has an accessor for every key of `held` but
    /// the ones in `besides`, and that each reads what is held there.
    func checkHolds(_ held: JSONObject, at path: String, besides: Set<String>)
    /// Checks a record lens against the `main` of its lexicons.
    func checkAgainstMain(_ lexicons: [LexiconFiles.Lexicon]) throws
    /// Checks that `held` goes through the lens and through `Codable` and
    /// comes back as it was, byte for byte once the keys are in one order.
    func checkRoundTrip(_ held: JSONObject, at path: String) throws
}

extension LensTable {
    func checkHolds(_ held: JSONObject, at path: String) {
        checkHolds(held, at: path, besides: [])
    }
}

extension DefLensTests.Def: LensTable {
    var collections: [TrackerCollection] { declaredIn }
    var keys: Set<String> { Set(props.map(\.key)) }

    func checkHolds(_ held: JSONObject, at path: String, besides: Set<String>) {
        let lens = L(raw: held)
        for (key, value) in held.sorted(by: { $0.key < $1.key }) where !besides.contains(key) {
            guard let property = props.first(where: { $0.key == key }) else {
                Issue.record("\(path).\(key): \(label) has no accessor for this key")
                continue
            }
            // A null is a key that is there and reads as nothing.
            let want = value.isNull ? property.fallback : value
            #expect(property.read(lens) == want, "\(path).\(key) read through \(label)")
        }
    }

    func checkAgainstMain(_ lexicons: [LexiconFiles.Lexicon]) throws {
        #expect(name == "main", "\(label) is a record lens")
        let declaring = try declaredIn.map { try LexiconFiles.lexicon(of: $0, in: lexicons) }
        #expect(!declaring.isEmpty && declaring.allSatisfy { $0.mainType == "record" }, "\(label)")
        let declared = Set(declaring.flatMap { $0.properties(of: "main").keys })

        // An accessor for each key a lexicon declares, for `$type`, and
        // for no other but the ones listed as beyond the lexicons.
        #expect(declared.isDisjoint(with: offLexicon), "\(label)")
        #expect(!declared.contains("$type"))
        let want = declared.union(offLexicon).union(["$type"])
        #expect(keys == want, "\(label): no accessor for \(want.subtracting(keys).sorted()), and one too many for \(keys.subtracting(want).sorted())")

        for property in props {
            let holding = declaring.filter { $0.properties(of: "main")[property.key] != nil }
            let schemas = holding.compactMap { $0.properties(of: "main")[property.key]?.objectValue }
            guard !schemas.isEmpty else { continue }
            // The sample is a value the key is declared to hold: in its
            // lexicon, or in one of the six a tracker's key may be in.
            #expect(
                schemas.contains { DefLensTests.fits(property.sample, $0) },
                "\(label).\(property.key): \(property.sample) is not what \(holding.map(\.name)) declare")
            for schema in schemas {
                #expect(property.isEnum == (schema["enum"] != nil || schema["knownValues"] != nil), "\(label).\(property.key)")
            }
            // A getter that is never nil stands for a key its lexicons require.
            if property.fallback != nil {
                for lexicon in holding {
                    #expect(lexicon.required(of: "main").contains(property.key), "\(label).\(property.key) has a fallback, and \(lexicon.name) does not require it")
                }
            }
        }

        // The same defaults, for a lens with one lexicon. The tracker
        // lens's six sets are checked on their own.
        guard declaring.count == 1, let lexicon = declaring.first else {
            #expect(defaults.isEmpty, "\(label)")
            return
        }
        var lexiconDefaults: JSONObject = [:]
        for (key, schema) in lexicon.properties(of: "main") {
            if let value = schema.objectValue?["default"] { lexiconDefaults[key] = value }
        }
        #expect(websOwnDefaults.isSubset(of: Set(defaults.keys)), "\(label)")
        #expect(defaults.filter { !websOwnDefaults.contains($0.key) } == lexiconDefaults, "\(label) against \(lexicon.name)'s defaults")
        #expect(websOwnDefaults.isDisjoint(with: lexiconDefaults.keys), "\(label)")
    }

    func checkRoundTrip(_ held: JSONObject, at path: String) throws {
        let text = try TrackerJSON.encode(.object(held))
        let lens = try TrackerJSON.decoder.decode(L.self, from: text)
        #expect(lens.raw == held, "\(path)")
        #expect(L(raw: held) == lens)
        // The package's writer gives the same bytes for the same value.
        #expect(try TrackerJSON.encode(lens.json) == text, "\(path)")
        // And through Codable, with `.sortedKeys` (01 §6.13).
        let encoder = TrackerJSON.encoder
        encoder.outputFormatting.insert(.sortedKeys)
        #expect(try encoder.encode(lens) == encoder.encode(JSONValue.object(held)), "\(path)")
        #expect(try TrackerJSON.decode(try encoder.encode(lens)) == .object(held), "\(path)")
    }
}
