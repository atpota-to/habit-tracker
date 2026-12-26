// A form's columns and totals edited as a whole (docs/ios/port/
// 05-utils-trackers.md §2.3.4, §2.3.5; `src/utils/trackerForm.js`): new rows
// for a draft, keeping what points at them. A column not saved yet has no key
// of its own (its name gives it one), so a rename has to be followed by the
// totals worked out from it, the goal and the metrics. And what a Save would
// remove or break, said before it writes.

import Foundation

/// What a Save would drop, by name: columns, totals, and the stored metrics
/// that would stop working (those are kept, and said).
public struct RemovedParts: Sendable, Hashable {
    public var columns: [String]
    public var totals: [String]
    public var metrics: [String]

    public init(columns: [String] = [], totals: [String] = [], metrics: [String] = []) {
        self.columns = columns
        self.totals = totals
        self.metrics = metrics
    }

    public var isEmpty: Bool { columns.isEmpty && totals.isEmpty && metrics.isEmpty }
}

extension TrackerForm {
    /// The rows that had one key and now have another, by the old one.
    private struct Renames {
        private var now: [CodeUnits: String] = [:]

        /// `rows` are `(id, key now)`; `before` the same as they were, a row
        /// with no id left out.
        init(from before: [(id: String, key: String)], to rows: [(id: String, key: String)]) {
            var was: [CodeUnits: String] = [:]
            for row in before where !row.id.isEmpty { was[CodeUnits(row.id)] = row.key }
            for row in rows {
                guard let old = was[CodeUnits(row.id)], !old.isEmpty, !row.key.isEmpty,
                      !JSText.utf8Equal(old, row.key) else { continue }
                now[CodeUnits(old)] = row.key
            }
        }

        var isEmpty: Bool { now.isEmpty }
        subscript(key: String) -> String? { now[CodeUnits(key)] }
        subscript(key: JSONValue?) -> String? { key?.stringValue.flatMap { self[$0] } }

        /// A total's expression with each name in it (`IDENT`) followed.
        func following(_ expr: String) -> String {
            func isLetter(_ b: UInt8) -> Bool { (b | 0x20) >= 0x61 && (b | 0x20) <= 0x7A || b == 0x5F }
            var out: [UInt8] = [], word: [UInt8] = []
            func flush() {
                guard !word.isEmpty else { return }
                let name = String(decoding: word, as: UTF8.self)
                out += (self[name] ?? name).utf8
                word = []
            }
            for b in expr.utf8 {
                if isLetter(b) || (!word.isEmpty && b >= 0x30 && b <= 0x39) {
                    word.append(b)
                } else {
                    flush()
                    out.append(b)
                }
            }
            flush()
            return String(decoding: out, as: UTF8.self)
        }
    }

    /// `setColumns(draft, rows)`: a form's columns. Its totals, its goal and
    /// its metrics follow a new column's name. A column that stops measuring
    /// (its type changed) gives the goal on it the figure Something else
    /// would, and its typed unit and precision back where the row has none (a
    /// `.null` scale, a blank unit). A free-text one at another precision
    /// keeps what a goal or a target on it reads, stored at the new one.
    public static func setColumns(_ d: TrackerDraft, _ rows: [FieldDraftRow], system: UnitSystem) -> TrackerDraft {
        let prev = d.config.fields ?? [], goal = d.goal
        let renames = Renames(from: prev.map { ($0.id, rowKey($0)) }, to: rows.map { ($0.id, rowKey($0)) })
        // Columns by id: the last one with an id wins, as in a JS Map.
        var prevById: [CodeUnits: FieldDraftRow] = [:]
        for row in prev where !row.id.isEmpty { prevById[CodeUnits(row.id)] = row }
        // The moves of the columns that stopped measuring, or changed their
        // precision, by their old keys.
        var columnMoves: [(key: String, move: FigureMove)] = []
        let next = rows.map { row -> FieldDraftRow in
            guard let old = prevById[CodeUnits(row.id)], columnMeasure(row, system: system) == nil else { return row }
            func moves(_ move: @escaping FigureMove) {
                let key = rowKey(old)
                if !key.isEmpty { columnMoves.append((key, move)) }
            }
            guard columnMeasure(old, system: system) != nil else {
                let from = columnPlaces(old), to = columnPlaces(row)
                if from != to, storesFigures(old), storesFigures(row) { moves(rescale(from, to)) }
                return row
            }
            guard let back = remeasure(MeasureSpec(old), "", nil, system) else { return row }
            var out = row
            if row.scale.isNull { out.scale = back.spec.scale ?? 0 }
            if let move = back.move, let from = back.places {
                let to = columnPlaces(out)
                moves(from == to ? move : { move($0).flatMap(rescale(from, to)) })
            }
            // A duration has a unit of its own.
            if row.type != "duration", JSText.trim(row.unit).isEmpty { out.unit = back.spec.unit ?? "" }
            return out
        }
        var out = d
        out.config.fields = next
        if !renames.isEmpty {
            out.config.rollups = d.config.rollups.map { totals in
                totals.map { row in
                    var out = row
                    out.expr = renames.following(row.expr)
                    return out
                }
            }
        }
        let before: FormSide = (d.config.rollups ?? [], prev), after: FormSide = (out.config.rollups ?? [], next)
        if let g = goal?.raw {
            if Units.isString(g["basis"], "field") {
                if let now = renames[g["key"]] { out.goal?.raw["key"] = .string(now) }
                if let move = columnMoves.last(where: { Units.isString(g["key"], $0.key) })?.move {
                    out.goal = moveGoal(out.goal, move)
                }
            } else if Units.isString(g["basis"], "rollup") {
                out.goal = moveGoal(goal, rollupMove(g["key"], before: before, after: after, system: system))
            }
        }
        out.metrics = columnMetrics(d.metrics, prev: prev, next: next, renames: renames, moves: columnMoves, before: before,
                                    after: after, system: system)
        return out
    }

    /// `columnsMetrics`: a ratio loses its target when a column it divides
    /// changed its type or its measure (it is seconds a metre only while both
    /// stay what they were); the rest move and are followed as the goal is.
    private static func columnMetrics(_ metrics: [MetricDef]?, prev: [FieldDraftRow], next: [FieldDraftRow], renames: Renames,
                                      moves: [(key: String, move: FigureMove)], before: FormSide, after: FormSide,
                                      system: UnitSystem) -> [MetricDef]? {
        guard let metrics, !metrics.isEmpty else { return metrics }
        func what(_ row: FieldDraftRow) -> [String?] {
            [row.type.isEmpty ? "number" : row.type, columnMeasure(row, system: system)?.dimension]
        }
        let changed = prev.compactMap { old -> String? in
            guard !old.id.isEmpty, let now = next.last(where: { JSText.utf8Equal($0.id, old.id) }), what(old) != what(now)
            else { return nil }
            let key = rowKey(old)
            return key.isEmpty ? nil : key
        }
        var out = dropTargets(metrics) { isRatio($0, over: changed) }
        for (key, move) in moves { out = moveTargets(out, { isOnColumn($0, key) }) { _ in move } }
        if !renames.isEmpty {
            out = out?.map { m in
                let ratio = Units.isString(m.raw["basis"], "ratio")
                guard ratio || Units.isString(m.raw["basis"], "field") else { return m }
                var out = m
                if let field = renames[m.raw["field"]] { out.raw["field"] = .string(field) }
                if ratio, let over = renames[m.raw["over"]] { out.raw["over"] = .string(over) }
                return out
            }
        }
        return moveTotals(out, before: before, after: after, system: system)
    }

    /// `setTotals(draft, rows)`: a form's totals. A goal or a metric on a new
    /// one follows its name, and its target reads the same when the total now
    /// measures otherwise.
    public static func setTotals(_ d: TrackerDraft, _ rows: [RollupDraftRow], system: UnitSystem) -> TrackerDraft {
        let prev = d.config.rollups ?? [], fields = d.config.fields ?? []
        var was: [CodeUnits: String] = [:]
        for row in prev where !row.id.isEmpty { was[CodeUnits(row.id)] = rowKey(row) }

        /// Where a total's `key` goes, and how a figure on it moves.
        func followed(_ key: String, chained: Bool) -> (key: String, move: FigureMove?) {
            var now = key
            for row in rows {
                guard let old = was[CodeUnits(row.id)], !old.isEmpty else { continue }
                let name = rowKey(row)
                // The goal follows a chain of renames as it goes; a metric
                // only its own.
                if JSText.utf8Equal(old, chained ? now : key), !name.isEmpty, !JSText.utf8Equal(name, old) { now = name }
            }
            guard let wasRow = prev.first(where: { JSText.utf8Equal(rowKey($0), key) }) else { return (now, nil) }
            let same = wasRow.id.isEmpty ? nil : rows.first { JSText.utf8Equal($0.id, wasRow.id) }
            guard let nowRow = same ?? rows.first(where: { JSText.utf8Equal(rowKey($0), now) }) else { return (now, nil) }
            return (now, totalMove(from: DatasetSchema.inferRollupDimension(wasRow.expr, fields: fields),
                                   to: DatasetSchema.inferRollupDimension(nowRow.expr, fields: fields), system: system))
        }

        var out = d
        out.config.rollups = rows
        if let g = d.goal, Units.isString(g.raw["basis"], "rollup"), let key = g.raw["key"]?.stringValue {
            let next = followed(key, chained: true)
            if next.key != key { out.goal?.raw["key"] = .string(next.key) }
            out.goal = moveGoal(out.goal, next.move)
        }
        out.metrics = d.metrics?.map { m in
            guard Units.isString(m.raw["basis"], "rollup"), let key = m.raw["field"]?.stringValue else { return m }
            let next = followed(key, chained: false)
            var out = m
            if next.key != key { out.raw["field"] = .string(next.key) }
            return moveTargets([out], { _ in true }) { _ in next.move }?.first ?? out
        }
        return out
    }

    /// `removedParts(tracker, draft)`: the names of the stored columns and
    /// totals a settings Save would remove, and of the stored metrics it would
    /// break. A total goes too when a column it is worked out from does.
    public static func removedParts(_ t: TrackerRef, _ d: TrackerDraft, viewer: UnitsViewer) -> RemovedParts {
        /// The stored rows of a list whose key isn't in `keys`, by name.
        func gone(_ list: String, _ keys: Set<CodeUnits>, needsKey: Bool = false) -> [String] {
            (t.value[list]?.arrayValue ?? []).compactMap(\.objectValue).compactMap { row in
                if needsKey, !jsTruthy(row["key"]) { return nil }
                if let key = row["key"]?.stringValue, keys.contains(CodeUnits(key)) { return nil }
                return jsTruthy(row["label"]) ? jsString(row["label"]) : jsString(row["key"])
            }
        }
        func keys(_ defs: [FieldDef]) -> Set<CodeUnits> { Set(defs.compactMap(\.key).map(CodeUnits.init)) }
        var out = RemovedParts(metrics: brokenMetrics(t, d, viewer: viewer))
        if d.substrate == .game {
            // Matches scored in a removed one keep it, but it shows nowhere.
            out.columns = gone("roundFields", keys(DatasetSchema.serializeFields(d.config.roundFields ?? [], system: viewer.system)),
                               needsKey: true)
        } else if d.substrate == .dataset {
            let rows = d.config.fields ?? []
            out.columns = gone("fields", keys(DatasetSchema.serializeFields(rows, system: viewer.system)))
            let totals = DatasetSchema.serializeRollups(d.config.rollups ?? [], fieldKeys: DatasetSchema.numericFieldKeys(rows),
                                                        fields: [FieldDef]()) ?? []
            out.totals = gone("rollups", Set(totals.compactMap(\.key).map(CodeUnits.init)))
        }
        return out
    }

    /// `brokenMetrics(tracker, draft)`: the stored metrics the draft still
    /// holds that work now and wouldn't on the tracker it saves.
    private static func brokenMetrics(_ t: TrackerRef, _ d: TrackerDraft, viewer: UnitsViewer) -> [String] {
        let stored = (t.value["metrics"]?.arrayValue ?? []).compactMap(MetricDef.init(json:))
        guard !stored.isEmpty, d.metrics?.isEmpty == false else { return [] }
        let built = Drafts.buildFields(d, now: noTime, system: viewer.system, cal: noZone)
        guard let kept = built["metrics"]?.arrayValue?.compactMap(MetricDef.init(json:)) else { return [] }
        var after = t
        after.value.merge(built) { $1 }
        if built["rollups"] == nil { after.value["rollups"] = nil }
        return stored.compactMap { metric in
            let key = Units.isNullish(metric.raw["key"]) ? "" : JSText.trim(jsString(metric.raw["key"]))
            guard !key.isEmpty, let now = kept.last(where: { Units.isString($0.raw["key"], key) }),
                  !TrackerMetrics.isBrokenMetric(t, metric), TrackerMetrics.isBrokenMetric(after, now) else { return nil }
            if jsTruthy(now.raw["label"]) { return jsString(now.raw["label"]) }
            let label = jsTruthy(metric.raw["label"]) ? JSText.trim(jsString(metric.raw["label"])) : ""
            return label.isEmpty ? key : label
        }
    }
}
