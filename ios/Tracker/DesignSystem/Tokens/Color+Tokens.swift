// Concept D's colours as SwiftUI colours (docs/ios/port/10-design-system.md
// §3.1 to §3.5; `src/ui/tokens.css`). Every number comes from TrackerKit's
// `NeutralTokens` and `LabelTokens`, which `ios/Tools/export-tokens.mjs`
// writes from the web's file; nothing here holds one.
//
// Each colour answers for light and dark by itself, so a view never asks which
// it is in, and never forces `.colorScheme` on a part of the page that reads
// these: the check-in's dark ink is a colour, not dark mode (§3.1).

import SwiftUI
import Synchronization
import TrackerKit
import UIKit

extension Color {
    /// A token's light and dark value as one colour. `nonisolated`: the
    /// system resolves a dynamic colour on whichever thread draws it, and a
    /// main-actor closure would stop the app there (00 §6.4, no. 16).
    nonisolated init(_ token: ThemedColor) {
        self.init(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? token.dark : token.light
            return UIColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: c.a)
        })
    }

    /// A token, and the stronger one that takes its place while Increase
    /// Contrast is on. The web has no such setting; these are its own tokens.
    nonisolated init(_ token: ThemedColor, stronger: ThemedColor) {
        self.init(uiColor: UIColor { traits in
            let token = traits.accessibilityContrast == .high ? stronger : token
            let c = traits.userInterfaceStyle == .dark ? token.dark : token.light
            return UIColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: c.a)
        })
    }
}

// MARK: - Neutrals

/// The colours that don't belong to a tracker (§3.2). A tracker's own are
/// `label.palette`.
nonisolated enum Palette {
    // MARK: The spectrum

    /// The ring of Any colour (web D-37): a conic gradient's stops, from the
    /// top and clockwise. Paint, not a role, and the same in light and dark.
    static let spectrum: [Color] = NeutralTokens.spectrum.map { Color(ThemedColor($0)) }

    // MARK: Surfaces

    /// The page on iPhone.
    static let page = Color(NeutralTokens.page)
    /// The spec's name for the page.
    static var paper: Color { page }
    /// The page on iPad.
    static let canvas = Color(NeutralTokens.canvas)
    /// Cards, panels, the sidebar.
    static let surface = Color(NeutralTokens.surface)
    /// Radio cards, the reply field, bar tracks, the level card.
    static let sunken = Color(NeutralTokens.sunken)
    /// Secondary buttons, icon buttons, the segmented track on iPhone.
    static let fill = Color(NeutralTokens.fill)
    /// The segmented track on iPad.
    static let fill2 = Color(NeutralTokens.fill2)
    /// A segmented track or a badge on a sunken card.
    static let fill3 = Color(NeutralTokens.fill3)
    /// The active sidebar item, a done step's disc.
    static let fillOn = Color(NeutralTokens.fillOn)
    /// A chip radio: sunken in light, lifted in dark.
    static let chipFill = Color(NeutralTokens.chipFill)
    /// The raised selected segment.
    static let raised = Color(NeutralTokens.raised)
    /// An avatar with no picture. People are never coloured.
    static let avatar = Color(NeutralTokens.avatar)
    /// White in both themes: Start, picks and done segments on dark.
    static let white = Color(NeutralTokens.white)

    // MARK: Lines

    /// Hairlines, row separators, empty ledger cells. Decorative.
    static let rule = Color(NeutralTokens.rule, stronger: NeutralTokens.lineDash)
    /// Card and control outlines, the raised segment's ring.
    static let line = Color(NeutralTokens.line, stronger: NeutralTokens.lineField)
    /// A key hint's bottom edge, the level bar's track.
    static let lineStrong = Color(NeutralTokens.lineStrong, stronger: NeutralTokens.lineField)
    /// Text-field and quick-pick outlines: 3:1 on what they sit on.
    static let lineField = Color(NeutralTokens.lineField, stronger: NeutralTokens.dim)
    /// The dashed "still to come" outline. Decorative: the cell says it in words.
    static let lineDash = Color(NeutralTokens.lineDash, stronger: NeutralTokens.lineField)
    /// A sheet's grabber, where a custom panel draws its own.
    static let grabber = Color(NeutralTokens.grabber)

    // MARK: Text and icons

    /// Text, primary buttons, selected rings, focus.
    static let ink = Color(NeutralTokens.ink)
    /// Text on an ink button.
    static let onInk = Color(NeutralTokens.onInk)
    /// An avatar's initials, body text on a tint.
    static let ink2 = Color(NeutralTokens.ink2)
    /// Strong secondary text, inactive navigation.
    static let ink3 = Color(NeutralTokens.ink3)
    /// Secondary text, captions, meta.
    static let dim = Color(NeutralTokens.dim, stronger: NeutralTokens.ink3)
    /// The lowest text colour: only on `page`, `canvas`, `surface` and `sunken`.
    static let faint = Color(NeutralTokens.faint, stronger: NeutralTokens.ink3)
    /// A field's placeholder.
    static var placeholder: Color { faint }
    /// Chevrons and inactive icons only, never text.
    static let iconDim = Color(NeutralTokens.iconDim, stronger: NeutralTokens.dim)
    /// A step still to do, beside the ink of the ones done. The same while
    /// Increase Contrast is on: darker, the two would look alike.
    static let stepTodo = Color(NeutralTokens.iconDim)

    // MARK: Key hints

    static var kbdBg: Color { fill }
    static var kbdEdge: Color { lineStrong }
    static var kbdInk: Color { ink3 }

    // MARK: The check-in

    /// The hero on Home, the sidebar's Start.
    static let checkin = Color(NeutralTokens.checkin)
    /// The check-in flow's page.
    static let checkinPage = Color(NeutralTokens.checkinPage)
    /// Side panels in the iPad check-in.
    static let checkinRaised = Color(NeutralTokens.checkinRaised)
    /// Queue chips on the hero, the current queue row.
    static let checkinChip = Color(NeutralTokens.checkinChip)
    /// The undo strip.
    static let checkinStrip = Color(NeutralTokens.checkinStrip)
    /// A key hint on dark.
    static let checkinKey = Color(NeutralTokens.checkinKey)
    /// Progress segments still to come: 3:1 on the page.
    static let checkinTrack = Color(NeutralTokens.checkinTrack)
    /// Text on dark.
    static let checkinInk = Color(NeutralTokens.checkinInk)
    /// Queue rows not yet current.
    static let checkinInk2 = Color(NeutralTokens.checkinInk2)
    /// Secondary text on dark.
    static let checkinDim = Color(NeutralTokens.checkinDim, stronger: NeutralTokens.checkinInk2)
    /// Tertiary text on dark.
    static let checkinFaint = Color(NeutralTokens.checkinFaint, stronger: NeutralTokens.checkinInk2)
    /// A key hint's text on dark.
    static let checkinKbdInk = Color(NeutralTokens.checkinKbdInk)
    /// The white Start button, the same in both themes.
    static let checkinOn = Color(NeutralTokens.checkinOn)
    /// Its text.
    static let checkinOnInk = Color(NeutralTokens.checkinOnInk)
    /// Focus on dark.
    static let checkinFocus = Color(NeutralTokens.checkinFocus)
    /// The sidebar's "6 to go · Start": in dark the sidebar is the surface's
    /// grey, so this lifts to the chip's.
    static let checkinSidebar = Color(NeutralTokens.checkinSidebar)
    /// What its Start sits on: nothing in light, the hero's white in dark.
    static let checkinSidebarGo = Color(NeutralTokens.checkinSidebarGo)
    /// The word Start there.
    static let checkinSidebarGoInk = Color(NeutralTokens.checkinSidebarGoInk)

    // The spec's older names for the same colours.
    static var night: Color { checkin }
    static var nightRaised: Color { checkinRaised }
    static var nightChip: Color { checkinChip }
    static var nightStrip: Color { checkinStrip }
    static var nightKey: Color { checkinKey }
    static var nightTrack: Color { checkinTrack }
    static var nightDim: Color { checkinDim }
    static var nightFaint: Color { checkinFaint }

    // MARK: The app's mark

    // A picture, so each is the same in light and dark (§3.6; D-42). The app
    // draws the mark from an image `ios/Tools/export-mark.mjs` renders in
    // these, so no view reads them; they are here because every token of the
    // web's has its colour.
    /// The front sheet.
    static let brandSheet = Color(NeutralTokens.brandSheet)
    /// The sheet of paper behind it.
    static let brandPaper = Color(NeutralTokens.brandPaper)
    /// The last sheet.
    static let brandPaperFar = Color(NeutralTokens.brandPaperFar)
    /// A cell that isn't filled.
    static let brandCell = Color(NeutralTokens.brandCell)
    /// The rows, top to bottom.
    static let brandBrick = Color(NeutralTokens.brandBrick)
    static let brandMustard = Color(NeutralTokens.brandMustard)
    static let brandMoss = Color(NeutralTokens.brandMoss)
    static let brandSlate = Color(NeutralTokens.brandSlate)
    static let brandPlum = Color(NeutralTokens.brandPlum)
    /// Under each sheet, drawn at half strength.
    static let brandShadow = Color(NeutralTokens.brandShadow)

    // MARK: On a tracker's solid

    /// Chips, nudge buttons and unselected picks on a solid.
    static let onSolidWash = Color(NeutralTokens.onSolidWash)
    /// The "Off your profile" pill on a card.
    static let onSolidWash2 = Color(NeutralTokens.onSolidWash2)

    // MARK: Focus and depth

    /// Keyboard focus on a page; `checkinFocus` and `onSolid` elsewhere.
    static var focus: Color { ink }
    /// The dimming behind a custom overlay. A system sheet draws its own.
    static let scrim = Color(NeutralTokens.scrim)
    /// The ring a solid gets on a surface in dark, where no label is set (the
    /// sidebar's mark); with a label, `palette.ring` through `.solidRing(in:)`.
    static let solidRing = Color(NeutralTokens.solidRing)

    // The colours of the shadows `Depth` draws.
    static let raisedShadow = Color(NeutralTokens.raisedShadow)
    static let sheetShadow = Color(NeutralTokens.sheetShadow)
    static let dialogShadow = Color(NeutralTokens.dialogShadow)
    static let cardShadow = Color(NeutralTokens.cardShadow)
}

// MARK: - A tracker's colours

/// One label's fifteen roles (§3.3), the `--l-*` roles of the web. Read them
/// from the environment:
///
///     @Environment(\.trackerLabel) private var label
///     … label.palette.tint
nonisolated struct LabelPalette: Sendable {
    /// The check-in card, a swatch, a bar, a progress fill, an icon tile, a
    /// done day in the month, a ledger dot.
    let solid: Color
    /// Text and icons on the solid (white, or ink on mustard), and the focus
    /// tint there.
    let onSolid: Color
    /// Secondary text on the solid: a card's hint, day letters on a card.
    let onSolidDim: Color
    /// An outline button's or a field's outline on the solid (3:1).
    let onSolidLine: Color
    /// Label-coloured text on a white pick or button on the solid.
    let onWhite: Color
    /// The unselected answer or pick on a card.
    let glass: Color
    /// Tiles, chips, ledger cells, your row in the standings, a pick on a page.
    let tint: Color
    /// Text on the tint.
    let ink: Color
    /// The strongest label text on the tint: a tile's unit and note, a quote.
    let inkDeep: Color
    /// Bars, lines, rings and filled day boxes on the tint or a page (3:1).
    let mark: Color
    /// Empty-day stubs, ring tracks, goal and baseline lines, days to come.
    /// Decorative.
    let soft: Color
    /// Other people's bars in the standings, a second category's shade.
    let mid: Color
    /// The dot of a queue chip on the dark hero and of a question to come.
    let dot: Color
    /// The current progress segment and chart marks on the check-in's page.
    let bright: Color
    /// The inner ring a solid needs on a surface: mustard's outline in light,
    /// a faint white on every label in dark. Draw it with `.solidRing(in:)`.
    let ring: Color

    init(_ colors: LabelColors) {
        solid = Color(colors.solid)
        onSolid = Color(colors.onSolid)
        onSolidDim = Color(colors.onSolidDim)
        onSolidLine = Color(colors.onSolidLine)
        onWhite = Color(colors.onWhite)
        glass = Color(colors.glass)
        tint = Color(colors.tint)
        ink = Color(colors.ink)
        inkDeep = Color(colors.inkDeep)
        mark = Color(colors.mark)
        soft = Color(colors.soft)
        mid = Color(colors.mid)
        dot = Color(colors.dot)
        bright = Color(colors.bright)
        ring = Color(colors.ring)
    }

    subscript(_ role: LabelRole) -> Color {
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

    /// One label's palette and its mixes of §3.4, made once.
    fileprivate struct Made: Sendable {
        let palette: LabelPalette
        let mixes: [LabelComposite: Color]

        init(_ label: TrackerLabel) {
            palette = LabelPalette(LabelTokens.colors(label))
            mixes = Dictionary(uniqueKeysWithValues: LabelComposite.allCases.map { kind in
                (kind, Color(ThemedColor(
                    light: Contrast.composite(kind, label: label, theme: .light),
                    dark: Contrast.composite(kind, label: label, theme: .dark))))
            })
        }
    }

    /// The seven named labels'.
    fileprivate static let named = Dictionary(uniqueKeysWithValues: TrackerLabel.allCases.map { ($0, Made($0)) })

    /// A colour of an owner's own (D-37): its roles are worked out by
    /// TrackerKit's `CustomColor`, once per hex. The colour sheet makes one
    /// for every colour dragged over, so the store is emptied when it is full.
    fileprivate static let custom = Mutex<[TrackerLabel: Made]>([:])
    private static let customLimit = 96

    fileprivate static func made(_ label: TrackerLabel) -> Made {
        if let made = named[label] { return made }
        return custom.withLock { store in
            if let made = store[label] { return made }
            let made = Made(label)
            if store.count >= customLimit { store.removeAll(keepingCapacity: true) }
            store[label] = made
            return made
        }
    }
}

extension TrackerLabel {
    /// This label's colours: one of the seven's, or a hex's own.
    nonisolated var palette: LabelPalette { LabelPalette.made(self).palette }

    /// One of the mixes of §3.4 as a solid colour: `.tint85Mark` is a tinted
    /// action while it is pressed, `.missLine` the outline of a missed day.
    /// The washes and glasses are also colours of their own (`palette.glass`,
    /// `Palette.onSolidWash`); use a mix where the ground isn't behind it.
    nonisolated func mix(_ kind: LabelComposite) -> Color { LabelPalette.made(self).mixes[kind] ?? palette.tint }

    /// A colour of a person's own (D-37), for the previews and the gallery.
    nonisolated static let ownSample = TrackerLabel.custom("#C2267A") ?? .grey
}

extension Color {
    /// CSS's `color-mix(in srgb, first p%, second)`: a hover's or a press's
    /// shade, mixed where it is used (§3.4). `Color.mix`'s own default space
    /// gives another colour.
    nonisolated static func cssMix(_ first: Color, _ share: Double, _ second: Color) -> Color {
        second.mix(with: first, by: share, in: .device)
    }
}
