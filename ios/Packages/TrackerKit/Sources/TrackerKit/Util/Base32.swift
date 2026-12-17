// RFC 4648 base32, lowercase, no padding (docs/ios/port/01-model.md §3.3,
// §4.12): `src/utils/tid.js#base32FromBytes`, the alphabet of the
// deterministic rkeys. A TID uses a different, sortable alphabet (`TID`).

import Foundation

public enum Base32 {
    /// `abcdefghijklmnopqrstuvwxyz234567` (tid.js `B32_LOWER`).
    static let lower = Array("abcdefghijklmnopqrstuvwxyz234567".utf8)

    /// RFC 4648 base32 of `bytes`: most significant bit first, 5-bit groups,
    /// a final partial group left-aligned (zero-filled), no `=` padding,
    /// lowercase. `"f"` → `my`, `"foobar"` → `mzxw6ytboi`.
    public static func encodeLower(_ bytes: [UInt8]) -> String {
        var out = [UInt8]()
        out.reserveCapacity((bytes.count * 8 + 4) / 5)
        var buffer: UInt32 = 0
        var bits = 0
        for byte in bytes {
            buffer = (buffer << 8) | UInt32(byte)
            bits += 8
            while bits >= 5 {
                out.append(lower[Int((buffer >> UInt32(bits - 5)) & 31)])
                bits -= 5
            }
            // Keep only the unread bits. The JS leaves its accumulator
            // unmasked but only ever reads its low 12 bits, so this is the same.
            buffer &= (1 << UInt32(bits)) - 1
        }
        if bits > 0 {
            out.append(lower[Int((buffer << UInt32(5 - bits)) & 31)])
        }
        return String(decoding: out, as: UTF8.self)
    }
}
