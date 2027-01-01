// What the model may answer about a note of the day
// (docs/ios/port/22-foundation-models.md §11.1), made for the trackers it is
// told of: one object for each, which takes what that tracker takes and nothing
// else, so it can't name a tracker that isn't there, a rating off its scale or
// a pick that isn't one of its words.

#if canImport(FoundationModels)
import FoundationModels
import TrackerKit

struct LogSchema {
    let catalog: LogCatalog

    /// As many things as one note says were done, and as much of it as fits
    /// nothing.
    static let mostLogs = 8, mostLeft = 4

    /// A form's column beside `tracker` and `day`: no key of a form's own can
    /// be either.
    static func column(_ key: String) -> String { "f_\(key)" }
    static func unit(_ key: String) -> String { "f_\(key)_unit" }

    /// - Precondition: The catalogue has something in it: a choice of nothing
    ///   isn't a schema.
    func make() throws -> GenerationSchema {
        let day = DynamicGenerationSchema(name: "Day", anyOf: ProposedLog.Day.allCases.map(\.rawValue))
        let mode = DynamicGenerationSchema(name: "Mode", description: "add for more of it, set for the day's whole", anyOf: ["add", "set"])
        let log = DynamicGenerationSchema(name: "Log", description: "One thing the note says the person did", anyOf: catalog.items.map(variant))
        let plan = DynamicGenerationSchema(name: "LogPlan", properties: [
            .init(name: "logs", schema: .init(arrayOf: log, minimumElements: 0, maximumElements: Self.mostLogs)),
            .init(name: "unmatched", description: "Words of the note that fit no tracker, copied exactly",
                  schema: .init(arrayOf: .init(type: String.self), minimumElements: 0, maximumElements: Self.mostLeft)),
        ])
        return try GenerationSchema(root: plan, dependencies: [day, mode])
    }

    private func variant(_ item: LogCatalog.Item) -> DynamicGenerationSchema {
        typealias Property = DynamicGenerationSchema.Property
        var properties: [Property] = [
            .init(name: "tracker", schema: .init(type: String.self, guides: [.constant(item.alias)])),
            .init(name: "day", schema: .init(referenceTo: "Day")),
        ]
        func add(_ name: String, _ description: String? = nil, _ schema: DynamicGenerationSchema, optional: Bool = false) {
            properties.append(Property(name: name, description: description, schema: schema, isOptional: optional))
        }
        switch item.shape {
        case .toggle: add("done", nil, .init(type: Bool.self))
        case .count:
            add("count", nil, .init(type: Int.self, guides: [.range(0...9999)]))
            add("mode", nil, .init(referenceTo: "Mode"))
        case .amount:
            add("amount", nil, .init(type: Double.self, guides: [.range(0...1_000_000)]))
            add("unit", "The unit the note says, if it says one, like km or miles", .init(type: String.self), optional: true)
        case .rating(let range): add("rating", nil, .init(type: Int.self, guides: [.range(range)]))
        case .time(let categories):
            add("minutes", nil, .init(type: Int.self, guides: [.range(1...1439)]))
            let own = Self.once(categories)
            if !own.isEmpty { add("category", nil, .init(name: "Category_\(item.alias)", anyOf: own), optional: true) }
        case .note: add("note", "The person's own words for this, unchanged", .init(type: String.self))
        case .choice(let own): add("choice", nil, .init(name: "Choice_\(item.alias)", anyOf: Self.once(own)))
        case .form(let columns):
            for (i, column) in columns.enumerated() where !columns[..<i].contains(where: { $0.key == column.key }) {
                add(Self.column(column.key), nil, schema(column, name: "Column_\(item.alias)_\(i)"), optional: true)
                if case .number(.some) = column.kind {
                    add(Self.unit(column.key), nil, .init(type: String.self), optional: true)
                }
            }
        }
        return DynamicGenerationSchema(name: "Log_\(item.alias)", properties: properties)
    }

    private func schema(_ column: LogCatalog.Column, name: String) -> DynamicGenerationSchema {
        switch column.kind {
        case .number: .init(type: Double.self, guides: [.range(0...1_000_000)])
        // "52:10", "45": `Workout.parseMoving` reads it.
        case .moving, .text: .init(type: String.self)
        case .minutes: .init(type: Int.self, guides: [.range(0...6000)])
        case .choice(let own): .init(name: name, anyOf: Self.once(own))
        case .rating(let range): .init(type: Int.self, guides: [.range(range)])
        case .toggle: .init(type: Bool.self)
        }
    }

    /// Each word once: a list with one twice isn't a choice.
    private static func once(_ words: [String]) -> [String] {
        var seen: Set<String> = []
        return words.filter { seen.insert($0).inserted }
    }
}

// MARK: - The answer

/// Reads it back as what was said for each tracker, which `LogWords` checks as
/// it does what a person types.
struct LogDecoder {
    let catalog: LogCatalog

    func plan(_ content: GeneratedContent) throws -> LogPlan {
        let logs = try content.value([GeneratedContent].self, forProperty: "logs").compactMap(log)
        return LogPlan(logs: logs, left: try content.value([String].self, forProperty: "unmatched").map { LogPlan.Left($0) })
    }

    private func log(_ content: GeneratedContent) throws -> ProposedLog? {
        guard let item = catalog[try content.value(String.self, forProperty: "tracker")] else { return nil }
        let day = ProposedLog.Day(rawValue: try content.value(String.self, forProperty: "day")) ?? .today
        func one(_ text: String, category: String? = nil, adds: Bool? = nil) -> ProposedLog {
            ProposedLog(uri: item.uri, day: day, text, category: category, adds: adds)
        }
        switch item.shape {
        case .toggle: return one(try content.value(Bool.self, forProperty: "done") ? "yes" : "no")
        case .count:
            let adds = try content.value(String.self, forProperty: "mode") == "add"
            return one(String(try content.value(Int.self, forProperty: "count")), adds: adds)
        case .amount:
            return one(Self.figure(try content.value(Double.self, forProperty: "amount"), try content.value(String?.self, forProperty: "unit")))
        case .rating: return one(String(try content.value(Int.self, forProperty: "rating")))
        case .time(let categories):
            let category = categories.isEmpty ? nil : try content.value(String?.self, forProperty: "category")
            return one("\(try content.value(Int.self, forProperty: "minutes")) min", category: category)
        case .note: return one(try content.value(String.self, forProperty: "note"))
        case .choice: return one(try content.value(String.self, forProperty: "choice"))
        case .form(let columns):
            let answers = try columns.compactMap { column in try answer(column, content).map { ProposedLog.Answer($0, column: column.key) } }
            return answers.isEmpty ? nil : ProposedLog(uri: item.uri, day: day, answers: answers)
        }
    }

    private func answer(_ column: LogCatalog.Column, _ content: GeneratedContent) throws -> String? {
        let name = LogSchema.column(column.key)
        switch column.kind {
        case .number(let dimension):
            guard let n = try content.value(Double?.self, forProperty: name) else { return nil }
            return Self.figure(n, dimension == nil ? nil : try content.value(String?.self, forProperty: LogSchema.unit(column.key)))
        case .minutes: return try content.value(Int?.self, forProperty: name).map { "\($0) min" }
        case .rating: return try content.value(Int?.self, forProperty: name).map { String($0) }
        case .toggle: return try content.value(Bool?.self, forProperty: name).map { $0 ? "yes" : "no" }
        case .moving, .text, .choice: return try content.value(String?.self, forProperty: name)
        }
    }

    /// "3 miles", "5", as a field is filled with it.
    private static func figure(_ n: Double, _ unit: String?) -> String {
        let unit = JSText.trim(unit ?? "")
        return TypedNumber.plain(n, places: 2) + (unit.isEmpty ? "" : " \(unit)")
    }
}
#endif
