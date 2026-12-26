// What a settings Save stores its figures in (docs/ios/port/
// 05-utils-trackers.md §2.3.18; `src/utils/trackerForm.js`). A quick pick, a
// goal's figures and a metric's target are stored at the precision and the
// measure of the amount or the column they are on, so a Save writes them at
// the ones it leaves the record with. Those are the record's own where they
// are locked (a first entry can arrive while the form is open) or where the
// person left them alone (another device may have changed them), else the
// draft's.

import Foundation

extension TrackerForm {
    /// `settleDraft`'s answer: an edited draft as a Save writes it, and the
    /// record it is written over in the same shape.
    struct Settled {
        var base: TrackerDraft
        var draft: TrackerDraft
        /// Moves a figure of the record's amount the same way; nil when
        /// nothing moves.
        var carry: FigureMove?
    }

    // MARK: - One draft's figures in another's terms

    /// A number that starts or stops measuring stays the number it was, in
    /// one unit: the one its typed unit names ("km"), the one picked, or the
    /// system's.
    private enum Via: CaseIterable {
        case unit, pick, system

        func unit(typed: String?, _ dimension: MeasureDimension, pick: String, _ system: UnitSystem) -> String {
            if self == .system { return dimension.unit(system).rawValue }
            guard self == .unit, let known = Units.recogniseUnit(JSText.trim(typed ?? ""))?.unit, dimension.units.contains(known) else { return pick }
            return known.rawValue
        }
    }

    /// What an amount's figures are typed and stored in.
    private struct NumberTerms {
        var dimension: String?
        var unitPick: String?
        var unit: String?
        var scale: Int?

        init(_ c: DraftConfig) {
            (dimension, unitPick, unit, scale) = (c.dimension, c.unitPick, c.unit, c.scale)
        }

        /// The amount alone, without its owner's unit: what a stored figure
        /// is stored in.
        static func amount(_ d: TrackerDraft, _ system: UnitSystem) -> String {
            "\(Scale.clamp(d.config.scale))|\(draftMeasure(d, system: system)?.dimension ?? "")"
        }
    }

    /// `d` with its figures at `to`'s terms; what they read stays.
    private static func inTerms(_ d: TrackerDraft, _ to: NumberTerms, _ via: Via, _ system: UnitSystem) -> TrackerDraft {
        let now = draftMeasure(d, system: system), viewer = UnitsViewer(system: system, did: nil)
        guard let dimension = MeasureDimension.named(to.dimension) else {
            guard let now, let was = MeasureDimension.named(now.dimension) else { return setPrecision(d, to.scale ?? 0, viewer: viewer) }
            let read = setMeasureUnit(d, via.unit(typed: to.unit, was, pick: now.unit, system), system: system)
            return setPrecision(setMeasure(read, "", system: system), to.scale ?? 0, viewer: viewer)
        }
        let pick = (Drafts.picked(to.unitPick, of: dimension) ?? dimension.unit(system)).rawValue
        let unit = now?.dimension == dimension.rawValue ? now?.unit : via.unit(typed: d.config.unit, dimension, pick: pick, system)
        return setMeasureUnit(setMeasure(d, dimension.rawValue, unit: unit, system: system), pick, system: system)
    }

    private static func kind(_ row: FieldDraftRow) -> String { row.type.isEmpty ? "number" : row.type }

    /// The places a free-text column's figures are stored at: its own for a
    /// number or a duration, whole for the rest (their rows keep a hidden
    /// one).
    static func columnPlaces(_ row: FieldDraftRow) -> Int {
        ["number", "duration"].contains(kind(row)) ? Scale.clamp(row.scale) : 0
    }

    static func storesFigures(_ row: FieldDraftRow) -> Bool { DatasetSchema.numericFieldTypes.contains(kind(row)) }

    /// What a column's figures are stored in.
    private static func columnTerms(_ row: FieldDraftRow, _ system: UnitSystem) -> [String] {
        [kind(row), columnMeasure(row, system: system)?.dimension ?? String(columnPlaces(row)), kind(row) == "duration" ? row.unit : ""]
    }

    /// `d` with one column's type, precision and measure as `like` has them.
    private static func inTerms(_ d: TrackerDraft, _ row: FieldDraftRow, _ like: FieldDraftRow, _ via: Via, _ system: UnitSystem) -> TrackerDraft {
        func set(_ from: TrackerDraft, _ edit: (inout FieldDraftRow) -> Void) -> TrackerDraft {
            var rows = from.config.fields ?? []
            for i in rows.indices where JSText.utf8Equal(rows[i].id, row.id) { edit(&rows[i]) }
            return setColumns(from, rows, system: system)
        }
        func places(_ from: TrackerDraft) -> TrackerDraft { set(from) { $0.scale = like.scale } }
        if kind(row) != kind(like) {
            return set(d) { r in
                var next = like
                (next.id, next.key, next.label, next.required, next.visibility) = (r.id, r.key, r.label, r.required, r.visibility)
                r = next
            }
        }
        if kind(row) == "duration" { return set(d) { ($0.unit, $0.scale) = (like.unit, like.scale) } }
        if kind(row) != "number" { return places(d) }
        let now = columnMeasure(row, system: system)
        if let want = columnMeasure(like, system: system), let dimension = MeasureDimension.named(want.dimension) {
            return setColumnMeasure(d, rowId: row.id, want.dimension,
                                    unit: via.unit(typed: row.unit, dimension, pick: want.unit, system), system: system)
        }
        guard let now, let was = MeasureDimension.named(now.dimension) else { return places(d) }
        let read = setColumnMeasure(d, rowId: row.id, now.dimension, unit: via.unit(typed: like.unit, was, pick: now.unit, system), system: system)
        return places(setColumnMeasure(read, rowId: row.id, "", system: system))
    }

    /// `columnsByKey(d)`: its columns that have a key of their own.
    private static func keyed(_ rows: [FieldDraftRow]?) -> [FieldDraftRow] { (rows ?? []).filter { !$0.key.isEmpty } }
    private static func column(_ rows: [FieldDraftRow], _ key: String) -> FieldDraftRow? { rows.last { JSText.utf8Equal($0.key, key) } }

    /// `d` with each column `likes` holds (by key) in that column's terms.
    private static func inTerms(_ d: TrackerDraft, _ likes: [FieldDraftRow], _ via: Via, _ system: UnitSystem) -> TrackerDraft {
        likes.reduce(d) { out, like in
            guard let row = column(keyed(out.config.fields), like.key), columnTerms(row, system) != columnTerms(like, system) else { return out }
            return inTerms(out, row, like, via, system)
        }
    }

    // MARK: - Settling

    /// `settleDraft(initial, draft, tracker, locks, { goalBase })`: a figure
    /// the person left alone (a pick, the goal, a metric's target) is the
    /// record's own, moved only when its precision or measure moves; one they
    /// changed is written at the terms the Save leaves. `goalBase` is the
    /// goal the draft's is an edit of, as the goal form read it.
    static func settle(_ initial: TrackerDraft, _ draft: TrackerDraft, _ t: TrackerRef, _ locks: Locks, goalBase: Goal?,
                       system: UnitSystem, cal: JSCalendar) -> Settled {
        let stored = draftFromTracker(t, viewer: UnitsViewer(system: system, did: nil), cal: cal)
        var opened = initial, base = initial
        opened.goal = goalBase
        base.goal = stored.goal
        if base.metrics != nil { base.metrics = stored.metrics }

        // What the person left alone: what the opened draft reads in the
        // edited one's terms.
        struct Alone {
            var presets, goal, metrics: Bool
            var count: Int { [presets, goal, metrics].count { $0 } }
        }
        func alone(_ was: TrackerDraft) -> Alone {
            Alone(presets: samePicks(was.config.presets, draft.config.presets), goal: TrackerSettings.goalEquals(was.goal, draft.goal),
                  metrics: sameValue(.array((was.metrics ?? []).map(\.json)), .array((draft.metrics ?? []).map(\.json))))
        }
        /// The unit its numbers went through, by how much of the draft it
        /// explains.
        func through(_ read: (Via) -> TrackerDraft) -> (via: Via, same: Alone) {
            let kept = Via.allCases.map { (via: $0, same: alone(read($0))) }
            return kept.dropFirst().reduce(kept[0]) { $1.same.count > $0.same.count ? $1 : $0 }
        }
        /// `next` with the goal and the targets left alone from the record's.
        func figures(_ next: TrackerDraft, _ same: Alone, _ mine: TrackerDraft, _ theirs: TrackerDraft) -> TrackerDraft {
            var out = next
            out.goal = same.goal ? theirs.goal : mine.goal
            if draft.metrics != nil { out.metrics = same.metrics ? theirs.metrics ?? [] : mine.metrics }
            return out
        }

        if draft.substrate == .dataset {
            let theirs = keepRowIds(draft, stored)
            let storedRows = keyed(theirs.config.fields), openedRows = keyed(opened.config.fields), mineRows = keyed(draft.config.fields)
            let to = storedRows.compactMap { like -> FieldDraftRow? in
                guard let mine = column(mineRows, like.key) else { return nil }
                let edited = column(openedRows, like.key).map { columnTerms($0, system) != columnTerms(mine, system) } ?? true
                return edited && !locks.fieldKeys.contains(like.key) ? mine : like
            }
            let (via, same) = through { inTerms(opened, mineRows, $0, system) }
            let next = inTerms(draft, to, via, system)
            var plain = initial
            (plain.goal, plain.metrics) = (nil, nil)
            base.config.fields = inTerms(plain, storedRows, .unit, system).config.fields
            return Settled(base: base, draft: figures(next, same, next, inTerms(theirs, to, via, system)))
        }
        guard draft.substrate == .number else {
            return Settled(base: base, draft: figures(draft, alone(opened), draft, stored))
        }

        let methodEdited = draft.inputMethod != initial.inputMethod
        base.inputMethod = stored.inputMethod
        if draft.inputMethod != stored.inputMethod, locks.inputMethod || !methodEdited {
            // Another way of logging it: this one's picks, goal and targets
            // fit nothing here.
            base.config = stored.config
            var out = draft
            (out.inputMethod, out.config, out.goal) = (stored.inputMethod, stored.config, stored.goal)
            if out.metrics != nil { out.metrics = stored.metrics }
            return Settled(base: base, draft: out)
        }
        (base.config.dimension, base.config.unitPick, base.config.unit) = (stored.config.dimension, stored.config.unitPick, stored.config.unit)
        (base.config.scale, base.config.presets) = (stored.config.scale, stored.config.presets)

        let mine = draft.config, was = opened.config
        let measureEdited = draftMeasure(draft, system: system)?.dimension != draftMeasure(opened, system: system)?.dimension
        var to = NumberTerms(!locks.dimension && (measureEdited || methodEdited) ? mine : stored.config)
        if Units.isDimension(to.dimension) {
            if to.dimension == mine.dimension, mine.unitPick != was.unitPick || measureEdited { to.unitPick = mine.unitPick }
        } else if !locks.scale, Scale.clamp(mine.scale) != Scale.clamp(was.scale) {
            to.scale = mine.scale
        }
        let (via, same) = through { inTerms(opened, NumberTerms(mine), $0, system) }
        var next = inTerms(draft, to, via, system)
        let theirs = inTerms(stored, to, via, system)
        next = figures(next, same, next, theirs)
        if same.presets { next.config.presets = theirs.config.presets }
        if !Units.isDimension(to.dimension), JSText.utf8Equal(was.unit ?? "", mine.unit ?? "") {
            next.config.unit = Drafts.nonBlank(theirs.config.unit)
        }
        guard NumberTerms.amount(stored, system) != NumberTerms.amount(theirs, system) else { return Settled(base: base, draft: next) }
        return Settled(base: base, draft: next) { v in
            var one = stored
            one.metrics = nil
            one.goal = Goal(raw: ["type": "range", "min": Drafts.number(v)])
            return inTerms(one, to, via, system).goal.map { jsNumber($0.raw["min"]) }
        }
    }

    private static func samePicks(_ a: [PresetRow]?, _ b: [PresetRow]?) -> Bool {
        func read(_ rows: [PresetRow]?) -> JSONValue {
            .array((rows ?? []).map { .array([.string($0.id), .string($0.label), .string($0.value), .string($0.op.rawValue), $0.note.map(JSONValue.string) ?? .null]) })
        }
        return sameValue(read(a), read(b))
    }

    // MARK: - A stored amount's own figures

    /// `moveEntry(entry, carry)`: stored entry bounds with each figure
    /// re-written; a tap's step is a difference.
    static func moveEntry(_ entry: JSONValue?, _ carry: FigureMove?) -> JSONValue? {
        guard let carry, var out = entry?.objectValue else { return entry }
        func figure(_ v: JSONValue?) -> JSONValue? {
            guard let v, let n = finite(v) else { return v }
            return carry(n).map(Drafts.number) ?? v
        }
        for key in ["min", "max"] where out[key] != nil { out[key] = figure(out[key]) }
        if let step = finite(out["step"]), let up = carry(step), let zero = carry(0) { out["step"] = Drafts.number(max(1, abs(up - zero))) }
        if let options = out["options"]?.arrayValue {
            out["options"] = .array(options.map { option in
                guard var o = option.objectValue, o["value"] != nil else { return option }
                o["value"] = figure(o["value"])
                return .object(o)
            })
        }
        return .object(out)
    }

    /// `moveStoredPicks(presets, carry)`: stored quick picks with each figure
    /// re-written; an add pick is a difference (a °F step is right).
    static func moveStoredPicks(_ presets: JSONValue?, _ carry: FigureMove?) -> JSONValue? {
        guard let carry, let rows = presets?.arrayValue else { return presets }
        return .array(rows.map { row in
            guard var o = row.objectValue, let n = finite(o["value"]), let to = carry(n) else { return row }
            o["value"] = Drafts.number(Units.isString(o["op"], "add") ? to - (carry(0) ?? 0) : to)
            return .object(o)
        })
    }

    private static func finite(_ v: JSONValue?) -> Double? {
        guard !Units.isNullish(v) else { return nil }
        let n = jsNumber(v)
        return n.isFinite ? n : nil
    }

    /// `rescaleAmount(value, from, to)`: what a stored free amount needs
    /// re-written when it goes from `from` to `to` decimals, so everything
    /// stored at its precision reads the same: only what moves, of its goal,
    /// metrics, picks and bounds. A count's figures stay, and one that isn't
    /// a number is left as it is.
    static func rescaleAmount(_ v: JSONObject, from: Int, to: Int) -> JSONObject {
        guard from != to else { return [:] }
        let move = rescale(from, to)
        let goal = v["goal"].flatMap(Goal.init(json:)), metrics = v["metrics"]?.arrayValue?.compactMap(MetricDef.init(json:))
        let next: [String: JSONValue?] = [
            "goal": goal == nil ? v["goal"] : moveGoal(goal, move)?.json,
            "metrics": metrics == nil ? v["metrics"] : moveTargets(metrics, onAmount) { _ in move }.map { .array($0.map(\.json)) },
            "presets": moveStoredPicks(v["presets"], move),
            "entry": moveEntry(v["entry"], move),
        ]
        return next.compactMapValues { $0 }.filter { !sameValue($1, v[$0]) }
    }

    // MARK: - What the goal is saved as, and what a lock puts back

    /// `settingsGoal(initial, draft, tracker, locks, { goalBase })`: the goal
    /// a settings Save writes, at the precision and measure it leaves; nil
    /// removes it.
    public static func settingsGoal(_ initial: TrackerDraft, _ d: TrackerDraft, _ t: TrackerRef, _ locks: Locks, goalBase: Goal?,
                                    system: UnitSystem, cal: JSCalendar) -> (changed: Bool, goal: Goal?) {
        let goal = settle(initial, d, t, locks, goalBase: goalBase, system: system, cal: cal).draft.goal
            .flatMap { jsTruthy($0.raw["type"]) ? $0 : nil }
        return (!TrackerSettings.goalEquals(t.value["goal"].flatMap(Goal.init(json:)), goal), goal)
    }

    /// `lockedDraft(initial, draft, tracker, locks, { goalBase })`: the draft
    /// with what is now fixed put back as the record has it, its goal,
    /// targets and picks moved with it: a first entry can arrive while the
    /// form is open. nil when nothing strayed.
    static func lockedDraft(_ initial: TrackerDraft, _ draft: TrackerDraft, _ t: TrackerRef, _ locks: Locks, goalBase: Goal?,
                            system: UnitSystem, cal: JSCalendar) -> TrackerDraft? {
        guard locks.count > 0 else { return nil }
        let stored = draftFromTracker(t, viewer: UnitsViewer(system: system, did: nil), cal: cal)
        let list = draft.substrate == .game ? \DraftConfig.roundFields : \DraftConfig.fields
        let was = (stored.config[keyPath: list] ?? []).filter { locks.fieldKeys.contains($0.key) }
        func range(_ r: RatingDraft?) -> [Double] { [r?.min ?? 1, r?.max ?? 5] }
        func rated(_ row: FieldDraftRow) -> [Double] { row.type == "rating" ? [jsNumber(row.rating.min), jsNumber(row.rating.max)] : [] }
        func strayed(_ row: FieldDraftRow, _ old: FieldDraftRow) -> Bool {
            columnTerms(row, system) != columnTerms(old, system) || rated(row) != rated(old)
        }
        func strays(_ d: TrackerDraft) -> Bool {
            if locks.inputMethod, d.inputMethod != stored.inputMethod { return true }
            let a = draftMeasure(d, system: system)?.dimension, b = draftMeasure(stored, system: system)?.dimension
            if locks.dimension, a != b { return true }
            if locks.scale, a == nil, Scale.clamp(d.config.scale) != Scale.clamp(stored.config.scale) { return true }
            if locks.ratingRange, range(d.config.rating) != range(stored.config.rating) { return true }
            return (d.config[keyPath: list] ?? []).contains { row in column(was, row.key).map { strayed(row, $0) } ?? false }
        }
        guard strays(draft) else { return nil }
        var next = settle(initial, draft, t, locks, goalBase: goalBase, system: system, cal: cal).draft
        if locks.ratingRange {
            next.config.rating?.min = stored.config.rating?.min
            next.config.rating?.max = stored.config.rating?.max
        }
        next.config[keyPath: list] = next.config[keyPath: list]?.map { row in
            guard let old = column(was, row.key), strayed(row, old) else { return row }
            var out = row
            if list == \DraftConfig.roundFields { (out.type, out.unit, out.scale) = (old.type, old.unit, old.scale) }
            if old.type == "rating" { (out.rating.min, out.rating.max) = (old.rating.min, old.rating.max) }
            return out
        }
        return strays(next) ? nil : next
    }
}
