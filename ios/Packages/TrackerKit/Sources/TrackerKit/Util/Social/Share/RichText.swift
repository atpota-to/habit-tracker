// Bluesky rich text (docs/ios/port/06-utils-social.md §2.15, §3.10;
// `src/utils/richtext.js`): a post's words with their facets, its link card
// and its length. A facet's range counts UTF-8 bytes, so the text is built
// from typed segments and the bytes are added up along the way.

import Foundation

/// One piece of a post: plain words, or words that mention someone, link
/// somewhere or carry a tag.
public enum RichSegment: Sendable, Hashable {
    case plain(String)
    case rich(text: String, mention: String? = nil, link: String? = nil, tag: String? = nil)
}

/// What a facet's words do, as `app.bsky.richtext.facet` stores it.
public enum FacetFeature: Sendable, Hashable, Codable {
    case mention(did: String), link(uri: String), tag(String)

    static let lexType = "app.bsky.richtext.facet"

    /// `{ $type, did | uri | tag }`.
    public var json: JSONObject {
        switch self {
        case .mention(let did): ["$type": .string("\(Self.lexType)#mention"), "did": .string(did)]
        case .link(let uri): ["$type": .string("\(Self.lexType)#link"), "uri": .string(uri)]
        case .tag(let tag): ["$type": .string("\(Self.lexType)#tag"), "tag": .string(tag)]
        }
    }

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        switch (object["$type"]?.stringValue, object["did"]?.stringValue, object["uri"]?.stringValue,
                object["tag"]?.stringValue) {
        case ("\(Self.lexType)#mention", let did?, _, _): self = .mention(did: did)
        case ("\(Self.lexType)#link", _, let uri?, _): self = .link(uri: uri)
        case ("\(Self.lexType)#tag", _, _, let tag?): self = .tag(tag)
        default:
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: decoder.codingPath, debugDescription: "FacetFeature: not a mention, a link or a tag"))
        }
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}

/// `{ index: { byteStart, byteEnd }, features }`: bytes of the text's UTF-8,
/// the end not included.
public struct Facet: Sendable, Hashable, Codable {
    public var byteStart: Int
    public var byteEnd: Int
    public var features: [FacetFeature]

    public init(byteStart: Int, byteEnd: Int, features: [FacetFeature]) {
        self.byteStart = byteStart
        self.byteEnd = byteEnd
        self.features = features
    }

    public var json: JSONObject {
        ["index": ["byteStart": .int(byteStart), "byteEnd": .int(byteEnd)],
         "features": .array(features.map { .object($0.json) })]
    }

    private enum CodingKeys: String, CodingKey { case index, features }
    private struct Index: Codable { var byteStart: Int, byteEnd: Int }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let index = try c.decode(Index.self, forKey: .index)
        self.init(byteStart: index.byteStart, byteEnd: index.byteEnd,
                  features: try c.decode([FacetFeature].self, forKey: .features))
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}

/// A post's `text` and `facets`; nil facets is no `facets` key.
public struct RichTextResult: Sendable, Hashable {
    public var text: String
    public var facets: [Facet]?

    public init(text: String, facets: [Facet]? = nil) {
        self.text = text
        self.facets = facets
    }
}

/// How much of a post's length is taken. `left` never goes below 0.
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

/// `app.bsky.embed.external`: a card for `uri`. Its JSON, coded or `json`, is
/// the embed as a post stores it.
public struct ExternalEmbed: Sendable, Hashable, Codable {
    public static let lexType = "app.bsky.embed.external"

    public var uri: String
    public var title: String
    public var description: String
    /// The card's picture, uploaded.
    public var thumb: BlobRef?

    public init(uri: String, title: String, description: String, thumb: BlobRef? = nil) {
        self.uri = uri
        self.title = title
        self.description = description
        self.thumb = thumb
    }

    /// `{ $type, external: { uri, title, description, thumb? } }`.
    public var json: JSONObject {
        var external: JSONObject = ["uri": .string(uri), "title": .string(title), "description": .string(description)]
        if let thumb { external["thumb"] = thumb.json }
        return ["$type": .string(Self.lexType), "external": .object(external)]
    }

    public init(from decoder: any Decoder) throws {
        let object = try JSONObject(from: decoder)
        guard let external = object["external"]?.objectValue, let uri = external["uri"]?.stringValue else {
            throw DecodingError.dataCorrupted(DecodingError.Context(
                codingPath: decoder.codingPath, debugDescription: "ExternalEmbed: no `external.uri`"))
        }
        self.init(uri: uri, title: external["title"]?.stringValue ?? "",
                  description: external["description"]?.stringValue ?? "",
                  thumb: external["thumb"].flatMap(BlobRef.init(json:)))
    }

    public func encode(to encoder: any Encoder) throws {
        try json.encode(to: encoder)
    }
}

public enum RichText {
    /// Bluesky's post limit. The app counts code points, never fewer than the
    /// graphemes Bluesky counts.
    public static let postMaxGraphemes = 300

    /// The bytes `s` takes in a facet's range.
    public static func utf8Len(_ s: String?) -> Int {
        JSText.utf8Count(s ?? "")
    }

    /// The text of the segments joined, with a facet over each one that
    /// mentions, links or tags (its features in that order). nil and empty
    /// segments add nothing.
    public static func buildRichText(_ segments: [RichSegment?]) -> RichTextResult {
        var text = ""
        var byte = 0
        var facets: [Facet] = []
        for case let segment? in segments {
            let chunk: String
            var features: [FacetFeature] = []
            switch segment {
            case .plain(let words):
                chunk = words
            case let .rich(words, mention, link, tag):
                chunk = words
                if let mention, !mention.isEmpty { features.append(.mention(did: mention)) }
                if let link, !link.isEmpty { features.append(.link(uri: link)) }
                if let tag, !tag.isEmpty { features.append(.tag(withoutLeading("#", tag))) }
            }
            if chunk.isEmpty { continue }
            let start = byte
            text += chunk
            byte += utf8Len(chunk)
            if !features.isEmpty { facets.append(Facet(byteStart: start, byteEnd: byte, features: features)) }
        }
        return RichTextResult(text: text, facets: facets.isEmpty ? nil : facets)
    }

    /// The link card for `uri`, its title cut to 300 and its description to
    /// 1000 UTF-16 units; nil without an address. `image` is the card's
    /// picture, already uploaded: a card without one still shows its words.
    public static func externalEmbed(uri: String?, title: String?, description: String?,
                                     image: BlobRef? = nil) -> ExternalEmbed? {
        guard let uri, !uri.isEmpty else { return nil }
        return ExternalEmbed(uri: uri, title: JSText.utf16Prefix(title ?? "", 300),
                             description: JSText.utf16Prefix(description ?? "", 1000), thumb: image)
    }

    /// `text` cut to `max` code points, the last an ellipsis: at the last space
    /// when that lies past 60 % of `max` (the space's place counted in UTF-16
    /// units, as the web counts it), else mid-word.
    public static func clampPostText(_ text: String?, max: Int = postMaxGraphemes) -> String {
        let s = text ?? ""
        if s.unicodeScalars.count <= max { return s }
        let cut = JSText.scalarPrefix(s, max - 1)
        let lastSpace = JSText.utf16LastIndex(of: " ", in: cut)
        return JSText.trimEnd(Double(lastSpace) > Double(max) * 0.6 ? JSText.utf16Prefix(cut, lastSpace) : cut) + "…"
    }

    /// The length of a composed post, in code points: the message plus the
    /// line of mentions added when it is sent (each handle, its `@` and a
    /// space, plus the blank line before them).
    public static func postBudget(_ message: String?, mentionHandles: [String?],
                                  max: Int = postMaxGraphemes) -> PostBudget {
        let mentions = mentionHandles.reduce(0) { $0 + JSText.utf16Count($1 ?? "") + 2 }
        let used = (message ?? "").unicodeScalars.count + (mentionHandles.isEmpty ? 0 : mentions + 2)
        return PostBudget(used: used, left: Swift.max(0, max - used), max: max)
    }

    /// The host of a link ("bsky.app", "localhost:3000"), "" for an address
    /// without one, or the text itself when it isn't an address.
    public static func hostOf(_ uri: String) -> String {
        WebAddress.host(uri) ?? uri
    }

    /// `s` without one leading `mark` (`replace(/^@/, '')`), an ASCII one.
    static func withoutLeading(_ mark: Unicode.Scalar, _ s: String) -> String {
        s.unicodeScalars.first == mark ? String(s.unicodeScalars.dropFirst()) : s
    }
}
