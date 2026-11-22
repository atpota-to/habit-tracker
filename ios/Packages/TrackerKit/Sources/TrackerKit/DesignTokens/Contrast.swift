import Foundation

// The contrast check of scripts/design/check-tokens.mjs (10 §3.7) and the
// mixed colours of 10 §3.4, over the generated token files.

/// WCAG 2 relative luminance and contrast ratio, as `check-tokens.mjs`
/// computes them.
public enum Contrast {
    /// The least ratio for text (WCAG 1.4.3, AA).
    public static let text = 4.5
    /// The least ratio for what is not text: field outlines, icons, focus
    /// rings, marks, swatches (WCAG 1.4.11).
    public static let nonText = 3.0

    /// Relative luminance from 0 (black) to 1 (white). The alpha is not
    /// read: draw a translucent colour `over` what is behind it first.
    public static func luminance(_ c: RGBA) -> Double {
        func linear(_ channel: Double) -> Double {
            let v = channel / 255
            return v <= 0.04045 ? v / 12.92 : pow((v + 0.055) / 1.055, 2.4)
        }
        return 0.2126 * linear(c.r) + 0.7152 * linear(c.g) + 0.0722 * linear(c.b)
    }

    /// The contrast ratio of two opaque colours, 1 to 21, whichever is lighter.
    public static func contrastRatio(_ a: RGBA, _ b: RGBA) -> Double {
        let la = luminance(a)
        let lb = luminance(b)
        return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
    }
}

// MARK: - Composites (10 §3.4)

/// The colours the web mixes from a label's roles, by where they are drawn
/// (10 §3.4, in the table's order). `LabelTokens.composite` gives each as the
/// opaque colour that ends up on screen.
public enum CompositeKind: String, CaseIterable, Sendable {
    /// `onSolidWash` on the solid: an icon circle, nudges, a pick on a card,
    /// the RepeatForm panel.
    case washOnSolid
    /// `onSolidWash2` on the solid: the "Off your profile" pill.
    case wash2OnSolid
    /// `glass` on the solid: an unselected answer or pick on a card.
    case glassOnSolid
    /// `onSolidLine` on the solid: an outline button on a card.
    case onSolidLineOnSolid
    /// `onSolid` at 16% on the solid: the SolidHero icon circle.
    case onSolid16OnSolid
    /// `onSolid` at 25% on the solid: the ProgressBar track on a solid.
    case onSolid25OnSolid
    /// `onSolid` at 12% on the wash on the solid: a RepeatForm row.
    case onSolid12OverWashOnSolid
    /// 78% `mark` and the rest `tint`: the DayBoxes missed outline.
    case missLine
    /// 85% `tint` and the rest `mark`: a TrackerRow tint action, hovered or
    /// pressed.
    case tint85Mark
    /// 92% `tint` and the rest `mark`: a Tile, hovered or pressed.
    case tint92Mark
    /// 90% `tint` and the rest `ink`: the RatingInput cursor on a page.
    case tint90Ink
    /// `surface` at 65% on the tint: a TileSession row.
    case surface65OnTint
}

extension LabelTokens {
    /// One of the mixed colours of 10 §3.4 for a label and a theme: the CSS
    /// stack of `ios/Tools/export-tokens.mjs`'s `COMPOSITES`, drawn bottom up
    /// and put on the 8-bit grid (`RGBA.onGrid`). Opaque.
    ///
    /// Use these where a contrast check depends on the colour; a view may
    /// also draw the layers themselves, which is what the web does.
    public static func composite(_ kind: CompositeKind, label: TrackerLabel, theme: TokenTheme) -> RGBA {
        let l = colors(for: label)
        let solid = l.solid[theme]
        let tint = l.tint[theme]
        let mark = l.mark[theme]
        let wash = NeutralTokens.onSolidWash[theme]
        // color-mix(in srgb, c share%, transparent): c, thinned to its share.
        func thinned(_ c: RGBA, _ share: Double) -> RGBA {
            RGBA.mix(c, .clear, fraction: 1 - share)
        }
        // color-mix(in srgb, first share%, second).
        func mixed(_ first: RGBA, _ share: Double, _ second: RGBA) -> RGBA {
            RGBA.mix(first, second, fraction: 1 - share)
        }
        let drawn: RGBA
        switch kind {
        case .washOnSolid: drawn = wash.over(solid)
        case .wash2OnSolid: drawn = NeutralTokens.onSolidWash2[theme].over(solid)
        case .glassOnSolid: drawn = l.glass[theme].over(solid)
        case .onSolidLineOnSolid: drawn = l.onSolidLine[theme].over(solid)
        case .onSolid16OnSolid: drawn = thinned(l.onSolid[theme], 0.16).over(solid)
        case .onSolid25OnSolid: drawn = thinned(l.onSolid[theme], 0.25).over(solid)
        case .onSolid12OverWashOnSolid: drawn = thinned(l.onSolid[theme], 0.12).over(wash.over(solid))
        case .missLine: drawn = mixed(mark, 0.78, tint)
        case .tint85Mark: drawn = mixed(tint, 0.85, mark)
        case .tint92Mark: drawn = mixed(tint, 0.92, mark)
        case .tint90Ink: drawn = mixed(tint, 0.90, l.ink[theme])
        case .surface65OnTint: drawn = thinned(NeutralTokens.surface[theme], 0.65).over(tint)
        }
        // The bottom layer is opaque, so what is drawn is: say so exactly.
        let grid = drawn.onGrid
        return RGBA(r: grid.r, g: grid.g, b: grid.b)
    }
}

// MARK: - The pairs (10 §3.7)

/// A colour a contrast pair names: a neutral token, or a role of the label
/// the pair is checked for.
public enum ContrastColor: Sendable, Hashable {
    case neutral(NeutralToken)
    case role(LabelRole)

    /// `--ink`, `--l-tint`: the name `check-tokens.mjs` prints.
    public var cssName: String {
        switch self {
        case .neutral(let token): token.rawValue
        case .role(let role): "--l-\(role.rawValue)"
        }
    }

    /// The colour in a theme. A role with no label is grey's, as an element
    /// with no `data-label` reads the roles on the web.
    public func resolved(theme: TokenTheme, label: TrackerLabel?) -> RGBA {
        switch self {
        case .neutral(let token): token.color[theme]
        case .role(let role): LabelTokens.colors(for: label ?? .grey)[role][theme]
        }
    }
}

/// One line of the contrast check: what is drawn, on what, and the least
/// ratio it must reach in both themes.
public struct ContrastPair: Sendable, Hashable {
    /// What is measured, top layer first. One colour is drawn over the
    /// background when it is translucent; several are a stack of their own
    /// with an opaque bottom. Empty for a swatch.
    public var foreground: [ContrastColor]
    /// What it sits on, top layer first; the bottom layer is opaque.
    public var background: [ContrastColor]
    /// `Contrast.text` or `Contrast.nonText`.
    public var minimum: Double
    /// Checked once for each of the seven labels, not once.
    public var eachLabel: Bool
    /// The swatch row: a label's solid or the ring drawn on it, whichever
    /// stands out more from the background.
    public var isSwatch: Bool
    /// What the pair is for, in `check-tokens.mjs`'s words.
    public var note: String?

    public init(
        foreground: [ContrastColor], background: [ContrastColor], minimum: Double,
        eachLabel: Bool = false, isSwatch: Bool = false, note: String? = nil
    ) {
        self.foreground = foreground
        self.background = background
        self.minimum = minimum
        self.eachLabel = eachLabel
        self.isSwatch = isSwatch
        self.note = note
    }

    /// "--ink on --page", "--l-on-solid on --on-solid-wash over --l-solid",
    /// "swatch on --page": the name `check-tokens.mjs` prints.
    public var name: String {
        let first = isSwatch ? "swatch" : (foreground.first?.cssName ?? "")
        return "\(first) on \(background.map(\.cssName).joined(separator: " over "))"
    }

    /// The background as drawn: the stack, bottom up.
    public func backgroundColor(theme: TokenTheme, label: TrackerLabel?) -> RGBA {
        Self.stack(background, theme: theme, label: label)
    }

    /// What is measured against the background, as drawn. For a swatch this
    /// is the label's solid; `ratio` also weighs its ring.
    public func foregroundColor(theme: TokenTheme, label: TrackerLabel?) -> RGBA {
        if isSwatch { return ContrastColor.role(.solid).resolved(theme: theme, label: label) }
        if foreground.count > 1 { return Self.stack(foreground, theme: theme, label: label) }
        guard let only = foreground.first else { return .clear }
        return only.resolved(theme: theme, label: label).over(backgroundColor(theme: theme, label: label))
    }

    /// The contrast ratio in a theme, for a label when the pair names a role.
    public func ratio(theme: TokenTheme, label: TrackerLabel?) -> Double {
        let bg = backgroundColor(theme: theme, label: label)
        let fg = foregroundColor(theme: theme, label: label)
        guard isSwatch else { return Contrast.contrastRatio(fg, bg) }
        let ring = ContrastColor.role(.ring).resolved(theme: theme, label: label).over(fg)
        return max(Contrast.contrastRatio(fg, bg), Contrast.contrastRatio(ring, bg))
    }

    /// `check-tokens.mjs#colorOf`: the layers drawn bottom up. The bottom one
    /// is opaque (`ContrastTests` holds every pair to that, where the JS
    /// throws).
    private static func stack(_ layers: [ContrastColor], theme: TokenTheme, label: TrackerLabel?) -> RGBA {
        let colors = layers.map { $0.resolved(theme: theme, label: label) }
        guard var acc = colors.last else { return .clear }
        for top in colors.dropLast().reversed() { acc = top.over(acc) }
        return acc
    }
}

/// The pair list of `scripts/design/check-tokens.mjs`, in its order (10 §3.7).
/// Checked in both themes, a label pair for all seven labels, it is 260
/// checks a theme and 520 in all.
public enum ContrastPairs {
    /// One pair measured in one theme, for one label where it names a role.
    public struct Check: Sendable, Hashable {
        public var pair: ContrastPair
        public var theme: TokenTheme
        public var label: TrackerLabel?
        public var ratio: Double

        public var passes: Bool { ratio >= pair.minimum }
        /// "light", "dark mustard": where `check-tokens.mjs` says it measured.
        public var place: String { label.map { "\(theme.rawValue) \($0.rawValue)" } ?? theme.rawValue }
    }

    static let neutralSurfaces: [NeutralToken] = [
        .page, .canvas, .surface, .sunken, .fill, .fill2, .fill3, .fillOn, .raised, .chipFill,
    ]
    /// Where `faint` and `iconDim` may sit.
    static let quietSurfaces: [NeutralToken] = [.page, .canvas, .surface, .sunken]
    static let checkinSurfaces: [NeutralToken] = [
        .checkin, .checkinPage, .checkinChip, .checkinRaised, .checkinStrip, .checkinSidebar,
    ]

    /// Every pair, in the order `check-tokens.mjs` adds them.
    public static let all: [ContrastPair] = {
        var pairs: [ContrastPair] = []
        func n(_ token: NeutralToken) -> [ContrastColor] { [.neutral(token)] }
        func l(_ role: LabelRole) -> [ContrastColor] { [.role(role)] }
        func add(_ fg: [ContrastColor], _ bg: [ContrastColor], _ minimum: Double, labels: Bool = false, _ note: String? = nil) {
            pairs.append(ContrastPair(foreground: fg, background: bg, minimum: minimum, eachLabel: labels, note: note))
        }
        let text = Contrast.text
        let ui = Contrast.nonText

        // Text on the neutral surfaces.
        for t in [NeutralToken.ink, .ink2, .ink3, .dim] {
            for s in neutralSurfaces { add(n(t), n(s), text) }
        }
        add(n(.ink2), n(.avatar), text, "avatar initials")
        for t in [NeutralToken.faint, .placeholder] {
            for s in quietSurfaces { add(n(t), n(s), text) }
        }
        add(n(.onInk), n(.ink), text, "text on an ink button")
        add(n(.kbdInk), n(.kbdBg), text, "kbd")

        // Label roles (each label, both themes).
        for t in [n(.ink), n(.ink2), n(.dim), l(.ink), l(.inkDeep)] { add(t, l(.tint), text, labels: true) }
        add(l(.onSolid), l(.solid), text, labels: true)
        add(l(.onSolid), n(.onSolidWash) + l(.solid), text, labels: true, "chip or pick on a card")
        add(l(.onSolid), n(.onSolidWash2) + l(.solid), text, labels: true, "pill on a card")
        add(l(.onSolid), l(.glass) + l(.solid), text, labels: true, "unselected answer")
        add(l(.onSolidDim), l(.solid), text, labels: true, "hint on a card")
        add(l(.onWhite), n(.white), text, labels: true, "selected pick, Log button")

        // The check-in surface.
        for t in [NeutralToken.checkinInk, .checkinInk2, .checkinDim, .checkinFaint] {
            for s in checkinSurfaces { add(n(t), n(s), text) }
        }
        add(n(.checkinKbdInk), n(.checkinKey), text, "kbd on dark")
        add(n(.checkinOnInk), n(.checkinOn), text, "the white Start button")
        add(n(.checkinSidebarGoInk), n(.checkinSidebarGo) + n(.checkinSidebar), text, "the sidebar check-in's Start")

        // Non-text roles, 3:1.
        for s in quietSurfaces { add(n(.lineField), n(s), ui, "field outline (spec 10.1)") }
        for s in quietSurfaces { add(n(.iconDim), n(s), ui, "chevron, inactive icon") }
        for s in [NeutralToken.page, .canvas, .surface, .sunken, .fill, .fill2, .fillOn] { add(n(.focus), n(s), ui, "focus ring") }
        for s in [NeutralToken.checkin, .checkinPage, .checkinChip, .checkinRaised] {
            add(n(.checkinFocus), n(s), ui, "focus ring on dark")
        }
        add(l(.onSolid), l(.solid), ui, labels: true, "focus ring on a card")
        add(l(.onSolidLine) + l(.solid), l(.solid), ui, labels: true, "outline button on a card")
        add(n(.checkinTrack), n(.checkinPage), ui, "progress still to come")
        add(n(.white), n(.checkinPage), ui, "progress done")
        add(l(.bright), n(.checkinPage), ui, labels: true, "progress current")
        add(l(.dot), n(.checkinChip), ui, labels: true, "queue chip dot")
        add(l(.mark), l(.tint), ui, labels: true, "bars, lines, rings on a tile")
        for s in [NeutralToken.page, .surface, .canvas] {
            add(l(.mark), n(s), ui, labels: true, "a line or bar on a page or panel (TrendLine, HBar rows)")
        }
        add(n(.ink), l(.tint), ui, labels: true, "focus ring on a tile")
        for s in [NeutralToken.page, .surface, .canvas] {
            pairs.append(ContrastPair(
                foreground: [], background: n(s), minimum: ui, eachLabel: true, isSwatch: true, note: "solid plus its ring"))
        }
        return pairs
    }()

    /// Pairs the JS prints and never asserts: decoration, not information.
    public static let decorative: [ContrastPair] = [
        (NeutralToken.rule, NeutralToken.surface), (.line, .surface), (.lineStrong, .sunken), (.lineDash, .surface),
        (.grabber, .surface), (.fill, .page), (.sunken, .surface),
    ].map { ContrastPair(foreground: [.neutral($0.0)], background: [.neutral($0.1)], minimum: 0) }

    /// Every pair measured in a theme: a label pair once for each label, in
    /// `TrackerLabel`'s order.
    public static func checks(theme: TokenTheme) -> [Check] {
        all.flatMap { pair -> [Check] in
            let labels: [TrackerLabel?] = pair.eachLabel ? TrackerLabel.allCases.map { $0 } : [nil]
            return labels.map { Check(pair: pair, theme: theme, label: $0, ratio: pair.ratio(theme: theme, label: $0)) }
        }
    }

    /// Both themes, light first: the whole of `check-tokens.mjs`'s contrast run.
    public static func checks() -> [Check] {
        TokenTheme.allCases.flatMap { checks(theme: $0) }
    }
}
