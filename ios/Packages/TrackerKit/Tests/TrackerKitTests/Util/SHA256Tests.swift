// SHA-256 (docs/ios/port/01-model.md §4.12, vectors §6.1). The rows marked
// Node were computed with node:crypto (Node 22).

import Foundation
import Testing
@testable import TrackerKit

@Suite struct SHA256Tests {
    static func hex(_ bytes: [UInt8]) -> String {
        bytes.map { ($0 < 16 ? "0" : "") + String($0, radix: 16) }.joined()
    }

    static let rows: [(String, String)] = [
        ("", "e3b0c44298fc1c149afbf4c8996fb92427ae41e4649b934ca495991b7852b855"),
        ("abc", "ba7816bf8f01cfea414140de5dae2223b00361a396177a9cb410ff61f20015ad"),
        (String(repeating: "a", count: 55), "9f4390f8d30c2dd92ec9f095b65e2b9ae9b0a925a5258e241c9f1e910f734318"),
        (String(repeating: "a", count: 56), "b35439a4ac6f0948b6d6f9e3c6af0f5f590ce20f1bde7090ef7970686ec6738a"),
        (String(repeating: "a", count: 64), "ffe054fe7ae0cb6dc65c3af9b61d5209f439851db43d0ba5997337df154668eb"),
        (String(repeating: "a", count: 1000), "41edece42d63e8d9bf515a9ba6932e1c20cbc9f5a5d134645adb5db1b9737ea3"),
        ("at://did:plc:abc/to.atpota.tracker.number/3kabc|2026-10-20",
         "7ebbbbaa99dd049c300f2549af54a74070fac53f3fcbf0635b8d23a8ebdb31ca"),
        ("did:plc:me|did:plc:you", "2aa527c531c1a91a80ec207a526e7deb13febc5e8c8a405fa0aef8d7b7622be9"),
        // Node: the two-block tail (119, 120) and two whole blocks (128); non-ASCII
        (String(repeating: "a", count: 119), "31eba51c313a5c08226adf18d4a359cfdfd8d2e816b13f4af952f7ea6584dcfb"),
        (String(repeating: "a", count: 120), "2f3d335432c70b580af0e8e1b3674a7c020d683aa5f73aaaedfdc55af904c21c"),
        (String(repeating: "a", count: 128), "6836cf13bac400e9105071cd6af47084dfacad4e5e302c94bfed24e013afb73e"),
        ("ü😀é", "f24c2a452b2d4fce12e9e86e2e29a33621db5d0b5521b2a07c6af1af9282534a"),
        ("\u{1F600}", "f0443a342c5ef54783a111b51ba56c938e474c32324d90c3a60c9c8e3a37e2d9"),
    ]

    @Test func digests() {
        for (input, want) in Self.rows {
            #expect(Self.hex(SHA256.hash(Array(input.utf8))) == want, "\(input.prefix(40)) (\(input.utf8.count) bytes)")
        }
    }

    @Test func digestIs32Bytes() {
        for count in [0, 1, 55, 56, 63, 64, 65, 119, 120, 127, 128, 129, 1000] {
            #expect(SHA256.hash([UInt8](repeating: 0x61, count: count)).count == 32)
        }
    }
}
