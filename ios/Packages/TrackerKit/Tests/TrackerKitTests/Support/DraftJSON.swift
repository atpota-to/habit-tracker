// A web draft's JSON (`src/utils/trackerDraft.js`'s `EMPTY_DRAFT` and what it
// gains) read as a `TrackerDraft`, so 05 §5.2's and §5.3's vectors are written
// as the bench writes them. null, "" and a key that isn't there are the same
// draft in Swift. A key the draft has no place for is a mistake in the vector,
// so it stops the test. A helper, not a suite.

import Foundation
@testable import TrackerKit

extension TrackerDraft {
    /// The draft in `text`, over `EMPTY_DRAFT`.
    init(_ text: String) { self.init(js: StoreVectors.object(text)) }

    init(js o: JSONObject) {
        self.init()
        for (key, v) in o where !v.isNull { set(key, v) }
    }

    /// `{ ...draft, ...text }`: null empties a key.
    func with(_ text: String) -> TrackerDraft {
        var out = self
        for (key, v) in StoreVectors.object(text) { out.set(key, v) }
        return out
    }

    private mutating func set(_ key: String, _ v: JSONValue) {
        switch key {
        case "substrate": substrate = Self.known(v, key)
        case "inputMethod": inputMethod = Self.known(v, key)
        case "presetId": presetId = v.stringValue
        case "name": name = Self.text(v)
        case "description": description = Self.text(v)
        case "prompt": prompt = Self.text(v)
        case "icon": icon = Self.text(v)
        case "color": color = Self.text(v)
        case "visibility": visibility = Self.known(v, key)
        case "engagement": engagement = Self.text(v)
        case "space": space = v.stringValue
        case "config": config = DraftConfig(js: v.objectValue ?? [:])
        case "connection": connection = v.objectValue.map(ConnectionConfig.init(raw:))
        case "connectionBackfill": connectionBackfill = v.boolValue ?? false
        case "goal": goal = v.objectValue.map(Goal.init(raw:))
        case "metrics": metrics = v.arrayValue?.compactMap(MetricDef.init(json:))
        default: preconditionFailure("a draft has no \(key)")
        }
    }

    static func text(_ v: JSONValue) -> String { v.isNull ? "" : v.stringValue ?? jsString(v) }

    static func known<T: RawRepresentable>(_ v: JSONValue, _ key: String) -> T? where T.RawValue == String {
        if v.isNull { return nil }
        guard let raw = v.stringValue, let value = T(rawValue: raw) else { preconditionFailure("no \(key) \(v)") }
        return value
    }
}

extension DraftConfig {
    init(js o: JSONObject) {
        self.init()
        func strings(_ v: JSONValue) -> [String]? { v.arrayValue?.compactMap(\.stringValue) }
        func number(_ v: JSONValue) -> Double? {
            if let s = v.stringValue, s.isEmpty { return nil }
            let n = jsNumber(v)
            return n.isNaN ? nil : n
        }
        for (key, v) in o where !v.isNull {
            switch key {
            case "unit": unit = v.stringValue
            case "scale": scale = Int(max(0, min(6, (number(v) ?? 0).rounded(.down))))
            case "step": step = number(v)
            case "presets": presets = v.arrayValue?.compactMap(\.objectValue).map(PresetRow.init(js:))
            case "rating":
                let r = v.objectValue ?? [:]
                rating = RatingDraft(min: r["min"].flatMap(number), max: r["max"].flatMap(number), labels: r["labels"].flatMap(strings))
            case "polarity": polarity = v.stringValue.flatMap(Polarity.init(rawValue:))
            case "categories": categories = strings(v)
            case "vocabulary": vocabulary = strings(v)
            case "fields": fields = v.arrayValue?.compactMap(\.objectValue).map(FieldDraftRow.init(js:))
            case "roundFields": roundFields = v.arrayValue?.compactMap(\.objectValue).map(FieldDraftRow.init(js:))
            case "rollups": rollups = v.arrayValue?.compactMap(\.objectValue).map(RollupDraftRow.init(js:))
            case "format": format = TrackerDraft.known(v, key)
            case "entryMode": entryMode = v.stringValue
            case "dimension": dimension = v.stringValue
            case "unitPick": unitPick = v.stringValue
            case "sport": sport = v.stringValue
            case "routes": routes = v.objectValue?["visibility"]?.stringValue.flatMap(RouteVisibility.init(rawValue:))
            case "scoring": scoring = v.objectValue.map(ScoringRule.init(raw:))
            case "resultMode": resultMode = TrackerDraft.known(v, key)
            case "milestones": milestones = v.arrayValue?.compactMap(\.objectValue).map(MilestoneRow.init(js:))
            case "targetDate": targetDate = v.stringValue
            default: preconditionFailure("a draft's config has no \(key)")
            }
        }
    }
}

extension PresetRow {
    init(js o: JSONObject) {
        func text(_ key: String) -> String { Units.isNullish(o[key]) ? "" : jsString(o[key]) }
        self.init(id: text("id"), label: text("label"), value: text("value"),
                  op: Units.isString(o["op"], "add") ? .add : .set, note: o["note"]?.stringValue)
    }
}

extension FieldDraftRow {
    init(js o: JSONObject) {
        let r = o["rating"]?.objectValue ?? [:]
        func text(_ key: String) -> String { o[key]?.stringValue ?? "" }
        self.init(id: text("id"), key: text("key"), label: text("label"), type: o["type"]?.stringValue ?? "number",
                  unit: text("unit"), scale: o["scale"] ?? 0,
                  rating: FieldRating(min: r["min"] ?? 1, max: r["max"] ?? 5,
                                      labels: (r["labels"]?.arrayValue ?? []).compactMap(\.stringValue)),
                  vocabulary: (o["vocabulary"]?.arrayValue ?? []).compactMap(\.stringValue),
                  required: o["required"]?.boolValue ?? false, dimension: o["dimension"]?.stringValue,
                  unitPick: o["unitPick"]?.stringValue, visibility: o["visibility"]?.stringValue)
        for key in o.keys where !["id", "key", "label", "type", "unit", "scale", "rating", "vocabulary", "required",
                                  "dimension", "unitPick", "visibility"].contains(key) {
            preconditionFailure("a column row has no \(key)")
        }
    }
}

extension RollupDraftRow {
    init(js o: JSONObject) {
        func text(_ key: String) -> String { o[key]?.stringValue ?? "" }
        self.init(id: text("id"), key: text("key"), label: text("label"), expr: text("expr"),
                  unit: o["unit"]?.stringValue, scale: o["scale"]?.intValue)
        for key in o.keys where !["id", "key", "label", "expr", "unit", "scale"].contains(key) {
            preconditionFailure("a total's row has no \(key)")
        }
    }
}

extension MilestoneRow {
    init(js o: JSONObject) {
        let link: StepLink = switch o["trackerUri"] {
        case nil: .unchanged
        case .string(let uri)? where !uri.isEmpty: .linked(uri)
        default: .unlinked
        }
        self.init(id: o["id"]?.stringValue ?? "", title: o["title"]?.stringValue ?? "", done: o["done"]?.boolValue,
                  doneAt: o["doneAt"]?.stringValue, link: link,
                  rest: o.filter { !["id", "title", "done", "doneAt", "trackerUri"].contains($0.key) })
    }
}

extension JSONObject {
    /// A record's fields without the ids a draft gave its quick picks and
    /// steps, which are new each time.
    var withoutRowIDs: JSONObject {
        var out = self
        for key in ["presets", "milestones"] {
            guard let rows = out[key]?.arrayValue else { continue }
            out[key] = .array(rows.map { row in row.objectValue.map { .object($0.filter { $0.key != "id" }) } ?? row })
        }
        return out
    }
}
