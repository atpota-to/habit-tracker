// MeasureRecord: `src/utils/measureRecord.js` (docs/ios/port/07-utils-units-metrics.md
// §2.4, §3.5, vectors §5.4; check-you "cleanMeasure"). "Same" is value
// equality where the bench asserts `===`. The rows marked Node were computed
// by Node 22 from the web module as it is (K2.1a's differential run).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct MeasureRecordTests {
    static let runv: JSONObject = ["name": "Run", "inputMethod": "value", "dimension": "distance", "unit": "m", "scale": 3]

    func clean(_ substrate: String?, _ value: JSONValue?) -> JSONValue? {
        MeasureRecord.cleanMeasure(substrate, value)
    }

    func plus(_ extra: JSONObject) -> JSONValue { .object(Self.runv.merging(extra) { $1 }) }

    @Test func numberTrackers() {
        let water: JSONValue = ["name": "Water", "inputMethod": "counter", "unit": "glasses", "scale": 0]
        #expect(clean("number", water) == water)
        #expect(clean("number", .object(Self.runv)) == .object(Self.runv))
        #expect(clean("number", plus(["unitOverride": "yd"])) == plus(["unitOverride": "yd"]))
        #expect(clean("number", plus(["unit": "km", "scale": 2])) == .object(Self.runv))
        #expect(clean("number", plus(["unitOverride": "kg"])) == .object(Self.runv))
        #expect(clean("number", plus(["inputMethod": "counter", "unitOverride": "mi"]))
            == ["name": "Run", "inputMethod": "counter", "unit": "m", "scale": 3])
        let connection: JSONValue = ["collection": "app.bsky.feed.post", "metric": "count"]
        #expect(clean("number", plus(["unitOverride": "mi", "connection": connection]))
            == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3, "connection": connection])
        #expect(clean("number", ["inputMethod": "value", "dimension": "parsecs", "unitOverride": "pc", "unit": "pc",
                                 "scale": 0]) == ["inputMethod": "value", "unit": "pc", "scale": 0])
        let bare: JSONValue = ["dimension": "distance", "unit": "m", "scale": 3]
        #expect(clean("number", bare) == bare)
        #expect(clean("number", plus(["scale": "3"])) == .object(Self.runv))
        #expect(clean("number", plus(["scale": "3"]))?.objectValue?["scale"] == .int(3))
        #expect(clean("number", plus(["unitOverride": .null])) == .object(Self.runv))
        #expect(clean("number", ["name": "x", "inputMethod": "value", "dimension": .null, "unit": "x", "scale": 0])
            == ["name": "x", "inputMethod": "value", "unit": "x", "scale": 0])
        #expect(clean("number", ["name": "x", "inputMethod": "value", "unitOverride": "km", "unit": "x", "scale": 0])
            == ["name": "x", "inputMethod": "value", "unit": "x", "scale": 0])
        #expect(clean("number", plus(["inputMethod": "", "connection": ""]))
            == ["name": "Run", "inputMethod": "", "unit": "m", "scale": 3, "connection": ""])
        #expect(clean("number", plus(["connection": [:]]))
            == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3, "connection": [:]])
        #expect(clean("number", plus(["connection": .null])) == plus(["connection": .null]))
        #expect(clean("number", .null) == .null)
        #expect(clean("number", [1]) == [1])
        #expect(clean("", .object(Self.runv)) == .object(Self.runv))
        #expect(clean(nil, .object(Self.runv)) == .object(Self.runv))
        #expect(clean("weird", .object(Self.runv)) == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3])
        // Node
        #expect(clean("number", nil) == nil)
        #expect(clean("number", "x") == "x")
        #expect(clean("number", plus(["inputMethod": .null])) == plus(["inputMethod": .null]))
        #expect(clean("number", plus(["scale": 3.0])) == plus(["scale": 3.0]))
        #expect(clean("number", plus(["unitOverride": 5])) == .object(Self.runv))
        #expect(clean("number", plus(["unitOverride": "constructor"])) == .object(Self.runv))
        #expect(clean("number", plus(["dimension": "constructor"]))
            == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3])
        #expect(clean("number", plus(["connection": 0])) == plus(["connection": 0]))
        #expect(clean("number", plus(["inputMethod": "Value"]))
            == ["name": "Run", "inputMethod": "Value", "unit": "m", "scale": 3])
        #expect(clean("number", ["dimension": "temperature"]) == ["dimension": "temperature", "unit": "°C", "scale": 2])
        #expect(clean("number", plus(["dimension": "speed", "unitOverride": "km"]))
            == ["name": "Run", "inputMethod": "value", "dimension": "speed", "unit": "m/s", "scale": 3])
        #expect(clean("Number", .object(Self.runv)) == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3])
        #expect(MeasureRecord.cleanMeasure(.number, Self.runv) == Self.runv)
        #expect(MeasureRecord.cleanMeasure(.time, Self.runv) == ["name": "Run", "inputMethod": "value", "unit": "m", "scale": 3])
    }

    static let liftIn: JSONValue = [
        "name": "Lift", "inputMethod": "form",
        "fields": [
            ["key": "exercise", "type": "text"],
            ["key": "weight", "type": "number", "dimension": "mass", "unit": "kg", "scale": 2, "unitOverride": "lb"],
            ["key": "reps", "type": "number", "unit": "reps", "scale": 0],
            ["key": "time", "type": "duration", "dimension": "distance", "unitOverride": "km"],
            ["key": "load", "dimension": "mass", "unit": "g", "scale": 1],
        ],
        "rollups": [
            ["key": "volume", "expr": "reps * weight", "dimension": "mass", "unitOverride": "lb"],
            ["key": "odd", "expr": "reps", "dimension": "parsecs"],
            ["key": "sets", "expr": "reps"],
        ],
    ]

    static let liftOut: JSONValue = [
        "name": "Lift", "inputMethod": "form",
        "fields": [
            ["key": "exercise", "type": "text"],
            ["key": "weight", "type": "number", "dimension": "mass", "unit": "g", "scale": 1, "unitOverride": "lb"],
            ["key": "reps", "type": "number", "unit": "reps", "scale": 0],
            ["key": "time", "type": "duration"],
            ["key": "load", "dimension": "mass", "unit": "g", "scale": 1],
        ],
        "rollups": [
            ["key": "volume", "expr": "reps * weight", "dimension": "mass"],
            ["key": "odd", "expr": "reps"],
            ["key": "sets", "expr": "reps"],
        ],
    ]

    @Test func datasetsAndGames() {
        #expect(clean("dataset", Self.liftIn) == Self.liftOut)
        #expect(clean("dataset", ["name": "L", "inputMethod": "form", "dimension": "mass", "unitOverride": "lb",
                                  "fields": [["key": "reps", "type": "number", "unit": "reps", "scale": 0]]])
            == ["name": "L", "inputMethod": "form", "fields": [["key": "reps", "type": "number", "unit": "reps", "scale": 0]]])
        #expect(clean("dataset", ["name": "L", "fields": "x"]) == ["name": "L", "fields": "x"])
        #expect(clean("dataset", ["name": "L", "fields": [.null, ["key": "w", "type": "number", "dimension": "mass",
                                                                   "unit": "kg", "scale": 1]]])
            == ["name": "L", "fields": [.null, ["key": "w", "type": "number", "dimension": "mass", "unit": "g", "scale": 1]]])
        let rollups: JSONValue = ["rollups": [["key": "v", "expr": "a", "dimension": "mass", "unit": "g", "scale": 0]]]
        #expect(clean("dataset", rollups) == rollups)
        #expect(clean("dataset", ["fields": [["key": "e", "type": "", "dimension": "mass", "unit": "g", "scale": 1]]])
            == ["fields": [["key": "e", "type": "", "unit": "g", "scale": 1]]])
        #expect(clean("game", ["name": "Darts", "roundFields": [
            ["key": "points", "type": "number", "dimension": "mass", "unitOverride": "lb"], ["key": "darts", "type": "number"],
        ]]) == ["name": "Darts", "roundFields": [["key": "points", "type": "number"], ["key": "darts", "type": "number"]]])
        #expect(clean("game", ["name": "Darts", "dimension": "mass"]) == ["name": "Darts"])
        for substrate in ["time", "list", "project"] {
            #expect(clean(substrate, ["name": "X", "unit": "min", "dimension": "distance", "unitOverride": "mi"])
                == ["name": "X", "unit": "min"], "\(substrate)")
        }
        let timeFields: JSONValue = ["name": "X", "fields": [["key": "w", "dimension": "mass"]]]
        #expect(clean("time", timeFields) == timeFields)
        // Node
        #expect(clean("dataset", ["fields": [["key": "n", "type": .null, "dimension": "mass"]]])
            == ["fields": [["key": "n", "type": .null, "dimension": "mass", "unit": "g", "scale": 1]]])
        #expect(clean("dataset", ["fields": [["key": "n", "type": "number", "dimension": .null, "unitOverride": .null]]])
            == ["fields": [["key": "n", "type": "number"]]])
        #expect(clean("dataset", ["fields": [[1, 2], "x", 5]]) == ["fields": [[1, 2], "x", 5]])
        #expect(clean("dataset", ["rollups": [["key": "r", "dimension": .null], ["key": "s", "unitOverride": .null]]])
            == ["rollups": [["key": "r"], ["key": "s"]]])
        #expect(clean("dataset", ["rollups": "x", "fields": .null]) == ["rollups": "x", "fields": .null])
        #expect(clean("dataset", ["fields": []]) == ["fields": []])
        #expect(clean("game", ["roundFields": [.null, ["key": "p", "dimension": .null]]])
            == ["roundFields": [.null, ["key": "p"]]])
        #expect(clean("game", ["fields": [["key": "w", "dimension": "mass", "unit": "kg"]]])
            == ["fields": [["key": "w", "dimension": "mass", "unit": "kg"]]])
        #expect(clean("dataset", ["roundFields": [["key": "p", "dimension": "mass"]]])
            == ["roundFields": [["key": "p", "dimension": "mass"]]])
        #expect(MeasureRecord.cleanMeasure(.dataset, Self.liftIn.objectValue ?? [:]) == Self.liftOut.objectValue)
        #expect(MeasureRecord.cleanMeasure(.game, ["dimension": "mass"]) == [:])
    }
}
