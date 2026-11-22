import Foundation
import Testing
import TrackerKit

/// 01 §6.1, then every row of `js-ids-hash.json`.
@Suite struct SHA256Tests {
    private static func digest(of text: String) -> String {
        JSIdsFixture.hex(SHA256.hash(Array(text.utf8)))
    }

    @Test func vectors() {
        let rows: [(String, String)] = [
            ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
            ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
            (String(repeating: "a", count: 55), "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
            (String(repeating: "a", count: 56), "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a"),
            (String(repeating: "a", count: 64), "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb"),
            (String(repeating: "a", count: 1000), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"),
            ("at://did:plc:abc/to.atpota.tracker.number/3kabc|2026-10-20",
             "7ebbbbaa99dd049c300f2549af54a74070fac53f3fcbf0635b8d23a8ebdb31ca"),
            ("did:plc:me|did:plc:you", "2aa527c531c1a91a80ec207a526e7deb13febc5e8c8a405fa0aef8d7b7622be9"),
        ]
        for (input, want) in rows {
            #expect(Self.digest(of: input) == want, "SHA-256 of \(input.count) characters")
        }
    }

    @Test func digestIs32BytesAndLeavesItsInputAlone() {
        let message = [UInt8](repeating: 0x61, count: 200)
        let digest = SHA256.hash(message)
        #expect(digest.count == 32)
        #expect(SHA256.hash(message) == digest)
        #expect(SHA256.hash([]).count == 32)
    }

    // MARK: Against JS

    private struct Fixture: Decodable {
        var sha256: [Row]
        struct Row: Decodable { var b: String; var h: String }
    }

    /// Every message length from 0 to 130 bytes and the block edges past
    /// them, as WebCrypto hashes them.
    @Test func digestMatchesWebCrypto() throws {
        let fixture: Fixture = try JSIdsFixture.load("hash")
        var rows = Mismatches()
        var lengths = Set<Int>()
        for row in fixture.sha256 {
            let message = try JSIdsFixture.bytes(hex: row.b)
            lengths.insert(message.count)
            rows.check(JSIdsFixture.hex(SHA256.hash(message)), row.h, "SHA-256 of \(message.count) bytes \(row.b.prefix(16))…")
        }
        rows.report("SHA256.hash")
        // The fixture still covers both sides of each padding rule.
        #expect(lengths.isSuperset(of: Set(0...130)))
        #expect(lengths.contains(4097))
    }
}
