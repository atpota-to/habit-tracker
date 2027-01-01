// A figure said to Siri or typed in Shortcuts, as the integer an entry holds
// (docs/ios/port/21-appintents-siri.md §3.6, vectors §7.1 and §7.12;
// `mcp/src/atproto.js#measuredUnit`, `#refuseOtherUnit`; D-24, D-26, D-28), or
// why it can't be one, in words. The app and a widget's process answer alike:
// a number is worked out from the tracker's snapshot alone.
//
// Nothing here converts through Foundation, whose miles and pounds aren't the
// app's. What the store itself refuses (a daily cap) isn't asked again.

import Foundation

/// Why a figure isn't logged.
public enum IntentLogRefusal: Error, Sendable, Hashable {
    /// It measures, and not in the unit said. `units` in words.
    case notItsUnit(name: String, units: [String])
    /// It counts in its own unit, or in none, and converts nothing.
    case noUnits(name: String, own: String?)
    /// The column is kept where it can't be written from here: why its input is
    /// locked (`FieldPrivacy.lockWords`).
    case privateColumn(label: String, locked: String)
    /// The workout doesn't keep that column.
    case notOn(name: String, column: String)
    case movingTime
    case nothingToLog
    case wrongKind(name: String, expected: String)
    case belowZero(name: String)
    case outsideRating(name: String, ClosedRange<Int>)
    /// Not a number, or more than an entry can hold.
    case unreadable(name: String)
    /// A day still to come, which the log sheet doesn't offer either.
    case laterDay
    /// Neither a line nor a choice.
    case blankNote
    /// More than an entry's line, or its title, holds.
    case longNote
    case longTitle
    /// A category, or a choice, that isn't one of the tracker's.
    case notItsOwn(name: String, own: [String])
    /// A form's line with nothing in it that reads as a column and its value.
    case unreadRow(name: String, own: [String])
    case noColumn(name: String, said: String, own: [String])
    /// Columns that have to be filled in.
    case unfilled([String], noun: String)
    case needsNumber(name: String)
    case yesOrNo(name: String)

    public var message: String {
        switch self {
        case .notItsUnit(let name, let units): "\(name) takes \(JSFormat.orWords(units))."
        case .noUnits(let name, let own?): "\(name) counts \(own) and doesn’t convert units."
        case .noUnits(let name, nil): "\(name) has no unit and doesn’t convert units."
        case .privateColumn(let label, let locked): "\(label) is \(locked.prefix(1).lowercased())\(locked.dropFirst())"
        case .notOn(let name, let column): "\(name) doesn’t keep \(column.lowercased())."
        case .movingTime: DatasetSchema.movingErrorText
        case .nothingToLog: "Say a distance or a time to log."
        case .wrongKind(let name, let expected): "\(name) isn’t a \(expected) tracker."
        case .belowZero(let name): "\(name) takes 0 or more."
        case .outsideRating(let name, let range): "\(name) takes \(range.lowerBound) to \(range.upperBound)."
        case .unreadable(let name): "\(name) can’t log that figure."
        case .laterDay: "Pick a day up to today."
        case .blankNote: "Say what to write, or a choice."
        case .longNote: "A note takes up to 3,000 characters."
        case .longTitle: "A title takes up to 200 characters."
        case .notItsOwn(let name, let own): "\(name) takes \(JSFormat.orWords(own))."
        case .unreadRow(let name, let own): "Write each column and its value, like \(own.first ?? "Reps")=10. \(name) has \(SettingsWords.list(own))."
        case .noColumn(let name, let said, let own): "\(name) has no column called \(said). It has \(SettingsWords.list(own))."
        case .unfilled(let labels, let noun): "Fill in \(SettingsWords.list(labels)) to log this \(noun)."
        case .needsNumber(let name): "\(name) needs a number, like 12 or 7.5."
        case .yesOrNo(let name): "\(name) takes yes or no."
        }
    }
}

public enum IntentLogging {
    /// The most an entry's integer holds and still reads back the same in any
    /// client (`Number.MAX_SAFE_INTEGER`).
    static let largest = 9_007_199_254_740_991

    /// Is the record `id` names one another account wrote? A record in a
    /// group's space is its writer's, not the group's. False for an id that
    /// names nobody.
    public static func isAnothers(_ id: String, than did: String) -> Bool {
        Units.didOfUri(id).map { !JSText.utf8Equal($0, did) } ?? false
    }

    /// The local day a log is for.
    public static func day(_ day: Date, now: Date, cal: JSCalendar) -> Result<String, IntentLogRefusal> {
        let asked = cal.dayKey(day)
        return Analytics.precedes(cal.dayKey(now), asked) ? .failure(.laterDay) : .success(asked)
    }

    /// - Parameters:
    ///   - value: in `unit`, or with none in the unit the tracker reads in.
    ///   - unit: a unit's id ("km", "fl oz"), or a free-text tracker's own.
    ///   - locale: for a free-text figure's words.
    public static func resolveNumber(_ t: TrackerSnapshot, value: Double, unit: String?, locale: Locale)
        -> Result<LoggedNumber, IntentLogRefusal> {
        guard t.substrate == .number else { return .failure(.wrongKind(name: t.name, expected: "number")) }
        let said = unit.map(JSText.trim).flatMap { $0.isEmpty ? nil : $0 }
        if let dimension = t.dimension.flatMap(MeasureDimension.named) {
            guard let reads = MeasureUnit.named(said ?? t.unit) ?? (said == nil ? dimension.unit(.metric) : nil),
                  dimension.units.contains(reads) else {
                return .failure(.notItsUnit(name: t.name, units: dimension.units.map(\.words)))
            }
            // With the unit forced, neither a pin nor whose tracker it is counts.
            let measure = Measure(dimension: dimension), viewer = UnitsViewer(system: .metric, did: nil, locale: locale)
            guard value.isFinite, let stored = held(Units.displayToStored(value, measure, FigureOpts(unit: reads), viewer: viewer)) else {
                return .failure(.unreadable(name: t.name))
            }
            if value < 0 { return .failure(.belowZero(name: t.name)) }
            return .success(LoggedNumber(value: value, unit: reads.rawValue, stored: stored,
                                         text: Units.formatStoredMeasure(Double(stored), measure, FigureOpts(unit: reads, trim: true),
                                                                         viewer: viewer)))
        }
        if let refusal = otherUnit(said, own: t.unit, name: t.name) { return .failure(refusal) }
        guard var stored = held(toStored(value, scale: t.scale)) else { return .failure(.unreadable(name: t.name)) }
        if value < 0 { return .failure(.belowZero(name: t.name)) }
        if let range = t.ratingRange, !range.contains(stored) { return .failure(.outsideRating(name: t.name, range)) }
        // A yes or no holds 1, however much of it was said.
        if t.inputMethod == InputMethod.toggle.rawValue { stored = min(stored, 1) }
        return .success(LoggedNumber(value: value, unit: t.unit, stored: stored,
                                     text: JSFormat.formatReading(fromStored(stored, scale: t.scale), unit: t.unit ?? "", locale: locale)))
    }

    /// A workout row from the figures said. Only the columns the tracker keeps
    /// are written, each as the log sheet writes it.
    ///
    /// - Parameters:
    ///   - t: the record itself, not a snapshot.
    ///   - locks: its private columns, where they can't be written.
    public static func resolveWorkout(_ t: FigureHolder, distance: Double? = nil, distanceUnit: String? = nil, moving: String? = nil,
                                      elevation: Double? = nil, elevationUnit: String? = nil, locks: InputLocks, viewer: UnitsViewer)
        -> Result<(fields: [FieldValue], row: LoggedRow), IntentLogRefusal> {
        let name = t.value["name"]?.stringValue ?? ""
        let subject = WorkoutSubject(uri: t.uri, did: t.did, holder: t.value)
        guard Workout.isWorkout(subject) else { return .failure(.wrongKind(name: name, expected: "workout")) }
        let moving = moving.map(JSText.trim).flatMap { $0.isEmpty ? nil : $0 }
        let columns = Workout.orderedColumns(subject)

        func column(_ key: WorkoutKey) throws(IntentLogRefusal) -> (raw: JSONObject, label: String) {
            let known = Workout.fields.first { $0.key == key }?.label ?? key.rawValue
            guard let raw = columns.first(where: { $0["key"]?.stringValue == key.rawValue }) else {
                throw .notOn(name: name, column: known)
            }
            let label = raw["label"]?.stringValue.flatMap { $0.isEmpty ? nil : $0 } ?? known
            if let locked = locks[key.rawValue] { throw .privateColumn(label: label, locked: locked) }
            return (raw, label)
        }
        func figure(_ key: WorkoutKey, _ value: Double, _ unit: String?) throws(IntentLogRefusal) -> FieldValue {
            let (raw, label) = try column(key)
            let said = unit.map(JSText.trim).flatMap { $0.isEmpty ? nil : $0 }
            var opts = FigureOpts(field: .column(key.rawValue))
            if let measure = Figures.measureFor(t, opts) {
                if let said {
                    guard let given = MeasureUnit.named(said), measure.dimension.units.contains(given) else {
                        throw .notItsUnit(name: label, units: measure.dimension.units.map(\.words))
                    }
                    opts.unit = given
                }
            } else if let refusal = otherUnit(said, own: raw["unit"]?.stringValue, name: label) {
                throw refusal
            }
            guard let stored = held(Figures.displayToStoredNumber(t, value, opts, viewer: viewer)) else { throw .unreadable(name: label) }
            if value < 0 { throw .belowZero(name: label) }
            return cell(key, stored)
        }

        do throws(IntentLogRefusal) {
            var cells: [FieldValue] = []
            if let distance { cells.append(try figure(.distance, distance, distanceUnit)) }
            if let moving {
                let (raw, _) = try column(.moving)
                guard Workout.isMovingField(subject, raw) else { throw .notOn(name: name, column: "Moving time") }
                guard let seconds = Workout.parseMoving(moving),
                      let stored = toStored(Double(seconds) / Double(Workout.movingUnitSeconds(raw)), scale: Scale.clamp(raw["scale"]))
                else { throw .movingTime }
                cells.append(cell(.moving, stored))
            }
            if let elevation { cells.append(try figure(.elevation, elevation, elevationUnit)) }
            guard !cells.isEmpty else { throw .nothingToLog }
            let line = Workout.rowFigure(subject, fields: cells.map { .object($0.raw) }, locale: viewer.locale, viewer: viewer) ?? ""
            return .success((cells, LoggedRow(trackerName: name, noun: Workout.sportEntry(of: subject).noun, line: line)))
        } catch {
            return .failure(error)
        }
    }

    /// A category, or a choice, as it is written: the tracker's own word for it,
    /// however it was said. Where the tracker names none, any word is one, held
    /// to the lexicon's limits (`mcp/src/atproto.js#logSession`). nil for none
    /// said.
    public static func pick(_ said: String?, of own: [String], name: String) -> Result<String?, IntentLogRefusal> {
        let said = JSText.trim(said ?? ""), own = own.filter { !JSText.trim($0).isEmpty }
        if said.isEmpty { return .success(nil) }
        if own.isEmpty { return .success(JSText.trim(JSText.clampText(said, graphemes: Journal.limits.choice, bytes: 200))) }
        func same(_ change: (String) -> String) -> String? { own.first { JSText.utf8Equal(change(JSText.trim($0)), change(said)) } }
        guard let word = same({ $0 }) ?? same({ $0.lowercased() }) else { return .failure(.notItsOwn(name: name, own: own.map(JSText.trim))) }
        return .success(word)
    }

    /// What a list's entry is written from, or why there is none. The app's own
    /// fields take no more than the lexicon does; a shortcut can say anything.
    public static func listEntry(_ t: TrackerSnapshot, text: String, title: String?, choice: String?)
        -> Result<(text: String, title: String?, choice: String?), IntentLogRefusal> {
        let text = JSText.trim(text), title = JSText.trim(title ?? "")
        return pick(choice, of: t.vocabulary, name: t.name).flatMap { choice in
            if text.isEmpty, choice == nil { return .failure(.blankNote) }
            if text.count > Journal.limits.text || text.utf8.count > 30_000 { return .failure(.longNote) }
            if title.count > Journal.limits.title || title.utf8.count > 640 { return .failure(.longTitle) }
            return .success((text, title.isEmpty ? nil : title, choice))
        }
    }

    /// `refuseOtherUnit`: a unit that isn't the tracker's own is never read as
    /// if it were. An intent says an id where the MCP server is told a word, so
    /// the tracker's own word for that unit ("litres", said as "L") is its own.
    static func otherUnit(_ said: String?, own: String?, name: String) -> IntentLogRefusal? {
        guard let said else { return nil }
        let mine = JSText.trim(own ?? "")
        if !mine.isEmpty, JSText.utf8Equal(mine.lowercased(), said.lowercased()) || Units.recogniseUnit(mine)?.unit.rawValue == said {
            return nil
        }
        return .noUnits(name: name, own: mine.isEmpty ? nil : mine)
    }

    static func held(_ stored: Int?) -> Int? { stored.flatMap { $0.magnitude <= UInt(largest) ? $0 : nil } }

    private static func cell(_ key: WorkoutKey, _ stored: Int) -> FieldValue {
        FieldValue(raw: ["key": .string(key.rawValue), "value": .int(stored)])
    }
}
