// Contrast (docs/ios/port/10-design-system.md §3.4, §3.7, §13): WCAG
// luminance and ratio, the pair list of `scripts/design/check-tokens.mjs` as
// data (`ContrastPairs`, 260 checks a theme, 520 in all), and the opaque
// composites of 10 §3.4. Every computation is check-tokens' own, in its
// order, on the generated `NeutralTokens` and `LabelTokens`, so a ratio here
// is the one the web's check prints (ContrastTests compares all 520 with
// `TokenOracle`, which `ios/Tools/export-tokens.mjs` writes from the script).

import Foundation

public enum Contrast {
    /// 4.5:1, text.
    public static let text = 4.5
    /// 3:1, non-text roles (field outlines, icons, focus rings, marks, swatches).
    public static let ui = 3.0

    /// WCAG relative luminance of the colour's channels (alpha ignored), as
    /// check-tokens' `luminance`.
    public static func luminance(_ c: RGBA) -> Double {
        func linear(_ channel: Double) -> Double {
            let c = channel / 255
            return c <= 0.04045 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    /// The WCAG contrast ratio, lighter over darker: `(L1 + 0.05) / (L2 + 0.05)`.
    public static func ratio(_ a: RGBA, _ b: RGBA) -> Double {
        let x = luminance(a)
        let y = luminance(b)
        return (max(x, y) + 0.05) / (min(x, y) + 0.05)
    }

    /// A token's colour by its CSS name in a theme, as check-tokens'
    /// `tokenValue` + `parseColor` read it: `--l-<role>` is the label's role
    /// (grey when `label` is nil, the roles `:root` holds), anything else a
    /// neutral token. Nil for a name that is neither.
    public static func color(_ cssName: String, theme: ThemedColor.Theme, label: TrackerLabel? = nil) -> RGBA? {
        if cssName.hasPrefix("--l-") {
            guard let role = LabelRole(rawValue: String(cssName.dropFirst(4))) else { return nil }
            return LabelTokens.color(role, label ?? .grey)[theme]
        }
        return NeutralTokens.byCSSName[cssName]?[theme]
    }

    /// check-tokens' `colorOf(stack)`: a stack is top first and its bottom
    /// must be opaque; each layer is composited over the ones under it. Nil
    /// when a name does not resolve or the bottom is translucent.
    public static func color(stack: [String], theme: ThemedColor.Theme, label: TrackerLabel? = nil) -> RGBA? {
        var layers: [RGBA] = []
        for name in stack {
            guard let c = color(name, theme: theme, label: label) else { return nil }
            layers.append(c)
        }
        guard var acc = layers.last, acc.isOpaque else { return nil }
        for layer in layers.dropLast().reversed() { acc = layer.over(acc) }
        return acc
    }

    /// A composite of 10 §3.4, exact (`rounded()` gives the table's opaque
    /// value). Each is the CSS module's own layering and `color-mix`.
    public static func composite(_ kind: LabelComposite, label: TrackerLabel, theme: ThemedColor.Theme) -> RGBA {
        let roles = LabelTokens.colors(label)
        let solid = roles.solid[theme]
        let wash = NeutralTokens.onSolidWash[theme]
        switch kind {
        case .washOnSolid:
            return wash.over(solid)
        case .wash2OnSolid:
            return NeutralTokens.onSolidWash2[theme].over(solid)
        case .glassOnSolid:
            return roles.glass[theme].over(solid)
        case .onSolidLineOnSolid:
            return roles.onSolidLine[theme].over(solid)
        case .onSolid16OnSolid:
            return RGBA.mix(roles.onSolid[theme], .clear, fraction: 0.16).over(solid)
        case .onSolid25OnSolid:
            return RGBA.mix(roles.onSolid[theme], .clear, fraction: 0.25).over(solid)
        case .onSolid12OverWashOnSolid:
            return RGBA.mix(roles.onSolid[theme], .clear, fraction: 0.12).over(wash.over(solid))
        case .missLine:
            return RGBA.mix(roles.mark[theme], roles.tint[theme], fraction: 0.78)
        case .tint85Mark:
            return RGBA.mix(roles.tint[theme], roles.mark[theme], fraction: 0.85)
        case .tint92Mark:
            return RGBA.mix(roles.tint[theme], roles.mark[theme], fraction: 0.92)
        case .tint90Ink:
            return RGBA.mix(roles.tint[theme], roles.ink[theme], fraction: 0.9)
        case .surface65OnTint:
            return RGBA.mix(NeutralTokens.surface[theme], .clear, fraction: 0.65).over(roles.tint[theme])
        }
    }
}

/// The opaque composites of 10 §3.4: each depends only on the label and the
/// theme, and is what check-tokens measured where a contrast depends on one.
public enum LabelComposite: String, CaseIterable, Sendable {
    /// `--on-solid-wash` over the solid: an icon circle, nudges, a pick on a
    /// card, RepeatForm's panel.
    case washOnSolid
    /// `--on-solid-wash-2` over the solid: the Off your profile pill.
    case wash2OnSolid
    /// `--l-glass` over the solid: an unselected answer or pick on a card.
    case glassOnSolid
    /// `--l-on-solid-line` over the solid: an outline button on a card.
    case onSolidLineOnSolid
    /// `--l-on-solid` at 16% over the solid: SolidHero's icon circle.
    case onSolid16OnSolid
    /// `--l-on-solid` at 25% over the solid: ProgressBar's on-solid track.
    case onSolid25OnSolid
    /// `--l-on-solid` at 12% over the wash over the solid: RepeatForm's row.
    case onSolid12OverWashOnSolid
    /// `color-mix(--l-mark 78%, --l-tint)`: DayBoxes' missed outline.
    case missLine
    /// `color-mix(--l-tint 85%, --l-mark)`: TrackerRow's tint action, hovered or pressed.
    case tint85Mark
    /// `color-mix(--l-tint 92%, --l-mark)`: a Tile, hovered or pressed.
    case tint92Mark
    /// `color-mix(--l-tint, --l-ink 10%)`: RatingInput's cursor on a page.
    case tint90Ink
    /// `--surface` at 65% over the tint: TileSession's row.
    case surface65OnTint
}

/// One pair of check-tokens.mjs's list: a foreground (one token, a stack top
/// first, or a label's swatch) on a background (one token or a stack), with
/// its minimum ratio.
public struct ContrastPair: Sendable, Hashable {
    /// CSS names, top first; `["swatch"]` for a swatch.
    public let fg: [String]
    /// CSS names, top first; the last is opaque.
    public let bg: [String]
    public let min: Double
    /// Checked for each of the seven labels.
    public let labels: Bool
    /// The label's solid, or its ring over the solid, whichever contrasts more.
    public let swatch: Bool
    public let note: String?

    public init(fg: [String], bg: [String], min: Double, labels: Bool = false, swatch: Bool = false, note: String? = nil) {
        self.fg = fg
        self.bg = bg
        self.min = min
        self.labels = labels
        self.swatch = swatch
        self.note = note
    }
}

/// One evaluated check: a pair in a theme (and for a label).
public struct ContrastCheck: Sendable, Hashable {
    public let pair: ContrastPair
    public let theme: ThemedColor.Theme
    public let label: TrackerLabel?
    /// The foreground as measured (composited over the background); for a
    /// swatch, the solid.
    public let fg: RGBA
    /// For a swatch, its ring over the solid.
    public let ring: RGBA?
    public let bg: RGBA
    public let ratio: Double

    public var passes: Bool { ratio >= pair.min }
}

public enum ContrastPairs {
    static let neutralSurfaces = ["--page", "--canvas", "--surface", "--sunken", "--fill", "--fill-2", "--fill-3", "--fill-on", "--raised", "--chip-fill"]
    /// Where `--faint` and `--icon-dim` may sit.
    static let quietSurfaces = ["--page", "--canvas", "--surface", "--sunken"]
    static let checkinSurfaces = ["--checkin", "--checkin-page", "--checkin-chip", "--checkin-raised", "--checkin-strip", "--checkin-sidebar"]

    /// check-tokens.mjs's pairs, in its order (122 pairs).
    public static let all: [ContrastPair] = {
        var pairs: [ContrastPair] = []
        func add(_ fg: [String], _ bg: [String], _ min: Double, labels: Bool = false, swatch: Bool = false, note: String? = nil) {
            pairs.append(ContrastPair(fg: fg, bg: bg, min: min, labels: labels, swatch: swatch, note: note))
        }
        let text = Contrast.text
        let ui = Contrast.ui

        // Text on the neutral surfaces.
        for t in ["--ink", "--ink-2", "--ink-3", "--dim"] { for s in neutralSurfaces { add([t], [s], text) } }
        add(["--ink-2"], ["--avatar"], text, note: "avatar initials")
        for t in ["--faint", "--placeholder"] { for s in quietSurfaces { add([t], [s], text) } }
        add(["--on-ink"], ["--ink"], text, note: "text on an ink button")
        add(["--kbd-ink"], ["--kbd-bg"], text, note: "kbd")

        // Label roles (each label, both themes).
        for t in ["--ink", "--ink-2", "--dim", "--l-ink", "--l-ink-deep"] { add([t], ["--l-tint"], text, labels: true) }
        add(["--l-on-solid"], ["--l-solid"], text, labels: true)
        add(["--l-on-solid"], ["--on-solid-wash", "--l-solid"], text, labels: true, note: "chip or pick on a card")
        add(["--l-on-solid"], ["--on-solid-wash-2", "--l-solid"], text, labels: true, note: "pill on a card")
        add(["--l-on-solid"], ["--l-glass", "--l-solid"], text, labels: true, note: "unselected answer")
        add(["--l-on-solid-dim"], ["--l-solid"], text, labels: true, note: "hint on a card")
        add(["--l-on-white"], ["--white"], text, labels: true, note: "selected pick, Log button")

        // The check-in surface.
        for t in ["--checkin-ink", "--checkin-ink-2", "--checkin-dim", "--checkin-faint"] {
            for s in checkinSurfaces { add([t], [s], text) }
        }
        add(["--checkin-kbd-ink"], ["--checkin-key"], text, note: "kbd on dark")
        add(["--checkin-on-ink"], ["--checkin-on"], text, note: "the white Start button")
        add(["--checkin-sidebar-go-ink"], ["--checkin-sidebar-go", "--checkin-sidebar"], text, note: "the sidebar check-in's Start")

        // Non-text roles, 3:1.
        for s in quietSurfaces { add(["--line-field"], [s], ui, note: "field outline (spec 10.1)") }
        for s in quietSurfaces { add(["--icon-dim"], [s], ui, note: "chevron, inactive icon") }
        for s in ["--page", "--canvas", "--surface", "--sunken", "--fill", "--fill-2", "--fill-on"] {
            add(["--focus"], [s], ui, note: "focus ring")
        }
        for s in ["--checkin", "--checkin-page", "--checkin-chip", "--checkin-raised"] {
            add(["--checkin-focus"], [s], ui, note: "focus ring on dark")
        }
        add(["--l-on-solid"], ["--l-solid"], ui, labels: true, note: "focus ring on a card")
        add(["--l-on-solid-line", "--l-solid"], ["--l-solid"], ui, labels: true, note: "outline button on a card")
        add(["--checkin-track"], ["--checkin-page"], ui, note: "progress still to come")
        add(["--white"], ["--checkin-page"], ui, note: "progress done")
        add(["--l-bright"], ["--checkin-page"], ui, labels: true, note: "progress current")
        add(["--l-dot"], ["--checkin-chip"], ui, labels: true, note: "queue chip dot")
        add(["--l-mark"], ["--l-tint"], ui, labels: true, note: "bars, lines, rings on a tile")
        for s in ["--page", "--surface", "--canvas"] {
            add(["--l-mark"], [s], ui, labels: true, note: "a line or bar on a page or panel (TrendLine, HBar rows)")
        }
        add(["--ink"], ["--l-tint"], ui, labels: true, note: "focus ring on a tile")
        for s in ["--page", "--surface", "--canvas"] {
            add(["swatch"], [s], ui, labels: true, swatch: true, note: "solid plus its ring")
        }
        return pairs
    }()

    /// Pairs the app draws that check-tokens.mjs does not list, asserted
    /// separately so the parity count stays 520: a route's `--l-mark` on
    /// `--sunken` in the import sheet's rows (10 §3.7, C-new-10-4).
    public static let iosOnly: [ContrastPair] = [
        ContrastPair(fg: ["--l-mark"], bg: ["--sunken"], min: Contrast.ui, labels: true, note: "a route in the import sheet's rows"),
    ]

    /// check-tokens' decorative pairs: printed, never asserted.
    public static let decorative: [(fg: String, bg: String)] = [
        ("--rule", "--surface"), ("--line", "--surface"), ("--line-strong", "--sunken"), ("--line-dash", "--surface"),
        ("--grabber", "--surface"), ("--fill", "--page"), ("--sunken", "--surface"),
    ]

    /// check-tokens' `evalPair`: a swatch takes the larger of the solid's and
    /// its ring-over-solid's ratio; a stacked foreground is composited down to
    /// its opaque bottom; a single foreground is composited over the
    /// background. Nil when a name does not resolve.
    public static func evaluate(_ pair: ContrastPair, theme: ThemedColor.Theme, label: TrackerLabel?) -> ContrastCheck? {
        guard let bg = Contrast.color(stack: pair.bg, theme: theme, label: label) else { return nil }
        if pair.swatch {
            guard let solid = Contrast.color(stack: ["--l-solid"], theme: theme, label: label),
                  let ringColor = Contrast.color("--l-ring", theme: theme, label: label) else { return nil }
            let ring = ringColor.over(solid)
            let ratio = max(Contrast.ratio(solid, bg), Contrast.ratio(ring, bg))
            return ContrastCheck(pair: pair, theme: theme, label: label, fg: solid, ring: ring, bg: bg, ratio: ratio)
        }
        let fg: RGBA
        if pair.fg.count > 1 {
            guard let stacked = Contrast.color(stack: pair.fg, theme: theme, label: label) else { return nil }
            fg = stacked
        } else {
            guard let name = pair.fg.first, let single = Contrast.color(name, theme: theme, label: label) else { return nil }
            fg = single.over(bg)
        }
        return ContrastCheck(pair: pair, theme: theme, label: label, fg: fg, ring: nil, bg: bg, ratio: Contrast.ratio(fg, bg))
    }

    /// Every check of `pairs`, in check-tokens' order: each theme, each pair,
    /// and for a label pair each label in Swatches order. A pair whose names
    /// do not resolve is left out (ContrastTests counts them).
    public static func checks(_ pairs: [ContrastPair] = all) -> [ContrastCheck] {
        var out: [ContrastCheck] = []
        for theme in ThemedColor.Theme.allCases {
            for pair in pairs {
                if pair.labels {
                    for label in TrackerLabel.allCases {
                        if let check = evaluate(pair, theme: theme, label: label) { out.append(check) }
                    }
                } else if let check = evaluate(pair, theme: theme, label: nil) {
                    out.append(check)
                }
            }
        }
        return out
    }
}
