// Public record URIs (docs/ios/port/01-model.md §1.3, §4.1; 03-services.md
// §2.8): `buildAtUri` of src/services/trackerService.js and the collection of
// a public URI (src/utils/folders.js `collectionOf`, its public branch). The
// space forms are Util/SpaceURI.swift.

import Foundation

/// JS `buildAtUri(did, collection, rkey)`: `at://{did}/{collection}/{rkey}`.
public func buildAtUri(did: String, collection: String, rkey: String) -> String {
    "at://\(did)/\(collection)/\(rkey)"
}

/// The collection of a public record URI, `/^at:\/\/[^/]+\/([^/]+)\/[^/]+$/`:
/// exactly three non-empty segments after `at://`. nil for anything else, a
/// space URI included (read that with `SpaceURI.parse(uri)?.collection`).
public func collectionOfPublicUri(_ uri: String?) -> String? {
    guard let uri else { return nil }
    let bytes = Substring(uri).utf8
    guard bytes.starts(with: "at://".utf8) else { return nil }
    let parts = bytes.dropFirst(5).split(separator: UInt8(ascii: "/"), omittingEmptySubsequences: false)
    guard parts.count == 3, parts.allSatisfy({ !$0.isEmpty }) else { return nil }
    return String(decoding: parts[1], as: UTF8.self)
}
