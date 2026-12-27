// A GPX file's workouts: `routeParse.js#parseGpx` and its helpers
// (docs/ios/port/09-utils-workouts-routes.md §2.2.2, §2.2.3, §3.3). The JS
// runs one regular expression over the text; this is a scanner over the
// UTF-8 bytes that finds the same matches (only `<` and ASCII syntax matter;
// a character is decoded only to test JS white space), with the JS's
// quirks kept: entities decoded in text but never in attributes, an
// attribute found by a raw search, a `trk` inside a `trk` replacing it,
// closing tags matched by local name.
//
// Each trk is a workout, its trksegs joined (`seg` on each point); a file
// with no track points but a route (rte) gives its routes. The names may
// name a place: shown, never written. It allocates per point, not per
// byte, so 50,000 points read in one pass; and text where a `<` never
// matches (an unclosed `<!--` or `<a "`) is read in one pass too, where
// the JS's expression retries each `<` against the rest of the text.

import Foundation

public enum GpxReader {
    /// `parseGpx`: `.unknown` when the text holds no `<gpx` element start,
    /// `.damaged` for a closing tag that doesn't close the open element or
    /// an element left open. `cal` reads a time with no offset as local.
    public static func parse(_ text: String, cal: JSCalendar) throws(FileProblem) -> ParsedWorkoutFile {
        var text = text
        return try text.withUTF8 { bytes in
            Result { () throws(FileProblem) -> ParsedWorkoutFile in
                var scanner = Scanner(bytes, cal: cal)
                return try scanner.run()
            }
        }.get()
    }

    // MARK: The scanner

    private static let lt = UInt8(ascii: "<"), gt = UInt8(ascii: ">"), slash = UInt8(ascii: "/")
    private static let bang = UInt8(ascii: "!"), question = UInt8(ascii: "?"), colon = UInt8(ascii: ":")
    private static let quote = UInt8(ascii: "\""), apostrophe = UInt8(ascii: "'")
    private static let amp = UInt8(ascii: "&"), hash = UInt8(ascii: "#"), semicolon = UInt8(ascii: ";")
    private static let equals = UInt8(ascii: "=")
    private static let entities: [String: Unicode.Scalar] = ["amp": "&", "lt": "<", "gt": ">", "quot": "\"", "apos": "'"]

    /// A trk or rte being read.
    private struct Track {
        var kind: String
        var name: String?
        var type: String?
        var points: [TrackPoint] = []
        var seg: Int
    }

    /// What the tokenizer matched at a `<`.
    private enum Token {
        case cdata(Range<Int>)
        /// A comment, a processing instruction, a declaration.
        case skip
        case tag(closing: Bool, name: Range<Int>, attrs: Range<Int>, selfClosing: Bool)
    }

    private struct Scanner {
        let b: UnsafeBufferPointer<UInt8>
        let n: Int
        let cal: JSCalendar
        /// The current text, entity-decoded, as UTF-8.
        var text: [UInt8] = []

        // What `token(at:)` has already learnt. The expression whose
        // matches this finds (the one in `routeParse.js`'s `gpxTokenizer`
        // comment) tries each `<` against the rest of the text, so run as an
        // expression a file of unclosed `<!--` or `<a ` takes time quadratic
        // in its length (hours for a few MiB); the web's scanner and this
        // one find the same matches, and no search runs twice over the same
        // bytes for the same answer (09 §2.2.2).
        /// The last answer of each terminator's search: `find(term, from:)`.
        var cdataEnd = Found(), commentEnd = Found(), piEnd = Found(), declarationEnd = Found()
        /// The earliest position from which no `"` (`'`) follows.
        var noQuote = Int.max, noApostrophe = Int.max
        /// Positions a tag's attribute scan reached on its way to failing
        /// (a bit each): the scan from there fails whatever `<` it started at.
        var deadEnds: [UInt64] = []

        init(_ b: UnsafeBufferPointer<UInt8>, cal: JSCalendar) {
            self.b = b
            self.n = b.count
            self.cal = cal
        }

        // MARK: Bytes and characters

        /// The scalar starting at `p` and its length in bytes (the text is valid UTF-8).
        func scalar(at p: Int) -> (Unicode.Scalar, Int) {
            let c0 = UInt32(b[p])
            if c0 < 0x80 { return (Unicode.Scalar(UInt8(c0)), 1) }
            let len = c0 < 0xE0 ? 2 : c0 < 0xF0 ? 3 : 4
            guard p + len <= n else { return ("\u{FFFD}", 1) }
            var v = c0 & (len == 2 ? 0x1F : len == 3 ? 0x0F : 0x07)
            for k in 1..<len { v = v << 6 | (UInt32(b[p + k]) & 0x3F) }
            return (Unicode.Scalar(v) ?? "\u{FFFD}", len)
        }

        /// The length of the JS white-space character at `p`, or 0.
        func whitespace(at p: Int, limit: Int) -> Int {
            guard p < limit else { return 0 }
            let c = b[p]
            if c < 0x80 { return c == 0x20 || (c >= 0x09 && c <= 0x0D) ? 1 : 0 }
            let (s, len) = scalar(at: p)
            return JSText.isWhitespace(s) && p + len <= limit ? len : 0
        }

        /// Is the character ending just before `p` (and starting at or after `lower`) JS white space?
        func whitespace(before p: Int, lower: Int) -> Bool {
            var q = p - 1
            guard q >= lower else { return false }
            while q > lower && b[q] & 0xC0 == 0x80 { q -= 1 }
            let (s, len) = scalar(at: q)
            return q + len == p && JSText.isWhitespace(s)
        }

        func has(_ ascii: StaticString, at p: Int) -> Bool {
            let count = ascii.utf8CodeUnitCount
            guard p + count <= n else { return false }
            let s = ascii.utf8Start
            for k in 0..<count where b[p + k] != s[k] { return false }
            return true
        }

        /// The first `ascii` starting at or after `from`.
        func find(_ ascii: StaticString, from: Int) -> Int? {
            var p = from
            let first = ascii.utf8Start[0]
            while p < n {
                if b[p] == first && has(ascii, at: p) { return p }
                p += 1
            }
            return nil
        }

        func find(_ byte: UInt8, from: Int, limit: Int) -> Int? {
            var p = from
            while p < limit {
                if b[p] == byte { return p }
                p += 1
            }
            return nil
        }

        /// A search's answer from `from`: the first match at or after it
        /// (nil: none), which is also the answer from anywhere up to it.
        struct Found {
            var from = Int.max
            var at: Int?

            /// Whether `at` is also the answer from `p`.
            func holds(from p: Int) -> Bool { p >= from && (at.map { $0 >= p } ?? true) }
        }

        /// `find(ascii, from:)` through `memo`.
        func find(_ ascii: StaticString, from p: Int, memo: inout Found) -> Int? {
            if memo.holds(from: p) { return memo.at }
            let at = find(ascii, from: p)
            memo = Found(from: p, at: at)
            return at
        }

        static func isNameStart(_ c: UInt8) -> Bool {
            (c >= 0x41 && c <= 0x5A) || (c >= 0x61 && c <= 0x7A) || c == 0x5F
        }

        /// `[\w.:-]`.
        static func isNameChar(_ c: UInt8) -> Bool {
            isNameStart(c) || (c >= 0x30 && c <= 0x39) || c == 0x2E || c == 0x3A || c == 0x2D
        }

        /// `[\w.-]`.
        static func isPrefixChar(_ c: UInt8) -> Bool {
            isNameStart(c) || (c >= 0x30 && c <= 0x39) || c == 0x2E || c == 0x2D
        }

        // MARK: Detection

        /// `/<(?:[\w.-]+:)?gpx[\s>/]/` anywhere in the text.
        func looksLikeGpx() -> Bool {
            var i = 0
            while let at = find(lt, from: i, limit: n) {
                if gpxEnd(at + 1) { return true }
                var p = at + 1
                while p < n && Scanner.isPrefixChar(b[p]) { p += 1 }
                if p > at + 1, p < n, b[p] == colon, gpxEnd(p + 1) { return true }
                i = at + 1
            }
            return false
        }

        /// `gpx` at `p`, then white space, `>` or `/`.
        func gpxEnd(_ p: Int) -> Bool {
            guard has("gpx", at: p), p + 3 < n else { return false }
            let c = b[p + 3]
            return c == gt || c == slash || whitespace(at: p + 3, limit: n) > 0
        }

        // MARK: The tokenizer

        /// The match at the `<` at `i` (2.2.2's five forms, in order), and where it ends; nil: it stays text.
        /// Called at increasing `i`, so each terminator's search starts at
        /// or after the last one's.
        mutating func token(at i: Int) -> (Token, Int)? {
            if has("<![CDATA[", at: i), let close = find("]]>", from: i + 9, memo: &cdataEnd) {
                return (.cdata((i + 9)..<close), close + 3)
            }
            if has("<!--", at: i), let close = find("-->", from: i + 4, memo: &commentEnd) { return (.skip, close + 3) }
            if has("<?", at: i), let close = find("?>", from: i + 2, memo: &piEnd) { return (.skip, close + 2) }
            if has("<!", at: i) {
                if let close = find(">", from: i + 2, memo: &declarationEnd) { return (.skip, close + 1) }
                return nil
            }
            var p = i + 1
            var closing = false
            if p < n && b[p] == slash {
                closing = true
                p += 1
            }
            guard p < n, Scanner.isNameStart(b[p]) else { return nil }
            let nameStart = p
            p += 1
            while p < n && Scanner.isNameChar(b[p]) { p += 1 }
            let name = nameStart..<p
            let attrsStart = p
            // The attributes up to the first `>` outside quotes. Where the
            // scan goes from a position depends on that position alone, so
            // a scan reaching one an earlier scan failed from fails too.
            while p < n {
                if isDeadEnd(p) { return deadEnd(from: attrsStart) }
                let c = b[p]
                if c == gt {
                    return (.tag(closing: closing, name: name, attrs: attrsStart..<p, selfClosing: false), p + 1)
                }
                if c == slash && p + 1 < n && b[p + 1] == gt {
                    return (.tag(closing: closing, name: name, attrs: attrsStart..<p, selfClosing: true), p + 2)
                }
                if c == quote || c == apostrophe {
                    guard let close = findQuote(c, from: p + 1) else { return deadEnd(from: attrsStart) }
                    p = close + 1
                } else {
                    p += 1
                }
            }
            return deadEnd(from: attrsStart)
        }

        func isDeadEnd(_ p: Int) -> Bool { !deadEnds.isEmpty && deadEnds[p >> 6] & (1 << UInt64(p & 63)) != 0 }

        /// A failed attribute scan, gone over again to remember its positions:
        /// a list of them as it goes would be eight bytes for each of the
        /// file's, and most scans don't fail.
        mutating func deadEnd(from start: Int) -> (Token, Int)? {
            if deadEnds.isEmpty { deadEnds = Array(repeating: 0, count: (n + 63) >> 6) }
            var p = start
            while p < n, !isDeadEnd(p) {
                deadEnds[p >> 6] |= 1 << UInt64(p & 63)
                let c = b[p]
                guard c == quote || c == apostrophe else {
                    p += 1
                    continue
                }
                guard let close = findQuote(c, from: p + 1) else { break }
                p = close + 1
            }
            return nil
        }

        /// The next `"` or `'` at or after `p`; none is remembered.
        mutating func findQuote(_ c: UInt8, from p: Int) -> Int? {
            if p >= (c == quote ? noQuote : noApostrophe) { return nil }
            if let at = find(c, from: p, limit: n) { return at }
            if c == quote { noQuote = p } else { noApostrophe = p }
            return nil
        }

        /// The local name (after the last `:`), ASCII-lowercased.
        func localName(_ r: Range<Int>) -> String {
            var from = r.lowerBound
            for p in r where b[p] == colon { from = p + 1 }
            var out = [UInt8]()
            out.reserveCapacity(r.upperBound - from)
            for p in from..<r.upperBound {
                let c = b[p]
                out.append(c >= 0x41 && c <= 0x5A ? c + 0x20 : c)
            }
            return String(decoding: out, as: UTF8.self)
        }

        // MARK: Text

        /// `decodeEntities` of `r`, appended to the current text.
        mutating func appendDecoded(_ r: Range<Int>) {
            var run = r.lowerBound
            var p = r.lowerBound
            while p < r.upperBound {
                guard b[p] == amp, let found = entity(at: p, limit: r.upperBound) else {
                    p += 1
                    continue
                }
                let (decoded, end) = found
                if let v = decoded {
                    text.append(contentsOf: UnsafeBufferPointer(rebasing: b[run..<p]))
                    if v < 0x80 {
                        text.append(UInt8(v))
                    } else if v < 0x800 {
                        text.append(contentsOf: [UInt8(0xC0 | v >> 6), UInt8(0x80 | v & 0x3F)])
                    } else if v < 0x10000 {
                        // A surrogate too (ED A0 80 to ED BF BF), as a JS string holds one: value() pairs them.
                        text.append(contentsOf: [UInt8(0xE0 | v >> 12), UInt8(0x80 | v >> 6 & 0x3F), UInt8(0x80 | v & 0x3F)])
                    } else {
                        text.append(contentsOf: [UInt8(0xF0 | v >> 18), UInt8(0x80 | v >> 12 & 0x3F),
                                                 UInt8(0x80 | v >> 6 & 0x3F), UInt8(0x80 | v & 0x3F)])
                    }
                    run = end
                }
                p = end
            }
            text.append(contentsOf: UnsafeBufferPointer(rebasing: b[run..<r.upperBound]))
        }

        /// An entity at the `&` at `p`: `&#x…;`, `&#…;` or `&letters;`, any
        /// case. The code point it stands for (nil: it stays as written) and
        /// its end; nil when nothing matches there.
        func entity(at p: Int, limit: Int) -> (UInt32?, Int)? {
            var q = p + 1
            guard q < limit else { return nil }
            if b[q] == hash {
                q += 1
                let hex = q < limit && (b[q] == UInt8(ascii: "x") || b[q] == UInt8(ascii: "X"))
                if hex {
                    let digitsStart = q + 1
                    var e = digitsStart
                    while e < limit && Scanner.hexValue(b[e]) != nil { e += 1 }
                    if e > digitsStart, e < limit, b[e] == semicolon {
                        return (Scanner.codePoint(digitsStart..<e, radix: 16, in: b), e + 1)
                    }
                }
                var e = q
                while e < limit && b[e] >= 0x30 && b[e] <= 0x39 { e += 1 }
                if e > q, e < limit, b[e] == semicolon {
                    return (Scanner.codePoint(q..<e, radix: 10, in: b), e + 1)
                }
                return nil
            }
            var e = q
            while e < limit && (Scanner.isNameStart(b[e]) && b[e] != 0x5F) { e += 1 }
            guard e > q, e < limit, b[e] == semicolon else { return nil }
            var word = [UInt8]()
            for k in q..<e { word.append(b[k] | 0x20) }
            return (entities[String(decoding: word, as: UTF8.self)]?.value, e + 1)
        }

        static func hexValue(_ c: UInt8) -> UInt32? {
            switch c {
            case 0x30...0x39: UInt32(c - 0x30)
            case 0x41...0x46: UInt32(c - 0x41 + 10)
            case 0x61...0x66: UInt32(c - 0x61 + 10)
            default: nil
            }
        }

        /// The code point of the digits when `> 0` and `<= 0x10FFFF` (a
        /// surrogate included); nil otherwise.
        static func codePoint(_ r: Range<Int>, radix: UInt32, in b: UnsafeBufferPointer<UInt8>) -> UInt32? {
            var v: UInt32 = 0
            for p in r {
                v = v * radix + (hexValue(b[p]) ?? 0)
                if v > 0x10FFFF { return nil }
            }
            return v == 0 ? nil : v
        }

        /// The current text, trimmed (`JSText.trim`). Surrogates from
        /// entities join as a JS string's code units do: a high one right
        /// before a low one is their character (`&#xD83D;&#xDE00;` is 😀); a
        /// lone one, which a JS string can hold, is U+FFFD.
        func value() -> String {
            var surrogates = false
            for k in text.indices.dropLast() where text[k] == 0xED && text[k + 1] >= 0xA0 {
                surrogates = true
                break
            }
            guard surrogates else { return JSText.trim(String(decoding: text, as: UTF8.self)) }
            var units: [UInt16] = []
            units.reserveCapacity(text.count)
            var k = 0
            while k < text.count {
                let c0 = UInt32(text[k])
                let len = c0 < 0x80 ? 1 : c0 < 0xE0 ? 2 : c0 < 0xF0 ? 3 : 4
                var v = len == 1 ? c0 : c0 & (len == 2 ? 0x1F : len == 3 ? 0x0F : 0x07)
                for j in 1..<len where k + j < text.count { v = v << 6 | (UInt32(text[k + j]) & 0x3F) }
                if v >= 0x10000 {
                    units.append(UInt16(0xD800 + ((v - 0x10000) >> 10)))
                    units.append(UInt16(0xDC00 + ((v - 0x10000) & 0x3FF)))
                } else {
                    units.append(UInt16(v))
                }
                k += len
            }
            return JSText.trim(String(decoding: units, as: UTF16.self))
        }

        // MARK: Attributes and values

        /// `attrOf`: the raw value of the first `name="…"` or `name='…'` in
        /// `attrs` whose name starts the text or follows white space.
        func attribute(_ name: StaticString, in attrs: Range<Int>) -> Range<Int>? {
            let count = name.utf8CodeUnitCount
            var s = attrs.lowerBound
            while s + count <= attrs.upperBound {
                if has(name, at: s), s == attrs.lowerBound || whitespace(before: s, lower: attrs.lowerBound) {
                    var p = skipWhitespace(s + count, limit: attrs.upperBound)
                    if p < attrs.upperBound && b[p] == equals {
                        p = skipWhitespace(p + 1, limit: attrs.upperBound)
                        if p < attrs.upperBound, b[p] == quote || b[p] == apostrophe,
                           let close = find(b[p], from: p + 1, limit: attrs.upperBound) {
                            return (p + 1)..<close
                        }
                    }
                }
                s += 1
            }
            return nil
        }

        /// `\s*`: past any JS white space from `p`.
        func skipWhitespace(_ p: Int, limit: Int) -> Int {
            var p = p
            while case let w = whitespace(at: p, limit: limit), w > 0 { p += w }
            return p
        }

        /// `numOf`: trimmed, `Number(t)` when finite; nil for none or blank.
        static func number(_ s: String?) -> Double? {
            guard let s else { return nil }
            let t = JSText.trim(s)
            if t.isEmpty { return nil }
            let v = jsNumber(string: t)
            return v.isFinite ? v : nil
        }

        /// `timeOf`: trimmed, `Date.parse` (C-116's `.gpx` forms) when finite.
        func time(_ s: String) -> Double? {
            let t = JSText.trim(s)
            if t.isEmpty { return nil }
            return JSDate.parseMs(t, cal: cal, forms: .gpx)
        }

        func string(_ r: Range<Int>) -> String {
            String(decoding: UnsafeBufferPointer(rebasing: b[r]), as: UTF8.self)
        }

        // MARK: Reading

        mutating func run() throws(FileProblem) -> ParsedWorkoutFile {
            guard looksLikeGpx() else { throw .unknown }
            var stack: [String] = []
            var last = 0
            var fileName: String?
            var fileTime: Double?
            var tracks: [Track] = []
            var routes: [Track] = []
            var cur: Track?
            var pt: TrackPoint?
            var i = 0
            func endPoint() {
                if let p = pt, cur != nil, let lat = p.lat, let lon = p.lon,
                   WorkoutRoute.realPos(GeoPoint(lat: lat, lon: lon)) {
                    cur!.points.append(p)
                }
                pt = nil
            }
            while let at = find(lt, from: i, limit: n) {
                guard let found = token(at: at) else {
                    i = at + 1
                    continue
                }
                let (tok, end) = found
                if at > last { appendDecoded(last..<at) }
                last = end
                i = end
                switch tok {
                case .cdata(let r):
                    text.append(contentsOf: UnsafeBufferPointer(rebasing: b[r]))
                case .skip:
                    break
                case let .tag(closing, nameRange, attrs, selfClosing):
                    let name = localName(nameRange)
                    if !closing {
                        let parent = stack.last
                        if name == "trk" || name == "rte" {
                            cur = Track(kind: name, seg: name == "rte" ? 0 : -1)
                        } else if name == "trkseg", cur != nil {
                            cur!.seg += 1
                        } else if (name == "trkpt" && parent == "trkseg") || (name == "rtept" && parent == "rte") {
                            let lat = Scanner.number(attribute("lat", in: attrs).map { string($0) })
                            let lon = Scanner.number(attribute("lon", in: attrs).map { string($0) })
                            pt = TrackPoint(lat: lat, lon: lon, seg: cur.map { max(0, $0.seg) } ?? 0)
                            if selfClosing { endPoint() }
                        }
                        if !selfClosing {
                            stack.append(name)
                        } else if name == "trk" || name == "rte" {
                            cur = nil
                        }
                        text.removeAll(keepingCapacity: true)
                        continue
                    }
                    guard let top = stack.last, top == name else { throw .damaged }
                    stack.removeLast()
                    let parent = stack.last
                    defer { text.removeAll(keepingCapacity: true) }
                    if pt != nil {
                        switch name {
                        case "ele": pt!.ele = Scanner.number(value())
                        case "time": pt!.t = time(value())
                        case "hr", "heartrate": pt!.hr = Scanner.number(value())
                        case "cad", "cadence": pt!.cad = Scanner.number(value())
                        case "trkpt", "rtept": endPoint()
                        default: break
                        }
                        continue
                    }
                    if name == "time" && (parent == "metadata" || parent == "gpx") {
                        fileTime = time(value()) ?? fileTime
                    } else if name == "name" && parent == "metadata" {
                        let v = value()
                        if !v.isEmpty { fileName = v }
                    } else if let c = cur, name == "name", parent == c.kind {
                        let v = value()
                        cur!.name = v.isEmpty ? nil : v
                    } else if let c = cur, name == "type", parent == c.kind {
                        let v = value()
                        cur!.type = v.isEmpty ? nil : v
                    } else if let c = cur, name == "trk" || name == "rte" {
                        if name == "trk" { tracks.append(c) } else { routes.append(c) }
                        cur = nil
                    }
                }
            }
            if !stack.isEmpty { throw .damaged }
            let chosen = tracks.contains { !$0.points.isEmpty } ? tracks : routes
            let workouts = chosen.filter { !$0.points.isEmpty }.map { t in
                // In time order (an edited or merged file may hold the segments out of it).
                let points = WorkoutRoute.inTimeOrder(t.points)
                var first: Double?
                var last: Double?
                for p in points {
                    guard let t = p.t, t.isFinite else { continue }
                    if first == nil || t < first! { first = t }
                    if last == nil || t > last! { last = t }
                }
                let type = t.type.flatMap { WorkoutFile.allDigits($0) ? nil : $0 }
                return ParsedWorkout(
                    sport: WorkoutFile.sportFromFit(type.map(SourceValue.text)),
                    sourceSport: t.type.map(SourceValue.text), subSport: nil, name: t.name,
                    startedAt: first.flatMap { ISOTime.string(ms: $0) }, endedAt: last.flatMap { ISOTime.string(ms: $0) },
                    points: points, totals: nil, laps: [])
            }
            return ParsedWorkoutFile(format: .gpx, name: fileName, time: fileTime.flatMap { ISOTime.string(ms: $0) },
                                     workouts: workouts)
        }
    }
}
