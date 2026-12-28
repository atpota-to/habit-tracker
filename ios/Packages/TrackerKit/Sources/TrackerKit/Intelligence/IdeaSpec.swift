// A tracker out of a typed sentence
// (docs/ios/port/22-foundation-models.md §11.2, C-225, I-94 to I-96): what the
// on-device model made of the words, as the lines one person can paste to
// another, read back by the one parser (`Spec.parse`), so an idea passes every
// rule a pasted tracker does.
//
// What it never says, because the person does: a measure or its pin (a unit
// stays as typed, and How you log it offers the measure), a workout, metrics,
// who sees it, who can like it, a colour, a connection, areas, and a plan's
// dates.

import Foundation

/// The model's answer, plain: TrackerIntelligence's `TrackerIdea` without the
/// framework.
public struct IdeaShape: Sendable, Hashable {
    public enum Kind: String, Sendable, CaseIterable {
        case yesNo, count, amount, rating, timer, notes, pickOne, form, project
    }

    public enum Period: String, Sendable, CaseIterable {
        case day, week, month
    }

    public enum Goal: Sendable, Hashable {
        case streak(times: Int, per: Period)
        case total(amount: Double, per: Period)
        case average(amount: Double, per: Period)
        case range(low: Double, high: Double)
        case limit(amount: Double, per: Period)
    }

    public struct Rating: Sendable, Hashable {
        public var low: Int
        public var high: Int

        public init(low: Int, high: Int) {
            self.low = low
            self.high = high
        }
    }

    public struct Column: Sendable, Hashable {
        public var label: String
        public var type: FieldType
        public var unit: String

        public init(label: String, type: FieldType, unit: String = "") {
            self.label = label
            self.type = type
            self.unit = unit
        }
    }

    public var name: String
    public var kind: Kind
    public var unit: String
    public var decimals: Int
    public var options: [String]
    public var columns: [Column]
    public var rating: Rating?
    public var goal: Goal?
    public var question: String

    public init(name: String, kind: Kind, unit: String = "", decimals: Int = 0, options: [String] = [], columns: [Column] = [],
                rating: Rating? = nil, goal: Goal? = nil, question: String = "") {
        self.name = name
        self.kind = kind
        self.unit = unit
        self.decimals = decimals
        self.options = options
        self.columns = columns
        self.rating = rating
        self.goal = goal
        self.question = question
    }
}

extension IdeaShape {
    /// The kind its own answers come to, where the one named doesn't fit them:
    /// notes in columns are a form, and a rating in degrees, or with a goal off
    /// any scale, is an amount.
    public var settled: IdeaShape {
        var out = self
        if kind == .notes, columns.count > 1 { out.kind = .form }
        if kind == .rating {
            let highest: Double = switch goal {
            case .total(let x, _)?, .average(let x, _)?, .limit(let x, _)?, .range(_, let x)?: x
            case .streak?, nil: 0
            }
            if Units.recogniseUnit(unit) != nil || highest > 10 { out.kind = .amount }
        }
        return out
    }

    /// The idea without what it took from the examples the model was shown.
    /// "Bread: flour, water and rise time" came back with the columns of a
    /// fishing log: nil, since nothing of a form or a list is left without
    /// them. A timer does without its categories, and any without a question.
    public func own(among examples: [IdeaShape], for typed: String) -> IdeaShape? {
        let typed = typed.lowercased()
        var out = self
        func words(_ shape: IdeaShape) -> [String] {
            (kind == .form ? shape.columns.map(\.label) : shape.options).map { $0.lowercased() }
        }
        if [.form, .pickOne, .timer].contains(kind) {
            // Two, none of them typed: one can be a coincidence.
            let copied = examples.contains { Set(words(self)).intersection(words($0).filter { !typed.contains($0) }).count > 1 }
            if copied, kind != .timer { return nil }
            if copied { out.options = [] }
        }
        if examples.contains(where: { $0.question == question && $0.name.lowercased() != name.lowercased() }) { out.question = "" }
        return out
    }
}

public enum IdeaSpec {
    // MARK: - The lines

    /// How each kind is logged; a project isn't.
    static func form(_ kind: IdeaShape.Kind) -> (substrate: Substrate, input: InputMethod?) {
        switch kind {
        case .yesNo: (.number, .toggle)
        case .count: (.number, .counter)
        case .amount: (.number, .value)
        case .rating: (.number, .rating)
        case .timer: (.time, .clock)
        case .notes: (.list, .note)
        case .pickOne: (.list, .choice)
        case .form: (.dataset, .form)
        case .project: (.project, nil)
        }
    }

    /// The idea as a spec. `typed` names it when the model didn't, and a goal
    /// it doesn't state is left out.
    public static func text(_ shape: IdeaShape, typed: String = "") -> String {
        var shape = shape
        if !typed.isEmpty {
            shape.goal = shape.goal.flatMap { StatedGoal.asStated($0, in: typed) }
            // "8 hours of sleep a night", with the hours left out of the answer.
            if shape.kind == .timer, seconds(line(shape.unit)) == nil {
                shape.unit = typed.lowercased().split { !$0.isLetter }.map(String.init).first { seconds($0) != nil } ?? ""
            }
        }
        let (substrate, input) = form(shape.kind)
        var out: [String] = []
        func put(_ key: String, _ value: String) { if !value.isEmpty { out.append("\(key): \(value)") } }

        let name = CopyStyle.name(shape.name, typed: typed)
        put("name", name.isEmpty ? FirstRunIdeas.customName(typed) : name)
        put("substrate", substrate.rawValue)
        put("input", input?.rawValue ?? "")
        let places = places(shape)
        if shape.kind == .count || shape.kind == .amount { put("unit", unit(shape.unit)) }
        if shape.kind == .amount, places > 0 { put("decimals", "\(places)") }
        if shape.kind == .rating {
            let span = scale(shape)
            put("rating", "\(span.low)-\(span.high)")
        }
        if shape.kind == .timer { words(shape.options).forEach { put("category", $0) } }
        if shape.kind == .pickOne { words(shape.options).forEach { put("choice", $0) } }
        if shape.kind == .form { columns(shape).forEach { put("column", $0) } }
        put("goal", goal(shape, substrate, input, places))
        return out.joined(separator: "\n")
    }

    /// One line's worth, trimmed.
    private static func line(_ s: String) -> String { JSText.trim(JSText.collapseWS(s)) }

    /// A unit as its field takes it. One too long is a sentence, not a unit.
    private static func unit(_ s: String) -> String {
        let unit = line(s)
        return JSText.utf16Count(unit) > ColumnEditor.unitMax || ["none", "n/a", "-"].contains(unit.lowercased()) ? "" : unit
    }

    /// A timer's categories or a list's choices, each once.
    private static func words(_ options: [String]) -> [String] {
        var seen = Set<String>()
        return options.map(line).filter {
            !$0.isEmpty && JSText.utf16Count($0) <= WordsEditorState.maxLength && seen.insert($0.lowercased()).inserted
        }
    }

    /// Without a scale of its own, one to five.
    private static func scale(_ shape: IdeaShape) -> IdeaShape.Rating {
        guard let own = shape.rating, own.low < own.high, own.low >= 0, own.high <= 10 else { return .init(low: 1, high: 5) }
        return own
    }

    // MARK: Columns

    /// What ends a column's name in a spec.
    private static let divider = JSPattern(#"\s*(?:—|–|:|\s-\s)\s*"#)
    /// What means something of its own after a column's type.
    private static let reserved: Set<String> = ["required", "measures", "pin"]

    private static func columns(_ shape: IdeaShape) -> [String] {
        var seen = Set<String>()
        return shape.columns.compactMap { column in
            let label = JSText.trim(divider.replacing(in: " \(line(column.label)) ") { _ in " " })
            guard !label.isEmpty, JSText.utf16Count(label) <= ColumnEditor.nameMax, seen.insert(label.lowercased()).inserted else { return nil }
            var bits = ["\(label) -"]
            switch column.type {
            case .number:
                bits.append("number")
                if let unit = columnUnit(column.unit) {
                    bits.append(unit)
                    // The places are the idea's, and a count of something has none.
                    if shape.decimals > 0 { bits.append("(\(min(2, shape.decimals)) dp)") }
                }
            case .duration: bits += ["duration", columnUnit(column.unit) ?? "min"]
            // The idea holds no words to choose between, and a column that
            // offers none can't be filled in.
            case .choice, .text: bits.append("text")
            case .rating, .toggle: bits.append(column.type.rawValue)
            }
            return bits.joined(separator: " ")
        }
    }

    /// A column's unit is one word there.
    private static func columnUnit(_ s: String) -> String? {
        let unit = unit(s)
        guard !unit.isEmpty, !unit.contains(where: { $0.isWhitespace || "[]()".contains($0) }),
              !reserved.contains(unit.lowercased()) else { return nil }
        return unit
    }

    // MARK: A goal

    /// How many decimals an amount is kept to: enough for its goal's figure.
    private static func places(_ shape: IdeaShape) -> Int {
        guard shape.kind == .amount else { return 0 }
        let figures: [Double] = switch shape.goal {
        case .total(let x, _)?, .average(let x, _)?, .limit(let x, _)?: [x]
        case .range(let low, let high)?: [low, high]
        case .streak?, nil: []
        }
        let needed = figures.map { x in (0 ... 2).first { x * Scale.pow10[$0] == (x * Scale.pow10[$0]).rounded() } ?? 2 }
        return max(min(2, max(0, shape.decimals)), needed.max() ?? 0)
    }

    /// The seconds in a timer's unit, whose goals are kept in seconds.
    private static func seconds(_ unit: String) -> Double? {
        switch unit.lowercased() {
        case "h", "hr", "hrs", "hour", "hours": 3600
        case "m", "min", "mins", "minute", "minutes": 60
        case "s", "sec", "secs", "second", "seconds": 1
        default: nil
        }
    }

    /// The goal's line, "" for none: the kinds and the ways to add up its
    /// input allows, each figure one that can be met.
    private static func goal(_ shape: IdeaShape, _ substrate: Substrate, _ input: InputMethod?, _ places: Int) -> String {
        guard let goal = shape.goal else { return "" }
        let kinds = Kinds.goalsForInput(substrate, input)
        let sums = substrate == .project ? [] : GoalFormModel.reachAggs(substrate, input)
        /// A figure as it is stored: whole seconds for a timer, on its scale
        /// for a rating, to its decimals.
        func figure(_ x: Double, zero: Bool = false) -> String? {
            let per: Double? = substrate == .time ? seconds(line(shape.unit)) : 1
            guard let per, x.isFinite, x < 1e9 else { return nil }
            let out = (x * per * Scale.pow10[places]).rounded() / Scale.pow10[places]
            if shape.kind == .rating, case let span = scale(shape), out < Double(span.low) || out > Double(span.high) { return nil }
            return out > 0 || (zero && out == 0) ? jsNumberString(out) : nil
        }

        switch goal {
        case .streak(let times, let per):
            guard kinds.contains(.streak) else { return "" }
            // A streak counts days, so a day has one and a week seven.
            let most = switch per { case .day: 1 case .week: 7 case .month: 28 }
            let often = min(most, max(1, times))
            return "streak \(frequency(per))\(often > 1 ? " ×\(often)" : "")"
        case .total(let amount, let per):
            guard kinds.contains(.reach), sums.contains(.sum), substrate != .dataset, let target = figure(amount) else { return "" }
            // Without `current` it would count every entry ever logged.
            return "reach \(target) sum per \(per.rawValue) current"
        case .average(let amount, let per):
            guard kinds.contains(.reach), sums.contains(.mean), substrate != .dataset, let target = figure(amount) else { return "" }
            return "reach \(target) mean per \(per.rawValue)"
        case .range(let low, let high):
            guard kinds.contains(.range), substrate != .dataset, low < high, let from = figure(low, zero: true), let to = figure(high) else { return "" }
            return "range \(from)-\(to)"
        case .limit(let amount, let per):
            guard kinds.contains(.limit), substrate != .dataset, let most = figure(amount, zero: true) else { return "" }
            return "limit \(most) \(frequency(per))"
        }
    }

    private static func frequency(_ per: IdeaShape.Period) -> String {
        switch per {
        case .day: "daily"
        case .week: "weekly"
        case .month: "monthly"
        }
    }

    // MARK: - The draft

    /// The idea as a draft New tracker carries on from, its question kept only
    /// when it is one a check-in could ask. nil when nothing names it.
    public static func draft(_ shape: IdeaShape, typed: String = "", system: UnitSystem, cal: JSCalendar) -> TrackerDraft? {
        guard var draft = Drafts.draftFromSpec(Spec.parse(text(shape, typed: typed), cal: cal), system: system),
              !JSText.trim(draft.name).isEmpty else { return nil }
        draft.prompt = CopyStyle.question(shape.question) ?? ""
        return TrackerForm.seedConfig(draft)
    }

    // MARK: - First run

    /// A typed idea with the shape its words suggest in place of a yes or no
    /// (11 §9.1): the kind, its unit and its question under the name as
    /// typed, and the kind in a word on its chip. Its goal is left out, since
    /// nothing in first run shows one. nil when a shape is left half done (a
    /// list of no choices), and the yes or no stays.
    public static func idea(_ idea: FirstRunIdea, _ shape: IdeaShape, now: Date, system: UnitSystem, cal: JSCalendar) -> FirstRunIdea? {
        var shape = shape
        shape.goal = nil
        guard idea.isCustom, let draft = draft(shape, typed: idea.label, system: system, cal: cal),
              let substrate = draft.substrate, let kind = TrackerForm.kindOf(draft).flatMap(TrackerForm.kind),
              shape.kind != .pickOne || !words(shape.options).isEmpty,
              // First run asks for no emoji: `FirstRun.seedItems` gives each idea one (D-36).
              TrackerForm.createBlocker(draft, emoji: false, cal: cal).isEmpty else { return nil }
        // A record's own keys, less what the idea holds itself.
        var raw = Drafts.buildFields(draft, now: now, system: system, cal: cal)
        for key in ["prompt", "visibility", "goal", "milestones", "startDate"] { raw[key] = nil }
        raw["substrate"] = .string(substrate.rawValue)
        raw["name"] = .string(idea.label)
        guard let preset = OnboardingPreset(raw: raw) else { return nil }
        var out = idea
        out.preset = preset
        out.note = kind.title.prefix(1).lowercased() + kind.title.dropFirst()
        out.prompt = draft.prompt.isEmpty ? nil : draft.prompt
        // A project's steps are its own page's job.
        out.asked = substrate != .project
        return out
    }
}
