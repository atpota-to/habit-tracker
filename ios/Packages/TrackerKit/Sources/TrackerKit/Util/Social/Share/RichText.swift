// The link card a post carries (docs/ios/port/06-utils-social.md §2.15,
// §3.10; `src/utils/richtext.js`), as `SharePayload` holds it.

import Foundation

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
