// The choices an intent offers (docs/ios/port/21-appintents-siri.md §5). Their
// words are literals, since the system reads them from the source.

#if canImport(AppIntents)
import AppIntents
import TrackerKit

public enum SubstrateKind: String, AppEnum {
    case number, time, list, dataset, game, project

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Tracker type"
    public static let caseDisplayRepresentations: [SubstrateKind: DisplayRepresentation] = [
        .number: DisplayRepresentation(title: "Number", subtitle: nil, image: .init(systemName: "number")),
        .time: DisplayRepresentation(title: "Time", subtitle: nil, image: .init(systemName: "stopwatch")),
        .list: DisplayRepresentation(title: "List", subtitle: nil, image: .init(systemName: "list.bullet")),
        .dataset: DisplayRepresentation(title: "Form", subtitle: nil, image: .init(systemName: "tablecells")),
        .game: DisplayRepresentation(title: "Game", subtitle: nil, image: .init(systemName: "trophy")),
        .project: DisplayRepresentation(title: "Project", subtitle: nil, image: .init(systemName: "checklist")),
    ]

    init(_ substrate: Substrate) {
        self = switch substrate {
        case .number: .number
        case .time: .time
        case .list: .list
        case .dataset: .dataset
        case .game: .game
        case .project: .project
        }
    }

    var title: LocalizedStringResource {
        switch self {
        case .number: "Number"
        case .time: "Time"
        case .list: "List"
        case .dataset: "Form"
        case .game: "Game"
        case .project: "Project"
        }
    }
}

/// How a day felt, spread over the mood tracker's own scale.
public enum MoodLevel: Int, AppEnum {
    case awful = 1, bad, okay, good, great

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Mood"
    public static let caseDisplayRepresentations: [MoodLevel: DisplayRepresentation] = [
        .awful: DisplayRepresentation(title: "awful", subtitle: nil, image: nil, synonyms: ["terrible", "rough"]),
        .bad: DisplayRepresentation(title: "bad", subtitle: nil, image: nil, synonyms: ["low", "meh"]),
        .okay: DisplayRepresentation(title: "okay", subtitle: nil, image: nil, synonyms: ["fine", "alright"]),
        .good: DisplayRepresentation(title: "good", subtitle: nil, image: nil, synonyms: ["happy"]),
        .great: DisplayRepresentation(title: "great", subtitle: nil, image: nil, synonyms: ["amazing", "fantastic"]),
    ]

    /// `awful` is the lowest rating and `great` the highest.
    public func rating(in range: ClosedRange<Int>) -> Int {
        let span = Double(range.upperBound - range.lowerBound)
        return range.lowerBound + Int((Double(rawValue - 1) / 4 * span).rounded())
    }
}

/// A unit that can be said. Not `MeasureUnit`, which is TrackerKit's: a second
/// type of that name would hide it. The cases and ids are the same.
public enum IntentUnit: String, AppEnum {
    case km, m, cm, mm, mi, yd, ft
    case inch = "in"
    case kg, g, lb, oz, ml
    case litre = "L"
    case flOz = "fl oz"
    case celsius = "°C", fahrenheit = "°F"
    case kmh = "km/h", mph

    public static let typeDisplayRepresentation: TypeDisplayRepresentation = "Unit"
    /// Each title is the app's word for the unit, each synonym one
    /// `Units.recogniseUnit` reads as it.
    public static let caseDisplayRepresentations: [IntentUnit: DisplayRepresentation] = [
        .km: DisplayRepresentation(title: "kilometres", subtitle: nil, image: nil,
                                   synonyms: ["km", "kms", "kilometer", "kilometers", "kilometre"]),
        .mi: DisplayRepresentation(title: "miles", subtitle: nil, image: nil, synonyms: ["mi", "mile"]),
        .m: DisplayRepresentation(title: "metres", subtitle: nil, image: nil, synonyms: ["m", "meter", "meters", "metre"]),
        .yd: DisplayRepresentation(title: "yards", subtitle: nil, image: nil, synonyms: ["yd", "yds", "yard"]),
        .ft: DisplayRepresentation(title: "feet", subtitle: nil, image: nil, synonyms: ["ft", "foot"]),
        .cm: DisplayRepresentation(title: "centimetres", subtitle: nil, image: nil,
                                   synonyms: ["cm", "cms", "centimeter", "centimeters", "centimetre"]),
        .mm: DisplayRepresentation(title: "millimetres", subtitle: nil, image: nil,
                                   synonyms: ["mm", "millimeter", "millimeters", "millimetre"]),
        .inch: DisplayRepresentation(title: "inches", subtitle: nil, image: nil, synonyms: ["in", "inch"]),
        .kg: DisplayRepresentation(title: "kilograms", subtitle: nil, image: nil, synonyms: ["kg", "kgs", "kilo", "kilos", "kilogram"]),
        .g: DisplayRepresentation(title: "grams", subtitle: nil, image: nil, synonyms: ["g", "gram", "gramme", "grammes"]),
        .lb: DisplayRepresentation(title: "pounds", subtitle: nil, image: nil, synonyms: ["lb", "lbs", "pound"]),
        .oz: DisplayRepresentation(title: "ounces", subtitle: nil, image: nil, synonyms: ["oz", "ounce"]),
        .ml: DisplayRepresentation(title: "millilitres", subtitle: nil, image: nil,
                                   synonyms: ["ml", "milliliter", "milliliters", "millilitre"]),
        .litre: DisplayRepresentation(title: "litres", subtitle: nil, image: nil, synonyms: ["L", "liter", "liters", "litre"]),
        .flOz: DisplayRepresentation(title: "fluid ounces", subtitle: nil, image: nil,
                                     synonyms: ["fl oz", "floz", "fl. oz", "fluid ounce"]),
        .celsius: DisplayRepresentation(title: "degrees Celsius", subtitle: nil, image: nil,
                                        synonyms: ["°C", "celsius", "degC", "deg C"]),
        .fahrenheit: DisplayRepresentation(title: "degrees Fahrenheit", subtitle: nil, image: nil,
                                           synonyms: ["°F", "fahrenheit", "degF", "deg F"]),
        .kmh: DisplayRepresentation(title: "kilometres an hour", subtitle: nil, image: nil, synonyms: ["km/h", "kmh", "kph", "kmph"]),
        .mph: DisplayRepresentation(title: "miles an hour", subtitle: nil, image: nil, synonyms: ["mph", "mi/h"]),
    ]
}
#endif
