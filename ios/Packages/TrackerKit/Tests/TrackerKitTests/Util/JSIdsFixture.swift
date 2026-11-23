import Foundation
import Testing
import TrackerKit

/// Reads the `js-ids-*.json` fixtures: cases and what the web's own tid.js,
/// scale.js, spaceUri.js and checkin.js answered for them, written by
/// `ios/Tools/trackerkit-data/ids.mjs` (Fixtures/README.md). Not a suite;
/// the suites beside it run every row, with `Mismatches` and the double
/// spelling of `JSCoreFixture`.
enum JSIdsFixture {
    static func load<T: Decodable>(_ name: String, as type: T.Type = T.self) throws -> T {
        try JSCoreFixture.load("js-ids-\(name)")
    }

    /// Bytes as the fixtures spell them: two lowercase hex digits each.
    static func hex(_ bytes: [UInt8]) -> String {
        let digits = Array("0123456789abcdef".utf8)
        var out = [UInt8]()
        out.reserveCapacity(bytes.count * 2)
        for byte in bytes {
            out.append(digits[Int(byte >> 4)])
            out.append(digits[Int(byte & 15)])
        }
        return String(decoding: out, as: UTF8.self)
    }

    static func bytes(hex: String) throws -> [UInt8] {
        let digits = Array(hex.utf8)
        try #require(digits.count % 2 == 0, "\(hex) is not whole bytes")
        var out = [UInt8]()
        out.reserveCapacity(digits.count / 2)
        for i in stride(from: 0, to: digits.count, by: 2) {
            let pair = String(decoding: digits[i...(i + 1)], as: UTF8.self)
            out.append(try #require(UInt8(pair, radix: 16), "\(pair) is not a hex byte"))
        }
        return out
    }

    /// `^[<alphabet>]{13}$`: what every worked-out key and every TID is.
    static func isKey(_ key: String, alphabet: String) -> Bool {
        let allowed = Set(alphabet.utf8)
        return key.utf8.count == 13 && key.utf8.allSatisfy(allowed.contains)
    }
}
