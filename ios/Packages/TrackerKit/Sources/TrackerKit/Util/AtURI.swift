// The address of a record in a public repo, `at://{did}/{collection}/{rkey}`
// (01 §3.4). The permissioned forms are `SpaceURI`.

/// trackerService.js#buildAtUri: the three parts joined, whatever they are.
public func buildAtUri(did: String, collection: String, rkey: String) -> String {
    "at://\(did)/\(collection)/\(rkey)"
}

/// The collection of a public record URI: the second of exactly three parts
/// after `at://`, none of them empty. nil for anything else.
///
/// It is the expression folders.js#collectionOf reads a URI with when the
/// URI is not a permissioned one, `/^at:\/\/[^/]+\/([^/]+)\/[^/]+$/`. Ask
/// `SpaceURI.isSpace` first, as that function does: on its own this reads
/// `at://a/space/b` as a record of the collection `space`.
///
/// It cuts at the bytes of `/`. Swift's `split` goes by character, and an
/// accent typed after a slash joins it.
public func collectionOfPublicUri(_ uri: String?) -> String? {
    guard let uri else { return nil }
    let scheme = "at://".utf8
    guard uri.utf8.starts(with: scheme) else { return nil }
    let parts = uri.utf8.dropFirst(scheme.count).split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
    guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
    return String(decoding: parts[1], as: UTF8.self)
}
