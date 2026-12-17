// A raw colour (docs/ios/port/10-design-system.md §2, §3.1, §13): sRGB
// channels 0…255 and alpha 0…1, all `Double`, as
// `scripts/design/check-tokens.mjs` holds one, with its compositing (`over`),
// CSS `color-mix(in srgb, …)` and its printed form. The app turns these into
// SwiftUI colours (`Color(ThemedColor)`, 10 §3.1); TrackerKit keeps them raw
// so the contrast check runs with `swift test` on Linux.

import Foundation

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

    /// `0xRRGGBB` (as tokens.css writes `#RRGGBB`), with an alpha.
    public init(_ hex: UInt32, a: Double = 1) {
        self.init(r: Double((hex >> 16) & 0xFF), g: Double((hex >> 8) & 0xFF), b: Double(hex & 0xFF), a: a)
    }

    /// A CSS hex colour, as check-tokens' `parseColor` reads one: trimmed,
    /// any case, `#rgb`, `#rgba`, `#rrggbb` or `#rrggbbaa` (alpha is the last
    /// pair / 255). Nil for anything else (check-tokens' pattern also lets 5
    /// and 7 digits through, which are not CSS colours and which tokens.css
    /// never holds).
    public init?(hex text: String) {
        var units = Array(JSText.trim(text).utf16)
        guard units.first == 0x23 else { return nil }   // "#"
        units.removeFirst()
        if units.count == 3 || units.count == 4 { units = units.flatMap { [$0, $0] } }
        guard units.count == 6 || units.count == 8 else { return nil }
        var digits: [Int] = []
        for unit in units {
            switch unit {
            case 0x30...0x39: digits.append(Int(unit) - 0x30)
            case 0x41...0x46: digits.append(Int(unit) - 0x41 + 10)
            case 0x61...0x66: digits.append(Int(unit) - 0x61 + 10)
            default: return nil
            }
        }
        func pair(_ k: Int) -> Double { Double(digits[k] * 16 + digits[k + 1]) }
        self.init(r: pair(0), g: pair(2), b: pair(4), a: digits.count == 8 ? pair(6) / 255 : 1)
    }

    /// CSS `transparent`: rgba(0, 0, 0, 0).
    public static let clear = RGBA(r: 0, g: 0, b: 0, a: 0)

    /// Fully opaque (alpha 1). check-tokens requires the bottom of a stack to be.
    public var isOpaque: Bool { a >= 1 }

    /// Source-over compositing, check-tokens' `over(top, bottom)`: alpha
    /// `top.a + bottom.a * (1 - top.a)`, each channel the alpha-weighted mix
    /// of the two divided by it; a result with no alpha is `clear`. The
    /// arithmetic is the JS's, in its order.
    public static func over(top: RGBA, bottom: RGBA) -> RGBA {
        let a = top.a + bottom.a * (1 - top.a)
        if a == 0 { return .clear }
        func channel(_ t: Double, _ u: Double) -> Double {
            (t * top.a + u * bottom.a * (1 - top.a)) / a
        }
        return RGBA(r: channel(top.r, bottom.r), g: channel(top.g, bottom.g), b: channel(top.b, bottom.b), a: a)
    }

    /// `self` composited over `bottom`.
    public func over(_ bottom: RGBA) -> RGBA {
        RGBA.over(top: self, bottom: bottom)
    }

    /// CSS `color-mix(in srgb, first p, second)` with `fraction` = p (0…1) and
    /// the second at `1 - fraction`: alphas mix linearly and the channels are
    /// mixed premultiplied, then divided by the mixed alpha (CSS Color 5), so
    /// `mix(x, .clear, fraction: 0.16)` is `x` at 16% alpha. A mix with no
    /// alpha is `clear`. `color-mix(in srgb, A, B 10%)` is `mix(A, B,
    /// fraction: 0.9)`.
    public static func mix(_ first: RGBA, _ second: RGBA, fraction: Double) -> RGBA {
        let rest = 1 - fraction
        let a = first.a * fraction + second.a * rest
        if a == 0 { return .clear }
        func channel(_ x: Double, _ y: Double) -> Double {
            (x * first.a * fraction + y * second.a * rest) / a
        }
        return RGBA(r: channel(first.r, second.r), g: channel(first.g, second.g), b: channel(first.b, second.b), a: a)
    }

    /// Each channel rounded half up (JS `Math.round`); alpha kept. The opaque
    /// composites of 10 §3.4 are printed this way.
    public func rounded() -> RGBA {
        RGBA(r: jsRound(r), g: jsRound(g), b: jsRound(b), a: a)
    }

    /// check-tokens' `hex()`: `#RRGGBB` from the rounded channels, upper case,
    /// then `@` and the alpha to two places (`+a.toFixed(2)`) when it is under
    /// 1: `#17161D@0.18`, `#FFFFFF@0.7`, `#000000@0`.
    public var hexString: String {
        func byte(_ v: Double) -> String {
            let text = String(v.isFinite ? Int(jsRound(v)) : 0, radix: 16, uppercase: true)
            return text.count < 2 ? "0" + text : text
        }
        let alpha = a < 1 ? "@" + jsNumberString(Double(jsToFixed(a, 2)) ?? a) : ""
        return "#" + byte(r) + byte(g) + byte(b) + alpha
    }
}
