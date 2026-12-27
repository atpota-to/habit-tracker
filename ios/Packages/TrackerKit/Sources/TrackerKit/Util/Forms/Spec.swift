// A tracker's whole configuration as `key: value` lines, and the parser that
// reads them back (docs/ios/port/05-utils-trackers.md §2.8;
// `src/utils/spec.js`; vectors §5.4): what 22's ideas are written in, and what
// one person can paste to another to build the same tracker.
//
// One `key: value` per line, split at the first colon; keys in any case;
// blank lines and lines starting `#` skipped. Nothing here throws: every
// problem is a sentence in `errors`, and whatever was understood still comes
// back. Every number is a real one, scaled by `decimals` (or by a bound
// column's own "(n dp)"); a measured tracker's are in its base unit.
//
// Known lossy, kept as the web has it (I-109): games, projects, a share's
// message, the guardrails but min, max and step, and a reach goal's
// `scope: current`, `countFrom`, `startDate` and `checkpoints`.

import Foundation

/// One line of a spec, for a screen that lists them.
public struct SpecItem: Sendable, Hashable, Identifiable {
    /// "<label>-<n>".
    public var key: String
    public var label: String
    public var value: String
    public var id: String { key }

    public init(key: String, label: String, value: String) {
        self.key = key
        self.label = label
        self.value = value
    }
}

/// What a spec says, shaped for New tracker, its figures scaled as a record's.
public struct SpecValue: Sendable, Hashable {
    public var name: String
    public var description: String
    /// nil when no line says what it is.
    public var substrate: Substrate?
    /// As typed, in lower case: one the app doesn't know is reported and kept.
    public var inputMethod: String?
    /// nil without a line, so the account's default answers.
    public var visibility: TrackerVisibility?
    /// nil without a line, or for "default".
    public var engagement: Engagement?
    public var goal: Goal?
    public var share: ShareConfig?
    /// A label's id, or "".
    public var color: String
    /// `unit`, `dimension`, `unitOverride`, `color`, `scale`, `rating`,
    /// `entry`, `presets`, `categories`, `vocabulary`, `fields`, `rollups`
    /// and `connection`, each as a record holds it and absent when unsaid.
    public var config: TrackerValue

    public init(name: String = "", description: String = "", substrate: Substrate? = nil, inputMethod: String? = nil,
                visibility: TrackerVisibility? = nil, engagement: Engagement? = nil, goal: Goal? = nil, share: ShareConfig? = nil,
                color: String = "", config: TrackerValue = TrackerValue(raw: [:])) {
        self.name = name
        self.description = description
        self.substrate = substrate
        self.inputMethod = inputMethod
        self.visibility = visibility
        self.engagement = engagement
        self.goal = goal
        self.share = share
        self.color = color
        self.config = config
    }
}

public struct SpecParse: Sendable, Hashable {
    /// false only when no kind of tracker could be found.
    public var ok: Bool
    /// Each a sentence a person can act on.
    public var errors: [String]
    public var value: SpecValue

    public init(ok: Bool, errors: [String], value: SpecValue) {
        self.ok = ok
        self.errors = errors
        self.value = value
    }
}

/// How much of a pasted spec was understood.
public struct SpecVerdict: Sendable, Hashable {
    public var total: Int
    public var understood: Int
    /// "9 of 10 lines understood", or "Nothing pasted yet".
    public var text: String

    public init(total: Int, understood: Int, text: String) {
        self.total = total
        self.understood = understood
        self.text = text
    }
}

public enum Spec {
    private static let filterLabels: [(label: String, op: String)] = [
        ("is not", "neq"), ("is empty", "absent"), ("contains", "contains"), ("exists", "exists"), ("is", "eq"),
    ]
    private static let shareTriggers: Set<String> = ["cadence", "goal", "record", "streak"]

    // MARK: Writing

    /// `serializeSpec(tracker)`: the lines, in their one order.
    public static func serialize(_ t: TrackerRef, substrate hint: Substrate? = nil, cal: JSCalendar) -> String {
        serialize(t.tracker, substrate: hint ?? t.substrate, space: t.space, cal: cal)
    }

    /// The same for a value on its own; what it is comes from its input
    /// method when `substrate` doesn't say.
    public static func serialize(_ value: TrackerValue, substrate hint: Substrate?, space: String? = nil, cal: JSCalendar) -> String {
        let v = value.raw
        let substrate = hint ?? value.inputMethod.flatMap { Kinds.inputMethodMeta[$0]?.substrate }
        var out: [String] = []
        func put(_ key: String, _ text: String) { if !text.isEmpty { out.append("\(key): \(text)") } }
        func put(_ key: String, _ raw: JSONValue?) { if !Units.isNullish(raw) { put(key, jsString(raw)) } }
        func real(_ raw: JSONValue?) -> String { num(fromStored(jsNumber(raw), scale: Scale.clamp(v["scale"]))) }

        put("name", v["name"])
        if jsTruthy(v["description"]) { put("about", lineBreak.replacing(in: jsString(v["description"])) { _ in " " }) }
        put("substrate", substrate?.rawValue ?? "")
        put("input", v["inputMethod"])
        put("unit", v["unit"])
        let dimension = v["dimension"]?.stringValue, pin = v["unitOverride"]?.stringValue
        if substrate == .number, let dimension, Units.isDimension(dimension) {
            put("measures", dimension)
            if let pin, Units.isUnitOf(pin, dimension) { put("unit pin", pin) }
        }
        put("label", TrackerLabels.labelOf(v["color"]?.stringValue)?.rawValue ?? "")
        if substrate == .number, jsTruthy(v["scale"]) { put("decimals", v["scale"]) }
        if jsTruthy(v["rating"]) {
            put("rating", span(v["rating"]?.objectValue ?? [:]))
        }
        let entry = v["entry"]?.objectValue ?? [:]
        put("bounds", ["min", "max", "step"].compactMap { key in
            Units.isNullish(entry[key]) ? nil : "\(key) \(real(entry[key]))"
        }.joined(separator: " · "))
        for preset in v["presets"]?.arrayValue ?? [] {
            guard let p = preset.objectValue, !Units.isNullish(p["value"]) else { continue }
            let figure = real(p["value"])
            put("preset", "\(jsTruthy(p["label"]) ? jsString(p["label"]) : figure) = \(Units.isString(p["op"], "add") ? "+" : "")\(figure)")
        }
        for c in v["categories"]?.arrayValue ?? [] { put("category", c) }
        for c in v["vocabulary"]?.arrayValue ?? [] { put("choice", c) }
        for f in v["fields"]?.arrayValue ?? [] { put("column", columnLine(f.objectValue ?? [:])) }
        for r in v["rollups"]?.arrayValue ?? [] {
            let r = r.objectValue ?? [:]
            put("rollup", "\(jsString(jsTruthy(r["label"]) ? r["label"] : r["key"])) = \(jsString(r["expr"]))")
        }

        // `goalLine` reads no viewer and no locale.
        let locale = Units.enUS
        let words = GoalText(cal: cal, locale: locale, words: DateWords(locale: locale, cal: cal), viewer: UnitsViewer(system: .metric, did: nil))
        put("goal", words.goalLine(value.goal, scale: goalScale(v), substrate: substrate))

        if let c = v["connection"]?.objectValue, jsTruthy(c["collection"]) {
            let metric = Units.isString(c["metric"], "distinct") ? "unique" : jsTruthy(c["metric"]) ? jsString(c["metric"]) : "count"
            put("connection", [jsString(c["collection"]), metric, jsTruthy(c["field"]) ? jsString(c["field"]) : ""]
                .filter { !$0.isEmpty }.joined(separator: " "))
            if jsTruthy(c["dateField"]) { put("dates", c["dateField"]) }
            for filter in c["filters"]?.arrayValue ?? [] {
                let f = filter.objectValue ?? [:]
                let op = jsTruthy(f["op"]) ? jsString(f["op"]) : "eq"
                var bits = [Units.isNullish(f["path"]) ? nil : jsString(f["path"]), filterLabels.first { $0.op == op }?.label ?? "is"]
                if op != "exists", op != "absent", !Units.isNullish(f["equals"]) { bits.append(jsString(f["equals"])) }
                // A missing path still joins, as "".
                put("filter", bits.filter { $0 != "" }.map { $0 ?? "" }.joined(separator: " "))
            }
        }

        // Only a space is named: a pasted line never writes into one.
        if let space, !space.isEmpty {
            let label = SpaceURI.shortLabel(space)
            put("saved in", label.isEmpty ? "a private space" : label)
        }
        put("visibility", Units.isString(v["visibility"], "public") ? "public" : "unlisted")
        if jsTruthy(v["engagement"]) { put("engagement", v["engagement"]) }

        let share = v["share"]?.objectValue ?? [:]
        if jsTruthy(share["enabled"]) {
            let trigger = share["trigger"]?.stringValue.flatMap { shareTriggers.contains($0) ? $0 : nil } ?? "cadence"
            let every = jsNumber(share["every"])
            let line = trigger == "cadence" ? "every \(jsNumberString(max(1, every.isNaN || every == 0 ? 1 : every))) logs" : "on \(trigger)"
            put("share", share["includeStreak"] == .bool(false) ? "\(line), name only" : line)
        } else if jsTruthy(share["trigger"]) || jsTruthy(share["every"]) {
            put("share", "off")
        }
        return out.joined(separator: "\n")
    }

    /// `specItems(tracker)`: the same lines as items.
    public static func items(_ t: TrackerRef, substrate hint: Substrate? = nil, cal: JSCalendar) -> [SpecItem] {
        // `\s*\n\s*` is one space in `about`, but a name keeps a line break
        // typed into it, and reads as two lines here.
        serialize(t, substrate: hint, cal: cal).unicodeScalars.split(separator: "\n").enumerated().map { i, line in
            // `indexOf` is -1 without a colon: all but the last unit, then all of it.
            let at = line.firstIndex(of: ":")
            let label = String(at.map { line[..<$0] } ?? line.dropLast())
            let value = String(at.map { line[line.index(after: $0)...] } ?? line)
            return SpecItem(key: "\(label)-\(i)", label: label, value: JSText.trim(value))
        }
    }

    private static let lineBreak = JSPattern(#"\s*\n\s*"#)

    private static func columnLine(_ f: JSONObject) -> String {
        var bits = ["\(jsString(jsTruthy(f["label"]) ? f["label"] : f["key"])) - \(jsTruthy(f["type"]) ? jsString(f["type"]) : "number")"]
        if jsTruthy(f["unit"]) { bits.append(jsString(f["unit"])) }
        if jsTruthy(f["scale"]) { bits.append("(\(jsString(f["scale"])) dp)") }
        if !jsTruthy(f["type"]) || Units.isString(f["type"], "number"), let dimension = f["dimension"]?.stringValue, Units.isDimension(dimension) {
            bits.append("measures \(dimension)")
            if let pin = f["unitOverride"]?.stringValue, Units.isUnitOf(pin, dimension) { bits.append("pin \(pin)") }
        }
        if Units.isString(f["type"], "rating") { bits.append("[\(span(f))]") }
        if Units.isString(f["type"], "choice"), let words = f["vocabulary"]?.arrayValue, !words.isEmpty {
            bits.append("[\(words.map { Units.isNullish($0) ? "" : jsString($0) }.joined(separator: " | "))]")
        }
        if jsTruthy(f["required"]) { bits.append("required") }
        return bits.joined(separator: " ")
    }

    /// A rating's "1-5".
    private static func span(_ r: JSONObject) -> String {
        "\(Units.isNullish(r["min"]) ? "1" : jsString(r["min"]))-\(Units.isNullish(r["max"]) ? "5" : jsString(r["max"]))"
    }

    /// The scale a goal's figures are written in: a bound column's own, none
    /// for a count or a total.
    private static func goalScale(_ v: JSONObject) -> Int {
        let goal = v["goal"]?.objectValue ?? [:]
        if Units.isString(goal["basis"], "field"), jsTruthy(goal["key"]) {
            let field = (v["fields"]?.arrayValue ?? []).lazy.compactMap(\.objectValue).first { Units.jsSame($0["key"], goal["key"]) }
            return Scale.clamp(field?["scale"])
        }
        if Units.isString(goal["basis"], "count") || Units.isString(goal["basis"], "rollup") { return 0 }
        return Scale.clamp(v["scale"])
    }

    /// 2, 2.5, 1250: never 2.0000 and never 1.25e3.
    private static func num(_ x: Double) -> String { x.isFinite ? jsNumberString(jsRound(x * 1e6) / 1e6) : "0" }

    // MARK: Reading

    private static let singleKeys: Set<String> = [
        "name", "about", "description", "substrate", "input", "unit", "measures", "unit pin", "label", "colour", "color", "decimals",
        "scale", "rating", "bounds", "goal", "visibility", "engagement", "share", "connection", "dates",
    ]
    private static let measureWords: String = {
        let names = MeasureDimension.pickerOrder.map(\.rawValue)
        return "\(names.dropLast().joined(separator: ", ")) or \(names[names.count - 1])"
    }()
    private static let ratingSpan = JSPattern(#"(-?\d+)\s*(?:-|–|to)\s*(-?\d+)"#)
    private static let boundPart = JSPattern(#"^(min|max|step)\s+(-?\d+(?:\.\d+)?)$"#, ignoringCase: true)
    private static let presetLine = JSPattern(#"^(.*?)\s*=\s*(\+?)(-?\d+(?:\.\d+)?)\s*$"#)
    private static let rollupLine = JSPattern(#"^(.*?)\s*=\s*(.+)$"#)
    private static let boundGoal = JSPattern(#"^\s*\w+\s+field\s+(\S+)"#, ignoringCase: true)
    private static let countedGoal = JSPattern(#"^\s*\w+\s+(count|rollup)\b"#, ignoringCase: true)

    /// `parseSpec(text)`. `cal` places a typed deadline at local midnight.
    public static func parse(_ text: String, cal: JSCalendar) -> SpecParse {
        var errors: [String] = []
        var single: [String: String] = [:]
        var columns: [String] = [], rollupLines: [String] = [], presetLines: [String] = [], filterLines: [String] = []
        var categories: [String] = [], choices: [String] = []

        for line in lines(text) {
            guard let at = line.unicodeScalars.firstIndex(of: ":") else {
                errors.append("Skipped \"\(JSText.utf16Prefix(line, 40))\": every line is a key, a colon, then a value.")
                continue
            }
            let key = GoalText.jsLowerCase(JSText.trim(String(line[..<at])))
            let value = JSText.trim(String(line.unicodeScalars[line.unicodeScalars.index(after: at)...]))
            switch key {
            case "column": columns.append(value)
            case "columns": columns += splitList(value)
            case "rollup": rollupLines.append(value)
            case "preset": presetLines.append(value)
            case "filter": filterLines.append(value)
            case "category": categories.append(value)
            case "categories": categories += splitList(value)
            case "choice": choices.append(value)
            case "choices", "vocabulary": choices += splitList(value)
            // Read, and nothing done: a pasted line never writes into a space.
            case "saved in": break
            case _ where singleKeys.contains(key): single[key] = value
            default: errors.append("Unknown line \"\(key)\".")
            }
        }
        /// A line's value, "" for none (`single.x || ''`).
        func said(_ key: String) -> String { single[key] ?? "" }
        func word(_ key: String) -> String { GoalText.jsLowerCase(JSText.trim(said(key))) }

        let input = word("input")
        let known = InputMethod(rawValue: input).flatMap { Kinds.inputMethodMeta[$0] }
        if !input.isEmpty, known == nil { errors.append("Input: \"\(input)\" is not an input this app knows.") }
        var substrate = Substrate(rawValue: word("substrate"))
        if substrate == nil, !word("substrate").isEmpty { errors.append("Substrate: \"\(word("substrate"))\" is not a kind of tracker.") }
        substrate = substrate ?? known?.substrate ?? (columns.isEmpty ? nil : .dataset)
        if substrate == nil { errors.append("No kind of tracker yet. Add a substrate: or an input: line.") }

        // The measure resolves first, then the decimals, then every number.
        let dimension = measure(said("measures"), substrate, input, connected: !said("connection").isEmpty, &errors)
        let pin = said("unit pin")
        if !pin.isEmpty, dimension == nil { errors.append("Unit pin: only a tracker that measures can pin a unit.") }
        let scale = dimension?.scale ?? (single["decimals"] ?? single["scale"]).flatMap(real).map { Int(max(0, min(6, $0.rounded(.down)))) } ?? 0

        var config: JSONObject = [:]
        if let dimension {
            let word = GoalText.jsLowerCase(dimension.label)
            if !said("unit").isEmpty, !JSText.utf8Equal(said("unit"), dimension.base) {
                errors.append("Unit: a tracker that measures \(word) keeps its figures in \(dimension.base), so \"\(said("unit"))\" was left out.")
            }
            config["unit"] = .string(dimension.base)
            config["dimension"] = .string(dimension.rawValue)
            if !pin.isEmpty {
                if Units.isUnitOf(pin, dimension.rawValue) { config["unitOverride"] = .string(pin) } else {
                    errors.append("Unit pin: \"\(pin)\" is not a unit of \(word).")
                }
            }
        } else if !said("unit").isEmpty {
            config["unit"] = .string(said("unit"))
        }
        // The first of the three that is there, whatever it says.
        let label = GoalText.jsLowerCase(JSText.trim(single["label"] ?? single["colour"] ?? single["color"] ?? ""))
        var color = ""
        if !["", "none", "grey", "gray"].contains(label) {
            if let id = TrackerLabel(rawValue: label) {
                color = id.rawValue
                config["color"] = .string(color)
            } else {
                errors.append("Label: \"\(said("label").isEmpty ? label : said("label"))\" is not one of the colours.")
            }
        }
        if scale != 0 { config["scale"] = .int(scale) }

        if !said("rating").isEmpty {
            if let m = ratingSpan.firstMatch(in: said("rating")) {
                config["rating"] = ["min": whole(m[1]), "max": whole(m[2])]
            } else {
                errors.append("Rating: write it as low-high, like 1-5.")
            }
        }
        var entry: JSONObject = [:]
        for part in said("bounds").unicodeScalars.split(whereSeparator: { $0 == "·" || $0 == "," }) {
            if let m = boundPart.firstMatch(in: JSText.trim(String(part))) { entry[GoalText.jsLowerCase(m[1] ?? "")] = stored(m[2], scale) }
        }
        if !entry.isEmpty { config["entry"] = .object(entry) }

        var presets: [JSONValue] = []
        for line in presetLines {
            guard let m = presetLine.firstMatch(in: line) else {
                errors.append("Preset \"\(line)\": write it as a name, =, then a number.")
                continue
            }
            var preset: JSONObject = ["value": stored(m[3], scale)]
            let name = JSText.trim(m[1] ?? "")
            if !name.isEmpty { preset["label"] = .string(name) }
            if m[2] == "+" { preset["op"] = "add" }
            presets.append(.object(preset))
        }
        if !presets.isEmpty { config["presets"] = .array(presets) }
        // Kept as typed: the draft's builder cleans them.
        if !categories.isEmpty { config["categories"] = .array(categories.map(JSONValue.string)) }
        if !choices.isEmpty { config["vocabulary"] = .array(choices.map(JSONValue.string)) }

        let fields = columnFields(columns, &errors)
        if !fields.isEmpty { config["fields"] = .array(fields.map(JSONValue.object)) }
        var rollups: [JSONValue] = []
        for line in rollupLines {
            guard let m = rollupLine.firstMatch(in: line) else {
                errors.append("Rollup \"\(line)\": write it as a name, =, then a sum of columns.")
                continue
            }
            let name = JSText.trim(m[1] ?? ""), key = slug(name)
            var rollup: JSONObject = ["key": .string(key.isEmpty ? "r\(rollups.count + 1)" : key), "expr": .string(JSText.trim(m[2] ?? ""))]
            if !name.isEmpty { rollup["label"] = .string(name) }
            rollups.append(.object(rollup))
        }
        if !rollups.isEmpty { config["rollups"] = .array(rollups) }

        if var connection = connection(said("connection"), &errors) {
            if !said("dates").isEmpty { connection["dateField"] = .string(said("dates")) }
            let filters = filterLines.compactMap(filter)
            if !filters.isEmpty { connection["filters"] = .array(filters.map(JSONValue.object)) }
            config["connection"] = .object(connection)
        }

        // A goal bound to a column is in that column's decimals.
        var goalScale = scale
        if let m = boundGoal.firstMatch(in: said("goal")) {
            goalScale = fields.first { JSText.utf8Equal($0["key"]?.stringValue ?? "", m[1] ?? "") }?["scale"]?.intValue ?? 0
        } else if countedGoal.matches(said("goal")) {
            goalScale = 0
        }
        let goal = goal(said("goal"), goalScale, cal, &errors)

        // Without a line the account's default answers (D-6).
        let visibility = TrackerVisibility(rawValue: GoalText.jsLowerCase(said("visibility")))
        if visibility == nil, !said("visibility").isEmpty { errors.append("Visibility: \"\(said("visibility"))\" should be public or unlisted.") }
        let who = GoalText.jsLowerCase(said("engagement"))
        let engagement = Engagement(rawValue: who)
        if engagement == nil, !who.isEmpty, who != "default" { errors.append("Engagement: \"\(said("engagement"))\" is not one of the choices.") }

        return SpecParse(ok: substrate != nil, errors: errors, value: SpecValue(
            name: said("name"), description: said("about").isEmpty ? said("description") : said("about"),
            substrate: substrate, inputMethod: input.isEmpty ? nil : input, visibility: visibility, engagement: engagement,
            goal: goal, share: single["share"].map(share), color: color, config: TrackerValue(raw: config)))
    }

    /// `specVerdict(text, errors)`: how much of it was understood.
    public static func verdict(_ text: String, errors: [String] = []) -> SpecVerdict {
        let total = lines(text).count
        let understood = max(0, total - errors.count)
        return SpecVerdict(total: total, understood: understood,
                           text: total > 0 ? "\(understood) of \(total) lines understood" : "Nothing pasted yet")
    }

    /// The lines that say something.
    private static func lines(_ text: String) -> [String] {
        text.unicodeScalars.split(separator: "\n").map { JSText.trim(String($0)) }.filter { !$0.isEmpty && $0.unicodeScalars.first != "#" }
    }

    private static func splitList(_ s: String) -> [String] {
        s.unicodeScalars.split(separator: ",").map { JSText.trim(String($0)) }.filter { !$0.isEmpty }
    }

    /// `isNum(s) ? Number(s) : …`: the number a word is, nil for none.
    private static func real(_ s: String) -> Double? {
        let x = jsNumber(string: s)
        return !JSText.trim(s).isEmpty && x.isFinite ? x : nil
    }

    /// `parseInt(digits, 10)`, as a record holds it.
    private static func whole(_ digits: String?) -> JSONValue { figure(jsNumber(string: digits ?? "")) }

    /// `toStored(Number(s), scale)`, past 64 bits too.
    private static func stored(_ s: String?, _ scale: Int) -> JSONValue { stored(jsNumber(string: s ?? ""), scale) }
    private static func stored(_ x: Double, _ scale: Int) -> JSONValue { figure(jsRound(x * Scale.pow10[Scale.clamp(scale)])) }
    private static func figure(_ x: Double) -> JSONValue { Int(exactly: x).map(JSONValue.int) ?? .double(x) }

    /// A label as a key: "Body weight" is `body_weight`; "" when it has no
    /// ASCII letter or digit.
    private static func slug(_ s: String) -> String {
        let runs = GoalText.jsLowerCase(JSText.trim(s)).unicodeScalars
            .split { !(("a" ... "z").contains($0) || ("0" ... "9").contains($0)) }.map(String.init)
        return String(runs.joined(separator: "_").prefix(64))
    }

    /// A typed measure ("distance", "Weight", "mass"), by id or by label.
    private static func dimensionOf(_ word: String) -> MeasureDimension? {
        let low = GoalText.jsLowerCase(JSText.trim(word))
        return MeasureDimension.pickerOrder.first { $0.rawValue == low || GoalText.jsLowerCase($0.label) == low }
    }

    private static func measure(_ word: String, _ substrate: Substrate?, _ input: String, connected: Bool, _ errors: inout [String]) -> MeasureDimension? {
        guard !word.isEmpty else { return nil }
        guard let dimension = dimensionOf(word) else {
            errors.append("Measures: \"\(word)\" is not something this app measures. Use \(measureWords).")
            return nil
        }
        if let substrate, substrate != .number {
            errors.append("Measures: a \(substrate.rawValue) tracker doesn't measure; its columns can.")
        } else if !input.isEmpty, input != InputMethod.value.rawValue {
            errors.append("Measures: only an amount (input: value) measures.")
        } else if connected {
            // Its figures are in the source's own units.
            errors.append("Measures: a tracker that counts another app's records doesn't measure.")
        } else {
            return dimension
        }
        return nil
    }

    // MARK: A column

    private static let columnName = JSPattern(#"^(.*?)\s*(?:—|–|:|\s-\s)\s*(.*)$"#)
    private static let bracket = JSPattern(#"\[([^\]]*)\]"#)
    private static let places = JSPattern(#"\(\s*(\d+)\s*dp\s*\)"#, ignoringCase: true)
    private static let ratingRange = JSPattern(#"(-?\d+)\s*[-–]\s*(-?\d+)"#)

    private static func columnFields(_ lines: [String], _ errors: inout [String]) -> [JSONObject] {
        var fields: [JSONObject] = []
        var taken: Set<String> = []
        for line in lines {
            guard var field = column(line, &errors) else { continue }
            let own = field["key"]?.stringValue ?? "", key = own.isEmpty ? "f\(fields.count + 1)" : own
            var unique = key, n = 2
            while !taken.insert(unique).inserted {
                unique = "\(key)_\(n)"
                n += 1
            }
            field["key"] = .string(unique)
            fields.append(field)
        }
        return fields
    }

    /// `parseColumn(text)`: "Weight - number kg (1 dp) required",
    /// "Feel - rating [1-10]", "Where - choice [Gym | Home]".
    private static func column(_ text: String, _ errors: inout [String]) -> JSONObject? {
        let raw = JSText.trim(text)
        guard !raw.isEmpty else { return nil }
        let split = columnName.firstMatch(in: raw)
        let label = JSText.trim(split.flatMap { $0[1] } ?? raw)
        var rest = JSText.trim(split.flatMap { $0[2] } ?? "")
        guard !label.isEmpty else { return nil }

        var inner = ""
        if let m = bracket.firstMatch(in: rest) {
            inner = JSText.trim(m[1] ?? "")
            rest = without(m, rest)
        }
        // In one bite, so the words can't read it as a unit.
        var scale = 0
        if let m = places.firstMatch(in: rest) {
            scale = Int(min(6, jsNumber(string: m[1] ?? "")))
            rest = without(m, rest)
        }

        var unit = "", required = false, type: FieldType?, measures: String?, pin: String?
        var words = JSText.words(rest)[...]
        while let word = words.popFirst() {
            let low = GoalText.jsLowerCase(word)
            if type == nil, let known = FieldType(rawValue: low) { type = known } else if low == "required" { required = true }
            else if low == "measures", let next = words.first {
                measures = next
                words.removeFirst()
            } else if low == "pin", let next = words.first {
                pin = next
                words.removeFirst()
            } else if unit.isEmpty { unit = word }
        }
        if type == nil, !rest.isEmpty { errors.append("Column \"\(label)\" has a type this can't read, so it is a number.") }
        let kind = type ?? .number
        var field: JSONObject = ["key": .string(slug(label)), "label": .string(label), "type": .string(kind.rawValue)]
        if required { field["required"] = true }
        if kind == .number || kind == .duration {
            if !unit.isEmpty { field["unit"] = .string(unit) }
            field["scale"] = .int(scale)
        }
        if let measures {
            if kind != .number {
                errors.append("Column \"\(label)\" is a \(kind.rawValue), and only a number column measures.")
            } else if let dimension = dimensionOf(measures) {
                // Its figures are in the base unit, at the dimension's scale.
                field["dimension"] = .string(dimension.rawValue)
                field["unit"] = .string(dimension.base)
                field["scale"] = .int(dimension.scale)
                if let pin {
                    if Units.isUnitOf(pin, dimension.rawValue) { field["unitOverride"] = .string(pin) } else {
                        errors.append("Column \"\(label)\": \"\(pin)\" is not a unit of \(GoalText.jsLowerCase(dimension.label)).")
                    }
                }
            } else {
                errors.append("Column \"\(label)\": \"\(measures)\" is not something this app measures. Use \(measureWords).")
            }
        } else if pin != nil {
            errors.append("Column \"\(label)\": only a column that measures can pin a unit.")
        }
        if kind == .rating {
            let m = ratingRange.firstMatch(in: inner)
            field["min"] = m.map { whole($0[1]) } ?? 1
            field["max"] = m.map { whole($0[2]) } ?? 5
        }
        if kind == .choice {
            let vocabulary = inner.unicodeScalars.split { $0 == "|" || $0 == "," }.map { JSText.trim(String($0)) }.filter { !$0.isEmpty }
            if !vocabulary.isEmpty { field["vocabulary"] = .array(vocabulary.map(JSONValue.string)) }
        }
        return field
    }

    /// The text with a match taken out, a space in its place.
    private static func without(_ m: JSPattern.Match, _ text: String) -> String {
        let units = Array(text.utf16)
        return JSText.trim("\(String(decoding: units[..<m.range.lowerBound], as: UTF16.self)) \(String(decoding: units[m.range.upperBound...], as: UTF16.self))")
    }

    // MARK: A connection, a filter, a share

    private static let nsid = JSPattern(#"^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$"#, ignoringCase: true)

    private static func connection(_ text: String, _ errors: inout [String]) -> JSONObject? {
        let words = JSText.words(text)
        guard let collection = words.first else { return nil }
        if !nsid.matches(collection) {
            errors.append("Connection: \"\(collection)\" doesn't look like a collection id, like app.bsky.feed.post.")
        }
        var metric = "count"
        if words.count > 1 {
            switch GoalText.jsLowerCase(words[1]) {
            case "unique", "distinct": metric = "distinct"
            case "sum": metric = "sum"
            case "count": break
            default: errors.append("Connection: \"\(words[1])\" is not a way to count. Use count, unique or sum.")
            }
        }
        var made: JSONObject = ["collection": .string(collection), "metric": .string(metric)]
        if words.count > 2 { made["field"] = .string(words[2]) }
        return made
    }

    /// `parseFilter(text)`: the longest label found after a space, anywhere:
    /// a path that holds " is" is cut there, as on the web.
    private static func filter(_ text: String) -> JSONObject? {
        let raw = JSText.trim(text)
        guard !raw.isEmpty else { return nil }
        let units = Array(raw.utf16), low = Array(GoalText.jsLowerCase(raw).utf16)
        for (label, op) in filterLabels {
            let mark = Array(" \(label)".utf16)
            guard let at = low.firstRange(of: mark)?.lowerBound else { continue }
            let path = JSText.trim(String(decoding: units.prefix(at), as: UTF16.self))
            if path.isEmpty { continue }
            var filter: JSONObject = ["path": .string(path), "op": .string(op)]
            if op != "exists", op != "absent" {
                filter["equals"] = .string(JSText.trim(String(decoding: units.dropFirst(at + mark.count), as: UTF16.self)))
            }
            return filter
        }
        let words = JSText.words(raw)
        return ["path": .string(words[0]), "op": "eq", "equals": .string(words.dropFirst().joined(separator: " "))]
    }

    private static let everyLogs = JSPattern(#"every\s+(\d+)"#)
    private static let onTrigger = JSPattern(#"on\s+(goal|record|streak|cadence)"#)
    private static let nameOnly = JSPattern("name only|just the name")

    private static func share(_ text: String) -> ShareConfig {
        let raw = GoalText.jsLowerCase(JSText.trim(text))
        if ["", "off", "none", "no"].contains(raw) { return ShareConfig(raw: ["enabled": false]) }
        var share: JSONObject = ["enabled": true, "trigger": "cadence", "every": 1]
        if let m = everyLogs.firstMatch(in: raw) { share["every"] = .int(Int(max(1, min(365, jsNumber(string: m[1] ?? ""))))) }
        if let m = onTrigger.firstMatch(in: raw) { share["trigger"] = .string(m[1] ?? "") }
        if nameOnly.matches(raw) { share["includeStreak"] = false }
        return ShareConfig(raw: share)
    }

    // MARK: A goal

    private static let hours = JSPattern(#"\b(\d+)\s*h(?:\s*(\d+)\s*(?:mins|min|m)?(?!\w))?"#, ignoringCase: true)
    private static let minutes = JSPattern(#"\b(\d+)\s*(?:mins|min|m)(?!\w)"#, ignoringCase: true)
    private static let seconds = JSPattern(#"\b(\d+)\s*s(?!\w)"#, ignoringCase: true)
    private static let noGoal = JSPattern(#"^(?:none|open)\b"#, ignoringCase: true)
    private static let times = JSPattern(#"^[x×]\d+$"#, ignoringCase: true)
    private static let percent = JSPattern(#"^\d+%$"#)
    private static let days = JSPattern(#"^\d+d$"#)
    private static let range = JSPattern(#"(-?\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(-?\d+(?:\.\d+)?)"#)

    /// `secondsWords(text)`: "10h", "2h 15m", "30 min" and "30s" as seconds.
    /// On every goal, a time's or not (fact 18): "reach 10 hours" becomes
    /// "reach 36000ours", which is no number.
    static func secondsWords(_ text: String) -> String {
        func n(_ s: String?) -> Double { jsNumber(string: s ?? "0") }
        let h = hours.replacing(in: text) { jsNumberString(n($0[1]) * 3600 + n($0[2]) * 60) }
        let m = minutes.replacing(in: h) { jsNumberString(n($0[1]) * 60) }
        return seconds.replacing(in: m) { jsNumberString(n($0[1])) }
    }

    private static func goal(_ text: String, _ scale: Int, _ cal: JSCalendar, _ errors: inout [String]) -> Goal? {
        let raw = JSText.trim(secondsWords(text))
        if raw.isEmpty || noGoal.matches(raw) { return nil }
        var words = JSText.words(raw)[...]
        let type = GoalText.jsLowerCase(words.removeFirst())
        guard ["streak", "reach", "range", "limit"].contains(type) else {
            errors.append("Goal: \"\(type)\" is not a kind of goal. Use streak, reach, range or limit.")
            return nil
        }
        var goal: JSONObject = ["type": .string(type)]
        if let basis = words.first.map(GoalText.jsLowerCase), ["value", "count", "field", "rollup"].contains(basis) {
            words.removeFirst()
            goal["basis"] = .string(basis)
            if basis == "field" || basis == "rollup", let key = words.popFirst() { goal["key"] = .string(key) }
        }
        let lows = words.map(GoalText.jsLowerCase)
        let frequencies = ["daily", "weekly", "monthly", "yearly"]

        switch type {
        case "streak":
            var cadence: JSONObject = ["frequency": "daily"]
            for low in lows {
                if frequencies.contains(low) { cadence["frequency"] = .string(low) }
                else if times.matches(low) { cadence["timesPerPeriod"] = figure(max(1, jsNumber(string: String(low.dropFirst())))) }
                else if percent.matches(low) { cadence["rate"] = figure(min(100, jsNumber(string: String(low.dropLast())))) }
            }
            // A streak counts days; what it was bound to is left out.
            return Goal(raw: ["type": "streak", "cadence": .object(cadence)])
        case "range":
            guard let m = range.firstMatch(in: words.joined(separator: " ")) else {
                errors.append("Goal: a range needs a low and a high, like 7-9.")
                return nil
            }
            goal["min"] = stored(m[1], scale)
            goal["max"] = stored(m[2], scale)
        case "limit":
            let target = words.lazy.compactMap(real).first
            if target == nil { errors.append("Goal: a limit needs a number.") }
            goal["targetValue"] = stored(target ?? 0, scale)
            goal["direction"] = "decrease"
            goal["cadence"] = ["frequency": .string(lows.first { frequencies.contains($0) } ?? "daily")]
        default:
            reach(Array(words), lows, scale, cal, &goal, &errors)
        }
        return Goal(raw: goal)
    }

    private static func reach(_ words: [String], _ lows: [String], _ scale: Int, _ cal: JSCalendar, _ goal: inout JSONObject, _ errors: inout [String]) {
        let dates = Dates(cal: cal, words: DateWords(locale: Units.enUS, cal: cal))
        var target: Double?
        var i = 0
        while i < words.count {
            let next = i + 1 < words.count ? words[i + 1] : nil
            defer { i += 1 }
            switch lows[i] {
            case "from" where next.flatMap(real) != nil:
                goal["startValue"] = stored(next, scale)
                i += 1
            case "by" where next != nil:
                let day = next ?? ""
                if let at = day.unicodeScalars.contains("T") ? day : dates.dateToIso(day) { goal["deadline"] = .string(at) } else {
                    errors.append("Goal: \"\(day)\" is not a date. Write it like 2026-10-31.")
                }
                i += 1
            case "per" where next != nil:
                let period = lows[i + 1]
                if days.matches(period) {
                    goal["period"] = "rolling"
                    goal["rollingWindowDays"] = .int(Int(max(1, min(365, jsNumber(string: String(period.dropLast()))))))
                } else if ["day", "week", "month"].contains(period) {
                    goal["period"] = .string(period)
                }
                i += 1
            case "latest", "sum", "mean": goal["aggregation"] = .string(lows[i])
            case "down", "decrease": goal["direction"] = "decrease"
            case "up", "increase": goal["direction"] = "increase"
            case "overall", "current": goal["scope"] = .string(lows[i])
            default: if target == nil { target = real(words[i]) }
            }
        }
        if target == nil { errors.append("Goal: reach needs a number.") }
        goal["targetValue"] = stored(target ?? 0, scale)
        if goal["aggregation"] == "mean", goal["scope"] == nil { goal["scope"] = "current" }
    }
}
