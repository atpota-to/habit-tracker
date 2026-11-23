// A JS `Map` keyed by strings (00 A6). Unit 2b wrote it for the ports of
// `analytics.js`, which group entries by a string in the order they come.

/// A JS `Map` keyed by strings: the keys are told apart by code unit and
/// kept in the order they were first set. (A Swift dictionary has no order,
/// and its `String` keys join canonically equivalent spellings: "é" and
/// "e" followed by U+0301 would be one key.)
struct JSStringMap<Value> {
    /// A string as a JS `Map` key: two are the same key when their code
    /// units are.
    private struct Key: Hashable {
        let text: String

        static func == (a: Key, b: Key) -> Bool {
            a.text.utf8.elementsEqual(b.text.utf8)
        }

        func hash(into hasher: inout Hasher) {
            for byte in text.utf8 { hasher.combine(byte) }
        }
    }

    private var index: [Key: Int] = [:]
    private(set) var keys: [String] = []
    private(set) var values: [Value] = []

    var count: Int { keys.count }

    subscript(key: String) -> Value? {
        index[Key(text: key)].map { values[$0] }
    }

    /// `map.set(key, value)`.
    mutating func set(_ key: String, _ value: Value) {
        if let at = index[Key(text: key)] {
            values[at] = value
        } else {
            index[Key(text: key)] = values.count
            keys.append(key)
            values.append(value)
        }
    }

    /// Changes the value of `key` in place, starting from `initial` when
    /// the key is new.
    mutating func update(_ key: String, default initial: @autoclosure () -> Value, _ change: (inout Value) -> Void) {
        if let at = index[Key(text: key)] {
            change(&values[at])
        } else {
            var value = initial()
            change(&value)
            index[Key(text: key)] = values.count
            keys.append(key)
            values.append(value)
        }
    }
}
