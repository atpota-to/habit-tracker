// What writes `TrackerJSON.encode`'s bytes (docs/ios/port/01-model.md §4.2):
// the text `OrderedJSON(value).stringify()` gives, byte for byte
// (`OrderedJSONTests`), made without that value's ordered copy and without a
// string. A snapshot of a few years is tens of thousands of small objects,
// written again after every change, so what each one costs is what it costs to
// keep the app's file up to date.
//
// Almost every string has nothing to escape and goes out as the bytes it is
// held in, and objects beside each other mostly have the same keys, so the
// order worked out for one is tried on the next.

struct JSONByteWriter {
    private var bytes: [UInt8] = []
    /// By depth, the keys of the last object written there, in their order.
    private var orders: [[String]] = []

    /// A container still open, whose first `next` values are written.
    private struct Open {
        /// nil: an array.
        var keys: [String]?
        var values: [JSONValue]
        var next = 0
    }

    static func write(_ value: JSONValue) -> [UInt8] {
        var writer = JSONByteWriter()
        writer.whole(value)
        return writer.bytes
    }

    /// The containers still open are kept here, not on the call stack: a
    /// Darwin secondary thread has 512 KB, too little for a deep value.
    private mutating func whole(_ value: JSONValue) {
        var open: [Open] = []
        if let first = begin(value, at: 0) { open.append(first) }
        rows: while var container = open.popLast() {
            while container.next < container.values.count {
                let i = container.next
                container.next += 1
                if i > 0 { bytes.append(UInt8(ascii: ",")) }
                if let key = container.keys?[i] {
                    quote(key)
                    bytes.append(UInt8(ascii: ":"))
                }
                if let inner = begin(container.values[i], at: open.count + 1) {
                    open.append(container)
                    open.append(inner)
                    continue rows
                }
            }
            bytes.append(container.keys == nil ? UInt8(ascii: "]") : UInt8(ascii: "}"))
        }
    }

    /// Writes a value that holds no other, or the start of one that does.
    private mutating func begin(_ value: JSONValue, at depth: Int) -> Open? {
        switch value {
        case .null: text("null")
        case .bool(let b): text(b ? "true" : "false")
        case .int(let i): text(String(i))
        case .double(let d): text(d.isFinite ? jsNumberString(d) : "null")
        case .string(let s): quote(s)
        case .array(let elements):
            guard !elements.isEmpty else { text("[]"); break }
            bytes.append(UInt8(ascii: "["))
            return Open(values: elements)
        case .object(let members):
            guard !members.isEmpty else { text("{}"); break }
            bytes.append(UInt8(ascii: "{"))
            return inOrder(members, at: depth)
        }
        return nil
    }

    // MARK: Key order

    private mutating func inOrder(_ members: JSONObject, at depth: Int) -> Open {
        while orders.count <= depth { orders.append([]) }
        if orders[depth].count == members.count, let values = Self.values(of: members, in: orders[depth]) {
            return Open(keys: orders[depth], values: values)
        }
        let sorted = members.sorted { OrderedJSON.keyPrecedes($0.key, $1.key) }
        orders[depth] = sorted.map(\.key)
        return Open(keys: orders[depth], values: sorted.map(\.value))
    }

    /// nil when `keys` aren't the object's own. Two spellings of one letter are
    /// one key to a dictionary and two to the file, so a key is compared as it
    /// is spelled too.
    private static func values(of members: JSONObject, in keys: [String]) -> [JSONValue]? {
        var out: [JSONValue] = []
        out.reserveCapacity(keys.count)
        for key in keys {
            guard let at = members.index(forKey: key), JSText.utf8Equal(members[at].key, key) else { return nil }
            out.append(members[at].value)
        }
        return out
    }

    // MARK: Text

    private mutating func text(_ plain: String) { bytes.append(contentsOf: plain.utf8) }

    /// ECMAScript QuoteJSONString, as `OrderedJSON.quote`: a run of bytes with
    /// nothing to escape goes out whole.
    private mutating func quote(_ string: String) {
        bytes.append(UInt8(ascii: "\""))
        if string.utf8.withContiguousStorageIfAvailable({ escape($0) }) == nil {
            // Held some other way, as a string bridged from Foundation is.
            var native = string
            native.withUTF8 { escape($0) }
        }
        bytes.append(UInt8(ascii: "\""))
    }

    private mutating func escape(_ run: UnsafeBufferPointer<UInt8>) {
        var from = 0
        for at in run.indices {
            let byte = run[at]
            guard byte < 0x20 || byte == 0x22 || byte == 0x5C else { continue }
            bytes.append(contentsOf: UnsafeBufferPointer(rebasing: run[from ..< at]))
            from = at + 1
            bytes.append(UInt8(ascii: "\\"))
            switch byte {
            case 0x22, 0x5C: bytes.append(byte)
            case 0x08: bytes.append(UInt8(ascii: "b"))
            case 0x09: bytes.append(UInt8(ascii: "t"))
            case 0x0A: bytes.append(UInt8(ascii: "n"))
            case 0x0C: bytes.append(UInt8(ascii: "f"))
            case 0x0D: bytes.append(UInt8(ascii: "r"))
            default:
                let low = byte & 15
                text("u00")
                bytes.append(UInt8(ascii: "0") + (byte >> 4))
                bytes.append(low < 10 ? UInt8(ascii: "0") + low : UInt8(ascii: "a") + low - 10)
            }
        }
        bytes.append(contentsOf: UnsafeBufferPointer(rebasing: run[from...]))
    }
}
