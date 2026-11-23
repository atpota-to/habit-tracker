// utils/richtext.js (06 §2.15, §3.10): what an `app.bsky.feed.post` is made
// of. The text, the facets that mark a mention, a link or a tag in it, the
// link card, and the count the composer shows.
//
// A facet's range is in UTF-8 bytes of the text, not characters and not JS
// string indices, so the text is built from segments and the bytes are
// counted as each one is added (06 fact 1). A post's length is counted in
// code points, which the JS calls graphemes (06 fact 2).

/// One piece of a post's text: plain, or carrying a feature. A feature that
/// is nil or `""` is none, as the JS reads a falsy one.
public enum RichSegment: Sendable, Hashable {
    case plain(String)
    /// `{ text, mention?: did, link?: uri, tag?: name }`.
    case rich(text: String, mention: String? = nil, link: String? = nil, tag: String? = nil)
}

/// One thing a facet says about its range.
public enum FacetFeature: Sendable, Hashable, Codable, JSONConvertible {
    case mention(did: String)
    case link(uri: String)
    case tag(String)

    static let mentionType = "app.bsky.richtext.facet#mention"
    static let linkType = "app.bsky.richtext.facet#link"
    static let tagType = "app.bsky.richtext.facet#tag"

    /// As the record holds it: `{"$type":"app.bsky.richtext.facet#mention","did":…}`,
    /// `{"$type":"…#link","uri":…}`, `{"$type":"…#tag","tag":…}`.
    public var json: JSONValue {
        switch self {
        case .mention(let did): ["$type": .string(Self.mentionType), "did": .string(did)]
        case .link(let uri): ["$type": .string(Self.linkType), "uri": .string(uri)]
        case .tag(let tag): ["$type": .string(Self.tagType), "tag": .string(tag)]
        }
    }

    /// nil for anything that is not one of the three features.
    public init?(json: JSONValue) {
        guard let object = json.objectValue, let type = object["$type"]?.stringValue else { return nil }
        if JSText.utf8Equal(type, Self.mentionType), let did = object["did"]?.stringValue {
            self = .mention(did: did)
        } else if JSText.utf8Equal(type, Self.linkType), let uri = object["uri"]?.stringValue {
            self = .link(uri: uri)
        } else if JSText.utf8Equal(type, Self.tagType), let tag = object["tag"]?.stringValue {
            self = .tag(tag)
        } else {
            return nil
        }
    }

    public init(from decoder: any Decoder) throws {
        self = try RichText.decoded(from: decoder, "a facet feature")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// A range of the text, in UTF-8 bytes, and what it is. `byteEnd` is one
/// past the last byte.
public struct Facet: Sendable, Hashable, Codable, JSONConvertible {
    public var byteStart: Int
    public var byteEnd: Int
    public var features: [FacetFeature]

    public init(byteStart: Int, byteEnd: Int, features: [FacetFeature]) {
        self.byteStart = byteStart
        self.byteEnd = byteEnd
        self.features = features
    }

    /// As the record holds it: `{"index":{"byteStart":…,"byteEnd":…},"features":[…]}`.
    public var json: JSONValue {
        ["index": ["byteStart": .int(byteStart), "byteEnd": .int(byteEnd)], "features": features.json]
    }

    /// nil unless the range is there and every feature is one of the three.
    public init?(json: JSONValue) {
        guard let object = json.objectValue, let index = object["index"]?.objectValue,
              let start = index["byteStart"]?.intValue, let end = index["byteEnd"]?.intValue,
              let list = object["features"]?.arrayValue
        else { return nil }
        var features: [FacetFeature] = []
        for item in list {
            guard let feature = FacetFeature(json: item) else { return nil }
            features.append(feature)
        }
        self.init(byteStart: start, byteEnd: end, features: features)
    }

    public init(from decoder: any Decoder) throws {
        self = try RichText.decoded(from: decoder, "a facet")
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// buildRichText's answer. `facets` is nil where the JS leaves the key out:
/// a post with no facet has no `facets` key.
public struct RichTextResult: Sendable, Hashable {
    public var text: String
    public var facets: [Facet]?

    public init(text: String, facets: [Facet]? = nil) {
        self.text = text
        self.facets = facets
    }
}

/// A link card (`app.bsky.embed.external`). The card is whole inside the
/// record: `thumb` is the card's picture, uploaded first.
public struct ExternalEmbed: Sendable, Hashable, Codable {
    static let type = "app.bsky.embed.external"

    public var uri: String
    public var title: String
    public var description: String
    public var thumb: BlobRef?

    public init(uri: String, title: String, description: String, thumb: BlobRef? = nil) {
        self.uri = uri
        self.title = title
        self.description = description
        self.thumb = thumb
    }

    /// As the record holds it:
    /// `{"$type":"app.bsky.embed.external","external":{uri,title,description,thumb?}}`.
    public var json: JSONObject {
        var external: JSONObject = ["uri": .string(uri), "title": .string(title), "description": .string(description)]
        if let thumb { external["thumb"] = thumb.json }
        return ["$type": .string(Self.type), "external": .object(external)]
    }

    /// The embed a record holds, or nil when it has no `external.uri`. A
    /// missing title or description is `""`.
    public init?(json: JSONObject) {
        guard let external = json["external"]?.objectValue, let uri = external["uri"]?.stringValue else { return nil }
        self.init(uri: uri, title: external["title"]?.stringValue ?? "",
                  description: external["description"]?.stringValue ?? "",
                  thumb: external["thumb"].flatMap { BlobRef(json: $0) })
    }

    /// Coded as the record holds it, the same object as `json`.
    public init(from decoder: any Decoder) throws {
        let object = try decoder.singleValueContainer().decode(JSONObject.self)
        guard let embed = ExternalEmbed(json: object) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not a link card"))
        }
        self = embed
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(json)
    }
}

/// How much of a post is used: `used` and `max` in code points, `left`
/// never below 0.
public struct PostBudget: Sendable, Hashable {
    public var used: Int
    public var left: Int
    public var max: Int

    public init(used: Int, left: Int, max: Int) {
        self.used = used
        self.left = left
        self.max = max
    }
}

public enum RichText {
    /// `POST_MAX_GRAPHEMES`: Bluesky's limit for a post.
    public static let postMaxGraphemes = 300

    /// utf8Len: the UTF-8 byte length, which a facet's range is measured in.
    /// nil is 0.
    public static func utf8Len(_ s: String?) -> Int {
        JSText.utf8Count(s ?? "")
    }

    /// buildRichText: the segments joined, with one facet over the bytes of
    /// each segment that carries a feature.
    ///
    /// A nil segment and one with no text are passed over and make no
    /// facet. A segment's features keep the order mention, link, tag. A tag
    /// loses one leading `#`.
    public static func buildRichText(_ segments: [RichSegment?]) -> RichTextResult {
        var text = ""
        var byte = 0
        var facets: [Facet] = []
        for segment in segments {
            let chunk: String
            var mention: String?
            var link: String?
            var tag: String?
            switch segment {
            case nil: continue
            case .plain(let plain)?: chunk = plain
            case .rich(let rich, let did, let uri, let name)?:
                chunk = rich
                mention = did
                link = uri
                tag = name
            }
            if chunk.isEmpty { continue }
            let start = byte
            text += chunk
            byte += JSText.utf8Count(chunk)
            var features: [FacetFeature] = []
            if let mention, !mention.isEmpty { features.append(.mention(did: mention)) }
            if let link, !link.isEmpty { features.append(.link(uri: link)) }
            if let tag, !tag.isEmpty { features.append(.tag(withoutLeading(UInt8(ascii: "#"), tag))) }
            if !features.isEmpty { facets.append(Facet(byteStart: start, byteEnd: byte, features: features)) }
        }
        return RichTextResult(text: text, facets: facets.isEmpty ? nil : facets)
    }

    /// externalEmbed: a link card, or nil when there is no address.
    ///
    /// The title is cut at 300 UTF-16 units and the description at 1000.
    /// Where a cut falls inside a surrogate pair the JS keeps the first
    /// half; here it is dropped (06 §2.0.1).
    public static func externalEmbed(uri: String?, title: String?, description: String?, image: BlobRef? = nil) -> ExternalEmbed? {
        guard let uri, !uri.isEmpty else { return nil }
        return ExternalEmbed(uri: uri, title: JSText.utf16Prefix(title ?? "", 300),
                             description: JSText.utf16Prefix(description ?? "", 1000), thumb: image)
    }

    /// clampPostText: the text cut to `max` code points, at a word where
    /// there is one, ending in `…`. Text that fits comes back as it is.
    ///
    /// The count and the cut are in code points. The last space is then
    /// looked for by UTF-16 offset and compared with `max * 0.6`, as the JS
    /// does: emoji count two units each, so a text of emoji is cut at a
    /// space that a count of code points would call too early (06 fact 2).
    ///
    /// Any `max` is answered as the JS answers it, below 1 too. One corner
    /// is the JS's less a unit: with a `max` of -2 or less and no space in
    /// the cut, the JS takes one more UTF-16 unit off the end, which can be
    /// the second half of a pair. It keeps the first half, and that half
    /// stops the trim of what stands before it. A Swift `String` cannot
    /// hold the half, so it alone is left out (06 §2.0.1).
    public static func clampPostText(_ text: String?, max: Int = 300) -> String {
        let s = text ?? ""
        guard JSText.scalars(s).count > max else { return s }
        // `slice(0, max - 1)`. Nothing is left either way at Int.min.
        let cut = JSText.scalarPrefix(s, max > .min ? max - 1 : max)
        let lastSpace = JSText.utf16LastIndex(of: " ", in: cut)
        guard Double(lastSpace) > Double(max) * 0.6 else { return JSText.trimEnd(cut) + "\u{2026}" }
        // `cut.slice(0, lastSpace)`. A space is never half a pair, so the
        // slice ends inside one only when it is slice(0, -1).
        let units = Array(cut.utf16)
        let kept = units.prefix(lastSpace < 0 ? Swift.max(units.count + lastSpace, 0) : lastSpace)
        if let last = kept.last, UTF16.isLeadSurrogate(last) {
            // The half is no whitespace: trimEnd takes nothing off before it.
            return String(decoding: kept.dropLast(), as: UTF16.self) + "\u{2026}"
        }
        return JSText.trimEnd(String(decoding: kept, as: UTF16.self)) + "\u{2026}"
    }

    /// postBudget: what the message and the mention line use of a post.
    ///
    /// The message counts in code points. Each mention counts its handle in
    /// UTF-16 units and two more (the `@` and a space), a mention with no
    /// handle counting the two, and a line with any mention counts two more
    /// for the line break. That is one more than the line holds, since the
    /// last handle has no space after it; the JS counts it so, and so does
    /// the post service when it makes room.
    public static func postBudget(_ message: String?, mentionHandles: [String?], max: Int = postMaxGraphemes) -> PostBudget {
        let line = mentionHandles.reduce(0) { $0 + JSText.utf16Count($1 ?? "") + 2 }
        let used = JSText.scalars(message ?? "").count + (mentionHandles.isEmpty ? 0 : line + 2)
        return PostBudget(used: used, left: max > used ? max - used : 0, max: max)
    }

    /// hostOf: the host of a link (`bsky.app`, `example.test:8080`), or the
    /// input itself when it is not a URL.
    ///
    /// It is `new URL(uri).host`: the host lowercased, with the port when
    /// it is not the scheme's own, and `""` for an address that has no host
    /// (`mailto:x@y`). The address is read as the URL standard reads it
    /// (`WebURL`), not as Foundation does, so the answer is the browser's
    /// for any host in ASCII. One difference is kept: a host that is not
    /// ASCII comes back lowercased as it was written (`bücher.de`), where a
    /// browser gives its `xn--` form (06 §2.15).
    public static func hostOf(_ uri: String) -> String {
        guard let url = WebURL.absolute(uri) else { return uri }
        return url.port.map { "\(url.host):\($0)" } ?? url.host
    }

    /// `s.replace(/^X/, '')` for one ASCII character: `s` without it when
    /// it is the first code unit. An accent typed after it does not hide it.
    static func withoutLeading(_ ascii: UInt8, _ s: String) -> String {
        s.utf8.first == ascii ? String(s.unicodeScalars.dropFirst()) : s
    }

    /// The value a coder holds, read through its JSON form.
    fileprivate static func decoded<T: JSONConvertible>(from decoder: any Decoder, _ what: String) throws -> T {
        let json = try decoder.singleValueContainer().decode(JSONValue.self)
        guard let value = T(json: json) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "not \(what)"))
        }
        return value
    }
}
