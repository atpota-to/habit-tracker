// RFC 4648 base32, lowercase, no padding (docs/ios/port/01-model.md §4.12,
// vectors §6.1; RFC 4648 §10 for the rows past them).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct Base32Tests {
    @Test func rfc4648() {
        let rows: [(String, String)] = [
            ("f", "my"), ("fo", "mzxq"), ("foobar", "mzxw6ytboi"),
            // RFC 4648 §10, lowercased and unpadded
            ("", ""), ("foo", "mzxw6"), ("foob", "mzxw6yq"), ("fooba", "mzxw6ytb"),
        ]
        for (input, want) in rows {
            #expect(Base32.encodeLower(Array(input.utf8)) == want, "\(input)")
        }
    }

    @Test func digests() {
        let rows: [(String, String)] = [
            ("", "4oymiquy7qobjgx36tejs35zeqt24qpemsnzgtfeswmrw6csxbkq"),
            ("abc", "xj4bnp4pahh6uqkbidpf3lrceoyagyndsylxvhfucd7wd4qacwwq"),
            ("at://did:plc:abc/to.atpota.tracker.number/3kabc|2026-10-20",
             "p253xkuz3ucjymapeve26vfhibypvrj7h7f7ay23rur2r263ghfa"),
        ]
        for (input, want) in rows {
            #expect(Base32.encodeLower(SHA256.hash(Array(input.utf8))) == want, "\(input)")
        }
    }

    @Test func lengthAndAlphabet() {
        for count in 0 ..< 40 {
            let out = Base32.encodeLower([UInt8](repeating: 0xff, count: count))
            #expect(out.utf8.count == (count * 8 + 4) / 5)
            #expect(out.utf8.allSatisfy { (0x61 ... 0x7a).contains($0) || (0x32 ... 0x37).contains($0) })
        }
        #expect(Base32.encodeLower([0xff]) == "74")
        #expect(Base32.encodeLower([0x00, 0x00]) == "aaaa")
    }
}
