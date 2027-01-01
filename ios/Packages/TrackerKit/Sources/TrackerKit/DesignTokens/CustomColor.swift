// Any colour for a tracker (web D-37; docs/ios/port/10-design-system.md
// §3.3.1; `src/utils/customColor.js`): one picked colour to the fifteen label
// roles, in light and in dark.
//
// A tracker's `color` holds a label id or a hex. The six labels have their
// roles written out (`LabelTokens`, generated from tokens.css). A hex has
// none, so this file works them out, by the web's own steps in the web's
// own order, so a tracker is the same colour in both apps. The rules, as
// `customColor.js` states them:
//
// 1. The solid is the colour as picked, with ink words on it when ink reads
//    (4.5:1) on the solid and on the two washes laid over a solid, else white
//    words when white reads. About a quarter of all colours take neither:
//    there the solid is drawn a little darker (2% toward ink at a time, until
//    white reads) or a little lighter (toward white, until ink reads),
//    whichever moves it less (`nudged`). The record keeps the colour as
//    picked; only the drawing changes.
// 2. The tint is the solid let down into the page (84% page in light, 80% in
//    dark), and further until the page's own text reads on it; one that
//    would then be the page itself is held a shade off it (`tintShows`).
// 3. Words and marks on the tint are the solid pulled toward ink (light) or
//    white (dark) until they read: 4.6:1 for words, 3:1 for marks.
// 4. The dot and the bright shade (the check-in's dark page) are the solid
//    lifted toward white until they show there, in both themes at once.
// 5. A solid that doesn't show against the page gets an inner ring.
// 6. A solid too near the page to be a fill on it at all (near white in
//    light, near black in dark) is drawn a shade off the page in that theme,
//    and every role above is then worked out from that shade. A solid stands
//    off a ground by lightness (`solidShows`) or by hue (a channel
//    `solidHue` away), and is held off the page, the surface and the canvas
//    alike. A held colour has next to no hue, so its words on the tint are
//    as strong as the grey label's own (`heldWords`). The other theme draws
//    the colour as picked.
//
// The neutrals it measures against are `NeutralTokens`' (the web copies them
// in `TOKEN_MIRROR`, which check-tokens holds to tokens.css). Every step that
// decides a channel is JS arithmetic on doubles: `mix` rounds as
// `Math.round`, a walk adds its step as JS does (`t += step`), an alpha is
// written to two places as `toFixed(2)` writes it.

import Foundation
import Synchronization

/// What `customRoles(hex)` answers.
public struct CustomColorRoles: Sendable, Hashable {
    /// The colour as picked: `#RRGGBB`, upper case.
    public let hex: String
    /// The solid as drawn where it shows, which differs from `hex` when
    /// `nudged`. A theme that holds the colour off its page draws another
    /// (`colors.solid`, rule 6).
    public let solid: String
    /// The solid was moved so words read on it.
    public let nudged: Bool
    /// Its words are white.
    public let onDark: Bool
    /// `held.light`: the light theme draws it a shade off its page (rule 6).
    public let heldLight: Bool
    /// `held.dark`: the dark theme does.
    public let heldDark: Bool
    /// The fifteen roles, each in both themes.
    public let colors: LabelColors
}

public enum CustomColor {
    /// `TINT_SHOWS`: how far a tint stands off the page, so a tile of it
    /// still shows.
    public static func tintShows(_ theme: ThemedColor.Theme) -> Double {
        switch theme {
        case .light: 1.12
        case .dark: 1.25
        }
    }

    /// `SOLID_SHOWS`: how far a solid stands off the page, the surface and
    /// the canvas, so a fill of it is a fill (rule 6).
    public static func solidShows(_ theme: ThemedColor.Theme) -> Double {
        switch theme {
        case .light: 1.25
        case .dark: 1.5
        }
    }

    /// `SOLID_HUE`: or how far its furthest channel is from the ground's, of
    /// 255: a colour that far off is told from the page by its hue.
    public static let solidHue: Double = 48

    /// `HELD_WORDS`: the words on the tint of a colour held off the page, a
    /// hair under the grey label's own on its tint.
    public static let heldWords: Double = 7.6

    // MARK: Reading a hex

    /// `normalizeHex(v)`: `#RRGGBB` for a hex colour (six digits or three, in
    /// either case, with or without the `#`), or nil. Three digits are
    /// doubled; alpha forms and anything else are not a tracker colour.
    public static func normalizeHex(_ value: String?) -> String? {
        var units = Array(JSText.trim(value ?? "").utf16)
        if units.first == 0x23 { units.removeFirst() }   // "#": one is stripped
        guard units.count == 3 || units.count == 6 else { return nil }
        var out: [UInt16] = [0x23]
        for unit in units {
            let upper: UInt16
            switch unit {
            case 0x30 ... 0x39, 0x41 ... 0x46: upper = unit
            case 0x61 ... 0x66: upper = unit - 0x20
            default: return nil
            }
            out.append(upper)
            if units.count == 3 { out.append(upper) }
        }
        return String(decoding: out, as: UTF16.self)
    }

    /// `isCustomColor(v)`: true for a `color` that is a hex, the form a
    /// custom colour is stored in (it has to begin with `#`).
    public static func isCustomColor(_ value: String?) -> Bool {
        guard let value, JSText.trim(value).utf16.first == 0x23 else { return false }
        return normalizeHex(value) != nil
    }

    // MARK: Colour maths

    /// An opaque colour's three channels, 0 to 255, as the JS holds one
    /// (`[r, g, b]`): whole after `mix`, fractional after `over`.
    struct Channels: Sendable, Hashable {
        var r: Double
        var g: Double
        var b: Double

        init(_ r: Double, _ g: Double, _ b: Double) {
            self.r = r
            self.g = g
            self.b = b
        }

        init(_ c: RGBA) { self.init(c.r, c.g, c.b) }

        /// `parse(hex)` of a normalized hex.
        init(hex: String) {
            let c = RGBA(hex: hex) ?? .clear
            self.init(c.r, c.g, c.b)
        }

        var rgba: RGBA { RGBA(r: r, g: g, b: b) }

        /// `toHex(rgb)`, as a colour: each channel `Math.round`ed.
        var rounded: Channels { Channels(jsRound(r), jsRound(g), jsRound(b)) }

        var hex: String { rounded.rgba.hexString }

        /// `rgba(rgb, a)`: the alpha as `+a.toFixed(2)` writes it.
        func alpha(_ a: Double) -> RGBA {
            RGBA(r: r, g: g, b: b, a: Double(jsToFixed(a, 2)) ?? a)
        }
    }

    /// `mix(a, b, t)`: `t` of the way from a to b, in sRGB, rounded to whole
    /// channels.
    static func mix(_ a: Channels, _ b: Channels, _ t: Double) -> Channels {
        Channels(jsRound(a.r + (b.r - a.r) * t), jsRound(a.g + (b.g - a.g) * t), jsRound(a.b + (b.b - a.b) * t))
    }

    /// `over(top, alpha, bottom)`: `top` at alpha over an opaque `bottom`.
    static func over(_ top: Channels, _ alpha: Double, _ bottom: Channels) -> Channels {
        Channels(top.r * alpha + bottom.r * (1 - alpha), top.g * alpha + bottom.g * (1 - alpha), top.b * alpha + bottom.b * (1 - alpha))
    }

    /// `contrast(a, b)`: the WCAG ratio of two opaque colours.
    static func contrast(_ a: Channels, _ b: Channels) -> Double {
        Contrast.ratio(a.rgba, b.rgba)
    }

    /// The WCAG contrast ratio of two hex colours, for a caller with no
    /// channels of its own; nil when either is not a hex.
    public static func contrast(_ a: String, _ b: String) -> Double? {
        guard let x = normalizeHex(a), let y = normalizeHex(b) else { return nil }
        return contrast(Channels(hex: x), Channels(hex: y))
    }

    /// `toward(from, to, ok, { start, step })`: the first of `from` mixed
    /// toward `to` in steps of `step`, from `start`, that `ok` accepts; `to`
    /// itself when none does. `t` is added to as the JS adds to it.
    static func toward(
        _ from: Channels, _ to: Channels, start: Double = 0, step: Double = 0.02, _ ok: (Channels) -> Bool
    ) -> Channels {
        var t = start
        while t < 1 {
            let c = mix(from, to, t)
            if ok(c) { return c }
            t += step
        }
        return to.rounded
    }

    // MARK: The neutrals

    private static let white = Channels(NeutralTokens.white.light)             // --white
    private static let ink = Channels(NeutralTokens.ink.light)                 // --ink (light)
    private static let wash = NeutralTokens.onSolidWash.light.a                // --on-solid-wash
    private static let wash2 = NeutralTokens.onSolidWash2.light.a              // --on-solid-wash-2
    private static let darkRing = NeutralTokens.solidRing.dark.a               // --solid-ring (dark)
    private static let text = Contrast.text
    private static let labelText = 4.6   // a hair over, so a rounded channel never lands under 4.5
    private static let ui = Contrast.ui

    private struct Neutrals {
        let page, canvas, surface, ink, ink2, dim, checkinPage, checkinChip: Channels

        init(_ theme: ThemedColor.Theme) {
            page = Channels(NeutralTokens.page[theme])
            canvas = Channels(NeutralTokens.canvas[theme])
            surface = Channels(NeutralTokens.surface[theme])
            ink = Channels(NeutralTokens.ink[theme])
            ink2 = Channels(NeutralTokens.ink2[theme])
            dim = Channels(NeutralTokens.dim[theme])
            checkinPage = Channels(NeutralTokens.checkinPage[theme])
            checkinChip = Channels(NeutralTokens.checkinChip[theme])
        }
    }

    private static let lightNeutrals = Neutrals(.light)
    private static let darkNeutrals = Neutrals(.dark)

    // MARK: The roles

    private static func inkReads(_ s: Channels) -> Bool {
        min(contrast(ink, s), contrast(ink, over(ink, wash, s)), contrast(ink, over(ink, wash2, s))) >= text
    }

    private static func whiteReads(_ s: Channels) -> Bool { contrast(white, s) >= text }

    /// `shift(a, b)`: how far a colour moved, its furthest channel.
    private static func shift(_ a: Channels, _ b: Channels) -> Double {
        max(abs(a.r - b.r), abs(a.g - b.g), abs(a.b - b.b))
    }

    /// `solidOf(picked)`: the solid as drawn and the words on it. A colour
    /// neither ink nor white reads on moves the shorter way: darker until
    /// white reads, or lighter until ink does (darker on a tie).
    private static func solidOf(_ picked: Channels) -> (solid: Channels, onDark: Bool, nudged: Bool) {
        if inkReads(picked) { return (picked, false, false) }
        if whiteReads(picked) { return (picked, true, false) }
        let darker = toward(picked, ink, start: 0.02, whiteReads)
        let lighter = toward(picked, white, start: 0.02, inkReads)
        return shift(lighter, picked) < shift(darker, picked) ? (lighter, false, true) : (darker, true, true)
    }

    /// `shownSolid(picked, on, theme)`, rule 6: the solid a theme draws. One
    /// too near that theme's page moves away from it (darker in light,
    /// lighter in dark) until it shows, and the words on it are read again
    /// for the shade it lands on.
    private static func shownSolid(
        _ picked: Channels, onDark: Bool, _ theme: ThemedColor.Theme
    ) -> (solid: Channels, onDark: Bool, held: Bool) {
        let t = theme == .light ? lightNeutrals : darkNeutrals
        let floor = solidShows(theme)
        let shows: (Channels) -> Bool = { c in
            [t.page, t.surface, t.canvas].allSatisfy { bg in contrast(c, bg) >= floor || shift(c, bg) >= solidHue }
        }
        if shows(picked) { return (picked, onDark, false) }
        let moved = solidOf(toward(picked, theme == .light ? ink : white, start: 0.01, step: 0.01, shows))
        return (moved.solid, moved.onDark, true)
    }

    /// `shared(solid, on)`: the roles worked out from the solid alone (the
    /// same in both themes for a colour both draw as picked).
    private struct Shared {
        let solid, onSolid, onSolidDim, dot, bright: Channels
        let onSolidLine, glass: RGBA
    }

    private static func shared(_ solid: Channels, onDark: Bool) -> Shared {
        let on = onDark ? white : ink
        // A hint on the solid: the words, a touch toward the solid.
        let steps: [Double] = onDark ? [0.06, 0.03, 0] : [0.15, 0.08, 0]
        let dim = steps.lazy.map { mix(on, solid, $0) }.first { contrast($0, solid) >= text }
        // An outline button on the solid: the words at an alpha that still shows (3:1).
        var alpha = onDark ? 0.7 : 0.6
        while alpha < 1, contrast(over(on, alpha, solid), solid) < ui { alpha += 0.05 }
        // The check-in's page is dark in both themes, and not the same dark.
        let dot = toward(solid, white, start: 0.15, step: 0.05) {
            contrast($0, lightNeutrals.checkinChip) >= ui && contrast($0, darkNeutrals.checkinChip) >= ui
        }
        let bright = toward(solid, white, start: 0.45, step: 0.05) {
            contrast($0, lightNeutrals.checkinPage) >= ui && contrast($0, darkNeutrals.checkinPage) >= ui
        }
        return Shared(
            solid: solid.rounded, onSolid: on.rounded, onSolidDim: (dim ?? on).rounded, dot: dot.rounded, bright: bright.rounded,
            onSolidLine: on.alpha(min(1, alpha)),
            // The unselected answer on a card: the dark wash under white words, white glass under ink ones.
            glass: onDark ? ink.alpha(wash) : white.alpha(0.3))
    }

    private struct Themed {
        let tint, ink, inkDeep, mark, soft, mid: Channels
        let ring: RGBA
    }

    /// `lightRoles(solid)`, with the `on-white` both themes share.
    private static func lightRoles(_ solid: Channels, held: Bool = false) -> (roles: Themed, onWhite: Channels) {
        let t = lightNeutrals
        let pale = toward(solid, t.page, start: 0.84) { c in
            contrast(t.ink, c) >= text && contrast(t.ink2, c) >= text && contrast(t.dim, c) >= text
        }
        // A near-white colour's tint would be the page itself: a shade darker, so its tile shows.
        let shows = tintShows(.light)
        let tint = contrast(pale, t.page) >= shows
            ? pale : toward(pale, ink, start: 0.01, step: 0.01) { contrast($0, t.page) >= shows }
        let words = toward(solid, ink) { contrast($0, tint) >= (held ? heldWords : labelText) }
        let mark = toward(solid, ink) { c in
            contrast(c, tint) >= ui && contrast(c, t.page) >= ui && contrast(c, t.surface) >= ui && contrast(c, t.canvas) >= ui
        }
        let onSurfaces: (Channels) -> Bool = { c in
            contrast(c, t.page) >= ui && contrast(c, t.surface) >= ui && contrast(c, t.canvas) >= ui
        }
        // A pale solid: a darker ring of its own hue (the mustard outline). A
        // near-black one: a faint light ring, for its card on the check-in's page.
        let ring: RGBA = onSurfaces(solid)
            ? (contrast(solid, t.checkinPage) < 1.3 ? white.alpha(darkRing) : .clear)
            : toward(solid, ink, start: 0.1, onSurfaces).rounded.rgba
        let roles = Themed(
            tint: tint.rounded, ink: words.rounded, inkDeep: mix(words, ink, 0.4), mark: mark.rounded,
            soft: mix(solid, t.page, 0.68), mid: mix(solid, t.page, 0.5), ring: ring)
        return (roles, (contrast(words, white) >= text ? words : ink).rounded)
    }

    /// `darkRoles(solid)`.
    private static func darkRoles(_ solid: Channels, held: Bool = false) -> Themed {
        let t = darkNeutrals
        let deep = toward(solid, t.page, start: 0.8) { c in
            contrast(t.ink, c) >= text && contrast(t.ink2, c) >= text && contrast(t.dim, c) >= text
        }
        // A near-black colour's tint would be the page itself: a shade lighter, so its tile shows.
        let shows = tintShows(.dark)
        let tint = contrast(deep, t.page) >= shows
            ? deep : toward(deep, white, start: 0.01, step: 0.01) { contrast($0, t.page) >= shows }
        let words = toward(solid, white, start: 0.5) { contrast($0, tint) >= (held ? heldWords : labelText) }
        let mark = toward(solid, white) { c in
            contrast(c, tint) >= ui && contrast(c, t.page) >= ui && contrast(c, t.surface) >= ui && contrast(c, t.canvas) >= ui
        }
        // Every solid wears the white inner ring in dark; one that still
        // doesn't show against the page wears it stronger.
        func showsWith(_ a: Double) -> Bool {
            [t.page, t.surface, t.canvas].allSatisfy { bg in
                max(contrast(solid, bg), contrast(over(white, a, solid), bg)) >= ui
            }
        }
        var alpha = darkRing
        while alpha < 1, !showsWith(alpha) { alpha += 0.04 }
        return Themed(
            tint: tint.rounded, ink: words.rounded, inkDeep: mix(words, white, 0.45), mark: mark.rounded,
            soft: mix(solid, t.page, 0.59), mid: mix(solid, t.page, 0.33), ring: white.alpha(min(1, alpha)))
    }

    // MARK: The answer

    private static let cache = Mutex<[String: CustomColorRoles]>([:])
    /// `CACHE_MAX`: a drag across a colour field asks for hundreds of
    /// colours, so the last few hundred are kept, not all.
    private static let cacheMax = 400

    /// `customRoles(color)`: the roles a custom colour paints with; nil for
    /// anything but a hex (any form `normalizeHex` takes).
    public static func roles(_ color: String?) -> CustomColorRoles? {
        guard let hex = normalizeHex(color) else { return nil }
        if let hit = cache.withLock({ $0[hex] }) { return hit }
        let (solid, onDark, nudged) = solidOf(Channels(hex: hex))
        let inLight = shownSolid(solid, onDark: onDark, .light)
        let inDark = shownSolid(solid, onDark: onDark, .dark)
        let (light, onWhite) = lightRoles(inLight.solid, held: inLight.held)
        let dark = darkRoles(inDark.solid, held: inDark.held)
        let lightBoth = shared(inLight.solid, onDark: inLight.onDark)
        let darkBoth = shared(inDark.solid, onDark: inDark.onDark)
        func same(_ c: Channels) -> ThemedColor { ThemedColor(c.rgba) }
        func each(_ l: Channels, _ d: Channels) -> ThemedColor { ThemedColor(light: l.rgba, dark: d.rgba) }
        let colors = LabelColors(
            solid: each(lightBoth.solid, darkBoth.solid), onSolid: each(lightBoth.onSolid, darkBoth.onSolid),
            onSolidDim: each(lightBoth.onSolidDim, darkBoth.onSolidDim),
            onSolidLine: ThemedColor(light: lightBoth.onSolidLine, dark: darkBoth.onSolidLine), onWhite: same(onWhite),
            glass: ThemedColor(light: lightBoth.glass, dark: darkBoth.glass),
            tint: each(light.tint, dark.tint), ink: each(light.ink, dark.ink), inkDeep: each(light.inkDeep, dark.inkDeep),
            mark: each(light.mark, dark.mark), soft: each(light.soft, dark.soft), mid: each(light.mid, dark.mid),
            dot: each(lightBoth.dot, darkBoth.dot), bright: each(lightBoth.bright, darkBoth.bright),
            ring: ThemedColor(light: light.ring, dark: dark.ring))
        let out = CustomColorRoles(
            hex: hex, solid: solid.rounded.hex, nudged: nudged, onDark: onDark,
            heldLight: inLight.held, heldDark: inDark.held, colors: colors)
        cache.withLock { kept in
            if kept.count >= cacheMax { kept.removeAll() }
            kept[hex] = out
        }
        return out
    }
}
