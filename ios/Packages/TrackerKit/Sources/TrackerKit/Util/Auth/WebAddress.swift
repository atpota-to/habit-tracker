// The parts of the WHATWG URL parser the sign-in reads
// (docs/ios/port/11-screens-home-checkin.md §11.1; `new URL(…)` in
// `src/screens/auth/authWords.js#returnPathFor` and
// `src/utils/signInIdentity.js#hostnameOf`). Written out because Foundation's
// `URL` is another parser (RFC 3986): it keeps a backslash, dot segments and
// the capitals of a host, and Darwin and Linux differ over what they refuse.
// Where an address may send someone, the two readings must not differ.
//
// Not covered, and answered plainly: an IPv6 host is given as written, a
// malformed `xn--` label is not refused, and `file:` has no host.

import Foundation

enum WebAddress {
    // MARK: Hosts

    /// `new URL(address).hostname`: lower case, no port, a name outside ASCII
    /// in its `xn--` form (so a lookalike reads as one); nil when the address
    /// is no URL or has no host.
    static func hostname(_ address: String) -> String? {
        let bytes = cleaned(address)
        guard let colon = bytes.firstIndex(of: UInt8(ascii: ":")), let first = bytes.first, isAlpha(first),
              bytes[..<colon].allSatisfy({ isAlpha($0) || isDigit($0) || "+-.".utf8.contains($0) }) else { return nil }
        let scheme = String(decoding: bytes[..<colon], as: UTF8.self).lowercased()
        var rest = bytes[(colon + 1)...]
        if ["http", "https", "ws", "wss", "ftp"].contains(scheme) {
            while let c = rest.first, isSlash(c) { rest.removeFirst() }
            return authority(rest.prefix { !isSlash($0) && !endsAuthority($0) }, special: true)
        }
        guard scheme != "file", rest.starts(with: "//".utf8) else { return nil }
        rest = rest.dropFirst(2)
        return authority(rest.prefix { $0 != UInt8(ascii: "/") && !endsAuthority($0) }, special: false)
    }

    /// The host of `user:password@host:port`, or nil when it isn't one.
    private static func authority(_ text: ArraySlice<UInt8>, special: Bool) -> String? {
        var host = text
        if let at = host.lastIndex(of: UInt8(ascii: "@")) { host = host[(at + 1)...] }
        let closing = host.first == UInt8(ascii: "[") ? host.lastIndex(of: UInt8(ascii: "]")) ?? host.startIndex : host.startIndex
        if let colon = host[closing...].firstIndex(of: UInt8(ascii: ":")) {
            let port = host[(colon + 1)...]
            guard port.allSatisfy(isDigit) else { return nil }
            let digits = port.drop { $0 == UInt8(ascii: "0") }
            guard digits.count <= 5, digits.isEmpty || Int(String(decoding: digits, as: UTF8.self))! <= 65535 else { return nil }
            host = host[..<colon]
        }
        guard !host.isEmpty else { return nil }
        if host.first == UInt8(ascii: "[") {
            guard host.last == UInt8(ascii: "]"), host.count > 3, host.contains(UInt8(ascii: ":")),
                  host.dropFirst().dropLast().allSatisfy({ isHex($0) || $0 == UInt8(ascii: ":") || $0 == UInt8(ascii: ".") })
            else { return nil }
            return String(decoding: host, as: UTF8.self).lowercased()
        }
        guard special else {
            return host.contains(where: isForbiddenInHost) ? nil : String(decoding: host, as: UTF8.self)
        }
        guard let name = domain(host), !name.isEmpty else { return nil }
        guard endsInNumber(name) else { return name }
        return ipv4(name)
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
            // UTS #46: what nobody can see is dropped, the full stops of other
            // scripts are stops, and the rest is folded to one form.
            var kept = String.UnicodeScalarView()
            for u in name.unicodeScalars where !["\u{AD}", "\u{200B}", "\u{2060}", "\u{FEFF}"].contains(u) {
                kept.append(["\u{3002}", "\u{FF0E}", "\u{FF61}"].contains(u) ? "." : u)
            }
            name = GoalText.jsLowerCase(String(kept).precomposedStringWithCompatibilityMapping)
                .precomposedStringWithCompatibilityMapping
        } else {
            name = name.lowercased()
        }
        guard !name.utf8.contains(where: { $0 <= 0x20 || $0 == UInt8(ascii: "%") || $0 == 0x7F || isForbiddenInHost($0) })
        else { return nil }
        return name.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false)
            .map { asciiLabel(String(decoding: $0, as: UTF8.self)) }
            .joined(separator: ".")
    }

    /// One label of a name, as DNS holds it (RFC 3492's Punycode after `xn--`).
    static func asciiLabel(_ label: String) -> String {
        let input = label.unicodeScalars.map(\.value)
        let basic = input.filter { $0 < 0x80 }
        guard basic.count < input.count else { return label }
        func digit(_ d: Int) -> UInt8 { UInt8(d < 26 ? d + 97 : d + 22) }
        var out = basic.map { UInt8($0) }
        if !basic.isEmpty { out.append(UInt8(ascii: "-")) }
        var n: UInt32 = 128, delta = 0, bias = 72, handled = basic.count
        while handled < input.count {
            let next = input.filter { $0 >= n }.min()!
            delta += Int(next - n) * (handled + 1)
            n = next
            for c in input {
                if c < n { delta += 1 }
                guard c == n else { continue }
                var q = delta, k = 36
                while true {
                    let t = min(max(k - bias, 1), 26)
                    if q < t { break }
                    out.append(digit(t + (q - t) % (36 - t)))
                    q = (q - t) / (36 - t)
                    k += 36
                }
                out.append(digit(q))
                delta = handled == basic.count ? delta / 700 : delta / 2
                delta += delta / (handled + 1)
                var turns = 0
                while delta > 455 {
                    delta /= 35
                    turns += 36
                }
                bias = turns + 36 * delta / (delta + 38)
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
    /// nil when it isn't a URL. A path that names another host
    /// (`/\evil.example/x`) gives the path on it.
    static func resolve(_ path: String) -> (path: String, query: String?)? {
        var rest = cleaned(path)[...]
        guard let first = rest.first, isSlash(first) else { return nil }
        if let second = rest.dropFirst().first, isSlash(second) {
            while let c = rest.first, isSlash(c) { rest.removeFirst() }
            let host = rest.prefix { !isSlash($0) && !endsAuthority($0) }
            guard authority(host, special: true) != nil else { return nil }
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
        return ("/" + out.joined(separator: "/"), query)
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

    /// The path percent-encode set; an escape already there is kept.
    private static func encoded(_ segment: ArraySlice<UInt8>) -> String {
        var out: [UInt8] = []
        for b in segment {
            if b <= 0x20 || b >= 0x7F || "\"<>`{}".utf8.contains(b) {
                let hex = Array("0123456789ABCDEF".utf8)
                out += [UInt8(ascii: "%"), hex[Int(b >> 4)], hex[Int(b & 0xF)]]
            } else {
                out.append(b)
            }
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
