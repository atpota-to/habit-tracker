import Foundation
import Testing
import TrackerKit

/// 01 §6.1, then every row of `js-ids-hash.json`'s `base32`.
@Suite struct Base32Tests {
    @Test func vectors() {
        #expect(Base32.encodeLower(Array("f".utf8)) == "my")
        #expect(Base32.encodeLower(Array("fo".utf8)) == "mzxq")
        #expect(Base32.encodeLower(Array("foobar".utf8)) == "mzxw6ytboi")
        #expect(Base32.encodeLower(SHA256.hash([])) == "4oymiquy7qobjgx36tejs35zeqt24qpemsnzgtfeswmrw6csxbkq")
        #expect(Base32.encodeLower(SHA256.hash(Array("abc".utf8))) == "xj4bnp4pahh6uqkbidpf3lrceoyagyndsylxvhfucd7wd4qacwwq")
        #expect(Base32.encodeLower(SHA256.hash(Array("at://did:plc:abc/to.atpota.tracker.number/3kabc|2026-10-20".utf8)))
            == "p253xkuz3ucjymapeve26vfhibypvrj7h7f7ay23rur2r263ghfa")
    }

    /// RFC 4648's own examples, in lowercase and without the padding.
    @Test func rfc4648() {
        let rows: [(String, String)] = [
            ("", ""), ("f", "my"), ("fo", "mzxq"), ("foo", "mzxw6"), ("foob", "mzxw6yq"), ("fooba", "mzxw6ytb"),
            ("foobar", "mzxw6ytboi"),
        ]
        for (input, want) in rows { #expect(Base32.encodeLower(Array(input.utf8)) == want, "base32 of \(input)") }
    }

    @Test func lengthAndAlphabet() {
        for count in 0...70 {
            let text = Base32.encodeLower([UInt8](repeating: 0xA5, count: count))
            #expect(text.utf8.count == (count * 8 + 4) / 5, "\(count) bytes")
            #expect(text.utf8.allSatisfy { Set("abcdefghijklmnopqrstuvwxyz234567".utf8).contains($0) })
        }
        #expect(Base32.encodeLower([0]) == "aa")
        #expect(Base32.encodeLower([0xFF]) == "74")
        #expect(Base32.encodeLower([0xFF, 0xFF, 0xFF, 0xFF, 0xFF]) == "77777777")
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var base32: [Row]
        struct Row: Decodable { var b: String; var s: String }
    }

    /// tid.js#base32FromBytes on every length from 0 to 40 bytes and on
    /// longer ones: its accumulator is never masked, this one's is.
    @Test func encodeMatchesTidJS() throws {
        let fixture: Fixture = try JSIdsFixture.load("hash")
        var rows = Mismatches()
        for row in fixture.base32 {
            let bytes = try JSIdsFixture.bytes(hex: row.b)
            rows.check(Base32.encodeLower(bytes), row.s, "base32 of \(bytes.count) bytes \(row.b.prefix(16))…")
        }
        rows.report("Base32.encodeLower")
    }
}
