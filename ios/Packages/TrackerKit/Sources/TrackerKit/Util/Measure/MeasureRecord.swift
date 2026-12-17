// Measured records (docs/ios/port/07-utils-units-metrics.md §2.4, §3.5;
// `src/utils/measureRecord.js`, D-24, P8.1 rule 3): the measured keys a
// tracker record may carry, kept only where they mean something.
//
// Only an amount (a number tracker whose input is `value`, with no
// connection) or a form's number column measures. Where a measure survives,
// the record's `unit` and `scale` are forced to the dimension's base unit and
// scale, and a pin survives only when it is a unit of that dimension. A
// rollup keeps a known dimension, never a pin. `unit` and `scale` are never
// removed: a dropped measure leaves the base unit as a free-text unit.
//
// The store's backstop on every create and update (02, fact 11). The JS
// returns the SAME object when nothing changes; Swift's values compare equal.
//
// Presence, not truthiness (§2.4): `dimension: null` and `unitOverride: null`
// count as present and are removed. The two column gates differ on purpose
// (fact 6): `measureOf` measures a column whose `type` is falsy, while this
// keeps a measure only where `type` is null, absent or `number`.

import Foundation

public enum MeasureRecord {
    /// `cleanMeasure(substrate, value)`: a non-object value, or a nil or `""`
    /// substrate, comes back as it is.
    public static func cleanMeasure(_ substrate: String?, _ value: JSONValue?) -> JSONValue? {
        guard case .object(let object)? = value, let substrate, !substrate.isEmpty else { return value }
        return .object(clean(substrate, object))
    }

    /// The store's call (02): the substrate's raw value, the record's value object.
    public static func cleanMeasure(_ substrate: Substrate, _ value: JSONObject) -> JSONObject {
        clean(substrate.rawValue, value)
    }

    // MARK: The rules

    static func clean(_ substrate: String, _ value: JSONObject) -> JSONObject {
        if JSText.utf8Equal(substrate, "number") { return cleanSpec(value, allowed: amount(value)) }

        // Nothing but a number tracker measures at the top level.
        var out = withoutMeasure(value)
        if JSText.utf8Equal(substrate, "dataset") {
            put(&out, "fields") { f in
                guard case .object(let spec) = f else { return f }
                return .object(cleanSpec(spec, allowed: numberColumn(spec)))
            }
            put(&out, "rollups", cleanRollup)
        } else if JSText.utf8Equal(substrate, "game") {
            put(&out, "roundFields") { f in
                guard case .object(let spec) = f else { return f }
                return .object(withoutMeasure(spec))
            }
        }
        return out
    }

    /// `put(key, mapSame(out[key], fn))`: an array mapped element by element,
    /// written back only when an element changed; anything else untouched.
    static func put(_ out: inout JSONObject, _ key: String, _ fn: (JSONValue) -> JSONValue) {
        guard case .array(let list)? = out[key] else { return }
        let mapped = list.map(fn)
        if mapped != list { out[key] = .array(mapped) }
    }

    /// Both measured keys off a spec, or the spec itself when it has neither.
    static func withoutMeasure(_ spec: JSONObject) -> JSONObject {
        if spec["dimension"] == nil, spec["unitOverride"] == nil { return spec }
        var out = spec
        out["dimension"] = nil
        out["unitOverride"] = nil
        return out
    }

    /// A spec that may measure (a number tracker's value, a form column): with
    /// a known dimension and `allowed`, its base unit and scale forced and a
    /// pin from another dimension dropped; otherwise both measured keys dropped.
    static func cleanSpec(_ spec: JSONObject, allowed: Bool) -> JSONObject {
        guard allowed, let dim = MeasureDimension.named(spec["dimension"]?.stringValue) else {
            return withoutMeasure(spec)
        }
        let badPin = spec["unitOverride"] != nil
            && !Units.isUnitOf(spec["unitOverride"]?.stringValue, dim.rawValue)
        if Units.jsSame(spec["unit"], .string(dim.base)), Units.jsSame(spec["scale"], .int(dim.scale)), !badPin {
            return spec
        }
        var out = spec
        out["unit"] = .string(dim.base)
        out["scale"] = .int(dim.scale)
        if badPin { out["unitOverride"] = nil }
        return out
    }

    /// A rollup never carries a pin, and only a dimension the app knows.
    static func cleanRollup(_ r: JSONValue) -> JSONValue {
        guard case .object(var rollup) = r else { return r }
        let dropPin = rollup["unitOverride"] != nil
        let dropDim = rollup["dimension"] != nil && !Units.isDimension(rollup["dimension"]?.stringValue)
        if !dropPin, !dropDim { return r }
        if dropPin { rollup["unitOverride"] = nil }
        if dropDim { rollup["dimension"] = nil }
        return .object(rollup)
    }

    /// A form column measures only as a number (a column with no type is one).
    static func numberColumn(_ f: JSONObject) -> Bool {
        Units.isNullish(f["type"]) || Units.isString(f["type"], "number")
    }

    /// A number tracker measures only as an amount, never while connected.
    static func amount(_ v: JSONObject) -> Bool {
        (Units.isNullish(v["inputMethod"]) || Units.isString(v["inputMethod"], "value")) && !jsTruthy(v["connection"])
    }
}
