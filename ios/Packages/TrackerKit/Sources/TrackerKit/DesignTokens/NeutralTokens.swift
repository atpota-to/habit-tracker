// Generated from src/ui/tokens.css by ios/Tools/export-tokens.mjs (10 §3.2, §3.5).
// Never edit it: change the CSS, run the tool, commit both.

/// Every colour token that is not a label’s, in light and in dark, as raw sRGB
/// values (10 §3.2). The app makes a dynamic colour of each (`Palette`); a view
/// reads those and never these. Each line ends with the value as the spec
/// writes it, light then dark.
public enum NeutralTokens {
    // MARK: Neutrals

    /// `--page`: phone page background
    public static let page = ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 19, g: 18, b: 24)) // #FFFFFF / #131218
    /// `--paper`, another name for `--page`: spec 3.1 name for the same thing
    public static var paper: ThemedColor { page }
    /// `--canvas`: desktop page background
    public static let canvas = ThemedColor(light: RGBA(r: 247, g: 246, b: 250), dark: RGBA(r: 14, g: 13, b: 18)) // #F7F6FA / #0E0D12
    /// `--surface`: cards, panels, the sidebar
    public static let surface = ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 28, g: 27, b: 34)) // #FFFFFF / #1C1B22
    /// `--sunken`: radio cards, reply input, bar tracks, level card
    public static let sunken = ThemedColor(light: RGBA(r: 244, g: 243, b: 248), dark: RGBA(r: 24, g: 23, b: 30)) // #F4F3F8 / #18171E
    /// `--fill`: secondary buttons, icon buttons, segmented track (phone)
    public static let fill = ThemedColor(light: RGBA(r: 241, g: 240, b: 245), dark: RGBA(r: 38, g: 37, b: 46)) // #F1F0F5 / #26252E
    /// `--fill-2`: segmented track (desktop)
    public static let fill2 = ThemedColor(light: RGBA(r: 236, g: 235, b: 241), dark: RGBA(r: 42, g: 41, b: 51)) // #ECEBF1 / #2A2933
    /// `--fill-3`: a segmented track or badge on a sunken card
    public static let fill3 = ThemedColor(light: RGBA(r: 230, g: 229, b: 236), dark: RGBA(r: 46, g: 45, b: 54)) // #E6E5EC / #2E2D36
    /// `--fill-on`: active tab pill, active sidebar item, done step dot
    public static let fillOn = ThemedColor(light: RGBA(r: 233, g: 232, b: 239), dark: RGBA(r: 52, g: 51, b: 61)) // #E9E8EF / #34333D
    /// `--chip-fill`: a chip radio (D4b's day chips): sunken in light, lifted in dark (light: `--sunken`, dark: `--fill`)
    public static let chipFill = ThemedColor(light: RGBA(r: 244, g: 243, b: 248), dark: RGBA(r: 38, g: 37, b: 46)) // #F4F3F8 / #26252E
    /// `--raised`: the raised selected segment
    public static let raised = ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 56, g: 55, b: 65)) // #FFFFFF / #383741
    /// `--avatar`: neutral avatar background (people are never coloured)
    public static let avatar = ThemedColor(light: RGBA(r: 237, g: 236, b: 242), dark: RGBA(r: 46, g: 45, b: 54)) // #EDECF2 / #2E2D36
    /// `--white`: pure white in both themes: Start, picks and done segments on dark
    public static let white = ThemedColor(RGBA(r: 255, g: 255, b: 255)) // #FFFFFF

    // MARK: Lines

    /// `--rule`: hairlines, row separators, empty ledger cells (decorative)
    public static let rule = ThemedColor(light: RGBA(r: 237, g: 236, b: 242), dark: RGBA(r: 42, g: 41, b: 51)) // #EDECF2 / #2A2933
    /// `--line`: card and control outlines, raised-segment ring
    public static let line = ThemedColor(light: RGBA(r: 226, g: 224, b: 232), dark: RGBA(r: 58, g: 57, b: 68)) // #E2E0E8 / #3A3944
    /// `--line-strong`: kbd bottom edge, level bar track on --sunken
    public static let lineStrong = ThemedColor(light: RGBA(r: 218, g: 216, b: 226), dark: RGBA(r: 69, g: 68, b: 79)) // #DAD8E2 / #45444F
    /// `--line-field`: text field and quick-pick outlines, 3:1 (spec 10.1)
    public static let lineField = ThemedColor(light: RGBA(r: 140, g: 138, b: 150), dark: RGBA(r: 119, g: 117, b: 127)) // #8C8A96 / #77757F
    /// `--line-dash`: dashed "still to come" outline; the cell carries hidden text
    public static let lineDash = ThemedColor(light: RGBA(r: 185, g: 183, b: 195), dark: RGBA(r: 90, g: 89, b: 100)) // #B9B7C3 / #5A5964
    /// `--grabber`: sheet grabber (decorative)
    public static let grabber = ThemedColor(light: RGBA(r: 207, g: 205, b: 216), dark: RGBA(r: 74, g: 73, b: 84)) // #CFCDD8 / #4A4954

    // MARK: Text and icons

    /// `--ink`: text, primary buttons, selected rings, focus ring
    public static let ink = ThemedColor(light: RGBA(r: 23, g: 22, b: 29), dark: RGBA(r: 242, g: 241, b: 246)) // #17161D / #F2F1F6
    /// `--on-ink`: text on an ink button
    public static let onInk = ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 23, g: 22, b: 29)) // #FFFFFF / #17161D
    /// `--ink-2`: avatar initials, body text on tints
    public static let ink2 = ThemedColor(light: RGBA(r: 62, g: 60, b: 71), dark: RGBA(r: 217, g: 215, b: 224)) // #3E3C47 / #D9D7E0
    /// `--ink-3`: strong secondary text, inactive nav
    public static let ink3 = ThemedColor(light: RGBA(r: 74, g: 73, b: 84), dark: RGBA(r: 196, g: 194, b: 207)) // #4A4954 / #C4C2CF
    /// `--dim`: secondary text, captions, meta
    public static let dim = ThemedColor(light: RGBA(r: 92, g: 90, b: 102), dark: RGBA(r: 169, g: 167, b: 179)) // #5C5A66 / #A9A7B3
    /// `--faint`: lowest text colour: only on page, canvas, surface, sunken
    public static let faint = ThemedColor(light: RGBA(r: 111, g: 109, b: 121), dark: RGBA(r: 152, g: 150, b: 162)) // #6F6D79 / #9896A2
    /// `--placeholder`, another name for `--faint`
    public static var placeholder: ThemedColor { faint }
    /// `--icon-dim`: chevrons and inactive icons only, never text
    public static let iconDim = ThemedColor(light: RGBA(r: 140, g: 138, b: 150), dark: RGBA(r: 119, g: 117, b: 127)) // #8C8A96 / #77757F

    // MARK: Keys

    /// `--kbd-bg`, another name for `--fill`
    public static var kbdBg: ThemedColor { fill }
    /// `--kbd-edge`, another name for `--line-strong`
    public static var kbdEdge: ThemedColor { lineStrong }
    /// `--kbd-ink`, another name for `--ink-3`
    public static var kbdInk: ThemedColor { ink3 }

    // MARK: Check-in surface

    /// `--checkin`: the hero on Home, the sidebar Start button
    public static let checkin = ThemedColor(light: RGBA(r: 23, g: 22, b: 29), dark: RGBA(r: 38, g: 37, b: 46)) // #17161D / #26252E
    /// `--checkin-page`: the check-in flow's page background
    public static let checkinPage = ThemedColor(light: RGBA(r: 23, g: 22, b: 29), dark: RGBA(r: 19, g: 18, b: 24)) // #17161D / #131218
    /// `--checkin-raised`: side panels in the desktop check-in
    public static let checkinRaised = ThemedColor(light: RGBA(r: 34, g: 33, b: 42), dark: RGBA(r: 28, g: 27, b: 34)) // #22212A / #1C1B22
    /// `--checkin-chip`: queue chips on the hero, current queue row
    public static let checkinChip = ThemedColor(light: RGBA(r: 42, g: 41, b: 51), dark: RGBA(r: 51, g: 50, b: 60)) // #2A2933 / #33323C
    /// `--checkin-strip`: the undo strip
    public static let checkinStrip = ThemedColor(light: RGBA(r: 38, g: 37, b: 46), dark: RGBA(r: 42, g: 41, b: 51)) // #26252E / #2A2933
    /// `--checkin-key`: kbd on dark
    public static let checkinKey = ThemedColor(light: RGBA(r: 46, g: 45, b: 54), dark: RGBA(r: 58, g: 57, b: 68)) // #2E2D36 / #3A3944
    /// `--checkin-track`: progress segments still to come (3:1 on the page)
    public static let checkinTrack = ThemedColor(RGBA(r: 107, g: 106, b: 117)) // #6B6A75
    /// `--checkin-ink`: text on dark
    public static let checkinInk = ThemedColor(RGBA(r: 255, g: 255, b: 255)) // #FFFFFF
    /// `--checkin-ink-2`: queue rows not yet current
    public static let checkinInk2 = ThemedColor(RGBA(r: 214, g: 212, b: 222)) // #D6D4DE
    /// `--checkin-dim`: secondary text on dark
    public static let checkinDim = ThemedColor(RGBA(r: 196, g: 194, b: 207)) // #C4C2CF
    /// `--checkin-faint`: tertiary text on dark
    public static let checkinFaint = ThemedColor(RGBA(r: 180, g: 178, b: 190)) // #B4B2BE
    /// `--checkin-kbd-ink`: kbd text on dark
    public static let checkinKbdInk = ThemedColor(RGBA(r: 226, g: 224, b: 234)) // #E2E0EA
    /// `--checkin-on`: the white Start button (same in both themes)
    public static let checkinOn = ThemedColor(RGBA(r: 255, g: 255, b: 255)) // #FFFFFF
    /// `--checkin-on-ink`: text on the white Start button
    public static let checkinOnInk = ThemedColor(RGBA(r: 23, g: 22, b: 29)) // #17161D
    /// `--checkin-focus`: focus ring on dark
    public static let checkinFocus = ThemedColor(RGBA(r: 255, g: 255, b: 255)) // #FFFFFF
    /// `--checkin-sidebar`: the sidebar's "6 to go · Start" button (light: `--checkin`, dark: `--checkin-chip`)
    public static let checkinSidebar = ThemedColor(light: RGBA(r: 23, g: 22, b: 29), dark: RGBA(r: 51, g: 50, b: 60)) // #17161D / #33323C
    /// `--checkin-sidebar-go`: its Start word: plain words in light (light: its own, dark: `--checkin-on`)
    public static let checkinSidebarGo = ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255)) // clear / #FFFFFF
    /// `--checkin-sidebar-go-ink` (light: `--checkin-ink`, dark: `--checkin-on-ink`)
    public static let checkinSidebarGoInk = ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 23, g: 22, b: 29)) // #FFFFFF / #17161D
    /// `--night`, another name for `--checkin`
    public static var night: ThemedColor { checkin }
    /// `--night-raised`, another name for `--checkin-raised`
    public static var nightRaised: ThemedColor { checkinRaised }
    /// `--night-chip`, another name for `--checkin-chip`
    public static var nightChip: ThemedColor { checkinChip }
    /// `--night-strip`, another name for `--checkin-strip`
    public static var nightStrip: ThemedColor { checkinStrip }
    /// `--night-key`, another name for `--checkin-key`
    public static var nightKey: ThemedColor { checkinKey }
    /// `--night-track`, another name for `--checkin-track`
    public static var nightTrack: ThemedColor { checkinTrack }
    /// `--night-dim`, another name for `--checkin-dim`
    public static var nightDim: ThemedColor { checkinDim }
    /// `--night-faint`, another name for `--checkin-faint`
    public static var nightFaint: ThemedColor { checkinFaint }

    // MARK: On a label solid

    /// `--on-solid-wash`: chips, nudge buttons, unselected picks
    public static let onSolidWash = ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)) // #17161D @ 18%
    /// `--on-solid-wash-2`: the "Off your profile" pill on a card
    public static let onSolidWash2 = ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.22)) // #17161D @ 22%

    // MARK: Focus

    /// `--focus`, another name for `--ink`: overridden to white on [data-surface="dark"]
    public static var focus: ThemedColor { ink }

    // MARK: Depth

    /// `--scrim`
    public static let scrim = ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.45), dark: RGBA(r: 0, g: 0, b: 0, a: 0.6)) // #17161D @ 45% / #000000 @ 60%
    /// `--solid-ring`: the inner ring every solid gets on a surface in dark
    public static let solidRing = ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0), dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)) // clear / #FFFFFF @ 18%

    // MARK: Shadow colours (10 §3.5)

    /// The colour in `--shadow-raised`: the raised segment’s drop shadow (its 1pt ring is `line`)
    public static let raisedShadow = ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.14), dark: RGBA(r: 0, g: 0, b: 0, a: 0.5)) // #17161D @ 14% / #000000 @ 50%
    /// The colour in `--shadow-card`: the check-in card on dark
    public static let cardShadow = ThemedColor(RGBA(r: 0, g: 0, b: 0, a: 0.35)) // #000000 @ 35%
    /// The colour in `--shadow-sheet`: a custom panel rising like a sheet
    public static let sheetShadow = ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0.2), dark: RGBA(r: 0, g: 0, b: 0, a: 0.5)) // #000000 @ 20% / #000000 @ 50%
    /// The colour in `--shadow-dialog`: toasts, menus, a custom dialog
    public static let dialogShadow = ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.24), dark: RGBA(r: 0, g: 0, b: 0, a: 0.6)) // #17161D @ 24% / #000000 @ 60%
}

/// The 61 tokens of `NeutralTokens` by name, in the order `tokens.css` declares
/// them, for code that walks them: the contrast pairs, the gallery’s token
/// page. The raw value is the CSS custom property.
public enum NeutralToken: String, CaseIterable, Sendable {
    case page = "--page"
    case paper = "--paper"
    case canvas = "--canvas"
    case surface = "--surface"
    case sunken = "--sunken"
    case fill = "--fill"
    case fill2 = "--fill-2"
    case fill3 = "--fill-3"
    case fillOn = "--fill-on"
    case chipFill = "--chip-fill"
    case raised = "--raised"
    case avatar = "--avatar"
    case white = "--white"
    case rule = "--rule"
    case line = "--line"
    case lineStrong = "--line-strong"
    case lineField = "--line-field"
    case lineDash = "--line-dash"
    case grabber = "--grabber"
    case ink = "--ink"
    case onInk = "--on-ink"
    case ink2 = "--ink-2"
    case ink3 = "--ink-3"
    case dim = "--dim"
    case faint = "--faint"
    case placeholder = "--placeholder"
    case iconDim = "--icon-dim"
    case kbdBg = "--kbd-bg"
    case kbdEdge = "--kbd-edge"
    case kbdInk = "--kbd-ink"
    case checkin = "--checkin"
    case checkinPage = "--checkin-page"
    case checkinRaised = "--checkin-raised"
    case checkinChip = "--checkin-chip"
    case checkinStrip = "--checkin-strip"
    case checkinKey = "--checkin-key"
    case checkinTrack = "--checkin-track"
    case checkinInk = "--checkin-ink"
    case checkinInk2 = "--checkin-ink-2"
    case checkinDim = "--checkin-dim"
    case checkinFaint = "--checkin-faint"
    case checkinKbdInk = "--checkin-kbd-ink"
    case checkinOn = "--checkin-on"
    case checkinOnInk = "--checkin-on-ink"
    case checkinFocus = "--checkin-focus"
    case checkinSidebar = "--checkin-sidebar"
    case checkinSidebarGo = "--checkin-sidebar-go"
    case checkinSidebarGoInk = "--checkin-sidebar-go-ink"
    case night = "--night"
    case nightRaised = "--night-raised"
    case nightChip = "--night-chip"
    case nightStrip = "--night-strip"
    case nightKey = "--night-key"
    case nightTrack = "--night-track"
    case nightDim = "--night-dim"
    case nightFaint = "--night-faint"
    case onSolidWash = "--on-solid-wash"
    case onSolidWash2 = "--on-solid-wash-2"
    case focus = "--focus"
    case scrim = "--scrim"
    case solidRing = "--solid-ring"

    public var color: ThemedColor {
        switch self {
        case .page: NeutralTokens.page
        case .paper: NeutralTokens.paper
        case .canvas: NeutralTokens.canvas
        case .surface: NeutralTokens.surface
        case .sunken: NeutralTokens.sunken
        case .fill: NeutralTokens.fill
        case .fill2: NeutralTokens.fill2
        case .fill3: NeutralTokens.fill3
        case .fillOn: NeutralTokens.fillOn
        case .chipFill: NeutralTokens.chipFill
        case .raised: NeutralTokens.raised
        case .avatar: NeutralTokens.avatar
        case .white: NeutralTokens.white
        case .rule: NeutralTokens.rule
        case .line: NeutralTokens.line
        case .lineStrong: NeutralTokens.lineStrong
        case .lineField: NeutralTokens.lineField
        case .lineDash: NeutralTokens.lineDash
        case .grabber: NeutralTokens.grabber
        case .ink: NeutralTokens.ink
        case .onInk: NeutralTokens.onInk
        case .ink2: NeutralTokens.ink2
        case .ink3: NeutralTokens.ink3
        case .dim: NeutralTokens.dim
        case .faint: NeutralTokens.faint
        case .placeholder: NeutralTokens.placeholder
        case .iconDim: NeutralTokens.iconDim
        case .kbdBg: NeutralTokens.kbdBg
        case .kbdEdge: NeutralTokens.kbdEdge
        case .kbdInk: NeutralTokens.kbdInk
        case .checkin: NeutralTokens.checkin
        case .checkinPage: NeutralTokens.checkinPage
        case .checkinRaised: NeutralTokens.checkinRaised
        case .checkinChip: NeutralTokens.checkinChip
        case .checkinStrip: NeutralTokens.checkinStrip
        case .checkinKey: NeutralTokens.checkinKey
        case .checkinTrack: NeutralTokens.checkinTrack
        case .checkinInk: NeutralTokens.checkinInk
        case .checkinInk2: NeutralTokens.checkinInk2
        case .checkinDim: NeutralTokens.checkinDim
        case .checkinFaint: NeutralTokens.checkinFaint
        case .checkinKbdInk: NeutralTokens.checkinKbdInk
        case .checkinOn: NeutralTokens.checkinOn
        case .checkinOnInk: NeutralTokens.checkinOnInk
        case .checkinFocus: NeutralTokens.checkinFocus
        case .checkinSidebar: NeutralTokens.checkinSidebar
        case .checkinSidebarGo: NeutralTokens.checkinSidebarGo
        case .checkinSidebarGoInk: NeutralTokens.checkinSidebarGoInk
        case .night: NeutralTokens.night
        case .nightRaised: NeutralTokens.nightRaised
        case .nightChip: NeutralTokens.nightChip
        case .nightStrip: NeutralTokens.nightStrip
        case .nightKey: NeutralTokens.nightKey
        case .nightTrack: NeutralTokens.nightTrack
        case .nightDim: NeutralTokens.nightDim
        case .nightFaint: NeutralTokens.nightFaint
        case .onSolidWash: NeutralTokens.onSolidWash
        case .onSolidWash2: NeutralTokens.onSolidWash2
        case .focus: NeutralTokens.focus
        case .scrim: NeutralTokens.scrim
        case .solidRing: NeutralTokens.solidRing
        }
    }
}
