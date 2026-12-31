// Units: `src/utils/units.js` (docs/ios/port/07-utils-units-metrics.md
// §2.1, §3.2, §3.3, vectors §5.1.1 to §5.1.11 and §5.1.13; check-units). The
// rows marked Node were computed by Node 22 from the web module as it is
// (K2.1a's differential run, TZ=Europe/London). `MeasureFixtures` holds 07
// §5's record fixtures for the five measure suites.

import Foundation
import Testing
@testable import TrackerKit

/// 07 §5's fixtures: `RUN`, `WATER`, `SLEEP`, `ODD`, `GLASSES`, `MASS`,
/// `TEMP`, `LIFT`, `LIFTS`, `VOL`, `WORK`, `DS`, and `V(system, did)`.
enum MeasureFixtures {
    static let me = "did:plc:me"
    static let them = "did:plc:them"
    static let enUS = Locale(identifier: "en_US")
    static let london = TimeZone(identifier: "Europe/London")!

    static func viewer(_ system: UnitSystem, _ did: String?) -> UnitsViewer {
        UnitsViewer(system: system, did: did)
    }

    static let runGoal: JSONObject = [
        "type": "reach", "basis": "value", "aggregation": "sum", "direction": "increase",
        "targetValue": 20_000_000, "period": "week", "scope": "current", "cadence": ["frequency": "weekly"],
    ]

    static func run(_ did: String = me, _ extra: JSONObject = [:]) -> FigureHolder {
        let value: JSONObject = [
            "name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3,
            "goal": .object(runGoal),
        ]
        return FigureHolder(uri: "at://\(did)/app.ethogram.number/run",
                            value: value.merging(extra) { $1 })
    }

    static let water = FigureHolder(uri: "at://\(me)/app.ethogram.number/3kw",
                                    value: ["inputMethod": "counter", "unit": "glasses", "scale": 0])
    static let sleep = FigureHolder(uri: "at://\(me)/app.ethogram.number/s",
                                    value: ["inputMethod": "value", "unit": "hrs", "scale": 1])
    static let odd = FigureHolder(uri: nil, value: ["inputMethod": "value", "unit": "x", "scale": 9])
    static let glassesGoal: JSONObject = ["type": "reach", "targetValue": 8]
    static let glasses = FigureHolder(uri: "at://\(me)/app.ethogram.number/g",
                                      value: ["inputMethod": "value", "unit": "glasses", "scale": 0,
                                              "goal": .object(glassesGoal)])

    static func mass(_ extra: JSONObject = [:]) -> FigureHolder {
        let value: JSONObject = ["inputMethod": "value", "dimension": "mass", "unit": "g", "scale": 1]
        return FigureHolder(uri: "at://\(me)/app.ethogram.number/w", value: value.merging(extra) { $1 })
    }

    static let temp = FigureHolder(uri: "at://\(me)/app.ethogram.number/t",
                                   value: ["inputMethod": "value", "dimension": "temperature", "unit": "°C",
                                           "scale": 2])

    static let lift = FigureHolder(uri: "at://\(them)/app.ethogram.dataset/3kl", value: [
        "fields": [
            ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1, "unitOverride": "lb"],
            ["key": "reps", "type": "number", "unit": "reps", "scale": 0],
            ["key": "secs", "type": "duration", "unit": "min", "scale": 2],
        ],
        "rollups": [
            ["key": "vol", "expr": "reps * weight", "dimension": "mass"],
            ["key": "n", "expr": "reps", "unit": "r", "scale": 1],
        ],
    ])

    static let lifts = FigureHolder(uri: "at://\(me)/app.ethogram.dataset/lifts", value: [
        "name": "Lifts", "inputMethod": "form",
        "fields": [
            ["key": "sets", "label": "Sets", "type": "number", "scale": 0],
            ["key": "reps", "label": "Reps", "type": "number", "scale": 0],
            ["key": "weight", "label": "Weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1],
        ],
        "rollups": [
            ["key": "volume", "label": "Volume", "expr": "sets * reps * weight", "dimension": "mass", "unit": "g",
             "scale": 0],
        ],
    ])
    static let vol: JSONObject = ["type": "reach", "basis": "rollup", "key": "volume", "targetValue": 10_000_000]

    static func work(_ did: String, _ sport: String, _ extra: JSONObject = [:],
                     mode: String = "workout") -> FigureHolder {
        let distance: JSONObject = ["key": "distance", "label": "Distance", "type": "number",
                                    "dimension": "distance", "unit": "m", "scale": 3]
        return FigureHolder(uri: "at://\(did)/app.ethogram.dataset/3kw", value: [
            "entryMode": .string(mode), "sport": .string(sport),
            "fields": [
                .object(distance.merging(extra) { $1 }),
                ["key": "elevation", "type": "number", "dimension": "elevation", "unit": "m", "scale": 3],
                ["key": "moving", "type": "duration", "unit": "s", "scale": 0],
            ],
        ])
    }

    static func ds(_ did: String) -> FigureHolder {
        FigureHolder(uri: "at://\(did)/app.ethogram.dataset/3kx", value: [
            "fields": [
                ["key": "exercise", "type": "text"],
                ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1, "unitOverride": "lb"],
                ["key": "reps", "type": "number", "unit": "reps", "scale": 0],
                ["key": "d", "type": "duration", "dimension": "distance"],
                ["key": "notype", "dimension": "mass"],
                ["key": "emptytype", "type": "", "dimension": "mass"],
            ],
            "rollups": [
                ["key": "volume", "expr": "reps * weight", "dimension": "mass"],
                ["key": "pinned", "expr": "reps", "dimension": "mass", "unitOverride": "lb"],
            ],
        ])
    }

    /// `measureOfSpec({ dimension })`, no owner.
    static func spec(_ d: MeasureDimension) -> Measure { Measure(dimension: d) }
}

@Suite struct UnitsTests {
    typealias F = MeasureFixtures

    // MARK: 5.1.1 The tables

    @Test func unitTable() {
        // id, family, system, decimals, step, words, factor, toBase(1), fromBase(1)
        let rows: [(MeasureUnit, String, UnitSystem, Int, Double, String, Double?, Double, Double)] = [
            (.km, "m", .metric, 2, 0.1, "kilometres", 1000, 1000, 0.001),
            (.m, "m", .metric, 0, 1, "metres", 1, 1, 1),
            (.cm, "m", .metric, 1, 0.5, "centimetres", 0.01, 0.01, 100),
            (.mm, "m", .metric, 1, 0.5, "millimetres", 0.001, 0.001, 1000),
            (.mi, "m", .imperial, 2, 0.1, "miles", 1609.344, 1609.344, 0.0006213711922373339),
            (.yd, "m", .imperial, 0, 1, "yards", 0.9144, 0.9144, 1.0936132983377078),
            (.ft, "m", .imperial, 0, 1, "feet", 0.3048, 0.3048, 3.280839895013123),
            (.inch, "m", .imperial, 1, 0.5, "inches", 0.0254, 0.0254, 39.37007874015748),
            (.kg, "g", .metric, 1, 0.1, "kilograms", 1000, 1000, 0.001),
            (.g, "g", .metric, 0, 1, "grams", 1, 1, 1),
            (.lb, "g", .imperial, 1, 0.1, "pounds", 453.59237, 453.59237, 0.002204622621848776),
            (.oz, "g", .imperial, 1, 0.1, "ounces", 28.349523125, 28.349523125, 0.035273961949580414),
            (.ml, "ml", .metric, 0, 10, "millilitres", 1, 1, 1),
            (.litre, "ml", .metric, 2, 0.1, "litres", 1000, 1000, 0.001),
            (.flOz, "ml", .imperial, 1, 1, "fluid ounces", 29.5735295625, 29.5735295625, 0.033814022701843),
            (.celsius, "C", .metric, 1, 0.1, "degrees Celsius", 1, 1, 1),
            (.fahrenheit, "C", .imperial, 1, 0.1, "degrees Fahrenheit", nil, -17.22222222222222, 33.8),
            (.kmh, "mps", .metric, 1, 0.1, "kilometres an hour", 1.0 / 3.6, 0.2777777777777778, 3.5999999999999996),
            (.mph, "mps", .imperial, 1, 0.1, "miles an hour", 0.44704, 0.44704, 2.2369362920544025),
        ]
        #expect(rows.map(\.0) == MeasureUnit.allCases, "UNITS' key order")
        #expect(MeasureUnit.allCases.map(\.rawValue) == [
            "km", "m", "cm", "mm", "mi", "yd", "ft", "in", "kg", "g", "lb", "oz", "ml", "L", "fl oz", "°C", "°F",
            "km/h", "mph",
        ])
        for (u, family, system, decimals, step, words, factor, to1, from1) in rows {
            #expect(u.family == family, "\(u) family")
            #expect(u.system == system, "\(u) system")
            #expect(u.decimals == decimals, "\(u) decimals")
            #expect(u.step == step, "\(u) step")
            #expect(u.words == words, "\(u) words")
            #expect(u.factor == factor, "\(u) factor")
            #expect(u.toBase(1) == to1, "\(u) toBase(1)")
            #expect(u.fromBase(1) == from1, "\(u) fromBase(1)")
            #expect(Units.decimalsFor(u.rawValue) == decimals)
            #expect(Units.stepFor(u.rawValue) == step)
            #expect(Units.unitWords(u.rawValue) == words)
        }
        #expect(MeasureUnit.kmh.factor == 0.2777777777777778)
        #expect(MeasureUnit.celsius.rawValue.unicodeScalars.first?.value == 0xB0)
        #expect(MeasureUnit.flOz.rawValue == "fl\u{20}oz")
    }

    @Test func dimensionTable() {
        // id, label, base, scale, metric, imperial, units, counterparts
        let rows: [(MeasureDimension, String, String, Int, MeasureUnit, MeasureUnit, [MeasureUnit],
                    [(MeasureUnit, MeasureUnit)])] = [
            (.distance, "Distance", "m", 3, .km, .mi, [.km, .mi, .m, .yd], [(.km, .mi), (.mi, .km), (.m, .yd), (.yd, .m)]),
            (.elevation, "Elevation", "m", 3, .m, .ft, [.m, .ft], [(.m, .ft), (.ft, .m)]),
            (.length, "Length", "m", 4, .cm, .inch, [.cm, .inch, .mm, .m, .ft],
             [(.cm, .inch), (.inch, .cm), (.mm, .inch), (.m, .ft), (.ft, .m)]),
            (.mass, "Weight", "g", 1, .kg, .lb, [.kg, .lb, .g, .oz], [(.kg, .lb), (.lb, .kg), (.g, .oz), (.oz, .g)]),
            (.volume, "Volume", "ml", 1, .ml, .flOz, [.ml, .litre, .flOz], [(.ml, .flOz), (.litre, .flOz), (.flOz, .ml)]),
            (.temperature, "Temperature", "°C", 2, .celsius, .fahrenheit, [.celsius, .fahrenheit],
             [(.celsius, .fahrenheit), (.fahrenheit, .celsius)]),
            (.speed, "Speed", "m/s", 3, .kmh, .mph, [.kmh, .mph], [(.kmh, .mph), (.mph, .kmh)]),
        ]
        #expect(rows.map(\.0) == MeasureDimension.allCases, "DIMENSIONS' key order")
        for (d, label, base, scale, metric, imperial, units, counterparts) in rows {
            #expect(d.label == label)
            #expect(d.base == base)
            #expect(d.scale == scale)
            #expect(d.unit(.metric) == metric)
            #expect(d.unit(.imperial) == imperial)
            #expect(d.units == units)
            #expect(Units.unitsForDimension(d.rawValue) == units)
            for (from, to) in counterparts { #expect(d.counterpart(from) == to, "\(d) \(from)") }
            for u in MeasureUnit.allCases where !units.contains(u) { #expect(d.counterpart(u) == nil) }
            // check-units "every dimension"
            #expect(units.contains(d.unit(.metric)) && units.contains(d.unit(.imperial)))
            for u in units {
                let c = d.counterpart(u)
                #expect(c.map { units.contains($0) } == true, "\(d) \(u) counterpart is of it")
                #expect(c?.system != u.system, "\(d) \(u) counterpart's system")
            }
        }
        #expect(MeasureDimension.pickerOrder == [.distance, .mass, .volume, .length, .elevation, .temperature, .speed])
        #expect(UnitSystem.allCases.map(\.words) == ["Metric", "Imperial"])
        #expect(Units.systems == [.metric, .imperial])
        #expect(Units.sportDistanceUnits.count == 2)
        #expect(Units.sportDistanceUnits["swim"] == SportUnits(metric: .m, imperial: .yd))
        #expect(Units.sportDistanceUnits["row"] == SportUnits(metric: .m, imperial: .yd))
        #expect(SportUnits(metric: .m, imperial: .yd)[.imperial] == .yd)
        #expect(Units.imperialRegions == ["US", "LR", "MM", "PR", "GU", "VI", "AS", "MP", "UM"])
    }

    @Test func dimensionLookups() {
        #expect(Units.unitsForDimension("mass") == [.kg, .lb, .g, .oz])
        #expect(Units.unitsForDimension("nope") == [])
        #expect(Units.unitsForDimension(nil) == [])
        #expect(Units.isDimension("distance"))
        for word in ["constructor", "toString", "hasOwnProperty", "__proto__", "Distance", ""] {
            #expect(!Units.isDimension(word), "\(word)")
        }
        #expect(!Units.isDimension(nil))
        #expect(Units.isUnitOf("yd", "distance"))
        #expect(!Units.isUnitOf("ft", "distance"))
        #expect(!Units.isUnitOf("km", "nope"))
        #expect(!Units.isUnitOf(nil, "distance"))
        #expect(!Units.isUnitOf("km", nil))
        #expect(!Units.isUnitOf("constructor", "distance"))
        // Node: own keys only (C-179); "in" is a unit, "inch" is not.
        #expect(Units.isUnitOf("in", "length"))
        #expect(!Units.isUnitOf("inch", "length"))
        #expect(!Units.isUnitOf("L", "distance"))
    }

    // MARK: 5.1.2 Conversions

    @Test func conversions() {
        let toBase: [(JSONValue?, String?, Double?)] = [
            (1, "mi", 1609.344), (1, "lb", 453.59237), (1, "oz", 28.349523125), (1, "fl oz", 29.5735295625),
            (1, "mph", 0.44704),
            (100, "°F", 37.77777777777778), (32, "°F", 0), (98.6, "°F", 37), (-40, "°F", -40),
            (10, "km/h", 2.7777777777777777), (36, "km/h", 10),
            (3.1, "mi", 4988.9664), (26.2, "mi", 42164.8128), (0.1, "km", 100), (0.3, "km", 300),
            (.null, "km", 0), ("", "km", 0), ("3.1", "mi", 4988.9664), ("x", "km", nil),
            // Node
            (1, "m/s", nil), (1, "constructor", nil), (1, nil, nil), (nil, "km", nil), (" ", "km", 0),
            (true, "km", 1000), (.double(.infinity), "km", nil), (.double(.nan), "km", nil), ("1e3", "m", 1000),
            ("0x10", "m", 16), ("1,650", "m", nil), (["5"], "m", 5), ([:], "m", nil),
        ]
        for (x, u, want) in toBase {
            #expect(Units.toBase(x, u) == want, "toBase(\(String(describing: x)), \(String(describing: u)))")
        }
        let toDisplay: [(JSONValue?, String?, Double?)] = [
            (100, "°F", 212), (0, "°F", 32), (37, "°F", 98.6),
            (10, "km/h", 36), (1609.344, "mi", 1), (5230, "mi", 3.2497713354012565),
            (1000, "L", 1), (42195, "km", 42.195), (1508.76, "yd", 1650),
            (.null, "km", 0), (5, "furlong", nil), (nil, "km", nil),
            // Node
            (1, "km/h", 3.5999999999999996), (-0.0, "km", -0.0), (1e308, "mm", .infinity),
        ]
        for (x, u, want) in toDisplay {
            #expect(Units.toDisplay(x, u) == want, "toDisplay(\(String(describing: x)), \(String(describing: u)))")
        }
        #expect(Units.toBase(3.1, "mi") == 4988.9664)
        #expect(Units.toDisplay(5230.0, "mi") == 3.2497713354012565)
    }

    @Test func storedConversions() {
        let v = F.viewer(.metric, F.me)
        let dist = F.spec(.distance), temp = F.spec(.temperature)
        #expect(Units.storedToDisplay(.null, dist, FigureOpts(unit: .km), viewer: v) == 0)
        #expect(Units.displayToStored(.null, dist, FigureOpts(unit: .km), viewer: v) == 0)
        #expect(Units.displayToStored(.null, temp, FigureOpts(unit: .fahrenheit), viewer: v) == -1778)
        #expect(Units.storedToBase(.null, dist) == 0)
        #expect(Units.storedToBase(nil, dist) == nil)
        #expect(Units.storedToBase(5, nil) == nil)
        #expect(Units.storedToDisplay(5, nil, viewer: v) == nil)
        #expect(Units.displayToStored(5, nil, viewer: v) == nil)
        #expect(Units.displayToStored(5.23, dist, FigureOpts(unit: .km), viewer: v) == 5_230_000)
        #expect(Units.displayToStored(3.1, dist, FigureOpts(unit: .mi), viewer: v) == 4_988_966)
        #expect(Units.displayToStored(68, temp, FigureOpts(unit: .fahrenheit), viewer: v) == 2000)
        #expect(Units.displayToStored(-0.005, temp, FigureOpts(unit: .celsius), viewer: v) == 0)
        #expect(Units.displayToStored(0.0005, dist, FigureOpts(unit: .m), viewer: v) == 1)
        #expect(Units.displayToStored(-0.0005, dist, FigureOpts(unit: .m), viewer: v) == 0)
        #expect(Units.storedToDisplay(4_988_966, dist, FigureOpts(unit: .mi), viewer: v) == 3.099999751451523)
        #expect(Units.storedToDisplay(2000, temp, FigureOpts(unit: .fahrenheit), viewer: v) == 68)
        #expect(Units.storedToBase(5_230_000, dist) == 5230)
        // Node: past Int, non-finite, and the viewer's own unit.
        #expect(Units.displayToStored(1e300, dist, FigureOpts(unit: .km), viewer: v) == nil)
        #expect(Units.displayToStored("x", dist, viewer: v) == nil)
        #expect(Units.displayToStored(5, dist, viewer: v) == 5_000_000)
        #expect(Units.displayToStored(5, dist, viewer: F.viewer(.imperial, F.me)) == 8_046_720)
        #expect(Units.storedToDisplay("", dist, viewer: v) == 0)
        #expect(Units.storedToDisplay(nil, dist, viewer: v) == nil)
    }

    @Test func storedRoundTrips() {
        // check-units "stored integers": each sample cut to the unit's places
        // stores as an integer and reads back the same at those places.
        let v = F.viewer(.metric, F.me)
        for d in MeasureDimension.allCases {
            let m = F.spec(d)
            for u in d.units {
                for x in [0.5, 3.1, 25, 26.2, 98.6, 1650, 180.4] {
                    let cut = jsNumber(string: jsToFixed(x, u.decimals))
                    guard let stored = Units.displayToStored(.double(cut), m, FigureOpts(unit: u), viewer: v) else {
                        Issue.record("\(d) \(u) \(x) did not store")
                        continue
                    }
                    let back = Units.storedToDisplay(.int(stored), m, FigureOpts(unit: u), viewer: v) ?? .nan
                    #expect(jsToFixed(back, u.decimals) == jsToFixed(cut, u.decimals), "\(d) \(u) \(x)")
                }
            }
        }
    }

    // MARK: 5.1.3 The MCP parity samples

    static let samples: [Double] = [0, 1, 2.5, 3.1, 5, 21.0975, 42.195, 80, 98.6, 123.456, -40, 1e6]

    @Test func parityStored() {
        let rows: [(MeasureDimension, MeasureUnit, [Int])] = [
            (.distance, .km, [0, 1000000, 2500000, 3100000, 5000000, 21097500, 42195000, 80000000, 98600000, 123456000, -40000000, 1000000000000]),
            (.distance, .mi, [0, 1609344, 4023360, 4988966, 8046720, 33953135, 67906270, 128747520, 158681318, 198683173, -64373760, 1609344000000]),
            (.distance, .m, [0, 1000, 2500, 3100, 5000, 21098, 42195, 80000, 98600, 123456, -40000, 1000000000]),
            (.distance, .yd, [0, 914, 2286, 2835, 4572, 19292, 38583, 73152, 90160, 112888, -36576, 914400000]),
            (.elevation, .m, [0, 1000, 2500, 3100, 5000, 21098, 42195, 80000, 98600, 123456, -40000, 1000000000]),
            (.elevation, .ft, [0, 305, 762, 945, 1524, 6431, 12861, 24384, 30053, 37629, -12192, 304800000]),
            (.length, .cm, [0, 100, 250, 310, 500, 2110, 4220, 8000, 9860, 12346, -4000, 100000000]),
            (.length, .inch, [0, 254, 635, 787, 1270, 5359, 10718, 20320, 25044, 31358, -10160, 254000000]),
            (.length, .mm, [0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000]),
            (.length, .m, [0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000]),
            (.length, .ft, [0, 3048, 7620, 9449, 15240, 64305, 128610, 243840, 300533, 376294, -121920, 3048000000]),
            (.mass, .kg, [0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000]),
            (.mass, .lb, [0, 4536, 11340, 14061, 22680, 95697, 191393, 362874, 447242, 559987, -181437, 4535923700]),
            (.mass, .g, [0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000]),
            (.mass, .oz, [0, 283, 709, 879, 1417, 5981, 11962, 22680, 27953, 34999, -11340, 283495231]),
            (.volume, .ml, [0, 10, 25, 31, 50, 211, 422, 800, 986, 1235, -400, 10000000]),
            (.volume, .litre, [0, 10000, 25000, 31000, 50000, 210975, 421950, 800000, 986000, 1234560, -400000, 10000000000]),
            (.volume, .flOz, [0, 296, 739, 917, 1479, 6239, 12479, 23659, 29160, 36510, -11829, 295735296]),
            (.temperature, .celsius, [0, 100, 250, 310, 500, 2110, 4220, 8000, 9860, 12346, -4000, 100000000]),
            (.temperature, .fahrenheit, [-1778, -1722, -1639, -1606, -1500, -606, 566, 2667, 3700, 5081, -4000, 55553778]),
            (.speed, .kmh, [0, 278, 694, 861, 1389, 5860, 11721, 22222, 27389, 34293, -11111, 277777778]),
            (.speed, .mph, [0, 447, 1118, 1386, 2235, 9431, 18863, 35763, 44078, 55190, -17882, 447040000]),
        ]
        let v = F.viewer(.metric, nil)
        for (d, u, want) in rows {
            let got = Self.samples.map { Units.displayToStored($0, F.spec(d), FigureOpts(unit: u), viewer: v) }
            #expect(got == want.map { Optional($0) }, "\(d) \(u)")
        }
    }

    @Test func parityToBase() {
        let rows: [(MeasureUnit, [Double])] = [
            (.cm, [0, 0.01, 0.025, 0.031000000000000003, 0.05, 0.210975, 0.42195, 0.8, 0.986, 1.23456, -0.4, 10000]),
            (.mm, [0, 0.001, 0.0025, 0.0031000000000000003, 0.005, 0.0210975, 0.042195, 0.08, 0.0986, 0.12345600000000001, -0.04, 1000]),
            (.mi, [0, 1609.344, 4023.36, 4988.9664, 8046.72, 33953.13504, 67906.27008, 128747.52, 158681.3184, 198683.17286400002, -64373.76, 1609344000]),
            (.yd, [0, 0.9144, 2.286, 2.8346400000000003, 4.572, 19.291554, 38.583108, 73.152, 90.15983999999999, 112.8881664, -36.576, 914400]),
            (.ft, [0, 0.3048, 0.762, 0.94488, 1.524, 6.430518, 12.861036, 24.384, 30.05328, 37.6293888, -12.192, 304800]),
            (.inch, [0, 0.0254, 0.0635, 0.07874, 0.127, 0.5358765, 1.071753, 2.032, 2.5044399999999998, 3.1357824, -1.016, 25400]),
            (.lb, [0, 453.59237, 1133.980925, 1406.1363470000001, 2267.96185, 9569.665026075001, 19139.330052150002, 36287.3896, 44724.207682, 55998.69963072, -18143.6948, 453592370]),
            (.oz, [0, 28.349523125, 70.8738078125, 87.88352168750001, 141.747615625, 598.1040641296876, 1196.2081282593751, 2267.96185, 2795.262980125, 3499.91872692, -1133.980925, 28349523.125]),
            (.flOz, [0, 29.5735295625, 73.93382390625, 91.67794164375, 147.8676478125, 623.9275399448437, 1247.8550798896874, 2365.882365, 2915.9500148624998, 3651.029665668, -1182.9411825, 29573529.5625]),
            (.fahrenheit, [-17.77777777777778, -17.22222222222222, -16.38888888888889, -16.055555555555557, -15, -6.0569444444444445, 5.663888888888889, 26.666666666666668, 37, 50.808888888888895, -40, 555537.7777777778]),
            (.kmh, [0, 0.2777777777777778, 0.6944444444444444, 0.8611111111111112, 1.3888888888888888, 5.860416666666667, 11.720833333333333, 22.22222222222222, 27.38888888888889, 34.29333333333334, -11.11111111111111, 277777.7777777778]),
            (.mph, [0, 0.44704, 1.1176, 1.385824, 2.2352, 9.4314264, 18.8628528, 35.7632, 44.078143999999995, 55.18977024, -17.8816, 447040]),
        ]
        for (u, want) in rows {
            #expect(Self.samples.map { Units.toBase($0, u.rawValue) } == want.map { Optional($0) }, "\(u)")
        }
        // The integer-looking rows are `x * f` exactly.
        for u in [MeasureUnit.km, .m, .kg, .g, .ml, .litre, .celsius] {
            #expect(Self.samples.map { Units.toBase($0, u.rawValue) } == Self.samples.map { $0 * (u.factor ?? .nan) })
        }
    }

    // MARK: 5.1.4 measureOf

    @Test func measureOfTrackers() {
        func m(_ d: MeasureDimension, _ o: MeasureUnit?, _ owner: String?) -> Measure {
            Measure(dimension: d, override: o, ownerDid: owner)
        }
        #expect(Units.measureOf(F.run()) == m(.distance, nil, F.me))
        #expect(Units.measureOf(F.run(F.them, ["unitOverride": "yd"])) == m(.distance, .yd, F.them))
        #expect(Units.measureOf(F.run(F.me, ["unitOverride": "kg"])) == m(.distance, nil, F.me))
        #expect(Units.measureOf(FigureHolder(jsObject: ["value": ["name": "Water", "unit": "glasses", "scale": 0]])) == nil)
        #expect(Units.measureOf(FigureHolder(jsObject: ["value": ["dimension": "parsecs", "unit": "pc"]])) == nil)
        #expect(Units.measureOf(FigureHolder(jsObject: ["inputMethod": "value", "dimension": "mass", "unit": "g",
                                                       "scale": 1])) == m(.mass, nil, nil))
        #expect(Units.measureOf(FigureHolder(jsObject: ["did": "did:plc:x", "dimension": "mass"]))
            == m(.mass, nil, "did:plc:x"))
        let handle = "at://alice.test/app.ethogram.number/1"
        #expect(Units.measureOf(FigureHolder(uri: handle, value: ["dimension": "mass"])) == m(.mass, nil, nil))
        #expect(Units.measureOf(FigureHolder(uri: handle, did: "did:plc:x", value: ["dimension": "mass"]))
            == m(.mass, nil, "did:plc:x"))
        func value(_ v: JSONObject) -> Measure? { Units.measureOf(FigureHolder(uri: nil, value: v)) }
        #expect(value(["inputMethod": "counter", "dimension": "distance"]) == nil)
        #expect(value(["inputMethod": "value", "dimension": "distance", "connection": ["collection": "x.y.z"]]) == nil)
        #expect(value(["dimension": "distance"]) == m(.distance, nil, nil))
        #expect(value(["inputMethod": "", "dimension": "distance"]) == m(.distance, nil, nil))
        #expect(value(["connection": "", "dimension": "distance"]) == m(.distance, nil, nil))
        #expect(value(["dimension": "distance", "connection": [:]]) == nil)
        #expect(value(["inputMethod": "form", "dimension": "distance"]) == nil)
        #expect(Units.measureOf(nil) == nil)
        // Node
        #expect(value(["dimension": "distance", "connection": .null, "inputMethod": .null]) == m(.distance, nil, nil))
        #expect(value(["dimension": "distance", "connection": 0]) == m(.distance, nil, nil))
        #expect(value(["dimension": "distance", "connection": []]) == nil)
        #expect(value(["dimension": "constructor"]) == nil)
        #expect(value(["dimension": "distance", "unitOverride": "constructor"]) == m(.distance, nil, nil))
        #expect(Units.measureOf(FigureHolder(jsObject: ["did": "", "dimension": "mass"])) == m(.mass, nil, nil))
        #expect(Units.measureOf(FigureHolder(jsObject: ["value": [1, 2], "dimension": "mass"])) == nil)
        #expect(Units.measureOf(FigureHolder(jsObject: ["value": "x", "dimension": "mass"])) == m(.mass, nil, nil))
        #expect(Units.measureOf(FigureHolder(jsObject: ["uri": 5, "did": "did:plc:x", "dimension": "mass"]))
            == m(.mass, nil, "did:plc:x"))
    }

    @Test func measureOfColumnsAndRollups() {
        let ds = F.ds(F.me)
        func col(_ k: String) -> Measure? { Units.measureOf(ds, field: .column(k)) }
        #expect(col("weight") == Measure(dimension: .mass, override: .lb, ownerDid: F.me))
        for k in ["reps", "nope", "d", "", "exercise"] { #expect(col(k) == nil, "\(k)") }
        #expect(col("notype") == Measure(dimension: .mass, ownerDid: F.me))
        #expect(col("emptytype") == Measure(dimension: .mass, ownerDid: F.me))
        #expect(Units.measureOf(ds, field: .rollup("volume")) == Measure(dimension: .mass, ownerDid: F.me))
        #expect(Units.measureOf(ds, field: .rollup("pinned")) == Measure(dimension: .mass, override: .lb, ownerDid: F.me))
        #expect(Units.measureOf(ds, field: .rollup("nope")) == nil)
        #expect(Units.measureOf(ds, field: .rollup("")) == nil)
        // Node: a rollup has no type gate; a column's type gate is truthiness.
        let odd = FigureHolder(uri: nil, value: [
            "fields": [["key": "a", "type": .null, "dimension": "mass"], ["key": "b", "type": 0, "dimension": "mass"],
                       ["key": "c", "type": "Number", "dimension": "mass"], .null, 5],
            "rollups": [["key": "r", "type": "text", "dimension": "mass"]],
        ])
        #expect(Units.measureOf(odd, field: .column("a")) == Measure(dimension: .mass))
        #expect(Units.measureOf(odd, field: .column("b")) == Measure(dimension: .mass))
        #expect(Units.measureOf(odd, field: .column("c")) == nil)
        #expect(Units.measureOf(odd, field: .rollup("r")) == Measure(dimension: .mass))
        // The first column with the key wins.
        let twice = FigureHolder(uri: nil, value: ["fields": [["key": "w", "type": "text"],
                                                              ["key": "w", "dimension": "mass"]]])
        #expect(Units.measureOf(twice, field: .column("w")) == nil)
        // A truthy `fields` or `rollups` that is no array: the JS throws
        // (`.find is not a function`); Swift finds no column (the parity run's
        // one class of JS throw besides a prototype word).
        let notArrays = FigureHolder(uri: nil, value: ["fields": "x", "rollups": "nope", "dimension": "mass"])
        #expect(Units.measureOf(notArrays, field: .column("a")) == nil)
        #expect(Units.measureOf(notArrays, field: .rollup("r")) == nil)
        #expect(Units.measureOf(notArrays) == Measure(dimension: .mass))
        #expect(Figures.recordScale(notArrays, FigureOpts(field: .rollup("r"))) == 0)
        #expect(Figures.figureUnit(notArrays, FigureOpts(field: .column("a")), viewer: UnitsViewer(system: .metric, did: nil)) == "")
    }

    @Test func measureOfOwners() {
        let member = "at:space/did:plc:alex/app.ethogram.group/3abc/did:plc:mira/app.ethogram.number/r1"
        #expect(Units.measureOf(FigureHolder(uri: member, value: ["dimension": "mass"]))?.ownerDid == "did:plc:mira")
        let bare = "at:space/did:plc:alex/app.ethogram.group/3abc"
        #expect(Units.measureOf(FigureHolder(uri: bare, value: ["dimension": "mass"])) == Measure(dimension: .mass))
        // Node
        let rows: [(String, String?)] = [
            ("at://did:plc:a", "did:plc:a"), ("at://did:plc:a/", "did:plc:a"), ("at://", nil), ("at:///x", nil),
            ("AT://did:plc:a/c/r", nil), ("did:plc:a", nil), ("at://did:web:x.test/c/r", "did:web:x.test"),
            ("at:space/did:plc:alex/t/s/did:plc:mira/c/r", "did:plc:mira"), ("at:space/did:plc:alex/t/s", nil),
            ("at:space/did:plc:alex/t/s/alice.test/c/r", nil), ("at:space/did:plc:alex/t/s/did:plc:mira", nil),
            ("at://did:plc:alex/space", "did:plc:alex"), ("at://did/c/r", nil),
        ]
        for (uri, want) in rows {
            #expect(Units.didOfUri(uri) == want, "\(uri)")
            let fallback = Units.measureOf(FigureHolder(uri: uri, did: "did:plc:z", value: ["dimension": "mass"]))
            #expect(fallback?.ownerDid == (want ?? "did:plc:z"), "\(uri) with a did")
        }
        #expect(Units.didOfUri(nil) == nil)
    }

    @Test func measureOfWorkouts() {
        let swim = Units.measureOf(F.work(F.them, "swim"), field: .column("distance"))
        #expect(swim == Measure(dimension: .distance, ownerDid: F.them, reads: SportUnits(metric: .m, imperial: .yd),
                                trim: true))
        #expect(Units.measureOf(F.work(F.them, "run"), field: .column("distance"))
            == Measure(dimension: .distance, ownerDid: F.them, trim: true))
        #expect(Units.measureOf(F.work(F.them, "swim", [:], mode: "generic"), field: .column("distance"))
            == Measure(dimension: .distance, ownerDid: F.them))
        #expect(Units.measureOf(F.work(F.me, "swim", ["unitOverride": "yd"]), field: .column("distance"))
            == Measure(dimension: .distance, override: .yd, ownerDid: F.me, reads: SportUnits(metric: .m, imperial: .yd),
                       trim: true))
        #expect(Units.measureOf(F.work(F.them, "row"), field: .column("distance"))?.reads != nil)
        for sport in ["ride", "kayak"] {
            let m = Units.measureOf(F.work(F.them, sport), field: .column("distance"))
            #expect(m?.trim == true && m?.reads == nil, "\(sport)")
        }
        let elevation = Units.measureOf(F.work(F.them, "kayak"), field: .column("elevation"))
        #expect(elevation == Measure(dimension: .elevation, ownerDid: F.them))
        #expect(Units.measureOf(F.work(F.them, "swim"), field: .column("moving")) == nil)
        // Node: SPORT_DISTANCE_UNITS[value.sport] coerces the key; own keys only (C-179).
        var arraySport = F.work(F.them, "swim")
        arraySport.value["sport"] = ["swim"]
        #expect(Units.measureOf(arraySport, field: .column("distance"))?.reads == SportUnits(metric: .m, imperial: .yd))
        let proto = Units.measureOf(F.work(F.them, "constructor"), field: .column("distance"))
        #expect(proto?.reads == nil && proto?.trim == true)
        // The tracker level of a workout never trims.
        #expect(Units.measureOf(F.work(F.them, "swim")) == nil)
    }

    // MARK: 5.1.5 displayUnit

    @Test func displayUnitTable() {
        let none: MeasureUnit? = nil
        // dimension, pin, (metric owner, metric other, imperial owner, imperial other)
        let rows: [(MeasureDimension, MeasureUnit?, [MeasureUnit])] = [
            (.distance, none, [.km, .km, .mi, .mi]), (.distance, .km, [.km, .km, .km, .mi]),
            (.distance, .mi, [.mi, .km, .mi, .mi]), (.distance, .m, [.m, .m, .m, .yd]),
            (.distance, .yd, [.yd, .m, .yd, .yd]),
            (.elevation, none, [.m, .m, .ft, .ft]), (.elevation, .m, [.m, .m, .m, .ft]),
            (.elevation, .ft, [.ft, .m, .ft, .ft]),
            (.length, none, [.cm, .cm, .inch, .inch]), (.length, .cm, [.cm, .cm, .cm, .inch]),
            (.length, .inch, [.inch, .cm, .inch, .inch]), (.length, .mm, [.mm, .mm, .mm, .inch]),
            (.length, .m, [.m, .m, .m, .ft]), (.length, .ft, [.ft, .m, .ft, .ft]),
            (.mass, none, [.kg, .kg, .lb, .lb]), (.mass, .kg, [.kg, .kg, .kg, .lb]),
            (.mass, .lb, [.lb, .kg, .lb, .lb]), (.mass, .g, [.g, .g, .g, .oz]), (.mass, .oz, [.oz, .g, .oz, .oz]),
            (.volume, none, [.ml, .ml, .flOz, .flOz]), (.volume, .ml, [.ml, .ml, .ml, .flOz]),
            (.volume, .litre, [.litre, .litre, .litre, .flOz]), (.volume, .flOz, [.flOz, .ml, .flOz, .flOz]),
            (.temperature, none, [.celsius, .celsius, .fahrenheit, .fahrenheit]),
            (.temperature, .celsius, [.celsius, .celsius, .celsius, .fahrenheit]),
            (.temperature, .fahrenheit, [.fahrenheit, .celsius, .fahrenheit, .fahrenheit]),
            (.speed, none, [.kmh, .kmh, .mph, .mph]), (.speed, .kmh, [.kmh, .kmh, .kmh, .mph]),
            (.speed, .mph, [.mph, .kmh, .mph, .mph]),
        ]
        // The viewer is never read: explicit system and owner win.
        let v = F.viewer(.imperial, "did:plc:nobody")
        for (d, pin, want) in rows {
            var spec: JSONObject = ["dimension": .string(d.rawValue)]
            if let pin { spec["unitOverride"] = .string(pin.rawValue) }
            let m = Units.measureOfSpec(spec, ownerDid: F.me)
            let got = [(UnitSystem.metric, true), (.metric, false), (.imperial, true), (.imperial, false)].map {
                Units.displayUnit(m, FigureOpts(system: $0.0, owner: $0.1), viewer: v)
            }
            #expect(got == want.map { Optional($0) }, "\(d) \(String(describing: pin))")
        }
        #expect(Units.displayUnit(nil, viewer: v) == nil)
    }

    @Test func displayUnitFromTheViewer() {
        let yd: JSONObject = ["unitOverride": "yd"]
        let me = F.viewer(.metric, F.me)
        #expect(Units.displayUnit(Units.measureOf(F.run(F.me, yd)), viewer: me) == .yd)
        #expect(Units.displayUnit(Units.measureOf(F.run(F.them, yd)), viewer: me) == .m)
        let signedOut = F.viewer(.metric, nil)
        #expect(Units.displayUnit(Units.measureOf(F.run(F.me, yd)), viewer: signedOut) == .m)
        #expect(Units.displayUnit(Units.measureOfSpec(["dimension": "distance", "unitOverride": "yd"]),
                                  viewer: signedOut) == .m)
        #expect(Units.displayUnit(Units.measureOf(F.run(F.me, yd)), FigureOpts(owner: false), viewer: me) == .m)
        #expect(Units.displayUnit(Units.measureOf(F.run(F.me, yd)), FigureOpts(system: .imperial, owner: false),
                                  viewer: me) == .yd)
        #expect(Figures.figureUnit(F.run(), FigureOpts(system: .metric), viewer: F.viewer(.imperial, F.me)) == "km")
        // `UnitsViewer.init` stores "" as nil, as setUnitsViewer does.
        #expect(UnitsViewer(system: .metric, did: "").did == nil)
        #expect(UnitsViewer(system: .metric, did: F.me).did == F.me)
        let emptyViewer = UnitsViewer(system: .imperial, did: "")
        #expect(Units.displayUnit(Units.measureOfSpec(["dimension": "distance", "unitOverride": "yd"], ownerDid: ""),
                                  viewer: emptyViewer) == .yd)
        #expect(Units.displayUnit(Units.measureOfSpec(["dimension": "distance", "unitOverride": "km"], ownerDid: ""),
                                  viewer: emptyViewer) == .mi)
        // Node: a hand-built Measure whose pin is not of its dimension reads the pin
        // on its system, else its own unit (no counterpart).
        let stray = Measure(dimension: .distance, override: .kg, ownerDid: F.them)
        #expect(Units.displayUnit(stray, viewer: me) == .kg)
        #expect(Units.displayUnit(stray, FigureOpts(system: .imperial), viewer: me) == .mi)
    }

    // MARK: 5.1.6 Workouts

    @Test func workoutDistances() {
        let v = F.viewer(.metric, F.me)
        let cols: [(UnitSystem, Bool)] = [(.metric, true), (.metric, false), (.imperial, true), (.imperial, false)]
        for (pin, want) in [("km", [MeasureUnit.km, .km, .km, .mi]), ("m", [.m, .m, .m, .yd])] {
            let m = Units.measureOf(F.work(F.me, "swim", ["unitOverride": .string(pin)]), field: .column("distance"))
            #expect(cols.map { Units.displayUnit(m, FigureOpts(system: $0.0, owner: $0.1), viewer: v) } == want.map { Optional($0) })
        }
        let swim = Units.measureOf(F.work(F.them, "swim"), field: .column("distance"))
        let runw = Units.measureOf(F.work(F.them, "run"), field: .column("distance"))
        let ride = Units.measureOf(F.work(F.them, "ride"), field: .column("distance"))
        let metric = FigureOpts(system: .metric), imperial = FigureOpts(system: .imperial)
        #expect(Units.formatStoredMeasure(1_500_000, swim, metric, viewer: v) == "1,500 m")
        #expect(Units.formatStoredMeasure(1_500_000, swim, imperial, viewer: v) == "1,640 yd")
        #expect(Units.formatStoredMeasure(1_500_500, swim, metric, viewer: v) == "1,501 m")
        #expect(Units.formatStoredMeasure(400_000, swim, imperial, viewer: v) == "437 yd")
        #expect(Units.formatStoredMeasure(10_200_000, runw, metric, viewer: v) == "10.2 km")
        #expect(Units.formatStoredMeasure(10_000_000, runw, metric, viewer: v) == "10 km")
        #expect(Units.formatStoredMeasure(10_250_000, runw, metric, viewer: v) == "10.25 km")
        #expect(Units.formatStoredMeasure(10_200_000, runw, FigureOpts(system: .metric, trim: false), viewer: v)
            == "10.20 km")
        #expect(Units.formatStoredMeasure(10_200_000, runw, imperial, viewer: v) == "6.34 mi")
        #expect(Units.formatStoredMeasure(42_195_000, ride, imperial, viewer: v) == "26.22 mi")
        #expect(Units.displayToStored(1500, swim, metric, viewer: v) == 1_500_000)
        #expect(Units.displayToStored(1640, swim, imperial, viewer: v) == 1_499_616)
    }

    // MARK: 5.1.7 Printing

    @Test func printing() {
        let v = F.viewer(.metric, nil)
        let dist = F.spec(.distance), temp = F.spec(.temperature), mass = F.spec(.mass)
        func f(_ x: JSONValue?, _ m: Measure, _ u: MeasureUnit?, trim: Bool? = nil, bare: Bool = false) -> String {
            Units.formatMeasure(x, m, FigureOpts(unit: u, trim: trim, bare: bare), viewer: v)
        }
        #expect(f(42195, dist, .km) == "42.20 km")
        #expect(f(42195, dist, .mi) == "26.22 mi")
        #expect(f(100_000, dist, .km, trim: true) == "100 km")
        #expect(f(1_000_000, dist, .km, trim: true) == "1,000 km")
        #expect(f(1_000_000, dist, .m, trim: true) == "1,000,000 m")
        #expect(f(1508.76, dist, .yd) == "1,650 yd")
        #expect(f(5000, dist, .km, bare: true) == "5.00")
        #expect(f(.null, dist, nil) == "")
        #expect(f(.double(.nan), dist, nil) == "")
        #expect(f(-0.0001, temp, .celsius) == "0.0 °C")
        #expect(f(-0.04, temp, .celsius) == "0.0 °C")
        #expect(f(-0.06, temp, .celsius) == "-0.1 °C")
        #expect(f(82400, mass, .kg) == "82.4 kg")
        #expect(f(82400, mass, .lb) == "181.7 lb")
        #expect(f(1005, dist, .km) == "1.01 km")
        #expect(f(1450, dist, .km) == "1.45 km")
        #expect(f(37, temp, .fahrenheit) == "98.6 °F")
        #expect(f(1_234_567, F.spec(.volume), .litre) == "1,234.57 L")
        #expect(f(1_234_567, F.spec(.volume), .flOz) == "41,745.7 fl oz")
        #expect(f(2.5, F.spec(.speed), .kmh) == "9.0 km/h")
        #expect(f(0.178, F.spec(.length), .cm) == "17.8 cm")
        #expect(Units.formatStoredMeasure(5_230_000, dist, FigureOpts(unit: .km), viewer: v) == "5.23 km")
        #expect(Units.formatStoredMeasure(5_230_000, dist, FigureOpts(unit: .mi), viewer: v) == "3.25 mi")
        #expect(Units.formatNumberIn(1650.5, "yd", locale: Units.enUS) == "1,651")
        #expect(Units.formatNumberIn(5, "glasses", locale: Units.enUS) == "5")
        #expect(Units.formatNumberIn(5.5, "glasses", locale: Units.enUS) == "6")
        #expect(Units.formatNumberIn(-0.004, "km", locale: Units.enUS) == "0.00")
        #expect(Units.formatNumberIn(-0.004, "km", trim: true, locale: Units.enUS) == "0")
        #expect(Units.formatNumberIn(-1.5, "km", locale: Units.enUS) == "-1.50")
        #expect(Units.formatNumberIn(10.10, "km", trim: true, locale: Units.enUS) == "10.1")
        #expect(Units.formatNumberIn(1e21, "m", locale: Units.enUS) == "1,000,000,000,000,000,000,000")
        #expect(Units.formatNumberIn(.double(.infinity), "m", locale: Units.enUS) == "")
        #expect(Units.formatNumberIn("3.1", "km", locale: Units.enUS) == "3.10")
        #expect(Units.decimalsFor("glasses") == 0)
        #expect(Units.stepFor("glasses") == 1)
        #expect(Units.unitWords("glasses") == "glasses")
        #expect(Units.unitWords("") == "")
        #expect(Units.unitWords(nil) == "")
        // Node
        #expect(Units.formatNumberIn(nil, "km", locale: Units.enUS) == "")
        #expect(Units.formatNumberIn(.null, "km", locale: Units.enUS) == "")
        #expect(Units.formatNumberIn("", "km", locale: Units.enUS) == "0.00")
        #expect(Units.formatNumberIn(-0.0, "m", locale: Units.enUS) == "0")
        #expect(Units.formatNumberIn(-0.0, "km", trim: true, locale: Units.enUS) == "0")
        #expect(Units.formatNumberIn(1000, "m", trim: true, locale: Units.enUS) == "1,000")
        #expect(Units.formatNumberIn(1.005, "km", locale: Units.enUS) == "1.01")
        #expect(Units.formatNumberIn(-1234.5678, "L", locale: Units.enUS) == "-1,234.57")
        #expect(Units.formatNumberIn(0.5, nil, locale: Units.enUS) == "1")
        #expect(Units.formatNumberIn(-0.5, "constructor", locale: Units.enUS) == "-1")
        #expect(Units.formatNumberIn(-0.4, "g", locale: Units.enUS) == "0")
        #expect(Units.formatNumberIn(-0.0001, "fl oz", trim: true, locale: Units.enUS) == "0")
        #expect(Units.formatNumberIn(true, "m", locale: Units.enUS) == "1")
        #expect(f(0, dist, nil) == "0.00 km")
        #expect(f("", dist, nil) == "0.00 km")
        #expect(f(nil, dist, .km) == "")
        #expect(f(5000, dist, nil, bare: true) == "5.00")
        #expect(Units.formatMeasure(5000, nil, viewer: v) == "")
        #expect(Units.formatStoredMeasure(nil, dist, viewer: v) == "")
        #expect(Units.formatStoredMeasure(.null, dist, viewer: v) == "0.00 km")
        #expect(f(1e308, F.spec(.length), .mm) == " mm")
    }

    // MARK: 5.1.8 Pace and speed

    @Test func paceAndSpeed() {
        #expect(Units.paceUnit(.metric) == .km)
        #expect(Units.paceUnit(.imperial) == .mi)
        #expect(Units.formatPace(seconds: 1650, metres: 5000, system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, system: .imperial) == "8:51 /mi")
        #expect(Units.formatPace(seconds: 10830, metres: 42195, bare: true, system: .metric) == "4:17")
        #expect(Units.formatPace(seconds: 7200, metres: 1000, system: .metric) == "2:00:00 /km")
        #expect(Units.formatPace(seconds: 0, metres: 5000, system: .metric) == "")
        #expect(Units.formatPace(seconds: 100, metres: 0, system: .metric) == "")
        #expect(Units.formatPace(seconds: 1, metres: 1e9, system: .metric) == "0:00 /km")
        #expect(Units.formatPace(seconds: 112, metres: 100, per: .m, count: 100, system: .metric) == "1:52 /100 m")
        #expect(Units.formatPace(seconds: 112, metres: 100, per: .yd, count: 100, system: .metric) == "1:42 /100 yd")
        #expect(Units.formatPace(seconds: 125, metres: 500, per: .m, count: 500, system: .metric) == "2:05 /500 m")
        #expect(Units.formatPace(seconds: 29.5, metres: 100, per: .m, count: 100, system: .metric) == "0:30 /100 m")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, per: nil, system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, count: 0, system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, count: 2.5, system: .metric) == "13:45 /2.5 km")
        #expect(Units.formatSpeed(seconds: 3600, metres: 30000, system: .metric) == "30.0 km/h")
        #expect(Units.formatSpeed(seconds: 3600, metres: 30000, system: .imperial) == "18.6 mph")
        #expect(Units.formatSpeed(seconds: 3600, metres: 0, system: .metric) == "0.0 km/h")
        #expect(Units.formatSpeed(seconds: 0, metres: 100, system: .metric) == "")
        #expect(Units.formatSpeed(seconds: 3600, metres: 30000, bare: true, system: .metric) == "30.0")
        #expect(Units.formatSpeed(seconds: 3600, metres: 30000, trim: true, system: .metric) == "30 km/h")
        #expect(Units.formatSpeed(seconds: 5400, metres: 40000, system: .metric) == "26.7 km/h")
        // Node
        #expect(Units.formatPace(seconds: .null, metres: 5000, system: .metric) == "")
        #expect(Units.formatPace(seconds: "1650", metres: "5000", system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, count: -3, system: .imperial) == "8:51 /mi")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, count: .nan, system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, count: .infinity, system: .metric) == "5:30 /km")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, per: .ft, count: 1, system: .metric) == "0:00 /ft")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, per: .kmh, count: 1, system: .metric) == "0:00 /km/h")
        #expect(Units.formatPace(seconds: 1650, metres: 5000, per: .fahrenheit, count: 1, system: .metric) == "0:00 /°F")
        #expect(Units.formatPace(seconds: 1e9, metres: 1, system: .metric) == "277777777:46:40 /km")
        #expect(Units.formatSpeed(seconds: 3600, metres: -0.0, system: .metric) == "0.0 km/h")
        #expect(Units.formatSpeed(seconds: 3600, metres: -1, system: .metric) == "")
        #expect(Units.formatSpeed(seconds: "x", metres: 1, system: .metric) == "")
        #expect(Units.formatSpeed(seconds: 1, metres: 1e308, system: .metric) == " km/h")
    }

    // MARK: 5.1.9 Record fields

    @Test func recordFields() {
        #expect(Units.measureFields("distance", picked: "km", system: .metric)
            == ["dimension": "distance", "unit": "m", "scale": 3])
        #expect(Units.measureFields("distance", picked: "mi", system: .metric)
            == ["dimension": "distance", "unit": "m", "scale": 3, "unitOverride": "mi"])
        #expect(Units.measureFields("distance", picked: "mi", system: .imperial)?["unitOverride"] == nil)
        #expect(Units.measureFields("distance", picked: "kg", system: .metric)?["unitOverride"] == nil)
        #expect(Units.measureFields("distance", picked: "yd", system: .imperial)?["unitOverride"] == "yd")
        #expect(Units.measureFields("nope", picked: nil, system: .metric) == nil)
        #expect(Units.measureFields("mass", picked: nil, system: .imperial) == ["dimension": "mass", "unit": "g", "scale": 1])
        #expect(Units.measureFields("mass", picked: "lb", system: .metric)?["unitOverride"] == "lb")
        #expect(Units.measureFields("temperature", picked: "°F", system: .imperial)
            == ["dimension": "temperature", "unit": "°C", "scale": 2])
        #expect(Units.measureFields("temperature", picked: "°F", system: .metric)
            == ["dimension": "temperature", "unit": "°C", "scale": 2, "unitOverride": "°F"])
        #expect(Units.measureFields("volume", picked: "L", system: .metric)
            == ["dimension": "volume", "unit": "ml", "scale": 1, "unitOverride": "L"])
        #expect(Units.measureFields("speed", picked: "mph", system: .metric)
            == ["dimension": "speed", "unit": "m/s", "scale": 3, "unitOverride": "mph"])
        // Node
        #expect(Units.measureFields("distance", picked: "", system: .metric) == ["dimension": "distance", "unit": "m", "scale": 3])
        #expect(Units.measureFields("constructor", picked: nil, system: .metric) == nil)
        #expect(Units.measureFields(nil, picked: "km", system: .metric) == nil)
        #expect(Units.pickedUnit(["dimension": "distance"], system: .imperial) == .mi)
        #expect(Units.pickedUnit(["dimension": "distance", "unitOverride": "yd"], system: .metric) == .yd)
        #expect(Units.pickedUnit(["dimension": "distance", "unitOverride": "kg"], system: .imperial) == .mi)
        #expect(Units.pickedUnit(["dimension": "nope"], system: .metric) == nil)
        #expect(Units.pickedUnit(nil, system: .metric) == nil)
        #expect(Units.pickedUnit(["dimension": "mass"], system: .metric) == .kg)
        #expect(Units.pickedUnit(["dimension": "distance", "unitOverride": 5], system: .metric) == .km)
    }

    // MARK: 5.1.10 recogniseUnit

    @Test func recognisingUnits() {
        func r(_ d: MeasureDimension, _ u: MeasureUnit) -> RecognisedUnit { RecognisedUnit(dimension: d, unit: u) }
        let rows: [(String?, String?, RecognisedUnit?)] = [
            ("km", nil, r(.distance, .km)), ("Kilometres", nil, r(.distance, .km)), ("Kms", nil, r(.distance, .km)),
            ("  KM  ", nil, r(.distance, .km)), ("km", "mass", r(.distance, .km)), ("\u{FEFF}km", nil, r(.distance, .km)),
            ("miles", nil, r(.distance, .mi)),
            ("m", nil, r(.distance, .m)), ("metre", nil, r(.distance, .m)), ("m\u{00A0}", nil, r(.distance, .m)),
            ("m", "elevation", r(.elevation, .m)), ("m", "length", r(.length, .m)), ("m", "mass", r(.distance, .m)),
            ("ft", nil, r(.elevation, .ft)), ("feet", nil, r(.elevation, .ft)), ("ft", "distance", r(.elevation, .ft)),
            ("ft", "length", r(.length, .ft)),
            ("in", nil, r(.length, .inch)), ("inch", nil, r(.length, .inch)), ("mm", nil, r(.length, .mm)),
            ("cm", "distance", r(.length, .cm)),
            ("yard", nil, r(.distance, .yd)), ("yd", "elevation", r(.distance, .yd)),
            ("lbs", nil, r(.mass, .lb)), ("kg", nil, r(.mass, .kg)), ("kilo", nil, r(.mass, .kg)), ("g", nil, r(.mass, .g)),
            ("grammes", nil, r(.mass, .g)), ("oz", nil, r(.mass, .oz)), ("ounce", nil, r(.mass, .oz)),
            ("L", nil, r(.volume, .litre)), ("l", nil, r(.volume, .litre)), ("ml", nil, r(.volume, .ml)),
            ("fl oz", nil, r(.volume, .flOz)), ("fl  oz", nil, r(.volume, .flOz)), ("fl\u{00A0}oz", nil, r(.volume, .flOz)),
            ("fl\toz", nil, r(.volume, .flOz)), ("FL. OZ", nil, r(.volume, .flOz)), ("floz", nil, r(.volume, .flOz)),
            ("fluid ounces", nil, r(.volume, .flOz)),
            ("°C", nil, r(.temperature, .celsius)), ("°c", nil, r(.temperature, .celsius)),
            ("°c ", nil, r(.temperature, .celsius)), ("celsius", nil, r(.temperature, .celsius)),
            ("deg c", nil, r(.temperature, .celsius)),
            ("degF", nil, r(.temperature, .fahrenheit)), ("Fahrenheit", nil, r(.temperature, .fahrenheit)),
            ("°F", "temperature", r(.temperature, .fahrenheit)),
            ("km/h", nil, r(.speed, .kmh)), ("KM/H", nil, r(.speed, .kmh)), ("KPH", nil, r(.speed, .kmh)),
            ("kmph", nil, r(.speed, .kmh)),
            ("mph", nil, r(.speed, .mph)), ("mi/h", nil, r(.speed, .mph)), ("Mi/H", nil, r(.speed, .mph)),
            ("\u{0085}km", nil, nil), ("km\u{200B}", nil, nil),
            // Node: the Kelvin sign lowercases to "k"; NFD "°C" is no word; a hint that is no dimension is ignored.
            ("\u{212A}m", nil, r(.distance, .km)), ("\u{3000}fl\u{2003}oz\u{3000}", nil, r(.volume, .flOz)),
            ("m", "constructor", r(.distance, .m)), ("m", "", r(.distance, .m)), ("deg  f", nil, r(.temperature, .fahrenheit)),
            ("fl.oz", nil, nil), ("km ", "speed", r(.distance, .km)),
        ]
        for (text, hint, want) in rows {
            #expect(Units.recogniseUnit(text, hint: hint) == want, "\(String(describing: text)) \(String(describing: hint))")
        }
        for text in ["glasses", "$", "pages", "min", "hrs", "steps", "bpm", "k", "c", "f", "m/s", "", "constructor",
                     "toString", "__proto__", "kilometre s"] {
            #expect(Units.recogniseUnit(text) == nil, "\(text)")
        }
        #expect(Units.recogniseUnit(nil) == nil)
        // UNIT_WORDS' key order, and every word one unit's.
        #expect(Units.unitWordTable.map(\.0) == [.km, .mi, .m, .yd, .ft, .cm, .mm, .inch, .kg, .g, .lb, .oz, .ml, .litre,
                                                   .flOz, .celsius, .fahrenheit, .kmh, .mph])
        #expect(Units.wordToUnit.count == Units.unitWordTable.reduce(0) { $0 + $1.1.count })
    }

    // MARK: 5.1.11 Systems

    @Test func defaultSystems() {
        let imperial = ["en-US", "en_US", "es-US", "EN-us", "my-MM", "my", "en-LR", "es-PR", "en-GU", "en-VI", "en-AS",
                        "en-MP", "en-UM", "en", "und", "en-US-u-ms-metric"]
        let metric = ["en-GB", "fr-FR", "fr", "es", "zh-Hant", "pt-BR", "en-CA", "en-AU", "", "  ", "nonsense!!", "x",
                      "en-150", "es-419", "en-GB-u-rg-uszzzz", "en_GB@rg=uszzzz"]
        for tag in imperial { #expect(Units.defaultSystem(identifier: tag) == .imperial, "\(tag)") }
        for tag in metric { #expect(Units.defaultSystem(identifier: tag) == .metric, "\(tag)") }
        #expect(Units.defaultSystem(identifier: nil) == .metric)
        // Node: what `new Intl.Locale` accepts, canonicalizes and maximizes.
        let node: [(String, UnitSystem)] = [
            ("en-USA", .metric), ("en_US_POSIX", .metric), ("en-840", .imperial), ("en-430", .imperial),
            ("en-104", .imperial), ("en-630", .imperial), ("en-316", .imperial), ("en-850", .imperial),
            ("en-016", .imperial), ("en-580", .imperial), ("en-581", .imperial), ("en-826", .metric),
            ("en-JT", .imperial), ("en-MI", .imperial), ("en-PU", .imperial), ("en-WK", .imperial),
            ("en-BU", .imperial), ("en-UK", .metric), ("zz-x-us", .metric), ("en-a-bc-a-de", .metric),
            ("en-GB-1901-1901", .metric), ("de-US-1901-1901", .imperial), ("en-US-u", .imperial),
            ("fr-t-en-us-t-xx", .metric), ("de-GB-x", .metric), ("de-x-abcdefghi", .metric), ("en-a-b", .metric),
            ("abcdefghi-US", .imperial), ("de-t-m0", .metric), ("zz-u-ca-x", .metric), ("eeee", .metric),
            ("root", .metric), ("i-klingon", .metric), ("zh-min-nan", .metric), ("en-GB-oed", .metric),
            ("en-u-ca-ca", .imperial), ("de-u-ab-cdefghij", .metric), ("en-u-abc", .imperial), ("de-x-a", .metric),
            ("de-x-us-x-gb", .metric), ("en-u-ca-x-u", .imperial), ("POSIX", .metric), ("eeeee", .metric),
            ("art-lojban", .metric), ("en-Latn", .imperial), ("en-Latn-GB", .metric), ("sr-Latn", .metric),
            ("es-MX", .metric), ("en-001", .metric), ("haw", .imperial), ("chr", .imperial), ("en-us", .imperial),
            (" en-US ", .imperial), ("\u{3000}en-US", .imperial), ("en-US-", .imperial), ("-US", .imperial),
            ("en--US", .imperial), ("e-US", .imperial), ("en_us_x", .metric), ("en-USB", .metric),
            ("en-US1", .metric), ("de-gb", .metric), ("de-LR", .imperial), ("de-mm", .imperial),
            // A deprecated language code reads as its replacement (`bur` is `my`).
            ("bur", .imperial), ("BUR", .imperial), ("bur-Latn", .imperial), ("bur-GB", .metric), ("kdv", .imperial),
            ("ayx", .imperial), ("xpe", .imperial), ("umu", .imperial), ("ybd", .imperial), ("gbo", .imperial),
            ("esk", .imperial), ("mof", .imperial), ("cmk", .imperial), ("kpp", .imperial), ("cka", .imperial),
            ("ccq", .imperial),
            // 582 and PC: the language's likely region when it is FM, MH, MP or PW, else FM.
            ("cal", .imperial), ("cal-582", .imperial), ("cal-PC", .imperial), ("cal-pc", .imperial),
            ("cal-Latn-582", .imperial), ("cal-582-x-us", .imperial), ("en-582", .metric), ("en-PC", .metric),
            ("ch-582", .metric), ("mh-582", .metric), ("pau-582", .metric), ("bur-582", .metric), ("und-582", .metric),
            ("my-582", .metric), ("en-US-582", .imperial),
        ]
        for (tag, want) in node { #expect(Units.defaultSystem(identifier: tag) == want, "\(tag)") }
        #expect(Units.resolveSystem("metric", identifier: "en-US") == .metric)
        #expect(Units.resolveSystem(nil, identifier: "en-US") == .imperial)
        #expect(Units.resolveSystem("furlongs", identifier: "en-GB") == .metric)
        #expect(Units.resolveSystem("imperial", identifier: "en-GB") == .imperial)
        #expect(Units.resolveSystem(nil, identifier: "en-GB") == .metric)
        #expect(Units.resolveSystem("Imperial", identifier: "en-GB") == .metric)
        #expect(Units.resolveSystem("", identifier: "en-US") == .imperial)
    }

    @Test func deviceSystems() {
        let rows: [(String, UnitSystem)] = [
            ("en_US", .imperial), ("en_GB", .metric), ("en_GB@rg=uszzzz", .imperial), ("en_US@rg=gbzzzz", .metric),
            ("my_MM", .imperial), ("es_PR", .imperial), ("en", .imperial), ("fr_FR", .metric), ("en_001", .metric),
            // Swift only: the region Foundation reports, against the table.
            ("en_GU", .imperial), ("en_VI", .imperial), ("en_AS", .imperial), ("en_MP", .imperial),
            ("en_UM", .imperial), ("en_LR", .imperial), ("fr", .metric), ("es_US", .imperial),
        ]
        for (id, want) in rows {
            #expect(Units.deviceSystem(locale: Locale(identifier: id)) == want, "\(id)")
        }
        #expect(Units.systemFromPreference("metric", locale: Locale(identifier: "en_US")) == .metric)
        #expect(Units.systemFromPreference(nil, locale: Locale(identifier: "en_US")) == .imperial)
        #expect(Units.systemFromPreference("bogus", locale: Locale(identifier: "en_GB")) == .metric)
        #expect(Units.systemFromPreference("imperial", locale: Locale(identifier: "en_GB")) == .imperial)
    }

    // MARK: 5.1.13 baseToStored

    @Test func baseToStoredRows() {
        let rows: [(Double, MeasureDimension, Int?)] = [
            (42195, .distance, 42_195_000), (82.35, .mass, 824), (823.45, .mass, 8235), (250, .volume, 2500),
            (36.65, .temperature, 3665), (0.1755, .length, 1755), (1.005, .elevation, 1005), (2.5, .speed, 2500),
            (3.3335, .speed, 3334), (2.7777777777777777, .speed, 2778), (-0.0005, .speed, 0),
            (.nan, .distance, nil), (.infinity, .mass, nil), (1e300, .distance, nil),
        ]
        let v = F.viewer(.imperial, F.me)
        for (x, d, want) in rows {
            #expect(Units.baseToStored(x, F.spec(d)) == want, "\(x) \(d)")
            if let base = MeasureUnit(rawValue: d.base) {
                #expect(Units.displayToStored(x, F.spec(d), FigureOpts(unit: base), viewer: v) == want, "\(x) \(d) twin")
            }
        }
    }
}
