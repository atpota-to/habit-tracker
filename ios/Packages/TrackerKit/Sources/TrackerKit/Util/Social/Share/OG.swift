// utils/og.js, utils/appLink.js and the landing rule of api/share.js
// (06 §2.21, §3.10): the links this app hands to other people.
//
// Every link points at the web app's origin, never at a custom scheme,
// because other people open it (06 fact 17). `/api/og` draws a card and `/s`
// is a page that unfurls, then sends a person into the app. Those two are
// functions of the web origin and are not ported: this file builds their
// addresses, and says where a `/s` link lands when the app is handed one.
//
// Queries are written by `FormURLEncoding`, in the order given, never by
// `URLComponents` (06 fact 3).

/// The `kind` of a card, for the kinds this app sends. (`api/og.js` also
/// labels `invite`, which nothing sends.)
public enum OGKind: String, Sendable {
    case log, goal, record, streak, challenge, referral, profile
}

/// The app's links, on one origin.
public struct AppLinks: Sendable, Hashable {
    /// appLink.js#appOrigin: the web app's origin (`https://<app host>`),
    /// or `""` when none is set, which makes every link here a path
    /// (`/s?…`). An app with no origin does not offer to share (00 C-35).
    public var origin: String

    /// `origin` with its trailing slashes taken off, as the web takes them
    /// off `VITE_APP_URL`; nil is `""`.
    public init(origin: String?) {
        var bytes = Array((origin ?? "").utf8)
        while bytes.last == UInt8(ascii: "/") { bytes.removeLast() }
        self.origin = String(decoding: bytes, as: UTF8.self)
    }

    /// og.js#ogImageUrl: `<origin>/api/og?<query>`, the card's picture.
    /// A nil or empty value leaves its pair out.
    public func ogImageURL(_ params: [(String, String?)]) -> String {
        "\(origin)/api/og?\(FormURLEncoding.queryDroppingEmpty(params))"
    }

    /// og.js#shareUrl: `<origin>/s?<query>`, the page that unfurls and then
    /// sends a person to `to`.
    ///
    /// `ref` is who referred them, written last and without one leading
    /// `@`; nil, `""` and `"@"` write none. It is the only `ref` of the
    /// link: a pair of `params` with that name is left out, as the JS takes
    /// `ref` out of its one object.
    public func shareURL(_ params: [(String, String?)], ref: String?) -> String {
        var pairs = params.filter { !JSText.utf8Equal($0.0, "ref") }
        pairs.append(("ref", ref.map { RichText.withoutLeading(UInt8(ascii: "@"), $0) }))
        return "\(origin)/s?\(FormURLEncoding.queryDroppingEmpty(pairs))"
    }

    /// appLink.js#buildAppLink: a link into the app that carries who
    /// referred the person.
    ///
    /// `ref` comes first, without one leading `@`, when it is not nil or
    /// `""` (a lone `"@"` writes `ref=`, as in the JS). Then `params` in
    /// order, a nil or empty value leaving its pair out; a pair named like
    /// an earlier one takes that one's place. `path` gains a leading `/`
    /// when it has none.
    public func buildAppLink(ref: String?, path: String = "/", params: [(String, String?)] = []) -> String {
        var list = QueryList()
        if let ref, !ref.isEmpty { list.set("ref", RichText.withoutLeading(UInt8(ascii: "@"), ref)) }
        for (name, value) in params {
            if let value, !value.isEmpty { list.set(name, value) }
        }
        let query = list.serialized
        let place = path.utf8.first == UInt8(ascii: "/") ? path : "/\(path)"
        return origin + place + (query.isEmpty ? "" : "?\(query)")
    }

    /// Where api/share.js sends a person who opens a `/s` link: a path on
    /// this app, with its query, to hand to the router (06 §2.21, 00 C-96).
    ///
    /// `query` is the link's own, decoded (`FormURLEncoding.decodeForm`).
    /// Its first `to` is where to land, `/` when there is none, and its
    /// first `ref`, without one leading `@`, is who referred the person.
    /// What comes back is never an address on another site, and never
    /// carries a session:
    ///
    /// - A `to` that does not start with `/` lands on `/`.
    /// - A `to` a browser reads as another site lands on `/` with nothing
    ///   of its own kept: `//host/x`, `/\host/x`, any run of `/` and `\`
    ///   before a host, a tab or a line break between two slashes. One that
    ///   names this origin itself (`//app.test/x`) is the path on it. The
    ///   origin is named when the host is its host as written, capitals and
    ///   escapes aside. A host that only IDNA maps onto it (one that is not
    ///   ASCII, such as the origin's in fullwidth letters, or the `xn--`
    ///   spelling of an origin that is not ASCII) is another site here and
    ///   lands on `/`, where the web page keeps its path (06 §2.21).
    /// - A `to` no browser can read (`//`, a host with a space, a port past
    ///   65535) lands on `/`. There the web page fails and sends the person
    ///   nowhere.
    /// - `.` and `..` are resolved, written plainly or as `%2e`, and `\` is
    ///   read as `/`, so a path cannot climb or hide a second slash. A path
    ///   left starting with `//` (`/x/..//host`) starts with one.
    /// - `session`, `did`, `signin` and `error` are dropped from the path's
    ///   query: a sign-in's own answer never rides a shared link.
    /// - `ref` is set from the link's own `ref`, taking the place of one
    ///   inside `to`.
    /// - Anything after a `#` is dropped, and the query is written again as
    ///   a form.
    ///
    /// With no origin set the path is the same; only a `to` that names a
    /// site has none to match, and lands on `/`.
    public func shareDestination(query: [(String, String)]) -> String {
        func first(_ name: String) -> String? {
            query.first { JSText.utf8Equal($0.0, name) }?.1
        }
        let to = first("to").flatMap { $0.isEmpty ? nil : $0 } ?? "/"
        let ref = RichText.withoutLeading(UInt8(ascii: "@"), first("ref") ?? "")

        var path = "/"
        var list = QueryList()
        let reference = to.utf8.first == UInt8(ascii: "/") ? to : "/"
        if let place = WebURL.place(reference, on: WebURL.Site(origin) ?? .placeholder) {
            path = place.path
            // The "?" is the one decodeForm takes off: a query that starts
            // with its own keeps it.
            if let raw = place.query { list = QueryList(FormURLEncoding.decodeForm("?\(raw)")) }
        }
        for name in ["session", "did", "signin", "error"] { list.delete(name) }
        if !ref.isEmpty { list.set("ref", ref) }

        // `pathname.replace(/^\/{2,}/, '/')`: to a browser "//host" is a site.
        let bytes = Array(path.utf8)
        let slashes = bytes.prefix { $0 == UInt8(ascii: "/") }.count
        if slashes > 1 { path = String(decoding: bytes.dropFirst(slashes - 1), as: UTF8.self) }
        let search = list.serialized
        return search.isEmpty ? path : "\(path)?\(search)"
    }
}

/// The pairs of a `URLSearchParams`, with its `set`, `delete` and
/// `toString`. A name is matched by its code units.
private struct QueryList {
    var pairs: [(String, String)] = []

    init(_ pairs: [(String, String)] = []) {
        self.pairs = pairs
    }

    /// `set(name, value)`: the first pair of that name takes the value and
    /// the others go; with none, the pair is added at the end.
    mutating func set(_ name: String, _ value: String) {
        guard let index = pairs.firstIndex(where: { JSText.utf8Equal($0.0, name) }) else {
            pairs.append((name, value))
            return
        }
        pairs[index].1 = value
        var seen = false
        pairs.removeAll { pair in
            guard JSText.utf8Equal(pair.0, name) else { return false }
            defer { seen = true }
            return seen
        }
    }

    mutating func delete(_ name: String) {
        pairs.removeAll { JSText.utf8Equal($0.0, name) }
    }

    var serialized: String {
        pairs.map { "\(FormURLEncoding.encode($0.0))=\(FormURLEncoding.encode($0.1))" }.joined(separator: "&")
    }
}

/// As much of the URL standard (url.spec.whatwg.org) as `new URL(x).host`
/// and `new URL(path, origin)` ask of it, written out by hand.
///
/// Foundation reads an address by RFC 3986, and a browser does not: to a
/// browser `http:example.com` and `http:\\example.com` have a host,
/// `/\host/x` is another site, `http://1.2.3/` is `1.2.0.3`, a tab inside an
/// address is not there, and `https://example.com:99999/` is no address at
/// all. Foundation's reading also differs between Apple's platforms and
/// Linux. The two callers must answer as the web does, one of them to keep a
/// shared link on this site, so the rules are here, over code points, and
/// checked row by row against Node (`js-richtext-host.json`,
/// `js-links-share.json`).
///
/// What is not here: IDNA. A host of a web scheme that is not ASCII, or
/// that spells an `xn--` label, is lowercased and otherwise kept as written,
/// where the standard maps it and checks it (06 §2.15). So `place` takes
/// such a host for the site's only when the two are written alike, and
/// reads one that IDNA alone would map onto it as another site (06 §2.21).
enum WebURL {
    /// The scheme, the host and the port of an absolute address. `host` is
    /// `""` where the address has none; `port` is nil when none is written,
    /// or when it is the scheme's own.
    struct Absolute {
        var scheme: String
        var host: String
        var port: Int?
    }

    /// What two addresses must share to be one site: an `http` or `https`
    /// origin.
    struct Site {
        var scheme: String
        var host: String
        var port: Int?

        /// With no origin set there is no site to match. A path resolves the
        /// same against any.
        static let placeholder = Site(scheme: "https", host: "app.invalid", port: nil)

        private init(scheme: String, host: String, port: Int?) {
            self.scheme = scheme
            self.host = host
            self.port = port
        }

        /// nil unless `origin` is an http or https address with a host.
        init?(_ origin: String) {
            guard let url = WebURL.absolute(origin), url.scheme == "http" || url.scheme == "https", !url.host.isEmpty else { return nil }
            self.init(scheme: url.scheme, host: url.host, port: url.port)
        }
    }

    /// The schemes the standard calls special, with each one's own port.
    /// `file` is special too, and is read apart.
    private static let defaultPorts = ["ftp": 21, "http": 80, "https": 443, "ws": 80, "wss": 443]

    // MARK: An absolute address

    /// `new URL(input)`, as far as its host and port, or nil where the
    /// constructor throws.
    static func absolute(_ input: String) -> Absolute? {
        let s = cleaned(input)
        // The scheme: a letter, then letters, digits, "+", "-" and ".", up to a ":".
        guard let first = s.first, isAlpha(first) else { return nil }
        var index = 1
        while index < s.count, isAlpha(s[index]) || isDigit(s[index]) || s[index] == "+" || s[index] == "-" || s[index] == "." { index += 1 }
        guard index < s.count, s[index] == ":" else { return nil }
        let scheme = String(String.UnicodeScalarView(s[..<index])).lowercased()
        let rest = s[(index + 1)...]

        if scheme == "file" {
            return fileHost(rest).map { Absolute(scheme: scheme, host: $0, port: nil) }
        }
        let special = defaultPorts[scheme] != nil
        var start = rest.startIndex
        if special {
            // Any run of "/" and "\" stands before the host, none included.
            while start < s.count, isSlash(s[start]) { start += 1 }
        } else {
            // Any other scheme has a host only after "//".
            guard rest.count >= 2, s[start] == "/", s[start + 1] == "/" else { return Absolute(scheme: scheme, host: "", port: nil) }
            start += 2
        }
        var end = start
        while end < s.count, !endsAuthority(s[end], special: special) { end += 1 }
        guard let authority = authority(s[start..<end], scheme: scheme, special: special) else { return nil }
        return Absolute(scheme: scheme, host: authority.host, port: authority.port)
    }

    /// The host of a `file:` address, whose rules are its own: a host only
    /// after two slashes, no port and no user, `localhost` read as none, and
    /// a drive letter (`C:`, `C|`) read as the start of the path.
    private static func fileHost(_ rest: ArraySlice<Unicode.Scalar>) -> String? {
        guard rest.count >= 2, isSlash(rest[rest.startIndex]), isSlash(rest[rest.startIndex + 1]) else { return "" }
        let buffer = rest.dropFirst(2).prefix { !isSlash($0) && $0 != "?" && $0 != "#" }
        if buffer.isEmpty { return "" }
        if buffer.count == 2, let letter = buffer.first, let mark = buffer.last, isAlpha(letter), mark == ":" || mark == "|" { return "" }
        guard let host = host(buffer, opaque: false) else { return nil }
        return host == "localhost" ? "" : host
    }

    // MARK: A path on a site

    /// `new URL(reference, origin)` for a reference that starts with `/`:
    /// its path and its query as written (nil for none), or nil when the
    /// reference names another site or is no address at all.
    ///
    /// A second `/` or `\` after the first makes what follows a host. The
    /// path's `.` and `..` segments are resolved, `\` is a `/`, and what a
    /// path may not hold is percent-encoded. The fragment is dropped.
    static func place(_ reference: String, on site: Site) -> (path: String, query: String?)? {
        let s = cleaned(reference)
        guard s.first == "/" else { return nil }
        var index = 1
        if index < s.count, isSlash(s[index]) {
            while index < s.count, isSlash(s[index]) { index += 1 }
            var end = index
            while end < s.count, !endsAuthority(s[end], special: true) { end += 1 }
            guard let named = authority(s[index..<end], scheme: site.scheme, special: true),
                  JSText.utf8Equal(named.host, site.host), named.port == site.port
            else { return nil }
            index = end
            if index < s.count, isSlash(s[index]) { index += 1 }
        }

        var segments: [String] = []
        var buffer = ""
        var query: String?
        while true {
            let c: Unicode.Scalar? = index < s.count ? s[index] : nil
            if let c, !isSlash(c), c != "?", c != "#" {
                appendPathEncoded(c, to: &buffer)
                index += 1
                continue
            }
            // The end of a segment.
            let slash = c.map(isSlash) ?? false
            let dots = buffer.lowercased()
            if dots == ".." || dots == ".%2e" || dots == "%2e." || dots == "%2e%2e" {
                if !segments.isEmpty { segments.removeLast() }
                if !slash { segments.append("") }
            } else if dots == "." || dots == "%2e" {
                if !slash { segments.append("") }
            } else {
                segments.append(buffer)
            }
            buffer = ""
            guard let c else { break }
            if c == "?" {
                let rest = s[(index + 1)...]
                query = String(String.UnicodeScalarView(rest.prefix { $0 != "#" }))
                break
            }
            if c == "#" { break }
            index += 1
        }
        return (segments.map { "/\($0)" }.joined(), query)
    }

    /// One code point of a path: itself, or its UTF-8 bytes as `%XX` where
    /// it is in the path percent-encode set (a control, a space, `"`, `<`,
    /// `>`, `` ` ``, `{`, `}`, DEL and everything past ASCII). A `%` stays,
    /// so an escape is never escaped again. This is the set of Node 22.
    private static func appendPathEncoded(_ c: Unicode.Scalar, to buffer: inout String) {
        switch c.value {
        case 0x21, 0x23...0x3B, 0x3D, 0x3F...0x5F, 0x61...0x7A, 0x7C, 0x7E:
            buffer.unicodeScalars.append(c)
        default:
            appendEscaped(c, to: &buffer)
        }
    }

    // MARK: The authority

    /// What a reader does before anything else: spaces and controls come off
    /// both ends, and every tab and line break comes out of the middle.
    private static func cleaned(_ input: String) -> [Unicode.Scalar] {
        let all = Array(input.unicodeScalars)
        var start = 0
        var end = all.count
        while start < end, all[start].value <= 0x20 { start += 1 }
        while end > start, all[end - 1].value <= 0x20 { end -= 1 }
        return all[start..<end].filter { $0.value != 0x09 && $0.value != 0x0A && $0.value != 0x0D }
    }

    private static func endsAuthority(_ c: Unicode.Scalar, special: Bool) -> Bool {
        c == "/" || c == "?" || c == "#" || (special && c == "\\")
    }

    /// `user:password@host:port`, read for its host and port.
    ///
    /// Everything up to the last `@` is the user. The host runs to the
    /// first `:` outside brackets, and what follows must be digits, at most
    /// 65535. A web scheme must have a host; so must anything with a `@` or
    /// a port. The scheme's own port reads as none.
    private static func authority(_ text: ArraySlice<Unicode.Scalar>, scheme: String, special: Bool) -> (host: String, port: Int?)? {
        var hostAndPort = text
        if let at = text.lastIndex(of: "@") {
            hostAndPort = text[(at + 1)...]
            if hostAndPort.isEmpty { return nil }
        }
        var colon: Int?
        var bracketed = false
        for index in hostAndPort.indices {
            let c = hostAndPort[index]
            if c == ":", !bracketed {
                colon = index
                break
            }
            if c == "[" { bracketed = true } else if c == "]" { bracketed = false }
        }
        let name = colon.map { hostAndPort[..<$0] } ?? hostAndPort
        if name.isEmpty, special || colon != nil { return nil }
        guard let host = host(name, opaque: !special) else { return nil }

        var port: Int?
        if let colon {
            var value: Int?
            for digit in hostAndPort[(colon + 1)...] {
                guard isDigit(digit) else { return nil }
                value = (value ?? 0) * 10 + Int(digit.value - 48)
                if let value, value > 65535 { return nil }
            }
            port = value == defaultPorts[scheme] ? nil : value
        }
        return (host, port)
    }

    // MARK: The host

    /// The host parser. `opaque` is a host of a scheme the standard does
    /// not know, kept as written with what it may not hold escaped. A web
    /// scheme's host has its escapes read, is lowercased, and is an IPv4
    /// address when its last label is a number.
    private static func host(_ text: ArraySlice<Unicode.Scalar>, opaque: Bool) -> String? {
        if text.first == "[" {
            guard text.count >= 2, text.last == "]", let pieces = ipv6(text.dropFirst().dropLast()) else { return nil }
            return "[\(serialized(ipv6: pieces))]"
        }
        if opaque {
            var out = ""
            for c in text {
                guard !isForbiddenInHost(c) else { return nil }
                if c.value < 0x20 || c.value > 0x7E { appendEscaped(c, to: &out) } else { out.unicodeScalars.append(c) }
            }
            return out
        }
        let domain = percentDecoded(text).lowercased()
        // "%", a control or DEL may not be in a domain, beside what no host
        // may hold. Nor may U+FFFD, which is what escapes that are not UTF-8
        // read as.
        guard !domain.unicodeScalars.contains(where: { isForbiddenInHost($0) || $0.value < 0x20 || $0 == "%" || $0.value == 0x7F || $0.value == 0xFFFD })
        else { return nil }
        if endsInNumber(domain) { return ipv4(domain).map(serialized(ipv4:)) }
        return domain
    }

    /// U+0000, tab, LF, CR, space, `#`, `/`, `:`, `<`, `>`, `?`, `@`, `[`,
    /// `\`, `]`, `^` and `|`.
    private static func isForbiddenInHost(_ c: Unicode.Scalar) -> Bool {
        switch c.value {
        case 0x00, 0x09, 0x0A, 0x0D, 0x20, 0x23, 0x2F, 0x3A, 0x3C, 0x3E, 0x3F, 0x40, 0x5B, 0x5C, 0x5D, 0x5E, 0x7C: true
        default: false
        }
    }

    /// Each `%XX` read as its byte, and the bytes as UTF-8.
    private static func percentDecoded(_ text: ArraySlice<Unicode.Scalar>) -> String {
        let bytes = Array(String(String.UnicodeScalarView(text)).utf8)
        var out: [UInt8] = []
        out.reserveCapacity(bytes.count)
        var index = 0
        while index < bytes.count {
            if bytes[index] == UInt8(ascii: "%"), index + 2 < bytes.count,
               let high = hexValue(bytes[index + 1]), let low = hexValue(bytes[index + 2]) {
                out.append(UInt8(high << 4 | low))
                index += 3
            } else {
                out.append(bytes[index])
                index += 1
            }
        }
        return String(decoding: out, as: UTF8.self)
    }

    private static func appendEscaped(_ c: Unicode.Scalar, to out: inout String) {
        let hex = Array("0123456789ABCDEF".unicodeScalars)
        for byte in String(c).utf8 {
            out.unicodeScalars.append("%")
            out.unicodeScalars.append(hex[Int(byte >> 4)])
            out.unicodeScalars.append(hex[Int(byte & 0x0F)])
        }
    }

    // MARK: IPv4

    /// The labels of a host, cut at every dot, the empty ones kept.
    private static func labels(_ host: String) -> [[UInt8]] {
        host.utf8.split(separator: UInt8(ascii: "."), omittingEmptySubsequences: false).map(Array.init)
    }

    /// Whether the host's last label, one trailing dot aside, is a number:
    /// digits, or a number in hexadecimal (`0x7f`).
    private static func endsInNumber(_ host: String) -> Bool {
        var parts = labels(host)
        if parts.last?.isEmpty == true {
            if parts.count == 1 { return false }
            parts.removeLast()
        }
        guard let last = parts.last else { return false }
        if !last.isEmpty, last.allSatisfy({ $0 >= 48 && $0 <= 57 }) { return true }
        return ipv4Number(last) != nil
    }

    /// One part of an IPv4 address: decimal, `0x` hexadecimal or `0` octal.
    /// nil for an empty part or a digit outside its base. A number too
    /// large for the type is the largest there is, which no address allows.
    private static func ipv4Number(_ part: [UInt8]) -> UInt64? {
        guard !part.isEmpty else { return nil }
        var digits = part[...]
        var radix: UInt64 = 10
        if digits.count >= 2, digits[0] == UInt8(ascii: "0"), digits[1] == UInt8(ascii: "x") || digits[1] == UInt8(ascii: "X") {
            digits = digits.dropFirst(2)
            radix = 16
        } else if digits.count >= 2, digits[0] == UInt8(ascii: "0") {
            digits = digits.dropFirst()
            radix = 8
        }
        var value: UInt64 = 0
        for digit in digits {
            guard let number = hexValue(digit), number < radix else { return nil }
            let (product, overflowed) = value.multipliedReportingOverflow(by: radix)
            let (sum, carried) = product.addingReportingOverflow(number)
            value = overflowed || carried ? .max : sum
        }
        return value
    }

    /// The address a host that ends in a number spells: up to four parts,
    /// each but the last at most 255, and the last filling what is left
    /// (`1.2.3` is `1.2.0.3`). nil where it spells none.
    private static func ipv4(_ host: String) -> UInt32? {
        var parts = labels(host)
        if parts.count > 1, parts.last?.isEmpty == true { parts.removeLast() }
        guard parts.count <= 4 else { return nil }
        var numbers: [UInt64] = []
        for part in parts {
            guard let number = ipv4Number(part) else { return nil }
            numbers.append(number)
        }
        guard let last = numbers.last, last < UInt64(1) << (8 * UInt64(5 - numbers.count)) else { return nil }
        var address = last
        for (index, number) in numbers.dropLast().enumerated() {
            guard number <= 255 else { return nil }
            address += number << (8 * UInt64(3 - index))
        }
        return UInt32(address)
    }

    private static func serialized(ipv4 address: UInt32) -> String {
        [24, 16, 8, 0].map { String((address >> UInt32($0)) & 0xFF) }.joined(separator: ".")
    }

    // MARK: IPv6

    /// The eight pieces of an IPv6 address, written without its brackets:
    /// up to four hex digits a piece, one `::` for a run of zeros, and an
    /// IPv4 address allowed as the last two pieces.
    private static func ipv6(_ text: ArraySlice<Unicode.Scalar>) -> [UInt16]? {
        let s = Array(text)
        var address = [UInt16](repeating: 0, count: 8)
        var piece = 0
        var compress: Int?
        var index = 0
        func at(_ index: Int) -> Unicode.Scalar? { index < s.count ? s[index] : nil }

        if at(index) == ":" {
            guard at(index + 1) == ":" else { return nil }
            index += 2
            piece += 1
            compress = piece
        }
        while let c = at(index) {
            if piece == 8 { return nil }
            if c == ":" {
                if compress != nil { return nil }
                index += 1
                piece += 1
                compress = piece
                continue
            }
            var value: UInt16 = 0
            var length = 0
            while length < 4, let digit = at(index).flatMap(hexValue) {
                value = value * 0x10 + UInt16(digit)
                index += 1
                length += 1
            }
            if at(index) == "." {
                // The last 32 bits, written as an IPv4 address.
                if length == 0 { return nil }
                index -= length
                if piece > 6 { return nil }
                var seen = 0
                while at(index) != nil {
                    var number: Int?
                    if seen > 0 {
                        guard at(index) == ".", seen < 4 else { return nil }
                        index += 1
                    }
                    guard let start = at(index), isDigit(start) else { return nil }
                    while let digit = at(index), isDigit(digit) {
                        let n = Int(digit.value - 48)
                        if let current = number {
                            // No leading zero.
                            if current == 0 { return nil }
                            number = current * 10 + n
                        } else {
                            number = n
                        }
                        if let number, number > 255 { return nil }
                        index += 1
                    }
                    address[piece] = address[piece] * 0x100 + UInt16(number ?? 0)
                    seen += 1
                    if seen == 2 || seen == 4 { piece += 1 }
                }
                if seen != 4 { return nil }
                break
            } else if at(index) == ":" {
                index += 1
                if at(index) == nil { return nil }
            } else if at(index) != nil {
                return nil
            }
            address[piece] = value
            piece += 1
        }
        if let compress {
            // The pieces after the "::" move to the end.
            var swaps = piece - compress
            piece = 7
            while piece != 0, swaps > 0 {
                address.swapAt(piece, compress + swaps - 1)
                piece -= 1
                swaps -= 1
            }
        } else if piece != 8 {
            return nil
        }
        return address
    }

    /// Lowercase hex, no leading zeros, and `::` for the first of the
    /// longest runs of two or more zero pieces.
    private static func serialized(ipv6 address: [UInt16]) -> String {
        var compress: Int?
        var longest = 1
        var run = 0
        for (index, piece) in address.enumerated() {
            run = piece == 0 ? run + 1 : 0
            if run > longest {
                longest = run
                compress = index - run + 1
            }
        }
        var out = ""
        var skipping = false
        for (index, piece) in address.enumerated() {
            if skipping, piece == 0 { continue }
            skipping = false
            if compress == index {
                out += index == 0 ? "::" : ":"
                skipping = true
                continue
            }
            out += String(piece, radix: 16)
            if index != 7 { out += ":" }
        }
        return out
    }

    // MARK: Characters

    private static func isAlpha(_ c: Unicode.Scalar) -> Bool {
        (c.value >= 65 && c.value <= 90) || (c.value >= 97 && c.value <= 122)
    }

    private static func isDigit(_ c: Unicode.Scalar) -> Bool {
        c.value >= 48 && c.value <= 57
    }

    private static func isSlash(_ c: Unicode.Scalar) -> Bool {
        c == "/" || c == "\\"
    }

    private static func hexValue(_ c: Unicode.Scalar) -> UInt64? {
        c.value < 0x80 ? hexValue(UInt8(c.value)) : nil
    }

    private static func hexValue(_ byte: UInt8) -> UInt64? {
        switch byte {
        case 48...57: UInt64(byte - 48)
        case 65...70: UInt64(byte - 55)
        case 97...102: UInt64(byte - 87)
        default: nil
        }
    }
}
