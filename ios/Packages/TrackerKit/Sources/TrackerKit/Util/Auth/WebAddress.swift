// The parts of the WHATWG URL parser the sign-in and the share links read
// (docs/ios/port/11-screens-home-checkin.md §11.1; 06-utils-social.md §2.15,
// §2.21; `new URL(…)` in `src/screens/auth/authWords.js#returnPathFor`,
// `src/utils/signInIdentity.js#hostnameOf`, `src/utils/richtext.js#hostOf`
// and `api/share.js`). Written out because Foundation's
// `URL` is another parser (RFC 3986): it keeps a backslash, dot segments and
// the capitals of a host, and Darwin and Linux differ over what they refuse.
// Where an address may send someone, the two readings must not differ.
//
// Not covered, and answered plainly: an IPv6 host is given as written, `file:`
// has no host, and right-to-left letters are kept among others where a
// browser refuses the name.

import Foundation

enum WebAddress {
    // MARK: Hosts

    /// The longest name read once it needs folding or Punycode, in bytes
    /// (Safari's own limit; DNS holds 253). Both cost the square of the
    /// length, and an account's own document says how long its host is.
    private static let longestName = 2048

    /// `new URL(address).hostname`: lower case, no port, a name outside ASCII
    /// in its `xn--` form (so a lookalike reads as one); nil when the address
    /// is no URL or has no host.
    static func hostname(_ address: String) -> String? { parsed(address)?.host?.name }

    /// `new URL(address).host`: the host name, and the port when it isn't the
    /// scheme's own; "" when the address has no host (`mailto:`), nil when it
    /// is no URL.
    static func host(_ address: String) -> String? {
        parsed(address).map { url in url.host.map { text($0, scheme: url.scheme) } ?? "" }
    }

    private typealias Host = (name: String, port: Int?)

    /// The schemes whose addresses always name a host, each with its own port.
    private static let webPorts = ["http": 80, "https": 443, "ws": 80, "wss": 443, "ftp": 21]

    private static func text(_ host: Host, scheme: String) -> String {
        guard let port = host.port, port != webPorts[scheme] else { return host.name }
        return "\(host.name):\(port)"
    }

    private static func parsed(_ address: String) -> (scheme: String, host: Host?)? {
        let bytes = cleaned(address)
        guard let colon = bytes.firstIndex(of: UInt8(ascii: ":")), let first = bytes.first, isAlpha(first),
              bytes[..<colon].allSatisfy({ isAlpha($0) || isDigit($0) || "+-.".utf8.contains($0) }) else { return nil }
        let scheme = String(decoding: bytes[..<colon], as: UTF8.self).lowercased()
        var rest = bytes[(colon + 1)...]
        if webPorts[scheme] != nil {
            while let c = rest.first, isSlash(c) { rest.removeFirst() }
            return authority(rest.prefix { !isSlash($0) && !endsAuthority($0) }, special: true).map { (scheme, $0) }
        }
        guard scheme != "file", rest.starts(with: "//".utf8) else { return (scheme, nil) }
        rest = rest.dropFirst(2).prefix { $0 != UInt8(ascii: "/") && !endsAuthority($0) }
        return rest.isEmpty ? (scheme, nil) : authority(rest, special: false).map { (scheme, $0) }
    }

    /// The host of `user:password@host:port`, or nil when it isn't one.
    private static func authority(_ text: ArraySlice<UInt8>, special: Bool) -> Host? {
        var host = text, number: Int?
        if let at = host.lastIndex(of: UInt8(ascii: "@")) { host = host[(at + 1)...] }
        let closing = host.first == UInt8(ascii: "[") ? host.lastIndex(of: UInt8(ascii: "]")) ?? host.startIndex : host.startIndex
        if let colon = host[closing...].firstIndex(of: UInt8(ascii: ":")) {
            let port = host[(colon + 1)...]
            guard port.allSatisfy(isDigit) else { return nil }
            let digits = port.drop { $0 == UInt8(ascii: "0") }
            let value = digits.prefix(6).reduce(0) { $0 * 10 + Int($1 - 0x30) }
            guard value <= 65535 else { return nil }
            number = port.isEmpty ? nil : value
            host = host[..<colon]
        }
        guard !host.isEmpty else { return nil }
        if host.first == UInt8(ascii: "[") {
            guard host.last == UInt8(ascii: "]"), host.count > 3, host.contains(UInt8(ascii: ":")),
                  host.dropFirst().dropLast().allSatisfy({ isHex($0) || $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: ".") })
            else { return nil }
            return (String(decoding: host, as: UTF8.self).lowercased(), number)
        }
        guard special else {
            return host.contains(where: isForbiddenInHost) ? nil : (escaped(host) { $0 < 0x20 || $0 >= 0x7F }, number)
        }
        guard let name = domain(host), !name.isEmpty else { return nil }
        guard endsInNumber(name) else { return (name, number) }
        return ipv4(name).map { ($0, number) }
    }

    /// A web host's name in ASCII; nil when it holds a character no name may.
    private static func domain(_ host: ArraySlice<UInt8>) -> String? {
        var decoded: [UInt8] = []
        var i = host.startIndex
        while i < host.endIndex {
            if host[i] == UInt8(ascii: "%"), i + 2 < host.endIndex, let hi = hexValue(host[i + 1]), let lo = hexValue(host[i + 2]) {
                decoded.append(hi << 4 | lo)
                i += 3
            } else {
                decoded.append(host[i])
                i += 1
            }
        }
        var name = String(decoding: decoded, as: UTF8.self)
        if decoded.contains(where: { $0 >= 0x80 }) {
            guard decoded.count <= longestName else { return nil }
            name = folded(name)
        } else {
            name = name.lowercased()
        }
        guard !name.utf8.contains(where: { $0 <= 0x20 || $0 == UInt8(ascii: "%") || $0 == 0x7F || isForbiddenInHost($0) })
        else { return nil }
        var labels: [String] = []
        for part in Array(name.utf8).split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false) {
            let label = String(decoding: part, as: UTF8.self)
            if part.starts(with: "xn--".utf8) {
                // Already in Punycode: it must stand for a name written the one way it can be.
                guard part.count <= longestName, let word = unicodeLabel(part.dropFirst(4)), !word.isEmpty,
                      JSText.utf8Equal(folded(word), word), isWritten(word) else { return nil }
                labels.append(label)
            } else {
                guard isWritten(label) else { return nil }
                labels.append(asciiLabel(label))
            }
        }
        return labels.joined(separator: ".")
    }

    /// Whether a label is text: no accent with nothing under it, no space, and
    /// no character that is unassigned, private, a control or only a sign to
    /// the reader's machine (a direction mark, a tag, an empty filler). A
    /// joiner belongs after a virama, where a script needs it.
    private static func isWritten(_ label: String) -> Bool {
        var before: Unicode.Scalar?
        for u in label.unicodeScalars {
            switch u.properties.generalCategory {
            case .control, .privateUse, .unassigned, .spaceSeparator, .lineSeparator, .paragraphSeparator: return false
            case .spacingMark, .nonspacingMark, .enclosingMark: if before == nil { return false }
            case .format:
                guard u == "\u{200C}" || u == "\u{200D}", before?.properties.canonicalCombiningClass == .virama else { return false }
            default: break
            }
            switch u {
            case "\u{115F}", "\u{1160}", "\u{17B4}", "\u{17B5}", "\u{1806}", "\u{2FF0}"..."\u{2FFF}", "\u{FFFC}": return false
            default: before = u
            }
        }
        return true
    }

    /// UTS #46: what nobody can see is dropped, the full stops of other
    /// scripts are stops, and the rest is folded to one form. A character
    /// that only holds a stop (`…`, `⒈`, `㏇`), or stands for bytes that are no
    /// text, becomes one no name may have. A capital sigma is σ even where a
    /// word ends (only a typed ς is one), and Greek's small iota and
    /// Cherokee's small letters are written out.
    private static func folded(_ name: String) -> String {
        var kept = String.UnicodeScalarView()
        for u in name.unicodeScalars {
            switch u {
            case "\u{AD}", "\u{34F}", "\u{180B}"..."\u{180D}", "\u{180F}", "\u{200B}", "\u{2060}", "\u{2064}",
                 "\u{FE00}"..."\u{FE0F}", "\u{FEFF}", "\u{1BCA0}"..."\u{1BCA3}", "\u{E0100}"..."\u{E01EF}": break
            case "\u{3002}", "\u{FF0E}", "\u{FF61}": kept.append(".")
            case "\u{2024}"..."\u{2026}", "\u{2488}"..."\u{249B}", "\u{33C2}", "\u{33C7}", "\u{33D8}", "\u{FE12}", "\u{FE19}",
                 "\u{FE30}", "\u{FE52}", "\u{FFFD}", "\u{1F100}": kept.append("%")
            case "\u{1E9E}": kept.append(contentsOf: "ss".unicodeScalars)
            case "\u{3F2}", "\u{1D6D3}", "\u{1D70D}", "\u{1D747}", "\u{1D781}", "\u{1D7BB}": kept.append("\u{3C3}")
            default: kept.append(u)
            }
        }
        var out = String.UnicodeScalarView()
        for u in String(kept).precomposedStringWithCompatibilityMapping.decomposedStringWithCanonicalMapping.unicodeScalars {
            switch u.value {
            case 0x345: out.append("\u{3B9}")
            case 0x13A0...0x13F5: out.append(u)
            case 0x13F8...0x13FD: out.append(Unicode.Scalar(u.value - 8) ?? u)
            case 0xAB70...0xABBF: out.append(Unicode.Scalar(u.value - 0x97D0) ?? u)
            default: out.append(contentsOf: u.properties.lowercaseMapping.unicodeScalars)
            }
        }
        return String(out).precomposedStringWithCompatibilityMapping
    }

    /// Punycode's step between two of its deltas (RFC 3492 §6.1).
    private static func bias(after delta: Int, count: Int, first: Bool) -> Int {
        var delta = first ? delta / 700 : delta / 2, turns = 0
        delta += delta / count
        while delta > 455 {
            delta /= 35
            turns += 36
        }
        return turns + 36 * delta / (delta + 38)
    }

    /// What a Punycode label (without `xn--`) stands for; nil when it is none.
    private static func unicodeLabel(_ label: ArraySlice<UInt8>) -> String? {
        guard label.allSatisfy({ $0 < 0x80 }) else { return nil }
        let dash = label.lastIndex(of: UInt8(ascii: "-"))
        var out = label[..<(dash ?? label.startIndex)].map { UInt32($0) }
        var rest = dash.map { label[($0 + 1)...] } ?? label
        var n = 128, i = 0, step = 72
        while !rest.isEmpty {
            let start = i
            var weight = 1, k = 36
            while true {
                guard let c = rest.popFirst(), isAlpha(c) || isDigit(c) else { return nil }
                let digit = isDigit(c) ? Int(c) - 22 : Int(c | 0x20) - 97
                i += digit * weight
                let t = min(max(k - step, 1), 26)
                if digit < t { break }
                weight *= 36 - t
                guard i < 1 << 31, weight < 1 << 31 else { return nil }
                k += 36
            }
            step = bias(after: i - start, count: out.count + 1, first: start == 0)
            n += i / (out.count + 1)
            i %= out.count + 1
            guard let scalar = UInt32(exactly: n), Unicode.Scalar(scalar) != nil else { return nil }
            out.insert(scalar, at: i)
            i += 1
        }
        return String(String.UnicodeScalarView(out.compactMap(Unicode.Scalar.init)))
    }

    /// One label of a name, as DNS holds it (RFC 3492's Punycode after `xn--`).
    static func asciiLabel(_ label: String) -> String {
        let input = label.unicodeScalars.map(\.value)
        let basic = input.filter { $0 < 0x80 }
        guard basic.count < input.count else { return label }
        func digit(_ d: Int) -> UInt8 { UInt8(d < 26 ? d + 97 : d + 22) }
        var out = basic.map { UInt8($0) }
        if !basic.isEmpty { out.append(UInt8(ascii: "-")) }
        var n: UInt32 = 128, delta = 0, step = 72, handled = basic.count
        for next in Set(input.filter { $0 >= 0x80 }).sorted() {
            delta += Int(next - n) * (handled + 1)
            n = next
            for c in input {
                if c < n { delta += 1 }
                guard c == n else { continue }
                var q = delta, k = 36
                while true {
                    let t = min(max(k - step, 1), 26)
                    if q < t { break }
                    out.append(digit(t + (q - t) % (36 - t)))
                    q = (q - t) / (36 - t)
                    k += 36
                }
                out.append(digit(q))
                step = bias(after: delta, count: handled + 1, first: handled == basic.count)
                delta = 0
                handled += 1
            }
            delta += 1
            n += 1
        }
        return "xn--" + String(decoding: out, as: UTF8.self)
    }

    /// The labels of a name whose last one is a number: an IPv4 address or nothing.
    private static func numberLabels(_ name: String) -> [ArraySlice<UInt8>] {
        var labels = Array(name.utf8).split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
        if labels.count > 1, labels.last?.isEmpty == true { labels.removeLast() }
        return labels
    }

    private static func endsInNumber(_ name: String) -> Bool {
        guard let last = numberLabels(name).last, !last.isEmpty else { return false }
        return last.allSatisfy(isDigit) || ipv4Number(last) != nil
    }

    /// Decimal, `0x` hex or `0` octal; nil when it is none of them.
    private static func ipv4Number(_ label: ArraySlice<UInt8>) -> UInt64? {
        guard let first = label.first else { return nil }
        var digits = label, radix: UInt64 = 10
        if label.count >= 2, first == UInt8(ascii: "0") {
            let hex = label.dropFirst().first == UInt8(ascii: "x")
            digits = label.dropFirst(hex ? 2 : 1)
            radix = hex ? 16 : 8
        }
        var value: UInt64 = 0
        for c in digits {
            guard let d = hexValue(c), UInt64(d) < radix else { return nil }
            value = min(value * radix + UInt64(d), 1 << 40)
        }
        return value
    }

    private static func ipv4(_ name: String) -> String? {
        let labels = numberLabels(name)
        guard labels.count <= 4 else { return nil }
        var numbers: [UInt64] = []
        for label in labels {
            guard let n = ipv4Number(label) else { return nil }
            numbers.append(n)
        }
        let last = numbers.removeLast()
        guard numbers.allSatisfy({ $0 <= 255 }), last < 1 << UInt64(8 * (4 - numbers.count)) else { return nil }
        let value = numbers.enumerated().reduce(last) { $0 + $1.element << UInt64(8 * (3 - $1.offset)) }
        return [24, 16, 8, 0].map { String(value >> UInt64($0) & 0xFF) }.joined(separator: ".")
    }

    // MARK: Paths

    /// `new URL(path, <a web address>)` for a path starting with `/`: its
    /// resolved path, and its query as written (without `?`; nil for none).
    /// nil when it isn't a URL. A path that names a host (`/\evil.example/x`)
    /// gives the path on it, and that host as `host` does for `scheme`.
    static func resolve(_ path: String, scheme: String = "https") -> (path: String, query: String?, host: String?)? {
        var rest = cleaned(path)[...]
        guard let first = rest.first, isSlash(first) else { return nil }
        var named: String?
        if let second = rest.dropFirst().first, isSlash(second) {
            while let c = rest.first, isSlash(c) { rest.removeFirst() }
            let host = rest.prefix { !isSlash($0) && !endsAuthority($0) }
            guard let read = authority(host, special: true) else { return nil }
            named = text(read, scheme: scheme)
            rest = rest[host.endIndex...]
        }
        if let hash = rest.firstIndex(of: UInt8(ascii: "#")) { rest = rest[..<hash] }
        var query: String?
        if let mark = rest.firstIndex(of: UInt8(ascii: "?")) {
            query = String(decoding: rest[(mark + 1)...], as: UTF8.self)
            rest = rest[..<mark]
        }
        if let c = rest.first, isSlash(c) { rest.removeFirst() }
        var out: [String] = []
        let segments = rest.split(omittingEmptySubsequences: false, whereSeparator: isSlash)
        for (i, segment) in segments.enumerated() {
            let last = i == segments.count - 1
            switch dots(segment) {
            case 2:
                if !out.isEmpty { out.removeLast() }
                if last { out.append("") }
            case 1:
                if last { out.append("") }
            default:
                out.append(encoded(segment))
            }
        }
        return ("/" + out.joined(separator: "/"), query, named)
    }

    /// 1 for `.`, 2 for `..` (a dot may be `%2e`), 0 for any other segment.
    private static func dots(_ segment: ArraySlice<UInt8>) -> Int {
        var rest = segment, count = 0
        while let c = rest.first {
            if c == UInt8(ascii: ".") {
                rest.removeFirst()
            } else if rest.count >= 3, String(decoding: rest.prefix(3), as: UTF8.self).lowercased() == "%2e" {
                rest = rest.dropFirst(3)
            } else {
                return 0
            }
            count += 1
        }
        return count <= 2 ? count : 0
    }

    /// The path percent-encode set.
    private static func encoded(_ segment: ArraySlice<UInt8>) -> String {
        escaped(segment) { $0 <= 0x20 || $0 >= 0x7F || "\"<>`{}".utf8.contains($0) }
    }

    /// `text` with the bytes `needs` names percent-encoded; an escape already
    /// there is kept.
    private static func escaped(_ text: ArraySlice<UInt8>, needs: (UInt8) -> Bool) -> String {
        let hex = Array("0123456789ABCDEF".utf8)
        var out: [UInt8] = []
        for b in text {
            if needs(b) { out += [UInt8(ascii: "%"), hex[Int(b >> 4)], hex[Int(b & 0xF)]] } else { out.append(b) }
        }
        return String(decoding: out, as: UTF8.self)
    }

    // MARK: Bytes

    /// What the parser drops first: controls and spaces at either end, and
    /// every tab and line break.
    private static func cleaned(_ address: String) -> [UInt8] {
        var bytes = Array(address.utf8)[...]
        while let c = bytes.first, c <= 0x20 { bytes.removeFirst() }
        while let c = bytes.last, c <= 0x20 { bytes.removeLast() }
        return bytes.filter { $0 != 0x09 && $0 != 0x0A && $0 != 0x0D }
    }

    private static func isSlash(_ b: UInt8) -> Bool { b == UInt8(ascii: "/") || b == UInt8(ascii: "\\") }
    private static func endsAuthority(_ b: UInt8) -> Bool { b == UInt8(ascii: "?") || b == UInt8(ascii: "#") }
    private static func isDigit(_ b: UInt8) -> Bool { (0x30...0x39).contains(b) }
    private static func isAlpha(_ b: UInt8) -> Bool { (0x61...0x7A).contains(b | 0x20) }
    private static func isHex(_ b: UInt8) -> Bool { hexValue(b) != nil }
    private static func hexValue(_ b: UInt8) -> UInt8? {
        if isDigit(b) { return b - 0x30 }
        let lower = b | 0x20
        return (0x61...0x66).contains(lower) ? lower - 0x57 : nil
    }

    /// The characters no host holds.
    private static func isForbiddenInHost(_ b: UInt8) -> Bool {
        b == 0 || b == 0x09 || b == 0x0A || b == 0x0D || " #/:<>?@[\\]^|".utf8.contains(b)
    }
}
