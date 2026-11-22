// Generated from src/ui/tokens.css by ios/Tools/export-tokens.mjs (10 §3.3).
// Never edit it: change the CSS, run the tool, commit both.

/// The 15 roles a label paints with (`--l-*`), in the order `tokens.css`
/// declares them. The raw value is the role’s CSS name (`--l-<raw value>`).
public enum LabelRole: String, CaseIterable, Sendable {
    /// `--l-solid`: card, swatch, bar, progress fill
    case solid
    /// `--l-on-solid`: text and icons on the solid (white, or ink on mustard)
    case onSolid = "on-solid"
    /// `--l-on-solid-dim`: secondary text on the solid (hints)
    case onSolidDim = "on-solid-dim"
    /// `--l-on-solid-line`: an outline button on the solid (3:1)
    case onSolidLine = "on-solid-line"
    /// `--l-on-white`: label-coloured text on a white pick or button on the solid
    case onWhite = "on-white"
    /// `--l-glass`: the unselected answer on a card (white glass on plum, as drawn; the dark wash elsewhere so white text keeps 4.5:1)
    case glass
    /// `--l-tint`: tile, chip, ledger cell, your standings row
    case tint
    /// `--l-ink`: text on the tint
    case ink
    /// `--l-ink-deep`: strongest label text on the tint (darker in light, lighter in dark)
    case inkDeep = "ink-deep"
    /// `--l-mark`: bars, lines, rings and filled day boxes drawn ON the tint (3:1)
    case mark
    /// `--l-soft`: empty-day bars, ring tracks, goal lines on the tint (decorative)
    case soft
    /// `--l-mid`: others' standings bars, a second category shade
    case mid
    /// `--l-dot`: the queue-chip dot on the dark hero
    case dot
    /// `--l-bright`: the current progress segment and lines on the check-in page
    case bright
    /// `--l-ring`: inner ring colour for a solid on a surface: the mustard outline in light, rgba(255,255,255,.18) for every label in dark
    case ring
}

/// One label’s colours, a `ThemedColor` for each role (10 §3.3).
public struct LabelColors: Sendable, Hashable {
    public let solid: ThemedColor
    public let onSolid: ThemedColor
    public let onSolidDim: ThemedColor
    public let onSolidLine: ThemedColor
    public let onWhite: ThemedColor
    public let glass: ThemedColor
    public let tint: ThemedColor
    public let ink: ThemedColor
    public let inkDeep: ThemedColor
    public let mark: ThemedColor
    public let soft: ThemedColor
    public let mid: ThemedColor
    public let dot: ThemedColor
    public let bright: ThemedColor
    public let ring: ThemedColor

    public subscript(role: LabelRole) -> ThemedColor {
        switch role {
        case .solid: solid
        case .onSolid: onSolid
        case .onSolidDim: onSolidDim
        case .onSolidLine: onSolidLine
        case .onWhite: onWhite
        case .glass: glass
        case .tint: tint
        case .ink: ink
        case .inkDeep: inkDeep
        case .mark: mark
        case .soft: soft
        case .mid: mid
        case .dot: dot
        case .bright: bright
        case .ring: ring
        }
    }
}

/// The label palette: seven labels, each role in light and in dark, as raw
/// sRGB values (10 §3.3). The app builds its `LabelPalette` from
/// `colors(for:)`; a view reads that through the environment’s label and
/// never these. Each line ends with the value as the spec writes it, light
/// then dark.
public enum LabelTokens {
    public static let brick = LabelColors(
        solid: ThemedColor(RGBA(r: 200, g: 67, b: 43)), // #C8432B
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 255, g: 246, b: 244)), // #FFF6F4
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 168, g: 54, b: 31)), // #A8361F
        glass: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)), // #17161D @ 18%
        tint: ThemedColor(light: RGBA(r: 249, g: 225, b: 219), dark: RGBA(r: 59, g: 35, b: 32)), // #F9E1DB / #3B2320
        ink: ThemedColor(light: RGBA(r: 168, g: 54, b: 31), dark: RGBA(r: 244, g: 167, b: 151)), // #A8361F / #F4A797
        inkDeep: ThemedColor(light: RGBA(r: 122, g: 58, b: 43), dark: RGBA(r: 249, g: 201, b: 190)), // #7A3A2B / #F9C9BE
        mark: ThemedColor(light: RGBA(r: 200, g: 67, b: 43), dark: RGBA(r: 224, g: 87, b: 61)), // #C8432B / #E0573D
        soft: ThemedColor(light: RGBA(r: 237, g: 196, b: 186), dark: RGBA(r: 94, g: 52, b: 45)), // #EDC4BA / #5E342D
        mid: ThemedColor(light: RGBA(r: 233, g: 169, b: 154), dark: RGBA(r: 140, g: 74, b: 61)), // #E9A99A / #8C4A3D
        dot: ThemedColor(RGBA(r: 224, g: 87, b: 61)), // #E0573D
        bright: ThemedColor(RGBA(r: 238, g: 154, b: 135)), // #EE9A87
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static let slate = LabelColors(
        solid: ThemedColor(RGBA(r: 37, g: 99, b: 201)), // #2563C9
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 232, g: 239, b: 251)), // #E8EFFB
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 31, g: 76, b: 153)), // #1F4C99
        glass: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)), // #17161D @ 18%
        tint: ThemedColor(light: RGBA(r: 224, g: 234, b: 250), dark: RGBA(r: 28, g: 40, b: 64)), // #E0EAFA / #1C2840
        ink: ThemedColor(light: RGBA(r: 31, g: 76, b: 153), dark: RGBA(r: 157, g: 189, b: 245)), // #1F4C99 / #9DBDF5
        inkDeep: ThemedColor(light: RGBA(r: 23, g: 58, b: 117), dark: RGBA(r: 196, g: 216, b: 250)), // #173A75 / #C4D8FA
        mark: ThemedColor(light: RGBA(r: 37, g: 99, b: 201), dark: RGBA(r: 91, g: 143, b: 232)), // #2563C9 / #5B8FE8
        soft: ThemedColor(light: RGBA(r: 195, g: 213, b: 243), dark: RGBA(r: 43, g: 64, b: 104)), // #C3D5F3 / #2B4068
        mid: ThemedColor(light: RGBA(r: 159, g: 188, b: 236), dark: RGBA(r: 63, g: 95, b: 154)), // #9FBCEC / #3F5F9A
        dot: ThemedColor(RGBA(r: 91, g: 143, b: 232)), // #5B8FE8
        bright: ThemedColor(RGBA(r: 147, g: 182, b: 240)), // #93B6F0
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static let mustard = LabelColors(
        solid: ThemedColor(RGBA(r: 242, g: 181, b: 58)), // #F2B53A
        onSolid: ThemedColor(RGBA(r: 23, g: 22, b: 29)), // #17161D
        onSolidDim: ThemedColor(RGBA(r: 61, g: 46, b: 10)), // #3D2E0A
        onSolidLine: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.6)), // #17161D @ 60%
        onWhite: ThemedColor(RGBA(r: 90, g: 62, b: 3)), // #5A3E03
        glass: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.3)), // #FFFFFF @ 30%
        tint: ThemedColor(light: RGBA(r: 252, g: 239, b: 207), dark: RGBA(r: 58, g: 47, b: 23)), // #FCEFCF / #3A2F17
        ink: ThemedColor(light: RGBA(r: 122, g: 84, b: 4), dark: RGBA(r: 242, g: 200, b: 106)), // #7A5404 / #F2C86A
        inkDeep: ThemedColor(light: RGBA(r: 90, g: 62, b: 3), dark: RGBA(r: 248, g: 221, b: 160)), // #5A3E03 / #F8DDA0
        mark: ThemedColor(light: RGBA(r: 168, g: 117, b: 8), dark: RGBA(r: 242, g: 181, b: 58)), // #A87508 / #F2B53A
        soft: ThemedColor(light: RGBA(r: 243, g: 217, b: 152), dark: RGBA(r: 92, g: 74, b: 34)), // #F3D998 / #5C4A22
        mid: ThemedColor(light: RGBA(r: 237, g: 198, b: 110), dark: RGBA(r: 140, g: 109, b: 42)), // #EDC66E / #8C6D2A
        dot: ThemedColor(RGBA(r: 242, g: 181, b: 58)), // #F2B53A
        bright: ThemedColor(RGBA(r: 246, g: 203, b: 112)), // #F6CB70
        ring: ThemedColor(light: RGBA(r: 138, g: 111, b: 26), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // #8A6F1A / #FFFFFF @ 18%
    )

    public static let moss = LabelColors(
        solid: ThemedColor(RGBA(r: 31, g: 122, b: 80)), // #1F7A50
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 231, g: 244, b: 236)), // #E7F4EC
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 28, g: 94, b: 61)), // #1C5E3D
        glass: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)), // #17161D @ 18%
        tint: ThemedColor(light: RGBA(r: 221, g: 239, b: 229), dark: RGBA(r: 23, g: 51, b: 42)), // #DDEFE5 / #17332A
        ink: ThemedColor(light: RGBA(r: 28, g: 94, b: 61), dark: RGBA(r: 143, g: 211, b: 174)), // #1C5E3D / #8FD3AE
        inkDeep: ThemedColor(light: RGBA(r: 21, g: 70, b: 48), dark: RGBA(r: 188, g: 230, b: 207)), // #154630 / #BCE6CF
        mark: ThemedColor(light: RGBA(r: 31, g: 122, b: 80), dark: RGBA(r: 63, g: 166, b: 114)), // #1F7A50 / #3FA672
        soft: ThemedColor(light: RGBA(r: 169, g: 211, b: 187), dark: RGBA(r: 36, g: 80, b: 63)), // #A9D3BB / #24503F
        mid: ThemedColor(light: RGBA(r: 140, g: 196, b: 166), dark: RGBA(r: 47, g: 116, b: 87)), // #8CC4A6 / #2F7457
        dot: ThemedColor(RGBA(r: 63, g: 166, b: 114)), // #3FA672
        bright: ThemedColor(RGBA(r: 127, g: 203, b: 162)), // #7FCBA2
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static let plum = LabelColors(
        solid: ThemedColor(RGBA(r: 91, g: 71, b: 214)), // #5B47D6
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 226, g: 222, b: 248)), // #E2DEF8
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 59, g: 43, b: 168)), // #3B2BA8
        glass: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.14)), // #FFFFFF @ 14%
        tint: ThemedColor(light: RGBA(r: 233, g: 229, b: 251), dark: RGBA(r: 41, g: 36, b: 78)), // #E9E5FB / #29244E
        ink: ThemedColor(light: RGBA(r: 66, g: 50, b: 168), dark: RGBA(r: 189, g: 178, b: 247)), // #4232A8 / #BDB2F7
        inkDeep: ThemedColor(light: RGBA(r: 51, g: 38, b: 138), dark: RGBA(r: 216, g: 209, b: 251)), // #33268A / #D8D1FB
        mark: ThemedColor(light: RGBA(r: 91, g: 71, b: 214), dark: RGBA(r: 142, g: 128, b: 234)), // #5B47D6 / #8E80EA
        soft: ThemedColor(light: RGBA(r: 211, g: 204, b: 244), dark: RGBA(r: 61, g: 54, b: 112)), // #D3CCF4 / #3D3670
        mid: ThemedColor(light: RGBA(r: 185, g: 175, b: 242), dark: RGBA(r: 85, g: 70, b: 168)), // #B9AFF2 / #5546A8
        dot: ThemedColor(RGBA(r: 142, g: 128, b: 234)), // #8E80EA
        bright: ThemedColor(RGBA(r: 169, g: 157, b: 240)), // #A99DF0
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static let kraft = LabelColors(
        solid: ThemedColor(RGBA(r: 138, g: 111, b: 74)), // #8A6F4A
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 255, g: 250, b: 245)), // #FFFAF5
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 94, g: 74, b: 46)), // #5E4A2E
        glass: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)), // #17161D @ 18%
        tint: ThemedColor(light: RGBA(r: 239, g: 231, b: 219), dark: RGBA(r: 53, g: 44, b: 33)), // #EFE7DB / #352C21
        ink: ThemedColor(light: RGBA(r: 106, g: 82, b: 51), dark: RGBA(r: 217, g: 194, b: 158)), // #6A5233 / #D9C29E
        inkDeep: ThemedColor(light: RGBA(r: 82, g: 63, b: 38), dark: RGBA(r: 234, g: 220, b: 196)), // #523F26 / #EADCC4
        mark: ThemedColor(light: RGBA(r: 138, g: 111, b: 74), dark: RGBA(r: 179, g: 151, b: 112)), // #8A6F4A / #B39770
        soft: ThemedColor(light: RGBA(r: 220, g: 205, b: 182), dark: RGBA(r: 82, g: 68, b: 58)), // #DCCDB6 / #52443A
        mid: ThemedColor(light: RGBA(r: 201, g: 179, b: 149), dark: RGBA(r: 122, g: 100, b: 71)), // #C9B395 / #7A6447
        dot: ThemedColor(RGBA(r: 179, g: 151, b: 112)), // #B39770
        bright: ThemedColor(RGBA(r: 200, g: 176, b: 140)), // #C8B08C
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static let grey = LabelColors(
        solid: ThemedColor(RGBA(r: 107, g: 106, b: 117)), // #6B6A75
        onSolid: ThemedColor(RGBA(r: 255, g: 255, b: 255)), // #FFFFFF
        onSolidDim: ThemedColor(RGBA(r: 240, g: 240, b: 243)), // #F0F0F3
        onSolidLine: ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.7)), // #FFFFFF @ 70%
        onWhite: ThemedColor(RGBA(r: 74, g: 73, b: 84)), // #4A4954
        glass: ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)), // #17161D @ 18%
        tint: ThemedColor(light: RGBA(r: 238, g: 238, b: 242), dark: RGBA(r: 42, g: 41, b: 51)), // #EEEEF2 / #2A2933
        ink: ThemedColor(light: RGBA(r: 74, g: 73, b: 84), dark: RGBA(r: 196, g: 194, b: 207)), // #4A4954 / #C4C2CF
        inkDeep: ThemedColor(light: RGBA(r: 62, g: 60, b: 71), dark: RGBA(r: 220, g: 218, b: 227)), // #3E3C47 / #DCDAE3
        mark: ThemedColor(light: RGBA(r: 107, g: 106, b: 117), dark: RGBA(r: 140, g: 138, b: 150)), // #6B6A75 / #8C8A96
        soft: ThemedColor(light: RGBA(r: 214, g: 213, b: 221), dark: RGBA(r: 62, g: 61, b: 72)), // #D6D5DD / #3E3D48
        mid: ThemedColor(light: RGBA(r: 189, g: 188, b: 198), dark: RGBA(r: 92, g: 91, b: 102)), // #BDBCC6 / #5C5B66
        dot: ThemedColor(RGBA(r: 140, g: 138, b: 150)), // #8C8A96
        bright: ThemedColor(RGBA(r: 180, g: 178, b: 190)), // #B4B2BE
        ring: ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%
    )

    public static func colors(for label: TrackerLabel) -> LabelColors {
        switch label {
        case .brick: brick
        case .slate: slate
        case .mustard: mustard
        case .moss: moss
        case .plum: plum
        case .kraft: kraft
        case .grey: grey
        }
    }

    /// `--solid-ring-w`: how wide the `ring` role is drawn, in points. It is the
    /// one value that is not a colour and still depends on the theme: the
    /// mustard outline in light, the ring every solid gets in dark.
    public static func ringWidth(_ theme: TokenTheme) -> Double {
        switch theme {
        case .light: 1.5
        case .dark: 1
        }
    }
}
