import Foundation

// utils/spec.js (05 §2.8, §5.4): a tracker's whole setup as a dozen
// `key: value` lines, and the parser that reads them back, so a tracker can
// be copied, pasted, mailed to a friend and made again. 22 feeds the
// on-device model's ideas through `Spec.parse` (22 §5).
//
// THE GRAMMAR. One `key: value` per line; the first colon splits it; keys
// are case-insensitive; blank lines and lines starting with `#` are
// ignored; an unknown key is reported and skipped. `parse` never fails:
// every problem is a sentence in `errors`, and what was understood still
// comes back.
//
//   name, about, substrate, input, unit, label (a colour id, or none),
//   decimals (0..6), rating (low-high), bounds (min n · max n · step n),
//   saved in (read-only), visibility, engagement (or default), share (off ·
//   every n logs · on goal|record|streak, optionally ", name only"),
//   connection (<nsid> <count|unique|sum> [field]), dates, goal (none ·
//   streak <freq> [×n] [n%] · reach [basis] <n> [latest|sum|mean] [down]
//   [from n] [by YYYY-MM-DD] [per day|week|month|<n>d] [overall] · range
//   [basis] <lo>-<hi> · limit [basis] <n> [freq]); repeatable: category(ies),
//   choice(s), column, rollup (<name> = <expr>), preset (<label> = [+]<value>),
//   filter (<path> <is|is not|contains|exists|is empty> [value]).
//
// Every number in a spec is a real value; it becomes a scaled integer
// through `decimals` (or a bound column's own `(n dp)`).
//
// The JS's regular expressions have no `u` flag, so `\s` is JS whitespace,
// `\d`, `\w` and `\b` are ASCII, `i` folds ASCII letters only, and `.` is
// any UTF-16 code unit but a line terminator. None is handed to ICU
// (`NSRegularExpression` reads `\b`, `\w`, `\s` and `(?i)` otherwise, and
// no Linux run can vouch for Apple's): each is written out as a
// `CodeUnitPattern`, node for node, and matched by hand over code units,
// backtracking as V8 does. The duration rewrite of a goal is kept exactly
// as the JS has it, quirks included (05 §0 fact 18): `reach 2.5 h` reads
// 2.18.

// MARK: - Answers

/// specItems' rows: a line of `serialize` as `{ key, label, value }`.
public struct SpecItem: Sendable, Hashable, Identifiable {
    /// `${label}-${index}`, unique within the list.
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

/// specVerdict: how much of a pasted spec was understood.
public struct SpecVerdict: Sendable, Hashable {
    /// The lines that are neither blank nor a `#` comment.
    public var total: Int
    public var understood: Int
    /// `9 of 10 lines understood`, or `Nothing pasted yet`.
    public var text: String

    public init(total: Int, understood: Int, text: String) {
        self.total = total
        self.understood = understood
        self.text = text
    }
}

/// `value.config` of a parsed spec: the record-shaped settings, with scaled
/// figures. Every key is optional, absent where the spec did not set it:
/// `unit`, `color` (a label id), `scale` (1...6), `rating` (`min`, `max`),
/// `entry` (`min`, `max`, `step`), `presets`, `categories` and `vocabulary`
/// (as typed: `buildFields` cleans them), `fields`, `rollups`,
/// `connection`.
public struct SpecConfig: LexiconObject {
    public var raw: JSONObject
    public init(raw: JSONObject) { self.raw = raw }

    public var unit: String? { get { read("unit") } set { write("unit", newValue) } }
    public var color: String? { get { read("color") } set { write("color", newValue) } }
    public var scale: Int? { get { read("scale") } set { write("scale", newValue) } }
    public var rating: RatingDef? { get { read("rating") } set { write("rating", newValue) } }
    public var entry: EntryConfig? { get { read("entry") } set { write("entry", newValue) } }
    public var presets: [Preset]? { get { read("presets") } set { write("presets", newValue) } }
    public var categories: [String]? { get { read("categories") } set { write("categories", newValue) } }
    public var vocabulary: [String]? { get { read("vocabulary") } set { write("vocabulary", newValue) } }
    public var fields: [FieldDef]? { get { read("fields") } set { write("fields", newValue) } }
    public var rollups: [RollupDef]? { get { read("rollups") } set { write("rollups", newValue) } }
    public var connection: ConnectionConfig? { get { read("connection") } set { write("connection", newValue) } }
}

/// `value` of a parsed spec, shaped for the create flow
/// (`Drafts.draftFromSpec`). Where the JS holds `''` or `null` this holds
/// nil.
public struct SpecValue: Sendable, Hashable {
    /// `""` for none.
    public var name: String
    /// The `about:` line, else the `description:` line, else `""`.
    public var description: String
    /// nil when no substrate could be found (`ok` is false).
    public var substrate: Substrate?
    /// The `input:` line, lowered. Kept when it names no input method
    /// this app knows (an error says so): the draft then takes the
    /// substrate's first.
    public var inputMethod: String?
    /// nil without a `visibility:` line: the account's default applies
    /// when the tracker is made (D-6).
    public var visibility: TrackerVisibility?
    /// nil for none, and for `default`.
    public var engagement: Engagement?
    public var goal: Goal?
    /// nil without a `share:` line; an empty one is `{ enabled: false }`.
    public var share: ShareConfig?
    /// The label, never grey (nil for none).
    public var color: TrackerLabel?
    public var config: SpecConfig

    public init(name: String = "", description: String = "", substrate: Substrate? = nil, inputMethod: String? = nil,
                visibility: TrackerVisibility? = nil, engagement: Engagement? = nil, goal: Goal? = nil,
                share: ShareConfig? = nil, color: TrackerLabel? = nil, config: SpecConfig = SpecConfig()) {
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

    /// The value as the JS returns it: `substrate`, `engagement` and
    /// `color` are `""` for none, `inputMethod`, `goal` and `share` are
    /// `null`, and `visibility` is left out.
    public var json: JSONObject {
        var out: JSONObject = [
            "name": .string(name), "description": .string(description), "substrate": .string(substrate?.rawValue ?? ""),
            "inputMethod": inputMethod.map(JSONValue.string) ?? .null, "engagement": .string(engagement?.rawValue ?? ""),
            "goal": goal.map { .object($0.raw) } ?? .null, "share": share.map { .object($0.raw) } ?? .null,
            "color": .string(color?.rawValue ?? ""), "config": .object(config.raw),
        ]
        if let visibility { out["visibility"] = .string(visibility.rawValue) }
        return out
    }
}

/// parseSpec's answer.
public struct SpecParse: Sendable, Hashable {
    /// False only when no substrate could be found.
    public var ok: Bool
    /// Each a sentence a person can act on, in the order the JS finds them
    /// (the lines first, then the settings in a fixed order).
    public var errors: [String]
    public var value: SpecValue

    public init(ok: Bool, errors: [String], value: SpecValue) {
        self.ok = ok
        self.errors = errors
        self.value = value
    }
}

// MARK: - Spec

public enum Spec {
    // MARK: Constants (verbatim)

    static let columnTypes = ["number", "text", "choice", "rating", "duration", "toggle"]
    static let frequencies = ["daily", "weekly", "monthly", "yearly"]
    static let aggregations = ["latest", "sum", "mean"]
    static let bases = ["value", "count", "field", "rollup"]
    static let visibilities = ["public", "unlisted"]
    static let engagements = ["everyone", "followers", "following", "mutuals", "nobody"]
    static let shareTriggers = ["cadence", "goal", "record", "streak"]
    /// `is not` before `is`: the longest label first, so `is not` never
    /// reads as `is`.
    static let filterLabels: [(label: String, op: String)] = [
        ("is not", "neq"), ("is empty", "absent"), ("contains", "contains"), ("exists", "exists"), ("is", "eq"),
    ]
    static let filterOpLabel = ["eq": "is", "neq": "is not", "contains": "contains", "exists": "exists", "absent": "is empty"]
    static let singleKeys = [
        "name", "about", "description", "substrate", "input", "unit", "label", "colour", "color", "decimals",
        "scale", "rating", "bounds", "goal", "visibility", "engagement", "share", "connection", "dates",
    ]

    // MARK: Serialize

    /// serializeSpec: a tracker's setup as `key: value` lines joined with
    /// newlines (no newline at the end), in a fixed order: name, about,
    /// substrate, input, unit, label, decimals, rating, bounds, presets,
    /// categories, choices, columns, rollups, goal, connection (dates,
    /// filters), saved in, visibility, engagement, share.
    ///
    /// The substrate is `substrateHint`, else the tracker's, else its
    /// input method's. `saved in` is written only for a tracker in a space.
    /// `cal` and `locale` are the goal line's (a deadline is written as its
    /// local day).
    public static func serialize(_ tracker: TrackerRef?, substrateHint: Substrate? = nil, cal: JSCalendar, locale: Locale) -> String {
        let value = tracker?.value ?? [:]
        let space = tracker?.space.flatMap { $0.isEmpty ? nil : $0 }
        return lines(value, substrateHint ?? tracker?.substrate ?? metaSubstrate(value), space: space, cal: cal, locale: locale)
    }

    /// serializeSpec for a bare record value and a substrate (a draft's
    /// fields, say): the same lines, with no `saved in` (a value does not
    /// say where it lives).
    public static func serialize(value: JSONObject, substrate: Substrate?, cal: JSCalendar, locale: Locale) -> String {
        lines(value, substrate ?? metaSubstrate(value), space: nil, cal: cal, locale: locale)
    }

    /// specItems: the lines as items, for a screen that lists them. Each
    /// is cut at its first colon; a blank line is left out.
    public static func items(_ tracker: TrackerRef?, substrateHint: Substrate? = nil, cal: JSCalendar, locale: Locale) -> [SpecItem] {
        items(ofLines: serialize(tracker, substrateHint: substrateHint, cal: cal, locale: locale))
    }

    /// specItems for a bare value and a substrate.
    public static func items(value: JSONObject, substrate: Substrate?, cal: JSCalendar, locale: Locale) -> [SpecItem] {
        items(ofLines: serialize(value: value, substrate: substrate, cal: cal, locale: locale))
    }

    // MARK: Parse

    /// parseSpec: spec text as a value for the create flow, with scaled
    /// figures. A typed deadline (`by 2026-10-31`) is that day's local
    /// midnight in `cal`.
    public static func parse(_ text: String, cal: JSCalendar) -> SpecParse {
        var errors: [String] = []
        var single: [String: String] = [:]
        var many: [String: [String]] = ["column": [], "rollup": [], "preset": [], "filter": [], "category": [], "choice": []]

        for rawLine in splitLines(text) {
            let line = JSText.trim(rawLine)
            if line.isEmpty || line.utf16.first == hash { continue }
            guard let at = line.unicodeScalars.firstIndex(of: ":") else {
                errors.append("Skipped \"\(JSText.utf16Prefix(line, 40))\": every line is a key, a colon, then a value.")
                continue
            }
            let key = JSText.lowercased(JSText.trim(String(line.unicodeScalars[..<at])))
            let value = JSText.trim(String(line.unicodeScalars[line.unicodeScalars.index(after: at)...]))
            switch key {
            case "column", "rollup", "preset", "filter", "category", "choice": many[key, default: []].append(value)
            case "categories": many["category", default: []].append(contentsOf: splitList(value))
            case "choices", "vocabulary": many["choice", default: []].append(contentsOf: splitList(value))
            case "columns": many["column", default: []].append(contentsOf: splitList(value))
            default:
                if singleKeys.contains(where: { JSText.utf8Equal($0, key) }) {
                    single[key] = value
                } else if JSText.utf8Equal(key, "saved in") {
                    // Recognised so a copied spec round-trips, and inert on
                    // purpose: a pasted line never writes into a space.
                } else {
                    errors.append("Unknown line \"\(key)\".")
                }
            }
        }

        let lowered = JSText.lowercased(JSText.trim(single["input"] ?? ""))
        let inputMethod = lowered.isEmpty ? nil : lowered
        // `INPUT_METHOD_META[inputMethod]`: a plain object, so the two of
        // Object.prototype's keys that are already lower case answer too.
        let inputMeta = inputMethod.flatMap { lexCase($0, InputMethod.self) }.flatMap { Kinds.inputMethodMeta[$0] }
        if let inputMethod, inputMeta == nil, !["constructor", "__proto__"].contains(where: { JSText.utf8Equal($0, inputMethod) }) {
            errors.append("Input: \"\(inputMethod)\" is not an input this app knows.")
        }
        let substrateText = JSText.lowercased(JSText.trim(single["substrate"] ?? ""))
        var substrate: Substrate?
        if !substrateText.isEmpty {
            substrate = lexCase(substrateText, Substrate.self)
            if substrate == nil { errors.append("Substrate: \"\(substrateText)\" is not a kind of tracker.") }
        }
        if substrate == nil, inputMethod != nil { substrate = inputMeta?.substrate }
        if substrate == nil, many["column"]?.isEmpty == false { substrate = .dataset }
        if substrate == nil { errors.append("No kind of tracker yet. Add a substrate: or an input: line.") }

        // Decimals resolve before any number is read: every value in a spec
        // is real. `single.decimals ?? single.scale`: a decimals line wins,
        // even an empty one.
        let scaleRaw = single["decimals"] ?? single["scale"]
        let scale = scaleRaw.flatMap { isNum($0) ? Int(max(0, min(6, jsStringToNumber($0).rounded(.down)))) : nil } ?? 0

        var config: JSONObject = [:]
        if let unit = single["unit"], !unit.isEmpty { config["unit"] = .string(unit) }
        // `single.label ?? single.colour ?? single.color`: the first key
        // present wins, an empty one too.
        let labelRaw = JSText.lowercased(JSText.trim(single["label"] ?? single["colour"] ?? single["color"] ?? ""))
        if !labelRaw.isEmpty, !["none", "grey", "gray"].contains(where: { JSText.utf8Equal($0, labelRaw) }) {
            if let label = TrackerLabels.labels.first(where: { JSText.utf8Equal($0.id.rawValue, labelRaw) }) {
                config["color"] = .string(label.id.rawValue)
            } else {
                let shown = single["label"].flatMap { $0.isEmpty ? nil : $0 } ?? labelRaw
                errors.append("Label: \"\(shown)\" is not one of the colours.")
            }
        }
        if scale != 0 { config["scale"] = .int(scale) }

        if let rating = single["rating"], !rating.isEmpty {
            if let m = Pattern.rating.firstMatch(units(rating)) {
                config["rating"] = .object(["min": number(m.number(1)), "max": number(m.number(2))])
            } else {
                errors.append("Rating: write it as low-high, like 1-5.")
            }
        }

        if let bounds = single["bounds"], !bounds.isEmpty {
            var entry: JSONObject = [:]
            for part in split(bounds, at: [0xB7, comma]) {
                if let m = Pattern.bound.firstMatch(units(JSText.trim(part))) {
                    entry[JSText.lowercased(m.text(1))] = stored(m.number(2), scale)
                }
            }
            if !entry.isEmpty { config["entry"] = .object(entry) }
        }

        var presets: [JSONValue] = []
        for p in many["preset"] ?? [] {
            guard let m = Pattern.preset.firstMatch(units(p)) else {
                errors.append("Preset \"\(p)\": write it as a name, =, then a number.")
                continue
            }
            var preset: JSONObject = ["value": stored(m.number(3), scale)]
            let label = JSText.trim(m.text(1))
            if !label.isEmpty { preset["label"] = .string(label) }
            if m.text(2) == "+" { preset["op"] = .string("add") }
            presets.append(.object(preset))
        }
        if !presets.isEmpty { config["presets"] = .array(presets) }

        if let categories = many["category"], !categories.isEmpty { config["categories"] = .array(categories.map(JSONValue.string)) }
        if let choices = many["choice"], !choices.isEmpty { config["vocabulary"] = .array(choices.map(JSONValue.string)) }

        var fields: [JSONObject] = []
        for c in many["column"] ?? [] {
            guard var f = parseColumn(c, &errors) else { continue }
            let key = (f["key"]?.stringValue).flatMap { $0.isEmpty ? nil : $0 } ?? "f\(fields.count + 1)"
            var uniq = key
            var n = 2
            while fields.contains(where: { JSText.utf8Equal($0["key"]?.stringValue ?? "", uniq) }) {
                uniq = "\(key)_\(n)"
                n += 1
            }
            f["key"] = .string(uniq)
            fields.append(f)
        }
        if !fields.isEmpty { config["fields"] = .array(fields.map(JSONValue.object)) }

        var rollups: [JSONValue] = []
        for r in many["rollup"] ?? [] {
            guard let m = Pattern.rollup.firstMatch(units(r)) else {
                errors.append("Rollup \"\(r)\": write it as a name, =, then a sum of columns.")
                continue
            }
            let label = JSText.trim(m.text(1))
            let key = slug(label)
            var o: JSONObject = ["key": .string(key.isEmpty ? "r\(rollups.count + 1)" : key), "expr": .string(JSText.trim(m.text(2)))]
            if !label.isEmpty { o["label"] = .string(label) }
            rollups.append(.object(o))
        }
        if !rollups.isEmpty { config["rollups"] = .array(rollups) }

        if let connectionText = single["connection"], !connectionText.isEmpty, var conn = parseConnection(connectionText, &errors) {
            if let dates = single["dates"], !dates.isEmpty { conn["dateField"] = .string(dates) }
            let filters = (many["filter"] ?? []).compactMap(parseFilter)
            if !filters.isEmpty { conn["filters"] = .array(filters.map(JSONValue.object)) }
            config["connection"] = .object(conn)
        }

        // A goal bound to a dataset column reads that column's decimals.
        var goalScale = scale
        let goalText = single["goal"] ?? ""
        if let bound = Pattern.goalField.firstMatch(units(goalText)) {
            let key = bound.text(1)
            let field = fields.first { JSText.utf8Equal($0["key"]?.stringValue ?? "", key) }
            goalScale = Scale.clamp(field?["scale"])
        } else if Pattern.goalCountOrRollup.firstMatch(units(goalText)) != nil {
            goalScale = 0
        }
        let goal = goalText.isEmpty ? nil : parseGoal(goalText, scale: goalScale, cal: cal, &errors)

        // No visibility line leaves it unset, so the tracker gets the
        // account's default when it is made (D-6).
        var visibility: TrackerVisibility?
        if let text = single["visibility"], !text.isEmpty {
            visibility = lexCase(JSText.lowercased(text), TrackerVisibility.self)
            if visibility == nil { errors.append("Visibility: \"\(text)\" should be public or unlisted.") }
        }

        var engagement: Engagement?
        if let text = single["engagement"], !text.isEmpty {
            let low = JSText.lowercased(text)
            engagement = lexCase(low, Engagement.self)
            if engagement == nil, !JSText.utf8Equal(low, "default") {
                errors.append("Engagement: \"\(text)\" is not one of the choices.")
            }
        }

        // `single.share != null`: an empty share line is a share that is off.
        let share = single["share"].map { ShareConfig(raw: parseShare($0)) }

        let value = SpecValue(
            name: single["name"] ?? "",
            description: single["about"].flatMap { $0.isEmpty ? nil : $0 } ?? single["description"] ?? "",
            substrate: substrate, inputMethod: inputMethod, visibility: visibility, engagement: engagement,
            goal: goal.map(Goal.init(raw:)), share: share,
            color: (config["color"]?.stringValue).flatMap(TrackerLabel.init(rawValue:)),
            config: SpecConfig(raw: config))
        return SpecParse(ok: substrate != nil, errors: errors, value: value)
    }

    /// specVerdict: `{understood} of {total} lines understood`, counting
    /// one error a line, or `Nothing pasted yet`.
    public static func verdict(_ text: String, errors: [String] = []) -> SpecVerdict {
        let total = splitLines(text).map(JSText.trim).filter { !$0.isEmpty && $0.utf16.first != hash }.count
        let understood = max(0, total - errors.count)
        return SpecVerdict(total: total, understood: understood,
                           text: total > 0 ? "\(understood) of \(total) lines understood" : "Nothing pasted yet")
    }

    // MARK: - Inside: serialize

    /// `INPUT_METHOD_META[v.inputMethod]?.substrate`. The key is the value's
    /// text, as a JS property name is.
    private static func metaSubstrate(_ v: JSONObject) -> Substrate? {
        guard let raw = v["inputMethod"] else { return nil }
        return lexCase(jsString(raw), InputMethod.self).flatMap { Kinds.inputMethodMeta[$0]?.substrate }
    }

    private static func lines(_ v: JSONObject, _ substrate: Substrate?, space: String?, cal: JSCalendar, locale: Locale) -> String {
        let s = Scale.clamp(v["scale"])
        var out: [String] = []
        // put(k, val): skips null, undefined and ''.
        func put(_ key: String, _ value: JSONValue?) {
            guard let value, !value.isNull, value != .string("") else { return }
            out.append("\(key): \(jsString(value))")
        }
        func putText(_ key: String, _ text: String?) {
            put(key, text.map(JSONValue.string))
        }

        put("name", v["name"])
        if jsTruthy(v["description"]) { putText("about", collapseNewlines(jsString(v["description"]))) }
        putText("substrate", substrate?.rawValue)
        put("input", v["inputMethod"])
        put("unit", v["unit"])
        putText("label", labelId(v["color"]))
        if substrate == .number, jsTruthy(v["scale"]) { putText("decimals", jsString(v["scale"])) }
        if jsTruthy(v["rating"]) {
            let r = v["rating"]?.objectValue ?? [:]
            putText("rating", "\(nullish(r["min"]) ?? "1")-\(nullish(r["max"]) ?? "5")")
        }

        let e = jsTruthy(v["entry"]) ? v["entry"]?.objectValue ?? [:] : [:]
        let bounds = [("min", e["min"]), ("max", e["max"]), ("step", e["step"])].compactMap { pair -> String? in
            guard let value = pair.1, !value.isNull else { return nil }
            return "\(pair.0) \(real(value, s))"
        }
        if !bounds.isEmpty { putText("bounds", bounds.joined(separator: " \u{B7} ")) }

        for p in forOf(v["presets"]) {
            let p = p.objectValue ?? [:]
            guard let value = p["value"], !value.isNull else { continue }
            let plus = p["op"]?.stringValue.map { JSText.utf8Equal($0, "add") } == true ? "+" : ""
            putText("preset", "\(jsTruthyText(p["label"]) ?? real(value, s)) = \(plus)\(real(value, s))")
        }
        for c in forOf(v["categories"]) { put("category", c) }
        for c in forOf(v["vocabulary"]) { put("choice", c) }
        for f in forOf(v["fields"]) { putText("column", columnLine(f.objectValue ?? [:])) }
        for r in forOf(v["rollups"]) {
            let r = r.objectValue ?? [:]
            putText("rollup", "\(jsTruthyText(r["label"]) ?? jsString(r["key"])) = \(jsString(r["expr"]))")
        }

        let goal = v["goal"]?.objectValue.map(Goal.init(raw:))
        let goalScale = GoalText.goalScaleOf(TrackerValue(raw: v), goal)
        putText("goal", GoalText(cal: cal, locale: locale).goalLine(goal, scale: goalScale, substrate: substrate))

        if let c = v["connection"]?.objectValue, jsTruthy(c["collection"]) {
            let metric = c["metric"]?.stringValue.map { JSText.utf8Equal($0, "distinct") } == true
                ? "unique" : jsTruthyText(c["metric"]) ?? "count"
            putText("connection", [jsString(c["collection"]), metric, jsTruthyText(c["field"])].compactMap { $0 }.joined(separator: " "))
            if jsTruthy(c["dateField"]) { put("dates", c["dateField"]) }
            for f in forOf(c["filters"]) {
                let f = f.objectValue ?? [:]
                let op = f["op"]?.stringValue
                // FILTER_OP_LABEL[f.op || 'eq'] || 'is', by own key only.
                let label = filterOpLabel[jsTruthyText(f["op"]) ?? "eq"] ?? "is"
                let valueless = op.map { JSText.utf8Equal($0, "exists") || JSText.utf8Equal($0, "absent") } ?? false
                let third: JSONValue? = valueless ? .string("") : nullishValue(f["equals"]) ?? .string("")
                // [path, label, third].filter((x) => x !== '').join(' '):
                // a missing or null path is kept and joins as nothing.
                let parts: [JSONValue?] = [f["path"], .string(label), third].filter { $0 != .string("") }
                putText("filter", parts.map { part in part.map { $0.isNull ? "" : jsString($0) } ?? "" }.joined(separator: " "))
            }
        }

        // Where the record lives is the tracker's, not its value's; printed
        // only for a space (the public repo is everyone's default).
        if let space { putText("saved in", SpaceURI.shortLabel(space).isEmpty ? "a private space" : SpaceURI.shortLabel(space)) }
        putText("visibility", v["visibility"]?.stringValue.map { JSText.utf8Equal($0, "public") } == true ? "public" : "unlisted")
        if jsTruthy(v["engagement"]) { put("engagement", v["engagement"]) }

        let sh = jsTruthy(v["share"]) ? v["share"]?.objectValue ?? [:] : [:]
        if jsTruthy(sh["enabled"]) {
            let triggerText = sh["trigger"]?.stringValue
            let trigger = triggerText.flatMap { t in shareTriggers.first { JSText.utf8Equal($0, t) } } ?? "cadence"
            let line = trigger == "cadence"
                ? "every \(jsNumberString(jsMathMax(1, jsNumberOrOne(jsNumber(sh["every"]))))) logs"
                : "on \(trigger)"
            putText("share", sh["includeStreak"] == .bool(false) ? "\(line), name only" : line)
        } else if jsTruthy(sh["trigger"]) || jsTruthy(sh["every"]) {
            putText("share", "off")
        }

        return out.joined(separator: "\n")
    }

    /// columnLine: a dataset column as the spec writes it, `Weight - number
    /// kg (1 dp) required` (a spaced hyphen, no em dash).
    private static func columnLine(_ f: JSONObject) -> String {
        let type = f["type"]?.stringValue
        func typeIs(_ word: String) -> Bool { type.map { JSText.utf8Equal($0, word) } ?? false }
        var bits = ["\(jsTruthyText(f["label"]) ?? jsString(f["key"])) - \(jsTruthyText(f["type"]) ?? "number")"]
        if let unit = jsTruthyText(f["unit"]) { bits.append(unit) }
        if let scale = jsTruthyText(f["scale"]) { bits.append("(\(scale) dp)") }
        if typeIs("rating") { bits.append("[\(nullish(f["min"]) ?? "1")-\(nullish(f["max"]) ?? "5")]") }
        if typeIs("choice"), jsTruthy(f["vocabulary"]), let words = f["vocabulary"]?.arrayValue, !words.isEmpty {
            bits.append("[\(words.map { $0.isNull ? "" : jsString($0) }.joined(separator: " | "))]")
        }
        if jsTruthy(f["required"]) { bits.append("required") }
        return bits.joined(separator: " ")
    }

    /// labelOf(v.color), as labels.js reads its argument: a string is a
    /// colour, anything else a tracker whose `value.color` is read.
    private static func labelId(_ raw: JSONValue?) -> String? {
        switch raw {
        case .string(let text)?:
            return TrackerLabels.labelOf(text)?.rawValue
        case .object(let tracker)?:
            guard let color = tracker["value"]?.objectValue?["color"], !color.isNull else { return nil }
            return TrackerLabels.labelOf(jsString(color))?.rawValue
        default:
            return nil
        }
    }

    /// `String(description).replace(/\s*\n\s*/g, ' ')`: each run of
    /// whitespace that holds a line feed becomes one space.
    private static func collapseNewlines(_ s: String) -> String {
        string(Pattern.newlineRun.replacingAll(units(s)) { _ in [space] })
    }

    /// specItems over the serialized text: split on `\n`, blank lines
    /// dropped, each cut at its first colon (`indexOf(':')`; a line with
    /// none is cut as `slice(0, -1)` and `slice(0)` cut it).
    private static func items(ofLines text: String) -> [SpecItem] {
        let lines = text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
        return lines.enumerated().map { i, line in
            let all = units(line)
            let at = all.firstIndex(of: colon) ?? -1
            let label = string(Array(all[..<(at >= 0 ? at : max(0, all.count - 1))]))
            let value = JSText.trim(string(Array(all[(at + 1)...])))
            return SpecItem(key: "\(label)-\(i)", label: label, value: value)
        }
    }

    // MARK: - Inside: parse

    /// parseColumn: `Weight - number kg (1 dp) required`, `Mood — rating
    /// [1-5]`, `Kind: choice [a | b]` as a field, or nil for a blank one.
    /// Key order: key, label, type, required, unit, scale, min, max,
    /// vocabulary.
    private static func parseColumn(_ text: String, _ errors: inout [String]) -> JSONObject? {
        let raw = JSText.trim(text)
        if raw.isEmpty { return nil }
        let m = Pattern.column.firstMatch(units(raw))
        let label = JSText.trim(m.map { $0.text(1) } ?? raw)
        var rest = units(JSText.trim(m.map { $0.text(2) } ?? ""))
        if label.isEmpty { return nil }

        var field: JSONObject = ["key": .string(slug(label)), "label": .string(label), "type": .string("number")]

        // `[a | b]` (a choice's vocabulary) or `[1-5]` (a rating's range).
        var inner = ""
        if let bracket = Pattern.bracket.firstMatch(rest) {
            inner = JSText.trim(bracket.text(1))
            rest = cutOut(bracket.range, of: rest)
        }

        // `(2 dp)` comes out in one bite, so the word scan cannot read it as
        // a unit.
        var scale = 0
        if let dp = Pattern.decimalPlaces.firstMatch(rest) {
            scale = Int(max(0, min(6, dp.number(1))))
            rest = cutOut(dp.range, of: rest)
        }

        let restText = string(rest)
        var unit = ""
        var required = false
        var type = ""
        for w in splitWhitespace(restText) where !w.isEmpty {
            let low = JSText.lowercased(w)
            if type.isEmpty, let known = columnTypes.first(where: { JSText.utf8Equal($0, low) }) {
                type = known
                continue
            }
            if JSText.utf8Equal(low, "required") {
                required = true
                continue
            }
            if unit.isEmpty { unit = w }
        }
        if type.isEmpty {
            type = "number"
            if !restText.isEmpty { errors.append("Column \"\(label)\" has a type this can't read, so it is a number.") }
        }
        field["type"] = .string(type)
        if required { field["required"] = .bool(true) }
        if type == "number" || type == "duration" {
            if !unit.isEmpty { field["unit"] = .string(unit) }
            field["scale"] = .int(scale)
        }
        if type == "rating" {
            let r = Pattern.columnRating.firstMatch(units(inner))
            field["min"] = r.map { number($0.number(1)) } ?? .int(1)
            field["max"] = r.map { number($0.number(2)) } ?? .int(5)
        }
        if type == "choice" {
            let vocab = split(inner, at: [pipe, comma]).map(JSText.trim).filter { !$0.isEmpty }
            if !vocab.isEmpty { field["vocabulary"] = .array(vocab.map(JSONValue.string)) }
        }
        return field
    }

    /// `${rest.slice(0, index)} ${rest.slice(index + match.length)}`.trim().
    private static func cutOut(_ range: Range<Int>, of rest: [UInt16]) -> [UInt16] {
        units(JSText.trim(string(Array(rest[..<range.lowerBound]) + [space] + Array(rest[range.upperBound...]))))
    }

    /// parseFilter: `<path> <is|is not|contains|exists|is empty> [value]`.
    /// The words are found in the lowered text, and the text is cut at the
    /// same code unit (as the JS does, though lowering can change a
    /// length); with none, the first word is the path and the rest must
    /// equal it.
    private static func parseFilter(_ text: String) -> JSONObject? {
        let raw = units(JSText.trim(text))
        if raw.isEmpty { return nil }
        let lowered = units(JSText.lowercased(string(raw)))
        for (label, op) in filterLabels {
            guard let at = indexOf(units(" " + label), in: lowered) else { continue }
            let path = JSText.trim(string(slice(raw, 0, at)))
            let value = JSText.trim(string(slice(raw, at + label.utf16.count + 1, raw.count)))
            if path.isEmpty { continue }
            var f: JSONObject = ["path": .string(path), "op": .string(op)]
            if op != "exists" && op != "absent" { f["equals"] = .string(value) }
            return f
        }
        let words = splitWhitespace(string(raw))
        guard let path = words.first, !path.isEmpty else { return nil }
        return ["path": .string(path), "op": .string("eq"), "equals": .string(words.dropFirst().joined(separator: " "))]
    }

    /// parseConnection: `<nsid> [count|unique|sum] [field]`.
    private static func parseConnection(_ text: String, _ errors: inout [String]) -> JSONObject? {
        let words = splitWhitespace(JSText.trim(text)).filter { !$0.isEmpty }
        guard let collection = words.first else { return nil }
        // /^[a-z][a-z0-9-]*(\.[a-z][a-z0-9-]*){2,}$/i, the same test.
        if !Connections.looksLikeNsid(collection) {
            errors.append("Connection: \"\(collection)\" doesn't look like a collection id, like app.bsky.feed.post.")
        }
        var conn: JSONObject = ["collection": .string(collection), "metric": .string("count")]
        let metric = words.count > 1 ? JSText.lowercased(words[1]) : ""
        if metric == "unique" || metric == "distinct" {
            conn["metric"] = .string("distinct")
        } else if metric == "sum" {
            conn["metric"] = .string("sum")
        } else if !metric.isEmpty, metric != "count" {
            errors.append("Connection: \"\(words[1])\" is not a way to count. Use count, unique or sum.")
        }
        if words.count > 2 { conn["field"] = .string(words[2]) }
        return conn
    }

    /// parseShare: `off` (or empty, `none`, `no`), else on: `every n logs`
    /// (1...365), `on goal|record|streak|cadence`, `name only`.
    private static func parseShare(_ text: String) -> JSONObject {
        let raw = JSText.lowercased(JSText.trim(text))
        if ["", "off", "none", "no"].contains(raw) { return ["enabled": .bool(false)] }
        var share: JSONObject = ["enabled": .bool(true), "trigger": .string("cadence"), "every": .int(1)]
        let text = units(raw)
        if let every = Pattern.every.firstMatch(text) { share["every"] = number(max(1, min(365, every.number(1)))) }
        if let on = Pattern.on.firstMatch(text) { share["trigger"] = .string(on.text(1)) }
        if JSText.includes(raw, "name only") || JSText.includes(raw, "just the name") { share["includeStreak"] = .bool(false) }
        return share
    }

    /// secondsWords: a goal's durations as seconds, so a time goal's line
    /// round-trips. Reads the spec voice (`10h`, `2h 15m`, `30m`), the older
    /// spaced one (`10 h`, `2 h 15`, `30 min`) and seconds (`30s`). Three
    /// global passes in order, on every goal whatever its substrate, exactly
    /// as the JS has them: the first's `h` needs no word end, so `10 hours`
    /// reads `36000ours`, and `2.5 h` reads `2.18000`.
    static func secondsWords(_ text: String) -> String {
        var s = units(text)
        s = Pattern.hours.replacingAll(s) { m in
            units(jsNumberString(m.number(1) * 3600 + jsNumberOrZero(m.optionalNumber(2)) * 60))
        }
        s = Pattern.minutes.replacingAll(s) { m in units(jsNumberString(m.number(1) * 60)) }
        s = Pattern.seconds.replacingAll(s) { m in units(jsNumberString(m.number(1))) }
        return string(s)
    }

    /// parseGoal: the goal of a `goal:` line, with figures stored at
    /// `scale`, or nil for none (`none`, `open`, nothing, or a line that is
    /// no goal, which says so in `errors`).
    private static func parseGoal(_ text: String, scale: Int, cal: JSCalendar, _ errors: inout [String]) -> JSONObject? {
        let raw = JSText.trim(secondsWords(text))
        if raw.isEmpty || Pattern.none.firstMatch(units(raw)) != nil || Pattern.open.firstMatch(units(raw)) != nil { return nil }
        var words = ArraySlice(splitWhitespace(raw))
        let type = JSText.lowercased(words.popFirst() ?? "")
        guard ["streak", "reach", "range", "limit"].contains(type) else {
            errors.append("Goal: \"\(type)\" is not a kind of goal. Use streak, reach, range or limit.")
            return nil
        }

        var bind: JSONObject = [:]
        if let first = words.first, let basis = bases.first(where: { JSText.utf8Equal($0, JSText.lowercased(first)) }) {
            words.removeFirst()
            bind["basis"] = .string(basis)
            if basis == "field" || basis == "rollup", let key = words.first, !key.isEmpty {
                words.removeFirst()
                bind["key"] = .string(key)
            }
        }

        if type == "streak" {
            var c: JSONObject = ["frequency": .string("daily")]
            for w in words {
                let low = JSText.lowercased(w)
                if let frequency = frequencies.first(where: { JSText.utf8Equal($0, low) }) {
                    c["frequency"] = .string(frequency)
                } else if Pattern.times.firstMatch(units(low)) != nil {
                    // parseInt(low.slice(1)): the sign is one code unit.
                    c["timesPerPeriod"] = number(max(1, jsStringToNumber(string(Array(units(low).dropFirst())))))
                } else if Pattern.rate.firstMatch(units(low)) != nil {
                    c["rate"] = number(max(0, min(100, jsStringToNumber(string(Array(units(low).dropLast()))))))
                }
            }
            // The basis is dropped: a streak counts days.
            return ["type": .string("streak"), "cadence": .object(c)]
        }

        if type == "range" {
            guard let m = Pattern.range.firstMatch(units(words.joined(separator: " "))) else {
                errors.append("Goal: a range needs a low and a high, like 7-9.")
                return nil
            }
            return bind.merging(["type": .string("range"), "min": stored(m.number(1), scale), "max": stored(m.number(2), scale)]) { $1 }
        }

        if type == "limit" {
            let target = words.first(where: isNum)
            let frequency = words.lazy.map(JSText.lowercased).first { low in frequencies.contains { JSText.utf8Equal($0, low) } }
            if target == nil { errors.append("Goal: a limit needs a number.") }
            return bind.merging([
                "type": .string("limit"),
                "targetValue": stored(jsNumberOrZero(target.map(jsStringToNumber)), scale),
                "direction": .string("decrease"),
                "cadence": .object(["frequency": .string(frequency ?? "daily")]),
            ]) { $1 }
        }

        var g = bind.merging(["type": .string("reach")]) { $1 }
        var target: Double?
        let list = Array(words)
        var i = 0
        while i < list.count {
            let w = list[i]
            let low = JSText.lowercased(w)
            let next = i + 1 < list.count ? list[i + 1] : nil
            defer { i += 1 }
            if low == "from", let next, isNum(next) {
                g["startValue"] = stored(jsStringToNumber(next), scale)
                i += 1
                continue
            }
            if low == "by", let d = next, !d.isEmpty {
                i += 1
                let iso = d.utf16.contains(0x54) ? d : Dates(cal: cal, locale: posix).dateToIso(d)
                if let iso, !iso.isEmpty {
                    g["deadline"] = .string(iso)
                } else {
                    errors.append("Goal: \"\(d)\" is not a date. Write it like 2026-10-31.")
                }
                continue
            }
            if low == "per", let next, !next.isEmpty {
                i += 1
                let p = JSText.lowercased(next)
                if Pattern.rolling.firstMatch(units(p)) != nil {
                    g["period"] = .string("rolling")
                    g["rollingWindowDays"] = number(max(1, min(365, jsStringToNumber(string(Array(units(p).dropLast()))))))
                } else if let period = ["day", "week", "month"].first(where: { JSText.utf8Equal($0, p) }) {
                    g["period"] = .string(period)
                }
                continue
            }
            if let aggregation = aggregations.first(where: { JSText.utf8Equal($0, low) }) {
                g["aggregation"] = .string(aggregation)
                continue
            }
            if low == "down" || low == "decrease" {
                g["direction"] = .string("decrease")
                continue
            }
            if low == "up" || low == "increase" {
                g["direction"] = .string("increase")
                continue
            }
            if low == "overall" || low == "current" {
                g["scope"] = .string(low)
                continue
            }
            if target == nil, isNum(w) { target = jsStringToNumber(w) }
        }
        if target == nil { errors.append("Goal: reach needs a number.") }
        g["targetValue"] = stored(jsNumberOrZero(target), scale)
        if g["aggregation"] == .string("mean"), g["scope"] == nil { g["scope"] = .string("current") }
        return g
    }

    // MARK: - Helpers

    private static let hash: UInt16 = 0x23
    private static let colon: UInt16 = 0x3A
    private static let comma: UInt16 = 0x2C
    private static let pipe: UInt16 = 0x7C
    private static let space: UInt16 = 0x20
    /// dateToIso reads only the calendar; `Dates` asks for a locale too.
    private static let posix = Locale(identifier: "en_US_POSIX")

    /// slug: trimmed, lowered, each run of anything but `a-z0-9` one `_`,
    /// no `_` at either end, at most 64. `""` for a label with no ASCII
    /// letter or digit (`!!!`): the caller names it `f1`, `r2`.
    static func slug(_ s: String) -> String {
        var out: [UInt8] = []
        var inRun = false
        for unit in JSText.lowercased(JSText.trim(s)).utf16 {
            if (0x61...0x7A).contains(unit) || (0x30...0x39).contains(unit) {
                out.append(UInt8(unit))
                inRun = false
            } else if !inRun {
                out.append(UInt8(ascii: "_"))
                inRun = true
            }
        }
        let trimmed = out.drop { $0 == UInt8(ascii: "_") }.reversed().drop { $0 == UInt8(ascii: "_") }.reversed()
        return String(decoding: trimmed.prefix(64), as: UTF8.self)
    }

    /// `num(fromStored(stored, scale))`: a stored figure as its real value,
    /// with six decimals at most (`2`, `2.5`, never `2.0000` or `1.25e3`),
    /// `0` for what is no number.
    private static func real(_ stored: JSONValue, _ scale: Int) -> String {
        let x = fromStored(jsNumber(stored), scale: scale)
        return x.isFinite ? jsNumberString(jsRound(x * 1e6) / 1e6) : "0"
    }

    /// `String(s).trim() !== '' && Number.isFinite(Number(s))`.
    static func isNum(_ s: String) -> Bool {
        !JSText.trim(s).isEmpty && jsStringToNumber(s).isFinite
    }

    /// `toStored(x, scale)`: `Math.round(x * 10 ** scale)`, kept as JS
    /// holds it, past `Int` too.
    private static func stored(_ x: Double, _ scale: Int) -> JSONValue {
        number(jsRound(x * Scale.pow10[Scale.clamp(scale)]))
    }

    /// A JS number as JSON holds it: a whole one inside `Int` is `.int`
    /// (-0 is 0).
    private static func number(_ x: Double) -> JSONValue {
        if x.isFinite, x.rounded(.towardZero) == x, let int = Int(exactly: x) { return .int(int) }
        return .double(x)
    }

    /// `${x ?? fallback}`: the text of a value that is there and not null.
    private static func nullish(_ value: JSONValue?) -> String? {
        nullishValue(value).map(jsString)
    }

    private static func nullishValue(_ value: JSONValue?) -> JSONValue? {
        guard let value, !value.isNull else { return nil }
        return value
    }

    /// `for (const x of v || [])`: a list's items, a string's code points.
    /// A falsy value is none. Anything else truthy makes the JS throw (it is
    /// not iterable); here it is none.
    private static func forOf(_ value: JSONValue?) -> [JSONValue] {
        switch value {
        case .array(let items)?: items
        case .string(let text)?: text.unicodeScalars.map { .string(String($0)) }
        default: []
        }
    }

    /// The case of a lexicon enum whose raw value is these code units.
    private static func lexCase<E: LexEnum>(_ s: String, _ type: E.Type) -> E? {
        E.allCases.first { JSText.utf8Equal($0.rawValue, s) }
    }

    /// `String(text || '').split(/\r?\n/)`. The `\r` a piece keeps is JS
    /// whitespace, which every caller trims.
    private static func splitLines(_ text: String) -> [String] {
        text.unicodeScalars.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
    }

    /// splitList: `split(/[,\n]/)`, each trimmed, the empty ones dropped.
    private static func splitList(_ s: String) -> [String] {
        split(s, at: [comma, 0x0A]).map(JSText.trim).filter { !$0.isEmpty }
    }

    /// `s.split(/[…]/)` on single code units.
    private static func split(_ s: String, at separators: [UInt16]) -> [String] {
        units(s).split(omittingEmptySubsequences: false) { separators.contains($0) }.map { string(Array($0)) }
    }

    /// `s.split(/\s+/)`: the pieces between runs of JS whitespace, an empty
    /// one first or last when the text starts or ends with some.
    private static func splitWhitespace(_ s: String) -> [String] {
        var pieces: [String] = []
        var current = String.UnicodeScalarView()
        var inRun = false
        for scalar in s.unicodeScalars {
            if JSText.isWhitespace(scalar) {
                if !inRun { pieces.append(String(current)); current = String.UnicodeScalarView() }
                inRun = true
            } else {
                current.append(scalar)
                inRun = false
            }
        }
        pieces.append(String(current))
        return pieces
    }

    private static func units(_ s: String) -> [UInt16] { Array(s.utf16) }

    /// Code units back to a string. A lone surrogate, which JS keeps and a
    /// Swift string cannot hold, becomes U+FFFD.
    private static func string(_ u: [UInt16]) -> String { String(decoding: u, as: UTF16.self) }

    /// `s.slice(from, to)` by code unit, clamped.
    private static func slice(_ s: [UInt16], _ from: Int, _ to: Int) -> [UInt16] {
        let a = max(0, min(from, s.count))
        let b = max(a, min(to, s.count))
        return Array(s[a..<b])
    }

    /// `haystack.indexOf(needle)` by code unit.
    private static func indexOf(_ needle: [UInt16], in haystack: [UInt16]) -> Int? {
        guard needle.count <= haystack.count else { return nil }
        for start in 0...(haystack.count - needle.count) where haystack[start..<(start + needle.count)].elementsEqual(needle) {
            return start
        }
        return nil
    }
}

// MARK: - The patterns of spec.js

private typealias P = CodeUnitPattern.Node

extension Spec {
    enum Pattern {
        static let digits = P.plus(.digit)
        /// `-?\d+`
        static let integer = P.seq([.opt(.lit("-")), digits])
        /// `-?\d+(?:\.\d+)?`
        static let decimal = P.seq([.opt(.lit("-")), digits, .opt(.seq([.lit("."), digits]))])

        /// `/\s*\n\s*/g`
        static let newlineRun = CodeUnitPattern(.seq([.star(.space), .lit("\n"), .star(.space)]))
        /// `/(-?\d+)\s*(?:-|–|to)\s*(-?\d+)/`
        static let rating = CodeUnitPattern(.seq([
            .group(1, integer), .star(.space), .alt([.lit("-"), .lit("\u{2013}"), .lit("to")]), .star(.space), .group(2, integer),
        ]))
        /// `/^(min|max|step)\s+(-?\d+(?:\.\d+)?)$/i`
        static let bound = CodeUnitPattern(.seq([
            .start, .group(1, .alt([.lit("min", fold: true), .lit("max", fold: true), .lit("step", fold: true)])),
            .plus(.space), .group(2, decimal), .end,
        ]))
        /// `/^(.*?)\s*=\s*(\+?)(-?\d+(?:\.\d+)?)\s*$/`
        static let preset = CodeUnitPattern(.seq([
            .start, .group(1, .lazyStar(.dot)), .star(.space), .lit("="), .star(.space),
            .group(2, .opt(.lit("+"))), .group(3, decimal), .star(.space), .end,
        ]))
        /// `/^(.*?)\s*=\s*(.+)$/`
        static let rollup = CodeUnitPattern(.seq([
            .start, .group(1, .lazyStar(.dot)), .star(.space), .lit("="), .star(.space), .group(2, .plus(.dot)), .end,
        ]))
        /// `/^(.*?)\s*(?:—|–|:|\s-\s)\s*(.*)$/`
        static let column = CodeUnitPattern(.seq([
            .start, .group(1, .lazyStar(.dot)), .star(.space),
            .alt([.lit("\u{2014}"), .lit("\u{2013}"), .lit(":"), .seq([.unit(.space), .lit("-"), .unit(.space)])]),
            .star(.space), .group(2, .star(.dot)), .end,
        ]))
        /// `/\[([^\]]*)\]/`
        static let bracket = CodeUnitPattern(.seq([.lit("["), .group(1, .star(.not(0x5D))), .lit("]")]))
        /// `/\(\s*(\d+)\s*dp\s*\)/i`
        static let decimalPlaces = CodeUnitPattern(.seq([
            .lit("("), .star(.space), .group(1, digits), .star(.space), .lit("dp", fold: true), .star(.space), .lit(")"),
        ]))
        /// `/(-?\d+)\s*[-–]\s*(-?\d+)/`
        static let columnRating = CodeUnitPattern(.seq([
            .group(1, integer), .star(.space), .unit(.any([0x2D, 0x2013])), .star(.space), .group(2, integer),
        ]))
        /// `/every\s+(\d+)/`
        static let every = CodeUnitPattern(.seq([.lit("every"), .plus(.space), .group(1, digits)]))
        /// `/on\s+(goal|record|streak|cadence)/`
        static let on = CodeUnitPattern(.seq([
            .lit("on"), .plus(.space), .group(1, .alt([.lit("goal"), .lit("record"), .lit("streak"), .lit("cadence")])),
        ]))
        /// `/^\s*\w+\s+field\s+(\S+)/i`
        static let goalField = CodeUnitPattern(.seq([
            .start, .star(.space), .plus(.word), .plus(.space), .lit("field", fold: true), .plus(.space), .group(1, .plus(.notSpace)),
        ]))
        /// `/^\s*\w+\s+(count|rollup)\b/i`
        static let goalCountOrRollup = CodeUnitPattern(.seq([
            .start, .star(.space), .plus(.word), .plus(.space),
            .group(1, .alt([.lit("count", fold: true), .lit("rollup", fold: true)])), .boundary,
        ]))
        static let minuteWords = P.alt([.lit("mins", fold: true), .lit("min", fold: true), .lit("m", fold: true)])
        /// `/\b(\d+)\s*h(?:\s*(\d+)\s*(?:mins|min|m)?(?!\w))?/gi`
        static let hours = CodeUnitPattern(.seq([
            .boundary, .group(1, digits), .star(.space), .lit("h", fold: true),
            .opt(.seq([.star(.space), .group(2, digits), .star(.space), .opt(minuteWords), .notAhead(.unit(.word))])),
        ]))
        /// `/\b(\d+)\s*(?:mins|min|m)(?!\w)/gi`
        static let minutes = CodeUnitPattern(.seq([
            .boundary, .group(1, digits), .star(.space), minuteWords, .notAhead(.unit(.word)),
        ]))
        /// `/\b(\d+)\s*s(?!\w)/gi`
        static let seconds = CodeUnitPattern(.seq([
            .boundary, .group(1, digits), .star(.space), .lit("s", fold: true), .notAhead(.unit(.word)),
        ]))
        /// `/^none\b/i`, `/^open\b/i`
        static let none = CodeUnitPattern(.seq([.start, .lit("none", fold: true), .boundary]))
        static let open = CodeUnitPattern(.seq([.start, .lit("open", fold: true), .boundary]))
        /// `/^[x×]\d+$/i`
        static let times = CodeUnitPattern(.seq([.start, .unit(.any([0x78, 0x58, 0xD7])), digits, .end]))
        /// `/^\d+%$/`
        static let rate = CodeUnitPattern(.seq([.start, digits, .lit("%"), .end]))
        /// `/(-?\d+(?:\.\d+)?)\s*(?:-|–|—|to)\s*(-?\d+(?:\.\d+)?)/`
        static let range = CodeUnitPattern(.seq([
            .group(1, decimal), .star(.space), .alt([.lit("-"), .lit("\u{2013}"), .lit("\u{2014}"), .lit("to")]),
            .star(.space), .group(2, decimal),
        ]))
        /// `/^\d+d$/`
        static let rolling = CodeUnitPattern(.seq([.start, digits, .lit("d"), .end]))
    }
}

// MARK: - CodeUnitPattern

/// A JS regular expression without the `u` flag, written out as nodes and
/// matched by hand over UTF-16 code units, the units such a JS regex reads
/// (05 §2.0.3). Matching backtracks in the JS's order (a greedy repeat
/// tries the longest run first, a lazy one the shortest, alternatives in
/// order, the leftmost start wins), so captures come out as V8's.
///
/// Classes are the JS's without `u`: `\d` and `\w` ASCII, `\s` JS
/// whitespace (`JSText.isWhitespace`), `.` any unit but a line terminator,
/// and `fold` (the `i` flag) folds ASCII letters only. Nothing reaches ICU.
struct CodeUnitPattern: Sendable {
    /// One code unit's test.
    struct UnitClass: Sendable {
        let test: @Sendable (UInt16) -> Bool

        /// `\d`
        static let digit = UnitClass { $0 >= 0x30 && $0 <= 0x39 }
        /// `\s`
        static let space = UnitClass { isSpace($0) }
        /// `\S`
        static let notSpace = UnitClass { !isSpace($0) }
        /// `\w`: `[A-Za-z0-9_]`
        static let word = UnitClass { isWord($0) }
        /// `.`: anything but `\n`, `\r`, U+2028 and U+2029.
        static let dot = UnitClass { $0 != 0x0A && $0 != 0x0D && $0 != 0x2028 && $0 != 0x2029 }
        /// `[^x]`
        static func not(_ unit: UInt16) -> UnitClass { UnitClass { $0 != unit } }
        /// `[xyz]`
        static func any(_ units: [UInt16]) -> UnitClass { UnitClass { units.contains($0) } }

        static func isSpace(_ unit: UInt16) -> Bool {
            Unicode.Scalar(unit).map(JSText.isWhitespace) ?? false
        }

        static func isWord(_ unit: UInt16) -> Bool {
            (0x30...0x39).contains(unit) || (0x41...0x5A).contains(unit) || (0x61...0x7A).contains(unit) || unit == 0x5F
        }
    }

    indirect enum Node: Sendable {
        /// One unit of a class.
        case unit(UnitClass)
        /// Literal units; `fold` matches ASCII letters in either case.
        case text([UInt16], fold: Bool)
        case seq([Node])
        /// `a|b`, tried in order.
        case alt([Node])
        /// `x{min,max}`, greedy or lazy.
        case rep(Node, min: Int, max: Int?, greedy: Bool)
        /// `( )`, capture number `n` (from 1).
        case group(Int, Node)
        /// `(?!x)`
        case notAhead(Node)
        /// `\b`
        case boundary
        /// `^`, without the `m` flag.
        case start
        /// `$`, without the `m` flag.
        case end

        static func lit(_ s: String, fold: Bool = false) -> Node { .text(Array(s.utf16), fold: fold) }
        static func star(_ c: UnitClass) -> Node { .rep(.unit(c), min: 0, max: nil, greedy: true) }
        static func plus(_ c: UnitClass) -> Node { .rep(.unit(c), min: 1, max: nil, greedy: true) }
        static func lazyStar(_ c: UnitClass) -> Node { .rep(.unit(c), min: 0, max: nil, greedy: false) }
        static func opt(_ n: Node) -> Node { .rep(n, min: 0, max: 1, greedy: true) }
    }

    /// A match: where it is, and where each capture is (nil for a group
    /// that took no part).
    struct Match {
        let units: [UInt16]
        let range: Range<Int>
        let groups: [Range<Int>?]

        /// Capture `n`'s text, `""` when it took no part.
        func text(_ n: Int) -> String {
            guard n < groups.count, let r = groups[n] else { return "" }
            return String(decoding: units[r], as: UTF16.self)
        }

        /// `Number(m[n])` of a capture that took part.
        func number(_ n: Int) -> Double {
            jsStringToNumber(text(n))
        }

        /// `Number(m[n])`, nil (undefined) for a group that took no part.
        func optionalNumber(_ n: Int) -> Double? {
            guard n < groups.count, groups[n] != nil else { return nil }
            return number(n)
        }
    }

    let root: Node
    /// One more than the highest capture number.
    let slots: Int

    init(_ root: Node) {
        self.root = root
        self.slots = Self.highestGroup(root) + 1
    }

    /// `s.match(re)` without `g`: the leftmost match, or nil.
    func firstMatch(_ s: [UInt16], from start: Int = 0) -> Match? {
        var at = start
        while at <= s.count {
            var found: Match?
            let begin = at
            _ = Self.match(root, s, at, Array(repeating: nil, count: slots)) { end, caps in
                found = Match(units: s, range: begin..<end, groups: caps)
                return true
            }
            if let found { return found }
            at += 1
        }
        return nil
    }

    /// `s.replace(re /g, fn)`: every match, left to right and not
    /// overlapping, replaced by what `with` makes of it.
    func replacingAll(_ s: [UInt16], with replacement: (Match) -> [UInt16]) -> [UInt16] {
        var out: [UInt16] = []
        var copied = 0
        var at = 0
        while at <= s.count, let m = firstMatch(s, from: at) {
            out += s[copied..<m.range.lowerBound]
            out += replacement(m)
            copied = m.range.upperBound
            at = m.range.isEmpty ? m.range.upperBound + 1 : m.range.upperBound
        }
        out += s[copied...]
        return out
    }

    // MARK: Matching

    private typealias Caps = [Range<Int>?]

    /// Does `node` match at `i`, with `k` true of where it ends and the
    /// captures so far? `k` is the rest of the pattern, so a part that can
    /// end in several places is tried at each, in the JS's order.
    private static func match(_ node: Node, _ s: [UInt16], _ i: Int, _ caps: Caps, _ k: (Int, Caps) -> Bool) -> Bool {
        switch node {
        case .unit(let cls):
            return i < s.count && cls.test(s[i]) && k(i + 1, caps)
        case .text(let wanted, let fold):
            guard i + wanted.count <= s.count else { return false }
            for (offset, unit) in wanted.enumerated() where !same(s[i + offset], unit, fold: fold) { return false }
            return k(i + wanted.count, caps)
        case .seq(let nodes):
            return matchAll(nodes[...], s, i, caps, k)
        case .alt(let options):
            for option in options where match(option, s, i, caps, k) { return true }
            return false
        case .rep(let inner, let min, let max, let greedy):
            if case .unit(let cls) = inner {
                // One unit at a time: count the run, then try the rest
                // after each length, longest first when greedy.
                let limit = max.map { Swift.min(s.count, i + $0) } ?? s.count
                var end = i
                while end < limit, cls.test(s[end]) { end += 1 }
                guard end - i >= min else { return false }
                if greedy {
                    for n in stride(from: end, through: i + min, by: -1) where k(n, caps) { return true }
                } else {
                    for n in (i + min)...end where k(n, caps) { return true }
                }
                return false
            }
            return repeated(inner, min: min, max: max, greedy: greedy, count: 0, s, i, caps, k)
        case .group(let index, let inner):
            return match(inner, s, i, caps) { j, inside in
                var caps = inside
                caps[index] = i..<j
                return k(j, caps)
            }
        case .notAhead(let inner):
            return !match(inner, s, i, caps, { _, _ in true }) && k(i, caps)
        case .boundary:
            let before = i > 0 && UnitClass.isWord(s[i - 1])
            let after = i < s.count && UnitClass.isWord(s[i])
            return before != after && k(i, caps)
        case .start:
            return i == 0 && k(i, caps)
        case .end:
            return i == s.count && k(i, caps)
        }
    }

    private static func matchAll(_ nodes: ArraySlice<Node>, _ s: [UInt16], _ i: Int, _ caps: Caps, _ k: (Int, Caps) -> Bool) -> Bool {
        guard let first = nodes.first else { return k(i, caps) }
        return match(first, s, i, caps) { j, c in matchAll(nodes.dropFirst(), s, j, c, k) }
    }

    /// A repeat of a node wider than one unit (`(?:\.\d+)?`).
    private static func repeated(_ inner: Node, min: Int, max: Int?, greedy: Bool, count: Int,
                                 _ s: [UInt16], _ i: Int, _ caps: Caps, _ k: (Int, Caps) -> Bool) -> Bool {
        if count < min { return once(inner, min: min, max: max, greedy: greedy, count: count, s, i, caps, k) }
        if greedy {
            return once(inner, min: min, max: max, greedy: greedy, count: count, s, i, caps, k) || k(i, caps)
        }
        return k(i, caps) || once(inner, min: min, max: max, greedy: greedy, count: count, s, i, caps, k)
    }

    /// One more time round a repeat, then the rest of it.
    private static func once(_ inner: Node, min: Int, max: Int?, greedy: Bool, count: Int,
                             _ s: [UInt16], _ i: Int, _ caps: Caps, _ k: (Int, Caps) -> Bool) -> Bool {
        if let max, count >= max { return false }
        return match(inner, s, i, caps) { j, c in
            // As in the JS: once the minimum is met, a time round that
            // takes nothing is no match.
            if j == i && count >= min { return false }
            return repeated(inner, min: min, max: max, greedy: greedy, count: count + 1, s, j, c, k)
        }
    }

    /// The `i` flag without `u`: a letter matches its other case when both
    /// are ASCII.
    private static func same(_ a: UInt16, _ b: UInt16, fold: Bool) -> Bool {
        if a == b { return true }
        guard fold else { return false }
        func lower(_ u: UInt16) -> UInt16 { (0x41...0x5A).contains(u) ? u + 0x20 : u }
        return lower(a) == lower(b) && (0x61...0x7A).contains(lower(a))
    }

    private static func highestGroup(_ node: Node) -> Int {
        switch node {
        case .group(let index, let inner): Swift.max(index, highestGroup(inner))
        case .seq(let nodes), .alt(let nodes): nodes.map(highestGroup).max() ?? 0
        case .rep(let inner, _, _, _), .notAhead(let inner): highestGroup(inner)
        case .unit, .text, .boundary, .start, .end: 0
        }
    }
}
