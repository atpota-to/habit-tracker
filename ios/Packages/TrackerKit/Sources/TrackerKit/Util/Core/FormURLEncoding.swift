// Percent-encoding as JS does it (00 §3.10, 06 §2.0.5, 03 §2.1):
// encodeURIComponent / decodeURIComponent and the
// application/x-www-form-urlencoded serializer and parser behind
// URLSearchParams. Written over UTF-8 bytes, because Foundation's character
// sets (`.urlPathAllowed`, `.urlQueryAllowed`) differ between Apple
// platforms and Linux, and `URLComponents.queryItems` leaves "+" alone.

/// `encodeURIComponent` and `decodeURIComponent`.
public enum URIComponent {
    /// `encodeURIComponent(s)`: every UTF-8 byte as `%XX` (upper-case hex)
    /// except `A-Z a-z 0-9 - _ . ! ~ * ' ( )`. A space is `%20`.
    public static func encode(_ s: String) -> String {
        percentEncode(s.utf8) { byte in
            isAlphanumeric(byte) || "-_.!~*'()".utf8.contains(byte) ? .keep : .escape
        }
    }

    /// `decodeURIComponent(s)`, or nil where JS throws a URIError: a `%` not
    /// followed by two hex digits, or escapes that are not the UTF-8 of one
    /// code point (a stray continuation byte, an overlong form, a surrogate,
    /// a value past U+10FFFF, a sequence cut short). Text outside an escape
    /// is kept as it is, "+" included.
    public static func decode(_ s: String) -> String? {
        let input = Array(s.utf8)
        var out: [UInt8] = []
        out.reserveCapacity(input.count)
        var i = 0
        while i < input.count {
            guard input[i] == UInt8(ascii: "%") else {
                out.append(input[i])
                i += 1
                continue
            }
            guard let first = escapedByte(input, at: i) else { return nil }
            i += 3
            if first < 0x80 {
                out.append(first)
                continue
            }
            // A lead byte says how long the sequence is; each byte that
            // follows must be an escape too.
            let length: Int
            switch first {
            case 0xC0...0xDF: length = 2
            case 0xE0...0xEF: length = 3
            case 0xF0...0xF7: length = 4
            default: return nil
            }
            var sequence = [first]
            for _ in 1..<length {
                guard let next = escapedByte(input, at: i), next & 0xC0 == 0x80 else { return nil }
                sequence.append(next)
                i += 3
            }
            guard isOneScalar(sequence) else { return nil }
            out.append(contentsOf: sequence)
        }
        return String(decoding: out, as: UTF8.self)
    }

    /// The byte a `%XX` at `index` stands for, or nil when it is not one.
    fileprivate static func escapedByte(_ bytes: [UInt8], at index: Int) -> UInt8? {
        guard index + 2 < bytes.count, bytes[index] == UInt8(ascii: "%"),
              let high = hexValue(bytes[index + 1]), let low = hexValue(bytes[index + 2])
        else { return nil }
        return high << 4 | low
    }

    /// Whether `bytes` is the well-formed UTF-8 of exactly one code point.
    private static func isOneScalar(_ bytes: [UInt8]) -> Bool {
        var decoder = UTF8()
        var iterator = bytes.makeIterator()
        guard case .scalarValue = decoder.decode(&iterator) else { return false }
        if case .emptyInput = decoder.decode(&iterator) { return true }
        return false
    }
}

/// The application/x-www-form-urlencoded format of `URLSearchParams`.
public enum FormURLEncoding {
    /// One name or value as `URLSearchParams#toString()` writes it: every
    /// UTF-8 byte as `%XX` (upper-case hex) except `A-Z a-z 0-9 * - . _`,
    /// and a space as `+`. So `+` is `%2B`, `:` is `%3A`, `~` is `%7E`.
    public static func encode(_ s: String) -> String {
        percentEncode(s.utf8) { byte in
            if isAlphanumeric(byte) || "*-._".utf8.contains(byte) { return .keep }
            return byte == 0x20 ? .plus : .escape
        }
    }

    /// An XRPC or BFF query string, without the "?"
    /// (`new URLSearchParams(Object.fromEntries(entries.filter(([, v]) => v != null)))`):
    /// pairs in order, a nil value dropped, `""` kept as `key=`, a list
    /// joined with commas, a bool as `true` / `false`.
    public static func query(items: QueryItems) -> String {
        var parts: [String] = []
        for (name, value) in items {
            guard let value else { continue }
            let text: String
            switch value {
            case .string(let string): text = string
            case .int(let int): text = String(int)
            case .bool(let bool): text = bool ? "true" : "false"
            case .list(let list): text = list.joined(separator: ",")
            }
            parts.append(encode(name) + "=" + encode(text))
        }
        return parts.joined(separator: "&")
    }

    /// og.js#qs and appLink.js#buildAppLink: pairs in order, without the
    /// "?", a nil **or empty** value dropped (`v != null && v !== ''`).
    public static func queryDroppingEmpty(_ pairs: [(String, String?)]) -> String {
        var parts: [String] = []
        for (name, value) in pairs {
            guard let value, !value.isEmpty else { continue }
            parts.append(encode(name) + "=" + encode(value))
        }
        return parts.joined(separator: "&")
    }

    /// `[...new URLSearchParams(query)]`: the names and values of a query
    /// string, in order, repeats kept.
    ///
    /// One leading "?" is dropped. The pairs are split at "&" (an empty
    /// piece is skipped) and each at its first "=" (none means an empty
    /// value). In both halves "+" is a space, `%XX` is that byte and a `%`
    /// that starts no escape stays as it is; bytes that are not UTF-8 read
    /// as U+FFFD. `URLComponents.queryItems` leaves "+" undecoded, which is
    /// why the callback URL is read with this.
    public static func decodeForm(_ query: String) -> [(String, String)] {
        var bytes = Array(query.utf8)
        if bytes.first == UInt8(ascii: "?") { bytes.removeFirst() }
        var pairs: [(String, String)] = []
        for piece in bytes.split(separator: UInt8(ascii: "&"), omittingEmptySubsequences: true) {
            let part = Array(piece)
            if let equals = part.firstIndex(of: UInt8(ascii: "=")) {
                pairs.append((decodeFormPart(part[..<equals]), decodeFormPart(part[(equals + 1)...])))
            } else {
                pairs.append((decodeFormPart(part[...]), ""))
            }
        }
        return pairs
    }

    private static func decodeFormPart(_ part: ArraySlice<UInt8>) -> String {
        let input = Array(part)
        var out: [UInt8] = []
        out.reserveCapacity(input.count)
        var i = 0
        while i < input.count {
            if input[i] == UInt8(ascii: "+") {
                out.append(0x20)
                i += 1
            } else if let byte = URIComponent.escapedByte(input, at: i) {
                out.append(byte)
                i += 3
            } else {
                out.append(input[i])
                i += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }
}

private enum Encoded { case keep, plus, escape }

private func percentEncode(_ bytes: String.UTF8View, _ rule: (UInt8) -> Encoded) -> String {
    let hex = Array("0123456789ABCDEF".utf8)
    var out: [UInt8] = []
    out.reserveCapacity(bytes.count)
    for byte in bytes {
        switch rule(byte) {
        case .keep: out.append(byte)
        case .plus: out.append(UInt8(ascii: "+"))
        case .escape: out.append(contentsOf: [UInt8(ascii: "%"), hex[Int(byte >> 4)], hex[Int(byte & 0x0F)]])
        }
    }
    return String(decoding: out, as: UTF8.self)
}

private func isAlphanumeric(_ byte: UInt8) -> Bool {
    (byte >= 48 && byte <= 57) || (byte >= 65 && byte <= 90) || (byte >= 97 && byte <= 122)
}

private func hexValue(_ byte: UInt8) -> UInt8? {
    switch byte {
    case 48...57: return byte - 48
    case 65...70: return byte - 55
    case 97...102: return byte - 87
    default: return nil
    }
}
