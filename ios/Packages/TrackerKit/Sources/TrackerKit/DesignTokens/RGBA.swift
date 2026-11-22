/// One sRGB colour as raw numbers: red, green and blue from 0 to 255, alpha
/// from 0 to 1 (10 §2). The token files hold these; the app makes its dynamic
/// colours from them, and the contrast check reads the same numbers.
///
/// The channels are `Double`s because a colour drawn over another lands
/// between two 8-bit steps: `over` and `mix` keep the fraction, as
/// `scripts/design/check-tokens.mjs` does before it measures contrast.
public struct RGBA: Sendable, Hashable {
    public var r: Double
    public var g: Double
    public var b: Double
    public var a: Double

    public init(r: Double, g: Double, b: Double, a: Double = 1) {
        self.r = r
        self.g = g
        self.b = b
        self.a = a
    }

    /// CSS `transparent`.
    public static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)

    /// A CSS hex colour: `#RGB`, `#RRGGBB`, `#RGBA` or `#RRGGBBAA`, in either
    /// case, with or without the `#`. Anything else is nil.
    public init?(hex: String) {
        var units = Array(hex.utf8)
        if units.first == 0x23 { units.removeFirst() }
        if units.count == 3 || units.count == 4 { units = units.flatMap { [$0, $0] } }
        guard units.count == 6 || units.count == 8 else { return nil }
        var digits: [Double] = []
        for unit in units {
            switch unit {
            case 0x30...0x39: digits.append(Double(unit - 0x30))
            case 0x41...0x46: digits.append(Double(unit - 0x41 + 10))
            case 0x61...0x66: digits.append(Double(unit - 0x61 + 10))
            default: return nil
            }
        }
        let byte = { (i: Int) in digits[i] * 16 + digits[i + 1] }
        self.init(r: byte(0), g: byte(2), b: byte(4), a: units.count == 8 ? byte(6) / 255 : 1)
    }

    public var isOpaque: Bool { a >= 1 }

    /// `#RRGGBB`, each channel held to 0...255 and rounded as JS `Math.round`
    /// rounds it (`check-tokens.mjs#hex`). The alpha is left out: a
    /// translucent colour prints its own channels.
    public var hex: String {
        let digits = Array("0123456789ABCDEF")
        var out = "#"
        for channel in [r, g, b] {
            let byte = Int(Self.mathRound(min(255, max(0, channel))))
            out.append(digits[byte / 16])
            out.append(digits[byte % 16])
        }
        return out
    }

    /// JS `Math.round`: the nearest whole number, a tie toward +∞. Not
    /// `(x + 0.5).rounded(.down)`: for 0.49999999999999994, the double just
    /// under a half, that sum is 1.0 and the answer would be 1 where JS says
    /// 0. `jsRound` (`Util/Core/JSNumber.swift`, 00 §6.4 pitfall 9) takes its
    /// place when K1.1 is in the same tree.
    private static func mathRound(_ x: Double) -> Double {
        let floor = x.rounded(.down)
        return x - floor >= 0.5 ? floor + 1 : floor
    }

    // MARK: Compositing

    /// Source-over: `top` drawn on `bottom`. The channels are not rounded.
    /// The arithmetic is `check-tokens.mjs#over`'s, term for term, so both
    /// measure the same colour.
    public static func over(top: RGBA, bottom: RGBA) -> RGBA {
        let a = top.a + bottom.a * (1 - top.a)
        if a == 0 { return .clear }
        func channel(_ t: Double, _ b: Double) -> Double {
            (t * top.a + b * bottom.a * (1 - top.a)) / a
        }
        return RGBA(r: channel(top.r, bottom.r), g: channel(top.g, bottom.g), b: channel(top.b, bottom.b), a: a)
    }

    /// This colour drawn on `bottom`.
    public func over(_ bottom: RGBA) -> RGBA {
        RGBA.over(top: self, bottom: bottom)
    }

    /// CSS `color-mix(in srgb, first, second fraction)`: `fraction` of `second`
    /// and the rest of `first`, mixed premultiplied as a browser mixes, so a
    /// colour mixed with `clear` keeps its channels and thins its alpha. The
    /// channels are not rounded. The same share SwiftUI's
    /// `Color.mix(with:by:)` takes.
    public static func mix(_ first: RGBA, _ second: RGBA, fraction: Double) -> RGBA {
        let w2 = min(1, max(0, fraction))
        let w1 = 1 - w2
        let a = first.a * w1 + second.a * w2
        if a == 0 { return .clear }
        func channel(_ x: Double, _ y: Double) -> Double {
            (x * first.a * w1 + y * second.a * w2) / a
        }
        return RGBA(r: channel(first.r, second.r), g: channel(first.g, second.g), b: channel(first.b, second.b), a: a)
    }

    /// This colour with `fraction` of `other` mixed in.
    public func mix(_ other: RGBA, fraction: Double) -> RGBA {
        RGBA.mix(self, other, fraction: fraction)
    }

    /// The colour on the 8-bit grid, alpha untouched: each channel rounded
    /// half up, the way the table of 10 §3.4 was made in exact arithmetic.
    ///
    /// A mix of 8-bit channels at whole percentages is a short decimal, and
    /// about one in ten lands on .5. Doubles can land a hair under it (black
    /// at 30% on a channel of 45 is 31.5, and 45 × (1 − 0.3) comes out as
    /// 31.499999999999996), so the value is put back on a grid of millionths
    /// before it is rounded. Nothing but a tie comes that near .5: two layers
    /// of whole percentages leave four decimal places.
    public var onGrid: RGBA {
        func snap(_ x: Double) -> Double {
            let decimal = (x * 1_000_000).rounded() / 1_000_000
            return Self.mathRound(min(255, max(0, decimal)))
        }
        return RGBA(r: snap(r), g: snap(g), b: snap(b), a: a)
    }
}
