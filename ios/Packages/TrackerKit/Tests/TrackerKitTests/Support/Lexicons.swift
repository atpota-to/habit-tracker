// The repo's `lexicons/` read in place, a maximal example of every record
// and def, and the lens property tables (docs/ios/port/01-model.md §6.13
// item 14, §6.14; 00-conventions.md §4.6, C-51). A helper shared by
// `LensRoundTripTests` and `LexiconFixtureTests`, not a suite.
//
// C-51: from the calling test file's folder, walk up until a directory
// holds both `lexicons/` and `ios/` (six levels, `<repo>/lexicons`). Outside
// a repo checkout (no ancestor holds `ios/`) the suites skip; with `ios/`
// found but no `lexicons/`, they record an Issue.

import Foundation
import Testing
@testable import TrackerKit

// MARK: - The lexicon files

struct LexiconSet {
    static let prefix = "app.ethogram."

    /// `<repo>/lexicons`.
    let directory: URL
    /// Every `*.json` file name, sorted.
    let fileNames: [String]
    /// Each file as JS reads it (key order kept), by file name.
    let files: [String: OrderedJSON]

    /// The documents by `id` (a file without a string id is left out).
    var byId: [String: JSONValue] {
        var out: [String: JSONValue] = [:]
        for (_, doc) in files {
            if let id = doc.json.objectValue?["id"]?.stringValue { out[id] = doc.json }
        }
        return out
    }

    /// A document by its short name (`"number"`, `"dashboard.widget"`).
    func doc(_ short: String) -> JSONValue? { byId[Self.prefix + short] }

    /// The ordered document by its short name.
    func ordered(_ short: String) -> OrderedJSON? {
        files.values.first { $0.json.objectValue?["id"]?.stringValue == Self.prefix + short }
    }

    /// The ids of the record lexicons and of the space declarations.
    var recordIds: [String] { byId.filter { dig($0.value, "defs", "main", "type") == "record" }.keys.sorted() }
    var spaceIds: [String] { byId.filter { dig($0.value, "defs", "main", "type") == "space" }.keys.sorted() }

    /// The ancestors of `filePath`'s folder, nearest first.
    static func ancestors(of filePath: String) -> [URL] {
        var out: [URL] = []
        var url = URL(fileURLWithPath: filePath).deletingLastPathComponent().standardizedFileURL
        while true {
            out.append(url)
            let parent = url.deletingLastPathComponent().standardizedFileURL
            if parent.path == url.path { break }
            url = parent
        }
        return out
    }

    private static func isDirectory(_ url: URL) -> Bool {
        var dir: ObjCBool = false
        return FileManager.default.fileExists(atPath: url.path, isDirectory: &dir) && dir.boolValue
    }

    /// True inside a repo checkout: some ancestor holds `ios/`.
    static func insideRepo(_ filePath: String = #filePath) -> Bool {
        ancestors(of: filePath).contains { isDirectory($0.appendingPathComponent("ios")) }
    }

    /// The first ancestor holding both `lexicons/` and `ios/`, read whole.
    /// nil outside a repo checkout (the caller's trait skips); records an
    /// Issue and returns nil when `ios/` is found without `lexicons/`.
    static func load(_ filePath: String = #filePath, sourceLocation: SourceLocation = #_sourceLocation) throws
        -> LexiconSet? {
        let candidates = ancestors(of: filePath)
        guard let root = candidates.first(where: {
            isDirectory($0.appendingPathComponent("lexicons")) && isDirectory($0.appendingPathComponent("ios"))
        }) else {
            if insideRepo(filePath) {
                Issue.record("an ancestor holds ios/ but none holds lexicons/ (C-51)", sourceLocation: sourceLocation)
            }
            return nil
        }
        let directory = root.appendingPathComponent("lexicons")
        let names = try FileManager.default.contentsOfDirectory(atPath: directory.path)
            .filter { $0.hasSuffix(".json") }
            .sorted()
        var files: [String: OrderedJSON] = [:]
        for name in names {
            files[name] = try OrderedJSON.parse(Data(contentsOf: directory.appendingPathComponent(name)))
        }
        return LexiconSet(directory: directory, fileNames: names, files: files)
    }
}

/// `v.k1.k2…` through objects; nil when a step is missing or not an object.
func dig(_ value: JSONValue?, _ keys: String...) -> JSONValue? {
    var v = value
    for key in keys { v = v?.objectValue?[key] }
    return v
}

// MARK: - Maximal examples

/// Builds a value for every declared key of a record or a def, from the
/// lexicon's own schema: enums and knownValues give their first value,
/// formats a well-formed string, integers their minimum (else 1), booleans
/// `true`, arrays one element, refs their def, blobs a blob ref.
struct LexiconExamples {
    struct Unsupported: Error, CustomStringConvertible {
        var description: String
    }

    let lexicons: LexiconSet

    static let blob: JSONValue = [
        "$type": "blob", "ref": ["$link": "bafkreiabc"], "mimeType": "image/jpeg", "size": 12345,
    ]

    /// A record lexicon's maximal `main.record`.
    func record(_ short: String) throws -> JSONObject {
        guard let schema = dig(lexicons.doc(short), "defs", "main", "record") else {
            throw Unsupported(description: "\(short): no defs.main.record")
        }
        return try object(schema, in: LexiconSet.prefix + short)
    }

    /// A def's maximal object.
    func def(_ short: String, _ name: String) throws -> JSONObject {
        guard let schema = dig(lexicons.doc(short), "defs", name) else {
            throw Unsupported(description: "\(short)#\(name): no such def")
        }
        return try object(schema, in: LexiconSet.prefix + short)
    }

    func object(_ schema: JSONValue, in id: String) throws -> JSONObject {
        guard dig(schema, "type") == "object", let props = dig(schema, "properties")?.objectValue else {
            throw Unsupported(description: "\(id): not an object schema")
        }
        var out: JSONObject = [:]
        for (key, prop) in props { out[key] = try value(prop, in: id, path: key) }
        return out
    }

    /// The def a ref names, and the id its own refs resolve against.
    func resolve(_ ref: String, from id: String) throws -> (JSONValue, String) {
        let parts = ref.split(separator: "#", maxSplits: 1, omittingEmptySubsequences: false).map(String.init)
        let docId = parts[0].isEmpty ? id : parts[0]
        let name = parts.count > 1 ? parts[1] : "main"
        guard let def = dig(lexicons.byId[docId], "defs", name) else {
            throw Unsupported(description: "\(id): unresolved ref \(ref)")
        }
        return (def, docId)
    }

    func value(_ schema: JSONValue, in id: String, path: String) throws -> JSONValue {
        switch dig(schema, "type")?.stringValue {
        case "string":
            if let first = (dig(schema, "enum") ?? dig(schema, "knownValues"))?.arrayValue?.first { return first }
            switch dig(schema, "format")?.stringValue {
            case "datetime": return "2026-10-20T08:00:00.000Z"
            case "at-uri": return "at://did:plc:me/app.ethogram.number/3kabc"
            case "did": return "did:plc:me"
            case "nsid": return "app.bsky.feed.post"
            case "uri": return "https://example.com/x"
            case "handle": return "me.example.com"
            case "cid": return "bafyx"
            case "language": return "en"
            case nil: return .string("x-\(path)")
            case let other?: throw Unsupported(description: "\(id) \(path): string format \(other)")
            }
        case "integer":
            return .int(dig(schema, "minimum")?.intValue ?? 1)
        case "boolean":
            return true
        case "array":
            guard let items = dig(schema, "items") else { throw Unsupported(description: "\(id) \(path): no items") }
            if dig(items, "type") == "union" {
                // The one union, preferences `#quickLog.items`: the wire
                // discriminates by a plain `type` (01 §2.7), so each member
                // carries it.
                var out: [JSONValue] = []
                for ref in dig(items, "refs")?.arrayValue ?? [] {
                    guard let r = ref.stringValue, r.hasSuffix("Item") else {
                        throw Unsupported(description: "\(id) \(path): union member \(ref)")
                    }
                    let (def, docId) = try resolve(r, from: id)
                    var o = try object(def, in: docId)
                    o["type"] = .string(String(r.split(separator: "#").last!.dropLast(4)))
                    out.append(.object(o))
                }
                return .array(out)
            }
            return .array([try value(items, in: id, path: path + "[]")])
        case "object":
            return .object(try object(schema, in: id))
        case "ref":
            guard let ref = dig(schema, "ref")?.stringValue else { throw Unsupported(description: "\(id) \(path): ref") }
            let (def, docId) = try resolve(ref, from: id)
            return try value(def, in: docId, path: path)
        case "blob":
            return Self.blob
        case let other:
            throw Unsupported(description: "\(id) \(path): type \(other ?? "nil")")
        }
    }
}

// MARK: - Lens property tables

/// One typed property of a lens, erased: the getter's value as JSON, and the
/// setter's write of that value into an empty lens.
struct LensProp {
    let get: (JSONObject) -> JSONValue?
    let copy: (JSONObject) -> JSONObject

    init<L: LexiconObject, T: JSONConvertible>(_ keyPath: WritableKeyPath<L, T?>) {
        get = { L(raw: $0)[keyPath: keyPath]?.json }
        copy = { raw in
            var empty = L()
            empty[keyPath: keyPath] = L(raw: raw)[keyPath: keyPath]
            return empty.raw
        }
    }

    /// A required key with a JS fallback (`name`, `text`, `title`, `key`).
    init<L: LexiconObject, T: JSONConvertible>(_ keyPath: WritableKeyPath<L, T>) {
        get = { L(raw: $0)[keyPath: keyPath].json }
        copy = { raw in
            var empty = L()
            empty[keyPath: keyPath] = L(raw: raw)[keyPath: keyPath]
            return empty.raw
        }
    }
}

/// A lens's properties by JSON key, and its Codable round trip.
struct LensTable {
    let name: String
    let props: [String: LensProp]
    /// Decodes the bytes as the lens and encodes it back with sorted keys.
    let roundTrip: (Data) throws -> Data

    static func of<L: LexiconObject>(_ type: L.Type, _ props: [String: LensProp]) -> LensTable {
        LensTable(name: String(describing: type), props: props) { data in
            let lens = try TrackerJSON.decoder.decode(L.self, from: data)
            let encoder = TrackerJSON.encoder
            encoder.outputFormatting.insert(.sortedKeys)
            return try encoder.encode(lens)
        }
    }
}

enum LensTables {
    /// Every `TrackerValue` key but `entryMode`, whose reading is the
    /// substrate's (`tracker(_:)`).
    static var trackerShared: [String: LensProp] {
        [
            "$type": LensProp(\TrackerValue.lexType),
            "name": LensProp(\TrackerValue.name),
            "description": LensProp(\TrackerValue.descriptionText),
            "prompt": LensProp(\TrackerValue.prompt),
            "inputMethod": LensProp(\TrackerValue.inputMethod),
            "color": LensProp(\TrackerValue.color),
            "icon": LensProp(\TrackerValue.icon),
            "goal": LensProp(\TrackerValue.goal),
            "reached": LensProp(\TrackerValue.reached),
            "source": LensProp(\TrackerValue.source),
            "share": LensProp(\TrackerValue.share),
            "engagement": LensProp(\TrackerValue.engagement),
            "visibility": LensProp(\TrackerValue.visibility),
            "tile": LensProp(\TrackerValue.tile),
            "position": LensProp(\TrackerValue.position),
            "archivedAt": LensProp(\TrackerValue.archivedAt),
            "createdAt": LensProp(\TrackerValue.createdAt),
            "updatedAt": LensProp(\TrackerValue.updatedAt),
            "reminders": LensProp(\TrackerValue.reminders),
            "health": LensProp(\TrackerValue.health),
            "unit": LensProp(\TrackerValue.unit),
            "scale": LensProp(\TrackerValue.scale),
            "rating": LensProp(\TrackerValue.rating),
            "presets": LensProp(\TrackerValue.presets),
            "entry": LensProp(\TrackerValue.entryConfig),
            "connection": LensProp(\TrackerValue.connection),
            "dimension": LensProp(\TrackerValue.dimension),
            "unitOverride": LensProp(\TrackerValue.unitOverride),
            "precision": LensProp(\TrackerValue.precision),
            "metrics": LensProp(\TrackerValue.metrics),
            "categories": LensProp(\TrackerValue.categories),
            "vocabulary": LensProp(\TrackerValue.vocabulary),
            "fields": LensProp(\TrackerValue.fields),
            "rollups": LensProp(\TrackerValue.rollups),
            "sport": LensProp(\TrackerValue.sport),
            "routes": LensProp(\TrackerValue.routes),
            "format": LensProp(\TrackerValue.format),
            "roundFields": LensProp(\TrackerValue.roundFields),
            "scoring": LensProp(\TrackerValue.scoring),
            "resultMode": LensProp(\TrackerValue.resultMode),
            "milestones": LensProp(\TrackerValue.milestones),
            "startDate": LensProp(\TrackerValue.startDate),
            "targetDate": LensProp(\TrackerValue.targetDate),
        ]
    }

    /// The tracker lens as one substrate reads it: `entryMode` is the
    /// dataset's `formEntryMode` and the game's `entryMode` (01 §2.11 item 11).
    static func tracker(_ substrate: Substrate) -> LensTable {
        var props = trackerShared
        switch substrate {
        case .dataset: props["entryMode"] = LensProp(\TrackerValue.formEntryMode)
        case .game: props["entryMode"] = LensProp(\TrackerValue.entryMode)
        default: break
        }
        return .of(TrackerValue.self, props)
    }

    /// The other record lenses by short lexicon name.
    static var records: [String: LensTable] {
        [
            "entry": .of(EntryValue.self, [
                "tracker": LensProp(\EntryValue.tracker), "trackerKind": LensProp(\EntryValue.trackerKind),
                "date": LensProp(\EntryValue.date), "value": LensProp(\EntryValue.value),
                "choice": LensProp(\EntryValue.choice), "startedAt": LensProp(\EntryValue.startedAt),
                "endedAt": LensProp(\EntryValue.endedAt), "fields": LensProp(\EntryValue.fields),
                "route": LensProp(\EntryValue.route), "rounds": LensProp(\EntryValue.rounds),
                "opponent": LensProp(\EntryValue.opponent), "result": LensProp(\EntryValue.result),
                "title": LensProp(\EntryValue.title), "note": LensProp(\EntryValue.note),
                "images": LensProp(\EntryValue.images), "visibility": LensProp(\EntryValue.visibility),
                "auto": LensProp(\EntryValue.auto), "backfill": LensProp(\EntryValue.backfill),
                "createdAt": LensProp(\EntryValue.createdAt),
            ]),
            "entryPart": .of(EntryPartValue.self, [
                "entry": LensProp(\EntryPartValue.entry), "tracker": LensProp(\EntryPartValue.tracker),
                "fields": LensProp(\EntryPartValue.fields), "route": LensProp(\EntryPartValue.route),
                "createdAt": LensProp(\EntryPartValue.createdAt), "updatedAt": LensProp(\EntryPartValue.updatedAt),
            ]),
            "folderPart": .of(FolderPartValue.self, [
                "folder": LensProp(\FolderPartValue.folder), "members": LensProp(\FolderPartValue.members),
                "createdAt": LensProp(\FolderPartValue.createdAt), "updatedAt": LensProp(\FolderPartValue.updatedAt),
            ]),
            "folder": .of(FolderValue.self, [
                "name": LensProp(\FolderValue.name), "description": LensProp(\FolderValue.descriptionText),
                "members": LensProp(\FolderValue.members), "color": LensProp(\FolderValue.color),
                "icon": LensProp(\FolderValue.icon), "visibility": LensProp(\FolderValue.visibility),
                "archivedAt": LensProp(\FolderValue.archivedAt), "createdAt": LensProp(\FolderValue.createdAt),
                "updatedAt": LensProp(\FolderValue.updatedAt),
            ]),
            "challenge": .of(ChallengeValue.self, [
                "name": LensProp(\ChallengeValue.name), "description": LensProp(\ChallengeValue.descriptionText),
                "substrate": LensProp(\ChallengeValue.substrate), "goal": LensProp(\ChallengeValue.goal),
                "winBy": LensProp(\ChallengeValue.winBy), "sharedTarget": LensProp(\ChallengeValue.sharedTarget),
                "template": LensProp(\ChallengeValue.template), "startDate": LensProp(\ChallengeValue.startDate),
                "endDate": LensProp(\ChallengeValue.endDate), "allowlist": LensProp(\ChallengeValue.allowlist),
                "icon": LensProp(\ChallengeValue.icon), "visibility": LensProp(\ChallengeValue.visibility),
                "createdAt": LensProp(\ChallengeValue.createdAt), "updatedAt": LensProp(\ChallengeValue.updatedAt),
            ]),
            "challengeParticipant": .of(ChallengeParticipantValue.self, [
                "challenge": LensProp(\ChallengeParticipantValue.challenge),
                "tracker": LensProp(\ChallengeParticipantValue.tracker),
                "trackerKind": LensProp(\ChallengeParticipantValue.trackerKind),
                "joinedVia": LensProp(\ChallengeParticipantValue.joinedVia),
                "displayName": LensProp(\ChallengeParticipantValue.displayName),
                "createdAt": LensProp(\ChallengeParticipantValue.createdAt),
            ]),
            "comment": .of(CommentValue.self, [
                "subject": LensProp(\CommentValue.subject), "subjectDid": LensProp(\CommentValue.subjectDid),
                "subjectCollection": LensProp(\CommentValue.subjectCollection), "text": LensProp(\CommentValue.text),
                "visibility": LensProp(\CommentValue.visibility), "createdAt": LensProp(\CommentValue.createdAt),
            ]),
            "follow": .of(FollowValue.self, [
                "subject": LensProp(\FollowValue.subject), "createdAt": LensProp(\FollowValue.createdAt),
            ]),
            "block": .of(BlockValue.self, [
                "subject": LensProp(\BlockValue.subject), "createdAt": LensProp(\BlockValue.createdAt),
            ]),
            "like": .of(LikeValue.self, [
                "subject": LensProp(\LikeValue.subject), "subjectDid": LensProp(\LikeValue.subjectDid),
                "subjectCollection": LensProp(\LikeValue.subjectCollection), "createdAt": LensProp(\LikeValue.createdAt),
            ]),
            "dashboard": .of(DashboardValue.self, [
                "title": LensProp(\DashboardValue.title), "description": LensProp(\DashboardValue.descriptionText),
                "widgets": LensProp(\DashboardValue.widgets), "color": LensProp(\DashboardValue.color),
                "icon": LensProp(\DashboardValue.icon), "visibility": LensProp(\DashboardValue.visibility),
                "archivedAt": LensProp(\DashboardValue.archivedAt), "createdAt": LensProp(\DashboardValue.createdAt),
                "updatedAt": LensProp(\DashboardValue.updatedAt),
            ]),
            "dashboard.widget": .of(DashboardWidgetValue.self, [
                "dashboard": LensProp(\DashboardWidgetValue.dashboard), "tracker": LensProp(\DashboardWidgetValue.tracker),
                "type": LensProp(\DashboardWidgetValue.type), "title": LensProp(\DashboardWidgetValue.title),
                "config": LensProp(\DashboardWidgetValue.config), "createdAt": LensProp(\DashboardWidgetValue.createdAt),
                "updatedAt": LensProp(\DashboardWidgetValue.updatedAt),
            ]),
            "preferences": .of(PreferencesValue.self, [
                "hand": LensProp(\PreferencesValue.hand), "theme": LensProp(\PreferencesValue.theme),
                "units": LensProp(\PreferencesValue.units), "timeFormat": LensProp(\PreferencesValue.timeFormat),
                "bskyApp": LensProp(\PreferencesValue.bskyApp), "scheme": LensProp(\PreferencesValue.scheme),
                "uiStyle": LensProp(\PreferencesValue.uiStyle), "quickLog": LensProp(\PreferencesValue.quickLog),
                "navOrder": LensProp(\PreferencesValue.navOrder), "onboardedAt": LensProp(\PreferencesValue.onboardedAt),
                "defaultEngagement": LensProp(\PreferencesValue.defaultEngagement),
                "defaultVisibility": LensProp(\PreferencesValue.defaultVisibility),
                "showStreak": LensProp(\PreferencesValue.showStreak), "haptics": LensProp(\PreferencesValue.haptics),
                "bskyGraph": LensProp(\PreferencesValue.bskyGraph),
                "autoShareEnabled": LensProp(\PreferencesValue.autoShareEnabled),
                "inPrivateSpace": LensProp(\PreferencesValue.inPrivateSpace),
                "createdAt": LensProp(\PreferencesValue.createdAt), "updatedAt": LensProp(\PreferencesValue.updatedAt),
            ]),
            "progress": .of(ProgressValue.self, [
                "equippedBadge": LensProp(\ProgressValue.equippedBadge),
                "claimedLevel": LensProp(\ProgressValue.claimedLevel),
                "createdAt": LensProp(\ProgressValue.createdAt), "updatedAt": LensProp(\ProgressValue.updatedAt),
            ]),
            "referral": .of(ReferralValue.self, [
                "referrer": LensProp(\ReferralValue.referrer), "via": LensProp(\ReferralValue.via),
                "createdAt": LensProp(\ReferralValue.createdAt),
            ]),
            "profile": .of(ProfileValue.self, [
                "displayName": LensProp(\ProfileValue.displayName), "description": LensProp(\ProfileValue.descriptionText),
                "avatar": LensProp(\ProfileValue.avatar), "banner": LensProp(\ProfileValue.banner),
                "createdAt": LensProp(\ProfileValue.createdAt), "updatedAt": LensProp(\ProfileValue.updatedAt),
            ]),
            "timer": .of(TimerValue.self, [
                "tracker": LensProp(\TimerValue.tracker), "startedAt": LensProp(\TimerValue.startedAt),
                "category": LensProp(\TimerValue.category), "note": LensProp(\TimerValue.note),
                "createdAt": LensProp(\TimerValue.createdAt),
            ]),
            "privateSettings": .of(PrivateSettingsValue.self, [
                "checkinTimes": LensProp(\PrivateSettingsValue.checkinTimes), "theme": LensProp(\PrivateSettingsValue.theme),
                "timeFormat": LensProp(\PrivateSettingsValue.timeFormat), "haptics": LensProp(\PrivateSettingsValue.haptics),
                "bskyApp": LensProp(\PrivateSettingsValue.bskyApp),
                "defaultVisibility": LensProp(\PrivateSettingsValue.defaultVisibility),
                "defaultEngagement": LensProp(\PrivateSettingsValue.defaultEngagement),
                "autoShareEnabled": LensProp(\PrivateSettingsValue.autoShareEnabled),
                "createdAt": LensProp(\PrivateSettingsValue.createdAt),
                "updatedAt": LensProp(\PrivateSettingsValue.updatedAt),
            ]),
            "checkins": .of(CheckinsValue.self, [
                "checkins": LensProp(\CheckinsValue.checkins), "pausedUntil": LensProp(\CheckinsValue.pausedUntil),
                "order": LensProp(\CheckinsValue.order),
                "pauses": LensProp(\CheckinsValue.pauses), "createdAt": LensProp(\CheckinsValue.createdAt),
                "updatedAt": LensProp(\CheckinsValue.updatedAt),
            ]),
            "checkin": .of(CheckinOccurrenceValue.self, [
                "checkin": LensProp(\CheckinOccurrenceValue.checkin), "date": LensProp(\CheckinOccurrenceValue.date),
                "n": LensProp(\CheckinOccurrenceValue.n), "answered": LensProp(\CheckinOccurrenceValue.answered),
                "skipped": LensProp(\CheckinOccurrenceValue.skipped), "entries": LensProp(\CheckinOccurrenceValue.entries),
                "startedAt": LensProp(\CheckinOccurrenceValue.startedAt),
                "finishedAt": LensProp(\CheckinOccurrenceValue.finishedAt),
                "createdAt": LensProp(\CheckinOccurrenceValue.createdAt),
                "updatedAt": LensProp(\CheckinOccurrenceValue.updatedAt),
            ]),
        ]
    }

    /// The lens for a record lexicon by short name (the six trackers too).
    static func record(_ short: String) -> LensTable? {
        if let substrate = Substrate(rawValue: short) { return tracker(substrate) }
        return records[short]
    }

    /// The def lenses by def name (one lens per name across the lexicons;
    /// number's `#entry` is `EntryConfig`, the widget's `#config`
    /// `WidgetConfig`, the checkins' `#checkin` `CheckinDef`).
    static var defs: [String: LensTable] {
        [
            "goal": .of(Goal.self, [
                "type": LensProp(\Goal.type), "basis": LensProp(\Goal.basis), "key": LensProp(\Goal.key),
                "aggregation": LensProp(\Goal.aggregation), "direction": LensProp(\Goal.direction),
                "targetValue": LensProp(\Goal.targetValue), "min": LensProp(\Goal.min), "max": LensProp(\Goal.max),
                "deadline": LensProp(\Goal.deadline), "startDate": LensProp(\Goal.startDate),
                "countFrom": LensProp(\Goal.countFrom), "checkpoints": LensProp(\Goal.checkpoints),
                "cadence": LensProp(\Goal.cadence),
                "startValue": LensProp(\Goal.startValue), "period": LensProp(\Goal.period),
                "rollingWindowDays": LensProp(\Goal.rollingWindowDays), "scope": LensProp(\Goal.scope),
            ]),
            "checkpoint": .of(Checkpoint.self, [
                "value": LensProp(\Checkpoint.value), "date": LensProp(\Checkpoint.date),
                "name": LensProp(\Checkpoint.name),
            ]),
            "reached": .of(ReachedMark.self, [
                "kind": LensProp(\ReachedMark.kind), "at": LensProp(\ReachedMark.at),
                "value": LensProp(\ReachedMark.value), "startDate": LensProp(\ReachedMark.startDate),
                "name": LensProp(\ReachedMark.name),
            ]),
            "cadence": .of(Cadence.self, [
                "frequency": LensProp(\Cadence.frequency), "timesPerPeriod": LensProp(\Cadence.timesPerPeriod),
                "rate": LensProp(\Cadence.rate),
            ]),
            "metric": .of(MetricDef.self, [
                "key": LensProp(\MetricDef.key), "label": LensProp(\MetricDef.label), "basis": LensProp(\MetricDef.basis),
                "field": LensProp(\MetricDef.field), "over": LensProp(\MetricDef.over),
                "choice": LensProp(\MetricDef.choice), "aggregation": LensProp(\MetricDef.aggregation),
                "period": LensProp(\MetricDef.period), "goal": LensProp(\MetricDef.goal),
            ]),
            "source": .of(TrackerSource.self, [
                "uri": LensProp(\TrackerSource.uri), "did": LensProp(\TrackerSource.did),
                "handle": LensProp(\TrackerSource.handle),
            ]),
            "share": .of(ShareConfig.self, [
                "enabled": LensProp(\ShareConfig.enabled), "every": LensProp(\ShareConfig.every),
                "includeStreak": LensProp(\ShareConfig.includeStreak), "message": LensProp(\ShareConfig.message),
                "trigger": LensProp(\ShareConfig.trigger),
            ]),
            "reminder": .of(Reminder.self, [
                "time": LensProp(\Reminder.time), "daysOfWeek": LensProp(\Reminder.daysOfWeek),
                "enabled": LensProp(\Reminder.enabled),
            ]),
            "rating": .of(RatingDef.self, [
                "min": LensProp(\RatingDef.min), "max": LensProp(\RatingDef.max), "labels": LensProp(\RatingDef.labels),
            ]),
            "preset": .of(Preset.self, [
                "id": LensProp(\Preset.id), "label": LensProp(\Preset.label), "value": LensProp(\Preset.value),
                "op": LensProp(\Preset.op), "note": LensProp(\Preset.note),
            ]),
            "entry": .of(EntryConfig.self, [
                "method": LensProp(\EntryConfig.method), "min": LensProp(\EntryConfig.min),
                "max": LensProp(\EntryConfig.max), "step": LensProp(\EntryConfig.step),
                "options": LensProp(\EntryConfig.options),
            ]),
            "entryOption": .of(EntryOption.self, [
                "label": LensProp(\EntryOption.label), "value": LensProp(\EntryOption.value),
            ]),
            "connection": .of(ConnectionConfig.self, [
                "collection": LensProp(\ConnectionConfig.collection), "metric": LensProp(\ConnectionConfig.metric),
                "field": LensProp(\ConnectionConfig.field), "dateField": LensProp(\ConnectionConfig.dateField),
                "filters": LensProp(\ConnectionConfig.filters), "connectedAt": LensProp(\ConnectionConfig.connectedAt),
                "backfilledAt": LensProp(\ConnectionConfig.backfilledAt),
                "linkPath": LensProp(\ConnectionConfig.linkPath),
            ]),
            "connectionFilter": .of(ConnectionFilter.self, [
                "path": LensProp(\ConnectionFilter.path), "op": LensProp(\ConnectionFilter.op),
                "equals": LensProp(\ConnectionFilter.equals), "orEquals": LensProp(\ConnectionFilter.orEquals),
            ]),
            "field": .of(FieldDef.self, [
                "key": LensProp(\FieldDef.key), "label": LensProp(\FieldDef.label), "type": LensProp(\FieldDef.type),
                "unit": LensProp(\FieldDef.unit), "scale": LensProp(\FieldDef.scale),
                "dimension": LensProp(\FieldDef.dimension), "unitOverride": LensProp(\FieldDef.unitOverride),
                "precision": LensProp(\FieldDef.precision),
                "min": LensProp(\FieldDef.min), "max": LensProp(\FieldDef.max), "labels": LensProp(\FieldDef.labels),
                "vocabulary": LensProp(\FieldDef.vocabulary), "required": LensProp(\FieldDef.required),
                "visibility": LensProp(\FieldDef.visibility),
            ]),
            "rollup": .of(RollupDef.self, [
                "key": LensProp(\RollupDef.key), "label": LensProp(\RollupDef.label), "expr": LensProp(\RollupDef.expr),
                "unit": LensProp(\RollupDef.unit), "scale": LensProp(\RollupDef.scale),
                "dimension": LensProp(\RollupDef.dimension),
            ]),
            "routeSettings": .of(RouteSettings.self, [
                "visibility": LensProp(\RouteSettings.visibility),
            ]),
            "precision": .of(PrecisionDef.self, [
                "unit": LensProp(\PrecisionDef.unit), "places": LensProp(\PrecisionDef.places),
            ]),
            "scoring": .of(ScoringRule.self, [
                "key": LensProp(\ScoringRule.key), "aggregation": LensProp(\ScoringRule.aggregation),
                "direction": LensProp(\ScoringRule.direction),
            ]),
            "milestone": .of(Milestone.self, [
                "id": LensProp(\Milestone.id), "title": LensProp(\Milestone.title), "done": LensProp(\Milestone.done),
                "trackerUri": LensProp(\Milestone.trackerUri), "weight": LensProp(\Milestone.weight),
                "dueDate": LensProp(\Milestone.dueDate), "doneAt": LensProp(\Milestone.doneAt),
                "order": LensProp(\Milestone.order),
            ]),
            "template": .of(ChallengeTemplate.self, [
                "inputMethod": LensProp(\ChallengeTemplate.inputMethod),
                "entryMode": LensProp(\ChallengeTemplate.entryMode), "sport": LensProp(\ChallengeTemplate.sport),
                "unit": LensProp(\ChallengeTemplate.unit), "scale": LensProp(\ChallengeTemplate.scale),
                "dimension": LensProp(\ChallengeTemplate.dimension), "rating": LensProp(\ChallengeTemplate.rating),
                "vocabulary": LensProp(\ChallengeTemplate.vocabulary),
                "categories": LensProp(\ChallengeTemplate.categories), "fields": LensProp(\ChallengeTemplate.fields),
                "rollups": LensProp(\ChallengeTemplate.rollups), "milestones": LensProp(\ChallengeTemplate.milestones),
                "connection": LensProp(\ChallengeTemplate.connection), "icon": LensProp(\ChallengeTemplate.icon),
            ]),
            "fieldValue": .of(FieldValue.self, [
                "key": LensProp(\FieldValue.key), "value": LensProp(\FieldValue.value),
                "text": LensProp(\FieldValue.text), "choice": LensProp(\FieldValue.choice),
            ]),
            "round": .of(GameRound.self, [
                "index": LensProp(\GameRound.index), "fields": LensProp(\GameRound.fields),
                "oppFields": LensProp(\GameRound.oppFields),
            ]),
            "image": .of(EntryImage.self, [
                "image": LensProp(\EntryImage.image), "alt": LensProp(\EntryImage.alt),
            ]),
            "route": .of(RouteValue.self, [
                "polyline": LensProp(\RouteValue.polyline), "trimmed": LensProp(\RouteValue.trimmed),
            ]),
            "config": .of(WidgetConfig.self, [
                "rangeDays": LensProp(\WidgetConfig.rangeDays), "period": LensProp(\WidgetConfig.period),
                "aggregation": LensProp(\WidgetConfig.aggregation), "stat": LensProp(\WidgetConfig.stat),
                "showGoal": LensProp(\WidgetConfig.showGoal), "color": LensProp(\WidgetConfig.color),
                "basis": LensProp(\WidgetConfig.basis), "fieldKey": LensProp(\WidgetConfig.fieldKey),
            ]),
            "bskyGraph": .of(BskyGraphChoice.self, [
                "follows": LensProp(\BskyGraphChoice.follows), "blocks": LensProp(\BskyGraphChoice.blocks),
                "unfollowed": LensProp(\BskyGraphChoice.unfollowed), "unblocked": LensProp(\BskyGraphChoice.unblocked),
            ]),
            "quickLog": .of(QuickLogLayout.self, [
                "items": LensProp(\QuickLogLayout.items), "removed": LensProp(\QuickLogLayout.removed),
            ]),
            "trackerItem": .of(QuickLogTrackerItem.self, [
                "type": LensProp(\QuickLogTrackerItem.type), "uri": LensProp(\QuickLogTrackerItem.uri),
                "size": LensProp(\QuickLogTrackerItem.size), "tap": LensProp(\QuickLogTrackerItem.tap),
                "presetId": LensProp(\QuickLogTrackerItem.legacyPresetId),
            ]),
            "folderItem": .of(QuickLogFolderItem.self, [
                "type": LensProp(\QuickLogFolderItem.type), "id": LensProp(\QuickLogFolderItem.id),
                "name": LensProp(\QuickLogFolderItem.name), "icon": LensProp(\QuickLogFolderItem.icon),
                "items": LensProp(\QuickLogFolderItem.items),
            ]),
            "checkin": .of(CheckinDef.self, [
                "id": LensProp(\CheckinDef.id), "name": LensProp(\CheckinDef.name),
                "trackers": LensProp(\CheckinDef.trackers), "schedule": LensProp(\CheckinDef.schedule),
                "paused": LensProp(\CheckinDef.paused), "pauses": LensProp(\CheckinDef.pauses),
            ]),
            "checkinTimes": .of(CheckinTimes.self, [
                "checkin": LensProp(\CheckinTimes.checkin), "times": LensProp(\CheckinTimes.times),
                "from": LensProp(\CheckinTimes.from), "to": LensProp(\CheckinTimes.to),
                "updatedAt": LensProp(\CheckinTimes.updatedAt),
            ]),
            "pause": .of(PauseStretch.self, [
                "start": LensProp(\PauseStretch.start), "end": LensProp(\PauseStretch.end),
            ]),
            "schedule": .of(CheckinSchedule.self, [
                "kind": LensProp(\CheckinSchedule.kind), "count": LensProp(\CheckinSchedule.count),
                "period": LensProp(\CheckinSchedule.period), "days": LensProp(\CheckinSchedule.days),
            ]),
        ]
    }

    /// The keys a lens reads that no lexicon copy of it declares: the
    /// off-lexicon fields of 01 §2.10 and C-8, plus `$type` (every record
    /// carries it, no lexicon lists it) and the quick-log items' `type`.
    static let offLexicon: [String: Set<String>] = [
        "share": ["trigger"],
        "template": ["icon"],
        "config": ["basis", "fieldKey"],
        "preferences": ["autoShareEnabled"],
        "trackerItem": ["type", "presetId"],
        "folderItem": ["type"],
    ]
    /// `TrackerValue`'s keys beyond the union of the six tracker lexicons.
    static let trackerOffLexicon: Set<String> = ["$type", "health"]
}
