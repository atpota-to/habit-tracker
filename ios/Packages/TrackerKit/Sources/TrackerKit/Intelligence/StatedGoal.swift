// The on-device model's goal held to what the person typed
// (docs/ios/port/22-foundation-models.md §11.2: "use only their figures"). Told
// so, the model still gives "practise guitar" thirty minutes a day and "under 2
// hours" a week to do it in, and a goal nobody asked for is the one part of a
// suggestion that is easy to miss.

import Foundation

public enum StatedGoal {
    /// The goal over the time the words name, a day when they name none; nil
    /// when it isn't theirs, or is over a year, which no goal is.
    public static func asStated(_ goal: IdeaShape.Goal, in typed: String) -> IdeaShape.Goal? {
        let text = typed.lowercased()
        guard holds(goal, in: text), !year.matches(text) else { return nil }
        let named = periods.filter { $0.1.matches(text) }.map(\.0)
        func over(_ per: IdeaShape.Period) -> IdeaShape.Period {
            switch named.count {
            case 0: .day
            case 1: named[0]
            // "3 times a week, in the morning": the model's own reading.
            default: per
            }
        }
        return switch goal {
        case .streak(let times, let per): .streak(times: times, per: over(per))
        case .total(let x, let per): .total(amount: x, per: over(per))
        case .average(let x, let per): .average(amount: x, per: over(per))
        case .limit(let x, let per): .limit(amount: x, per: over(per))
        case .range: goal
        }
    }

    private static let periods: [(IdeaShape.Period, JSPattern)] = [
        (.day, JSPattern(#"\b(?:days?|daily|nights?|nightly|mornings?|evenings?|afternoons?|today)\b"#)),
        (.week, JSPattern(#"\bweek(?:s|ly)?\b|"# + weekdays)),
        (.month, JSPattern(#"\bmonth(?:s|ly)?\b"#)),
    ]
    private static let year = JSPattern(#"\b(?:years?|yearly|annual(?:ly)?)\b"#)

    /// Each of its figures is in what was typed, as digits or in words and in
    /// hours or in minutes; a streak's words say how often.
    static func holds(_ goal: IdeaShape.Goal, in typed: String) -> Bool {
        let text = typed.lowercased(), stated = figures(in: text)
        func has(_ x: Double) -> Bool {
            stated.contains { said in [said, said * 60, said / 60].contains { abs($0 - x) < 1e-6 } }
        }
        return switch goal {
        case .streak(let times, _): howOften.matches(text) && (times <= 1 || has(Double(times)) || weekday.matches(text))
        case .total(let x, _), .average(let x, _), .limit(let x, _): has(x)
        case .range(let low, let high): has(low) && has(high)
        }
    }

    private static let howOften = JSPattern(
        #"\b(?:every|each|per|daily|nightly|weekly|monthly|once|twice|times|days?|nights?|weeks?|months?|mornings?|evenings?)\b|"# + weekdays)
    private static let weekday = JSPattern(weekdays)
    private static let weekdays = #"\b(?:weekdays?|weekends?|(?:mon|tues|wednes|thurs|fri|satur|sun)days?)\b"#

    // MARK: Figures

    private static let digits = JSPattern(#"(\d+(?:[.,]\d+)*)\s*(k\b)?"#)
    private static let hoursAndMinutes = JSPattern(#"(\d+)\s*h(?:ours?|rs?)?\s*(?:and\s*)?(\d+)"#)
    private static let word = JSPattern(#"\b[a-z]+\b"#)

    /// Every figure in a sentence, each way it can be read.
    static func figures(in text: String) -> Set<Double> {
        var out = Set<Double>()
        for match in digits.allMatches(in: text) {
            guard let said = match[1] else { continue }
            // 10,000 and 10.000, and 2.5 and 2,5.
            let ways = [said.replacingOccurrences(of: ",", with: ""), said.replacingOccurrences(of: ".", with: "").replacingOccurrences(of: ",", with: ".")]
            for x in ways.compactMap(Double.init) {
                out.insert(x)
                if match[2] != nil { out.insert(x * 1000) }
            }
        }
        for match in hoursAndMinutes.allMatches(in: text) {
            if let hours = match[1].flatMap(Double.init), let minutes = match[2].flatMap(Double.init) { out.insert(hours * 60 + minutes) }
        }
        var last: Double?
        for word in word.allMatches(in: text).compactMap({ $0[0] }) {
            var said = words[word]
            if let one = said, one < 10, let tens = last, tens >= 20, tens < 100 { said = tens + one }
            if let times = multiples[word] { said = (last ?? 1) * times }
            if let said { out.insert(said) }
            last = said
        }
        return out
    }

    private static let multiples: [String: Double] = ["dozen": 12, "hundred": 100, "thousand": 1000]
    private static let words: [String: Double] = [
        "no": 0, "zero": 0, "never": 0, "without": 0, "quit": 0, "stop": 0, "half": 0.5,
        "a": 1, "an": 1, "one": 1, "once": 1, "each": 1, "every": 1, "daily": 1, "nightly": 1, "weekly": 1, "monthly": 1,
        "two": 2, "twice": 2, "couple": 2, "pair": 2, "three": 3, "four": 4, "five": 5, "six": 6, "seven": 7, "eight": 8, "nine": 9, "ten": 10,
        "eleven": 11, "twelve": 12, "thirteen": 13, "fourteen": 14, "fifteen": 15, "sixteen": 16, "seventeen": 17, "eighteen": 18, "nineteen": 19,
        "twenty": 20, "thirty": 30, "forty": 40, "fifty": 50, "sixty": 60, "seventy": 70, "eighty": 80, "ninety": 90,
    ]
}
