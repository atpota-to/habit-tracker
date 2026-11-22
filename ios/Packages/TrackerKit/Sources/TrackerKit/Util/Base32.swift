// utils/tid.js#base32FromBytes (01 §3.3, §4.12): the base32 of the
// deterministic record keys. Its alphabet is not the TID's: that one is
// `TID.sortable`, in another order.

/// RFC 4648 base32 in lowercase, without `=` padding.
public enum Base32 {
    /// tid.js `B32_LOWER`.
    static let lower = Array("abcdefghijklmnopqrstuvwxyz234567".utf8)

    /// The bytes as base32: five bits a character, most significant first,
    /// the last group padded with zero bits on the right. Eight characters
    /// for every five bytes, and `ceil(count * 8 / 5)` in all.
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
            // Only the bits not yet written are kept. The JS lets the rest
            // run off the top of a 32-bit number, and never reads them.
            buffer &= (1 << UInt32(bits)) - 1
        }
        if bits > 0 { out.append(lower[Int((buffer << UInt32(5 - bits)) & 31)]) }
        return String(decoding: out, as: UTF8.self)
    }
}
