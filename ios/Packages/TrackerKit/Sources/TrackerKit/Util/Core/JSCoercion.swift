// What JS makes of a record's value where the web's code writes `!!x`,
// `Number(x)` and `String(x)` (00 §3.10, 01 §4.2): the three coercions over
// `JSONValue`, with nil standing for `undefined` (a key the record does not
// have).
//
// K1.3's fix round wrote this file, because 01 §6.4's Scale vectors are
// written through `jsNumber`. It is the whole of the file as 00 §3.10
// declares it.
//
// One thing JS does that these do not: an object holding its own `toString`
// or `valueOf` key can make `Number(x)` and `String(x)` throw a TypeError.
// Here every object is NaN and `[object Object]`.

/// JS truthiness, `!!x`: false for a missing key, `null`, `false`, `0`, NaN
/// and `""`; true for everything else, an empty list and an empty object
/// included.
public func jsTruthy(_ value: JSONValue?) -> Bool {
    switch value {
    case nil, .null?: false
    case .bool(let flag)?: flag
    case .int(let number)?: number != 0
    case .double(let number)?: number != 0 && !number.isNaN
    case .string(let text)?: !text.isEmpty
    case .array?, .object?: true
    }
}

/// JS `Number(x)`.
///
/// A missing key is NaN and `null` is 0. `true` is 1 and `false` 0. A number
/// is itself. A string is read as `Number` reads one: `""` and a string of
/// whitespace are 0, whitespace at either end is dropped, `"0x1A"` is 26,
/// `"Infinity"` is infinity, and anything that is not wholly a number is NaN
/// (`"12px"`, `"1,5"`, `"inf"`). A list is the number its `String` spells, so
/// `[]` is 0, `[5]` and `["5"]` are 5 and `[1, 2]` is NaN. An object is NaN.
public func jsNumber(_ value: JSONValue?) -> Double {
    switch value {
    case nil: .nan
    case .null?: 0
    case .bool(let flag)?: flag ? 1 : 0
    // Past 2^53 this is the nearest double, which is the number JS holds.
    case .int(let number)?: Double(number)
    case .double(let number)?: number
    case .string(let text)?: jsStringToNumber(text)
    case .array?: jsStringToNumber(jsString(value))
    case .object?: .nan
    }
}

/// JS `String(x)`.
///
/// `undefined` for a missing key, `null`, `true` or `false`, a number as
/// `jsNumberString` writes it (`5`, not `5.0`), a string as it is. A list is
/// its items joined by commas with nothing for a `null`, lists inside it
/// included (`[1, null, [2, 3]]` is `1,,2,3`). An object is
/// `[object Object]`.
public func jsString(_ value: JSONValue?) -> String {
    switch value {
    case nil: "undefined"
    case .null?: "null"
    case .bool(let flag)?: flag ? "true" : "false"
    case .int(let number)?: jsNumberString(Double(number))
    case .double(let number)?: jsNumberString(number)
    case .string(let text)?: text
    case .array(let items)?: items.map { $0.isNull ? "" : jsString($0) }.joined(separator: ",")
    case .object?: "[object Object]"
    }
}
