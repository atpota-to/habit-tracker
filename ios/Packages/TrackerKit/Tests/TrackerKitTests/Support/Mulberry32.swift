// Random numbers that come the same each time, for a test that tries many
// cases.

/// The generator the web's check scripts use.
struct Mulberry32: RandomNumberGenerator {
    private var state: UInt32

    init(_ seed: UInt32) { state = seed }

    private mutating func word() -> UInt32 {
        state = state &+ 0x6D2B_79F5
        var t = (state ^ (state >> 15)) &* (1 | state)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return t ^ (t >> 14)
    }

    mutating func next() -> UInt64 { UInt64(word()) << 32 | UInt64(word()) }
    /// The brackets matter: `>>` binds tighter than `*`, and without them it is
    /// always 0.
    mutating func next(_ below: Int) -> Int { Int((UInt64(word()) * UInt64(below)) >> 32) }
}
