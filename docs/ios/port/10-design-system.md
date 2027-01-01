# iOS port · 10 · The design system

The Swift/SwiftUI translation of Concept D's design system: every token (light
and dark), the seven tracker labels and their roles, the type scale with
Dynamic Type, shape, space, motion, icons, the accessibility mapping, and every
primitive in `src/ui/` (and `src/ui/charts`, `src/ui/shell`) as a SwiftUI view
with its props, states, copy and native idiom.

Screen port files (Home, Trackers, Friends, You, the check-in, New tracker…)
build from what this file defines. Where this file and a screen file disagree
about a primitive, this file wins; where this file and `docs/design/spec.md`
disagree, the spec wins (it is binding) unless a section below names an
iOS-specific override and says why.

**Sources read in full for this file:** `src/ui/tokens.css`, `src/ui/base.css`,
`src/ui/fonts.css`, `src/ui/README.md`, `src/ui/labels.js`, `src/ui/icons.jsx`,
`src/ui/index.js`, every `src/ui/*.jsx` with its `.module.css`,
`src/ui/charts/*`, `src/ui/shell/*`, `docs/design/spec.md` §3, §4, §5, §8 (and
§2, §7, §10), `docs/design/architecture.md`, `docs/design/decisions.md` (D-5,
D-8, D-12, D-14, D-17), `scripts/design/check-tokens.mjs`, `src/app/theme.js`,
`src/utils/labels.js`, `src/utils/boardTiles.js` (tile kinds),
`src/screens/trackers/BoardTile.jsx`, `src/state/toastStore.js`,
`src/app/effects/Toaster.jsx`, and the artboards D0a, D1, D2, D2b, D2c, D4,
D4b, D5, D6, D7, D8, D9, D11, D13, D14, D16, DD1, DD2, DD3, DD5
(`docs/design/artboards/png/`). Written from web `80b1978`; brought up to web
`71efad6` on 2026-11-22 (motion, the accessibility rules of spec §8, the
signed-out read-only variants, the P7.2 icon and splash), and to web
`ddecb23` on 2026-12-16 (#167's motion polish: a one-tap action's done
mark, a bar's moving fill, toasts and menus that fade as they go, the undo
strip's words; Phase 8's primitives: `RouteLine`, TrackerRow's metric
lines, ProgressBar's tint tone, static metric tiles, `decimals` on
AmountInput and Stepper, the AmountInput figure that fits its slot,
ListRow's tracker density, FeedCard's `media`; read at HEAD for that pass:
`src/ui/useJustDone.js`, `src/ui/charts/RouteLine.jsx`, the gallery's
sections 20 to 23, and, for what calls them, `screens/shared/RouteFigure.jsx`
(12's), `utils/route.js#projectRoute` (09's) and
`screens/tracker/MetricTiles.jsx` (12's)), and to web `2ac5180` on
2026-12-17 with what the TrackerKit build found (#173: a list row's rules
giving way beside a lit row, and what an account change means for the
theme, haptics and key hints; #172: the `--dur-reveal` token, not ported;
the names `DesignTokens/` and `Util/Labels.swift` were built with). It
now follows web **`7ad3c23`** (2026-12-17: #177's ProgressBar mark and
SolidHero's `progress.mark`; #176's StarRating, the `film` glyph and the
scroll edges; read in full for that pass: `src/ui/StarRating.jsx` and its
CSS, `ScrollFoot.jsx` and its CSS, `scrollEdges.js`, `ProgressBar.jsx`
and its CSS, the diffs to `Sheet.*`, `Inspector.jsx`, `Ledger.jsx`,
`shell/TabBar.*`, `base.css`, `tokens.css` and `icons.jsx`, the
gallery's `11-Choosing`, `20-Data` and `24-Shell`, `src/ui/README.md`,
spec.md §5 "Scroll edges", §8 and §10.35, and
`scripts/design/check-controls.mjs#choosingMore`). The Update logs at the
end list what changed and where it comes from.

**Contents**

1. Porting principles (native vs Concept D)
2. Where the code lives (files, targets)
3. Colour: the system, every token, the label palette, composites, themes,
   contrast tests
4. Typography: fonts and licence, the scale, Dynamic Type
5. Shape, space, sizes, depth, motion, press states, haptics
6. Layout: phone and iPad, the one breakpoint, page structure, the scroll
   edges (§6.5)
7. Icons
8. Accessibility: the ARIA to SwiftUI mapping and global rules
9. The primitives, one by one (Foundations, Layout, Actions, Choosing,
   Fields, Lists and states, Overlays, Charts, Trackers and data, Friends and
   You, the check-in, Shell)
10. Every user-visible string the primitives own
11. Verification on iOS (gallery, previews, snapshots, audits)
12. Known gaps carried over, and open questions
13. What lives in TrackerKit (pure, testable) rather than in views

---

## 1. Porting principles

The web primitives are presentational: props in, callbacks out, no store or
service imports (architecture rule 1). Keep that: **nothing under
`ios/Tracker/DesignSystem/` imports `TrackerStore`, services, or the app
shell.** Views take values and closures; screens own data.

Concept D's look is kept exactly where it carries meaning; the platform's
behaviour is used wherever iOS already does the job better:

| Keep Concept D's look | Use the iOS idiom |
|---|---|
| Tokens (every colour, light and dark), the seven labels and their roles | Theme via the system appearance plus a System/Light/Dark override (`preferredColorScheme`) |
| Gabarito (display) and Rethink Sans (text), the type scale, tabular figures | Dynamic Type: every size scales (`Font.custom(_:size:relativeTo:)`, `@ScaledMetric`) |
| The dark check-in surface (hero, flow, sidebar Start) | The check-in flow is a `fullScreenCover` with a native toolbar (Leave, progress, count) |
| Label solids, tints, marks; status is never a colour | Haptics (`.sensoryFeedback`) on logging and answering; never colour-coded success |
| Radii, spacing, 44pt targets, the 56pt primary | `RoundedRectangle(style: .continuous)` corners; system press, hover and focus behaviour |
| The tile board, ledger, standings, feed card, check-in card, rating answers | Native `TabView` (tab bar on iPhone, sidebar on iPad), `NavigationStack`, `NavigationSplitView`, sheets with detents and a drag indicator, native `Menu`, `Picker`, `DatePicker`, `.searchable`, `.swipeActions`, `.contextMenu` |
| Copy, verbatim (§10), spec §7 rules | VoiceOver labels, values, traits and announcements instead of ARIA |

Where the native chrome adds Liquid Glass (iOS 26 and later: the tab bar,
toolbars, sheets at partial detents), accept it for the chrome and keep
content flat: Concept D cards, tiles and heroes never use `glassEffect`, blur
or gradients.

Rules carried over verbatim from the web (they are what makes it Concept D):

- **Colour names the tracker.** A tracker's colour comes from its `color`
  field, resolved to a label id (`brick`, `slate`, `mustard`, `moss`, `plum`,
  `kraft`, else `grey`) by TrackerKit's `TrackerLabels.colorIdOf(_:)` (04's
  port of `utils/labels.js#labelOf`, grey for no label), and
  applied through the environment (`.trackerLabel(_:)`, §3.1). No view turns
  an id into a colour itself and no view reads the raw palette.
- **Status is never a colour.** Done is the tracker's tint with a check,
  missed is an empty outline, still to come is a dashed outline. No success
  green, no failure red. Errors are ink text with an icon.
- **People are never coloured.** Avatars are neutral.
- **No hex outside the token file.** In Swift: no `Color(red:green:blue:)`,
  `Color(hex:)` or `UIColor(red:…)` literal outside
  `DesignSystem/Tokens/*.swift` (and the raw values in TrackerKit, §2). A lint
  step greps for it (§11).
- **Both themes, no branching.** A view never reads `colorScheme` to pick a
  colour; it reads a token that already resolves per appearance.
- **One ink-filled primary per screen; the check-in is the one dark (in dark:
  the one raised) surface.**

---

## 2. Where the code lives

```
ios/
  Tools/export-tokens.mjs             writes NeutralTokens, LabelTokens and the TokenOracle from tokens.css and check-tokens.mjs (built)
  Packages/TrackerKit/                Swift package (builds and tests on Linux)
    Sources/TrackerKit/DesignTokens/
      RGBA.swift                      public struct RGBA: Sendable, Hashable (r, g, b 0…255 and a 0…1, all Double), init(_: UInt32, a:), init?(hex:), over, mix, rounded(), hexString (built)
      ThemedColor.swift               public struct ThemedColor: Sendable, Hashable { light: RGBA, dark: RGBA }, ThemedColor.Theme (built)
      NeutralTokens.swift             every non-label colour token (§3.2) and the shadow colours (§3.5), raw; generated (built)
      LabelTokens.swift               LabelRole, LabelColors, LabelTokens: label × role × theme (§3.3), raw; generated (built)
      Contrast.swift                  WCAG luminance and ratio, ContrastPairs, the composites (§3.4, §3.7) (built)
      DesignMetrics.swift             radii, space, sizes, durations (§5), as CGFloat-free Doubles; fadeEdge, fadeFoot (§5.3)
      ChartGeometry.swift             MiniBars/MiniLine/TrendLine/Ring/MonthGrid maths, RouteLineLayout, AmountFit and ProgressBarGeometry (§13)
      A11yText.swift                  the composed text alternatives, starText among them (§13)
      StepValue.swift                 the step rounding, stepText, typed and StarSteps (§13)
      ScrollEdgeState.swift           what a scroll edge hides: ScrollEdgeState.box, footOver (§6.5, §13)
    Sources/TrackerKit/Util/
      Labels.swift                    TrackerLabel and TrackerLabels (04's port of utils/labels.js and trackerGlyph.js#colorIdOf) (built)
    Tests/TrackerKitTests/
      Design/ContrastTests.swift      the port of check-tokens.mjs (§3.7) (built)
      Design/TokenOracle.swift        check-tokens' own checks and ratios, the composites, PAGE_COLORS; generated (built)
      Design/ChartGeometryTests.swift, A11yTextTests.swift, StepValueTests.swift, ScrollEdgeStateTests.swift
      Util/LabelsTests.swift          04's (built)
  Tracker/                            the iOS 27 app target
    DesignSystem/
      Tokens/
        Color+Tokens.swift            Color(ThemedColor), Palette.*, LabelPalette
        Environment+Design.swift      trackerLabel, surfaceTone, layoutMode, keyboardHints, routeHole, hardwareKeyboard
        Typography.swift              TypeRole, ConceptFont, .type(_:) modifier
        Metrics.swift                 Radius, Space, Size, Motion (CGFloat / Animation)
        Shapes.swift                  hairline(), insetRing(), dashedOutline(), solidRing()
      Icons/
        ConceptIcon.swift             enum ConceptIcon + Image resolution (§7)
      Foundations/  ActionLink.swift  KbdHint.swift
      Layout/       PageBody.swift  PageColumns.swift  Card.swift  Board.swift  Inspector.swift
                    ScrollEdges.swift (.scrollEdges(_:), §6.5)  ScrollFoot.swift (ScrollFoot, .scrollFoot, §6.5)
      Actions/      ConceptButtonStyle.swift  IconButton.swift  Pick.swift  PickGroup.swift
                    JustDone.swift (the done pop and check, §5.5)
      Choosing/     Segmented.swift  ChoiceCard.swift  ChoiceGroup.swift  CheckboxToggleStyle.swift
                    Swatches.swift  ChipToggle.swift  SelectMenu.swift  ChipRadio.swift
                    DayPicker.swift  Stepper.swift  StarRating.swift (§9.4)
      Fields/       Field.swift  TextArea.swift  CharCount.swift  SearchField.swift
      Lists/        Avatar.swift  Chip.swift  ListRow.swift  RowIcon.swift  SectionBlock.swift
                    Disclosure.swift  PageHeader.swift  SolidHero.swift  BackLink.swift
                    EmptyState.swift  Skeleton.swift  PrivacyNote.swift
      Overlays/     ToastView.swift  SheetScaffold.swift  MoreMenu.swift
                    (the queue, `ToastCenter`, is TrackerKit's: 00 §3.12, C-13)
      Charts/       MiniBars.swift  MiniLine.swift  DayBoxes.swift  Ring.swift  TrendLine.swift
                    MonthGrid.swift  HBar.swift  ProgressBar.swift  RouteLine.swift  ChartAX.swift
      Data/         Tile.swift  TileSession.swift  TileQuote.swift  Ledger.swift  TrackerRow.swift
      Social/       FeedCard.swift  FeedReplies.swift  Standings.swift  LevelCard.swift
      Checkin/      SegmentedProgress.swift  CheckinHero.swift  CheckinCatchUp.swift
                    CheckinCard.swift  RatingInput.swift  AmountInput.swift  RepeatForm.swift
                    YesNoInput.swift  CountInput.swift  NoteInput.swift  ClockFace.swift
                    UndoStrip.swift  CheckinQueue.swift  CheckinPanel.swift
      Shell/        Destinations.swift  SidebarColumn.swift  FocusBar.swift  StepList.swift
      Gallery/      DesignGallery.swift (DEBUG only, §11)
    Resources/
      Fonts/        Gabarito-Bold.ttf  Gabarito-ExtraBold.ttf  RethinkSans-*.ttf  OFL-*.txt
      Assets.xcassets/Icons/  (the tracker glyphs, §7)
```

`TrackerLabel` and the raw token values live in TrackerKit so the contrast
check (the port of `check-tokens.mjs`) runs with `swift test` on Linux, with no
UIKit. The app target turns them into SwiftUI `Color`s. "(built)" marks what
K1.4 has built at `ios/Packages/TrackerKit/` (its sources import only
Foundation); `NeutralTokens.swift`, `LabelTokens.swift` and `TokenOracle.swift`
are never edited by hand: change `tokens.css` or `check-tokens.mjs`, run
`node ios/Tools/export-tokens.mjs` (deterministic; a second run writes
nothing) and commit what it writes.

Naming: a CSS token `--fill-2` becomes `Palette.fill2`, `--checkin-ink-2`
becomes `Palette.checkinInk2`, `--on-solid-wash` becomes `Palette.onSolidWash`
(lower camel case, digits kept). A label role `--l-on-solid-dim` becomes
`LabelPalette.onSolidDim`.

---

## 3. Colour

### 3.1 How the system works, and the Swift mapping

On the web:

- Every colour is a CSS custom property in `tokens.css`, light on `:root`,
  dark on `:root[data-theme="dark"]`. Components read `var(--token)` and never
  branch on the theme.
- A tracker's colour is **not** a colour prop: an element carries
  `data-label="brick|slate|mustard|moss|plum|kraft|grey"` and every descendant
  reads the fifteen `--l-*` roles. An absent or unknown label is grey. A
  component inherits its ancestor's label (a `Pick` inside a `CheckinCard`
  takes the card's colour with no prop).
- `data-surface="dark"` (the check-in: its hero, its flow's page, which
  `app/FocusLayout.jsx#FocusScreen` marks, and its FocusBar, queue, panels
  and undo strip) re-points the focus ring to white and the key-hint colours
  to dark keys; `data-surface="solid"` (a label solid) makes the focus ring
  the on-solid colour. The sidebar's check-in button is drawn with the
  `--checkin-sidebar*` tokens and sets no surface (`src/ui/README.md`,
  Surfaces).
- Naming rule: `color` is always a label id; `label` is always words a reader
  hears.

In Swift:

```swift
// TrackerKit Util/Labels.swift (04 §2.13, C-23 as C-285 amends it; built in K1.4, a struct since D-37)
public struct TrackerLabel: RawRepresentable, Hashable, Codable, Sendable, CaseIterable {
    public static let brick, slate, mustard, moss, plum, kraft, grey: TrackerLabel
    public static let allCases: [TrackerLabel]                     // the seven named, Swatches order
    public static func custom(_ hex: String?) -> TrackerLabel?     // a colour of the owner's own, "#RRGGBB" (§3.3.1)
    public var isCustom: Bool { get }
    public var displayName: String { get }                         // "Brick" … "Grey"; a hex as it is
}
public enum TrackerLabels {
    public static func labelOf(_ raw: String?) -> TrackerLabel?    // utils/labels.js: nil for no label; a hex is itself
    public static func colorIdOf(_ raw: String?) -> TrackerLabel   // labelOf ?? .grey: what a view paints
    // and labelOf(_: TrackerRef?), colorIdOf(_: TrackerRef?) over the record's value.color (K1.2)
}

// DesignSystem/Tokens/Environment+Design.swift
extension EnvironmentValues {
    @Entry var trackerLabel: TrackerLabel = .grey        // data-label
    @Entry var surfaceTone: SurfaceTone = .page          // data-surface
    @Entry var layoutMode: LayoutMode = .phone           // the 1000px breakpoint (§6)
    @Entry var keyboardHintsVisible: Bool = false        // Kbd (§9.1)
    @Entry var routeHole: RouteHole = .page              // --route-hole (RouteLine's start ring, §9.8)
    @Entry var hardwareKeyboard: Bool = false            // a hardware keyboard is connected: the scroll edges lift (§6.5)
}
enum SurfaceTone { case page, checkin, solid }
enum RouteHole { case page, canvas, surface, sunken }   // the neutral a surface-tone route sits on

extension View {
    /// data-label. `nil` inherits the ancestor's label, as an absent attribute does on the web.
    func trackerLabel(_ id: TrackerLabel?) -> some View {
        transformEnvironment(\.trackerLabel) { if let id { $0 = id } }
    }
}

// DesignSystem/Tokens/Color+Tokens.swift
struct LabelPalette {   // the fifteen roles, each already resolving light/dark
    let solid, onSolid, onSolidDim, onSolidLine, onWhite, glass, tint, ink, inkDeep,
        mark, soft, mid, dot, bright, ring: Color
}
extension TrackerLabel { var palette: LabelPalette { … } }   // Color(_:) of each role of LabelTokens.colors(self)
```

TrackerKit's raw side, as built: `LabelRole` (the fifteen roles, raw value
the CSS role name, `"on-solid-dim"`), `LabelColors` (one label's fifteen
`ThemedColor`s, subscripted by `LabelRole`), `LabelTokens.colors(_:)
-> LabelColors`, `LabelTokens.color(_ role:, _ label:) -> ThemedColor` and
`LabelTokens.ringWidth(_ theme: ThemedColor.Theme) -> Double` (1.5 light, 1
dark); `ThemedColor.Theme` is `.light | .dark` and `ThemedColor` is
subscripted by it.

A view that paints a tracker's colour reads
`@Environment(\.trackerLabel) private var label` and uses `label.palette.tint`.
Every primitive that takes a `color` parameter (`TrackerLabel?`) applies it
with `.trackerLabel(color)` on its root, so `nil` inherits.

`SurfaceTone` replaces `data-surface`: `CheckinHero`, `CheckinCard`,
`CheckinQueue`, `CheckinPanel`, `UndoStrip`, `FocusBar` (check-in variant) and
`SolidHero` set it themselves, and the check-in cover's root (11, the native
form of `FocusScreen`) sets `.environment(\.surfaceTone, .checkin)` for the
whole flow page. `SidebarColumn`'s check-in button sets none (its focus tint
stays ink, as on the web). It changes three things: the keyboard focus
tint (`.tint(.white)` on `.checkin`, `.tint(label.palette.onSolid)` on
`.solid`, `.tint(Palette.ink)` app-wide), the `KbdHint` colours, and which
default colour a `bare` `IconButton` or `BackLink` inherits (they inherit
`foregroundStyle`, as `color: inherit` does).

**Resolving per appearance.** Build each token as a dynamic colour:

```swift
extension Color {
    init(_ t: ThemedColor) {   // ThemedColor is TrackerKit's { light: RGBA, dark: RGBA }
        self.init(uiColor: UIColor { traits in
            let c = traits.userInterfaceStyle == .dark ? t.dark : t.light
            return UIColor(red: c.r / 255, green: c.g / 255, blue: c.b / 255, alpha: c.a)
        })
    }
}
enum Palette { static let page = Color(NeutralTokens.page) … }
```

Swift 6: the `UIColor(dynamicProvider:)` closure is `@Sendable` and captures
`t`, so `RGBA` and `ThemedColor` must be declared `Sendable` explicitly (they
are public types in TrackerKit, and public types get no implicit `Sendable`
across a module boundary). `c.r / 255` is a `Double`; the implicit
`Double`→`CGFloat` conversion makes the `UIColor(red:…)` call compile.

An asset catalog with Any/Dark appearances is an acceptable alternative, but
the code form keeps one source of truth with TrackerKit (where the contrast
test reads the same numbers), diffs cleanly, and needs no generator. Pick one;
do not mix.

**Pitfall: never force `.colorScheme(.dark)` on a subtree that reads tokens.**
The web's `data-surface="dark"` does not switch tokens to their dark values;
it only re-points focus and key hints. In light, the hero is `#17161D`; if a
SwiftUI subtree were forced dark it would resolve `--checkin` to its dark value
`#26252E` and be wrong. The check-in's light status bar comes from the
toolbar instead (`.toolbarColorScheme(.dark, for: .navigationBar)` on the
check-in's `NavigationStack`, see FocusBar §9.12); a single system control that
must render dark on the hero may take `.environment(\.colorScheme, .dark)` on
itself only.

### 3.2 Neutral, line, text, check-in and depth colours

Generated from `src/ui/tokens.css` (light `:root`, dark
`:root[data-theme="dark"]`) into TrackerKit `NeutralTokens` by
`ios/Tools/export-tokens.mjs` (71 tokens, each a `ThemedColor`, with
tokens.css's comment; `NeutralTokens.byCSSName` holds them all by CSS name,
`"--fill-2"`, aliases included). `@ 18%` is the alpha. Aliases (`--paper`,
`--placeholder`, `--kbd-*`, `--night-*`, `--focus`) are listed
so code can use either name; implement them as aliases (`static var paper:
Color { page }`), not as separate values. A token is an alias only when it
is the same `var(--y)` in both themes (the tool's rule). `--chip-fill`
(`sunken` in light, `fill` in dark), `--checkin-sidebar` (`checkin`,
`checkinChip`), `--checkin-sidebar-go` (clear, `checkinOn`) and
`--checkin-sidebar-go-ink` (`checkinInk`, `checkinOnInk`) point at a
different token in each theme, so each is a full `ThemedColor` of its own.

| CSS token | Swift (`Palette.`) | Light | Dark |
|---|---|---|---|
| `--page` | `page` | `#FFFFFF` | `#131218` |
| `--paper` | `paper` | `#FFFFFF` | `#131218` |
| `--canvas` | `canvas` | `#F7F6FA` | `#0E0D12` |
| `--surface` | `surface` | `#FFFFFF` | `#1C1B22` |
| `--sunken` | `sunken` | `#F4F3F8` | `#18171E` |
| `--sunken-edge` | `sunkenEdge` | `clear` | `#3A3944` |
| `--fill` | `fill` | `#F1F0F5` | `#26252E` |
| `--fill-2` | `fill2` | `#ECEBF1` | `#2A2933` |
| `--fill-3` | `fill3` | `#E6E5EC` | `#2E2D36` |
| `--fill-on` | `fillOn` | `#E9E8EF` | `#34333D` |
| `--chip-fill` | `chipFill` | `#F4F3F8` | `#26252E` |
| `--raised` | `raised` | `#FFFFFF` | `#383741` |
| `--avatar` | `avatar` | `#EDECF2` | `#2E2D36` |
| `--white` | `white` | `#FFFFFF` | `#FFFFFF` |
| `--rule` | `rule` | `#EDECF2` | `#2A2933` |
| `--line` | `line` | `#E2E0E8` | `#3A3944` |
| `--line-strong` | `lineStrong` | `#DAD8E2` | `#45444F` |
| `--line-field` | `lineField` | `#8C8A96` | `#77757F` |
| `--line-dash` | `lineDash` | `#B9B7C3` | `#5A5964` |
| `--grabber` | `grabber` | `#CFCDD8` | `#4A4954` |
| `--ink` | `ink` | `#17161D` | `#F2F1F6` |
| `--on-ink` | `onInk` | `#FFFFFF` | `#17161D` |
| `--ink-2` | `ink2` | `#3E3C47` | `#D9D7E0` |
| `--ink-3` | `ink3` | `#4A4954` | `#C4C2CF` |
| `--dim` | `dim` | `#5C5A66` | `#A9A7B3` |
| `--faint` | `faint` | `#6F6D79` | `#9896A2` |
| `--placeholder` | `placeholder` | `#6F6D79` | `#9896A2` |
| `--icon-dim` | `iconDim` | `#8C8A96` | `#77757F` |
| `--kbd-bg` | `kbdBg` | `#F1F0F5` | `#26252E` |
| `--kbd-edge` | `kbdEdge` | `#DAD8E2` | `#45444F` |
| `--kbd-ink` | `kbdInk` | `#4A4954` | `#C4C2CF` |
| `--checkin` | `checkin` | `#17161D` | `#26252E` |
| `--checkin-page` | `checkinPage` | `#17161D` | `#131218` |
| `--checkin-raised` | `checkinRaised` | `#22212A` | `#1C1B22` |
| `--checkin-chip` | `checkinChip` | `#2A2933` | `#33323C` |
| `--checkin-strip` | `checkinStrip` | `#26252E` | `#2A2933` |
| `--checkin-key` | `checkinKey` | `#2E2D36` | `#3A3944` |
| `--checkin-track` | `checkinTrack` | `#6B6A75` | `#6B6A75` |
| `--checkin-ink` | `checkinInk` | `#FFFFFF` | `#FFFFFF` |
| `--checkin-ink-2` | `checkinInk2` | `#D6D4DE` | `#D6D4DE` |
| `--checkin-dim` | `checkinDim` | `#C4C2CF` | `#C4C2CF` |
| `--checkin-faint` | `checkinFaint` | `#B4B2BE` | `#B4B2BE` |
| `--checkin-kbd-ink` | `checkinKbdInk` | `#E2E0EA` | `#E2E0EA` |
| `--checkin-on` | `checkinOn` | `#FFFFFF` | `#FFFFFF` |
| `--checkin-on-ink` | `checkinOnInk` | `#17161D` | `#17161D` |
| `--checkin-focus` | `checkinFocus` | `#FFFFFF` | `#FFFFFF` |
| `--checkin-sidebar` | `checkinSidebar` | `#17161D` | `#33323C` |
| `--checkin-sidebar-go` | `checkinSidebarGo` | `clear` | `#FFFFFF` |
| `--checkin-sidebar-go-ink` | `checkinSidebarGoInk` | `#FFFFFF` | `#17161D` |
| `--night` | `night` | `#17161D` | `#26252E` |
| `--night-raised` | `nightRaised` | `#22212A` | `#1C1B22` |
| `--night-chip` | `nightChip` | `#2A2933` | `#33323C` |
| `--night-strip` | `nightStrip` | `#26252E` | `#2A2933` |
| `--night-key` | `nightKey` | `#2E2D36` | `#3A3944` |
| `--night-track` | `nightTrack` | `#6B6A75` | `#6B6A75` |
| `--night-dim` | `nightDim` | `#C4C2CF` | `#C4C2CF` |
| `--night-faint` | `nightFaint` | `#B4B2BE` | `#B4B2BE` |
| `--brand-sheet` | `brandSheet` | `#FFFFFF` | `#FFFFFF` |
| `--brand-paper` | `brandPaper` | `#D5D3DC` | `#D5D3DC` |
| `--brand-paper-far` | `brandPaperFar` | `#A9A7B3` | `#A9A7B3` |
| `--brand-cell` | `brandCell` | `#E8E8E8` | `#E8E8E8` |
| `--brand-brick` | `brandBrick` | `#C8432B` | `#C8432B` |
| `--brand-mustard` | `brandMustard` | `#F2B53A` | `#F2B53A` |
| `--brand-moss` | `brandMoss` | `#1F7A50` | `#1F7A50` |
| `--brand-slate` | `brandSlate` | `#2563C9` | `#2563C9` |
| `--brand-plum` | `brandPlum` | `#5B47D6` | `#5B47D6` |
| `--brand-shadow` | `brandShadow` | `#000000` | `#000000` |
| `--on-solid-wash` | `onSolidWash` | `#17161D @ 18%` | `#17161D @ 18%` |
| `--on-solid-wash-2` | `onSolidWash2` | `#17161D @ 22%` | `#17161D @ 22%` |
| `--focus` | `focus` | `#17161D` | `#F2F1F6` |
| `--scrim` | `scrim` | `#17161D @ 45%` | `#000000 @ 60%` |
| `--solid-ring` | `solidRing` | `clear` | `#FFFFFF @ 18%` |

What each is for (from the token comments; keep these as doc comments on the
Swift statics):

- `page` phone page background · `canvas` desktop (iPad) page background ·
  `surface` cards, panels, the sidebar · `sunken` radio cards, reply input,
  bar tracks, level card · `fill` secondary buttons, icon buttons, segmented
  track (phone) · `fill2` segmented track (iPad) · `fill3` a segmented track or
  badge on a sunken card · `fillOn` active tab pill, active sidebar item, done
  step dot · `chipFill` a chip radio (sunken in light, lifted in dark) ·
  `raised` the raised selected segment · `avatar` neutral avatar background ·
  `white` pure white in both themes (Start, picks and done segments on dark).
- `rule` hairlines, row separators, empty ledger cells (decorative) · `line`
  card and control outlines, raised-segment ring · `lineStrong` kbd bottom
  edge, level bar track · `lineField` text-field and quick-pick outlines, 3:1
  (spec 10.1) · `lineDash` the dashed "still to come" outline (decorative; the
  cell carries hidden text) · `grabber` sheet grabber (decorative; on iOS the
  system drag indicator replaces it, §9.7).
- `ink` text, primary buttons, selected rings, focus · `onInk` text on an ink
  button · `ink2` avatar initials, body text on tints · `ink3` strong secondary
  text, inactive nav · `dim` secondary text, captions, meta · `faint` the
  lowest text colour, **only on page, canvas, surface, sunken** ·
  `placeholder` = faint · `iconDim` chevrons and inactive icons only, **never
  text**.
- Check-in: `checkin` the hero on Home and the sidebar Start · `checkinPage`
  the check-in flow's page · `checkinRaised` side panels in the iPad check-in ·
  `checkinChip` queue chips on the hero, the current queue row ·
  `checkinStrip` the undo strip · `checkinKey` kbd on dark · `checkinTrack`
  progress segments still to come (3:1 on the page) · `checkinInk` text on
  dark · `checkinInk2` queue rows not yet current · `checkinDim` secondary text
  on dark · `checkinFaint` tertiary text on dark · `checkinKbdInk` kbd text on
  dark · `checkinOn` / `checkinOnInk` the white Start button and its text
  (same in both themes) · `checkinFocus` focus on dark · `checkinSidebar`,
  `checkinSidebarGo`, `checkinSidebarGoInk` the sidebar's "6 to go · Start"
  (in dark the sidebar is the surface grey, so it lifts to the chip grey and
  its Start becomes the hero's white button).
- `onSolidWash` chips, nudge buttons, unselected picks on a label solid ·
  `onSolidWash2` the "Off your profile" pill on a card · `scrim` the sheet
  scrim (iOS draws its own dimming; use this only for a custom overlay) ·
  `solidRing` the inner ring a solid gets on a surface in dark.
- `brandSheet`, `brandPaper`, `brandPaperFar`, `brandCell`, `brandBrick`,
  `brandMustard`, `brandMoss`, `brandSlate`, `brandPlum`, `brandShadow`: the
  app's mark and nothing else (§3.6; D-42). The same in both themes, since
  the mark is a picture; its tile is `checkin`.

### 3.3 The label palette (seven labels × fifteen roles × two themes)

Generated from `tokens.css` (raw `--<label>-<role>` values resolved through the
`[data-label]` blocks). Solids, on-solid roles, dots and brights are the same
in both themes; tints, inks, marks, softs, mids and rings change.

**Light**

| Role | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| `solid` | `#C8432B` | `#2563C9` | `#F2B53A` | `#1F7A50` | `#5B47D6` | `#8A6F4A` | `#6B6A75` |
| `on-solid` | `#FFFFFF` | `#FFFFFF` | `#17161D` | `#FFFFFF` | `#FFFFFF` | `#FFFFFF` | `#FFFFFF` |
| `on-solid-dim` | `#FFF6F4` | `#E8EFFB` | `#3D2E0A` | `#E7F4EC` | `#E2DEF8` | `#FFFAF5` | `#F0F0F3` |
| `on-solid-line` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#17161D @ 60%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` |
| `on-white` | `#A8361F` | `#1F4C99` | `#5A3E03` | `#1C5E3D` | `#3B2BA8` | `#5E4A2E` | `#4A4954` |
| `glass` | `#17161D @ 18%` | `#17161D @ 18%` | `#FFFFFF @ 30%` | `#17161D @ 18%` | `#FFFFFF @ 14%` | `#17161D @ 18%` | `#17161D @ 18%` |
| `tint` | `#F9E1DB` | `#E0EAFA` | `#FCEFCF` | `#DDEFE5` | `#E9E5FB` | `#EFE7DB` | `#EEEEF2` |
| `ink` | `#A8361F` | `#1F4C99` | `#7A5404` | `#1C5E3D` | `#4232A8` | `#6A5233` | `#4A4954` |
| `ink-deep` | `#7A3A2B` | `#173A75` | `#5A3E03` | `#154630` | `#33268A` | `#523F26` | `#3E3C47` |
| `mark` | `#C8432B` | `#2563C9` | `#A87508` | `#1F7A50` | `#5B47D6` | `#8A6F4A` | `#6B6A75` |
| `soft` | `#EDC4BA` | `#C3D5F3` | `#F3D998` | `#A9D3BB` | `#D3CCF4` | `#DCCDB6` | `#D6D5DD` |
| `mid` | `#E9A99A` | `#9FBCEC` | `#EDC66E` | `#8CC4A6` | `#B9AFF2` | `#C9B395` | `#BDBCC6` |
| `dot` | `#E0573D` | `#5B8FE8` | `#F2B53A` | `#3FA672` | `#8E80EA` | `#B39770` | `#8C8A96` |
| `bright` | `#EE9A87` | `#93B6F0` | `#F6CB70` | `#7FCBA2` | `#A99DF0` | `#C8B08C` | `#B4B2BE` |
| `ring` | `clear` | `clear` | `#8A6F1A` | `clear` | `clear` | `clear` | `clear` |

**Dark**

| Role | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| `solid` | `#C8432B` | `#2563C9` | `#F2B53A` | `#1F7A50` | `#5B47D6` | `#8A6F4A` | `#6B6A75` |
| `on-solid` | `#FFFFFF` | `#FFFFFF` | `#17161D` | `#FFFFFF` | `#FFFFFF` | `#FFFFFF` | `#FFFFFF` |
| `on-solid-dim` | `#FFF6F4` | `#E8EFFB` | `#3D2E0A` | `#E7F4EC` | `#E2DEF8` | `#FFFAF5` | `#F0F0F3` |
| `on-solid-line` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#17161D @ 60%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` | `#FFFFFF @ 70%` |
| `on-white` | `#A8361F` | `#1F4C99` | `#5A3E03` | `#1C5E3D` | `#3B2BA8` | `#5E4A2E` | `#4A4954` |
| `glass` | `#17161D @ 18%` | `#17161D @ 18%` | `#FFFFFF @ 30%` | `#17161D @ 18%` | `#FFFFFF @ 14%` | `#17161D @ 18%` | `#17161D @ 18%` |
| `tint` | `#3B2320` | `#1C2840` | `#3A2F17` | `#17332A` | `#29244E` | `#352C21` | `#2A2933` |
| `ink` | `#F4A797` | `#9DBDF5` | `#F2C86A` | `#8FD3AE` | `#BDB2F7` | `#D9C29E` | `#C4C2CF` |
| `ink-deep` | `#F9C9BE` | `#C4D8FA` | `#F8DDA0` | `#BCE6CF` | `#D8D1FB` | `#EADCC4` | `#DCDAE3` |
| `mark` | `#E0573D` | `#5B8FE8` | `#F2B53A` | `#3FA672` | `#8E80EA` | `#B39770` | `#8C8A96` |
| `soft` | `#5E342D` | `#2B4068` | `#5C4A22` | `#24503F` | `#3D3670` | `#52443A` | `#3E3D48` |
| `mid` | `#8C4A3D` | `#3F5F9A` | `#8C6D2A` | `#2F7457` | `#5546A8` | `#7A6447` | `#5C5B66` |
| `dot` | `#E0573D` | `#5B8FE8` | `#F2B53A` | `#3FA672` | `#8E80EA` | `#B39770` | `#8C8A96` |
| `bright` | `#EE9A87` | `#93B6F0` | `#F6CB70` | `#7FCBA2` | `#A99DF0` | `#C8B08C` | `#B4B2BE` |
| `ring` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` | `#FFFFFF @ 18%` |

What each role is for (keep as doc comments on `LabelPalette`):

| Role | Use |
|---|---|
| `solid` | Check-in card, swatch, bar, progress fill, MonthGrid done day, ledger dot (a RowIcon and TrackerRow's tile were on it until D-37: they are on the tint now, under the tracker's emoji) |
| `onSolid` | Text and icons on the solid (white, or ink on mustard and on a pale colour of the owner's own); the focus tint on a solid |
| `onSolidDim` | Secondary text on the solid (a card's hint, MiniBars day letters on a card) |
| `onSolidLine` | An outline button or field outline on the solid (3:1): "Change it first", NoteInput on a card |
| `onWhite` | Label-coloured text on a white pick or button on the solid ("Log 5.9 km", a chosen pick, a logged rating); a line icon on the white circle a card's or a hero's emoji sits on (D-37) |
| `glass` | The unselected answer or pick on a card (white glass on plum and mustard as drawn; a dark wash elsewhere, so white text keeps 4.5:1) |
| `tint` | Tile, chip, ledger cell, your standings row, a page-side pick, TrackerRow action, a RowIcon and TrackerRow's tile under the tracker's emoji (D-37) |
| `ink` | Text on the tint |
| `inkDeep` | The strongest label text on the tint (a tile's unit and note, TileQuote) |
| `mark` | Bars, lines, rings and filled day boxes drawn on the tint or a page (3:1) |
| `soft` | Empty-day stubs, ring tracks, goal and baseline lines, todo boxes (decorative) |
| `mid` | Other people's standings bars, a second category shade (HBar) |
| `dot` | The queue-chip dot on the dark hero, CheckinQueue to-come dot |
| `bright` | The current progress segment and chart marks on the check-in page |
| `ring` (+ `ringWidth`) | The inner ring a solid needs on a surface: mustard's `#8A6F1A` outline in light at **1.5pt**; a white 18% ring on every label in dark at **1pt** (`--solid-ring-w`) |

`--l-ring-shadow` (`inset 0 0 0 var(--solid-ring-w) var(--l-ring)`) is a
modifier in Swift: `.solidRing(in: shape)` draws
`shape.strokeBorder(label.palette.ring, lineWidth: ringWidth)` as an overlay,
where `ringWidth` is 1.5 in light and 1 in dark (TrackerKit
`LabelTokens.ringWidth(_:)`, the theme read from
`@Environment(\.colorScheme)` inside the modifier: this is the one sanctioned
place a value, not a colour, depends on the appearance). Apply it to every
solid that sits on a surface: swatches, RowIcon, TrackerRow icon, Button
`label`, ledger dot, MonthGrid done day, standings "you" fill, ProgressBar
`label` fill, Tile pressed action, HBar surface fill, RatingInput/YesNo logged
answer on a page, Sidebar mark (`solidRing` token), CheckinCard and its peek,
the ChoiceCard title swatch (D14), TrackerRow's `solid` action, and the
page-surface primaries that sit on `l.solid` (AmountInput, CountInput and
NoteInput Log, ClockFace Start, RepeatForm "Log the same again"). On a card
(the check-in) those primaries are `white` and take no ring.

Label names (Swatches and VoiceOver): Brick, Slate, Mustard, Moss, Plum,
Kraft, Grey (`TrackerLabel.displayName`). `utils/labels.js#labelName`
(`TrackerLabels.labelName`) returns "None" for grey in legacy
contexts; the Swatches picker says "Grey". A colour of the owner's own is
named by its hex (`#C2267A`) in both.

### 3.3.1 A colour of an owner's own (web D-37)

A tracker's `color` may be a hex (`#RRGGBB`, upper case; 04 §2.13). Its
fifteen roles are not in `tokens.css`: the web's `utils/customColor.js`
works them out, in light and in dark, and `utils/labelStyles.js` writes
them as a rule for `[data-label="#RRGGBB"]` the first time the colour is
read. The rules, in the web's order:

1. The solid is the colour as picked, with ink words on it where ink reads
   (4.5:1) on the solid and on the two washes primitives lay over a solid,
   else white words where white reads. About a quarter of all colours take
   neither: there the solid is drawn a little darker (2% toward ink at a
   time, until white reads) or a little lighter (toward white, until ink
   reads), whichever moves it less. The record keeps the pick; only the
   drawing changes (`nudged`).
2. The tint is the solid let down into the page (84% page in light, 80% in
   dark), and further until the page's own text reads on it. One that
   would then be the page itself is held a shade off it (`TINT_SHOWS`:
   1.12 in light, 1.25 in dark).
3. Words and marks on the tint are the solid pulled toward ink (light) or
   white (dark) until they read: 4.6:1 for words, 3:1 for marks, the marks
   on the page, the canvas and a panel too.
4. The dot and the bright shade (the check-in's dark page) are the solid
   lifted toward white until they show there, in both themes at once.
5. A solid that doesn't show against the page gets an inner ring: a darker
   shade in light (as mustard has), a stronger white in dark.
6. (2027-01-01.) A solid too near the page to be a fill on it at all (near
   white in light, near black in dark) is drawn a shade off the page in
   that theme, and rules 2 to 5 are then worked from that shade. A solid
   stands off a ground by lightness (`SOLID_SHOWS`: 1.25 in light, 1.5 in
   dark) or by hue (`SOLID_HUE`: a channel 48 of 255 away), and is held off
   the page, the surface and the canvas alike; its words on the tint are as
   strong as the grey label's own (`HELD_WORDS`, 7.6:1). So `solid`,
   `on-solid`, `on-solid-dim`, `on-solid-line`, `glass`, `dot` and `bright`
   may now differ between the themes for a hex. `customRoles(hex).held`
   says which themes hold it (`CustomColorRoles.heldLight`, `heldDark`);
   the top-level `solid` stays rule 1's.

`scripts/design/check-tokens.mjs` holds every pair it asserts for a label
over a sweep of 7,102 hex colours through `customRoles`, and that each
swept solid stands off the three grounds.

Swift: TrackerKit's `DesignTokens/CustomColor.swift` is the port (04
§2.13.1; `CustomColorTests` reads it against the web's answers for every
swept colour). `LabelTokens.colors(_ label: TrackerLabel)` answers a named
label's generated roles or a hex's `CustomColor.roles`, and
`Contrast.composite(_:label:theme:)` mixes either, so the app has one
path: `label.palette` and `label.mix(_:)` (`Color+Tokens.swift`). The
seven named palettes are made once; a hex's is made on first use and kept
in a small store behind a `Mutex` (96 colours, emptied when full: the
colour sheet makes one for every colour dragged over). Views never see the
difference: `.trackerLabel(TrackerLabels.colorIdOf(tracker))` as before.

**The spectrum.** `--spectrum` (the ring round the swatch that opens the
colour sheet) is a conic gradient of eight stops, the same in both themes:
`#E5484D`, `#F2B53A`, `#46A758`, `#12A594`, `#3E63DD`, `#8E4EC6`, `#D6409F`,
`#E5484D`. Paint, not a role: nothing reads against it.
`ios/Tools/export-tokens.mjs` writes the stops as `NeutralTokens.spectrum`
and the app reads them as `Palette.spectrum` (an `AngularGradient` from
the top, `angle: .degrees(-90)`, as `from 0deg` is). `--spectrum-track`,
`--shade-fall` and `--hue-solid` are the web's colour field's and have no
part here (C-287).

### 3.4 Derived colours (`color-mix` and composites)

The CSS modules mix colours in a few places. In Swift use
`Color.mix(with:by:in:)` (iOS 18 and later) with `in: .device` (sRGB, the
same space as `color-mix(in srgb)`), or the precomputed opaque values below
(generated; each depends only on the label and theme). Prefer the
precomputed values where a contrast check depends on them (they are what
`check-tokens.mjs` measured). Values are rounded half up per channel (JS
`Math.round` on the exact mix; `RGBA.rounded()` uses `jsRound`). TrackerKit
builds each with `Contrast.composite(_ kind: LabelComposite, label:,
theme:)`, the CSS module's own layering and `color-mix` in the JS's order
(`over` composites; `RGBA.mix(a, b, fraction: p)` is `color-mix(in srgb, a
p, b)`), one `LabelComposite` case per row in this order: `washOnSolid`,
`wash2OnSolid`, `glassOnSolid`, `onSolidLineOnSolid`, `onSolid16OnSolid`,
`onSolid25OnSolid`, `onSolid12OverWashOnSolid`, `missLine`
(`mix(mark, tint, fraction: 0.78)`), `tint85Mark`, `tint92Mark`, `tint90Ink`
(`mix(tint, ink, fraction: 0.9)`), `surface65OnTint`. All 168 (12 × 7 × 2)
are bit-identical to the ones `export-tokens.mjs` computes from the web's
maths (measured at `2ac5180`), and rounded they equal every cell below
exactly; `ContrastTests` asserts the unrounded channels within 1e-9 and the
rounded hex exactly, so a test needs no ±1 allowance.

**Light**

| Composite | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| wash on solid (icon circle, nudges, pick on card, RepeatForm panel) | `#A83B28` | `#2255AA` | `#CB9835` | `#1E6847` | `#4F3EB5` | `#755F42` | `#5C5B65` |
| wash-2 on solid (Off your profile pill) | `#A13928` | `#2252A3` | `#C29234` | `#1D6445` | `#4C3CAD` | `#715B40` | `#595862` |
| glass on solid (unselected answer / pick on card) | `#A83B28` | `#2255AA` | `#F6CB75` | `#1E6847` | `#7261DC` | `#755F42` | `#5C5B65` |
| on-solid-line on solid (outline button on card) | `#EFC7BF` | `#BED0EF` | `#6F5629` | `#BCD7CB` | `#CEC8F3` | `#DCD4C9` | `#D3D2D6` |
| on-solid 16% on solid (SolidHero icon circle) | `#D1614D` | `#487CD2` | `#CF9C35` | `#438F6C` | `#7564DD` | `#9D8667` | `#83828B` |
| on-solid 25% on solid (ProgressBar on-solid track) | `#D67260` | `#5C8AD7` | `#BB8D33` | `#579B7C` | `#8475E0` | `#A79377` | `#908F98` |
| on-solid 12% over wash on solid (RepeatForm row) | `#B35242` | `#3D6AB4` | `#B58932` | `#397A5D` | `#6455BE` | `#867259` | `#6F6F78` |
| miss-line: mark 78% + tint (DayBoxes missed outline) | `#D36652` | `#4E81D4` | `#BA9034` | `#499471` | `#7A6ADE` | `#A0896A` | `#888791` |
| tint 85% + mark (TrackerRow tint action hover/pressed) | `#F2C9C1` | `#C4D6F3` | `#EFDDB1` | `#C1DDCF` | `#D4CDF5` | `#E0D5C5` | `#DADADF` |
| tint 92% + mark (Tile hover/pressed) | `#F5D4CD` | `#D1DFF6` | `#F5E5BF` | `#CEE6D9` | `#DED8F8` | `#E7DDCF` | `#E4E3E8` |
| tint 90% + ink (RatingInput cursor on a page) | `#F1D0C8` | `#CDDAF0` | `#EFE0BB` | `#CAE1D4` | `#D8D3F3` | `#E2D8CA` | `#DEDEE2` |
| surface 65% on tint (TileSession row) | `#FDF5F2` | `#F4F8FD` | `#FEF9EE` | `#F3F9F6` | `#F7F6FE` | `#F9F7F2` | `#F9F9FA` |

**Dark** (the first seven rows are identical to light because solids do not
change)

| Composite | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| miss-line: mark 78% + tint | `#BC4C37` | `#4D78C3` | `#CA9832` | `#368D62` | `#786CC8` | `#977F5F` | `#767580` |
| tint 85% + mark | `#542B24` | `#253759` | `#56431C` | `#1D4435` | `#383265` | `#483C2D` | `#393842` |
| tint 92% + mark | `#482722` | `#21304D` | `#493A1A` | `#1A3C30` | `#312B5A` | `#3F3527` | `#32313B` |
| tint 90% + ink | `#4E302C` | `#293752` | `#4C3E1F` | `#234337` | `#38325F` | `#453B2E` | `#393843` |
| surface 65% on tint | `#271E21` | `#1C202D` | `#27221E` | `#1A2325` | `#211E31` | `#252122` | `#212028` |

Other mixes, not label-dependent (use `Color.mix` or opacity at the point of
use):

- Button `sub` line: `currentColor` at 82% (foreground `.opacity(0.82)`).
- Press state layers: foreground at 8% (hover, iPad pointer) and 14%
  (pressed), drawn as an overlay in the button's shape (§5.6).
- Primary button's key hint: `--kbd-bg: mix(on-ink 16%, ink)`; ink button's
  kbd text `on-ink`; on a label button `on-solid-wash` with `on-solid` text.
- RatingInput cursor on a card: `mix(glass, on-solid 14%)`; hover
  `mix(glass, on-solid 10%)` (glass is translucent: draw `glass` then an
  `onSolid.opacity(0.14)` layer).
- MiniBars on a solid: stub `onSolid.opacity(0.35)`; MiniLine on a solid:
  line `onSolid` at 55% opacity, baseline `onSolid.opacity(0.35)`.
- DayBoxes on a solid: done `onSolid`, todo `onSolid.opacity(0.4)`, missed
  outline `onSolid.opacity(0.55)`.
- Skeleton sweep: `ink.opacity(0.06)` moving across `fill2`.
- Sidebar mark: none; the mark is a picture (§3.6), its sheets' shadows
  `brandShadow` at 50%.
- Sidebar Start hover/press: `mix(checkinSidebar, checkinInk 10%)`.
- FocusBar exit hover/press: foreground at 10%.
- ChipRadio hover: `mix(chipFill, ink 6%)`; Stepper nudge hover
  `mix(nudgeBg, ink 6%)`; AmountInput/CountInput nudge hover
  `mix(nudgeBg, nudgeFg 8%)`.
- CheckinQueue done-row hover: `checkinChip.opacity(0.7)`.
- Empty state on a sunken card: secondary buttons use `fill3` instead of
  `fill` (so they stay visible).

### 3.5 Translucency, rings, outlines and shadows

| Web | SwiftUI |
|---|---|
| `box-shadow: 0 1px 0 var(--rule)` (hairline under a row) | `.overlay(alignment: .bottom) { Rectangle().fill(Palette.rule).frame(height: 1).offset(y: 1) }`; helper `.hairline(.bottom)` |
| `--shadow-hairline-top` | the same at `.top`, `offset(y: -1)` |
| `inset 0 0 0 Npx C` (inner ring) | `.overlay(shape.strokeBorder(C, lineWidth: N))` |
| `0 0 0 Npx C` (outer ring, spread) | `.background(shape.inset(by: -N).fill(C))` or a stroke on a shape inset by `-N/2` |
| `<DashedOutline radius={r} />` in `C` (still to come; web spec §10.60) | `.dashedOutline(C, in: RoundedRectangle(cornerRadius: r))`: 1.5 wide, a whole number of dashes round the box, each with its gap close to 4.6 long and 58% of it drawn (`DashedOutlineGeometry.dashes(width:height:radius:)`, TrackerKit, the web's `ui/dashes.js`) |
| `--shadow-raised` `0 1px 2px rgba(23,22,29,.14), 0 0 0 1px var(--line)` (dark: `rgba(0,0,0,.5)`) | `.shadow(color: Palette.raisedShadow, radius: 1, y: 1)` plus a 1pt `line` outer ring; `raisedShadow` = `#17161D @ 14%` light, `#000000 @ 50%` dark |
| `--shadow-card` `0 20px 40px rgba(0,0,0,.35)` | `.shadow(color: .black.opacity(0.35), radius: 20, y: 20)` (CSS blur ≈ 2 × SwiftUI radius) |
| `--shadow-sheet` `0 -10px 40px` 20% / 50% | the system sheet shadow; for a custom panel `.shadow(color: .black.opacity(0.2 or 0.5), radius: 20, y: -10)` |
| `--shadow-dialog` `0 20px 60px` `rgba(23,22,29,.24)` / `rgba(0,0,0,.6)` | `.shadow(color: …, radius: 30, y: 20)` (toasts, menus, iPad dialogs if custom) |
| `--shadow-page` `-10px 0 40px` `rgba(0,0,0,.12)` / `rgba(0,0,0,.45)` (the page sliding in over the last on a phone, spec §3.5) | none: the native `NavigationStack` push draws its own edge shadow (§5.5), so no Swift token |
| `--scrim` | the system dimming behind sheets; `Palette.scrim` only for a custom overlay |

Name the shadow colours in `Palette` as themed tokens: `raisedShadow`
(`#17161D@14%` / `#000000@50%`), `sheetShadow` (`#000000@20%` /
`#000000@50%`), `dialogShadow` (`#17161D@24%` / `#000000@60%`), `cardShadow`
(`#000000@35%` both).

### 3.6 Themes

- The setting is **System, Light or Dark**, synced in
  `preferences.theme` (the singleton `app.ethogram.preferences` record);
  the web caches it on the device (`ui-theme`) for the first paint. On iOS,
  cache it in `@AppStorage("ui-theme")` and apply it at the scene root with
  `.preferredColorScheme(choice == .system ? nil : (choice == .dark ? .dark :
  .light))`. When the preferences record loads, the record wins and the cache
  is updated (the web's `PreferencesSync`).
- An account change (P9.1, D-29: a switch, or signing out of the account
  you're in and carrying on as the next; on iOS an in-process store swap,
  03 §2.2a, where the web reloads) keeps `ui-theme` as it is: the cache is
  the device's, never keyed by DID. The scene keeps that appearance until
  the new account's preferences record lands, then the record wins as
  above; a record with no theme reads System (11 §2.11, the web's
  `PreferencesSync` on the reload). Nothing animates the change.
- Never branch on the theme in a view (rule 5). The only appearance-dependent
  non-colour value is `ringWidth` (§3.3).
- The check-in's full-screen page uses `checkinPage`; the web points the
  browser chrome at it (`setChromeColor('--checkin-page')`). On iOS give the
  check-in's toolbar `.toolbarColorScheme(.dark, for: .navigationBar)` (and
  `.toolbarBackground(Palette.checkinPage, for: .navigationBar)`) so the status
  bar is light on the dark page in both themes, without forcing the subtree's
  colour scheme (§3.1 pitfall).
- Launch screen: `page` (`#FFFFFF` / `#131218`); set the UILaunchScreen
  background colour to a named asset colour with both appearances
  (`LaunchBackground`, 00 §1.3 edit 4; asset colours are required where the
  system reads a colour outside the code). **The web's installed-app splash
  is the check-in ink `#17161D` in both themes** (P7.2: `vite.config.js`
  `theme_color` and `background_color`, spec §10.6, architecture.md
  "Theme"), because a web manifest takes one colour and a white splash on a
  dark device is the worse jump. An asset colour set has an Any and a Dark
  appearance, so iOS avoids both jumps by painting the page colour of the
  appearance it launches in, and keeps `page`. The one case that still
  jumps is an in-app Light or Dark override that differs from the system
  appearance (the launch screen follows the system, `preferredColorScheme`
  applies once the scene draws); the web has the same jump in one of the two
  overrides.
- **App icon and the mark** (D-42, 2026-12-31; it replaces P7.2's white dot
  and halo). One drawing, `src/ui/brandMark.js`, on a 1024 grid: a sheet
  (536 by 800, corner radius 100, at 244, 112) drawn three times, turned
  about one pivot (512, 940) by 12°, 2° and −8°, back to front in
  `brandPaperFar`, `brandPaper` and `brandSheet`; on the front sheet, turned
  with it, fifteen cells (108 square, radius 30, three columns at x 326,
  458, 590 and five rows at y 194, 326, 458, 590, 722) whose filled ones
  spell an E, each row a colour, top to bottom `brandBrick` (3 cells),
  `brandMustard` (1), `brandMoss` (2), `brandSlate` (1), `brandPlum` (3), the
  rest `brandCell`; under each sheet a soft shadow, offset (6, 16), blur 16,
  `brandShadow` at 50%. The stack is centred on the tile by the middle of
  its own box (`stackMiddle`) and drawn at 0.99 of the grid
  (`stackTransform`). The tile is the check-in ink (`checkin`).
  - **The app icon**: that drawing on a full-bleed square tile with no
    rounding of its own (iOS rounds the corners and crops nothing), the one
    1024×1024 PNG in `Assets.xcassets/AppIcon`, opaque and with no alpha
    channel. `ios/Tools/export-mark.mjs` writes it from the drawing; it is
    byte for byte the brand kit's `brand/icon/png/icon-square-1024.png`, and
    `public/apple-touch-icon.png` is the same at 180. A layered icon (the tile as the background
    layer, the stack as the foreground) would let the system draw its dark,
    tinted and clear looks from layers **[unverified: the 27 SDK's layered
    icon format and how it derives those looks were not checked; nor was
    how a tinted look reads with five row colours]**. The tile is already
    ink, so a dark look needs no other colour.
  - **In the app** (the sidebar's brand, the sign-in, the landing, first
    run and a public page's bar; §9.12, 11): `AppMark`
    (`Tracker/Screens/Auth/BrandMark.swift`), 34pt. The tile is drawn in
    SwiftUI: `checkin`, its corner radius 22.37% of its side (229 of 1024;
    `Radius.sidebarMark`, 7.6), the 1pt `solidRing` inside it, so it lifts
    in dark as every solid does. Over it, clipped to the tile, the stack
    alone on a clear ground: the image `AppMark` in `Assets.xcassets`, PNGs
    at 1x, 2x and 3x that `export-mark.mjs` renders from the same drawing.
    PNGs and not an SVG because the sheets' shadows are an SVG filter
    **[unverified: whether an asset catalogue's SVG import draws
    `feDropShadow` was not checked]**. The colours are the `brand*` tokens:
    the hex values live in `tokens.css`, the generated `NeutralTokens` and
    the rendered images, not in hand-written Swift, so §1's no-hex lint is
    unaffected. `Palette` has the ten (`ColourTokenTests` holds it to every
    token), though no view reads them. **[not built: the Swift and the
    images were written on Linux on 2026-12-31 and the Swift only parsed;
    nobody has built the app with them or seen the icon or the mark in a
    simulator.]**
- Accent colour: the app's accent is **ink** (`AccentColor` asset
  `#17161D` / `#F2F1F6`), never a brand hue. The system uses it for toggles,
  focus, links in `Text(markdown)`.

### 3.7 Contrast checks to port (`check-tokens.mjs`)

Port the pair list to TrackerKit, evaluated for both themes and, where
marked "each label", for all seven labels. A translucent foreground is
composited over its background first (`over()`); a stack `[a, b]` means `a`
over `b` (bottom opaque). Built (K1.4): the list is data, `ContrastPairs.all`
in `DesignTokens/Contrast.swift` (122 pairs, each `ContrastPair` naming its
CSS tokens, minimum, note and whether it runs for each label), expanded by
`ContrastPairs.checks()` and measured with `Contrast.luminance` and
`Contrast.ratio(_:_:)` (`Contrast.text` 4.5, `Contrast.ui` 3). It is tested
by `Tests/TrackerKitTests/Design/ContrastTests.swift` against
`TokenOracle.swift`, which `ios/Tools/export-tokens.mjs` writes from
`check-tokens.mjs`'s own code (each check's tokens, hexes and ratio).

| Foreground | Background | Min | Notes |
|---|---|---|---|
| `ink`, `ink2`, `ink3`, `dim` | `page`, `canvas`, `surface`, `sunken`, `fill`, `fill2`, `fill3`, `fillOn`, `raised`, `chipFill` | 4.5 | text on neutral surfaces |
| `ink2` | `avatar` | 4.5 | avatar initials |
| `faint`, `placeholder` | `page`, `canvas`, `surface`, `sunken` | 4.5 | faint only on these four |
| `onInk` | `ink` | 4.5 | ink button |
| `kbdInk` | `kbdBg` | 4.5 | key hint |
| `ink`, `ink2`, `dim`, `l.ink`, `l.inkDeep` | `l.tint` | 4.5 | each label |
| `l.onSolid` | `l.solid`; `[onSolidWash, l.solid]`; `[onSolidWash2, l.solid]`; `[l.glass, l.solid]` | 4.5 | each label |
| `l.onSolidDim` | `l.solid` | 4.5 | each label (hint on a card) |
| `l.onWhite` | `white` | 4.5 | each label (chosen pick, Log) |
| `checkinInk`, `checkinInk2`, `checkinDim`, `checkinFaint` | `checkin`, `checkinPage`, `checkinChip`, `checkinRaised`, `checkinStrip`, `checkinSidebar` | 4.5 | the check-in surface |
| `checkinKbdInk` | `checkinKey` | 4.5 | |
| `checkinOnInk` | `checkinOn` | 4.5 | white Start |
| `checkinSidebarGoInk` | `[checkinSidebarGo, checkinSidebar]` | 4.5 | sidebar Start |
| `lineField`, `iconDim` | `page`, `canvas`, `surface`, `sunken` | 3 | field outline, chevrons |
| `focus` | `page`, `canvas`, `surface`, `sunken`, `fill`, `fill2`, `fillOn` | 3 | focus ring |
| `checkinFocus` | `checkin`, `checkinPage`, `checkinChip`, `checkinRaised` | 3 | |
| `l.onSolid` | `l.solid` | 3 | focus on a card |
| `[l.onSolidLine, l.solid]` | `l.solid` | 3 | outline button on a card |
| `checkinTrack`, `white` | `checkinPage` | 3 | progress |
| `l.bright` | `checkinPage` | 3 | each label: current segment |
| `l.dot` | `checkinChip` | 3 | each label: queue dot |
| `l.mark` | `l.tint`, `page`, `surface`, `canvas` | 3 | each label: marks |
| `ink` | `l.tint` | 3 | each label: focus on a tile |
| swatch: max(`l.solid`, `l.ring` over `l.solid`) | `page`, `surface`, `canvas` | 3 | each label |

Expanded, the list is **260 checks per theme, 520 in all** (the number
`node scripts/design/check-tokens.mjs` prints; assert the same count so a
dropped pair fails; run again at web `71efad6`: 520, all pass, and no colour
token changed since `80b1978`): 51 neutral text pairs, 11 per label × 7 = 77 label text
pairs, 27 check-in pairs, 21 neutral 3:1 pairs, 12 per label × 7 = 84 label
3:1 pairs. A single translucent foreground is composited over the
background it is measured on; the swatch row takes the larger of the solid's
and the ring-over-solid's ratio. Built: 122 pairs expand to the same 520 in
the same order, each matching the oracle's tokens, hexes and printed ratio
(two places); run again at web `2ac5180`, still 520, all pass, and no colour
token changed (`tokens.css`'s one change is `--dur-reveal`, §5.5). Compare a
ratio within 1e-12 of the oracle's, relative, not for equality: Foundation's
`pow` on Linux and V8's differ in the last bit on 27 of the 534 (the 520 and
the 14 below), at most 3.5e-16 relative; the composites behind them are
bit-identical.

Also assert completeness (every role resolves for every label in both themes)
and that the page colour equals the launch-screen colour. Built:
`pageIsThePrePaintColour` checks `NeutralTokens.page` (what `Palette.page`
reads) against `src/app/theme.js`'s `PAGE_COLORS` (`#FFFFFF`, `#131218`);
the asset's half (`LaunchBackground` equal to it) needs the app target
(A4.1). Known values for a sanity check: ink on page 17.97:1 light /
16.58:1 dark; dim on fill2 5.70 / 6.06; faint on surface 5.07 / 5.87;
lineField on surface 3.39 / 3.77; checkinTrack on checkinPage 3.37 / 3.50
(unchanged at `2ac5180`).
`RGBA(hex:)` takes `#` and 3, 4, 6 or 8 hex digits (surrounding spaces
trimmed), as `check-tokens.mjs`'s `parseColor` reads a hex, and refuses
anything else; `parseColor` also lets 5 and 7 digits through (no token uses
them), and its `rgba()` and `transparent` forms reach Swift already
resolved in the generated tables.

Decorative pairs (never asserted): `rule`/`surface`, `line`/`surface`,
`lineStrong`/`sunken`, `lineDash`/`surface`, `grabber`/`surface`,
`fill`/`page`, `sunken`/`surface`.

Phase 8's drawings (web `ddecb23`; no colour token changed, the count is
still 520 and all pass) sit on pairs the list already asserts: a route line
and its marks are `l.mark` on `l.tint` (a tile), on `page`, `surface` or
`canvas` (a page, a card, the iPad canvas), and `l.onSolid` on `l.solid`;
ProgressBar's `tint` tone is `l.mark` against the tile's `l.tint`. Two
pairs it draws are **not** in `check-tokens.mjs`, measured at `ddecb23`
with its own maths (scratch `probe.mjs`, below):
- `l.mark` on `sunken` (a route in the import sheet's rows, 12's, which
  set the hole to `sunken`): 4.43, 5.13, 3.65, 4.81, 5.73, 4.27, 4.82
  light and 4.75, 5.54, 9.70, 5.85, 5.45, 6.42, 5.25 dark (brick, slate,
  mustard, moss, plum, kraft, grey), all at least 3. Assert it in
  `ContrastTests` as a separate iOS-only test, outside the 520 the parity
  count checks (C-191). Built as `ContrastPairs.iosOnly` (one pair,
  14 checks), `markOnSunkenIOSOnly`, with these printed values.
- `l.mark` on `l.soft` (ProgressBar `tint`: the bar on its track): 2.91 for
  mustard in light and 2.79 for brick in dark, the rest 3.01 to 4.66.
  Decorative (the figure and the target are printed beside the bar, which
  is hidden from VoiceOver), so never asserted, as the web does not.

Spec deviations already baked into these values (keep them): `checkinTrack` is
`#6B6A75` in both themes (DD2's `#4A4954` is 2:1); unselected answers use a
dark wash except on plum and mustard; hint text on brick and kraft solids is
near-white; mustard marks on the mustard tint use `#A87508`.

---

## 4. Typography

### 4.1 Fonts, where they come from, and the licence

- **Display: Gabarito**, weights 700 and 800 (headings, big numbers, buttons,
  segment labels, picks).
- **Text: Rethink Sans**, weights 400, 500, 600, 700, 800 (everything else).
- `font-variant-numeric: tabular-nums` everywhere (body default).
- Both are **SIL Open Font License 1.1**.
- On the web they are **not** files under `public/`: `src/ui/fonts.css`
  imports them from the npm packages `@fontsource/gabarito` and
  `@fontsource/rethink-sans` (both `^5.3.0`, resolved to 5.3.0 in
  `package-lock.json`), which Vite bundles as woff2/woff with latin and
  latin-ext subsets. The licence ships as `node_modules/@fontsource/<family>/LICENSE`.
  There is no Google Fonts link anywhere in the new UI, and the iOS app must
  not fetch fonts at runtime either.

For iOS, bundle **static TrueType instances** (CoreText registers TTF/OTF
reliably; do not rely on WOFF):

| File to bundle | Weight | PostScript name (verify, see below) | Used for |
|---|---|---|---|
| `Gabarito-Bold.ttf` | 700 | `Gabarito-Bold` | display at 700 (segments, Pick main, sub-titles at 700) |
| `Gabarito-ExtraBold.ttf` | 800 | `Gabarito-ExtraBold` | every heading and big number, buttons |
| `RethinkSans-Regular.ttf` | 400 | `RethinkSans-Regular` | body, notes, placeholders |
| `RethinkSans-Medium.ttf` | 500 | `RethinkSans-Medium` | captions, descriptions, meta |
| `RethinkSans-SemiBold.ttf` | 600 | `RethinkSans-SemiBold` | field values, row values, notes |
| `RethinkSans-Bold.ttf` | 700 | `RethinkSans-Bold` | row titles, labels, chips |
| `RethinkSans-ExtraBold.ttf` | 800 | `RethinkSans-ExtraBold` | strong row titles, chips, small buttons |

Source: the families' Google Fonts releases (`google/fonts`, `ofl/gabarito` and
`ofl/rethinksans`; the download's `static/` folder has these instances), or
instance them from the variable fonts with `fonttools varLib.instancer`. Put
them in `ios/Tracker/Resources/Fonts/`, list them under `UIAppFonts`
(`Fonts provided by application`) in Info.plist, and ship each family's
`OFL.txt` in the bundle with an Acknowledgements row (You › Settings ›
About, or wherever the You port file puts licences). Verify the PostScript
names at first run in DEBUG (`UIFont.fontNames(forFamilyName:)`) and fail
loudly if one is missing; a silent fallback to San Francisco would look
"almost right" and slip past review. Also verify the fonts carry the `tnum`
feature. **Checked (2026-12-22):** the seven files' names resolve (`FontCheck`
asserts them at a Debug launch); Gabarito has `tnum`; Rethink Sans has none
and needs none, its digits being one width at each weight.

### 4.2 The type scale

CSS px map 1:1 to points. Every role scales with Dynamic Type through
`Font.custom(name, size:, relativeTo:)`; line height and tracking are applied
by one modifier, `.type(_ role:, weight:)`. The line height is the 27 SDK's
`lineHeight(.exact(points:))`, and `CentredInLine` moves the letters to the
middle of the line, where CSS has them (the SDK puts the baseline a point size
below the line's top, 1 to 13 pt low). Two SDK faults to know: `ImageRenderer`
misplaces a text with an exact line height and a `minimumScaleFactor`, and
such a text is cut short where the height runs out, so a widget's line tries
its roles in turn (`GlanceLine`).

**The face (C-245).** Every heading the web makes with an `h1`, `h2` or `h3`
is Gabarito, the small ones in a sheet, a flow and a signed-out page too,
unless an artboard says otherwise. A button's words are Gabarito at 48 and 56,
its secondary and outline kinds among them; only a small button's are Rethink
Sans.

| Role (`TypeRole`) | CSS token | Size / line (pt) | Family | Default weight | Tracking | `relativeTo` | Where |
|---|---|---|---|---|---|---|---|
| `.heroXL` | `--fs-hero-xl` | 62 / 62 | display | 800 | −0.03em (SolidHero's value is the only primitive using it) | `.largeTitle` | the SolidHero figure on iPad (D6 "14.1", D13 "3rd"). Not the iPad CheckinHero number, which is a 60/62 literal at −0.02em (§4.3) |
| `.hero` | `--fs-hero` | 48 / 50 | display | 800 | −0.02em | `.largeTitle` | phone hero number, iPad card question (line 52) |
| `.question` | `--fs-question` | 40 / 44 | display | 800 | −0.02em | `.largeTitle` | phone card question; long hero headlines step down to it |
| `.titleXL` | `--fs-title-xl` | 42 / 48 | display | 800 | −0.02em | `.largeTitle` | page title on iPad |
| `.title` | `--fs-title` | 34 / 40 | display | 800 | −0.02em | `.largeTitle` | page title on phone; sub-page title on iPad |
| `.subtitle` | `--fs-subtitle` | 28 / 32 | display | 800 | −0.02em | `.title` | sub-page title (phone), SolidHero title, Tile `sm` number (at tracking 0) |
| `.sheet` | `--fs-sheet` | 26 / 30 | display | 800 | −0.01em | `.title2` | sheet title, Inspector title, LevelCard "Level 9" |
| `.section` | `--fs-section` | 19 / 24 | display | 800 | 0 | `.title3` | section heading ("So far today", "Standings"), Empty title |
| `.button` | `--fs-button` | 20 / 24 | display | 800 | 0 | `.title3` | primary button, Start, Log, YesNo "Yes" |
| `.buttonSm` | `--fs-button-sm` | 18 / 22 | display (text for secondary) | 800 (secondary 700) | 0 | `.headline` | md button, two-line button, secondary/outline lg, units, FocusBar title, app name |
| `.row` | `--fs-row` | 16 / 22 | text | 700 | 0 | `.callout` | row title, field value (600), Pick main, BackLink, segments (display 700) |
| `.rowSm` | `--fs-row-sm` | 15 / 20 | text | 700 | 0 | `.subheadline` | small buttons, chips, queue rows, tile title (800), menu items (600) |
| `.body` | `--fs-body` | 15 / 21 | text | 400 | 0 | `.subheadline` | notes, bios, hints, hero time line (500) |
| `.secondary` | `--fs-secondary` | 14 / 20 | text | 600 | 0 | `.subheadline` | legend (800), kicker, chips (md), Section meta, rating word |
| `.caption` | `--fs-caption` | 13 / 18 | text | 500 | 0 | `.footnote` | field label (700), subtitles, meta, PrivacyNote (600), hints |
| `.micro` | `--fs-micro` | 12 / 16 | text | 700 | 0 | `.caption` | tab label, kbd, ledger day heads, captions under charts, Button `sub` |
| `.nano` (literal) | 11px | 11 / 14 | text | 700 | 0 | `.caption2` | MiniBars day letters, MonthGrid `sm`, tab badge, "You" avatar |

Weights: `--fw-regular` 400, `--fw-medium` 500, `--fw-semibold` 600,
`--fw-bold` 700, `--fw-heavy` 800. Map to the font file, not to
`Font.Weight` (a custom font only changes weight by changing face):

```swift
enum ConceptFace { case display, text }
enum ConceptWeight: Int { case regular = 400, medium = 500, semibold = 600, bold = 700, heavy = 800 }
func conceptFontName(_ face: ConceptFace, _ w: ConceptWeight) -> String {
    switch face {
    case .display: return w.rawValue >= 800 ? "Gabarito-ExtraBold" : "Gabarito-Bold"
    case .text:    return ["RethinkSans-Regular", "RethinkSans-Medium", "RethinkSans-SemiBold",
                           "RethinkSans-Bold", "RethinkSans-ExtraBold"][(w.rawValue - 400) / 100]
    }
}
```

**Line height.** SwiftUI has no CSS `line-height`. The `.type()` modifier
computes the font's natural line height from
`UIFont(name:size:)` scaled by `UIFontMetrics(forTextStyle:)` and applies
`.lineSpacing(max(0, scaledLineHeight − font.lineHeight))` for multi-line text,
and, where a row's vertical rhythm depends on it (rows, chips, buttons), a
vertical padding of half the difference so a one-line label occupies the CSS
line box. If the iOS 27 SDK offers a line-height modifier on `Text`, prefer it
and drop the padding (verify; this file does not assume one).

**Tracking.** `.tracking(size × em)`: −0.02em at 48pt is `.tracking(-0.96)`.
`--ls-tighter` (−0.03em) is used by the 96/84/76/68/56pt numbers
(AmountInput, CountInput, ClockFace, SolidHero value).

**Tabular figures.** Apply `.monospacedDigit()` at the root of the app (the
web sets it on `body`); every number view inherits it.

**Text wrapping.** CSS `text-wrap: balance` (headings, picks, segments) has no
SwiftUI equivalent; use `.multilineTextAlignment` as drawn and accept natural
wrapping. `text-wrap: pretty` on the hero time line ("never one word on its
last line") is likewise best effort. `overflow-wrap: anywhere` on user-defined
names maps to SwiftUI's default (it breaks long words). Ellipsis truncation
(`white-space: nowrap; text-overflow: ellipsis`) is `.lineLimit(1)` with
`.truncationMode(.tail)`.

### 4.3 Literal display sizes

These sizes are pixel literals in module CSS (the README lists them as "sizes
without a token"). Give each a `@ScaledMetric` or a `TypeRole` case so it
scales:

| Where | Size / line | Face, weight | Tracking | `relativeTo` |
|---|---|---|---|---|
| AmountInput / CountInput number on a card | 96 / 100 (AmountInput's steps down to fit its slot, §4.4) | display 800 | −0.03em | `.largeTitle` (capped, §4.4) |
| AmountInput / CountInput number on a page | 76 / 80 (likewise) | display 800 | −0.03em | `.largeTitle` (capped) |
| ClockFace elapsed, card / page | 84 / 90, 68 / 72 | display 800 | −0.03em | `.largeTitle` (capped) |
| SolidHero value (phone / iPad) | 56 / 60, 62 / 62 | display 800 | −0.03em | `.largeTitle` |
| CheckinHero number on iPad | 60 / 62 | display 800 | −0.02em | `.largeTitle` |
| Tile value `xl`, `lg`, `md` | 44 / 44, 38 / 40, 34 / 36 | display 800 | −0.02em (`lg` 0) | `.largeTitle` |
| Stepper figure | 44 / 46 | display 800 | 0 | `.largeTitle` |
| RatingInput number (phone / iPad) | 32 / 34, 36 / 38 | display 800 | 0 | `.title` |
| Ring centre | 22 (the "/8" at 14, `l.ink`) | display 800 | 0 | `.title2` |
| Avatar 60 / 76 initials | 21 / 26 | display 800 | 0 | fixed (the circle is fixed) |
| Avatar 32/36/40/44 initials | 12 / 13 / 14 / 15 | text 800 | 0 | fixed |
| LevelCard level title ("Committed") | 17 | display 800, `ink3` | 0 | `.headline` |
| CheckinCard name on iPad, SolidHero aside strong | 17 / 22 | text 700 / 800 | 0 | `.headline` |
| RepeatForm "Log the same again" | 19 / 24 | display 800 | 0 | `.title3` |
| Sheet title with a leading icon | 24 / 28 | display 800 | −0.01em | `.title2` |

### 4.4 Dynamic Type rules

- Every text role scales. Big display numbers (96, 84, 76, 68, 62, 60, 56,
  48 when it is a number) cap at `DynamicTypeSize.xxxLarge` with
  `.dynamicTypeSize(...DynamicTypeSize.xxxLarge)` on the number only, keep
  `.lineLimit(1)` and add `.minimumScaleFactor(0.5)`, so "1:06:12" or "14.1"
  never wraps or clips. The words around them keep scaling. The web has no
  Dynamic Type and so no counterpart to these caps (spec §8 asks only that a
  reading reflows at 320px, below); whether the caps stand is 00 §8 I-30.
- **AmountInput's figure fits its slot** (web `ddecb23`,
  `AmountInput.jsx#fitLen`): a long figure ("157.4", "10.00", "100.00" on a
  phone's card) is never clipped under a nudge. Its size is
  `AmountFit.size(base:slot:text:)` (TrackerKit, §13): `min(base, slot /
  (max(fitLength(text), 1) × 0.55))`, where `base` is the role's scaled size
  (96 on a card, 76 on a page, after the cap above), `slot` the figure
  column's width (`onGeometryChange`), and `fitLength` counts a digit as 1
  and a "." or "," as 0.5 (a Gabarito 800 digit is 0.538em at −0.03em, so
  0.55 leaves a little over). The line height stays 100 (page 80), so the
  dial never moves as the figure grows. The same size is given to the
  typing field (from its draft), since `.minimumScaleFactor` does not
  apply to a `TextField`; the drawn number keeps `.minimumScaleFactor(0.5)`
  only as a backstop.
- A reading wraps rather than losing its end (spec §8, WCAG 1.4.10; on the
  web at 320px, on iOS at any width or text size): TrackerRow's name and
  subtitle take up to two lines each before a tail ellipsis
  (`.lineLimit(2)`), its metric lines wrap with no limit (a figure never
  split from its unit, a line breaking before its target, never inside it,
  §9.9), and ListRow's title and subtitle wrap inside their
  column (breaking a long word anywhere) and never run under the value.
- Controls grow with their text: never fix a height where the web sets
  `min-height`; use `.frame(minHeight:)`. Fixed heights in the web
  (RatingInput 132/96, YesNo 132/104, Progress 5/6, ProgressBar 10/8, cells
  32, swatches 44, avatars) stay fixed in points except where the text inside
  would clip; RatingInput words wrap inside the fixed box (hyphenation on),
  and at accessibility sizes the five answers may become a 5-row vertical list
  (`ViewThatFits` with a horizontal and a vertical arrangement), keeping
  "1, Awful" order.
- Rows (ListRow, TrackerRow, ChoiceCard, Field) reflow at accessibility sizes:
  value under title (ListRow), action under words (TrackerRow) using
  `ViewThatFits` or `@Environment(\.dynamicTypeSize).isAccessibilitySize`.
- The tab bar uses the system's large-content viewer for its labels
  (native `TabView` does this).
- Bold Text: custom fonts do not get bolder automatically. Read
  `@Environment(\.legibilityWeight)` in `.type()` and step one weight up
  (400→500…700→800, 800 stays) when it is `.bold`.

---

## 5. Shape, space, sizes, depth, motion

All values from `tokens.css`. In Swift, `CGFloat` statics in
`DesignSystem/Tokens/Metrics.swift`; the same numbers as `Double` in
TrackerKit `DesignMetrics` for tests and chart maths.

### 5.1 Radius (`Radius.`)

Use `RoundedRectangle(cornerRadius:, style: .continuous)` everywhere (the
native squircle reads as iOS; the web's circular corners are close enough
that the artboards still match by eye).

| Token | Swift | Value | Use |
|---|---|---|---|
| `--r-checkin-card` | `checkinCard` | 36 | check-in card and its peek |
| `--r-sheet` | `sheet` | 32 | sheet top, SolidPanel top, phone hero (`--r-hero` 32) |
| `--r-hero` | `hero` | 32 | phone CheckinHero |
| `--r-hero-desk` | `heroDesk` | 30 | iPad hero, SolidHero band on iPad |
| `--r-card` | `card` | 24 | cards, tiles (iPad), FeedCard (phone), LevelCard, Empty card, CheckinPanel, RepeatForm |
| `--r-card-lg` | `cardLarge` | 26 | Card, tiles on phone, FeedCard on iPad, dialogs |
| `--r-choice` | `choice` | 22 | ChoiceCard, CheckboxList box, CheckinCatchUp, iPad rating answers, AmountInput field |
| `--r-button` | `button` | 20 | primary buttons (56), Start (60), rating answers on phone, ListRow card variant |
| `--r-field` | `field` | 16 | fields, segmented track (iPad), Disclosure row, UndoStrip (phone), toast, menu, Standings row, StepList row, Pick on a page |
| `--r-pick` | `pick` | 18 | quick picks on a card, md button, segmented track (phone), SearchField md, RepeatForm repeat |
| `--r-segment` | `segment` | 12 | segments (iPad), ListRow highlight, chips md, RowIcon 40, Select face |
| `--r-nav` / `--r-chip` | `nav` / `chip` | 14 | nav items, chips, segments (phone), sm buttons, check-in card foot buttons |
| `--r-cell` | `cell` | 10 | ledger cells, RowIcon 32, menu items, TileSession rows |
| `--r-kbd` | `kbd` | 6 | key hint |
| `--r-full` | `full` | `.infinity` → use `Capsule()` / `Circle()` | pills, avatars, icon buttons |

Literal radii in modules: TrackerRow icon 11 (and RowIcon 36, `ddecb23`), TrackerRow action 22, MiniBars
bar 6 and stub 2, DayBoxes 5 (sm 4), MonthGrid day 9 (sm 8), Progress segment
3, ProgressBar 5 (sm 4), Standings bar 3, HBar 6/5, ChoiceCard swatch 7,
Skeleton 7, the mark's tile 22.37% of its side (7.6 at 34pt; §3.6), CheckinHero chip 16 (iPad 18), UndoStrip iPad
pill 22 and its buttons 17, CheckinCard pill 14 (iPad 15).

### 5.2 Space (`Space.`)

4pt base: `s1` 4 · `s2` 8 · `s3` 12 · `s4` 16 · `s5` 20 · `s6` 24 · `s7` 28 ·
`s8` 32 · `s10` 40 · `s12` 48 · `s14` 56 · `s16` 64.

- `gutter` 16: the phone side gutter.
- `gutterTitle` 22: headings sit at 22 on phone (a 6pt inset inside the 16
  gutter: Section heads, PageHeader titles).
- `mainPad` `clamp(16px, 4vw, 48px)`: on iPad, `min(48, max(16, width × 0.04))`
  of the detail column's width.
- `contentMax` 1120: the iPad main column's maximum width
  (`.frame(maxWidth: 1120)` centred).
- `subMax` 680 (`--sub-max`, 2027-01-01): the web's column for a sub-page
  of rows (Settings, Check-ins, Notifications), at the main column's
  leading edge. In `DesignMetrics.Space`; no screen of the app reads it yet
  (00 §8, I-150).

### 5.3 Sizes (`Size.`)

| Token | Value | Use |
|---|---|---|
| `--target` | 44 | the minimum hit target, everywhere (`.frame(minWidth: 44, minHeight: 44)` + `.contentShape`) |
| `--button-h` | 56 | primary button |
| `--button-h-panel` | 52 | primary in an iPad panel (Inspector foot) |
| `--button-h-sm` | 44 | header and row buttons |
| `--field-h` | 52 | text field, Pick md, segmented track (52 incl. 4 padding), IconButton lg, toast min height |
| `--row-h-min` | 50 | list row without subtitle |
| `--row-h` | 64 | list row with subtitle |
| `--chip-h` | 32 | chip, hero queue chip |
| `--cell` | 32 | ledger cell |
| `--swatch` | 44 | colour swatch |
| `--checkbox` | 22 | checkbox |
| `--avatar-size` | 40 | default avatar |
| `--icon` | 20 | default icon |
| `--tabbar-h` | 60 + `--tabbar-inset` (the home indicator, at least 8) | native TabView decides; for toast placement read the safe area instead |
| `--sidebar-w` | 232 | iPad sidebar column (`navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 260)`, 00 §5) |
| `--rail-w` | 320 (300 to 340) | iPad rail |
| `--inspector-w` | 340 | iPad inspector (`.inspector` width or a fixed column) |
| `--focus-col-w` | 240 | the iPad check-in's side columns |
| `--dialog-max` | 520 | iPad dialog width |
| `--fade-edge` | 24 | a box that scrolls itself fades this far in at an edge hiding more (`.scrollEdges`, §6.5); the web's tab bar fade, which iOS leaves to the system (§6.5) |
| `--fade-foot` | 32 | the fade rising from a bar the page runs on under (`ScrollFoot`, §6.5) |
| `--hint-w` / `--hint-h` | 56 / 26 | the web's scroll arrow, a tab on a bar's top edge since 2027-01-01 (`DesignMetrics.hintW`, `hintH`); the app draws no arrow (00 §8, I-150) |
| `--safe-top` / `--safe-bottom` | env insets | SwiftUI safe areas (do not add them by hand) |

Literal sizes worth naming: Start button 60; check-in card foot buttons 44;
card nudges 56 (page 52); Stepper nudges 48; rating answer 132 (page 96);
YesNo answer 132 (page 104); TrackerRow row 58 (taller when its name or
subtitle wraps, or when it has metric lines), action 64×44 (wide ≥76);
Disclosure row 52; ChoiceCard row min 62, tile min 92; Checkbox row 54;
StepList row min 60 with a 30 disc; UndoStrip 48 (iPad 44); Progress segment 5
(iPad 6); Ring 84 (phone tile 80) with an 8 stroke on an 80 box; queue dot 10;
ledger name dot 10; streak dot 8; IconButton md 48; Sheet grabber 40×5;
RouteLine 64×48 (`.sm`), full width × 88 (`.md`) and × 180 (`.lg`) (`ddecb23`);
ProgressBar's mark 2 wide, reaching 4 past the bar's top and bottom, with
a 1.5 ring (`7ad3c23`); StarRating `.md` five 44×44 boxes with a 32 star
(6 padding), `.sm` five 16×16 boxes with a 14 star (1 padding)
(`7ad3c23`).

### 5.4 Layers

`--z-bar` 10, `--z-overlay` 100, `--z-toast` 200. In SwiftUI: tab bar and
toolbars are system chrome; sheets are presentations; toasts live in their own
overlay window above everything (§9.7), so no z-index constants are needed
beyond `.zIndex` inside a ZStack (a focused segment or swatch drawn above its
neighbours: `zIndex(1)`).

### 5.5 Motion (`Motion.`)

| Token | Value | SwiftUI |
|---|---|---|
| `--dur-card` | 220ms | the next check-in card slides in from the right: `Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22)`; the undo strip's words for a new answer (below) |
| `--dur-sheet` | 240ms | a toast rises, a strip makes room, a sheet's scrim fades, the iPad dialog fades up (`Motion.sheet`; on iOS a toast's rise, §9.7) |
| `--dur-rise` | 420ms | a sheet rises; a flow rises over the page (phone). iOS: the system's sheet and `fullScreenCover` presentation, never re-timed; `Motion.rise` only for a custom overlay |
| `--dur-sink` | 280ms | a sheet or a flow goes back down. iOS: the system's dismissal; `Motion.sink` likewise |
| `--dur-push` | 380ms | the next page slides in over the last (phone). iOS: the native `NavigationStack` push and pop; no Swift constant is applied |
| `--dur-step` | 300ms | a flow's next step; a page shifts (web desktop). iOS: `Motion.step`, the step slide below; also a one-tap action's done mark and a bar's moving fill (below) |
| `--dur-tab` | 160ms | another place: a crossfade. iOS: `Motion.tab`, below |
| `--dur-reveal` | 480ms | the boot screen an update held dissolves into the app (web `2ac5180`, #172: `viewTransitions.js#revealTransition`, the kind `reveal`, below). iOS: `Motion.reveal` (`DesignMetrics.Duration.reveal`, 0.48), for the splash giving way to what comes next (11 §2.1a); the app has no launch update gate, so no other boot screen is held |
| `--dur-fade` | 120ms | the reduced-motion replacement for the slides: `.easeOut(duration: 0.12)` opacity only; a toast going (§9.7) |
| `--dur-quick` | 120ms | press and hover feedback; a menu closing (native `Menu` on iOS) |
| `--dur-chart` | 520ms | a chart draws in: bars rise, a line wipes in (web D-51, Trends and Insights; `main` on 2027-01-01). iOS: not ported. The app has neither Trends nor Insights (00's I-149); no `Motion` constant and no `DesignMetrics` value, and `DesignMetricsTests` names it as left out |
| `--chart-stagger` | 14ms | each bar, cell or row of a chart after the one before (web D-51). iOS: not ported, with `--dur-chart` |
| `--ease-out` | `cubic-bezier(0.2, 0.8, 0.2, 1)` | `.timingCurve(0.2, 0.8, 0.2, 1, duration:)` |
| `--ease-in-out` | `cubic-bezier(0.4, 0, 0.2, 1)` | `.timingCurve(0.4, 0, 0.2, 1, duration:)` |
| `--ease-settle` | `cubic-bezier(0.32, 0.72, 0, 1)` | a sheet, a page or a step settling: fast, then a long soft stop. `.timingCurve(0.32, 0.72, 0, 1, duration:)` (`Motion.settle`) |
| `--motion-slide` | 1, or 0 under reduced motion | `@Environment(\.accessibilityReduceMotion)` |

Under reduced motion the web turns `--dur-card`, `--dur-sheet`, `--dur-rise`,
`--dur-sink` and `--dur-step` into `--dur-fade` and `--motion-slide` into 0
(`tokens.css`), so a slide becomes a fade and a sheet fades in place; page
and step transitions and, since `2ac5180`, the boot screen's hand-off don't
start at all (`app/viewTransitions.js`, the hand-off through its
`canTransition`; `--dur-push`, `--dur-tab` and `--dur-reveal` keep their
values because nothing runs on them then); loops and smooth scrolling stop
(`base.css`). `DesignMetrics` (TrackerKit) holds the same numbers as
`Double` seconds: `card` 0.22, `sheet` 0.24, `rise` 0.42, `sink` 0.28,
`push` 0.38, `step` 0.30, `tab` 0.16, `fade` 0.12, `quick` 0.12, and the
three curves' control points.

- Card enter: insertion from 48pt to the right (`forward`) or left (`back`)
  with opacity 0 → 1 over 220ms ease-out. Implement it as an `AnyTransition`
  so reduce motion can swap it for a 120ms fade in one expression (a ternary
  between two different concrete `Transition` types does not type-check):
  `extension AnyTransition { static func cardSlide(_ e: Edge) -> AnyTransition
  { .asymmetric(insertion: .offset(x: e == .trailing ? 48 : -48)
  .combined(with: .opacity), removal: .opacity) } }`, then
  `.transition(reduceMotion ? AnyTransition.opacity : .cardSlide(edge))`, with
  the swap wrapped in `withAnimation(reduceMotion ? .easeOut(duration: 0.12) :
  .timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22))`. Exit animation is the
  screen's (the web has none; on iOS the outgoing card may fade).
- Sheets (spec §3.5): on the web a sheet rises over 420ms and goes over
  280ms on `--ease-settle`, solid all the way (no fade), its scrim fading
  over 240ms; that is the web copying iOS's own sheet (`Sheet.module.css`),
  so iOS keeps the native presentation and dismissal untouched. A sheet
  that opens as another closes (that one's button opened it) takes the
  closing one's scrim over, so the page behind keeps one dimness through the
  swap (`Sheet.jsx`, `data-handoff`). On iOS, where one sheet hands off to
  the next, present the second in the same presentation (swap the sheet's
  content, re-measuring its detent) rather than dismissing and then
  presenting, which would let the dimming dip and return; where the two are
  different presentations, accept the system's sequence.
- Dialog (iPad, if custom): fades up from 12pt and scale 0.98 over 240ms
  ease-out; exits with a 120ms fade (scale 0.98).
- Toast: rises 12pt with a fade over 240ms; goes by fading as it sinks 8pt
  over 120ms (`--dur-fade`) on `--ease-in-out`, fade only under reduce
  motion, taking no touches and hidden from VoiceOver from the moment it
  starts to go (web `ddecb23`, `Toast.module.css#toastOut`; the store side,
  `leaving`, is 02's `ToastCenter`, the transition 11's `ToastHost`, §9.7).
  Menu: drops 4pt as it opens and, since `ddecb23`, fades and lifts 4pt back
  as it closes, 120ms (`--dur-quick`) each way; the native `Menu` does its
  own opening and closing, so nothing is ported.
- **A one-tap action turning done** (web `ddecb23`, #167; `useJustDone.js`,
  `donePop` and `doneTick` in `TrackerRow.module.css` and `Tile.module.css`):
  the moment a button action's `pressed` goes from false to true (never when
  it is drawn already done, never on a link), the button pops once and its
  check draws in from the left. The check is the action's icon (a toggle's
  is always the check); an action with words and no icon only pops. It
  plays again on each later false → true, and turning back to false (an
  undo) clears it at once. Pop: scale 1 → 1.08 over the first 40% of 300ms
  (`--dur-step`) and back to 1 over the rest, each leg on `--ease-settle`.
  Check: revealed left to right over 300ms on `--ease-out`. Under reduce
  motion there is no pop and the check fades in over 120ms (ease-out). On
  iOS: `DesignSystem/Actions/JustDone.swift`, a `justDone(_ done: Bool)`
  modifier on the action button that bumps a counter in
  `.onChange(of: done) { old, new in if new && !old { pops += 1 } }`
  (`onChange` does not fire for the first value, as the web's hook ignores
  the first draw), then
  ```swift
  .keyframeAnimator(initialValue: 1.0, trigger: pops) { view, s in
      view.scaleEffect(reduceMotion ? 1 : s)
  } keyframes: { _ in
      let settle = UnitCurve.bezier(startControlPoint: UnitPoint(x: 0.32, y: 0.72),
                                    endControlPoint: UnitPoint(x: 0, y: 1))
      LinearKeyframe(1.08, duration: 0.12, timingCurve: settle)
      LinearKeyframe(1.0, duration: 0.18, timingCurve: settle)
  }
  ```
  and on the check glyph a mask `Rectangle().scaleEffect(x: reveal, anchor:
  .leading)` animated from 0 to 1 with `.timingCurve(0.2, 0.8, 0.2, 1,
  duration: 0.30)` (under reduce motion `.opacity` 0 → 1 with `.easeOut(
  duration: 0.12)` instead). Reviewed by eye, not compiled. The haptic is
  the action's own (§5.7), not part of this.
- **A bar's fill moves to a new value** (web `ddecb23`,
  `ProgressBar.module.css`): over 300ms on `--ease-settle`
  (`.animation(reduceMotion ? nil : .timingCurve(0.32, 0.72, 0, 1, duration:
  0.30), value: fraction)` on the fill's width); the first draw never
  animates (the web has no earlier width; `.animation(_:value:)` does not
  animate a first layout), and under reduce motion the fill jumps.
- **The undo strip's words** (web `ddecb23`, `UndoStrip.module.css`): each
  new answer's check and words fade in as they rise 4pt into place over
  220ms (`--dur-card`) on `--ease-out`; the old words go at once, with no
  exit. Under reduce motion they only fade, over 120ms. Undo and Add a note
  fade in once, when they first show, over the same 220ms (120ms), and do
  not move again on later answers. iOS: §9.11 UndoStrip.
- Button press: scale 0.98 (`scaleEffect(reduceMotion ? 1 : 0.98)`) plus a
  14% foreground overlay; hover (iPad pointer) 8%.
- Disclosure chevron rotates 180° over 120ms (no rotation animation under
  reduce motion; the end state still flips).
- Skeleton sweep: 1.4s ease-in-out loop of an `ink @ 6%` band; none under
  reduce motion. Busy spinner: 0.8s linear rotation; a still arc under reduce
  motion (the web caps it to one run; on iOS show `ProgressView()` which the
  system already adapts).
- Number changes (counts, the amount while dragging): `.contentTransition(
  .numericText(value:))`, off under reduce motion.
- Progress segment colour change: 120ms fade.
- **The scroll edges** (web `7ad3c23`, §6.5): a ScrollFoot's fade and a
  box's masked edge come and go over 120ms (`--dur-fade`) on `--ease-out`
  (`.animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.12), value:)`
  on the fade's opacity and on the mask's edge lengths). They stay under
  Reduce Motion: `--dur-fade` keeps its value there on the web, and a
  fade is no slide. The web's flow arrow (its 220ms rise on
  `--ease-settle`, its 120ms going on `--ease-out`, its two 1.1s bobs of
  4px on `--ease-in-out`) is not ported: iOS draws no arrow (§6.5).
  ProgressBar's mark (`7ad3c23`) moves to a new place at once: the web
  gives it no transition.

Spec §3.5 at `ddecb23` says the motion above in one sentence; quoted, so a
reviewer can hold the five new behaviours (the done mark, the bar's fill,
a toast going, a menu closing, the strip's words) against it: "A one-tap
action turning done (a row's or a tile's check) gives a small pop as its
check draws in from the left, once, over 300ms; a progress bar's fill
moves to a new value over 300ms (never on its first draw); a toast rises
12px as it comes and fades as it goes (120ms); a menu drops 4px as it
opens and fades back as it closes (120ms); the undo strip's words for each
new answer fade and rise 4px into place (220ms)." Its reduced-motion
sentence grew with them: "Under `prefers-reduced-motion` the slides
become a 120ms fade, the pop is gone, the check fades in, a bar's fill
jumps, and page and step transitions don't run". At `2ac5180` (#172) the
paragraph gains a sentence iOS does not port (no update gate, 11 §2.1):
"The loading screen a new build held (the launch update gate, §10.5) gives
way to the app in two beats: "Updating the app" fades as the line it took
closes and what was under it moves up into place (300ms), then the loading
shapes crossfade into the app as it settles 8px up (480ms), the tab bar and
the sidebar holding still; the reload that brings the build in doesn't
show.", and the reduced-motion sentence ends "page and step transitions
and the loading screen's hand-off don't run", its token list gaining
`--dur-reveal`.

**Page and step transitions** (spec §3.5, P7.4). A route change moves by what
it is. The web names the kind with the pure `app/pageTransition.js
#transitionFor(from, to, { action, me })` and draws it with the View
Transitions API (`app/viewTransitions.js`, `base.css`); the API is web
mechanism and not ported. On iOS most kinds are what the navigation
structure already does, so this file owns the rules and the mapping below,
and 11's router applies them (which `AppRouter` mover runs for a path: push,
pop, select a tab, present or dismiss a flow, or change nothing).

| Kind | When (`transitionFor`) | Web | iOS |
|---|---|---|---|
| `forward` | a page further in (a tracker from Trackers, Settings from You, a tracker's History, someone's followers), and one flow to another (the check-in to its summary) | phone: the page slides in over the last from the right (380ms, `--ease-settle`) with `--shadow-page`, the last shifting a quarter left and dimming to 92%; desktop: a 32px shift with a crossfade (300ms) | a push on the tab's `NavigationStack` (iPad: the detail's), the system's slide at both sizes. The check-in to its summary (one cover, 11 §1.2): the summary comes in from the trailing edge, as a push on the cover's own stack or a content swap with `.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading))` |
| `back` | Back (a history pop), up to a page this one sits under (a tracker's History to the tracker), or a place's own page from deeper in it (its tab or sidebar item pressed again) | the reverse of `forward` | a pop: the back button, the edge swipe, or the router shortening the path; pressing the current tab again pops that tab to its root (11) |
| `tab` | another place's own page (the tab bar, the sidebar) | a 160ms crossfade on `--ease-in-out` at both sizes, never a slide | iPhone: `TabView`'s own switch. iPad: the detail column's root crossfades over `Motion.tab` (`.transition(.opacity)` on the detail root and `.animation(.timingCurve(0.4, 0, 0.2, 1, duration: 0.16), value: selection)`) **[unverified that `NavigationSplitView` animates its detail this way; if it does not, take the system's switch]**. Never a slide |
| `present` | into a flow from a page: a check-in, New tracker, Start something together, New group (first run is drawn by the gate, not routed) | phone: rises from the bottom over the page (420ms), which dims to 90%, with `--shadow-sheet`; desktop: rises 24px as it fades in (300ms) | the `fullScreenCover` presentation (system timing) |
| `dismiss` | out of a flow to a page | phone: falls away over the page (280ms), which brightens; desktop: falls 24px as it fades (300ms) | the cover's dismissal |
| `step-forward`, `step-back` | New tracker's steps in their order (kind, `details`, `goal`, `who`, then `all`, the one-page form, counted as after them); first run's and Start something together's steps, and since `2ac5180` (#173, P9.1) the sign-in's (Welcome back, the handle, Is this you?: `SignIn.jsx`) (`viewTransitions.js#stepTransition`) | the step fades through with a 32px slide the way it goes: the old step goes over 180ms (60% of 300) moving 32px the other way, the new one arrives over 300ms after a 45ms delay (15%) from 32px on its own side; the bar and the foot crossfade where they change (the count, Back, the primary's words); the step's box never morphs | `AnyTransition.stepSlide(_:)` (below) on the step's content keyed by `.id(step)`, inside the flow's cover (the sign-in's inside its own frame, 11 §11.1); the FocusBar's count and the foot's changing words take `.contentTransition(.opacity)` |
| none | the same screen: the same path, a query change (`/trackers?group=folder`), Trackers and its Board, a profile's three views, one tracker's settings sections | no transition; the screen moves its own parts | not a route change on iOS (a Segmented `.nav` switch, a profile's tabs, a settings section): no page transition |

Since `2ac5180` (#172) the web has one more kind, `reveal`, which is not a
`transitionFor` kind: `app/useBootReveal.js` asks for it once, when the
boot screen a launch update held (`updateGate.js`) gives way to the app.
`html[data-reveal]` first lets "Updating the app" go (`SyncStatus.module.css`
`words-go`: it fades as its line closes, 300ms on `--ease-settle`), then
`revealTransition` crossfades `<main>` from the skeleton to the screen
(480ms, `--dur-reveal`, on `--ease-in-out`, `plus-lighter`) as the screen
settles 8px up (`vt-settle`, on `--ease-settle`), the chrome holding still.
The app has no update gate, so a `BootView` in a page's shape gives way to
the first screen at once, with no animation, as the web does on every launch
its gate did not hold (11 §2.1). The splash (2027-01-01, 11 §2.1a) is the one
boot screen that hands off: where it is showing when the app lands it
dissolves into it over `Motion.reveal`. An account change (P9.1) is
no route change either: on iOS it swaps the stores in process (03 §2.2a,
where the web reloads) and the new account's first screen is drawn at
once, with no reveal and no transition (11 §2.1). Both rest on 11 §2.1's
decision (no launch update gate, so nothing is held for a new build; owner
11).

```swift
extension AnyTransition {   // DesignSystem/Tokens/Metrics.swift, beside cardSlide
    /// A flow's step: .trailing going forward, .leading going back (spec §3.5).
    static func stepSlide(_ edge: Edge) -> AnyTransition {
        let d: CGFloat = edge == .trailing ? 32 : -32
        let settle = { (s: Double) in Animation.timingCurve(0.32, 0.72, 0, 1, duration: s) }
        return .asymmetric(
            insertion: .offset(x: d).combined(with: .opacity).animation(settle(0.30).delay(0.045)),
            removal: .offset(x: -d).combined(with: .opacity).animation(settle(0.18)))
    }
}
// stepContent.id(step).transition(reduceMotion ? .identity : .stepSlide(forward ? .trailing : .leading))
// and the change inside withAnimation(reduceMotion ? nil : .timingCurve(0.32, 0.72, 0, 1, duration: 0.30))
```

The per-side animations attached with `AnyTransition.animation(_:)` are meant
to override the transaction's; reviewed by eye, not run (SwiftUI does not
build on Linux).

Rules that hold for every kind:
- The chrome holds still while the page moves: the tab bar, the sidebar, the
  running clock strip and the toasts (on iOS the first two are system
  chrome, the clock strip is a safe-area inset outside the stack's content,
  and toasts draw in their own window, §9.7).
- Reduce Motion: the native push, pop and cover follow the system's own
  settings (Reduce Motion, Prefer Cross-Fade Transitions); never override
  them. The app's own transitions read `accessibilityReduceMotion`: the
  card slide becomes the 120ms fade, and the step slide and the place
  crossfade run none (the web's page and step transitions don't start).
- A screen whose code isn't loaded yet changes at once on the web; that is
  web mechanism (lazy chunks) and has no iOS counterpart.

### 5.6 Press, hover and focus states

Every pressable primitive gets the same state layer: an overlay of its own
foreground colour clipped to its shape, 0% at rest, 8% under an iPad pointer
hover (`.onHover` or `.hoverEffect(.highlight)`), 14% while pressed
(`configuration.isPressed` in a `ButtonStyle`), and scale 0.98 while pressed
(not under reduce motion). Disabled controls show no layer. Use
`.hoverEffect(.highlight)` for small round controls (IconButton, nudges) and
the state layer for large ones.

Keyboard focus (iPad with a keyboard, Full Keyboard Access): rely on the
system focus effect, tinted by `.tint` (ink app-wide, white on the check-in,
on-solid on a solid). It replaces the web's ring (`--focus-w` 3px solid
`--focus` at `--focus-offset` 2px, 5px outside the control, `:focus-visible`
only), so `focusW`/`focusOffset` need no Swift constant. Where the web draws the ring round a larger element
than the control (Tile, Standings row, FeedCard's person: the avatar and the
words, ChoiceCard, ChipRadio), make the larger element the focusable one
(`.focusable()` on the container, inner buttons `.focusable(false)`) so the
system halo lands where the web's ring does. Spec §8's two ring rules carry
over: a ring is never cut by a clipping ancestor (do not `.clipped()` or
`.clipShape` a container right at a focusable control's edge; where a row's
text truncates, the row is the focusable element, as Standings and Tile
are), and a ring is never drawn over the words next to it (FeedCard's name
is ringed round its hit area, since round the name alone it would cut into
the meta line).

### 5.7 Haptics

The web has a `haptics.js` vocabulary (`navigator.vibrate`, so Android only).
iOS gets it properly, via `.sensoryFeedback(_:trigger:)`; never as a colour
substitute, never a long buzz. It respects the existing synced preference:
`preferences.haptics` (absent ⇒ on; `PreferencesSync` applies it with
`setHapticsEnabled`), which the web's Settings page exposes as **"Vibrate on a
tap"** only where the device can vibrate. Every iPhone can, so the iOS
Settings page shows that row on iPhone (iPad: §12 Q7) and every haptic below
checks it. On an account change (P9.1, 03 §2.2a's in-process swap)
`Haptics.enabled` keeps its value until the new account's preferences
record lands, then takes the record's (11 §2.11), as the theme does (§3.6).

| Intent (`utils/haptics.js`) | iOS feedback | When |
|---|---|---|
| `select` | `.selection` | segment, pick, swatch, chip, rating cursor moved |
| `light` | `.impact(weight: .light)` | a log saved, a like, one-tap TrackerRow action |
| `medium` | `.impact(weight: .medium)` | a toggle done, a stepper at a limit (as `.impact` on reject) |
| `heavy` | `.impact(weight: .heavy)` | a commit (Start, Stop) |
| `success` | `.success` | goal met, milestone complete, check-in finished |
| `warning` | `.warning` | a destructive reveal (Delete row, Leave group) |
| `celebrate` | `.success` then `.impact(weight: .light)` | level up, streak burst |

`SensoryFeedback` has no `.impact(.light)` shorthand: the case is
`.impact(weight: .light)` (or `.impact(weight:intensity:)`), everywhere this
file names a haptic.

---

## 6. Layout: phone and iPad

### 6.1 The one breakpoint

The web has one breakpoint, 1000px: under it a four-tab bar, from it a sidebar.
On iOS:

```swift
enum LayoutMode { case phone, desktop }
// at the scene root:
@Environment(\.horizontalSizeClass) var hsc
.environment(\.layoutMode, hsc == .regular ? .desktop : .phone)
```

So iPhone (any orientation) and iPad in Slide Over or a narrow split are
`phone` (tab bar); iPad full screen, landscape or portrait, and wide splits
are `desktop` (sidebar). iPad portrait is 744 to 1032pt wide, under the web's
1000px; treating it as desktop follows the platform (a regular-width iPad
shows a sidebar) and is an intentional override of spec §4's 1000px rule.

Every primitive that switches "at 1000px in CSS" reads `layoutMode` instead:
Segmented (track colour, radius, word size, `fit` padding), Swatches (spread
or packed), PageHeader (title size, gutters), Tile (radius, padding, height),
Board (gap), PageBody (padding), Rail (max width), ResponsiveSheet (sheet or
form), SolidHero (band or card), Toast (bottom centre or bottom right),
ChoiceCard grid tiles, TabBar/Sidebar. The check-in pieces take an explicit
`layout` parameter on the web (`CheckinCard`, `CheckinHero`, `RatingInput`,
`YesNoInput`, `Progress`, `UndoStrip`, `FocusBar`, `FeedCard`); in Swift they
take `layout: LayoutMode? = nil` and fall back to the environment.

### 6.2 Phone (compact width)

- Native `TabView` with four tabs: Home, Trackers, Friends, You (§9.12).
- Top of a tab: the page title (34pt) with up to two 44pt round icon buttons on
  the right. Use the native large title? **No**: Concept D's title is
  Gabarito 34/40 with a kicker above ("Sunday 18 October"), and actions aligned
  to the title's foot. Render `PageHeader` as the first row of the scroll view
  and hide the navigation bar's title (`.toolbar(.hidden, for:
  .navigationBar)` on tab roots, or an empty inline bar). Sub-pages show the
  native back button? **No** on pages with a SolidHero (the band is the top);
  **yes** elsewhere is acceptable, but then hide PageHeader's back row. Pick one
  per screen in the screen files; the default here is: tab roots custom
  header, pushed sub-pages native back button (the system decides whether it
  shows the parent's title beside the chevron; VoiceOver names it either way,
  which covers BackLink's "Back to Friends") plus PageHeader's sub-page title,
  and swipe-from-the-edge to go back comes with it. A page opened cold from a
  link (`app/nav.js#usePublicBack`, 11 §2.15, 00 C-102): a tracker or a
  check-in gets its owner's profile built under it, so the native back
  button pops there (back title `Profile`); a page at its stack's root (a
  profile, a challenge, an unknown handle) has no native back button, and
  signed out on iPhone its back slot holds "What is Ethogram?" to the
  landing, drawn as BackLink's `link` form (§9.6).
- Sheets rise from the bottom: native `.sheet` with detents (§9.7).
- Flow foot (New tracker, sheets): a bottom bar with 12/16/30 padding and a
  hairline on top holding the primary at 56pt and a secondary to its left:
  `.safeAreaInset(edge: .bottom) { FlowFoot { … } }`, placed on a page's
  scroll view through `.scrollFoot { FlowFoot { … } }`, which adds the
  fade while the content runs on under it (§6.5; a sheet's foot sits below
  its body, which fades through `.scrollEdges`, §9.7).

### 6.3 iPad (regular width)

- A 232pt sidebar column (`SidebarColumn`, §9.12; 332 at the accessibility text
  sizes) beside the places, no `NavigationSplitView` (C-14): a
  `NavigationStack` per destination; canvas background (`Palette.canvas`)
  behind content, surfaces on it.
- Main content centred, max 1120pt, padding `mainPad`. Page title 42/48 with
  tools on the right.
- Two columns where a page has context: `PageColumns` (main flexible, min
  560; rail 300 to 340) wrapping the rail under the main column when narrow
  (`ViewThatFits` of HStack and VStack, or a custom `Layout`).
- The Trackers inspector: a 340pt panel on the right for the selected tracker
  with its primary pinned at the foot. Use SwiftUI's `.inspector(isPresented:)`
  (iPadOS 17+) with `.inspectorColumnWidth(340)`; it is the native form of
  exactly this pattern.
- Focus mode (the check-in and its summary, New tracker, Start something
  together, New group, and first run, which the gate draws rather than a
  route; spec §4.2): no sidebar. Present as `.fullScreenCover` with a
  toolbar (way out, progress or title, step count). The check-in centres its
  card between two 240pt side columns (queue, context), hidden in compact
  width.
- Signed out (D-22, spec §4.2 and §6 "Signed-out public pages"): a public
  page has neither tab bar nor sidebar, only one bar with the way in
  (`PublicBar`, owned by 11): at the foot on iPhone, a banner with the brand
  on iPad. The primitives draw no control that writes there because the
  screens pass none (FeedCard's read-only figures, §9.10).

### 6.4 Page structure primitives

| Web | SwiftUI |
|---|---|
| `PageBody({ wide })` | `PageBody { … }`: horizontal padding `gutter` (phone) or `mainPad` (iPad), `frame(maxWidth: wide ? .infinity : 1120 + 2 × mainPad)`, centred |
| `PageColumns({ gap: 'md' 24 / 'lg' 32 })` | a custom `Layout` (or `ViewThatFits`) placing `MainColumn` (flex 999, min 560) and `Rail` (flex 1, 300 to 340) side by side, wrapping the rail below when the width is under 560 + gap + 300 |
| `MainColumn` (marked `data-column="main"`) | `VStack(spacing: 16)` that reports its frame in the window (`onGeometryChange`) for the iPad toast band (§9.7); one per screen |
| `Rail({ label, hideOnPhone })` | `VStack(spacing: 16)` with `.accessibilityElement(children: .contain).accessibilityLabel(label)`; hidden in `phone` when `hideOnPhone` |

### 6.5 Scroll edges

Web `7ad3c23` (#176): `ui/ScrollFoot.jsx`, `ui/scrollEdges.js`
(`useScrollEdges`, `watchScrollEdges`, `useFootOver`, `watchContentOver`,
`scrollerOf`), `base.css` (`[data-scroll-edges]`), `tokens.css`
(`--fade-edge`, `--fade-foot`), and the callers in `Sheet.jsx`,
`Inspector.jsx`, `Ledger.jsx` and `shell/TabBar.jsx`. Spec §5 "Scroll
edges", which this section ports:

> **Scroll edges** (not drawn: §10.35). Content never stops at a hard cut
> where it runs on under something. A bar the page runs on under (a flow's
> foot, a sticky Save, a tracker's "5 km · Log Run", the public bar) is a
> `ScrollFoot`: while content is hidden under it, a 32px fade
> (`--fade-foot`) rises from its top edge in its own background, so the
> content dissolves into it. The phone's tab bar does the same over
> `<main>` (24px, `--fade-edge`, above the running clock when one runs),
> unless a page's own bar is fading above itself. A box that scrolls itself
> (a sheet's body, the inspector's, the Friends groups row, the ledger, a
> scorecard) fades at whichever edge hides more (`useScrollEdges`, a mask).
> A flow's foot (New tracker, first run, Start something together) adds the
> arrow: a 44px round button on the surface, centred above the bar, that
> rises in half a second after a step opens with more than a sliver hidden
> and the page still, bobs twice, goes at the first scroll (until the next
> step), and scrolls the page on when pressed. Nothing is guessed: each is
> measured, and a page at its end shows none. Neither the fades nor the
> arrow show while keyboard focus is on the page (§8).

Spec §8: "The scroll edges' fades (§5) would sit over a ring the scroll
padding keeps 16px above a bar, so they lift while keyboard focus is on
the page (a bar's own controls and a heading focused on arrival don't
count), and a box's mask lifts while focus is in it; the flow's arrow goes
with them." Spec §10.35: "The arrow is a pointer's shortcut: it is
`aria-hidden` and out of the tab order, since a keyboard scrolls with focus
and a screen reader reads on, and it never takes focus when pressed. The
sidebar and the popups that drop over the page (a search's results, the
handle's accounts) don't fade: a mask would cut the shadow or the rule they
draw outside themselves."

**The web's parts, and what iOS does with each**

| Web | What it does | iOS |
|---|---|---|
| `ScrollFoot` (`useFootOver(16)`) | a bar stuck to the page's foot draws, while the content before it runs on under it (`data-over`), a 32px fade of its own background (`background: inherit` under a mask from transparent to opaque) hanging from its top edge, its opacity over `--dur-fade` on `--ease-out`, `pointer-events: none` | `ScrollFoot`, placed by `.scrollFoot(…)` (below): the same fade, measured the same way |
| `ScrollFoot`'s `hint` (`useHint`) | the flow's arrow: a 44px round button on `--surface` with `--shadow-raised` and a 20px `chevronDown` in `--ink`, centred 12px (`--s-3`) above the bar; shown 500ms (`HINT_AFTER`) after more than 16px (`HINT_MIN`) is hidden with the page still; rises 8px (`--s-2`) into place over `--dur-card` on `--ease-settle`, goes by fading over `--dur-quick`; bobs twice (1.1s on `--ease-in-out`, 4px down at 45%, after `--dur-card`, only under no-preference motion); spent by a scroll of more than 4px from where it started (a page within 4px of its top moves that start instead); starts afresh when `hint`'s key changes (a step); a press scrolls the page by 60% of the view (smooth, instant under reduced motion), never taking focus; `aria-hidden`, `tabIndex=-1` | not drawn (below). `.scrollFoot(hint:)` flashes the scroll indicator when the page appears and when the key changes |
| `useScrollEdges(axis)`, `watchScrollEdges(box, axis)` and `base.css` `[data-scroll-edges]` | a box that scrolls itself sets `data-scroll-edges` (`y` or `x`) and `data-more-start` / `data-more-end` while part of it is out of view at that edge; `base.css` masks a 24px (`--fade-edge`) edge from transparent to opaque there, the edge lengths (`@property --edge-start`, `--edge-end`) moving over `--dur-fade` on `--ease-out`; the mask lifts while focus is on or in the box (`:focus-visible`, `:has(:focus-visible)`); measured on scroll, on a size change of the box or a child, and when children come and go, at most once a frame, written only when the answer changes | `.scrollEdges(_:)` (below): the same mask, measured the same way |
| `watchContentOver(fade, onChange)` (`shell/TabBar.jsx`, `TabBar.module.css` `.fade`) | the fixed tab bar fades the page into its top edge (24px of `--page`, sitting above `--clock-h` when the running clock shows) while `<main>`'s content box runs on under it, measured again for each place; hidden while a page's `ScrollFoot` is fading (`[data-scroll-foot][data-over]`) or keyboard focus is in `<main>` | not drawn: the system's scroll edge effect does it under the native tab bar and its bottom accessory (11's running clock), and under navigation bars and toolbars (23 §6.6, `scrollEdgeEffectStyle(_:for:)` left at `.automatic`) |
| `Sheet.module.css` `.body { scroll-padding-block: var(--s-2) }` | keeps a focus ring 8px clear of the body's edge when focus scrolls a field into view | not ported: iOS has no scroll padding, and the system scrolls a focused field clear of the keyboard and the insets itself |
| `--fade-edge` 24px, `--fade-foot` 32px | the two lengths (sizes, not colours) | `Size.fadeEdge` 24, `Size.fadeFoot` 32; TrackerKit `DesignMetrics.fadeEdge`, `fadeFoot` (§5.3) |

**What the system does, and what this file draws.** 00 §8 I-25's default
(native chrome, flat content; §1) splits it. The system's chrome (the tab
bar, its bottom accessory, a navigation bar, a toolbar) gets the system's
scroll edge effect over the scroll view beneath it, which is the web's tab
bar fade; nothing is drawn for it, and `watchContentOver` has no port.
Concept D's own bars (a flow's foot, a sticky Save, the tracker page's
foot, the public bar) are content: flat and opaque, with the screen's own
padding and hairline (§6.2), in their own background: `Palette.page` on a phone; on iPad
first run's and Edit profile's sit on `Palette.surface`, and New
tracker's, Start something together's, a check-in setup's Save and a
tracker's settings Save on `Palette.canvas` (web `7ad3c23`, each screen's CSS; the screen specs pass
it as `background:`). They are safe-area insets of the page's scroll
view (`.safeAreaInset(edge: .bottom, spacing: 0)`, §6.2, §8.2), not
`safeAreaBar` (iOS 26, declared in 23 §6.6, not used), which extends the
system's edge effect to the bar and would hand the bar to it; they draw
`ScrollFoot`'s fade (that the system draws no effect of its own at such a
bar's top is 23 §6.6's device check 6). A box that
scrolls inside a page has no bar for the system to draw an edge against,
so it draws `.scrollEdges`' mask. Both are drawn by this file, measured
with `onScrollGeometryChange` over TrackerKit's `ScrollEdgeState`
(below): neither sets nor wraps `scrollEdgeEffectStyle(_:for:)`, which
stays at `.automatic` and belongs to the native chrome. Where a screen spec puts its foot in a
native toolbar (`ToolbarItem(placement: .bottomBar)`) rather than its own
bar, the system's effect does the fade and `.scrollFoot` is not used.

**Measuring.** Both read the scroll view's geometry with
`onScrollGeometryChange(for:of:action:)` (iOS 18; declared in 23 §6.6,
its behaviour 23 §6.6's device checks 1 to 3), whose action runs only
when the transformed value changes (the
web's "writes only when the answer changes"), over TrackerKit's pure
`ScrollEdgeState` (§13), so the rules are tested on Linux:

```swift
// TrackerKit DesignTokens/ScrollEdgeState.swift (§13)
public struct ScrollEdgeState: Equatable, Sendable {
    public var moreStart: Bool
    public var moreEnd: Bool
    public static let none = ScrollEdgeState(moreStart: false, moreEnd: false)
    public static let slack = 1.0   // the web's `> 1`: a pixel's slack either way
    /// watchScrollEdges, with the position held to the scroll range (a bounce reads as the
    /// end it passed): room = contentLength − viewportLength;
    /// pos = min(max(position, 0), max(room, 0)); moreStart = pos > 1, moreEnd = room − pos > 1.
    public static func box(position: Double, contentLength: Double, viewportLength: Double) -> ScrollEdgeState
    /// useFootOver's hiddenUnder: how far the content runs on under the bar's top edge,
    /// its own end padding not counted (the web's content box): contentEnd − endPadding − barTop.
    public static func footHidden(contentEnd: Double, endPadding: Double, barTop: Double) -> Double
    /// useFootOver's `over`: hidden > 1.
    public static func footOver(hidden: Double) -> Bool
}
```

The web's `much` (hidden > 16) drove only the arrow and is not ported.

**`.scrollEdges(_:)`** (`DesignSystem/Layout/ScrollEdges.swift`), on a
`ScrollView` that scrolls inside a page:

```swift
extension View {
    /// useScrollEdges: fade 24pt at an edge while more is hidden there.
    func scrollEdges(_ axis: Axis = .vertical) -> some View { modifier(ScrollEdges(axis: axis)) }
}

private struct ScrollEdges: ViewModifier {
    let axis: Axis
    @State private var edges = ScrollEdgeState.none
    @Environment(\.hardwareKeyboard) private var keyboard
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: ScrollEdgeState.self) { g in
                axis == .vertical
                    ? .box(position: g.contentOffset.y + g.contentInsets.top,
                           contentLength: g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom,
                           viewportLength: g.containerSize.height)
                    : .box(position: g.contentOffset.x + g.contentInsets.leading,
                           contentLength: g.contentSize.width + g.contentInsets.leading + g.contentInsets.trailing,
                           viewportLength: g.containerSize.width)
            } action: { _, new in edges = new }
            .mask {
                EdgeFade(axis: axis,
                         start: keyboard || !edges.moreStart ? 0 : Size.fadeEdge,
                         end: keyboard || !edges.moreEnd ? 0 : Size.fadeEdge)
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.12),
                               value: [edges.moreStart, edges.moreEnd, keyboard])
            }
    }
}

/// The mask: a gradient from clear to opaque over `start`, opaque, then back over `end`.
private struct EdgeFade: View {
    let axis: Axis, start: CGFloat, end: CGFloat
    var body: some View {
        let stack = axis == .vertical ? AnyLayout(VStackLayout(spacing: 0)) : AnyLayout(HStackLayout(spacing: 0))
        stack {
            LinearGradient(colors: [.clear, .black], startPoint: axis == .vertical ? .top : .leading,
                           endPoint: axis == .vertical ? .bottom : .trailing)
                .frame(width: axis == .horizontal ? start : nil, height: axis == .vertical ? start : nil)
            Rectangle()
            LinearGradient(colors: [.black, .clear], startPoint: axis == .vertical ? .top : .leading,
                           endPoint: axis == .vertical ? .bottom : .trailing)
                .frame(width: axis == .horizontal ? end : nil, height: axis == .vertical ? end : nil)
        }
    }
}
```

A mask reads only alpha, as on the web. It clips to the scroll view's
frame, so it is never put on a view that draws outside itself (a shadow, a
ring); the native sidebar and menus are never masked (spec §10.35). The
position assumes UIKit's offsets (`contentOffset` at −`contentInsets.top`
when at the top) **[unverified on the 27 SDK: a box at its top must read
no start fade; 23 §6.6's device check 1, run in A4.2]**.

**A bounce reads as the end it passed** (decided here, not a ruling).
`contentOffset` runs before zero and past the end while a scroll view
rubber-bands (23 §6.6). The web reads `|position|`; its `Math.abs` is
there for a right-to-left `scrollLeft`, which counts down from 0
(`watchScrollEdges`' own comment), not for a bounce. A fade says that
content is hidden past that edge (spec §5: "a page at its end shows
none"), and a pull past a box's top hides nothing there. So `box` holds
the position to `0...max(room, 0)`: within the range it reads exactly as
the web; a pull past the top reads as at the top (no start fade, the end
fade as at rest); a pull past the end reads as at the end (no end fade);
a box whose content fits shows neither while it bounces. iOS takes no
`abs`. Sideways, start is the leading edge and the position counts from
it; v1 is English only (00 I-29), so SwiftUI's offsets in a right-to-left
layout are checked when a second language comes. `footHidden` takes the
offset as it is: past the end the content's end rises above the bar, so
a bounce there shows no fade, as at rest.

**`ScrollFoot` and `.scrollFoot(…)`** (`DesignSystem/Layout/ScrollFoot.swift`),
on the page's `ScrollView`:

```swift
extension View {
    /// ScrollFoot: pin `bar` to the page's foot as a safe-area inset, fading the content
    /// into it while it runs on under the bar. `background` is the bar's own: Palette.page
    /// on a phone; on iPad some screens' foots sit on Palette.surface or Palette.canvas
    /// (each screen spec says). `endPadding` is the page's own bottom padding after its
    /// last row (the web's content box). `hint`: the web's key (a flow's step); the scroll
    /// indicator flashes when the page appears and when it changes; nil for none.
    func scrollFoot<Bar: View>(background: Color = Palette.page, endPadding: CGFloat = 0,
                               hint: AnyHashable? = nil, @ViewBuilder _ bar: () -> Bar) -> some View {
        modifier(ScrollFootPlacement(background: background, endPadding: endPadding, hint: hint, bar: bar()))
    }
}

private struct ScrollFootPlacement<Bar: View>: ViewModifier {
    let background: Color, endPadding: CGFloat, hint: AnyHashable?, bar: Bar
    @State private var over = false
    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: Bool.self) { g in
                ScrollEdgeState.footOver(hidden: ScrollEdgeState.footHidden(
                    contentEnd: g.contentSize.height, endPadding: endPadding,
                    barTop: g.contentOffset.y + g.containerSize.height - g.contentInsets.bottom))
            } action: { _, new in over = new }
            .scrollIndicatorsFlash(onAppear: hint != nil)
            .scrollIndicatorsFlash(trigger: hint)
            .safeAreaInset(edge: .bottom, spacing: 0) {
                ScrollFoot(background: background, over: over) { bar }
            }
    }
}

struct ScrollFoot<Content: View>: View {
    var background: Color = Palette.page
    var over: Bool
    @ViewBuilder var content: () -> Content
    @Environment(\.hardwareKeyboard) private var keyboard
    var body: some View {
        content()
            .background(background)
            .overlay(alignment: .top) {
                LinearGradient(colors: [background.opacity(0), background], startPoint: .top, endPoint: .bottom)
                    .frame(height: Size.fadeFoot)
                    .offset(y: -Size.fadeFoot)
                    .opacity(over && !keyboard ? 1 : 0)
                    .animation(.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.12), value: over && !keyboard)
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
    }
}
```

The bar keeps its own padding, hairline and controls (the screen's); the
fade takes the background it is given, as the web's `background: inherit`
takes the bar's. At the page's end the bar's top meets the content's end,
so `hidden` is at most 0 and nothing shows; a page whose content stops
above the bar shows none. `onScrollGeometryChange` on a `List` (a scroll
view the system builds) **[unverified]**: a page built as a `List` that
needs a ScrollFoot checks it in A4.2 (23 §6.6's device check 2).

**Keyboard focus.** The web lifts every fade and mask while keyboard focus
is on the page (the bar's own controls and a heading focused on arrival
don't count) or in the box. SwiftUI gives a container no reading of "focus
is somewhere inside" **[unverified]**, and the system's focus effect is
drawn in the view's own layer, so a mask or a fade above it would dim it
(23 §6.6's device check 7).
So both lift while a hardware keyboard is connected:
`EnvironmentValues.hardwareKeyboard` (§3.1), set by 11's shell at the
scene root from `GCKeyboard.coalesced != nil` (the signal 11 already reads
for key hints, without the shortcuts setting). This is coarser than the
web (an iPad with a keyboard attached never fades), which keeps a focus
effect clear, the rule's point. The VoiceOver and Switch Control cursors
are drawn above the app and need no lift.

**The flow's arrow is not drawn on iOS** (decided here, not a ruling).
Spec §10.35 makes it a pointer's shortcut that carries nothing for a
reader or a keyboard. On iOS the finger, the trackpad and the keyboard
each scroll the page where they are, VoiceOver reads on, and the scroll
indicator already says that the page runs on; `.scrollFoot(hint:)`
flashes it when a step opens (`.scrollIndicatorsFlash(onAppear:)` and
`(trigger:)`, iOS 17) **[unverified on the 27 SDK: 23 §6.6's device
check 4]**, which is the platform's form of the arrow's cue. This follows
§1 (the iOS idiom where the platform already does the job). The web's
numbers stay in the table above, so the arrow could be added as an
overlay above the bar if the owner asks for it.

**Callers at `7ad3c23`** (each screen spec places its own):

- `.scrollFoot`: 11 (the check-in summary's foot, `CheckinDone`; a
  check-in setup's Save, `CheckinSetup`; first run's foot, `FirstRun`,
  `hint: step`; the landing's foot, `Landing`; the public bar on iPhone,
  `PublicBar`, a `nav` named "Sign in or create an account"); 12 (New
  tracker's foot, `NewTracker`, `hint: step`; a tracker's settings Save,
  `TrackerSettings`; the tracker page's sticky foot, "5 km · Log Run",
  `Tracker.jsx`); 13 (a challenge's foot, its buttons in the challenge's
  colour, `Challenge.jsx`;
  Groups' foot on a phone; Start something together's step foot,
  `NewChallenge`, `hint: step`, and its "is ready" foot, no hint; Edit
  profile's foot, `EditProfile`, when 13 draws one rather than its
  sheet's toolbar, 13 §15.1 and §15.2 item 8).
- `.scrollEdges()`: this file's `SheetScaffold` body (§9.7, so every
  sheet, 13's report sheet and 14's book and film sheets with them) and
  `InspectorPanel` body (§9.2); `.scrollEdges(.horizontal)`: this file's
  `Ledger` (§9.9), 12's scorecard (`Scorecard`'s rounds table and cricket
  board), 13's Friends groups row (`GroupsStrip`).
- Not used: the native tab bar, toolbars and navigation bars (the
  system's effect), the sidebar, menus and popovers (spec §10.35).

---

## 7. Icons

`src/ui/icons.jsx` draws every glyph on one 24px grid as stroked SVG
(round caps and joins, per-glyph default stroke width). Every icon is
decorative: the control carries the name.

**Since D-37 a tracker's mark is its emoji, not a line glyph (§7.1).** The
line glyphs below are for what is not a tracker (a lock, a group, Apple
Health, the kinds New tracker offers, a button's plus), and
`TrackerGlyph.name(for:kind:)` still names one for the places that draw a
kind rather than a tracker.

Recommendation (owner to confirm, §12): **tracker glyphs stay custom, UI glyphs
become SF Symbols.** The tracker glyphs are the brand and are chosen by
05's `TrackerGlyph.name(for:kind:) -> GlyphName` (TrackerKit
`Util/Trackers/TrackerGlyph.swift`, the port of
`utils/trackerGlyph.js#glyphNameFor`: emoji, then name words, then a
workout's sport, then a Books or Films tracker's own glyph (`book` or
`film`, web `7ad3c23`, D-31: 14's `Library`, never the plug), then `plug`
for a connected number, then input method, then substrate; C-24), which
must return a name that exists: every
`GlyphName` maps to a `ConceptIcon` by its raw value (a test asserts it).
UI glyphs as SF Symbols get Dynamic Type sizing, Bold Text weight and
the platform's look for free.

```swift
enum ConceptIcon: String, CaseIterable {
    // tracker glyphs (custom assets "Icon-<name>", template rendering)
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep, trophy
    case yesNo, count, amount, rating, time, notes, form, project, film, plug
    // UI glyphs (SF Symbols)
    case check, dash, plus, minus, close, arrowRight, chevronLeft, chevronRight, chevronDown,
         dots, search, invite, bell, share, globe, eyeOff, lock, pencil, edit, noteDoc, alert,
         calendar, bubble, heart, heartFilled, flag, block, leave, people, star, offline, play, stop
    var image: Image { … }   // Image("Icon-run") or Image(systemName:)
}
```

Producing the custom assets: a one-off Node script renders each
`Icons.<name>` to a standalone 24×24 SVG (stroke `#000`, the glyph's stroke
width, round caps/joins; the filled glyphs `dots`, `play`, `stop` as fills),
written into `Assets.xcassets/Icons/Icon-<name>.imageset` with "Preserve
Vector Data" and "Render As: Template Image". Draw them with
`.resizable().frame(width: s, height: s)` where `s` is a `@ScaledMetric` of
the web's size. (Alternative if strokes render poorly through the asset
catalog: outline the strokes in the SF Symbols app and ship them as custom
symbols.)

| `Icons.` | Default stroke | SF Symbol (UI) or custom (tracker) | Notes |
|---|---|---|---|
| run | 1.9 | custom (`figure.run` as fallback) | |
| water | 1.9 | custom (`drop`) | |
| mood | 1.9 | custom (`face.smiling`) | |
| stretch | 1.9 | custom (`figure.flexibility`) | |
| strength | 1.9 | custom (`dumbbell`) | |
| garden | 1.9 | custom (`leaf`) | |
| book | 1.9 | custom (`book`) | |
| meditate | 1.9 | custom (`figure.mind.and.body`) | |
| weight | 1.9 | custom (`scalemass`) | |
| sleep | 1.9 | custom (`moon`) | |
| trophy | 2 | custom (`trophy`) | game and race glyph; challenge RowIcon |
| yesNo | 2 | custom (`checkmark.circle`) | D7 kind tile |
| count | 2 | custom (tally marks; no exact SF Symbol) | |
| amount | 2 | custom (`gauge.with.needle`) | fallback glyph |
| rating | 2.2 | custom (`chart.bar`) | |
| time | 2 | custom (`stopwatch`) | |
| notes | 2 | custom (`text.alignleft`) | |
| form | 2 | custom (`tablecells`) | |
| project | 2 | custom (`flag`) | |
| film | 2 | custom (`film`) | Films (D-31, web `7ad3c23`): a frame of film with its sprocket holes, `<rect x="4" y="4" width="16" height="16" rx="2.5" />` and `<path d="M8.5 4v16M15.5 4v16M4 9h4.5M4 15h4.5M15.5 9H20M15.5 15H20" />`; the export script picks it up with the rest |
| plug | 2 | custom (`powerplug`) | "From another app" |
| check | 3 | `checkmark` (weight `.bold`) | done, chosen, pressed chip |
| dash | 2.8 | `minus` | YesNo "No, not today" |
| plus / minus | 2.6 | `plus` / `minus` | nudges, add |
| close | 2.4 | `xmark` | sheet close, FocusBar exit, chip remove |
| arrowRight | 2.6 | `arrow.right` | Start |
| chevronLeft / Right / Down | 2.6 | `chevron.left` / `chevron.right` / `chevron.down` | back, row chevron, select, disclosure |
| dots (filled) | n/a | `ellipsis` | more menus |
| search | 2.2 | `magnifyingglass` | |
| invite | 2.1 | `person.badge.plus` | Friends header |
| bell | 2 | `bell` | notifications |
| share | 2.1 | `square.and.arrow.up` | |
| globe | 2.2 | `globe` | Public |
| eyeOff | 2.2 | `eye.slash` | Off your profile |
| lock | 2.2 | `lock` | a space, private group |
| pencil | 2.2 | `pencil` | "Add a note" |
| edit | 2 | `square.and.pencil` | Edit |
| noteDoc | 2.2 | `doc.text` | ledger note cell |
| alert | 2.2 | `exclamationmark.circle` | errors (ink, never red) |
| calendar | 2 | `calendar` | |
| bubble | 2 | `bubble.left` | replies |
| heart (outline / filled) | 2 | `heart` / `heart.fill` | like; filled is `brick` mark |
| flag | 2 | `flag` | Report |
| block | 2 | `nosign` | Block |
| leave | 2 | `rectangle.portrait.and.arrow.right` | Leave group |
| people | 2.1 | `person.2` | |
| star | 2.1 | `star` | |
| offline | 2 | `wifi.slash` | offline state |
| play / stop (filled) | n/a | `play.fill` / `stop.fill` | clock Start / Stop |

Navigation icons (`shell/navIcons.jsx`, stroke 2, 2.2 when current): home
(house), trackers (2×2 rounded squares), friends (two people), you (one
person). In the native TabView use `house`, `square.grid.2x2`, `person.2`,
`person` (the system fills the selected tab's symbol). Order and labels are
fixed: **Home, Trackers, Friends, You** (D-12 dropped tab reordering and
handedness).

### 7.1 A tracker's emoji (web D-37)

A tracker's mark is its emoji, the same one on every screen that draws a
tracker (web spec §5, §6 "One emoji and colour per tracker"). 05's
`TrackerGlyph.emoji(for:kind:)` picks it (`utils/trackerGlyph.js#emojiFor`):
the tracker's own `icon` when it is an emoji, else a stand-in (a word in
its name, its sport, how it is logged, its substrate), for which nothing
is written.

The web's primitive is `ui/Emoji` (`<Emoji size={20}>🎸</Emoji>`): the
device's colour emoji font (`--font-emoji`), in a square box 1.2 times the
font size with the picture centred, `aria-hidden` unless `spoken` (a
picker's cell, whose button has no other words).
`screens/shared/TrackerGlyph.jsx` draws a tracker's at
`Math.round(size * 1.1)`, where `size` is the size a line icon had there.

Swift:

- `EmojiView(_ emoji:, size:, relativeTo:, scales:, spoken:)`: `Text` at
  `.system(size:)`, one line, in a square frame 1.2 times the font size
  (`EmojiView.box(_:)`), hidden from VoiceOver unless `spoken`. It lives in
  `DesignSystem/Icons/ConceptIcon.swift`, the one icon file the widget
  extension compiles (C-288).
- `LeadMark` (`.icon(ConceptIcon)` or `.emoji(String)`;
  `LeadMark(emoji:icon:)` prefers a non-empty emoji) and
  `LeadMarkView(_:size:relativeTo:scales:fits:)`, in
  `DesignSystem/Icons/LeadMark.swift`: what a row, a tile, a card or a
  hero leads with. An emoji is drawn at `(size * 1.1).rounded()`
  (`LeadMarkView.emojiSize(_:)`); with `fits` its box is the icon's own
  `size` (a choice tile, whose layout is measured from the icon).
- The primitives that took `icon: ConceptIcon` keep it and gain `emoji:`
  (`RowIcon`, `TrackerRow`, `CheckinCard`, `SolidHero`, `ChoiceCard`, the
  tiles and the glance views): §9 says what each draws under it.
- `Screens/Shared/TrackerGlyphView.swift` is the web's `TrackerGlyph`: it
  takes a tracker (or a draft as a `GlyphSubject`, or an emoji a model
  already worked out) and draws `LeadMarkView(.emoji(…))`.

What an emoji sits on (the web's CSS; a solid tile hid an emoji of its own
hue): the tracker's **tint** in a row, a tile and a choice row's swatch
(`l.tint`, a line icon there in `l.ink`); **white** on a solid, the
check-in card's 40pt circle and a tracker's head (`Palette.white`, a line
icon there in `l.onWhite`).

---

## 8. Accessibility

### 8.1 ARIA to SwiftUI

| Web | SwiftUI |
|---|---|
| `aria-hidden="true"` (icons, decorative bars, avatars beside a printed name, Kbd) | `.accessibilityHidden(true)` |
| `.sr` visually hidden words | put them in the element's `accessibilityLabel` / `accessibilityValue` (e.g. Tile's ", off your profile", Standings' "Rank ") |
| `aria-label` / `aria-labelledby` | `.accessibilityLabel(_:)`; for "labelled by the heading", give the container `.accessibilityElement(children: .contain)` and `.accessibilityLabel(title)` |
| `aria-describedby` (hint, error, unit, privacy sentence) | `.accessibilityHint(_:)` for a hint; but keep the privacy sentence and errors as visible static text elements next to the control (hints can be turned off by the user) |
| heading levels, one `h1` | `.accessibilityAddTraits(.isHeader)` and `.accessibilityHeading(.h1…h3)`; exactly one `.h1` per screen (the PageHeader title, SolidHero title, the card question) |
| `aria-pressed` toggle (ChipToggle, Pick alone, like, TrackerRow toggle, Tile action, YesNo) | `Toggle` with a custom style (gets `.isToggle` automatically) or a `Button` with `.accessibilityAddTraits(.isToggle)` and `.isSelected` when on |
| `role="radio"` in a `radiogroup` (Segmented radio, PickGroup, Swatches, RatingInput, ChoiceCard radio, ChipRadio) | buttons with `.accessibilityAddTraits(.isSelected)` on the chosen one inside a container labelled with the group's name; or `.accessibilityRepresentation { Picker(label, selection:) { … } }` to give VoiceOver the native picker semantics |
| `aria-current="page"` (nav) on a place's own page, `"true"` on its sub-pages (TabBar, Sidebar `currentSub`) | native TabView/sidebar selection, which stays on the place while one of its sub-pages is shown (the web draws both alike); `SidebarColumn` keeps `.isSelected` on the place there too; for a custom nav Segmented, `.isSelected` |
| `aria-current="step"` (queue, StepList) / `"date"` (ledger today) / `"true"` (your standings row, selected tile) | `.isSelected` plus words in the value ("Now", "Today", "You") |
| `role="slider"` (AmountInput number) | `.accessibilityElement()`, `.accessibilityLabel(label)`, `.accessibilityValue("5.9 km")`, `.accessibilityAdjustableAction { inc/dec by one step }` |
| `role="slider"` in half steps with its words as `aria-valuetext` (StarRating, web `7ad3c23`) | one adjustable element: label (the caller's, "Your stars", default "Stars"), `.accessibilityValue(A11yText.starText(v))`, `.accessibilityAdjustableAction` a half star up or down (§9.4) |
| `role="img"` named by its words (StarRating `readOnly`, a row's figure) | `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(A11yText.starText(v))`, `.accessibilityAddTraits(.isImage)` (§9.4) |
| `role="spinbutton"` (CountInput, Stepper) | the same adjustable pattern on the figure; typing stays available via the text field |
| `role="progressbar"` (Progress, ProgressBar with a label) | `.accessibilityElement()`, label ("Check-in progress"), value ("Question 3 of 6"); `ProgressView(value:)` semantics if drawn natively |
| `role="img"` with a composed text (charts) | `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(text)`; for MiniBars, MiniLine, TrendLine, Ring, HBar also `.accessibilityChartDescriptor(_:)` (audio graphs); RouteLine (`ddecb23`) adds `.accessibilityAddTraits(.isImage)` and takes the caller's name, "Route" without one |
| `role="timer"` `aria-live="off"` (ClockFace) | label "Reading, 1 hour 6 minutes", `.accessibilityAddTraits(.updatesFrequently)`; never announce each second |
| `role="status"` polite (UndoStrip, Loading, Empty `live`, CharCount near the limit, toasts), keyed on the web where the same words can come twice | `AccessibilityNotification.Announcement(text).post()` once per event (iOS 17), so the same words twice are heard twice with no key; for errors and every toast an attributed announcement with `.accessibilitySpeechAnnouncementPriority(.high)`: at the usual one, what the press moves VoiceOver to is read over it |
| `role="dialog"` `aria-modal` + focus trap + inert | native `.sheet` / `.fullScreenCover` (VoiceOver is confined to the presentation automatically) |
| focus on open (`initialFocus`) / restore on close | `@AccessibilityFocusState` to move VoiceOver focus; `@FocusState` + `.defaultFocus` for the keyboard/text field; restoration is automatic for sheets. When the opener has gone by the time a sheet closes (Join became Log Run), the web gives focus to `<main>` and the screen may move it to what took the opener's place: on iOS the screen sets `@AccessibilityFocusState` on that control, else on its h1, in the sheet's `onDismiss`. Inside a sheet that state does nothing: `.takesVoiceOver(_:)` (§9.7, 00 C-300) |
| `utils/mobileAutofocus.js` (a field focused on mount is blurred on a touch device unless the person's tap brought it into being, `data-tap-focus`) | not ported as a guard; its rule is kept: on a touch screen with no hardware keyboard, never give a text field keyboard focus on appear (no `.defaultFocus` or `@FocusState` set on open; a choice or a button may still take it, and a time or date picker is not a keyboard), so the keyboard rises only on a tap; the exceptions are fields a tap just opened (AmountInput's typing field, the note "Add a note" opens, a name field New board or Rename opens, Find people's search, and a book's or film's search field that a tap on Back brings back, 14 §9.3: the web focuses it a frame after Back, which its guard leaves alone, so the keyboard rises). With a hardware keyboard the field may take focus on open |
| `<table>` with row and column heads (Ledger) | one accessibility element per row with a composed label (§9.9 Ledger), plus a custom rotor per day if wanted |
| `<nav>`, `<aside>`, `<main>`, landmarks | containers with `.accessibilityElement(children: .contain)` and a label; VoiceOver's rotor uses headers more than landmarks on iOS, so headings matter most. Landmarks are a page's few parts (spec §8): the headed groups that make up its rows (Settings' sections, a journal's days, Notifications' days) are headers over lists, not a labelled container each |
| `aria-disabled` at a limit (keeps focus, ignores presses: a nudge at min or max, Log with an empty note) | `.disabled(true)` (VoiceOver says "dimmed" and still reaches it) |
| `aria-disabled` on a held control whose press says why (Tile's held action, Post or Send offline: spec §10.5 "A control that needs a connection") | keep it enabled so the press reaches the screen, which says why; draw it held (dim words, no ring) and put the reason in its label or hint. `.disabled(true)` would swallow the press |
| `aria-busy` (a busy Button, Tile's busy action) | the label kept, `.accessibilityValue(busyLabel)` ("Saving"), presses ignored |
| `aria-keyshortcuts="Escape"` (FocusBar's exit on desktop) | `.keyboardShortcut(.cancelAction)` on the exit, which the system exposes |
| `document.title`, `"<the screen's h1> · Ethogram"` (`hooks/useDocumentTitle.js`) | not ported as a title. The h1 words become the screen's `.navigationTitle` even where the bar is hidden (it names the next page's back button); a screen whose h1 doesn't say where you are (Home, the check-in, its summary, first run) sets its own words (11 owns them) |
| `aria-expanded` (Disclosure, replies inline) | `.accessibilityValue(open ? "Expanded" : "Collapsed")` on the toggle, or a native `DisclosureGroup` |
| `aria-controls` (Disclosure's content or a caller's `controls` id, replies inline) | no counterpart and none needed: VoiceOver reads what the toggle opens next in the drawn order |
| `inert` and `aria-hidden` on an overlay that is going (a toast's `data-leaving`, a menu's `data-closing`, web `ddecb23`) | `.allowsHitTesting(false)` and `.accessibilityHidden(true)` from the first frame of its removal transition (a toast, §9.7; the native `Menu` does its own) |
| a static `<ul>` beside a link that a pointer's tap opens through (TrackerRow's metric lines) | folded into the row's open element's label and hidden itself; a tap on it runs the row's target (§9.9) |
| `aria-haspopup="menu"` | native `Menu` (VoiceOver says "button, menu") |
| `title` tooltip (swatch name) | `.help("Brick")` (shows on iPad pointer hover) |
| WCAG 2.5.3 visible words in the name ("Back to Friends") | keep the visible word in the label: "Back to Friends". Spec §8: a name **starts** with the words the control shows, in the order they are drawn, and anything more follows them ("Level 9, Committed. 340 XP to 10.", "6 to go, Start Evening check-in"). Compose each such label as one Swift string, so the web's hidden-span artefacts (a space before a comma, "Water8 of 8") cannot arise. Where a name holds its visible words without starting with them (spec §10.25: a pick named "Add 5 km to Run today", a people-picker match), add `.accessibilityInputLabels([visible words, full name])` so Voice Control's "Tap 5 km" works |

### 8.2 Global rules (spec §8 on iOS)

- **Targets** at least 44×44pt: `.frame(minWidth: 44, minHeight: 44)` and
  `.contentShape(Rectangle())` (or the control's shape) on every tappable.
  Where the web grows a hit area with a pseudo-element (streak link 13pt above
  and below an 18pt line; UndoStrip buttons; Ledger row names to 37pt; FeedCard
  name over the avatar; Tile title over the whole tile; Standings row), use
  `.contentShape` on the larger frame. The one exception on the web: Ledger
  row-name links fill DD1's 37px row pitch, kept on purpose (owner,
  2026-10-20; spec §10.12, check-controls' `SMALL_OK`: "a pointer-first
  desktop list"). iPad is touch-first, so the port's choice is 00 §8 I-30
  (§12 item 3).
- **Contrast**: text colours no lighter than `faint` (and `faint` only on
  page, canvas, surface, sunken); `iconDim` for icons only; control
  boundaries 3:1 (`lineField`). The tests in §3.7 enforce it.
- **One `.h1` per screen**, lists are lists (`List`/`ForEach` in a labelled
  container), tabular data reads as rows.
- **Native controls first**: `Toggle`, `Picker`, `DatePicker`, `TextField`,
  `Menu`, `Button`. Custom radios expose selection through `.isSelected` and,
  where it helps, `.accessibilityRepresentation`.
- **Live updates**: the undo strip, loading and in-place empty states, toasts
  and the character count announce through `AccessibilityNotification`.
  Spec §8 lists what else changes out of sight and is said politely (the
  screens own and post them; quoted from the JSX): a reply sent ("Reply
  sent.", offline "Reply saved. It goes when you’re back online."), the
  people picker ("6 people found",
  "Mira Okafor added, 1 invited", "Mira Okafor removed"), Show older ("18
  older check-ins"), a step or a category moved ("Fiction moved to 2 of
  2."), a Next or Create held back ("Pick a kind to continue"), and the
  join and unblock toasts ("You joined Autumn kilometres. Run counts for
  it.", "Unblocked Mira Okafor.").
- **Nothing drawn over the page hides a focused control** (spec §8, WCAG
  2.4.11): the tab bar, the running clock strip, a page's own foot or sticky
  Save, a toast that stays. On iOS each of those is a safe-area inset of the
  scroll view (`.safeAreaInset(edge: .bottom)` for a foot and the clock
  strip; the tab bar is the system's), so the content and the system's
  scroll-to-focus clear them; a toast that stays adds its height the same
  way while it is up (§9.7). The web's scroll-padding arithmetic
  (`--tabbar-h`, `--toast-room`, `--toast-foot-room`, `app/useFocusClear.js`)
  is web mechanism.
- **The scroll edges lift for the keyboard** (spec §8, web `7ad3c23`): a
  ScrollFoot's fade and a box's `.scrollEdges` mask would dim a focus
  effect at the bar or the box's edge, so both lift while a hardware
  keyboard is connected (`hardwareKeyboard`, §6.5); the web's flow arrow
  is not drawn on iOS (§6.5).
- **Where focus goes** (spec §8; 11 applies these in the router and the
  flows): a pushed screen starts VoiceOver at its top (the native default)
  unless the screen put focus on a field; Back returns focus to the control
  that opened the page left (`app/useRouteFocus.js`), else the screen's
  top. A flow's step moves it on: New tracker to the new step's h1, first
  run to the new step's heading, the check-in to the next question, which
  carries "Question 3 of 6" (CheckinCard `position`, §9.11). Focus never
  drops to nothing when what holds it goes: a sheet whose opener has gone
  (§8.1), a toast that goes with focus in it (§9.7), a profile's Unblock
  (focus to Follow; Undo, back to Unblock), Show older's last page (to the
  first card it brought), a Try again whose card goes (to the screen's top).
- **Toasts** (spec §8, WCAG 2.2.1): one waits while focus or the pointer is
  in it and runs on with the time it had left; one with an action (Undo, See
  it) is up at least 8s; none stays unless it stands for a state (§9.7).
- **The skip link** and `.sr-focusable` are web only (iOS has no skip link);
  so is spec §8's pitfall about hidden text in a horizontal scroller.
- **Keyboard shortcuts** (iPad with a hardware keyboard): the check-in's 1 to
  5, ← (back), N (note), L (later), Esc (leave); Space starts a check-in from
  Home; N opens New tracker elsewhere; / focuses search. Implement with
  `.keyboardShortcut(KeyEquivalent("1"), modifiers: [])` etc. Single-key
  shortcuts **must be switchable off** (WCAG 2.1.4): a "Keyboard shortcuts"
  row in You and in Settings (spec §10.8), stored per device (D-17,
  `@AppStorage`), default on. The setting
  gates only the character keys (letters, digits, "/", Space); **Esc and the
  arrow keys are not character keys and stay on** (`app/keyboard.js`). Nothing
  fires with Ctrl, Cmd or Alt held, while a modal sheet is open (the sheet owns
  Esc), or while a text field has focus (SwiftUI routes keys to the field
  first; verify for unmodified letters); character keys never reach into a
  menu or a radio group, which own their typeahead and digits. Key hints
  (`KbdHint`, §9.1) show only on iPad with a hardware keyboard connected
  (`GCKeyboard.coalesced != nil`) and shortcuts on; never on iPhone (the web
  hides them on touch).
- **Links in running text are underlined** (base.css `a:not([class])`, colour
  alone never marks a link): in `Text(markdown)` or an `AttributedString`, give
  link runs `.underlineStyle(.single)` as well as the accent colour.
- **Reduced motion** respected everywhere (§5.5: slides become a 120ms
  fade; step slides and the place crossfade don't run; native pushes and
  covers follow the system), including programmatic
  scrolling: `withAnimation(reduceMotion ? nil : .default) { proxy.scrollTo(…) }`
  (base.css turns smooth scrolling off and caps every animation at one run).
  **Reduce Transparency**: the
  translucent label glass and washes are drawn over opaque solids, so they
  already composite to opaque colours; nothing else is translucent.
- **Differentiate Without Colour**: Concept D already never uses colour alone
  (checks, outlines, dashes, weight); keep every such second cue.
- **Visual-only marks carry text**: ledger cells, day boxes, rings, bars,
  lines, month grids (each primitive below names its text).
- **Smart Invert**: mark avatars and images with `.accessibilityIgnoresInvertColors()`.

---

## 9. The primitives

Conventions for every primitive below:

- **Presentational.** Values and closures in; no store, no services, no
  router. A `color: TrackerLabel?` parameter applies `.trackerLabel(color)` on
  the root (nil inherits). Words a reader hears are `label`/`title` Strings.
- **Callbacks.** As on the web: a custom control calls
  `onChange(value)` with the value (Segmented, PickGroup, Swatches, Select,
  ChipRadioGroup, ChoiceGroup, Stepper, AmountInput, CountInput, RatingInput,
  NoteInput, FeedReplies, ChipToggle). Bindings are the Swift-native form: a
  primitive may take `Binding<Value>` instead of `value` + `onChange` where the
  caller holds the state (fields, toggles); for writes that go to the store
  (a rating that logs on tap) keep the explicit `onChange` closure. Opening the
  thing a row stands for is `onOpen`; choosing in place is `onSelect`; other
  actions are verbs (`onLog`, `onEdit`, `onUndo`, `onLater`).
- **href → `ActionTarget`.** The web's `LinkOrButton` decides between a link
  and a button. In Swift:

  ```swift
  enum ActionTarget { case perform(() -> Void); case navigate(AnyHashable) }
  struct ActionLink<Label: View>: View {   // LinkOrButton
      let target: ActionTarget; @ViewBuilder let label: () -> Label
      var body: some View {
          switch target {
          case .perform(let f): Button(action: f, label: label)
          case .navigate(let v): NavigationLink(value: v, label: label)
          }
      }
  }
  ```
  Primitives that take `href`/`onClick` on the web take `target:
  ActionTarget?` in Swift (nil renders static content). Screens register
  `navigationDestination(for:)` for their values (the router lives in the shell
  port file).
- **Heading level** (`headingLevel`) maps to `.accessibilityHeading(.h2)` etc.
  plus `.isHeader`.
- **Layout** (`layout: LayoutMode? = nil`) falls back to the environment
  (§6.1).
- **Disabled at a limit** (web: `aria-disabled`, keeps focus): `.disabled(true)`
  and no press feedback. Nudges at min/max, "Log" with an empty note, "Reply"
  with nothing typed.
- **Held** (web: `aria-disabled`, keeps focus, and a press still calls the
  handler so the screen can say why: Tile's `disabled` action, a control
  that needs a connection, spec §10.5): stays enabled, drawn held, its
  reason in its label or hint (§8.1).
- **Read only when signed out** (D-22): a primitive never decides it; the
  screen passes no write control (no `onToggle`, no reply field) or the
  read-only form a primitive offers (FeedCard's figures, §9.10).

### 9.1 Foundations

#### ActionLink (`LinkOrButton.jsx`)
Above. File: `DesignSystem/Foundations/ActionLink.swift`.

#### TrackerLabel, LABEL_IDS, LABEL_NAMES, labelAttr (`labels.js`)
`TrackerLabel` (TrackerKit) replaces `LABEL_IDS`/`LABEL_NAMES`; the web's
dev warning for an unknown id ("is not a label id … it draws as grey") becomes
a type error (the enum cannot hold an unknown id) plus
`TrackerLabels.colorIdOf(_:)` for raw record values (absent, empty, `grey`,
`gray`, `none` → grey; legacy hex → nearest hue; low saturation or near
black/white → grey); `TrackerLabels.labelOf(_:)` is the same reading with
nil for no label (C-23). The exact rules (`src/utils/labels.js`; 04 owns
the port and its test vectors, `Util/Labels.swift`, built in K1.4): the
raw value is a tracker's `value.color` or a string; it is
trimmed and an id matches case-insensitively (`" MOSS "` → moss); any other
string that is not a 3- or 6-digit hex (`#` optional; 4- and 8-digit alpha
hexes are rejected) is grey; a hex converts to HSL and is grey when `s <
0.12`, `l < 0.08` or `l > 0.94`, else it takes the label whose hue is
nearest on the circle: brick 10°, slate 212°, mustard 46°, moss 78°, plum
313°, kraft 35° (first wins a tie, in that order). Vectors run against the JS:
`#3E6CA0` → slate, `#abc` → slate, `#C8432B` → brick, `#888888`/`#fff`/`#000`/
`#c8432b80`/`teal` → grey. Note the web's `labelAttr` passes an unknown id
through to `data-label`, which then draws grey (`[data-label]` defaults every
role to grey); it never inherits the ancestor's label.

#### KbdHint (`Kbd.jsx`)
A key hint ("N", "/", "Esc", "Enter", "←", "L", "U", "Space").
- Swift: `KbdHint(_ key: String)`; `DesignSystem/Foundations/KbdHint.swift`.
- Geometry: min width 22, height 22, padding 0 6, radius 6, a 1pt bottom edge
  (`kbdEdge`, drawn as a 1pt line inside the bottom), text 12pt Rethink 700,
  tracking 0, no wrap. Colours from the surface: page `kbdBg`/`kbdEdge`/
  `kbdInk`; check-in `checkinKey`/clear/`checkinKbdInk`; on an ink button
  `mix(onInk 16%, ink)`/clear/`onInk`; on a label solid
  `onSolidWash`/clear/`l.onSolid`; on a check-in card `checkinKey`/clear/
  `checkinKbdInk`.
- Visibility: only when `keyboardHintsVisible` (iPad, hardware keyboard,
  shortcuts on). Always `.accessibilityHidden(true)`. The shortcuts setting
  is the device's, not the account's (D-17; `checkinDevice.js`
  `tracker-keyboard-shortcuts`, never keyed by DID; 11 §2.12), so an
  account change (P9.1) leaves the hints as they were.

#### useRovingRadio, useIsoLayoutEffect
Web-only mechanics, as are `useFieldIds` (Field's id and `aria-describedby`
plumbing; SwiftUI labels by composition) and `tabbables` (the Sheet's focus
trap; native presentations confine focus). VoiceOver navigation of grouped buttons is native. For
hardware-keyboard arrows on custom radio groups (Segmented radio, PickGroup,
Swatches, RatingInput), use `.focusable()` + `.onKeyPress(.leftArrow/.rightArrow
/.upArrow/.downArrow/.home/.end)` (iOS 17) on the group: arrows move and choose
with wrap, Home/End jump, skipping disabled items (RatingInput moves without
choosing, §9.11). `useJustDone` (web `ddecb23`, exported from its file
only, like `useIsoLayoutEffect`) is not a hook here: it is the
`.justDone(_:)` modifier of §5.5 (`Actions/JustDone.swift`).

### 9.2 Layout

PageBody, PageColumns, MainColumn, Rail: §6.4.

#### Card (`Card.jsx`)
A panel: DD1 "This week", "Friends today", DD5 rail cards, D3 stat cards, a
promo on the tint.
- Swift: `ConceptCard(title: String? = nil, headingLevel: 2, meta: String? = nil,
  action: SectionAction? = nil, tone: .surface | .sunken | .tint(TrackerLabel),
  pad: .md | .lg | .list) { content }`; `DesignSystem/Layout/Card.swift`.
- Geometry: radius 26; padding md 20, lg 22/24/16 (top/sides/bottom), list
  20/20/8 (rows run to the foot); `surface` = `Palette.surface` with a 1pt
  `fill2` inner ring; `sunken` = `sunken`, no ring; `tint` = `l.tint`, no ring.
  With a title it renders a `SectionBlock` head inside (the head is pulled up
  10pt, has 4pt below, and drops SectionBlock's 6pt leading inset: the heading
  sits at the card's own padding).
- Accessibility: with a title the card is a container labelled by its title
  (`.accessibilityElement(children: .contain)`); the action's name gets the
  title appended ("See all, Friends today").

#### Board (`Board.jsx`)
The tile grid. D5 phone: two columns, 10pt apart. DD3 iPad: as many ≥220pt
columns as fit, 14pt apart. A board is never fewer than two across
(`min(220, half)`), and a `span = 2` tile takes two columns.
- Swift: `Board(label: String, minColumn: CGFloat = 220) { tiles }` built on a
  custom `Layout` (`BoardLayout`) that supports spans via a `LayoutValueKey`
  (`.boardSpan(2)`); `LazyVGrid` cannot span. Columns:
  `count = max(2, floor((width + gap) / (min(minColumn, (width − gap)/2) + gap)))`.
  `DesignSystem/Layout/Board.swift`.
- Accessibility: a container labelled by `label` (usually the section heading);
  each tile is one element.

#### Inspector (`Inspector.jsx`)
The iPad panel for the selected tracker (DD3).
- Swift: content of `.inspector(isPresented:)` with
  `.inspectorColumnWidth(340)`; the chrome is `InspectorPanel(title:,
  headingLevel: 2, icon: some View, titleFocusable: Bool, actions:, onClose:,
  closeLabel: "Close panel", foot:) { body }`; `DesignSystem/Layout/Inspector.swift`.
- Geometry: 340 wide on `surface` with a 1pt `rule` on its left; padding
  28/24/24; head: icon (a RowIcon), title 26/30 display 800, actions (an Edit
  `secondary sm` button), a 44pt bare close; the body scrolls, fading 24pt
  at its top or foot while more is hidden there (`.scrollEdges()`, §6.5;
  web `7ad3c23`); the foot
  (`HStack(spacing: 8)`, 16 above) stays pinned: "5 km" `Pick lg` beside a
  `label`-variant `md` Button "Log Run" (full; DD3 draws "Log a run", spec
  §5 below).
- States: open with a tracker; closing returns selection to the board (the
  screen moves VoiceOver focus back to the tile that opened it).
- Accessibility: container labelled by the title; `titleFocusable` →
  `@AccessibilityFocusState` on the title when the panel opens.
- Under compact width there is no inspector: a tile opens the tracker's page.

#### ScrollFoot (`ScrollFoot.jsx`) → `ScrollFoot`, `.scrollFoot(…)`
A bar the page runs on under (a flow's foot, a sticky Save, a tracker's
"5 km · Log Run", the public bar), fading the content into its top edge
(web `7ad3c23`, #176). §6.5 has the whole of it: the Swift, the
measurement, the keyboard rule, the callers, and why the flow's arrow
(`hint`) is not drawn. `DesignSystem/Layout/ScrollFoot.swift`.
- Swift: `.scrollFoot(background: Color = Palette.page, endPadding:
  CGFloat = 0, hint: AnyHashable? = nil) { bar }` on the page's
  `ScrollView`; it places `ScrollFoot(background:, over:) { bar }` as a
  bottom safe-area inset.
- Geometry: a 32pt (`Size.fadeFoot`) gradient of the bar's background,
  clear to opaque, hanging from the bar's top edge, full width.
- States: shown while the content runs on under the bar by more than 1pt
  and no hardware keyboard is connected; fades in and out over 120ms
  ease-out.
- Accessibility: the fade is hidden and takes no touches; the bar's
  controls are the screen's. The web's `as="nav"` with a name (the public
  bar's "Sign in or create an account") is the screen's container label
  (11).

#### Scroll edges (`scrollEdges.js`) → `.scrollEdges(_:)`
A box that scrolls itself fades 24pt (`Size.fadeEdge`) at whichever edge
hides more (web `7ad3c23`, #176: `useScrollEdges`, `watchScrollEdges`,
`base.css` `[data-scroll-edges]`). §6.5 has the Swift and the callers.
`DesignSystem/Layout/ScrollEdges.swift`.
- Swift: `.scrollEdges(_ axis: Axis = .vertical)` on a `ScrollView`: a
  mask this file draws, measured with `onScrollGeometryChange` over
  `ScrollEdgeState` (§6.5, §13); not `scrollEdgeEffectStyle`, which is
  the native chrome's.
- States: each edge's fade is 24pt while more than 1pt is hidden past it,
  else 0, moving over 120ms ease-out; both 0 while a hardware keyboard is
  connected.
- Not for a view that draws outside its frame (a shadow, a ring): the
  mask clips to the frame. The web's `watchContentOver` (the tab bar's
  fade) has no port: the system's scroll edge effect does it (§6.5).

### 9.3 Actions

#### Button (`Button.jsx`) → `ConceptButtonStyle`
The one button. D1, D4b, D7 to D16, DD4, DD5.

- Swift (idiomatic: a `ButtonStyle`, so `Button` keeps native semantics):

  ```swift
  Button("Next") { … }.buttonStyle(.concept(.primary))                  // 56pt ink
  Button { … } label: { ButtonLabel("Log 5.9 km") }
      .buttonStyle(.concept(.label, size: .lg, full: true)).trackerLabel(.brick)
  Button { … } label: { ButtonLabel("First check-in", sub: "4 questions, about a minute") }
      .buttonStyle(.concept(.primary))
  Button("Start") { … }.buttonStyle(.concept(.onDark, iconEnd: .arrowRight, full: true))
  ```
  `ConceptButtonStyle(variant:, size: .lg | .md | .sm, full: Bool, pill: Bool,
  icon: ConceptIcon?, iconEnd: ConceptIcon?, kbd: String?, busy: Bool,
  busyLabel: String?)`. `ButtonLabel(_ title:, sub: String? = nil)` for the
  two-line form. File: `DesignSystem/Actions/ConceptButtonStyle.swift`.
- Variants:

  | Variant | Fill | Text | Ring | Used for |
  |---|---|---|---|---|
  | `primary` | `ink` | `onInk` | | the one per screen (Next, Join, Start on a light page) |
  | `secondary` | `fill` | `ink` (lg/md at 18pt, 700) | | Back, Cancel, Invite |
  | `label` | `l.solid` | `l.onSolid` | `solidRing` | "Log Run", "Log 5.9 km" on a page, Join on a promo |
  | `onDark` | `checkinOn` (white) | `checkinOnInk` | | Start on the check-in |
  | `onSolid` | `white` | `l.onWhite` | | D2b "Log 5.9 km" on a card |
  | `onSolidOutline` | clear | `l.onSolid` (text face) | 1.5pt `l.onSolidLine` inner | D2c "Change it first" |
  | `outline` | `surface` | `ink` (lg/md 18pt 700) | 1.5pt `lineField` inner | a secondary on the iPad canvas (DD4) |
  | `text` | clear | inherits (`foregroundStyle`) | | "See all", "Edit", text links; min height 44 at every size, padding 8, Rethink 15/20 at 700 (`sm` 14/20) |

- Sizes: `lg` 56 high, radius 20, padding 22, display 20/24 at 800; `md` 52,
  radius 18, padding 20, display 18/22; `sm` 44, radius 14, padding 16, text
  face 15/20 at 800 (`text` sm 14/20 at 700); `pill` radius full. Min width
  44. Icon 8pt before the words (`sm` 6; an `sm` with an icon pads 12 on the
  icon side); `iconEnd` 10pt after. `sub`: 60 high, padding 8 vertical, the
  words at 18/22 over a 12/16 line at 600, 82% opacity, both in the
  accessible name ("First check-in, 4 questions, about a minute").
- `full`: `.frame(maxWidth: .infinity)`; any non-full sibling keeps its natural
  width (`.fixedSize(horizontal: true, vertical: false)`), so "Cancel" stays
  22 + words + 22 as D4b and D14 draw it. A lone long button may wrap its
  words.
- States: rest; hover 8% / pressed 14% foreground layer and 0.98 scale (§5.6);
  disabled: `primary`/`label` become `fillOn` with `dim` text and no ring,
  `secondary`/`outline` get `dim` text, `onSolid`/`onSolidOutline`/`text` 60%
  opacity, `onDark` becomes `checkinChip` with `checkinDim` text; busy: the
  label hides (opacity 0, keeps its size), a centred spinner shows
  (`ProgressView().tint(foreground)`), presses are ignored, VoiceOver keeps the
  name and adds `busyLabel` ("Saving") and the `.updatesFrequently`-free
  "busy" state via `.accessibilityValue(busyLabel)`.
- Accessibility: a native `Button`; icons hidden; the `kbd` hint hidden. Haptic
  `.impact(weight: .light)` on primary log actions (the screen decides).
- Copy (spec §5, owner 2026-10-20): a tracker's main action reads "Log" and
  the tracker's name as typed ("Log Run", "Log Water"), not the artboards'
  verb phrase ("Log a run"): a free-text name doesn't make one. The screens
  compose it; the primitive takes the words.

#### IconButton (`IconButton.jsx`)
A round button with an icon and no words. D1 bell, D11 search and invite, D4b
close, D9 minus/plus, D13 share and more, D15.
- Swift: `IconButton(label: String, icon: ConceptIcon, variant: .fill | .bare |
  .wash | .outline, size: .sm | .md | .lg, badge: Bool = false, pressed:
  Bool? = nil, action:)`; a `navigate` target variant too.
  `DesignSystem/Actions/IconButton.swift`.
- Geometry: `sm` 44, `md` 48, `lg` 52 circles. `fill` = `fill` background, ink
  icon; `bare` = clear, inherits colour (right on a solid card or the dark
  check-in); `wash` = `onSolidWash`, inherits colour; `outline` = `surface`
  with a 1pt `lineField` inner ring. `pressed == true`: `fillOn` (bare:
  `fill`). Badge: a 9pt dot in the icon colour at top 9, right 10, ringed 2pt
  in the button's own fill (bare: the page colour) so it reads as cut out.
  Disabled (or at a limit): icon `iconDim`, no state layer.
- `label` is required (the type makes it non-optional). Put a badge's count in
  the label: "Notifications, 2 new".
- Accessibility: `.accessibilityLabel(label)`; `pressed` adds `.isToggle` and
  `.isSelected`. iOS idiom: in a navigation bar prefer a `ToolbarItem` with
  the same `IconButton` look (or a plain toolbar button, which iOS 26 draws in
  glass; choose per screen).

#### Pick, PickGroup (`Pick.jsx`)
A quick-pick button ("5 km", "5.9 km reaches 20"). D2b, D4b, D6, D8, DD3.
- Swift: `Pick(_ title:, sub: String? = nil, onCard: Bool = false, size: .md |
  .lg, selected: Bool? = nil, action:)`; `PickGroup<V: Hashable>(label:,
  options: [PickOption<V>], selection: V?, onChange: (V) -> Void, onCard:,
  size:, columns: Int?)` with `PickOption(value:, title:, sub:, disabled:)`.
  `DesignSystem/Actions/Pick.swift`, `PickGroup.swift`.
- On a page: min height 52 (`lg` 56, radius 20, padding 0 20), radius 16,
  `l.tint` with `l.ink` text, display 16/20 at 800; chosen: a 2pt `l.ink`
  inner ring. On a card (`onCard`): min height 60, radius 18, `l.glass` with
  `l.onSolid`, display 18/22; chosen: `white` with `l.onWhite`. `sub` line:
  text 12/16 at 700, no wrap. Padding 0 12, 4 vertical; a long label
  ("Non-fiction", "Same as Thursday") wraps inside the pick (centred,
  hyphenated) and the pick grows. Disabled: 55% opacity.
- PickGroup: a grid of `columns` (default the option count) equal columns, 8
  apart; each pick fills its cell. Tapping the chosen pick does nothing.
- Accessibility: a lone `Pick` with `selected` is a toggle (`.isToggle`,
  `.isSelected`). A PickGroup is a labelled container whose buttons carry
  `.isSelected` on the chosen one ("5.9 km, reaches 20, selected").
  Haptic `.selection` on change.

### 9.4 Choosing

#### Segmented (`Segmented.jsx`)
A track with a raised selected segment; one look, three semantics. D4 (List |
Board), D8 (How precise 5 | 5.2 | 5.25), D9 (a day | a week | a month; in
total | on average | latest one), D11 (Following | All | Discover), D15, DD3,
DD5.
- Swift: `Segmented<V: Hashable>(kind: .nav | .filter | .radio, items:
  [SegmentItem<V>], selection: V, onChange: (V) -> Void, label: String,
  stretch: Bool = true, surface: .page | .sunken)`; `SegmentItem(value:,
  title:, disabled:)`. `DesignSystem/Choosing/Segmented.swift`.
- Geometry: track padding 4 and gap 4; phone: track `fill`, radius 18,
  segments radius 14, unselected words `dim`, display 16/22 at 700; iPad:
  track `fill2`, radius 16, segments radius 12, unselected words `ink3`,
  15/20. `surface: .sunken` (inside a chosen ChoiceCard, D9): track `fill3`,
  unselected `ink3`, words 15/20. Segments min 44×44, padding 0 12 (a track
  narrower than 360pt: 0 4); `stretch == false` sizes segments to their words
  (iPad headers: padding 0 18) and the track hugs its content. Selected: the
  `raised` fill with `shadow-raised` (soft shadow plus a 1pt `line` ring), words
  `ink` at 800. Words that do not fit wrap to a second line inside the segment
  (never clipped). Disabled: 55%.
- Semantics in Swift (spec §5 says three roles, three semantics):
  - `.nav` (switching views, e.g. List | Board): buttons; selected gets
    `.isSelected`; the screen switches its content (on iOS a view switch, not
    a route).
  - `.filter` (Following | All | Discover; the web's `aria-pressed` buttons):
    buttons with `.isSelected` on the active one (not `.isToggle`: exactly one
    is always on) in a container labelled by the screen ("Show check-ins
    from").
  - `.radio` (a form value, How precise): `.accessibilityRepresentation {
    Picker(label, selection:) { … }.pickerStyle(.segmented) }` so VoiceOver
    reads it as a native segmented control (adjustable).
- Why not the native `Picker(.segmented)` for drawing: its 32pt height, system
  font and fixed look miss the 44pt segments and the Gabarito words; draw it
  custom, expose it natively. Haptic `.selection`. Animate the raised segment
  between positions with `matchedGeometryEffect` (fade under reduce motion).
- Known gap carried over: the raised segment on its track is low contrast
  (1.13:1 light, 1.29:1 dark); the other cues are weight 800 and `dim`→`ink`.
  Still open on the web at `71efad6` (spec §10.20 and §10.25: the P7.3 pass
  left it to the owner); the port's choice is 00 §8 I-30 (§12 item 2).

#### ChoiceCard, ChoiceGroup (`ChoiceCard.jsx`)
A radio or checkbox inside a light card; the one selection style for cards.
D7 (kinds), D9 (goals), D10, D14 (Count it with), DD4.
- Swift: `ChoiceCard(type: .radio | .checkbox, layout: .row | .tile | .wide,
  title:, description: String?, badge: String?, icon: ConceptIcon?, emoji:
  String? (a tracker's, drawn in place of `icon`; D-37), color:
  TrackerLabel?, outline: Bool, align: .start | .center, isOn: Bool,
  disabled: Bool, action: () -> Void) { optional settings content }`;
  `ChoiceGroup(legend:, hideLegend:, hint:, layout: .stack | .grid) { cards }`
  plus a managed form `ChoiceGroup(legend:, selection: Binding<V>)` /
  `(selection: Binding<Set<V>>)` that drives its cards by value.
  `DesignSystem/Choosing/ChoiceCard.swift`, `ChoiceGroup.swift`.
- Row layout (D9, D10, D14): `sunken`, radius 22, min height 62 (a card
  with a title and no description: 50, `Size.rowHMin`, the radio, the title
  and the badge centred on it; web spec §10.50, 2027-01-01), padding 12/16,
  gap 12; a 22pt radio (ring 2pt `faint` on `surface`; chosen: a 7pt `ink`
  ring = filled dot) or a 22pt checkbox (ink); title 16/22 at 800 (with an
  optional icon: in a 22pt `l.solid` rounded square, radius 7, icon 13pt
  `l.onSolid`, with `solidRing`, D14 "Your Run tracker"; or plain ink); badge
  ("Default", D10): 22 high pill, `fill3`, 12pt 700; description 13/18 at 500
  `dim` (`ink2` when chosen). Chosen card: a 2pt `ink` inner ring.
- Tile layout (D7 kinds): min height 92, padding 12/14, icon on top, title and
  description at the foot; chosen: the 2pt ring and a 22pt `ink` check badge
  (a 12pt `onInk` check, stroke 3.6: white in light, `#17161D` in dark) at top
  10, right 10. In a grid on iPad, descriptions keep
  two lines' height so titles line up.
- Wide layout (D7 "From another app"): icon leading, min height 64, padding
  8/44/8/16, check badge vertically centred at right 14. `outline`: no fill,
  a 1.5pt `lineField` inner ring.
- Children (settings inside the chosen card, D9 "Reach an amount": Stepper +
  two Segmented `sunken`): a `VStack(spacing: 10)` padded 0/16/16, only when
  chosen; it is a group named by the title.
- ChoiceGroup: legend 14/20 at 800 with 4/8 margins; stack 8 apart; grid
  `adaptive(minimum: min(150, width))`, 10 apart; hint 13/18 at 500 `dim`, 6
  above.
- States: unchecked, checked, disabled (title and description `dim`), focus
  (the ring round the whole card).
- Accessibility: one element per card: label = title, hint/value =
  description; radio: `.isButton` + `.isSelected` when chosen inside a
  container labelled by the legend; checkbox: built on `Toggle` (`.isToggle`).
  Spoken: "Reach an amount, 20 km a week, in total, selected".

#### Checkbox, CheckboxList (`Checkbox.jsx`)
A 22pt checkbox in ink. D0b, D10.
- Swift: `Toggle(isOn:) { CheckboxLabel(title:, description:) }
  .toggleStyle(.conceptCheckbox(row: Bool, trailing: AnyView?))` with
  `CheckboxToggleStyle` (iOS has no checkbox style; draw a 22pt rounded square,
  1.5pt `lineField` border off, `ink` fill with an `onInk` check on: the web's
  native checkbox with `accent-color: ink`, so the check is dark in dark mode);
  `CheckboxList(legend:, hideLegend:, hint:) { rows }`.
  `DesignSystem/Choosing/CheckboxToggleStyle.swift`.
- Geometry: inline: min height 44, gap 12, label 16/22 at 600, description
  13/18 at 500 `dim`, trailing 14/20 at 600 `dim` (a value like "20:30" or a
  control such as a compact `DatePicker` for D0b's time). Row (D10): 54pt,
  padding 8 16 (8 since the groups' sheets, whose descriptions take two and
  three lines), label turns 800 when on, `dim` when disabled. CheckboxList: a
  `sunken` box radius 22 with 1pt `line` rules between rows; legend and hint
  as ChoiceGroup.
- Accessibility: native `Toggle`; trailing control is a separate element.

#### Swatches (`Swatches.jsx`)
The tracker colour picker: seven 44pt circles, or six and a last circle
that opens any colour (web D-37). D8, DD4.
- Swift: `Swatches(selection: TrackerLabel?, onChange:, label: String = "Colour",
  options: [TrackerLabel] = TrackerLabel.allCases, names: [TrackerLabel:
  String] = [:], surface: .page | .canvas | .surface | .sunken, spread: Bool =
  true, more: SwatchMore? = nil)`. `DesignSystem/Choosing/Swatches.swift`.
  `selection` is nil while the colour is none of `options`.
- Geometry: 44pt circles of `l.solid` with `solidRing` (mustard's outline in
  light). Selected: a 3pt gap in the surface colour (`surface` param picks
  `page`, `canvas`, `surface` or `sunken`) then a 2pt `ink` ring (an outer
  ring at radius +5). Phone with `spread`: spaced across the row
  (`HStack` with flexible spacers, wrapping only when narrower than 7×44);
  iPad: packed left, 10 apart.
- **Any colour** (`more`; `SwatchMore(chosen: TrackerLabel?, label:,
  onOpen:)`): a last 44pt circle filled with the spectrum (§3.3.1). With
  nothing of its own chosen, a 32pt disc of the surface colour under a
  16pt plus in `ink`; wearing a colour (`chosen`: the value is none of
  `options`), a 28pt disc of that colour's solid with `solidRing` inside a
  2pt gap of the surface colour, and the selected ring (3pt gap, 2pt
  `ink`) round the whole circle. It is a button beside the group, never
  one of the choices: the arrow keys move through the swatches only, since
  arrowing onto it would open it. Named by `label` ("Any colour", "Any
  colour, #C2267A chosen", "Any colour, Grey chosen":
  `ColourPickerWords.more(_:)`), with `.isSelected` while it wears a colour.
- Accessibility: each swatch a button named "Brick" … "Grey" with
  `.isSelected`, in a container labelled "Colour" (or the FieldLabel above);
  `.help(name)` for the pointer tooltip. Haptic `.selection`.

#### ChipToggle, ChipToggleGroup (`ChipToggle.jsx`)
Multi-select idea chips. D0a.
- Swift: `ChipToggle(title:, note: String? = nil, isOn: Binding<Bool>)` built
  as `Toggle(...).toggleStyle(ChipToggleStyle())`; `ChipToggleGroup<V>(label:,
  options: [ChipOption<V>], selection: Binding<[V]>)` (keeps option order when
  rebuilding the array, as the web does). Wrapping layout: a flow `Layout`
  (`FlowLayout(spacing: 8)`). `DesignSystem/Choosing/ChipToggle.swift`.
- Geometry: min height 44, radius 14, padding 0 14, `sunken`, `ink`, 15/20 at
  700, gap 6. On: padding-left 10, a 2pt `ink` inner ring, weight 800, a 16pt
  check before the words (never colour alone). `note` ("counts itself"):
  12/16 at 700 `dim`. Disabled: `dim` text. Its state layer is 6% on hover
  with no pressed layer (the one exception to §5.6's 8%/14%).
- Accessibility: native `Toggle` (`.isToggle`), label "Bluesky posts, counts
  itself"; group labelled by the heading.

#### Select (`Select.jsx`) → `SelectMenu`
One choice from a short list, showing its value and a chevron. D0b (each row's
visibility "Public ⌄"), D4 "Grouped by check-in ⌄", D5 "This week ⌄", DD3
"Group by Check-in ⌄", "Show This week ⌄".
- Swift: `SelectMenu<V: Hashable>(label: String, lead: String? = nil, look:
  .sunken | .outline | .bare | .field, size: .md | .sm, placeholder: String =
  "" (what the face reads while the selection is none of the options:
  `Choose`, D-35), options:
  [SelectOption<V>], selection: Binding<V>, disabled: Bool)` built as `Menu {
  Picker(label, selection:) { ForEach … Text(title).tag(value) } } label: {
  face }` so iOS supplies the menu, the checkmark, keyboard and VoiceOver.
  `DesignSystem/Choosing/SelectMenu.swift`.
- Faces: `sunken` 40 high (44 target), radius 12, `sunken`, padding 0 10 0
  12, 14/20 at 700, 4 gap, chevron 14; `outline` `surface` with a 1pt `line`
  ring, the `lead` word ("Group by", "Show") at 600 `dim` then the value, 6
  gap; `bare` words and chevron only, 44 high, padding 0 6 0 8, 14 at 800;
  `field` full width, 52 high, radius 16, `surface`, 1pt `lineField` (2pt
  `ink` while the menu is open), 16/22 at 600, the value filling. `sm`: 13/18.
  Disabled: 55%. Hover: `fill` (field: stays `surface`).
- Accessibility: `.accessibilityLabel(label)` (required, includes the lead
  word), `.accessibilityValue(current title)`; VoiceOver says "Group by,
  Check-in, pop-up button".

#### ChipRadio, ChipRadioGroup (`ChipRadio.jsx`)
A single choice as separate chips with a check badge. D4b's "Today ·
Yesterday · Pick a day".
- Swift: `ChipRadioGroup<V>(legend:, hideLegend:, options: [ChipOption<V>],
  selection: Binding<V>, wrap: Bool = true)`.
  `DesignSystem/Choosing/ChipRadio.swift`.
- Geometry: min 44×44, radius 14, padding 0 14, `chipFill` (sunken in light,
  lifted in dark), `ink`, 15/20 at 700. Chosen: weight 800, a 2pt `ink` inner
  ring, padding-right 30 and a 16pt `ink` disc with a 10pt `onInk` check
  (stroke 4) at right 8. Hover (not chosen): `mix(chipFill, ink 6%)`. Disabled 55%. Row gap 8, wraps. Legend 13/18 at 700 `dim` (hidden
  in D4b, where the sheet title says it).
- Accessibility: buttons with `.isSelected` in a container labelled by the
  legend; or `.accessibilityRepresentation` with a `Picker`.

#### DayPicker (`DayPicker.jsx`)
Which day an entry is for, outside a check-in (D4b, spec §6 "Log something").
- Swift:

  ```swift
  DayPicker(day: Binding<DayChoice>, date: Binding<Date>,
            range: PartialRangeThrough<Date>,          // the web's `max` (today); no caller sets `min`
            legend: String = "Day",
            labels: (today: String, yesterday: String, pick: String, field: String)
                = (today: "Today", yesterday: "Yesterday", pick: "Pick a day", field: "Which day"),
            dateHint: String? = nil)
  ```

  `day` binds TrackerKit's `DayChoice` (05's, `Util/Trackers/TrackerPageLog.swift`:
  `public enum DayChoice: String, Sendable { case today, yesterday, pick }`,
  the web's `'today' | 'yesterday' | 'pick'`); the app declares no
  `DayChoice` of its own, which would shadow it (00 C-25). The log sheet
  (11) and the film sheet (14 §8.3) pass it.
  `DesignSystem/Choosing/DayPicker.swift`.
- Anatomy: a ChipRadioGroup of the three (`labels.today`, `.yesterday`,
  `.pick`; its legend `legend`, hidden), 12 above a
  `DatePicker(labels.field, selection: date, in: range, displayedComponents:
  .date).datePickerStyle(.compact)` shown only for `.pick` (max width 240),
  with the hint under it. The screen turns the choice into a date (TrackerKit
  `dayKey`; 05's `TrackerPageLog.logDate(for:picked:now:cal:)`).
- Accessibility: native DatePicker; the field is labelled `labels.field`
  ("Which day"; the film sheet's "The day you watched it").

#### Stepper (`Stepper.jsx`) → `ConceptStepper`
A compact amount in a form, "− 20 km +" (D9's goal amount; any numeric
setting).
- Swift: `ConceptStepper(value: Binding<Double>, step: Double = 1, decimals:
  Int? = nil, range: ClosedRange<Double>? (min 0), unit: String?, label:
  String, lessLabel:, moreLabel:, format: ((Double) -> String)?, surface:
  .sunken | .page)`. Named to avoid clashing with SwiftUI's `Stepper`.
  `DesignSystem/Choosing/Stepper.swift`.
- `decimals` (web `ddecb23`, P8.1's measured figures): the places the value
  keeps and reads at, default the step's own (`StepValue.decimals(ofStep:)`).
  Given, a typed or nudged value rounds to those places and **never to the
  step**: a measured km goal steps by 0.1 and keeps 2 places, so a typed
  5.23 stays 5.23; a cm goal steps by 0.5 and keeps a typed 82.3
  (`StepValue.round(_:toStep:decimals:min:max:)`, §13). The default format
  prints `decimals` places ("5.00"); the nudges' names keep the step's own
  places ("0.1 km less", not "0.10 km less"); the adjustable value reads the
  display number.
- Geometry: two 48pt circular nudges (`sunken` surface: `surface` fill with a
  1pt `lineField` ring; `page`: `fill`, no ring) with 18pt minus/plus, `ink`;
  between them the figure as a `TextField` (display 44/46 at 800, centred,
  min height 44, radius 12, width hugging its text) and the unit 16/22 at 700
  `dim`, 6 apart, baseline-aligned. Nudge at a limit: 45% opacity, disabled.
- Behaviour: a nudge steps by `step`; typing commits on return or leaving the
  field (`.onSubmit`, focus loss), escape (hardware keyboard) reverts. A press
  on a button takes no focus, as it does on the web, so what reads the form
  (Save, Discard, a leaving question, Create) ends typing first
  (`FirstResponder.endTyping`); decimals
  allowed when the value keeps places (`decimals`, else the step's, above
  0: `keyboardType(.decimalPad)`, else `.numberPad`); the value is clamped
  to the range and rounded to the step, or to `decimals` places when given,
  without float drift (TrackerKit `StepValue`, §13). Keyboard on the figure:
  ↑/↓ one step, Page Up/Page Down ten steps, Home/End jump to min/max (only
  when that bound is set); typing filters to digits (and `.` `,` when the
  value keeps places). Default nudge names "1 km less" / "1 km more":
  `"\(stepText)\(unit.map { " " + $0 } ?? "") less"` (no unit: "1 less"),
  where `stepText` is `format(step)` when `decimals` is the step's own, else
  the step printed at its own places (`StepValue.stepText`, §13).
- Accessibility: the figure is adjustable (`.accessibilityAdjustableAction`)
  with label `label` ("Goal in km") and value "20 km"; the nudges are buttons
  with their names.

#### StarRating, starText (`StarRating.jsx`) → `StarRating`
Five stars in halves, as Bookhive and Popfeed keep a rating, a whole
number 1 to 10 (D-31; web `7ad3c23`, #176). No artboard. 14's book and
film sheets use it under the label "Your stars", and 14's shelf and diary
rows show it read only and small as a row's value.
- Swift: `StarRating(value: Int?, onChange: ((Int?) -> Void)? = nil,
  label: String = "Stars", size: StarRating.Size = .md, readOnly: Bool =
  false, color: TrackerLabel? = nil, disabled: Bool = false)`, `enum Size
  { case md, sm }`. `DesignSystem/Choosing/StarRating.swift`. The value is
  0 or nil (none) to 10, read through `StarSteps.clamp` (§13: the web's
  `Math.max(0, Math.min(10, Math.round(Number(value) || 0)))`); `onChange`
  gets the new value, nil for none. The web's `labelledBy` (the sheets
  point it at their FieldLabel "Your stars") is `label` here: the caller
  passes the visible label's words. Its `describedBy` is a caller's
  `.accessibilityHint`; no caller has one at `7ad3c23`.
- Geometry: an `HStack(spacing: 0)` of five stars, fixed sizes (targets,
  as the swatches are). `.md`: each star a 44×44 box with 6pt padding, the
  star 32pt. `.sm` (a row's figure, always `readOnly`): each 16×16 with
  1pt padding, the star 14pt. The star is `StarShape`, the web's own path
  in a 24-unit box (not the SF Symbol, so the empty outline and the fill
  keep their two colours):

  ```swift
  struct StarShape: Shape {   // StarRating.jsx's STAR, its ten points made absolute
      static let points: [CGPoint] = [
          (12, 2.6), (14.83, 8.67), (21.47, 9.41), (16.52, 13.91), (17.9, 20.46),
          (12, 17.1), (6.1, 20.46), (7.48, 13.91), (2.53, 9.41), (9.17, 8.67),
      ].map { CGPoint(x: $0.0, y: $0.1) }
      func path(in r: CGRect) -> Path {
          let k = min(r.width, r.height) / 24
          var p = Path()
          p.addLines(Self.points.map { CGPoint(x: r.minX + $0.x * k, y: r.minY + $0.y * k) })
          p.closeSubpath()
          return p
      }
  }
  ```

  An empty star is stroked in `lineField` at 1.6 units (2.13pt at `.md`,
  0.93pt at `.sm`), round joins, no fill. A whole star is filled and
  stroked at 1.6 units in `l.mark` (`LabelPalette.mark` from the
  environment's label, or `color`). A half star clips that fill to the
  leading half of the star's box (16pt at `.md`, 7pt at `.sm`) over the
  empty outline. `.contentShape(Rectangle())` over the row; the focus
  shape `RoundedRectangle(cornerRadius: Radius.field, style:
  .continuous)` (`--r-field`). Disabled: opacity 0.5, not focusable, no
  gestures.
- Fills: star `i` (0 to 4) of the shown value `n` is whole when `n − 2i ≥
  2`, half when `n − 2i == 1`, else empty (`StarSteps.fills`, §13). The
  shown value is the preview while there is one, else the value.
- Behaviour (not read only):
  - A tap at `x` along a row `w` wide picks `floor(min(max(x, 0), w −
    0.01) / w × 10) + 1` (`StarSteps.press(x:width:)`, nil when `w` is 0):
    a star's leading half gives the half, its trailing half the whole star.
    Tapping the value shown takes the stars away (nil). The location comes
    from `.onTapGesture(coordinateSpace: .local) { location in … }`.
  - An iPad pointer previews: `.onContinuousHover` sets the shown value to
    `press(x:width:)` while the pointer is over the row and clears it on
    `.ended` (the web's mouse-only hover); a tap clears it. Touch has no
    preview.
  - Hardware keys while it has focus (`.focusable()` and `.onKeyPress`):
    → and ↑ a half star up, ← and ↓ a half down, Page Up and Page Down a
    whole star, Home ½ star (1), End 5 stars (10); Delete (⌫), Forward
    Delete and "0" take the stars away; "1" to "5" give that many stars (2
    to 10). Any key with Option, Control or Command held is not handled
    (`.ignored`), nor is any other key. A handled key at a limit changes
    nothing (`StarSteps.next(_:key:)`, §13). They are the control's own
    keys while it has focus, as a slider's arrows are, so the D-17
    shortcuts setting does not gate them (WCAG 2.1.4 is about keys that
    act without focus on the control).
  - The change rule (the web's `set`): the new value is `n ≥ 1 ? min(10,
    n) : nil`, and `onChange` runs only when that differs from the current
    value (0 read as nil). Disabled, nothing runs.
  - Haptics: `.sensoryFeedback(.selection, trigger: value)` on a change
    made here, gated on `Haptics.enabled` (§5.7's `select`). The web's
    StarRating has none; this is the iOS idiom for a choosing control.
- Read only (the web's `role="img"`): `.accessibilityElement(children:
  .ignore)`, `.accessibilityLabel(A11yText.starText(v))`,
  `.accessibilityAddTraits(.isImage)`; no focus, no gestures.
- Accessibility (a control): one element; label `label`; value
  `A11yText.starText(v)` ("3½ stars", "No stars"); `.accessibilityAdjustableAction`:
  increment is `next(v, key: .increment)`, decrement `next(v, key:
  .decrement)` (a
  swipe down from ½ star takes the stars away, as ← does); the stars
  hidden. A default action that does nothing (`.accessibilityAction {}`),
  so a VoiceOver double-tap never presses the middle of the row
  **[unverified that SwiftUI would otherwise send the tap gesture]**.
- Contrast: `l.mark` on `page`, `surface` and `canvas`, and `lineField` on
  those, are pairs §3.7 already asserts; no new pair.

### 9.5 Fields

#### Field, FieldLabel, FieldMessages, AlertIcon (`Field.jsx`)
A label above a 52pt input. D4b, D8, DD4; the outline per spec §10.1.
- Swift: `ConceptField(label: String, note: String? = nil, hideLabel: Bool =
  false, text: Binding<String>, prompt: String? = nil, hint: String? = nil,
  error: String? = nil, unit: String? = nil, kind: .text | .number | .email |
  .url, leading: ConceptIcon? = nil, trailing: some View, active: Bool = false,
  disabled: Bool = false, readOnly: Bool = false, focus: FocusState<…>.Binding?)`;
  `FieldLabel(_ text:, note:)` for a non-text control's label (a Segmented, the
  Swatches); `FieldMessages(hint:, error:)`. `DesignSystem/Fields/Field.swift`.
- Geometry: a `VStack(spacing: 6)`: the label 13/18 at 700 `dim`, inset 4 (a
  note follows after " · " at 500: "How precise · fixed once you log");
  the box min height 52, padding 0 16, radius 16, `surface`, a 1pt `lineField`
  inner ring (3:1); focused (`@FocusState`) or `active`: a 2pt `ink` inner ring
  (the box draws focus, never the text field); error: the 2pt `ink` ring too;
  read-only (a locked setting): `sunken` fill, 1pt `line` ring (2pt `lineField`
  when focused), value stays `ink`; disabled: `sunken`, 1pt `line`, value
  `dim`. Value 16pt Rethink 600 `ink`; prompt (placeholder) 400 `placeholder`.
  Leading icon `dim`; unit 16/22 at 700 `dim` after the text; trailing slot for
  a control. A tap anywhere in the box focuses the field (`.contentShape` +
  `onTapGesture { focus = … }`).
- Messages: hint 13/18 at 500 `dim`, inset 4; error: a 16pt `alert` icon and
  the words, 13/18 at 700 `ink` (never red), 6 apart.
- `kind: .number`: a text field with `.keyboardType(.decimalPad)` (an iPhone's
  pad; every number field on an iPad has `.numbersAndPunctuation`, since its
  pads are the whole keyboard),
  `.autocorrectionDisabled()`, `.textInputAutocapitalization(.never)`; the
  caller parses (04 §2.12.1's `typedNumber`, with the viewer's locale and the
  figure's places). `.email`/`.url` set the matching keyboard and content type.
- Accessibility: the `TextField` is labelled by `label` (also when hidden);
  `.accessibilityHint` joins the unit, error and hint (in that order, as the
  web's describedby); an error additionally announces when it appears. Return
  key: `.submitLabel(.next/.done)` per screen.
- A field in error that has keyboard focus (web `ddecb23`,
  `Field.module.css`): on the web the error's 2px ink ring is the same as
  the focus ring's, so a field in error with `:focus-visible` adds the
  3px `focus` outline 2px outside the box, and which field has focus always
  shows. On iOS the system focus effect (§5.6) is drawn round the box
  whatever its state, so nothing is added; never `.focusEffectDisabled()` a
  field in error.

#### TextArea, CharCount (`TextArea.jsx`)
A Field for more than a line: a note, a bio, a journal entry.
- Swift: `ConceptTextArea(label:, note:, hideLabel:, text: Binding<String>,
  prompt:, hint:, error:, minLines: Int = 3, maxLength: Int? = nil, showCount:
  Bool = false, active:, disabled:, readOnly:)` using `TextField(_, text:,
  axis: .vertical).lineLimit(minLines...)`; `CharCount(length:, max:, always:)`.
  `DesignSystem/Fields/TextArea.swift`, `CharCount.swift`.
- Geometry: the Field box grown: padding 12/16, min height its rows × 22 and no less than 63;
  text 16/22 at **400** (notes are body text, not values).
- CharCount: shows when `always`, or when `max − length ≤ ceil(max × 0.2)`
  (the last 20%). Text: **"1 character left"** / **"N characters left"**,
  12/16 at 700 `dim`, right-aligned under the box. While in the last 20%
  announce politely when the count changes by a step worth hearing (each 10,
  then each one under 10) so VoiceOver is not flooded.
- The cap (`maxLength`): SwiftUI has none, so `onChange(of: text) { old,
  new in … }` keeps the web's, which is a browser's `maxLength`: it blocks
  growth past the cap and never cuts a value already over it. Lengths are
  UTF-16 units (`text.utf16.count`, §13's `countShows`). A change that
  leaves the text no longer than the cap, or no longer than it was, stands
  (deleting from a value over the cap works, and the value may stay over).
  A change that makes the text longer and over the cap is undone: when the
  old text was within the cap, the new one is cut to the cap (its longest
  prefix of whole `Character`s within `maxLength` units); when the old one
  was already over (a review written in another app, 14 §9.6), the text
  is put back as it was. So opening, reading and saving a stored value
  over the cap never changes it. `CharCount` then reads `0 characters
  left` (`max(0, max − length)`).
- Accessibility: as Field; the count is in the hint while it shows.

#### SearchField (`SearchField.jsx`)
A search box with its icon and an optional key hint. D7 ("Or search ideas:
water, sleep, guitar"), DD3 ("Search trackers" with "/"), DD5 ("Find people by
name or handle").
- iOS idiom first: a **page-level** search (Trackers, Friends) is the native
  `.searchable(text:, placement:, prompt:)` on the screen's `NavigationStack`
  (it brings the search field, Cancel, the keyboard search key and the
  "/" focus on iPad via `.searchFocused`). Use the custom field only inside
  content (D7's idea search inside the New tracker flow).
- Swift (custom): `ConceptSearchField(label: String = "Search", text:
  Binding<String>, prompt: String?, size: .md | .sm, kbd: String? = nil,
  onClear: (() -> Void)?)`. `DesignSystem/Fields/SearchField.swift`.
- Geometry: `md` min 52, padding 0 16, gap 10, radius 18, 20pt icon; `sm` min
  44, padding 0 8 0 14, gap 8, radius 14, 18pt icon, text 15. `surface` with a
  1pt `lineField` ring; focused: 2pt `ink`. Icon `dim`. Text 16 at 400. The
  `kbd` hint hides while focused, with a value, and on iPhone. With `onClear`
  and a value: a 44pt Clear button (`xmark`, 16, `dim`; `ink` on hover) that
  keeps focus in the field.
- Accessibility: labelled by `label`, never the prompt; `.isSearchField`;
  Clear named **"Clear search"**; `.submitLabel(.search)`.

### 9.6 Lists, headers and states

#### Avatar, AvatarStack, initialsOf (`Avatar.jsx`)
Initials on `avatar` in `ink2`, never coloured. D1, D11, D13, D15, D16.
- Swift: `Avatar(name: String, initials: String? = nil, size: AvatarSize =
  .s40, imageURL: URL? = nil, picture: CGImage? = nil, label: String? = nil,
  tone: .neutral | .ink)`; `picture` is one already read, for what has no
  address to load it from (a group's, 00 C-293);
  `AvatarSize` is exactly `.s32, .s36, .s40, .s44, .s60, .s76` (the web warns
  on any other and draws 40; the enum makes other sizes impossible);
  `AvatarStack(names: [String], size: .s32, max: 3)`.
  `DesignSystem/Lists/Avatar.swift`.
- Geometry: a circle; initials 32: 12pt, 36: 13, 40: 14, 44: 15 (Rethink 800),
  60: Gabarito 21, 76: Gabarito 26 (800); tracking 0. `tone: .ink` (your row in
  Standings, D13): `ink` fill, `onInk` text ("You" at 11pt). Image: `AsyncImage`
  filling the circle (`.scaledToFill()`), the initials underneath while it
  loads and if it fails (remember failure per URL so it does not retry in a
  loop). Stack: 32pt faces overlapping by 8, each ringed 2pt in `page`, earlier
  faces on top (`zIndex(count − i)`).
- Initials (TrackerKit `initials(of:)`): strip one leading "@" (before
  trimming), trim, split on whitespace; first character of the first word
  plus first character of the last word, or the first two characters of a
  single word; uppercased; empty input gives "". Vectors (run against the JS):
  "Mira Okafor" → "MO", "alexrivera.bsky.social" → "AL", "@sam" → "SA",
  "Jean-Luc Picard Jr" → "JJ", "é" → "É", "   " → "". The web splits by
  Unicode **code point** (`Array.from`), so "👍🏽 Bob" gives "👍B" (the skin-tone
  modifier dropped); Swift `Character` is a grapheme and gives "👍🏽B". Prefer the
  grapheme form (it never splits a character) and treat that one difference
  as intended.
- Accessibility: hidden unless `label` is given (then an image element named
  `label`); a stack is always hidden (the words beside it carry the count).
  `.accessibilityIgnoresInvertColors()` on images.

#### Chip (`Chip.jsx`)
A display chip, not a control. D1 queue chips, D2 pill, D8 editable chips,
D10 badge, D11 logged chips, D15 level chip.
- Swift: `Chip(_ text:, tone: .tint | .dark | .neutral | .badge | .onSolid,
  color: TrackerLabel? = nil, size: .md | .sm | .lg, dot: Bool? = nil, icon:
  ConceptIcon? = nil)` and `RemovableChip(_ text:, removeLabel: String? = nil,
  outline: Bool = false, removeDisabled: Bool = false, onRemove:)`.
  `DesignSystem/Lists/Chip.swift`.
- Tones: `tint` `l.tint`/`l.ink` (D11 "Run 8.4 km"); `dark` capsule on
  `checkinChip`, `checkinInk`, with a 10pt `l.dot` dot (padding 0 12 0 9, gap 7);
  `neutral` `fill`/`ink` at 800 (D15 "Level 14 · Dedicated"); `badge` 22 high
  capsule on `fill3`, 12pt (D10 "Default"); `onSolid` capsule on
  `onSolidWash2`, inherits colour, 13pt (the "Off your profile" pill with an
  eye-slash). Sizes: `md` 32 high, padding 0 11, radius 12, 14pt; `sm` 28,
  capsule, padding 0 10, 13pt; `lg` 44, radius 14, padding 0 14, 15pt. Text
  Rethink 700, one line, truncating.
- Removable (D8 "5 km ×"): 44 high, radius 14, padding-left 14, `sunken`
  (`outline`: `surface` with a 1.5pt `lineField` ring, DD4), 15pt `ink`, and a
  44pt remove button (`xmark` 14, `dim`) named **"Remove 5 km"** (or
  `removeLabel`, or "Remove"). After a removal the screen moves focus to the
  next chip's remove button or to Add (`@AccessibilityFocusState`).
- Accessibility: plain text; in a list of chips use a container labelled
  ("Logged"). iOS idiom: chips that are a list can be a `FlowLayout`.

#### ListRow, List, RowIcon (`ListRow.jsx`)
A row in a list, 50 to 64pt. D1 ("So far today"), D12, D16 (settings), DD3.
- Swift: `ListRow(title:, subtitle: String? = nil, value: ListRowValue? = nil,
  leading: some View, trailing: some View, chevron: Bool? = nil, target:
  ActionTarget? = nil, size: .auto | .sm | .md | .lg, current: Bool = false,
  variant: .plain | .card, density: .standard | .tracker = .standard)`;
  `ListRowValue` is plain text or a
  rich value with a strong part (`"3rd"` + `" of 6"`); `RowIcon(icon: or
  emoji: or mark: LeadMark, color:, size: 32 | 36 | 40, tone: .tint |
  .neutral)` (the tone was `.solid` until D-37: a tracker's or a
  challenge's tile is its tint, `l.tint`, under its emoji, a line icon
  there in `l.ink`, and takes no `solidRing`); `ConceptList(label:) { rows }`
  draws rules between rows. `DesignSystem/Lists/ListRow.swift`, `RowIcon.swift`.
  (`.standard` is the web's `density: 'default'`; `default` is a Swift
  keyword.) The three enums are `ListRowSize`, `ListRowVariant` and
  `ListRowDensity`; `ListRow` is generic over its four slots (`Leading`,
  `Subtitle`, `Value`, `Trailing`).
- Drawn slots (web `7ad3c23`: the web's `subtitle` and `value` take any
  node; 14's book, diary and watch rows pass lines, a bar and read-only
  stars, `LibraryParts.jsx`). A second initialiser takes them as views:

  ```swift
  extension ListRow {
      init(title: String,
           a11yValue: String,                  // what the row reads after its title
           chevron: Bool? = nil,
           target: ActionTarget? = nil,
           size: ListRowSize = .auto,
           current: Bool = false,
           variant: ListRowVariant = .plain,
           density: ListRowDensity = .standard,
           @ViewBuilder leading: () -> Leading,
           @ViewBuilder subtitle: () -> Subtitle,
           @ViewBuilder value: () -> Value = { EmptyView() },
           @ViewBuilder trailing: () -> Trailing = { EmptyView() })
  }
  ```

  The subtitle view sits under the title in the text column (1 apart, as
  the text form's), with the subtitle's style in the environment (13/18
  at 500, `dim`), so a `Text` in it reads as a subtitle; the caller lays
  out its own parts (14 §6.3: two lines 2 apart, then a bar at most 220
  wide, 8 below the last line: the column's 2 and the bar's own 6). The
  value view sits at the row's end in the value's box (at
  most 55% of the row, trailing, 15/20 at 600 `dim`); an empty one (a
  nil `if`) takes no room, as the web's absent value. The row counts as
  having a subtitle (`.auto` is 64, the title at 800 in `.standard`), as
  the web's node is always truthy; a row whose subtitle may be absent and
  is text uses the text form. Every other part (leading, chevron,
  trailing, rules, lit rows, `density`, `variant`) is as the text form's.
  Accessibility: the drawn subtitle and value are hidden
  (`.accessibilityHidden(true)`), and the row's one element reads
  `title` as its label and `a11yValue` as its value, which the caller
  composes from the words drawn (14 §10.2: the lines joined ", ", then a
  diary row's `A11yText.starText`); a bar in the slot is passed without a
  `label`, so it is decorative.
- `density: .tracker` (web `ddecb23`, P8.4: an area's challenges among its
  TrackerRows): the row drawn to TrackerRow's measure, min 58 whatever
  `size` says (the web's `.trackerDensity .main` outranks the size
  classes, so a row with a subtitle is 58, not 64), padding 7/6,
  the text column with no vertical padding (`.standard` has 6 above and
  below), the title at 700 with or without a subtitle (`.standard` is 800
  with one); lead it with `RowIcon(size: 36)`, TrackerRow's tile. Every
  other part (subtitle, value, chevron, rules) is as `.standard`.
- Geometry: `auto` = 64 with a subtitle, else 50; `sm` 50, `md` 56, `lg` 64.
  Inner padding 0 6, gap 12 (row gap 8 to a trailing control). Title 16/22 at
  700 (800 with a subtitle); subtitle 13/18 at 500 `dim`; value 15/20 at 600
  `dim`, right-aligned, at most 55% of the row, its strong part `ink` at 800
  ("**3rd** of 6"); chevron 16pt `iconDim` (default on for an interactive row
  without trailing). Rules: 1pt `rule` under each row but the last. Hover
  `sunken`; `current` (the tracker in the inspector) `fillOn` and `.isSelected`.
  Card variant (D1 "3 people checked in today", D16 "12 badges"): radius 20, a
  1.5pt `line` inner ring, min 56, padding 0 14, title 15 at 600. A title or
  subtitle too long for its line wraps inside the text column (a long word
  breaks anywhere) and never runs under the value; a screen may let a handle
  break before each of its dots (the web's `<wbr>`; on iOS a zero-width
  space before each "." in the drawn text only, never in the label), the
  break anywhere then the fallback (13's Invited rail).
- A lit row's rules give way (web `2ac5180`, #173: `ListRow.module.css`,
  `ui/README.md`). The hover and `current` fills and the focus ring are a
  rounded block (radius 12, `Radius.segment`, the row's main part, a
  `trailing` control outside it), so the rule under a lit row and the rule
  under the row before it are not drawn, and the block's corners never
  meet a straight line. A row is lit when it is
  `current`, when it holds keyboard focus (Full Keyboard Access or an iPad
  keyboard, the web's `:focus-visible`), or when an iPad pointer hovers it
  and it is interactive (a static row has no hover fill, so its rules stay).
  The rules come and go over 120ms on ease-out (`--dur-quick`,
  `.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.12)`; a fade, so it stays
  under Reduce Motion, as the web's `--dur-quick` does). In Swift
  `ConceptList` draws the rules, not the rows: each row reports whether it
  is lit through a preference key (`current`, its
  `@FocusState`, `.onHover` when it has a target), and the list draws a
  rule between two rows only when neither is lit, none after the last
  (`Group(subviews:)`, iOS 18, to walk the rows). A card-variant row has no
  rules, so nothing changes there. Where a settings list is a native `List`
  (below), give the lit row `.listRowSeparator(.hidden, edges: .all)`
  **[unverified: whether hiding one row's separator also hides the one the
  row before draws above it]**. Reviewed by eye, not compiled.
- RowIcon: 40 (radius 12), 36 (radius 11, a 20pt glyph: TrackerRow's tile,
  since `ddecb23`) or 32 (radius 10); `solid` = `l.solid` with
  `l.onSolid` icon and `solidRing`; `neutral` = `avatar` with `ink` icon (D12's
  groups); `quiet` = `sunken` with an `ink3` icon, a mark quieter than its words
  (the landing's lists under its board, 11 §10.1b: the web's `WordRows`). Hidden
  from accessibility.
- iOS idiom: settings-style lists (You, a tracker's settings) may use a native
  `List` with `.listStyle(.plain)`, `.listRowSeparatorTint(Palette.rule)` and
  `.listRowInsets(…)`, which brings `.swipeActions` and native navigation
  chevrons (then pass `chevron: false` so there is one chevron, not two).
  Elsewhere a `VStack` of rows is fine.
- Accessibility: one element per row: label title, value subtitle and value
  ("Weight, 71.4 kg · 07:05"; with drawn slots, `a11yValue`, above); a navigating row has `.isButton`; `trailing`
  (a Follow button) is a separate element. (The web added real spaces
  between the three boxes so they read apart, "Bluesky United States
  Recommended"; the composed Swift label has its separators already.)

#### Section → `SectionBlock` (`Section.jsx`)
A heading, an optional action and its content. D1, D11, D12, D16, DD3, DD5.
- Swift: `SectionBlock(title:, headingLevel: 2, meta: String? = nil, action:
  SectionAction? = nil) { content }` with `SectionAction(label:, target:)`.
  Named to avoid SwiftUI's `Section`. `DesignSystem/Lists/SectionBlock.swift`.
- Geometry: head min 44, padding-left 6 (the heading sits at 22 inside the 16
  gutter), 2 below; title display 19/24 at 800; meta after it, Rethink 14/20 at
  600 `dim`, 10 apart, inside the heading ("Evening check-in 20:30 · 6 to go");
  action a 44pt text button 14/20 at 700 `ink`, padding 0 8, trailing margin −4.
- Accessibility: the title is a header; the action's label appends the title:
  **"See all, Groups and challenges"**, unless the action's words already
  hold the title (case-insensitive), as **"All settings"** under Settings
  does: then the words alone. TrackerKit `sectionActionName(label:title:)`
  (§13). The web reads it from one run of hidden text over the drawn label,
  so no space comes before the comma; a composed Swift label has none.

#### Disclosure (`Disclosure.jsx`)
A group that folds into one row. D4: "✓ Morning check-in · Done 07:12 · 2 ⌄".
- Swift: `ConceptDisclosure(title:, meta:, icon: ConceptIcon?, headingLevel: 2,
  isExpanded: Binding<Bool>) { content }` (a `DisclosureGroup` with a custom
  `DisclosureGroupStyle` is the native route and gives VoiceOver
  expanded/collapsed for free), and the row alone, `ConceptDisclosure(title:,
  meta:, icon:, headingLevel:, isExpanded:)` with no content (web `ddecb23`,
  `controls`), for a caller that draws what the row opens itself, after
  controls of its own beside the row: 12's Metrics editor puts Move up and
  Move down between the row and the metric's settings. The row-alone form
  still leaves the 8pt under an open row, so the space is unchanged.
  `DesignSystem/Lists/Disclosure.swift`.
- Geometry: a 52pt `sunken` row, radius 16, padding 0 12 0 14, gap 10: icon,
  title 15/20 at 800, meta 13/18 at 600 `dim`, a 16pt chevron that turns 180°
  when open. Content 8 below, rendered only while open. Hover `fill`.
- Accessibility: a header button; value Expanded/Collapsed. The web's
  `aria-controls` (its own content, or the caller's `controls` id) has no
  SwiftUI counterpart and needs none: VoiceOver reads the row, then what
  follows it in the drawn order (§8.1).

#### PageHeader (`PageHeader.jsx`)
The top of a page and its one `h1`. D1, D4, D11, D12, D15, D16, DD3, DD5.
- Swift: `PageHeader(title:, kicker: String? = nil, description: String? = nil,
  headingLevel: 1) { actions }` and the sub-page form `PageHeader(title:,
  back: BackTarget?, …) { backActions }`. `DesignSystem/Lists/PageHeader.swift`.
  `struct BackTarget { var label: String; var target: ActionTarget; var
  plain = false; var link = false }`, the web's `back` object (`{ label,
  href, onClick, linkAs, state, plain, link }`) drawn as a BackLink with the
  same props (BackLink, below); the web's `state` (router state, e.g. the page a
  sign-in returns to) rides the target's route value on iOS (11's
  `RouteHints`), so it has no field here. SolidHero takes the same type.
- Tab page (phone): padding top 12 (below the safe area), sides 16 right / 22
  left; title display 34/40 at 800, −0.02em; kicker 14/20 at 600 `dim` 2 above
  ("Sunday 18 October"); description 15/21 at 500 `dim`; actions (up to two
  44pt IconButtons or a small Button) on the right, 8 apart, aligned to the
  title's foot when there is a kicker. iPad: no gutters (the page pads), title
  42/48.
- Sub-page: the back row (44 high) with the page's own buttons on its right
  (a Menu, Edit, Share), then the title 28/32 (34/40 on iPad) 6 below at 22.
  With `back.link` the back slot is a text link whose words start on the
  title's edge (22 in on iPhone; on iPad the row already sits there). On
  iOS, prefer the native back button on pushed pages (§6.2); then omit
  `back` and keep only the title block. A page with nothing under it in its
  stack (opened cold from a link) keeps the back row (§6.2).
- Accessibility: the title is `.h1`; the header is the screen's first element.
  The screen also sets the title's words as its `.navigationTitle` (§8.1,
  the web's page title).

#### SolidHero, SolidPanel (`SolidHero.jsx`)
The top of a tracker's or a challenge's page in its colour. D6 ("Run · This
week 14.1 of 20 km"), D13 ("Autumn kilometres · 3rd").
- Swift: `SolidHero(color:, back: BackTarget?, eyebrow: String?, eyebrowIcon:
  ConceptIcon?, icon: ConceptIcon?, emoji: String? (a tracker's, on a white
  circle beside the title, `Palette.white` with a line icon in `l.onWhite`;
  D-37, the circle was a 16% wash of `l.onSolid`), title:, headingLevel: 1, description:,
  figureLabel:, value:, unit:, aside: SolidHeroAside?, progress: (value:
  Double, max: Double, mark: Double?)?, note:) { backActions }`;
  `SolidPanel { body }`.
  `DesignSystem/Lists/SolidHero.swift`.
- Band (phone): `l.solid` with `l.onSolid` words, padding top 8 (below the
  safe area, extending the solid under the status bar with
  `.ignoresSafeArea(edges: .top)` on the background), 20 right, 44 bottom, 22
  left; `SurfaceTone.solid`. Back row 44 high (BackLink "‹ Trackers" in
  on-solid, and buttons: Edit `text`, share and more `bare`; with
  `back.link`, the text link in `l.onSolid`, its words on the title's edge
  at both sizes). Eyebrow 13/18 at
  700 with a 14pt icon ("Public challenge · 6 people"), 12 above. Title row 10
  below (4 after an eyebrow): a 44pt circle of `onSolid @ 16%` holding the
  icon, then the title 28/32 at 800, −0.02em. Description 15/21 at 600.
  Figure block 18 below (28 with `aside`): label 14/20 at 700 ("This week"),
  value 56/60 (iPad 62/62) display 800 −0.03em, unit 18/22 at 700 ("of 20
  km"), or `aside` (a column: strong 17/22 at 800 "47.6 km" over 14/20 at 600
  "4.4 km to 2nd"), aligned to the figure's foot, 14 apart. ProgressBar
  `onSolid` 8 below (decorative), with `progress.mark` passed through as
  its `mark` (web `7ad3c23`, #177: where the pace toward a goal's date
  stands today, 12's head, §9.8). Note 15/21 at 600, 10 below ("5.9 km to
  go this week.").
- SolidPanel: the page body in a `page` panel with a 32pt top radius rising
  24pt over the band, padding 22/16/0. On iPad the band is a rounded card
  (radius 30, padding 22/32/28), the title 30/36, and the panel does not
  overlap (padding top 24, no background).
- iOS idiom: hide the navigation bar on this page (the band carries back and
  actions) or use a transparent toolbar with on-solid tinted items; either way
  `.toolbarColorScheme` must match the solid (dark for every label but
  mustard, whose on-solid is ink).
- Accessibility: the title is `.h1`; the figure reads "This week, 14.1 of 20
  km"; the progress bar hidden.

#### BackLink (`BackLink.jsx`)
"‹ Friends", the way up from a sub-page. D0b, D12, D13, D15, DD3.
- Swift: `BackLink(_ parent: String, plain: Bool = false, link: Bool = false,
  target: ActionTarget)`. `DesignSystem/Lists/BackLink.swift`.
- Geometry: 44 high, padding 0 8, gap 2, `chevron.left` 22pt (stroke 2.4), the
  word 16/22 at 700; inherits colour (works on a solid header).
- `link` (P6.19): the back slot holding a way on that isn't back, a cold
  public page's "What is Ethogram?" to the landing on iPhone (the words are
  11's, `app/nav.js#usePublicBack`; on iOS `"What is \(AppInfo.name)?"`):
  a `text` Button at `sm` (§9.3) with no chevron and no "Back to", drawn as
  the sign-in page's own top link; in a sub-page's back row its words start
  on the title's edge.
- Accessibility: named **"Back to Friends"** (visible word kept, WCAG 2.5.3);
  `plain` when the words already say Back; a `link` is named by its words
  alone. Prefer the native back button where the page has a navigation bar.

#### Empty → `EmptyState` (`Empty.jsx`)
An empty, error or offline state (spec §10.5, not drawn).
- Swift: `EmptyState(title:, message: String?, icon: ConceptIcon?, tone: .card |
  .plain, headingLevel: 2, live: Bool = false) { action }`.
  (`ContentUnavailableView` is the native idea, but its look is SF and
  system-sized; draw Concept D's and keep the semantics.)
  `DesignSystem/Lists/EmptyState.swift`.
- Geometry: centred column, gap 6; `card`: `sunken`, radius 24, padding 32/24;
  `plain`: padding 40/16. Icon in a 48pt circle (`fill3` on the card, `fill`
  plain), `ink3`, 8 below it. Title display 19/24 at 800. Message 14/20 at 500
  `dim`, max ~34 characters wide. Actions 12 below, centred, wrapping, 8 apart;
  on the card secondary buttons use `fill3`.
- Copy rule: the title says what is missing, one line says what to do, at most
  one action. Errors are ink with the `alert` icon, never red.
- Accessibility: title is a header. `live` (a state that replaces content in
  place, e.g. a search with no results): post an announcement "Title. Message."
  once, just after it appears.

#### Skeleton, SkeletonText, SkeletonRow, Loading (`Skeleton.jsx`)
Loading blocks (spec §10.5).
- Swift: `SkeletonBlock(width:, height: 14, radius: 7, circle: Bool)`,
  `SkeletonText(lines: 2, widths:)` (12pt lines, 8 apart, the last 60% when
  more than one), `SkeletonRow(subtitle: true)` (a 40pt radius-12 block, then
  55% × 14 and 35% × 12 lines, min height 64, padding 0 6, gap 12),
  `LoadingRegion(label: "Loading") { blocks }`. `DesignSystem/Lists/Skeleton.swift`.
  `.redacted(reason: .placeholder)` on real rows is the native alternative;
  either is fine, the look is `fill2` blocks.
- Motion: an `ink @ 6%` band sweeps left to right every 1.4s (ease-in-out);
  none under reduce motion.
- Accessibility: blocks hidden; `LoadingRegion` posts its label ("Loading
  trackers") once, shortly after appearing; never mark it busy.

#### PrivacyNote (`PrivacyNote.jsx`)
The one privacy sentence on a screen (spec §2.4, §7). D3, D4b, D14 (globe),
DD1 (eye-slash).
- Swift: `PrivacyNote(kind: .public | .offProfile | .space(notEncrypted:
  String), size: .sm | .md, tone: .dim | .ink) { Text }`.
  `DesignSystem/Lists/PrivacyNote.swift`.
- Geometry: a leading icon (`globe`, `eye.slash`, `lock`; 14pt `sm`, 16pt `md`,
  2pt from the top) and the sentence; `sm` 13/18 at 600, gap 6; `md` 14/20 at
  500, gap 8; `dim` or `ink2`.
- Rule: a `.space` note always ends with the not-encrypted sentence
  (`SPACE_COPY.notEncrypted`, the one constant; the type requires it).
- Accessibility: plain text, icon hidden. Keep it visible next to the control
  it is about (do not move it into a hint).

### 9.7 Overlays and feedback

#### Toast, ToastRegion → `ToastView` (the queue is `ToastCenter`)
One toast, drawn (spec §10.5); the queue and timing are the store's
(`state/toastStore.js`: `pushToast(message, type = 'info', ttl = 3500, action,
{ dismissible })`, types `info` | `success` | `error`, `action` is `{ label,
onAction }`; it returns the toast's id; a falsy `ttl` (0 or null) never
auto-dismisses; **a toast with an action lives at least 8s**
(`ACTION_TTL = 8000`: its life is `max(ttl, 8000)` when `ttl` is truthy);
`holdToast(id, held)` stops a timed toast's clock while focus or the pointer
is inside it and lets it run on with the time it had left, WCAG 2.2.1;
`toastShowing(id)`; `dismissible: false` stands for a state, has no close
button and stays until it is dismissed). Those store semantics are 02's
`ToastCenter` (00 §3.12, C-13). The app's Toaster maps `error` to the error
tone and every other type to default, and an action runs, then the toast is
dismissed (even if the action throws).
- Swift: `ToastView(message:, tone: .default | .error, icon: ConceptIcon?,
  action: (label: String, run: () -> Void)?, onDismiss: (() -> Void)?,
  dismissLabel: "Dismiss", onHold: (Bool) -> Void)`; with no `onDismiss` it
  stands for a state (the web's `data-stays`). `onHold(true)` while
  VoiceOver or keyboard focus is inside it (`@AccessibilityFocusState`,
  `.focused`) or the pointer hovers it (`.onHover`), `onHold(false)` once
  neither is, which the host turns into `ToastCenter`'s hold. `onControls`
  says where its buttons are in the window: a touch that went down on one stays
  a press for twice as far before it is a swipe (`ToastSwipe`, 11 §2.10). Drawn by 11's
  `App/Toasts/ToastHost.swift` (C-13) in a **separate overlay `UIWindow`**
  above the key window (pass-through except on toasts), so a toast stays
  visible and live over sheets and full-screen covers, as the web's region is
  left out of a sheet's inert sweep. `DesignSystem/Overlays/ToastView.swift`.
- Geometry: min height 52, radius 16, padding 4 4 4 16, gap 10, `surface`,
  `ink` words 15/20 at 600 (8 vertical padding), a 1pt `line` ring plus the
  dialog shadow; max width 520. Error: a 1.5pt `ink` ring and the 20pt `alert`
  icon (never red), and VoiceOver hears "Error: " before the message. Action: a
  44pt text button 15 at 800, underlined 2pt ("Undo", "See it"); dismiss: a
  44pt bare `xmark` 16 in `dim` named **"Dismiss"**. `success` draws as
  default (there is no success green).
- Placement (spec §10.5 "Toasts", `Toast.module.css`, `app/effects/Toaster.jsx`):
  - iPhone: bottom, above the tab bar and a running clock strip, or above a
    page's own foot or sticky Save where the page has one; 16 from the
    sides, stacked 8 apart, centred. **While a sheet is open, at the top**
    (under the safe area + 8) so it never covers the sheet's last lines.
    **On the check-in's page** (every state of it: the card, its loading
    place, the states with nothing to ask) **at the top**, under the
    toolbar's way out, because the card carries its controls to the bottom
    (Log, then Back · Add a note · Later): a brief toast lays over the
    card's head (its tracker and goal, no controls) for its 3.5s; a toast
    that stays comes first in the stack, and what is under the toolbar (the
    sync words, then the card or the state) moves down by the staying
    toasts' height and their gap (owner, 2026-10-20).
  - iPad: bottom right, 24 from the edges, width `min(420, band)`, where the
    band is the room right of the screen's `MainColumn` (§6.4) less 24 and
    16, never under 280; with no main column, 420. While a form sheet is
    open, kept to the band beside it. On the check-in's page, top right
    beside the card's column (the card is at most 640 wide, centred):
    `min(420, max(280, (width − 640) / 2 − 24 − 16))`, which under about
    1240pt may reach over the end of the progress, never the card. Under
    about 1240pt, and on a screen with no main column, a brief toast can
    reach over the column's end for its moment (spec §10.25, open on the
    web).
  - **A toast that stays makes room for itself** (WCAG 2.4.11): while one is
    up at the foot, the screen's bottom safe-area inset grows by its height
    and a 16 gap, so the end of the page and a focused control stay clear
    of it, and a page's own foot grows under it on iPhone; on iPad it counts
    only while the toast reaches over the main column (no main column, or a
    band under 280), and never on the check-in's page. The host
    measures the staying toasts and publishes the height to the main
    window's root; the web's `--toast-room`, `--toast-foot-room`,
    `--toast-hold` and `--toast-band` are this, as CSS. While a sheet has
    the toasts at the top, the room stays as it was.
- Motion: rises 12pt with a fade over 240ms (fade only under reduce motion).
  Goes (web `ddecb23`): fades as it sinks 8pt over 120ms on `--ease-in-out`
  (fade only under reduce motion), as a removal transition,
  `.asymmetric(insertion: .opacity.combined(with: .offset(y: 12)), removal:
  .opacity.combined(with: .offset(y: 8)))` driven by `.timingCurve(0.4, 0,
  0.2, 1, duration: 0.12)` for the removal. From the moment it starts to go
  it takes no touches (`.allowsHitTesting(false)`) and is hidden from
  VoiceOver (`.accessibilityHidden(true)`), so its words are not read again
  and focus moves on at once (the web's `inert` and `aria-hidden` on
  `data-leaving`). One pushed away with a finger goes on the way it was going
  instead of sinking (11 §2.10, "Pushed away"); `ToastView(onControls:)` says
  where its buttons are, so that a press on one stays a press. The web keeps a
  going toast in the store for 160ms
  (`LEAVE_MS`) and never dismisses it twice; that is 02's `ToastCenter`
  (`leaving`), and 11's `ToastHost` applies the transition and the two
  modifiers to a leaving toast (11, "Going"), so `ToastView` takes no new
  parameter; the numbers here are the ones the host uses.
- Accessibility: post `AccessibilityNotification.Announcement(message)` when a
  toast appears, always with high priority, an iOS choice: a toast comes with a
  press that takes the button or closes the sheet, and VoiceOver, moving to what is
  there now, cuts short a polite one ("You joi"). The web's
  one region is a polite `role="status"` named **"Messages"**, since the bell
  and the Notifications page already say "Notifications", and a browser lets it
  finish; label the host's container "Messages"; the toast
  itself is a container whose action and dismiss are reachable; it does not
  steal focus. While VoiceOver or keyboard focus is in it, its clock is held
  (`onHold`). When a toast goes with VoiceOver focus inside it (its action
  or close pressed, or taken down by the code that pushed it), post
  `AccessibilityNotification.LayoutChanged` so VoiceOver lands back on the
  screen (the web hands focus to `<main>`); with a sheet open, the sheet
  keeps it.

#### Sheet, ResponsiveSheet, Dialog, Modal → native presentations + `SheetScaffold`
The phone bottom sheet (D4b, D14), and the iPad centred dialog (spec §10.4).
- iOS idiom: present with `.sheet(isPresented:)` / `.sheet(item:)`; draw the
  anatomy with `SheetScaffold(title:, description:, leading: some View,
  toolbar: some View, page: AnyHashable?, showClose: true, closeLabel: "Close",
  closeDisabled: false) { body } footer: { actions }`.
  `DesignSystem/Overlays/SheetScaffold.swift`.
- `toolbar` (the web's `toolbar` of `Sheet.jsx`; Pick an emoji's search and
  groups) stands between the head and the body and does not scroll, 16 under
  the head and 12 above the body. Where the head scrolls with the body, so
  does it. A sheet with one never gets shorter while it is open, so a search
  stays where it is as its answers come and go. `page` says which page the
  body shows (a group, a typed word): another one starts at its top.
- Return in a sheet is the sheet's own (`.submitScope()` in `SheetScaffold`,
  as the web's `Sheet.jsx` stops a submit): SwiftUI hands a page's `onSubmit`
  to the sheets opened from inside it, so Return in one opened from New
  tracker went on to the next step instead.
- Presentation modifiers (phone): `.presentationDetents` sized to content
  (`.height(measured)` via `onGeometryChange`, plus `.large` when it still
  scrolls once it stands still),
  `.presentationDragIndicator(.visible)` (replaces the 40×5 grabber and adds
  drag-to-dismiss, which the web lacked), `.presentationCornerRadius(32)`,
  `.presentationBackground(Palette.surface)`, `.interactiveDismissDisabled(
  closeDisabled)`. iPad (`ResponsiveSheet`, `Dialog`): the same sheet becomes a
  centred form via `.presentationSizing(.form)` (iOS 18+), width about 520
  (`--dialog-max`), radius 26; no drag indicator.
- Anatomy: the head (margin-top 14 under the drag indicator on phone, 0 on
  iPad) is an `HStack(spacing: 12)` padded 0 6: the leading at its own size
  (D4b's 40pt RowIcon; 14's 36×54 cover), the titles filling the width,
  then a 44pt `fill` close button (`xmark` 18) named **"Close"**, reaching
  6pt into the head's trailing padding (the web's `margin-right: -6px`),
  inert while `closeDisabled` (e.g. a post on its way). Without a leading
  the items align to the top (`.top`) and the titles have 4pt above them:
  title display 26/30 at 800, −0.01em, description 14/20 at 500 `dim` 4
  below. With a leading (the web's `.withLeading`, `Sheet.module.css`) the
  items centre on each other (`.center`) and the titles have nothing
  above them: title 24/28, description 13/18 at 600 `dim` straight under
  it ("This week: 14.1 of 20 km"). The body scrolls (padding 16 at the sides inside a 16 inset; 24 on
  iPad), fading 24pt at its top or foot while more is hidden there
  (`.scrollEdges()` on the body's `ScrollView`, §6.5; web `7ad3c23`, which
  retired the report sheet's own fade and hairline, 13). The web's
  `scroll-padding-block: var(--s-2)` on the body is not ported:
  `.keepsTypingInView()` keeps the field typed in in view (the keyboard,
  below). The foot (16 above, `HStack(spacing: 8)`): secondary on the left at
  natural width, the primary `full` ("Cancel" + "Log 5.9 km"). Bottom padding
  max(28, safe area + 12).
- The keyboard, on an iPhone: the title stands still, the foot rides on the
  keyboard, and the field typed in is drawn in every frame. The system lays a
  sheet out twice for one keyboard, first at its old height inside the
  keyboard's animation, then at its new one, and what the first pass
  misplaces is seen travelling. So `SheetRoom` gives the first pass the
  height the second reaches; `.keepsTypingInView()` has the middle's clip,
  fade and scroll offset go with the keyboard, scrolling no further than
  shows the field (its caret, where it is taller than the room) and what is
  said to be wrong with it, under it; and an edge
  fade that is new waits until the keyboard has stopped
  (`.scrollEdges(after:)`). A sheet at the screen's full height says so with
  `.sheetFillsScreen()`. An iPad's dialog keeps the system's own motion. An
  iPhone window wide enough for the dialog asks for its content's height, as
  an iPad's does. `SheetRoomTests` holds it, with real keyboards.
- A foot `Close` beside the ×: a sheet's foot words are the web's, sheet
  by sheet. Where the web puts a secondary `Close` in the foot (at `7ad3c23`
  the log sheet's refusals, 11 §8.2; a library sheet's wait and gone
  states, 14 §9.2; the report sheet where reports aren't set up, the match
  sheet, the import sheet, the photo viewer), both stay: the × (`showClose` stays true) and
  the foot's `Close`, both named `Close` and both closing the sheet, as on
  the web, whose sheets all show the × (`showClose` defaults to true and
  none of them passes false). Two controls that do one thing under one
  name are consistent (WCAG 3.2.4), the foot's is the one under the
  thumb, and VoiceOver meets the × after the title and the foot's at the
  end. The foot's carries `.keyboardShortcut(.cancelAction)` and the ×
  then does not (Esc has one owner; with no foot `Close` or `Cancel`, the
  × carries it). Where the web chose other words so as not to say `Close`
  twice (the support sheet's `Done` and `Not now`, `SettingsRows.jsx`;
  24 §8.6), the port keeps them; a screen never renames a web `Close`.
- Behaviour: focus moves into the sheet (VoiceOver starts at the title:
  `@AccessibilityFocusState` on the title, or the screen passes the field to
  focus, the web's `initialFocus`, via `@FocusState`/`.defaultFocus`, which
  for a text field, on a touch screen with no hardware keyboard, only when a
  tap just opened that field, so the keyboard never rises on its own, §8.1);
  on close
  focus returns to the opener (native). A sheet opened as another closes hands
  focus back to the first sheet's opener (native behaviour is close enough; if
  VoiceOver lands nowhere, set accessibility focus on the opener in
  `onDismiss`). When the opener is no longer on the screen (Join became Log
  Run), the web gives focus to `<main id="main">` (`Sheet.jsx`) and the
  screen may move it on to what took the opener's place: on iOS the screen
  does that in `onDismiss`, else focuses its h1 (§8.1). Esc and Cancel: give
  the close/Cancel button `.keyboardShortcut(.cancelAction)`. Stacked
  sheets: the topmost owns Esc.
- **VoiceOver inside a sheet**: `.accessibilityFocused` moves it on a page, but
  never in a sheet, not even in a bare SwiftUI one of a text and a button (iOS
  27.2's simulator, heard on 28 December 2026; 00 C-300). So a sheet hands it on
  with `.takesVoiceOver(turn)` (`DesignSystem/Foundations/VoiceOverLanding.swift`): each
  time `turn` goes up, a view standing behind the element looks it up by its place
  among what VoiceOver reads, and posts UIKit's `layoutChanged` for it.
- A sheet that turns to another page of its own (a list to its editor and back)
  gives its title VoiceOver again: `SheetTitleFocus`, put in the environment by
  what holds the pages, whose `take()` `SheetScaffold` answers. A bare
  `ScreenChanged` lands on the sheet's grabber, over the title, as VoiceOver does
  in the simulator where a sheet opens on a phone (on an iPad it starts at the
  title). The sheets that run an Atmosphere Group use both (13 §6.10). The app's
  other sheets don't yet (../README.md, "Known and left").
- Motion: the system's presentation and dismissal (§5.5: the web's 420ms
  rise and 280ms sink on `--ease-settle`, solid, copy iOS's own); a sheet
  handing off to the next keeps one dimness (§5.5).
- The web's `inline` (a static picture for the gallery) is the gallery's
  business on iOS: previews render `SheetScaffold` directly.
- Accessibility: native modality (VoiceOver is confined to the sheet), title
  is a header; the sheet is labelled by its title.

#### Menu → `MoreMenu` (`Menu.jsx`)
A small menu behind a "more" button (Report, Block, Leave). D13, D15, DD5.
- Swift: a native `Menu` styled as an IconButton:
  `MoreMenu(label: String, icon: ConceptIcon = .dots, variant: .bare | .fill,
  items: [MenuItem])` with `MenuItem(title:, icon:, role: .destructive?,
  disabled:, separated: Bool, action:)`; `separated` inserts a `Divider()`
  (or a `Section`) before the item. `DesignSystem/Overlays/MoreMenu.swift`.
- Native `Menu` gives what the web built by hand: the menu-button semantics,
  arrow keys, typeahead, Esc, tap-outside, focus return, and placement that
  flips near the screen edge (fixing the web's known gaps: not portaled, no
  flip). Items: 15 at 600 with a leading icon in `ink3` (the system draws the
  menu; its look is the platform's, which is right). The web's menu is as
  wide as its longest item, 200 to 280px, and a longer item ("Take
  Strength: Bench off your profile") wraps; the native menu lays out its
  own items, so pass the full words and never shorten them.
- Label: the trigger's accessible name, e.g. **"More: mute or report"**, **"More:
  report or block Sam"**, **"More: block or report"**. Choosing an item runs
  after the menu closes (so a sheet it opens returns focus to the trigger).
- Also available on long-press of the same content: add `.contextMenu` with the
  same items on feed cards, tiles and rows (an iOS idiom the web cannot offer).
- Closing (web `ddecb23`, `Menu.jsx` `LEAVE_MS` 120): the web's popup now
  fades and lifts 4pt back over 120ms, inert and `aria-expanded` false from
  the first moment. The native `Menu` closes with its own animation and
  reports itself closed at once, so nothing is ported.

### 9.8 Charts

Plain numbers in; colours from the nearest label (environment). Every chart is
one accessibility element with a text alternative: pass `label`, or one is
composed from the data (TrackerKit `A11yText`, §13). Draw with SwiftUI shapes
(`Path`, `Canvas`, `RoundedRectangle`) for exact geometry rather than Swift
Charts (whose marks cannot do the dashed pending bar and soft stubs cleanly),
and attach `.accessibilityChartDescriptor` (an `AXChartDescriptorRepresentable`
built in `ChartAX.swift`) to MiniBars, MiniLine, TrendLine and HBar so
VoiceOver users get Audio Graphs. Tones: `tint` (on a tile), `solid` (on a
check-in card), `dark` (on the check-in page), `surface` (a page or panel).
`RouteLine` (below, `ddecb23`) is the one drawing here that is not a chart
of values: no descriptor, one image with its name.

#### MiniBars (`charts/MiniBars.jsx`)
A week of amounts as bars. D5 and DD3 "Run".
- Swift: `MiniBars(values: [Double?], labels: [String]? = nil, longLabels:
  [String]? = nil, todayIndex: Int? = nil, pending: Pending = .none
  (.none | .half | .amount(Double)), max: Double? = nil, height: 56, fill:
  Bool = false, tone: .tint | .solid | .dark, label: String? = nil, format:
  (Double) -> String)`. `DesignSystem/Charts/MiniBars.swift`.
- `todayIndex: nil` means the last index (`values.count − 1`), in every chart
  that takes it (MiniBars, MiniLine).
- Geometry: one equal column per value, 5 apart, bottom-aligned in `height`
  (BoardTile uses 72 in D5's wide Run row on a phone, 52 on iPad; a `bars`
  tile on a phone is always the wide row, never a half tile). A value
  bar: height `max(8, v/top × height)`, radius 6. An empty day (nil or ≤ 0): a
  4pt stub, radius 2 (never a gap). Today empty with `pending`: a dashed 1.5pt
  outline bar (`dashedOutline`, §3.5), radius 6, height half (`.half`) or `max(10, amount/top ×
  height)`. `top = max(max ?? 0, all values, pending amount, ε)`. Day letters
  under the bars (6 apart): 11/14 at 700, today's in the "now" colour.
- Colours: tint: bar `l.mark`, stub `l.soft`, letters `l.ink`, today `ink`;
  solid: bar `l.onSolid`, stub `onSolid @ 35%`, letters `l.onSolidDim`, today
  `l.onSolid`; dark: bar `l.bright`, stub `checkinTrack`, letters
  `checkinFaint`, today `checkinInk`. The pending outline uses the bar colour.
- Text alternative (default): each day "Monday 8" / "Monday nothing" /
  "Sunday not yet" (today empty with pending), joined with ", "; day names
  from `longLabels`, else `labels`, else "Day 1"…; a value is printed with
  `format` (default: the number as JS `String(v)` prints it, "8" not "8.0").
  In MiniBars a 0 is "nothing" (empty is nil **or ≤ 0**).

#### MiniLine (`charts/MiniLine.jsx`)
Ratings or scores as a line with dots. D2 card context, D5 and DD3 "Mood",
DD2 side panel.
- Swift: `MiniLine(values: [Double?], labels:, longLabels:, todayIndex:,
  min: 1, max: 5, pending: Bool, baseline: Double?, height: 64, tone: .tint |
  .solid | .dark, label:, format:)`. `DesignSystem/Charts/MiniLine.swift`.
- Geometry: x at the centre of each column (`(i + 0.5)/n`); y with a 12%
  padding top and bottom: `pad + (1 − t) × (100 − 2·pad)` in a 0…100 space,
  `t = (v − min)/(max − min)` clamped (0.5 when max == min). The line is a
  polyline per run of non-nil values (nil breaks it; a run of one value draws
  only its dot), stroke 3 (2.5 on solid and dark), round caps and joins,
  constant width (draw in view space, not a scaled path). Dots 9pt circles at
  each value; on solid/dark the last non-nil dot is 11pt in the "last" colour
  (on a tint it stays 9pt). The pending circle shows only when `pending` and
  today's value is nil (or `todayIndex` is past the end). `baseline`: a dashed 1.5pt line (dash 3, gap 5)
  across the plot at its y. Today pending: a 13pt dashed (1.5pt) hollow circle
  at today's x, at the baseline's y or the middle. Day letters 12/16 at 700.
  BoardTile height 56 (phone), 70 (iPad).
- Colours: tint: line and dots `l.mark`, hollow `l.tint`, pending `l.mark`,
  baseline `l.soft`, letters `l.ink`/today `ink`; solid: line `l.onSolid` at
  55% opacity, dots and last dot `l.onSolid`, pending `l.onSolid`, hollow
  clear, baseline `onSolid @ 35%`, letters `l.onSolidDim`/`l.onSolid`; dark:
  line and dots `l.bright`, last dot `checkinInk`, pending `iconDim`, hollow
  clear, baseline `checkinTrack`, letters `checkinFaint`/`checkinInk`.
- Text alternative: as MiniBars ("Monday 3, Tuesday 4, …, Sunday not yet"),
  except that only nil is "nothing": a 0 is a value here ("Monday 0").

#### DayBoxes (`charts/DayBoxes.jsx`)
A yes/no streak as day boxes. D5 "Meditate", DD3 "Stretch"; project steps with
`todo` (D5 "Kitchen reno").
- Swift: `DayBoxes(days: [DayBoxState], columns: 7, size: .sm | .md, tone:
  .tint | .solid, label: String? = nil, noun: String? = nil)`;
  `enum DayBoxState { case done, missed, pending, future, todo }` (an unknown
  state draws as future). `DesignSystem/Charts/DayBoxes.swift`.
- Geometry: a grid of `columns` equal columns, gap 5 (`sm` 4); boxes 16 high,
  radius 5 (`sm` 13, radius 4); 14 days wrap to two rows.
- States: done filled `l.mark`; missed a 2pt inner outline in the miss-line
  colour (mark 78% into the tint, §3.4; D5's weight, visible in dark); pending
  a 1.5pt dashed outline in `l.mark` (`dashedOutline`); future a 1.5pt `l.soft` outline at 60%
  opacity; todo filled `l.soft`. On a solid: done and the pending dash
  `l.onSolid`, todo and the future outline `onSolid @ 40%`, missed outline
  `onSolid @ 55%`.
- Text alternative: `"\(done) of \(days.count − future) \(noun) done"` (+ ",
  today not yet" when any box is pending); `noun` defaults to "steps" when any
  box is todo, else "days"; future boxes are not counted in the total. (On the
  web an unknown state string draws as future but *is* counted in the total;
  the Swift enum cannot hold one.)

#### Ring (`charts/Ring.jsx`)
A daily count against its target, "5/8". D5 and DD3 "Water".
- Swift: `Ring(value: Double, max: Double, size: 84, centre: AnyView? = nil,
  label: String? = nil, unit: String? = nil)`. `DesignSystem/Charts/Ring.swift`.
- Geometry: drawn on an 80-unit box scaled to `size` (80 on a phone tile, 84
  on iPad): radius 33, stroke 8; the track a full `l.soft` circle; the arc
  `l.mark`, round cap, from 12 o'clock clockwise
  (`Circle().trim(from: 0, to: frac).stroke(…).rotationEffect(.degrees(-90))`);
  no arc at 0; a full circle at ≥ 1; `frac = max > 0 ? clamp(value/max, 0, 1) :
  0`. Centre: "5" display 22 at 800 `ink` with "/8" at 14 in `l.ink`.
- Text alternative: "5 of 8 today" (with a unit: "5 of 8 glasses today").
  The centre and the composed text print the numbers in the reader's signs, with
  up to six places and no zeros at the end ("5"; "2.5", "2,5" in German):
  `formatFixed(n, 6, trim)`.
  BoardTile passes its own `label` (from the tile model), so the composed form
  is only a fallback.

#### TrendLine (`charts/TrendLine.jsx`)
A measurement as one plain line, no dots. DD3 "Weight".
- Swift: `TrendLine(values: [Double?], min: Double? = nil, max: Double? = nil,
  height: 34, tone: .tint | .solid | .surface, label:, format:)`.
  `DesignSystem/Charts/TrendLine.swift`.
- Geometry: nils skipped (the line joins across them); x by the value's
  **original index** over the whole array, `x = i / max(1, values.count − 1)`,
  so leading or trailing nils leave their slots empty; `lo`/`hi` default to
  the non-nil values' min and max; y with a 10% pad (`pad + (1 − (v − lo)/(hi −
  lo)) × (100 − 2·pad)`, 50 when flat); stroke 2.5, round caps and joins; no
  line with fewer than two points. Colour: `l.mark` (tint and surface; on a
  page it is the 3:1 mark), `l.onSolid` on a solid.
- Text alternative: "From 72.0 to 71.4" (formatted first and last) or "No
  entries yet".

#### MonthGrid (`charts/MonthGrid.jsx`)
A month as a calendar. D6, the DD3 inspector.
- Swift: `MonthGrid(days: Int = 30, startWeekday: Int = 0 /* Monday */, done:
  Set<Int>, today: Int? /* nil: month wholly past; 0: wholly ahead */,
  weekdays: [String]? = nil, size: .md | .sm, label: String? = nil, monthName:
  String? = nil)`. `DesignSystem/Charts/MonthGrid.swift`.
- Geometry: 7 equal columns, gap 6 (`sm` 5); optional weekday letters 16 high
  in `dim`; leading blanks for the first weekday; day cells 30 high radius 9
  (`sm` 26, radius 8), day numbers 12 (`sm` 11) at 700 centred.
- States: done `l.solid` with `l.onSolid` number and `solidRing`; today-and-done
  the same fill and number with a 2pt `surface` gap and a 2pt `ink` outer ring
  instead of the `solidRing` (the web's box-shadow replaces it); past
  (no entry) `sunken` with `dim`; today (no entry) a 2pt `ink` inner ring,
  `ink` number; future a 1.5pt `rule` inner outline, `faint` number.
- Text alternative, exactly as the web composes it: **"October: entries on
  the 2nd, 4th, 7th. Today is the 18th"** (days joined with ", ", no "and";
  ordinals 1st, 2nd, 3rd, 4th…, with 11th, 12th, 13th), or **"October: no
  entries yet"**; the "October: " prefix only when a month name is given, and
  ". Today is the …" only when today is in the month (`today > 0`).

#### HBar (`charts/HBar.jsx`)
A distribution in horizontal bars. D5 "Reading" (stacked), time by category
and choice distributions (rows).
- Swift: `HBar(segments: [HBarSegment(title:, value:, display:)], layout:
  .stacked | .rows, total: Double? = nil, tone: .tint | .surface, label:
  String?)`. `DesignSystem/Charts/HBar.swift`.
- Stacked: one 12pt bar, radius 6, clipped; segments proportional to value
  (min 4pt each), 2pt gaps, shades cycling `l.mark` (`l.solid` on a surface),
  `l.mid`, `l.soft`. Text alternative: "Fiction 58%, Non-fiction 30%, Articles
  12%" (`share = sum > 0 ? jsRound(value / sum × 100) : 0`, `sum` = `total`
  or the sum of the values; the shares need not add to 100). A segment of 0
  still draws its 4pt minimum.
- Rows: a `Grid` with three columns (name, bar, value) so names and bars line
  up; row gap 10, column gap 12; name 14/20 at 700, value 14/20 at 800
  right-aligned (`display` or the value); the bar a 10pt track (`l.soft`;
  surface: `fill`), radius 5, fill `l.mark` (surface: `l.solid` with
  `solidRing`) at `value / largest`, min 4pt when > 0. On a tint the words are
  `l.inkDeep`. Rows are real text (one element per row: "Reading, 2h 25m");
  the bars are hidden.

#### RouteLine (`charts/RouteLine.jsx`) → `RouteLine`
A workout's route as one line in its label's colour, a ring where it starts
and a dot where it ends, with **no map under it** (D-28 decision 3, P8.6;
web `ddecb23`; no artboard: spec §6 "Routes"): no tiles, no streets, no
MapKit, no Swift Charts basemap, nothing fetched (C-198). It draws the
geometry it is given and knows nothing of polylines or places: 12's
`RouteFigureView` decodes the stored polyline and projects it with 09's
`WorkoutRoute.projectRoute` (web `route.projectRoute`; equirectangular,
aspect kept, north up) into a
viewBox per size (`.sm` 64×48 pad 5, `.md` 160×100 pad 7, `.lg` 320×180
pad 10, 12's boxes), and which route a viewer may see is the caller's (08's
`FieldPrivacy.routeOf(_:)` for the owner, `broadcastRoute` for anyone
else; web `fieldPrivacy.routeOf`).
- Swift: `RouteLine(points: [CGPoint], start: CGPoint?, end: CGPoint?,
  viewBox: CGSize, label: String?, size: .sm | .md | .lg = .md, tone: .tint
  | .surface | .solid = .surface, align: .center | .end = .center, color:
  TrackerLabel? = nil)`. `start`, `end` and `viewBox` (the projection's
  `width` × `height`, never its `box`) are 09's `WorkoutRoute.projectRoute`
  result (09 3.2's `RouteProjection`) in viewBox units, y down; `points`
  are its `points` (C-188, taken by 09: the pairs its `d` prints, in
  order, each rounded to the projection's places, a point equal to the
  last one written left out; 09 5.1.9's vectors), each
  `RouteProjection.Point` mapped one to one to a `CGPoint(x:y:)`. The web
  passes them as an SVG path string (`d`), which Swift never parses; `d`
  stays in `RouteProjection` for 09's parity tests only.
  `DesignSystem/Charts/RouteLine.swift`, its path the
  `RoutePath: Shape` 23 §6.19 sets out; the fit and the marks are TrackerKit
  `RouteLineLayout` (§13).
- Box: `.sm` a fixed 64×48 (`flex: none`; the width is the height × 4/3: a
  History row's, a sheet's or the summary's thumbnail); `.md` the full
  width × 88 (a tile, a feed card); `.lg` the full width × 180 (a tracker's
  page). The heights do not scale with Dynamic Type (a drawing, as the
  charts' are).
- Fit: the viewBox is fitted into the box keeping its aspect, never
  squashed (the web's `preserveAspectRatio` "meet"): `s = min(boxW /
  viewBox.width, boxH / viewBox.height)`, centred vertically, centred
  horizontally (`align: .center`, `xMidYMid`) or against the trailing edge
  (`align: .end`, `xMaxYMid`: the check-in summary's thumbnail, for which
  12 projects into a viewBox only as wide as the drawing). Nothing is
  clipped: a mark at the edge may reach past the box (the web's
  `overflow: visible`), so never `.clipped()` the view.
- Line: the points as one open path, no fill, `StrokeStyle(lineWidth: w,
  lineCap: .round, lineJoin: .round)`, `w` 2 (`.sm`), 2.5 (`.md`) or 3
  (`.lg`) points **at every scale** (the web's `vector-effect:
  non-scaling-stroke`): build the path in the view's own points, never
  scale a path in viewBox units (23 §6.19). Fewer than two points draws no
  line.
- Marks, which differ by shape and never by colour: `r` is 3 (`.sm`), 4
  (`.md`) or 5.5 (`.lg`) in viewBox units, so `r × s` points on screen.
  Drawn after the line, in this order: the **end** a filled dot of radius
  `0.8 r`; the **start** a ring of radius `r` filled with the hole colour,
  stroked `w` in the line's colour (non-scaling); when the two meet (a loop
  kept whole: `together`, the start and end less than `2 r` apart in
  viewBox units, `RouteLineLayout.together`), the end dot is drawn instead
  **inside the ring**, at the start's centre, radius `0.4 r`, after the
  ring, so both still show. No start or no end: that mark is left out.
- Colours (`.trackerLabel(color)` on the root; `nil` inherits): `.tint` (on
  a tile's tint) line and marks `l.mark`, the ring's hole `l.tint`;
  `.surface` (a page, a panel, a card) line and marks `l.mark` (3:1 on
  `page`, `surface` and `canvas` in both themes, §3.7), the hole the
  environment's `routeHole` (`page` by default; 12 sets `canvas` on the
  iPad tracker page's head route and its History rows' thumbnails, the
  web's `Tracker.module.css` from 1000px, and `sunken` in the import
  sheet's list, and FeedCard's
  `media` sets `surface`, below; C-192); `.solid` line and marks
  `l.onSolid`, the hole `l.solid`.
- Accessibility: one image (`.accessibilityElement(children: .ignore)`,
  `.accessibilityAddTraits(.isImage)`) named **`label`**, else
  **"Route"**: 09's `Workout.routeLabel(_:day:distance:)` (web
  `workout.routeLabel`), "Route of the run on Saturday,
  10.2 km", "Route of the ride today, 24.3 km" (the gallery's), "Route of
  the run today" (the summary's, no distance). No chart descriptor and no
  value; not interactive (on a tile, the tile's own link covers it).
- iPad: the same three sizes; `.md` and `.lg` take the width they are
  given (a tile's, the tracker page's body), so only the fit's scale and
  offset change.
- Motion: none.

Vectors (node, `scratch/routeline.mjs`: the gallery's LOOP, a made-up oval
cut at both ends, encoded and decoded, projected with `route.js` at
`ddecb23`; the fit is the SVG meet rule written out, which the browser
applies and the web does not code):
- `together` on the LOOP: `.sm` start (59, 13.8), end (52.4, 28.4), 16.022
  apart against `2r` 6 → false; `.md` (143.1, 26.2) and (127.7, 60.2),
  37.325 against 8 → false; `.lg` (277.5, 45.7) and (248.8, 108.9), 69.411
  against 11 → false. A closed square at `.md` (start and end both (37, 93))
  → true, the end dot radius 1.6. Edges at `r` 4: 7.9 apart → true, 8 →
  false; at `r` 3: 5.9 → true, 6 → false; at `r` 5.5, (0, 0) and (6.6, 6.6)
  (9.33 apart) → true, dot radius 2.2.
- Fit (`s`, `tx`, `ty`): 64×48 in a 64×48 box → 1, 0, 0; 160×100 in 150×88
  centred → 0.88, 4.6, 0 (the ring's `r` 4 is 3.52pt); 160×100 in 300×88 →
  0.88, 79.6, 0; 160×100 in 100×88 → 0.625, 0, 12.75; 320×180 in 358×180 →
  1, 19, 0; 320×180 in 300×180 → 0.9375, 0, 5.625; `align: .end` 141×100
  (the LOOP's `.md` re-projected, 12) in 300×88 → 0.88, 175.92, 0; 10×48 (a
  north-south line's `.sm` re-projected) in 64×48 → 1, 54, 0.

#### ProgressBar (`ProgressBar.jsx`)
A linear bar toward a goal. D6 hero, DD3 inspector, D16 level; the `tint`
tone (P8.2) has no artboard.
- Swift: `ProgressBar(value: Double, max: Double = 1, tone: .label | .ink |
  .onSolid | .tint, size: .md | .sm, label: String? = nil, valueText:
  String? = nil, mark: Double? = nil)`. `DesignSystem/Charts/ProgressBar.swift`.
- Geometry: a capsule 10 high (`sm` 8), fill clamped 0 to 100%
  (`ProgressBarGeometry.fill(value:max:)`, §13: 0 when `max` is 0 or
  less). `label`: track
  `l.tint`, fill `l.solid` with `solidRing`; `ink` (the level bar): track
  `lineStrong`, fill `ink`; `onSolid`: track `onSolid @ 25%`, fill `l.onSolid`;
  `tint` (web `ddecb23`: a bar on a Tile, whose background is the tint the
  `label` track would vanish into; a metric's at-least target, 12's
  `MetricTilesView`): track `l.soft`, fill `l.mark`, no ring.
- Mark (web `7ad3c23`, #177, D-30): a share of the bar (0 to 1) where a
  tick stands: where the pace line toward a goal's date is today. 12 passes
  it on a tracker's head (SolidHero's `progress.mark`, §9.6) and on the
  inspector's figure (the `.label` tone). It is decorative: the words
  beside the bar say it. Read through `ProgressBarGeometry.mark(_:)` (§13):
  nil unless finite, else clamped to 0…1. With a mark the bar sits in a
  `ZStack(alignment: .leading)` (the web's `.marked` wrapper, which takes
  the caller's class so the tick is not clipped by the track) with the
  tick over it: a 2pt-wide `RoundedRectangle(cornerRadius: 1)` reaching
  4pt past the bar's top and bottom (18pt tall at `.md`, 16pt at `.sm`),
  its centre at `mark × width` (`.offset(x: mark × width − 1)`), filled in
  the tick colour, over a `RoundedRectangle(cornerRadius: 2.5)` 1.5pt
  larger on every side in the ring colour (the web's `box-shadow: 0 0 0
  1.5px`). Tick on ring, by tone: `.label` and `.ink` `ink` on `page`;
  `.onSolid` `l.onSolid` on `l.solid`; `.tint` `l.inkDeep` on `l.tint`
  (each pair already asserted in §3.7). The tick moves to a new place at
  once (the web gives it no transition, §5.5) and is hidden from
  VoiceOver; a bar with a `label` keeps its element, label and value.
- Motion (web `ddecb23`): a new value moves the fill to it over 300ms on
  `--ease-settle` (`.animation(.timingCurve(0.32, 0.72, 0, 1, duration:
  0.30), value: fraction)` on the fill), never on the first draw, and not
  at all under reduce motion (`nil`), §5.5.
- Accessibility: with `label`, an element with that label and the value
  ("14.1 of 20 km"); without, hidden (the figures are printed beside it, as
  a metric tile's are).

### 9.9 Trackers and data

#### Tile, TileSession, TileQuote (`Tile.jsx`)
A board tile on the label's tint, drawn to fit what it tracks. D5, DD3, D15.
- Swift: `Tile(color:, emoji: String?, title:, titleSize: .md | .lg = .md,
  offProfile: Bool = false, offProfileText:
  ", off your profile", meta: String?, more: MoreMenu?, value: String?,
  valuePending: Bool = false, unit: String?,
  valueSize: .xl | .lg | .md | .sm, note: String?, noteLines: Int?,
  byline: String?, caption: String?, action:
  TileAction?, target: ActionTarget?, linkLabel: String?, selected: Bool =
  false, pressed: Bool? = nil, noteSpoken: String? = nil,
  size: .md | .lg | .auto, span: 1 | 2, layout: .column | .row) {
  chart }`; `TileAction(label:, icon:, text:, pressed: Bool?, held: Bool = false,
  busy: Bool = false, run:)` (the web's `action.disabled` is `held`);
  `TileSession(when:, rows: [String])`; `TileQuote(text:, when:)`.
  `DesignSystem/Data/Tile.swift`, `TileSession.swift`, `TileQuote.swift`.
- Geometry: `l.tint`, `ink` text. iPad: radius 24, padding 16/18, min height
  140 (`lg` 164, `auto` none). Phone: radius 26; a half tile (span 1, column
  layout) pads 14/16 while a span-2 or row tile keeps 16/18; a column tile at
  `md` is min 150 high (a row tile at `md` stays 140). `layout: .row` (D5's
  wide Run): words on the left
  (head, then figure and note at the foot), the chart filling the right,
  aligned to the bottom, 12 apart. Head: the title 15 at 800 on 17pt lines
  (wraps; 1.5 of padding above and below, so one line stands as a 20pt row's
  does; web spec §10.60), an
  eye-slash 14pt in `l.ink` when off the profile; `meta` at the right 13/18 at
  700 `l.ink`, max 60% ("Average 3.3 · not rated today", "2 of 3 this week",
  "-0.6 kg this month"). Figure 2 below (only when `value` is non-empty): the
  number display 800, `xl` 44/44 and `md` 34/36 at −0.02em, `lg` 38/40 and
  `sm` 28/32 (4 below) at tracking 0; the unit
  14/20 at 700 `l.inkDeep` ("/ 20 km", "of 20 km", "day streak"), 4 apart,
  baseline-aligned, wrapping. `valuePending` (web `ddecb23`: a metric tile
  whose figure waits, 12's `MetricTilesView`; on the web the caller passes
  a `Skeleton` as the value; C-189) draws in the figure's place an
  88pt-wide `SkeletonBlock` as tall as the value line less 8 (36 at
  `.xl`, 32 `.lg`, 28 `.md`, 24 `.sm`), 4 above and below, so the line
  keeps its height and nothing moves when the figure lands; no unit beside
  it; the title and the note stay. Note 13/18 at 600 `l.inkDeep`, 4 below ("5.9 to
  go tonight"). Foot at the bottom (8 above): the chart, and the action beside
  it when there is one (12 apart, the chart taking the rest). Caption 12/16 at
  700 `l.ink`, 6 below ("Next: splashback"). The row layout draws no caption,
  and puts the action (if any) under the chart on the right.
- Someone else's tracker (web `e49254e4`, web spec §10.46; Discover and a
  profile's Trackers, 13 §2.10 and §5.6; the web's `icon`, `control`,
  `titleSize` and `byline`). `emoji`: the tracker's emoji (D-37) leads the
  tile on a chip 40 square, radius 12 (`Radius.segment`), `surface`, the
  emoji at 22 and not growing with the text size, as the chip keeps its 40;
  it hides itself from VoiceOver (`EmojiView`), as on a check-in's card. 10
  under it, the head. `more` stands at the end of the chip's row, level with
  the chip: its 44pt face in a frame 40 high, so the row is no taller for
  it, and 14 past the words' edge into the tile's padding, so its dots end
  on that edge; `l.ink`. With no emoji, or in the row layout, the dots end
  the name's line as before (a head 44 high). `titleSize: .lg`: the name in
  the display face at 19/24 at 800 (`TypeRole.section`), two lines at most,
  and all it needs at the accessibility sizes, where none of a name is cut
  (as a tracker's row, `TrackerRow`); `.md` is the 15/20 it was. `note`
  with no figure stands 4 under the name: on Discover the kind of tracker
  ("An amount"), one line. `byline`: whose it is
  ("@jonasberg.bsky.social"), one line 13/18 at 700 `l.ink`, 8 above, held
  at the tile's foot over the action, so it and the action line up across a
  row of tiles whatever is over them; not drawn in the row layout; read
  after the note. A phone's half tile with a figure and its note is 160
  high (14 round it; 40, 10 and 24; 4 and 32; 4 and 18), 212 with a worded
  action (8 and 44); 164 and 216 on an iPad. Discover's, with its kind, its
  byline and its action, is 202 (14 round it; 40, 10 and 24; 4 and 18; 8
  and 18; 8 and 44), 206 on an iPad.
- Action: one round 44pt `surface` button above the tile's own hit area,
  `l.ink` icon ("+" for a counter, named "Add 1 to Water"), or worded (wraps
  inside the tile, never overflowing: D15 "Track this too"); pressed: `l.solid`
  with `l.onSolid` and `solidRing`. Held (`held`, the web's `disabled`, as
  Button's secondary): its words and icon `dim`, no ring, the surface kept;
  it stays a button, and a press still runs `run` so the screen can say why
  (put the reason in `label` too). Busy (`busy`): the icon and words hide at
  opacity 0, keeping the button's size, under a centred spinner
  (`ProgressView().tint(l.ink)`; the web's 22pt arc turning in 0.8s, still
  under reduced motion), presses ignored. A toggle action turning done
  (`pressed` false → true while drawn) pops once as its check draws in
  (`.justDone(pressed)`, §5.5; web `ddecb23`, `Tile.jsx` over
  `useJustDone`); a tile drawn already done never moves.
- States: static; linked/selectable (pressed/hover: tint 92% + mark, §3.4);
  `selected` (the tile in the iPad inspector): a 2pt `canvas` gap then a 2pt
  `ink` outer ring, and `.isSelected`. **Static** (no `target` and no
  `action`; web `ddecb23`): a figure to read with no control in it, no
  hover, no press state: a tracker's metric tiles (P8.2, 12's
  `MetricTilesView`), each its title, figure, note and, toward an at-least
  target, a `ProgressBar(tone: .tint)` as its chart.
- Accessibility: with a target the **whole tile** is one button/link whose
  label is `linkLabel ?? title`: BoardTile names it by the tracker, **"Run"**
  on a phone (no `linkLabel`) and **"Run. Show in the panel"** on iPad
  (`screens/trackers/BoardTile.jsx` at `71efad6`; it was the model's summary
  before, which read the figures twice). The figures are the tile's own
  words and the chart's text, read once as the element's value (meta,
  figure and unit, note, caption, the chart's text). The action stays a
  separate element: a held one keeps its name with its reason; a busy one
  keeps its name and ignores presses (the web marks it `aria-busy`; iOS has
  no busy trait, and the tile adds no words of its own). A static tile is
  one element with no trait, label the title and value its figures in the
  same order (a metric tile: "This week’s distance", "42.3 km, At least 60
  km"; its bar is hidden); a pending figure reads nothing, the `Loading`
  region round the board saying it is loading (12). `offProfile`
  appends ", off your profile". iOS idiom:
  `.contextMenu` on a tile (Log, Open, Edit) and `.hoverEffect(.lift)` on
  iPad.
- A tile that is itself on or off (the landing's Run and Stretch, 11
  §10.1a; 00, C-310): `pressed` non-nil adds `.isToggle` to the whole-tile
  button and, true, `.isSelected`, with no ring (the ring is `selected`'s).
  `noteSpoken` is what VoiceOver reads in the note's place when the note
  is a running clock (`Running for 12 minutes 4 seconds` for `Running ·
  12:04`); a tile with one draws its note in tabular figures and carries
  `.updatesFrequently`. The figure has `.contentTransition(.numericText())`,
  so a caller that changes it inside an animation sees it roll, and one
  that doesn't sees no change.

**Tile kinds** (`utils/boardTiles.js#tileModel` returns a `kind`; the board
screen maps it to the chart, `BoardTile.jsx`). The board port file builds the
model; the design system must support each drawing:

| Kind | Chart | What it tracks (example) | Phone | iPad |
|---|---|---|---|---|
| `bars` | `MiniBars` (day letters on phone only) | a weekly amount: Run "14.1" "/ 20 km", note "5.9 to go tonight"; also a counter with no daily pace (then with the "+" action) | wide row tile, `span 2`, `layout .row`, `valueSize .xl`, bars height 72 | column tile, height 52 bars |
| `ring` | `Ring` (80 / 84) + a "+" action | a daily count: Water "5/8" | half tile | tile |
| `boxes` | `DayBoxes` (`sm` / `md`) | a yes/no streak: Meditate "13" "days", Stretch "5" "day streak" (`valueSize .lg`) | half tile | tile |
| `steps` | `DayBoxes` with `todo`, noun "steps", the model's `columns`, always `sm` | a project: Kitchen reno "5 of 9", caption "Next: splashback" | half tile | tile |
| `line` | `MiniLine` (56 / 70) with baseline | a rating: Mood, meta "Average 3.3 · not rated today" | wide (`span 2`, `size .auto`) | tile |
| `trend` | `TrendLine` | a measurement: Weight "71.4" "kg", meta "-0.6 kg this month" | half tile | tile |
| `split` | `HBar` stacked | time or choices by category: Reading "4h 10m" | half tile | tile |
| `session` | `TileSession`; with `chart.route` (a workout with routes on, P8.6, `ddecb23`) its newest route in its place, 12's `RouteFigureView(size: .md, tone: .tint)` over `RouteLine` | a form (dataset): "Thursday", "Squat 5×5 · 80 kg"; a workout's route "Route of the run on Saturday, 10.2 km" | half tile (a compact one draws no chart, so no route) | tile |
| `quote` | `TileQuote` | a list/journal: Garden log "“Garlic in, bed three…”" "Thursday" | half tile | tile |
| `text` | none | anything else (value and note only), e.g. "No steps yet" | half tile | tile |

How BoardTile maps the model (`screens/trackers/BoardTile.jsx`): every iPad
tile is `size .lg` (min 164) and `span 1`; on a phone `bars` and `line` are
wide (`span 2`), `bars` as the row layout at `size .md`, `line` as a column
at `size .auto`, everything else a half tile at `size .md`. A half tile on a
phone shows **no meta at all** (a wide phone tile shows `meta`, iPad
`metaShort ?? meta`); when the model has a `compact` form, a half tile shows
its value, unit and caption and **draws no chart**. The note is `note` on a
phone and `deskNote ?? note` on iPad. `valueSize`: `.xl` for the phone row,
`.lg` for `boxes`, `.sm` when the value is longer than six characters, else
`.md`. The "+" action exists only for a counter tracker that is not connected,
in the current week and not archived; it is named "Add 1 to Water" (`Add
<step> to <name>`). The tile's link is named by the tracker alone ("Run";
iPad "Run. Show in the panel"), no longer by the model's summary (Tile
accessibility above).

- TileSession: "when" 12/16 at 700 `l.ink`, then rows 6 apart: min 30, padding
  5/10, radius 10, `surface @ 65%` on the tint (§3.4), 13/18 at 700.
- TileQuote: the note in curly quotes, 14/20 at 600 `l.inkDeep`, at most 3
  lines (`.lineLimit(3)`), then "when" 12/16 at 700 `l.ink`; a figure with a
  caption semantically: one element "“Garlic in, bed three.” Thursday".

#### Ledger (`Ledger.jsx`)
The week as a table, one row per tracker grouped by check-in. DD1 "This
week".
- Swift: `Ledger(caption:, days: [LedgerDay(short:, long:, isToday:)],
  summaryLabel: "This week", groups: [LedgerGroup(id:, title:, rows:
  [LedgerRow(id:, name:, color:, offProfile:, target: ActionTarget?, cells:
  [LedgerCell], summary:)])], footnote: String?, footnoteKind: .offProfile |
  .public | .space, minWidth: 620, nameWidth: 132, summaryWidth: 118, words:
  LedgerWords = .default)`; `enum LedgerCell { case value(String, sr:
  String?), done(sr:), note(sr:), nothing(sr:), pending(sr:), partial(String,
  sr:), future(sr:) }`. `DesignSystem/Data/Ledger.swift`.
- Geometry: a SwiftUI `Grid` (columns: name 132, one equal column per day,
  summary 118) with 6pt horizontal and 5pt vertical spacing, min width 620; on
  a phone (or a narrow iPad column) it scrolls sideways inside a horizontal
  `ScrollView` (`.scrollBounceBehavior(.basedOnSize)`), extending 6pt past the
  card padding, each side fading 24pt while more of the week is hidden
  there (`.scrollEdges(.horizontal)`, §6.5; web `7ad3c23`,
  `watchScrollEdges(scroller, 'x')`). Day heads 12/16 at 700 `dim`, centred, no wrap; today's at 800
  `ink` ("Today"). Summary head right-aligned with 10 leading. Group title
  rows 13/18 at 700 `dim`, padding 12/4/2. Row heads: a 10pt `l.solid` dot with
  `solidRing`, the name 15/20 at 700 (truncating), an eye-slash 14pt `dim` when
  off the profile; with a target the name is a link whose hit area fills the
  37pt row pitch (the web's deliberate exception, owner 2026-10-20; on iOS
  per 00 §8 I-30: at its default the rows grow to a 44pt pitch, 12pt
  between cells). Cells 32 high, radius 10, centred, 13pt at 800, no wrap.
  Summary 13/18 at 700 `ink3`, right-aligned, padding-left 10. Footnote: a
  `PrivacyNote` of `footnoteKind` 10 below ("Mood is off your profile. The rest
  is public. Dashed days are still to come tonight.").
- Cells: `value` `l.tint` with `l.ink` text ("8", "71.8", "40m"); `done`
  `l.tint` with a 15pt `l.mark` check; `note` `l.tint` with a 15pt `noteDoc` in
  `l.ink`; `nothing` a 1.5pt `rule` inner outline (empty); `pending` a 1.5pt dashed
  `lineDash` outline (still to come tonight); `partial` a 1.5pt dashed `l.mark`
  border with today's value so far in `l.ink`; `future` blank.
- Hidden words (defaults, `LedgerWords`): **"Nothing"**, **"Done"**, **"A
  note"**, **"Still to come tonight"**, **", so far"** (after a partial value),
  **"Not yet"** (future), **", off your profile"** (after a name). A cell's
  `sr` overrides. A figure or a name with words after it reads as one run,
  no space before the comma: **"5, so far"**, **"Mood, off your profile"**
  (`Ledger.jsx#Spoken` since `71efad6`; the composed Swift strings already
  read so).
- Accessibility (no table semantics in SwiftUI): each data row is one element
  labelled "Water" (+ ", off your profile"), with the value composed from the
  cells and summary: "Monday 8, Tuesday 7, …, Today 5, so far. This week: 4
  days at 8"; group titles are headers; the day heads are hidden (their long
  names are in each row's value); the caption is the container's label. Add a
  custom rotor per day if testing shows row-by-row reading is not enough.

#### TrackerRow (`TrackerRow.jsx`)
A tracker with its one-tap action on the right, and its metrics under it.
D4 (the metric lines have no artboard, P8.2).
- Swift: `TrackerRow(color:, emoji: String (or icon: ConceptIcon, or mark:
  LeadMark), name:, subtitle: String?,
  target: ActionTarget?, action: TrackerRowAction?, details:
  TrackerRowDetails? = nil)` with
  `TrackerRowAction(label: String?, text: String?, icon: ConceptIcon?, kind:
  .tint | .toggle | .solid, pressed: Bool?, wide: Bool, target:
  ActionTarget, sameAsRow: Bool = false)` (`sameAsRow`: the web's
  `action.href === href`) and `TrackerRowDetails(lines:
  [TrackerRowDetails.Line(id:, label:, text:, target: String?)], more:
  String?)` (TrackerKit, §13; web `ddecb23`, `details`).
  `DesignSystem/Data/TrackerRow.swift`.
- Geometry: min 58, padding 7/6, gap 12, a hairline under each row but the
  last. Icon tile 36, radius 11, `l.tint` under the tracker's emoji (a 20pt
  mark, so the emoji at 22; a line icon in `l.ink`), no ring (D-37; it was
  `l.solid` with an `l.onSolid` glyph and `solidRing`). Name 16/22 at 700, subtitle 13/18 at 500 `dim`, each up to two
  lines before a tail ellipsis (`.lineLimit(2)`, a long word breaking
  anywhere; was one line before `71efad6`, spec §8's reflow rule), the row
  growing past 58 when they wrap: "5 of 8 glasses", "5-day streak", "Not
  rated yet · off your profile", "14.1 of 20 km this week", "Last note
  Thursday", "1h 06m today". The open target (icon, name, subtitle) is
  separate from the action.
- Action: 64×44, radius 22, 15 at 800, gap 6. `tint`: `l.tint` with `l.ink`
  ("Log", "Rate", "Note", or a "+" icon named "Add a glass of water");
  `toggle`: clear with a 2pt `lineField` ring and a `dim` check (not done),
  `l.tint` with an `l.mark` check (done, `pressed`); `solid`: `l.solid` with
  `l.onSolid` and `solidRing` ("Stop" while a clock runs). `wide`: min 76,
  padding 0 14, for a word with an icon ("▸ Start"). Pressed state for `tint`:
  tint 85% + mark. A button action turning done (`pressed` false → true
  while drawn; never a link action, never `sameAsRow`) pops once as its
  check draws in from the left (`.justDone(pressed)`, §5.5; web `ddecb23`).
- **Metric lines** (`details`, web `ddecb23`, P8.2, D-26 B; no artboard):
  small read-only lines under the row, a tracker's metrics as 05's
  `boardTiles.metricLines` gives them and 12's rows pass them (at most
  three, then `more`, "and 2 more"; `more` is drawn only under lines). Left
  out, or with no lines, the row is exactly the one-line row. Layout: the
  row becomes a `VStack(alignment: .leading, spacing: 8)` of the usual
  `HStack` (open target and action) and the lines (the web's wrapped row:
  its 12 gap less the lines' −4 top margin), the lines indented 48 (the
  36 icon and the 12 gap, so they start under the name), 2 extra below
  them before the row's own 7; a `VStack(spacing: 1)`. Each line 13/18
  (caption): the label `dim` at 500, a space, the figure `ink2` at 700, and
  when there is a target ` · {target}` `dim` at 500; `more` its own line,
  `dim` at 500. The figure never splits from its unit (its spaces drawn as
  no-break spaces, U+00A0, the web's `white-space: nowrap`), and a line too
  long for its width breaks **before** ` · {target}`, never inside it
  (`ViewThatFits(in: .horizontal)` over the line in one run, fixed
  horizontally, and the same two parts stacked, the target's leading space
  dropped: "· at least 60 km"); a label breaks anywhere. Gallery data
  (`21-Tiles#MetricRows`): Run "14.1 of 20 km this week", lines "This month
  47.6 km", "Longest day 12.1 km · at least 10 km"; Ride "2 sessions this
  week", lines "This week’s distance 41.3 km · at least 60 km", "Longest
  ride 52.4 km", "Speed 24.6 km/h · at least 25 km/h", "and 2 more".
- Accessibility: two elements: the row (button/link "Water, 5 of 8 glasses")
  and the action ("Add a glass of water"; a toggle has `.isToggle` and
  `.isSelected` when done, under one name such as "Stretch done today"). An
  action whose target is the row's own (a project's "Open") is a second way
  in for a pointer only: `.accessibilityHidden(true)` and
  `.focusable(false)`, so the row is one stop. **The metric lines** add no
  element and no focus stop: on the web they are a plain list outside the
  link, and natively they join the row's open element, read after the
  subtitle, each line with ", " in place of " · " and `more` last
  (`trackerRowSpokenName`, §13; 12 §2.8): "Run, 14.1 of 20 km this week,
  This month 47.6 km, Longest day 12.1 km, at least 10 km". The lines are
  `.accessibilityHidden(true)` themselves, and a tap on them runs the row's
  target, as a tap on the name does (`.contentShape(Rectangle())` and
  `.onTapGesture`; the web's `openFromLines`); a row with no target reads
  them in its one static element and does nothing on a tap. The web's
  modifier keys (a Cmd-click opening a new tab) and its text-selection
  guard have no counterpart (a `Text` is not selectable here). iOS idioms: in a `List`, `.swipeActions(edge:
  .trailing)` offering the same one-tap action and "Log a past day" (the log
  sheet), and `.contextMenu` with Open, Log, Edit. Haptic `.impact(weight: .light)` on
  the action; `.success` when a toggle completes a goal (the screen decides).

### 9.10 Friends and You

#### FeedCard, FeedReplies (`FeedCard.jsx`)
A friend's check-in in the feed. D11 (phone), DD5 (iPad, thread inline).
- Swift: `FeedCard(name:, badge: some View, initials: String?, avatarURL: URL?,
  nameTarget: ActionTarget?, meta: String?, items: [FeedItem(id:, text:,
  color:)], notes: [FeedNote(id:, tracker:, color:, text:)], notePrefix: "On",
  likes: FeedLikes?(count: Int?, pressed: Bool, onToggle:), replies:
  FeedReplies?(count: Int?, expanded: Bool?, onTap:, target: ActionTarget? =
  nil), more: MoreMenu? , layout: LayoutMode?, headingLevel: 3) { thread }
  media: { drawing }` (the `media` builder defaults to `EmptyView`),
  plus the read-only forms `FeedLikes.figure(count: Int?)` and
  `FeedReplies.figure(count: Int?)` (the web's `{ count, readOnly: true }`,
  P6.19);
  `FeedRepliesView(replies: [FeedReply(id:, name:, initials:, text:, badge:,
  more:)], text: Binding<String>, onSend:, replyTo: String?, fieldLabel:
  String?, sendLabel: "Reply", note: "Replies are public, like the check-in.",
  readOnly: Bool)`. `DesignSystem/Social/FeedCard.swift`, `FeedReplies.swift`.
- Phone card: `surface`, radius 24, a 1.5pt `line` inner ring, padding
  14/14/4 (14 at the bottom when there are no actions), gap 10. iPad: radius
  26, a 1pt `fill2` ring, padding 18/20/12, gap 12.
- Head: the person (avatar 40, iPad 44, then name and meta, gap 10/12), min 44
  tall; the more menu at the right. Name 16/22 Rethink 800 (a link or button
  when it opens the profile; the hit area covers the avatar and the words,
  and so does the focus halo, since round the name alone it would cut into
  the meta line: §5.6), then the badge (the supporter heart, outside the
  link). Meta 13/18 at 500 `dim`: **"Evening check-in · 20:12"**.
- Items: a wrapping row of `Chip(tone: .tint, color:)` 6 apart, text at 700
  ("Run 8.4 km", "Water 8 of 8", "Meditate"); only what was logged, only what
  is public. Labelled list **"Logged"**.
- Notes: each a paragraph 15/21; the prefix "On Run" 13 at 800 in `l.ink` of
  that tracker, 0.45em before the text ("On Run Canal loop, finally dry.");
  the gap is a real space plus a margin, so the text reads "On Run Canal
  loop", never "RunCanal" (compose the `Text` with the space).
- Media (web `ddecb23`, `media`, P8.6): one drawing after the notes and
  before the actions, at the card's width, in the card's own gap (10, iPad
  12): a public route, 13's card passing 12's `RouteFigureView(size: .md,
  tone: .surface)` ("Route of the run today, 12 km" in the gallery). The
  slot sets `.environment(\.routeHole, .surface)`, so a route's start ring
  is holed in the card's surface. Left out (an `EmptyView`), the card is
  exactly as before. The drawing is its own element, read after the notes
  (its name is the route's).
- Actions (−8 leading, 4 apart): like: 44 min, capsule, padding 0 10, 14 at
  700; a heart (outline `ink3`; pressed: filled in **brick**'s `l.mark`,
  always brick whatever the trackers' colours) and the count in `ink`; replies:
  a `bubble.left` 18 and the count, both `ink3`. A nil count prints no figure
  (the button stays a 44pt target). Hover `fill`. Replies with a `target`
  is a link to the thread's own page (the web's `replies.href`; its `onTap`
  still runs) and claims no inline thread, so it has no Expanded/Collapsed
  value. The row draws only when it holds something.
- Read only (signed out, D-22, P6.19): `FeedLikes.figure` and
  `FeedReplies.figure` draw the button's look at rest in the same 44pt row,
  with no hover and no target, so a card keeps its shape: the outline heart
  in `ink3` with the count in `ink`, or the bubble and the count in `ink3`.
  It is static text, read **"4 likes"** / **"1 like"**, **"2 replies"** /
  **"1 reply"** (`FeedCard.jsx#Figure`; `feedFigureText`, §13), the drawn
  count hidden; with a nil count nothing is drawn at all. A thread that
  draws nothing (signed out, nobody has answered) draws no rule above it.
- Thread (iPad inline, under a hairline top, −8 sides, padding 12/8/4):
  `FeedRepliesView`: each reply an avatar 32 and "**Sam Lee** Dry at last. Same
  loop tomorrow?" 14/20 (6 down), an optional more menu at the end; the compose
  row: min 48, padding 0 6 0 14, radius 16, `sunken` with a 1pt `lineField`
  ring (2pt `ink` while focused), a text field 15pt, and a **"Reply"** button:
  an `ink` rounded rectangle 36pt high (radius 12, padding 0 14; not a
  capsule) drawn inside a 44pt target, `onInk` 14 at 800 (disabled while the
  trimmed text is empty: `fillOn` with `dim`; a submit then does nothing);
  under it the note 12/16 at 600 `dim`:
  **"Replies are public, like the check-in."** `readOnly` shows replies only.
- Strings and names: like button **"Like"** (unknown count), **"Like, 1 like"**,
  **"Like, 3 likes"**; replies **"Replies"**, **"Replies, 1"**; more default
  **"More"** (screens pass **"More: mute or report"**); the reply field is
  named and prompted **"Reply to Mira"** (or `fieldLabel`, e.g. "Add a note",
  or "Reply"). No scores on people: never "3 of 4".
- Accessibility: the card is a container labelled by the name (a `.h3`
  header); like is a toggle (`.isToggle`, `.isSelected` when liked), replies a
  button with Expanded/Collapsed when inline (a link when it opens the
  thread's page); a read-only figure is static text. iOS idioms: double-tap-to-like is
  **not** added (it hides the action); `.contextMenu` with Like, Reply, Mute,
  Report; on phone the replies open a sheet (the thread), on iPad inline.

#### Standings (`Standings.jsx`)
A challenge's ranking. D13 (full), DD1 rail (compact).
- Swift: `Standings(rows: [StandingRow(id:, rank:, name:, initials:, value:
  String, fraction: Double?, isYou: Bool, target: ActionTarget?)], color:
  TrackerLabel, youLabel: "You", unit: String?, compact: Bool = false,
  label: String?)`. `DesignSystem/Social/Standings.swift`.
- Full rows: min 56, padding 0 10, radius 16, gap 10: rank 14 at 800 `dim`
  (16 wide); a 32pt avatar (yours: `tone: .ink` with "You" at 11pt); the name
  15/20 at 700 (one line; 800 for you) over a 6pt bar (track `sunken`, fill
  `l.mid` at `fraction` of the width; yours: track `surface`, fill `l.solid`
  with `solidRing`), 5 apart; the value 15 at 800, right, min 62 wide. A nil
  `fraction` (a figure that couldn't be read, its value `""`) draws no bar and
  reads no unit (00 C-252). Your
  row sits on `l.tint` with its rank in `l.ink`.
- Compact (the rail): rows 40 (44 with a link), radius 12, 14pt, no avatars,
  no bars, gap 2, rank 14 wide.
- Accessibility: an ordered list; each row one element: "Rank 3, You, 47.6 km"
  (the hidden "Rank " and the `unit` read after the value); your row
  `.isSelected`. A row with a target is a link whose hit area is the whole row.
  Copy around it names ranks, not people ("4.4 km to 2nd").

#### LevelCard (`LevelCard.jsx`)
Your level on You. D16. Titles come from TrackerKit's port of
`utils/leveling.js`; the screen passes them.
- Swift: `LevelCard(level: Int, title: String?, xpToNext: Int?, nextLevel: Int?,
  progress: Double, note: String?, target: ActionTarget?, label: String?)`.
  `DesignSystem/Social/LevelCard.swift`.
- Geometry: `sunken`, radius 24, padding 16/20, gap 8. Top row (wrapping,
  baseline): **"Level 9"** display 26/30 at 800 with the title **"Committed"**
  at 17 in `ink3`; at the right **"340 XP to 10"** 13/18 at 700 `ink3`, then a
  16pt chevron in `iconDim` when it opens something. The `ink` ProgressBar `sm`
  (the only ink on the card, decorative). Note 13/18 at 600 `ink3` ("23 days
  checked in"; You's card leaves out D16's "· only you see this", spec
  §10.11). Pressed/hover `fill`.
- `xpToNext` is an `Int?` printed in the locale's digits, drawn and spoken
  alike ("1,140" in en-US, "1.140" in de-DE: the web's
  `Number#toLocaleString()`; Swift `xp.formatted(.number.locale(locale))`).
  The web also takes a string a caller already formatted and prints it as
  given; every caller at `71efad6` passes the number, so Swift takes only
  the number.
- Accessibility (changed at `71efad6`, spec §8's WCAG 2.5.3 rule: the name
  is the card's words in the order it shows them). With a target: one
  element, a button or link named (default) **"Level 9, Committed. 340 XP to
  10."**, then the note when there is one. Static (no target): a plain box,
  not a container with a label; its words are read as they are, in order
  (`.accessibilityElement(children: .combine)`; the web's static card was a
  `<section aria-label>` before and is a `<div>` now). Exact composition
  (TrackerKit `levelSummary`):
  `summary = "Level \(level)" + (title, when non-empty, as ", \(title)") +
  "."`, then, when `xpToNext` is set (0 included), `" \(xp) XP to \(nextLevel
  ?? level + 1)."`; the link's name is `summary + (note.map { " \($0)." } ??
  "")`. Vectors in §13. The drawn "340 XP to 10" uses the same `xp` and falls
  back to `level + 1` too.

### 9.11 The check-in

#### Progress → `SegmentedProgress` (`Progress.jsx`)
One segment per card. D2, D2b, DD2 (check-in); D8 (a light flow).
- Swift: `SegmentedProgress(total:, current: /* 1-based */, states:
  [SegmentState]? /* .done | .todo */, color: TrackerLabel?, surface: .checkin
  | .light, layout: LayoutMode?, label: "Check-in progress", valueText:
  String? /* default "Question 3 of 6" */, showCount: Bool, countText:
  String?)`. `DesignSystem/Checkin/SegmentedProgress.swift`.
- Geometry: equal segments 5 high (iPad 6), radius 3, gap 4 (iPad 5); the count
  14/20 at 700, 14 after the bar ("3 of 6"). Check-in: done `white`, current
  `l.bright` of the current card's label, to come `checkinTrack`, count
  `checkinDim`. Light flow: done and current `ink`, to come `iconDim`, count
  `dim`. A card saved for later stays `todo`. Colour changes fade in 120ms.
- Accessibility: one element, label "Check-in progress", value **"Question 3 of
  6"** (a flow passes **"Step 2 of 4"**); the printed count hidden.

#### CheckinHero, CheckinCatchUp (`CheckinHero.jsx`)
The next check-in on Home, the one dark thing on the page. D1, D1b, DD1.
- Swift: `CheckinHero(name:, state: .due | .upcoming | .waiting | .partial |
  .catchup, remaining: Int, done: Int, total: Int, nextTime: String?,
  headline: String?, line: String?, streak: String?, streakTarget:
  ActionTarget?, queue: [QueueChip(id:, name:, color:)], queueLabel: "In the
  order it will ask", startLabel: String?, start: ActionTarget, startKey:
  String?, layout: LayoutMode?, headingLevel: 2)`; `CheckinCatchUp(color:,
  title: "One left from last night", text:, answerLabel: "Answer it now",
  letGoLabel: "Let it go", answer:, onLetGo:)`.
  `DesignSystem/Checkin/CheckinHero.swift`, `CheckinCatchUp.swift`.
- Headlines (default, by state): `due` **"6 to go"** (`"\(remaining) to go"`);
  `upcoming` **"Next at 20:30"** (or **"Nothing due"** without a time);
  `waiting` **"One is waiting"** / **"3 are waiting"**; `partial` **"2 of 3
  today"**; `catchup` **"One left from last night"** / **"2 left from last
  night"**. Start labels: due **"Start"**, upcoming **"Start now"**, waiting
  **"Answer now"**, partial **"Start"**, catchup **"Answer it now"**. The
  caller writes `line` ("About 2 minutes"; iPad "About 2 minutes. It asks at
  20:30, or start now.") and mentions a reminder only when this device has one
  for that check-in (spec §10.10).
- Phone (D1): `checkin` fill, `checkinInk` text, radius 32, padding 20/22, gap
  14. Head: the name 14/20 at 700 `checkinDim` ("Evening check-in") and at the
  right the streak 13/18 at 700 `checkinInk` with an 8pt white dot ("23-day
  streak"), a link with a 44pt hit area when it opens. The big line display
  48/50 at 800, −0.02em (catchup and upcoming step down to 40/44), then the
  line 15/21 at 500 `checkinDim`, 2 apart. The queue: a wrapping row of 32pt
  capsules on `checkinChip`, padding 0 12 0 9, gap 7, a 10pt `l.dot` dot and
  the name 14 at 700 (6 apart). Start: 60 high, radius 20, `checkinOn` (white)
  with `checkinOnInk`, display 20/24 at 800, the word and an `arrow.right` 20,
  10 apart, full width, 2 above.
- iPad (DD1): radius 30, padding 26/32/28, gap 18. The name 15; streak 14. The
  middle row: words (number 60/62; waiting, catchup and upcoming at 48/50;
  when the hero itself is narrower than 520 the phone sizes return: the
  number 48/50 and catchup/upcoming 40/44, measured on the hero's own width,
  e.g. with `onGeometryChange`) and line 16/22, gap 4,
  then Start (padding 0 34, natural width) with **"or press Space"** (13/18 at
  600 `checkinDim`, a `KbdHint("Space")`) centred under it; when they no
  longer fit side by side (a long headline, a narrow hero) Start wraps to its
  own full-width row with the hint centred under it (`ViewThatFits`). Queue
  chips 36 high, padding 0 14 0 11, gap 8.
- CheckinCatchUp (D1b): `l.tint` of the tracker left over, radius 22, padding
  12/16, gap 10; title 16/22 Rethink 800; text 14/20 at 500 `l.inkDeep`
  ("Garden log is open until noon, and will be dated Sunday."); actions:
  "Answer it now" (44 min, padding 0 16, radius 14, `surface` with a 1.5pt
  `lineField` ring, 15 at 800) and "Let it go" (text, 15 at 700, padding 0 12;
  drawn only when `onLetGo` is given), 8 apart, wrapping.
- Headline counting rules (TrackerKit `heroHeadline`): `waiting` and
  `catchup` use the singular words for any `remaining` ≤ 1 (0 too: "One is
  waiting"); `partial` prints `done` and `total` as given; a caller's
  `headline` replaces the default for every state.
- Accessibility: the hero is a container labelled by its name (`.h2`) and
  described by the big line; the queue a list labelled "In the order it will
  ask" (each chip "Water"); Start a button "Start" (VoiceOver reads the
  headline from the container first). `SurfaceTone.checkin`. Keyboard: Space
  starts it on iPad (`.keyboardShortcut(.space, modifiers: [])` when shortcuts
  are on).

#### CheckinCard (`CheckinCard.jsx`)
One card of a check-in. D2 (rating), D2b (amount), D2c (workout), DD2; spec
§10.3 for yes/no, count, note and clock.
- Swift: `CheckinCard(color:, icon: ConceptIcon? = nil, emoji: String? = nil
  (the tracker's, in place of `icon`), name:, offProfile: Bool,
  offProfileLabel: "Off your profile", meta: String?, question:, position:
  String? = nil, hint: String?, headingLevel: 1, context: some View, onBack: (() -> Void)?,
  backLabel: "Back", backDisabled: Bool, onNote: (() -> Void)?, noteLabel: "Add
  a note", no: (label: String, run: () -> Void)?, onLater: (() -> Void)?,
  laterLabel: "Later", keys: Bool, peekColor: TrackerLabel?, layout:
  LayoutMode?, enter: CardEnter? /* .forward | .back */) { input }`; the input
  builder receives the question's accessibility focus binding.
  `DesignSystem/Checkin/CheckinCard.swift`.
- Phone (D2): fills the available height; `l.solid` with `l.onSolid`, radius
  36, padding 22/20/12/22, `cardShadow` and `solidRing`;
  `SurfaceTone.solid`. With `peekColor`, the next card peeks 16pt below (a
  `l.solid` of the next label inset 16 at the sides, 18 from the top, radius
  36, `solidRing`), drawn behind.
- Head (min 40, gap 10): the tracker's emoji on a 40pt **white** circle (a
  22pt mark, 24 on iPad; a line icon there in `l.onWhite`; D-37: it was an
  `onSolidWash` circle, on which an emoji of the card's own hue was lost);
  the name 16/22 at 700; at the right the **"Off your profile"** pill (28 high,
  padding 0 10, radius 14, `onSolidWash2`, a 14pt eye-slash and 13 at 700) or
  `meta` 14/20 at 600 right-aligned, max 60% ("This week: 14.1 of 20 km", "2 of
  3 this week").
- The question (the screen's `.h1`): display 40/44 at 800, −0.02em, 22 below
  the head; the hint 15/21 at 600 `l.onSolidDim` 8 below ("Tap an answer to
  log it and move on."). The body (16 above): `context` (a MiniLine `solid`)
  centred in the free space above the input; the input at the bottom (a
  `VStack(spacing: 10)`).
- Foot (10 above, wrapping, 4/12 gaps): **"‹ Back"** (a 18pt chevron,
  disabled on the first card at 55%), in the middle **"Add a note"** (pencil 17)
  and the real no ("No run today", "No training today"), and **"Later"** at the
  right. Each 44 min, padding 0 6, radius 14, 15/20 at 700; pressed: an
  `onSolidWash` fill.
- iPad (DD2): natural height (not filling), padding 30/32/18; icon 44 (24pt
  glyph); name 17; pill 30 high, radius 15, padding 0 12; question 48/52, 26
  below; hint 16/22; body 36 above, context 24 above the input; foot 14 above;
  with `keys`, hints after Back (←), Add a note (N) and Later (L).
- Enter: slides in from the right (`forward`) or left (`back`), 48pt with a
  fade, 220ms ease-out; a 120ms fade under reduce motion. Swapping cards and
  the exit belong to the screen (`.id(card.id)` + `.transition`).
- Accessibility: the card is a container labelled by the question and
  described by the hint. `position` (P7.3) is hidden words that describe the
  question, "Question 3 of 6" (the check-in screen passes `"Question
  \(current) of \(total)"`, `screens/checkin/Checkin.jsx`); the web ties it
  to the `h1` with `aria-describedby` and hides the bar's "3 of 6". On iOS
  give the question header `.accessibilityValue(position)`, an iOS choice: a
  hint can be switched off, and the web reads the position whenever focus
  lands on the question. When a card replaces another, the screen moves
  VoiceOver focus to the new question (`@AccessibilityFocusState`) or to the
  input; when "Add a note" opens, to the note field. Keyboard (iPad, shortcuts
  on): 1 to 5 answer a rating, ← back, N note, L later, Esc leave.

#### RatingInput (`RatingInput.jsx`)
Five answers, 1 to 5 left to right, each with its word. D2, DD2.
- Swift: `RatingInput(options: [RatingOption] = .default /* Awful, Low, Okay,
  Good, Great */, value: Int?, onChange: (Int) -> Void, label: String,
  surface: .card | .page, layout: LayoutMode?, digitKeys: Bool = true)`.
  `DesignSystem/Checkin/RatingInput.swift`.
- Geometry: a five-column grid (gap 8; iPad `min(10, 3%)`). Each answer 132
  high on a card (96 on a page), radius 20 (iPad 22), padding 12/0 (iPad 14):
  the number display 32/34 (iPad 36/38) at the top, the word 14/20 at 700 (iPad
  16 at 800; back to the phone metrics in a column narrower than 360) at the
  bottom, centred, hyphenating a long custom word. Card: unselected `l.glass`
  with `l.onSolid`; the logged answer `white` with `l.onWhite`; pressed/cursor
  `glass` + `onSolid @ 14%`. Page: `l.tint` with `l.ink`; logged `l.solid` with
  `l.onSolid` and `solidRing`; cursor tint 90% + ink.
- Behaviour: a tap logs (calls `onChange`) and the screen moves on; haptic
  `.selection`. On a hardware keyboard, arrows/Home/End move the cursor
  **without logging**; Space/Return or a digit (1 to 5) logs. VoiceOver
  swipes move between answers; a double-tap logs.
- Accessibility: a container labelled by the question; each answer a button
  named **"4, Good"**; **only the logged answer** has `.isSelected` (a reader
  never hears "selected" for something not recorded). Default words: **Awful,
  Low, Okay, Good, Great**.

#### AmountInput (`AmountInput.jsx`)
One big value you drag or type, with nudges, quick picks and a primary "Log
5.9 km". D2b (card), D4b (page).
- Swift: `AmountInput(value: Binding<Double>, step: Double = 1, decimals:
  Int? = nil, range: ClosedRange<Double>? (min 0), unit: String?, label:
  String, picks:
  [PickOption<Double>], picksLabel: "Quick picks", onLog: ((Double) ->
  Void)?, logLabel: String?, showLog: Bool = true, hint: String?, lessLabel:,
  moreLabel:, surface: .card | .page, color: TrackerLabel?, format:, dragStep:
  CGFloat = 8)`. `DesignSystem/Checkin/AmountInput.swift`.
- Geometry: the dial row (padding 8/0/14, gap 8): a 56pt nudge (page 52),
  circle, `onSolidWash` with `l.onSolid` (page `fill` with `ink`), 22pt minus;
  the number centred, display **96/100** at 800, −0.03em (page **76/80**),
  `l.onSolid` (page `ink`), one line, stepping down to fit its column when
  long (web `ddecb23`: `AmountFit`, §4.4; the line height holds), the unit
  under it 18/22 at 700 (page 16, `dim`); the plus nudge. Then the hint 13/18 at 600 centred (`l.onSolidDim`;
  page `dim`) ("Drag the number, or tap it to type"), the PickGroup (on a card:
  `onCard`), and the Log button: 60 high (page 56), radius 20, `white` with
  `l.onWhite` on a card, `l.solid` with `l.onSolid` and `solidRing` on a page,
  display 20/24 at 800, **"Log 5.9 km"** by default (`"Log \(format(value))" +
  (unit.map { " " + $0 } ?? "")`, so "Log 5.9" with no unit). Log is drawn
  only when `showLog` **and** `onLog` is given; `showLog = false` leaves Log to
  a sheet's foot (D4b). `format` defaults to the value with `decimals`
  places, else the step's (`toFixed(decimals ?? decimals(ofStep:))`: step
  0.1 shows "5.0", step 1 "5", step 0.1 with `decimals: 2` "5.00").
  The PickGroup marks a pick chosen only when its value equals the current
  value exactly, and has one column per pick.
- `decimals` (web `ddecb23`, P8.1's measured amounts): the places the value
  keeps and reads at. Given, a typed, nudged, dragged or picked value
  rounds to those places and is **never snapped to the step**: a measured
  km amount steps by 0.1 but keeps 2 places, so 5.23 stays 5.23 and a 5.87
  km "reaches" pick stays 5.87; a cm amount steps by 0.5 and keeps a typed
  82.3; 333 ml stepping by 10 stays 333 (`StepValue.round`, §13). A nudge
  or a drag moves by `step` from wherever the value is (5.23 + 0.1 =
  5.33). The nudges' names keep the step's own places (**"0.1 km less"**,
  `StepValue.stepText`); the adjustable value is the display number.
  Gallery: "157.4" lb (step 0.1), "10.00" and "100.00" km (step 0.1,
  `decimals: 2`), each on a card and on a page (`22-Checkin`'s "Long
  figures" group, `LONG_FIGURES`).
- Behaviour: drag the number sideways (one step per 8pt, after 4pt of movement)
  with `DragGesture(minimumDistance: 4)`: the value is `start +
  jsRound(dx / 8) × step` from the value at the drag's start, then rounded
  and clamped (§13), so dragging back returns to the start; a tap swaps in a `TextField`
  (`.decimalPad`, the current value selected so typing replaces it; on a
  hardware keyboard a digit starts a new value with that digit), drawn at
  the size `AmountFit` gives its draft. The field
  takes keyboard focus as it opens, on a touch screen too: the tap that
  opened it is the deliberate act (the web marks it `data-tap-focus` so
  `utils/mobileAutofocus.js` leaves it focused, §8.1); Return or
  leaving keeps it (rounded to the step, or to `decimals` places when
  given, then clamped), Esc reverts. Nudges step by
  `step`; at a limit they are disabled at 45% opacity. Picks set the value
  (one can read "5.9 km" with sub "reaches 20"). Haptic `.selection` per step
  while dragging (throttled) and on picks.
- Accessibility: the number is adjustable: label `label` ("Distance in km"),
  value **"5.9 km"**, increment/decrement one step; the hint is its
  `accessibilityHint`. Nudge names default **"0.1 km less"** / **"0.1 km
  more"** (`"\(stepText)" + (unit.map { " " + $0 } ?? "") + " less"`, where
  `stepText` is `format(step)` unless `decimals` differs from the step's
  own places, then the step at its own places, §13). The
  editing field is labelled the same. Hardware keyboard on the number: ←/↓ and
  →/↑ one step, Page Up/Page Down ten, Home/End to min/max (when set), Return or
  Space opens the field, a digit, "." or "," opens it seeded with that key.
- Logging rule (spec §5, data-map §2.2, TrackerKit): every path logs the day's
  **total**, never a delta; a 0 is never logged (the real no is the no).

#### RepeatForm (`RepeatForm.jsx`)
The fast path for a workout (dataset) card: "Same as Thursday?". D2c.
- Swift: `RepeatForm(title:, rows: [(name: String, detail: String)],
  repeatLabel: "Log the same again", onRepeat:, editLabel: "Change it first",
  onEdit: (() -> Void)?, surface: .card | .page, headingLevel: 2)`.
  `DesignSystem/Checkin/RepeatForm.swift`.
- Geometry: a panel, padding 16, radius 24, gap 10, `onSolidWash` with
  `l.onSolid` (page: `l.tint` with `ink`). Title 15/20 Rethink 800 ("Same as
  Thursday?"). Rows 6 apart: min 40, padding 8/12, radius 12, `onSolid @ 12%`
  (page `surface @ 65%`), name 15/20 at 700 left ("Squat"), detail right, no
  wrap ("5 × 5 · 80 kg"). A detail too long to sit beside its name goes
  under it, right-aligned, rather than squeezing a short name ("Row 1") to
  a letter a line (web `ddecb23`, `RepeatForm.module.css`: the row wraps,
  2 between the lines, 12 across): `ViewThatFits(in: .horizontal)` over the
  `HStack` (name, `Spacer`, detail, each `.fixedSize()`) and a `VStack(
  alignment: .trailing, spacing: 2)` of the name (leading, full width) and
  the detail (one line). Repeat: 56 high, radius 18, `white` with `l.onWhite`
  (page `l.solid`/`l.onSolid` with ring), display 19 at 800. Change it first:
  44 min, radius 14, a 1.5pt `l.onSolidLine` ring (page `lineField`), 15 at 800.
- Accessibility: title `.h2` (the card question is the `.h1`); rows read
  "Squat, 5 × 5 · 80 kg".

#### YesNoInput (`YesNoInput.jsx`)
Two large buttons, Yes and the real no (spec §10.3, not drawn).
- Swift: `YesNoInput(value: YesNo?, onYes:, onNo:, yesLabel: "Yes", noLabel: "No,
  not today", label: String, surface: .card | .page, layout: LayoutMode?)`.
  `DesignSystem/Checkin/YesNoInput.swift`.
- Geometry: two columns, gap 8 (iPad 10); each 132 high (page 104), radius 20
  (iPad 22), padding 16/12/14; a 30pt check (stroke 2.8) or dash at the top,
  the word at the bottom: "Yes" display 20/24 at 800, "No, not today" 18/22.
  Card: `l.glass`/`l.onSolid`; the answer already logged: `white`/`l.onWhite`.
  Page: `l.tint`/`l.ink`; logged `l.solid`/`l.onSolid` with ring.
- Behaviour: a tap logs and the screen moves on (D-21: "No" writes a recorded
  miss for a yes/no tracker). Haptic `.impact(weight: .light)`.
- Accessibility: a container labelled by the question; two toggles-as-buttons
  with `.isSelected` on an answer already logged when you come back. Focus
  lands on the logged answer, else Yes.

#### CountInput (`CountInput.jsx`)
The number with minus and plus (spec §10.3, not drawn).
- Swift: `CountInput(value: Binding<Double>, range:, step: 1, unit: String?,
  target: String? /* "of 8" */, label:, picks:, picksLabel: "Quick picks",
  onLog: ((Double) -> Void)?, logLabel: String?, lessLabel: "One less",
  moreLabel: "One more", surface:, color:)`.
  `DesignSystem/Checkin/CountInput.swift`.
- Geometry: as AmountInput's dial, but the number is a `TextField`
  (`.numberPad`, or `.decimalPad` with a decimal step) styled 96/100 (page
  76/80), transparent, a wash (`onSolidWash`; page `sunken`) while focused;
  under it the unit line 18/22 at 700 ("glasses of 8": `unit` and `target`
  joined with a space, either may be absent). Picks and an optional Log
  (**"Log 6 glasses"** by default, `"Log \(shown)" + (unit.map { " " + $0 } ??
  "")`, the target not included; omit `onLog` when a tap on plus is the log).
  `shown` is the value with the step's decimals for a decimal step, else the
  integer as is.
- Accessibility: the field is adjustable (label "Glasses of water today", value
  "6 glasses"; with no unit the web gives no value text, so read the bare
  number); nudges **"One less"** / **"One more"**, disabled at a limit.

#### NoteInput (`NoteInput.jsx`)
A text area with Log (spec §10.3), also the "Add a note" field.
- Swift: `NoteInput(text: Binding<String>, onLog: ((String) -> Void)?, logLabel:
  "Log", allowEmpty: Bool = false, label: String?, hideLabel: Bool, prompt:
  String?, minLines: 4, maxLength: Int?, surface: .card | .page, focus:)`.
  `DesignSystem/Checkin/NoteInput.swift`.
- Geometry: a column, gap 10. Label 13/18 at 700 (`l.onSolidDim`; page `dim`).
  The field min height 120, padding 14/16, radius 16, 16/22 at 500: on a card
  `onSolidWash` with a 1.5pt `l.onSolidLine` ring (3:1) and `l.onSolid` text
  (prompt `l.onSolidDim` at 85%); focused: a 2.5pt `l.onSolid` ring. Page:
  `surface`, 1pt `lineField`, `ink`, focused 2pt `ink`. The char count
  (TextArea's rule and words) 13/18 at 600, right. Log: 60 high (page 56),
  radius 20, `white`/`l.onWhite` (page `l.solid` with ring), display 20/24 at
  800; disabled while empty unless `allowEmpty` (card: `onSolidWash` with
  `l.onSolidDim`; page: `fillOn` with `dim`).
- Behaviour: Return adds a line; Cmd-Return logs (hardware keyboard,
  `.keyboardShortcut(.return, modifiers: .command)`). A screen can focus it
  after "Add a note" or as a sheet's first field.
- Accessibility: labelled by the card's question (or `label`), described by
  the hint and the count.

#### ClockFace, formatElapsed (`ClockFace.jsx`)
A time tracker's clock (spec §10.3). The caller ticks `elapsed` and owns the
clock (the running timer singleton lives in the store).
- Swift: `ClockFace(running: Bool, elapsed: Int /* seconds */, line: String?,
  onStart:, onStop:, startLabel: "Start", stopLabel: "Stop", categories:
  [PickOption<String>], category: String?, onCategory:, categoriesLabel:
  "Category", timerLabel: "Time", surface: .card | .page)`. Drive the tick with
  `TimelineView(.periodic(from: startedAt, by: 1))` in the screen.
  `DesignSystem/Checkin/ClockFace.swift`.
- Geometry: the face (padding 8/0/14, gap 2): elapsed display 84/90 at 800,
  −0.03em (page 68/72), one line, `l.onSolid` (page `ink`); the line 16/22 at
  700 `l.onSolidDim` (page `dim`) ("Since 19:24", "1h 06m today"). Categories:
  a PickGroup (`onCard` on a card), up to 3 columns, locked while running (the
  chosen one stays enabled, the rest disabled). Start/Stop: 60 high (page 56),
  radius 20, display 20/24 at 800, a 16pt glyph and the word 10 apart. Start:
  `white`/`l.onWhite` with `play.fill`; Stop: `onSolidWash` with a 2pt
  `l.onSolid` ring and `stop.fill` (page: Start `l.solid`/`l.onSolid` with
  ring; Stop `l.tint`/`l.ink` with a 2pt `l.ink` ring), so Start and Stop
  never look alike.
- `formatElapsed` (TrackerKit): **"0:42"**, **"12:05"**, **"1:06:12"** (hours
  only when > 0; minutes unpadded without hours, padded with; seconds always
  two digits). Spoken: **"1 hour 6 minutes 12 seconds"**, zero parts omitted,
  "0 seconds" for zero.
- Accessibility: the time is one element labelled **"Reading, 1 hour 6
  minutes"** (`"\(timerLabel), \(spoken)"`) with `.updatesFrequently`; it is
  never announced each second. Haptic `.impact(weight: .heavy)` on Start and Stop. Live
  Activity / Dynamic Island for a running clock is a separate feature (see the
  clock and widgets port files), not this primitive.

#### UndoStrip (`UndoStrip.jsx`)
The last answer, still changeable, until the next. D2b, D2c, DD2.
- Swift: `UndoStrip(text: String?, onUndo: (() -> Void)?, undoLabel: "Undo",
  onNote: (() -> Void)?, noteLabel: "Add a note", layout: LayoutMode?, keys:
  Bool, undoKey: String?)`. `DesignSystem/Checkin/UndoStrip.swift`.
- Phone (D2b): a full-width strip 48 high, radius 16, padding 0 4 0 14, gap 8,
  `checkinStrip`, `checkinInk`: a 16pt check and the text 14/20 at 700 (one
  line) **"Mood: Good"**, then **"Undo"** and **"Add a note"** buttons (40 drawn
  in a 44 target, padding 0 10, radius 12, 14 at 800; pressed `checkinChip`).
- iPad (DD2): a centred pill 44 high, radius 22, padding 0 5 0 16, gap 10; text
  15 at 600; buttons 34 drawn (44 target), radius 17, on `checkinChip`
  (pressed `checkinKey`); an optional key hint after Undo.
- Motion (web `ddecb23`, `UndoStrip.jsx` keys the words by their text):
  each new answer's check and words come in fading as they rise 4pt into
  place over 220ms on `--ease-out`, the old ones going at once; Undo and Add
  a note fade in once, when they first show. In SwiftUI: the check and the
  words in one `HStack` with `.id(text)` and `.transition(.asymmetric(
  insertion: reduceMotion ? .opacity : .opacity.combined(with: .offset(y:
  4)), removal: .identity))`, the change animated with
  `.animation(reduceMotion ? .easeOut(duration: 0.12) : .timingCurve(0.2,
  0.8, 0.2, 1, duration: 0.22), value: text)`; the buttons
  `.transition(.opacity)` under the same animation, so they fade only when
  they appear (they stay through later answers). §5.5.
- Accessibility: when `text` changes, post an announcement of the text only
  ("Mood: Good"); the buttons are separate elements and are not re-read on each
  answer. `SurfaceTone.checkin`. Always mounted while the check-in runs (empty
  until the first answer).

#### CheckinQueue (`CheckinQueue.jsx`)
The iPad check-in's left column: the queue in the order it asks. DD2
"Tonight".
- Swift: `CheckinQueue(title: String?, headingLevel: 2, items:
  [CheckinQueue.Row(id:, name:, color:, state: .done | .current | .todo,
  reading: String?, onSelect: (() -> Void)?, selectLabel: String?)],
  nowLabel: "Now", doneLabel: "Done")` (the row is `CheckinQueue.Row`, 00
  §5 and C-25: 04's TrackerKit `QueueItem` keeps that name).
  `DesignSystem/Checkin/CheckinQueue.swift`.
- Geometry: a 240pt column (hidden in compact width). Title 13/18 at 700
  `checkinDim`, inset 12, 10 below. Rows 44 min, padding 0 12, radius 14, gap 10,
  15/20 at 600, 2 apart: a 16pt mark column; done: a check, `checkinInk2`, the
  reading at the right 13/18 ("8 of 8", or "Done"), one line, at most 55%
  of the row, its tail truncated, so a long reading (a journal's note) gives
  way to the name and never the name to it (web `ddecb23`,
  `CheckinQueue.module.css`: "Garden log" was squeezed a letter a line):
  `.lineLimit(1)`, `.truncationMode(.tail)`, a `.frame(maxWidth:)` of 55%
  of the row's width (`onGeometryChange`) on the reading and
  `.layoutPriority(1)` on the name; current: on `checkinChip`,
  `checkinInk` at 800, a 10pt `l.dot`, **"Now"** 13/18 at 700 `checkinDim`;
  to come: the 10pt `l.dot`, `checkinFaint`.
- Accessibility: a container labelled by the title; the current row
  `.isSelected` with value "Now"; a done item with `onSelect` is a button named
  **"Water, 8 of 8. Change it"** (`"\(name), \(reading). \(selectLabel ??
  "Change it")"`, `reading` defaulting to `doneLabel`); a done item without
  it reads its name, its reading and then ", done" ("Water 8 of 8, done";
  with no reading "Water Done, done" on the web, so compose "Water, done" when
  the reading is the default).

#### CheckinPanel (`CheckinPanel.jsx`)
A context panel in the iPad check-in's right column. DD2 "Mood, this week",
"Your note yesterday".
- Swift: `CheckinPanel(title:, headingLevel: 2, text: String?, note: String?) {
  chart }`. `DesignSystem/Checkin/CheckinPanel.swift`.
- Geometry: `checkinRaised`, radius 24, padding 18, `checkinInk`; title 13/18
  at 700 `checkinDim`; text 15/21 at 500, 8 below ("Long day, good dinner with
  Sam."); the chart (a `MiniLine(tone: .dark)`) 14 below; note 13/18 at 600
  `checkinDim`, 12 below ("Average 3.3. Yesterday: Good."). Panels stack in a
  240pt column labelled for the tracker, **"About Mood"** (`"About
  \(name)"`, `screens/checkin/Checkin.jsx`; it was "Context" before
  `71efad6`), hidden in compact width.

### 9.12 Shell

#### TabBar → native `TabView` (`shell/TabBar.jsx`)
The phone's bottom bar: Home, Trackers, Friends, You (D1).
- Swift: in the shell (11's `App/PhoneShell.swift` under `AppRootView`, 00 §5):
  `TabView(selection: $tab) { Tab("Home", systemImage: "house", value:
  .home) { … } … }` with `.tint(Palette.ink)`. Badges: `.badge(n)` on a tab
  (the web shows "99+" above 99 and adds the item's `badgeLabel`, else
  `badgeWords(n)` "3 new", to its name; the shell passes You's unread count
  as **"1 new notification"** / **"5 new notifications"**, `app/Shell.jsx`;
  iOS draws its own badge; set `.accessibilityValue` to those words on the
  tab content if VoiceOver should hear them). The web's known gap of a
  space before the comma ("You , 5 new notifications", spec §10.25) does
  not arise from a composed Swift string. The current place stays selected
  on its sub-pages (the web's `currentSub`, `aria-current="true"`), as
  `TabView` already does.
- Design notes: the web draws the current tab, icon and word together, on
  one `fillOn` shape with the word at 800 (since 2026-12-29; D1 and the
  web before it drew a 60×30 pill behind the icon alone); iOS 26+ draws its own selected state (Liquid Glass) and
  that is the native idiom: do not redraw it. The web's 84pt height with the
  home indicator is the system's to decide. Label 12pt is the system's
  (Dynamic Type via the large-content viewer). The web's fix for its bar
  floating above the bottom edge in an installed PWA on iOS 26 (`base.css`,
  `display-mode: standalone`, WebKit bug 301108; P7.4) is web mechanism: a
  native `TabView` has no such viewport, so nothing is ported. The web's
  fade of the page into the bar's top edge (web `7ad3c23`, #176:
  `watchContentOver`, 24px of `--page` above the bar or the running
  clock, hidden while a page's ScrollFoot fades or keyboard focus is in
  `<main>`) is the system's scroll edge effect under the tab bar and its
  bottom accessory on iOS; nothing is drawn (§6.5).
- DESTINATIONS (`shell/navIcons.jsx`): `[home "/" Home, trackers "/trackers"
  Trackers, friends "/friends" Friends, you "/profile" You]`. In Swift:
  `enum Destination: Hashable, CaseIterable { case home, trackers, friends, you
  }` with `title` and `systemImage`, in `DesignSystem/Shell/Destinations.swift`.

#### Sidebar → `SidebarColumn` (`shell/Sidebar.jsx`)
The iPad navigation column: brand · the four places · New tracker (N) · the
next check-in as a dark "6 to go · Start" button (on pages other than Home) ·
your account at the bottom · the sync status. DD1, DD3, DD5.
- Swift: the sidebar column of the shell (C-14):
  `SidebarColumn(appName: String = AppInfo.name, selection: Binding<Destination>,
  badges: [Destination: Int], newTracker: (label: "New tracker", kbd: "N",
  run:), checkin: SidebarCheckin?(name:, text:, startLabel: "Start", run:),
  account: SidebarAccount?(name:, handle:, initials:, avatarURL:, run:),
  sync: some View)`, 232 wide and never dragged, 332 at the accessibility
  sizes (11's `AppSidebar`, 00 §5). `Destination` is TrackerKit's `Place`.
  `DesignSystem/Shell/SidebarColumn.swift`.
- Geometry (232 wide, `surface`, a 1pt `rule` on the right; padding 28/16/24,
  sections 24 apart): brand: the mark at 34pt (§3.6: the `checkin` tile, its
  radius 22.37% of the side, a 1pt `solidRing`, holding the stack of sheets;
  the web's `ui/BrandMark`, the app's `AppMark`), then the
  app name display 18/22 at 800 (`AppInfo.name`, "Ethogram", D-14; the
  web's `appName` default is a copy of it because `ui/` imports nothing,
  and the shell passes `constants/app.js#APP_NAME`; a DesignSystem file may
  read the TrackerKit constant directly). Nav: 44pt rows, 4
  apart, padding 0 12, radius 14, gap 12, 20pt icon, 15/20 at 700 `ink3`;
  current: `fillOn`, `ink`, 800; badge: a 22pt `ink` capsule with `onInk` 12 at
  800. Use a `List(selection:)` with `.listStyle(.sidebar)` and custom rows,
  or a plain `VStack` of buttons; either way selection is `.isSelected`.
  New tracker: 44 min, padding 0 10 0 12, radius 14, a 1.5pt `line` ring, gap
  10, `plus` 18 and "New tracker" 15 at 700, the `KbdHint("N")` at the right.
  Check-in: the name 12/16 at 700 `dim` (hidden from VoiceOver, it is in the
  button's name), then a 44pt button, radius 14, `checkinSidebar` fill,
  `checkinInk`, a 1pt `solidRing`: "6 to go" 14 at 800 on the left, and "Start
  →" (14 arrow) on the right on `checkinSidebarGo` (clear in light, the white
  pill in dark) with `checkinSidebarGoInk`. Account (pinned to the bottom with
  `.safeAreaInset(edge: .bottom)`): padding 8, radius 14, a 36pt avatar
  (Gabarito), name 14/20 at 800 and handle 12/16 at 500 `dim`, both one line.
  Sync: 12/16 at 600 `dim` under it (the shell's sync words, 11 §2.6:
  "Offline", "Offline · 3 changes to sync", "Syncing", "Syncing 3 changes";
  nothing when synced; the sidebar's show at once. The web's "Updating the
  app", said there while a new build installs behind the boot screen
  (#164, `syncWords.js#UPDATING_WORDS`), belongs to the service-worker
  update gate and is not ported: the App Store updates a native app; nor is
  its going since `2ac5180` (#172: `html[data-reveal]`,
  `SyncStatus.module.css` `words-go`, the words fading as their line
  closes over `--dur-step` before the boot screen dissolves, §5.5)). An
  account change (P9.1) puts
  the new account's name, handle and avatar here once its session is
  active, with no motion (11 §2.1).
- Accessibility: the check-in button is named in the order it reads: **"6 to
  go, Start Evening check-in"**; nav items `.isSelected` when current,
  including on the place's sub-pages (`currentSub`; the web draws both
  alike); the badge's words ("3 new", or You's "5 new notifications") in the
  item's value. Keyboard: N opens New tracker (when shortcuts are on). The
  column holds still while the detail changes (§5.5).

#### FocusBar (`shell/FocusBar.jsx`)
The top bar of a flow: the way out, progress or a title, the step count. D2,
DD2 (check-in), D8, DD4 (New tracker).
- iOS idiom: put it in the flow's toolbar rather than drawing a bar:
  `ToolbarItem(placement: .topBarLeading)` the exit, `.principal` the
  `SegmentedProgress` (or the title), `.topBarTrailing` the count (iPad: the
  context, "Evening check-in"). Wrap the flow in a `NavigationStack` inside the
  `fullScreenCover`. For the check-in: `.toolbarBackground(Palette.checkinPage,
  for: .navigationBar)`, `.toolbarColorScheme(.dark, for: .navigationBar)`.
  Also provide a drawn `FocusBar` view for places a toolbar cannot reach.
  `DesignSystem/Shell/FocusBar.swift`.
- Swift: `FocusBar(surface: .checkin | .light, layout: LayoutMode?, exit:
  FocusExit(label: "Leave" | "Cancel", accessibilityLabel: String?, run:),
  progress: SegmentedProgress?, title: String?, step: String?,
  context: String?)`.
- Phone: only a 44pt `xmark` (20) for the exit, named by its accessibility
  label (**"Leave the check-in. Answers so far are saved"**; New tracker:
  "Cancel"); the progress bar fills the middle with the count "3 of 6" (14 at
  700) at the right in a 44 slot; padding 10 below the safe area, 12 right, 6
  left (so the ring stays on screen). iPad sides: 4% of the width, 16 to 40, for
  a check-in; 3%, 16 to 32, for a light flow. iPad check-in: the exit with its word and
  `KbdHint("Esc")` ("✕ Leave Esc"), the progress (max 640) with "3 of 6"
  centred, the context at the right (15, truncating). iPad light flow (DD4):
  a 64pt `surface` bar with a hairline, the title display 18/22 at 800 in the
  middle ("New tracker"), the step at the right ("2 of 4").
- Accessibility: the step count is hidden when the progress already says it;
  Esc (`.keyboardShortcut(.cancelAction)`) runs the exit. The exit's name is
  `accessibilityLabel ?? label` at both sizes. On the iPad web bar it is now
  the button's own words, the visible word then the rest of the label as
  hidden text (**"Cancel the new tracker"**, **"Leave the check-in. Answers
  so far are saved"**), with the Esc hint outside the name and given as
  `aria-keyshortcuts="Escape"`; the spoken name is unchanged, so on iOS the
  name stays one composed label, which starts with the visible word as
  spec §8 asks.

#### StepList (`StepList.jsx`)
The steps of an iPad flow beside its form. DD4: What kind · Details · Goal ·
When and who.
- Swift: `StepList(steps: [FlowStep(id:, title:, value: String?, state: .done |
  .current | .todo, onSelect: (() -> Void)?)], label: "Steps", changeLabel:
  "Change it")`. Hidden in compact width (the FocusBar's "2 of 4" carries it).
  `DesignSystem/Shell/StepList.swift`.
- Geometry: rows min 60, padding 8/10, radius 16, gap 12, 4 apart: a 30pt disc
  (to come: a 1.5pt `lineField` ring with the number in `dim`, 14 at 800; done:
  `fillOn` with a 14pt check in `ink`; current: `ink` with `onInk` number), the
  title 15/20 (to come: 700 in `dim`; done and current: 800 in `ink`) and the
  chosen value 13/18 at 500 `dim` under it ("An amount"). Current: a `surface`
  card with a 2pt `ink` inner ring. Done rows with `onSelect` are buttons
  (hover/focus `fill`); the done check is 14pt at stroke 3.2.
- Accessibility: a container labelled **"Steps"**; each step reads
  `"Step \(n)" + (done ? ", done" : "") + ": " + title` ("Step 1, done: What
  kind", "Step 2: Details"); a done step that goes back is named
  `"\(title)" + (value.map { ": \($0)" } ?? "") + ". \(changeLabel)"`
  (**"What kind: An amount. Change it"**); the current step `.isSelected`.

---

## 10. Every user-visible string the primitives own

Copy is normative (spec §7: sentence case, no exclamation marks, no em dashes
in UI copy, units after values, the three visibility words exactly). These are
the defaults the primitives supply; screens pass the rest. Keep them in one
`DesignStrings` enum (or a String Catalog with these as the English source) so
they are never retyped. `•` marks text a reader hears but that is not drawn.

| Primitive | String | When |
|---|---|---|
| Swatches | Colour | the group's default name |
| Swatches | Brick, Slate, Mustard, Moss, Plum, Kraft, Grey | each swatch's name and tooltip |
| Swatches | Any colour | the last circle's tooltip (`DesignStrings.anyColour`); its name is the caller's: "Any colour", "Any colour, #C2267A chosen" |
| PickGroup, AmountInput, CountInput | Quick picks | the picks group's name |
| AmountInput | Log 5.9 km | default Log label (`Log <value>[ <unit>]`) |
| AmountInput, Stepper | 0.1 km less • / 0.1 km more • | default nudge names (`<step>[ <unit>] less/more`), e.g. "1 km less", "1 less" with no unit; the step at its own places even when `decimals` keeps more ("0.1 km less" with `decimals: 2`, `ddecb23`) |
| AmountInput, CountInput, Stepper | 5.9 km • | the adjustable value (`<value>[ <unit>]`; CountInput has none without a unit) |
| CountInput | One less • / One more • | nudge names |
| CountInput | Log 6 glasses | default Log label |
| DayPicker | Day • | the legend (hidden) |
| DayPicker | Today, Yesterday, Pick a day | the chips |
| DayPicker | Which day | the date field's label |
| StarRating | Stars • | the default name (web `7ad3c23`); 14's sheets pass their label's words, "Your stars" |
| StarRating | No stars • / ½ star • / 1 star • / 1½ stars • / 2 stars • … 4½ stars • / 5 stars • | its value read aloud, and a read-only row's name (`A11yText.starText`, §13; "½" is U+00BD) |
| Field | · | between a label and its note ("How precise · fixed once you log") |
| TextArea, NoteInput | 1 character left / 40 characters left | the count, in the last 20% (or always with `showCount`) |
| SearchField | Search • | default field name |
| SearchField | Clear search • | the clear button |
| Chip | Remove 5 km • | an editable chip's remove button (`Remove <text>`, else "Remove") |
| Section | See all, Groups and challenges • | the action's name gets ", <title>", unless its words already hold the title ("All settings" under Settings stays "All settings") |
| BackLink | Back to Friends • | the back link's name ("Back to " + the visible word) |
| Skeleton | Loading • | default LoadingRegion announcement |
| Empty (`live`) | No trackers yet. Make one, or pick from the ideas • | the announcement: title and message joined with ". " (the message only when it is plain text) |
| Toast | Dismiss • | the close button |
| Toast | Error: • | before an error toast's message |
| Toast region | Messages • | the region's name (was "Notifications" before `71efad6`: the bell and the Notifications page already say that) |
| Sheet | Close • | the close button |
| FeedCard (a plain `more` button) | More • | its default name; `Menu` itself has no default label, screens always pass one ("More: mute or report", "More: report or block Sam") |
| MiniBars, MiniLine | Monday 8, Tuesday nothing, Sunday not yet • | composed chart text; "Day 1" when no names |
| DayBoxes | 5 of 6 days done, today not yet • | composed text; "steps" when any box is todo |
| Ring | 5 of 8 today • | composed text; with a unit "5 of 8 glasses today" |
| TrendLine | From 72.0 to 71.4 • / No entries yet • | composed text |
| MonthGrid | October: entries on the 2nd, 4th, 7th. Today is the 18th • / no entries yet • | composed text (month name prefix only when given) |
| HBar | Fiction 58%, Non-fiction 30% • | composed text (stacked) |
| RouteLine | Route • | the image's name when the caller gives none (nil or empty; `ddecb23`); callers pass 09's `Workout.routeLabel(_:day:distance:)`, "Route of the run on Saturday, 10.2 km" |
| Tile | , off your profile • | after the title when off the profile |
| Ledger | This week | the summary column's head |
| Ledger | Nothing • Done • A note • Still to come tonight • , so far • Not yet • , off your profile • | hidden cell and name words |
| FeedCard | On | before a note's tracker ("On Run") |
| FeedCard | Logged • | the items list's name |
| FeedCard | Like • / Like, 1 like • / Like, 3 likes • | the like button |
| FeedCard | Replies • / Replies, 1 • | the replies button |
| FeedCard (read only) | 1 like • / 4 likes • / 1 reply • / 2 replies • | a read-only figure's words (signed out); nothing with no count |
| FeedReplies | Reply | the send button |
| FeedReplies | Reply to Mira (prompt and name) / Reply | the reply field |
| FeedReplies | Replies are public, like the check-in. | the privacy line under the field |
| Standings | You | your avatar's word |
| Standings | Rank 3 • | before each rank |
| LevelCard | Level 9 Committed / 340 XP to 10 | drawn (the XP in the locale's digits, "1,140 XP to 4") |
| LevelCard | Level 9, Committed. 340 XP to 10. • | the default name with a target (was "… 340 XP to level 10" before `71efad6`); the note follows, "… 10. 23 days checked in." |
| Progress | Check-in progress • | the bar's name |
| Progress | Question 3 of 6 • / Step 2 of 4 • | the value (check-in / a flow) |
| Progress | 3 of 6 | the printed count (hidden from VoiceOver) |
| CheckinHero | 6 to go / Next at 20:30 / Nothing due / One is waiting / 3 are waiting / 2 of 3 today / One left from last night / 2 left from last night | the big line per state |
| CheckinHero | Start / Start now / Answer now / Answer it now | Start per state (due and partial: Start) |
| CheckinHero | In the order it will ask • | the queue's name |
| CheckinHero | or press Space | the iPad key hint line (hardware keyboard only) |
| CheckinCatchUp | One left from last night / Answer it now / Let it go | defaults |
| CheckinCard | Off your profile | the pill |
| CheckinCard | Back / Add a note / Later | the foot |
| CheckinCard (`position`) | Question 3 of 6 • | the question's hidden description; the screen passes it |
| CheckinPanel's column | About Mood • | the column's name (`About <tracker>`; the screen's, was "Context") |
| RatingInput | Awful, Low, Okay, Good, Great | default words; each named "4, Good" • |
| RepeatForm | Log the same again / Change it first | defaults |
| YesNoInput | Yes / No, not today | defaults |
| NoteInput | Log | default |
| ClockFace | Start / Stop / Category • / Time • | defaults (Category names the picks; Time prefixes the timer's spoken name) |
| ClockFace | 0:42, 12:05, 1:06:12 / 1 hour 6 minutes 12 seconds • / 0 seconds • | the elapsed and its spoken form |
| UndoStrip | Undo / Add a note | defaults |
| CheckinQueue | Now / Done / Change it • / , done • | defaults ("Water, 8 of 8. Change it") |
| Inspector | Close panel • | the close button |
| TabBar / Sidebar | Home, Trackers, Friends, You | the four places, in this order |
| TabBar / Sidebar | Main • | the nav's name |
| TabBar / Sidebar | 99+ / , 3 new • | badge text and its words (the shell passes You's as "1 new notification" / "5 new notifications") |
| Sidebar | Ethogram | the brand: `AppInfo.name` (D-14) |
| BackLink (`link`) | What is Ethogram? | the words 11 passes on a cold public page on iPhone (`"What is \(AppInfo.name)?"`) |
| Sidebar | New tracker | the button |
| Sidebar | Start / 6 to go, Start Evening check-in • | the check-in button |
| FocusBar | Leave / Cancel / Esc | the exit and its key hint (screens pass "Leave the check-in. Answers so far are saved" •) |
| StepList | Steps • / Change it • / Step 1, done: • | defaults |
| PrivacyNote (space) | the not-encrypted sentence | `SpaceCopy.notEncrypted` (`SPACE_COPY.notEncrypted`), verbatim: "A space limits who can ask for the data. It isn’t encrypted: the server that hosts your account, and any app you sign in to, can still read it." (D-8, decided 2026-10-20; curly apostrophe) |

---

## 11. Verification on iOS

The web verifies the design system with a gallery and four scripts. Their iOS
equivalents:

| Web | iOS |
|---|---|
| `ui-gallery.html` (sections 00-Tokens … 24-Shell) | `DesignGallery` (DEBUG builds only, reachable from a hidden row in You › Settings or a launch argument): one page per web section (Tokens with every token in the current theme and the text-on-surface contrast table; Actions; Choosing; Fields; Lists; Overlays; Data; Tiles; Check-in; Social; Shell), using Alex Rivera's sample week from `src/ui/gallery/alexWeek.jsx` as fixtures. Since `71efad6` the web's pages also show: ListRow with a long handle in a 300pt rail and PageHeader and SolidHero with a cold link's `back.link` (Lists); Tile actions held and busy (Tiles); CheckinCard with `position` and the panel column named "About Mood" (Check-in); FeedCard read only as a visitor sees it, the likes as a figure (phone) and both figures over a read-only thread (iPad) (Social). Since `ddecb23` (sections 20 to 23): RouteLine on a tile's tint (brick, `.md`, "Route of the run on Saturday, 10.2 km" with "Run" and "27.5 km this week"), on a page's surface (moss, `.lg`, "Route of the ride today, 24.3 km") and small in a History row (slate, `.sm`, beside "Sat 17" and "10.2 km · 52:10 · 5:07 /km"), the last two on a `surface` panel that sets `routeHole` `.surface`, the gallery's LOOP projected into 64×48 pad 5, 160×100 pad 7 and 320×180 pad 10; ProgressBar's `.tint` on a tile ("This month", 47.6 of 80, "At least 80 km") and on each label (30, 40 … 90 of 100); metric tiles on a Board named "Metrics" ("This week’s distance" 42.3 km, "At least 60 km", with a bar; "Pace" 2:31 "/km", "This month · at most 2:30 /km"; and loading, `Loading` named "Loading the figures" round "Speed" with a pending figure and "All time · at least 25 km/h") (Data); TrackerRow with its metric lines (Run, Ride and a Weight row without) (Tiles); AmountInput's long figures, "157.4" lb, "10.00" and "100.00" km, on a card and on a page (Check-in); FeedCard with a public route as its `media`, "Route of the run today, 12 km" (a second made-up line, an out-and-back of 140 points projected into 160×100 pad 7, brick, `.md`, `.surface`; on the phone and on the iPad card) (Social). Since `7ad3c23`: ProgressBar with a mark (Data: "With a mark: where the pace stands today (D-30)", moss on its solid, "7" beside "of 24 books", 7 of 24 with the mark at 0.42, then "17 books to go, 3 books behind the pace for 31 Dec."; "A mark past the fill, on a panel", slate on a surface, "So far", 19 of 24 with the mark at 0.7); the star rating (Choosing: the demo "Star rating", its note "Books and Films (D-31): a slider in half stars, as Bookhive and Popfeed keep 1 to 10. Arrows a half, Page Up and Down a whole star, digits that many, Delete none; a press on a star’s left half gives the half.", a plum `StarRating` from 7 named "Your stars", and a kraft read-only `.sm` at 9 beside "Read only, a row’s figure: 4½ stars."); the scroll edges (Shell: the group "Scroll edges", in two phone frames a list of the twelve kinds, "Yes or no", "A count", "An amount", "A rating", "Time spent", "Notes", "A form", "A workout", "A project", "A game", "Books", "Films", above a ScrollFoot holding a full "Next" button, captioned "A flow's foot with the arrow (New tracker, first run)" and "A sticky Save: the fade alone"; a panel of the same words that scrolls, "A panel that scrolls (a sheet's body, the inspector)", and a row of them as cards that scrolls sideways, "A row that scrolls sideways (groups, the ledger, a scorecard)"). On iOS the first Shell frame passes a `hint` and shows the flashing indicator, not an arrow (§6.5), so its caption reads "A flow's foot (New tracker, first run)" and the group's note leaves out its clause on the arrow ("with hint, an arrow rises above it while a lot is hidden and the page hasn't moved, bobs twice, and goes at the first scroll"). Mirror them, and add a page or a toggle that presses a toggle action so the done mark plays, and a ProgressBar whose value a button moves |
| per-primitive examples | `#Preview` for every primitive in light and dark, at `.large` and `.accessibility3` Dynamic Type, iPhone and iPad layout (`.environment(\.layoutMode, …)`) |
| `scripts/design/check-tokens.mjs` | `swift test` in TrackerKit: `ContrastTests` (§3.7) and completeness; plus a lint (`DesignSourceTests`) failing on a colour written outside `DesignSystem/Tokens/`: `Color(red:`, `UIColor(red:`, `#colorLiteral`, a hex. One a person picked, held in a variable, isn't written (`Color(hex: pick.hex)`, D-37); a preview that needs one takes `TrackerLabel.ownSample` |
| `scripts/design/check-controls.mjs` (names, 44px targets, focus rings, modality, menus, radio groups, sliders) | an XCUITest per gallery page and per screen calling `XCUIApplication().performAccessibilityAudit()` (iOS 17+: contrast, hit region, element description, Dynamic Type, clipped text, traits), plus targeted UI tests for the adjustable number (AmountInput takes "5.9", "12", "7.35"), RatingInput (arrows never select), sheets (VoiceOver focus in, Esc closes), and since `7ad3c23` StarRating, mirroring `choosingMore()` (check-controls L671 to L690): "Your stars" reads "3½ stars"; then, on an iPad with a hardware keyboard (`typeKey`), → "4 stars", Page Down "3 stars", End "5 stars", Home "½ star", "4" "4 stars", Delete "No stars"; a tap at a quarter of its width (`coordinate(withNormalizedOffset: CGVector(dx: 0.25, dy: 0.5))`) "1½ stars"; the read-only one an image named "4½ stars"; and `increment()` / `decrement()` (VoiceOver's swipes) a half star each way |
| `scripts/design/shoot-gallery.mjs`, `scripts/preview/shoot.mjs` | snapshot tests (e.g. swift-snapshot-testing) of every gallery page and screen at iPhone 390 and iPad 1366 widths in both themes, compared by eye with `docs/design/artboards/png/` and recorded as references |
| check-controls' `SMALL_OK` (the Ledger's 37px row names, owner-kept on the web) | the audit's hit-region issue for a Ledger row name is expected only if 00 §8 I-30 keeps the 37pt pitch; then ignore that one issue by element in the audit's handler, with the reason, and nothing else |
| P7.3's harness passes (`--axe`, `--aria`, `--focus-walk`, `scripts/preview/a11y-report.mjs`) | not ported (web tooling). Their iOS counterparts: the per-screen `performAccessibilityAudit()` above, Xcode's Accessibility Inspector for the tree, and a Full Keyboard Access walk on an iPad by hand (no stop without a focus effect, none under the tab bar, a toolbar or a staying toast, no trap) |
| `--motion <ms,...>` frames mid-transition (P7.4) | not ported; check the step slide and the iPad place crossfade by eye in the Simulator with Slow Animations, and once with Reduce Motion on; since `ddecb23` also the done pop and check, a bar's moving fill, a toast going and the undo strip's words (§5.5); since `7ad3c23` a ScrollFoot's fade and a box's edges coming and going as the page scrolls, at both ends, and lifting when a hardware keyboard connects (§6.5). The `2ac5180` reveal frames (`--updating reload --motion`, `<name>-reveal-<ms>ms-…`) have nothing to check on iOS (§5.5) |
| fonts loaded (`data-gallery-ready`) | a DEBUG assertion at launch that every PostScript name in §4.1 resolves |

---

## 12. Known gaps carried over, and open questions

Carried over from `src/ui/README.md` "Known gaps" (they apply to the port
unless noted):

1. **Not drawn, needs review:** the yes/no, count, note and clock cards, and the
   hero's upcoming, waiting, partial and catch-up states (built from spec §5
   and §10.3; spec §10.3 at `71efad6` also lists the choice, project and game
   cards, whose inputs are the screen specs').
2. **Selected and current states rest on low-contrast fills** (WCAG 1.4.11):
   Segmented's raised segment on its track (1.13:1 light, 1.29:1 dark on the
   phone's `fill` track; 1.19:1 and 1.22:1 on iPad's `fill2`); the other cues
   are weight 800 and `dim`→`ink` on phone (2.66:1, 2.11:1; iPad's `ink3`→`ink`
   is 2.03:1, 1.56:1; recomputed at `71efad6`, unchanged). **Still open on
   the web** (spec §10.20, which now names the current TabBar and Sidebar
   pill too, and §10.25: the P7.3 accessibility pass left it to the owner):
   a 2pt ink ring or underline on the selected segment, or accept weight plus
   colour as a spec §10 override. The port's choice is 00 §8 I-30. (The
   TabBar and Sidebar pills are moot on iOS: native TabView and sidebar
   selection.)
3. **Ledger row-name links are 37pt tall** (DD1's row pitch), under 44.
   **Decided for the web** (owner, 2026-10-20; spec §10.12, `src/ui/README.md`
   Known gaps, check-controls' `SMALL_OK`): they stay 37px, because the week
   ledger is a desktop list read with a pointer and 44 would put 12px between
   rows. On iOS the ledger is iPad's, and iPad is touch-first, so the web's
   reason does not carry over by itself; the port's choice is 00 §8 I-30.
4. **Composed, not primitives:** D0b's compact time field in a checkbox row (on
   iOS a compact `DatePicker(.hourAndMinute)` as the Checkbox's trailing), D16's
   "12 badges" stack (RowIcons in a row), D3's "Check-in streak 24 days" stat
   card and DD5's challenge promo (`ConceptCard(tone: .tint)`).
5. **Rounded to tokens:** field values and pick labels 16 (artboards 17), the
   primary button 20 (D7 19), fields 52 (D8 50).
6. **The unchecked radio ring** uses `faint` (no dedicated control-ring token).
7. **Dashed marks** are counted to the box (`DashedOutlineGeometry`), finer than
   the artboards' dasharray.
8. **Sheet drag-to-dismiss** (missing on the web): fixed by the native sheet.
9. **Menu placement** (not portaled, no flip on the web): fixed by native `Menu`.
10. **CheckinCard** animates in on appear only; swapping and exit are the
    screen's.
11. **Tile** has no project-steps chart of its own: DayBoxes with `todo`.
12. **Sidebar brand** is `AppInfo.name`, "Ethogram" (D-14).
13. **A badge's words** on the web follow the item's word in a hidden span of
    their own, so a reader hears a space before the comma ("You , 5 new
    notifications", spec §10.25). Moot on iOS: the label is one composed
    string.
14. **The desktop toast band** (spec §10.25, open for the owner on the web):
    at least 280 wide, so between 1000 and about 1240px, and on a page with
    no main column, a brief toast reaches over the end of the main column for
    its moment. The iPad placement in §9.7 follows the web; if the owner
    picks a narrower toast or a marked column on every page, follow it.
15. **Motion needs a device check** on the web too (P7.4's log: Safari's view
    transitions and the iOS-PWA tab bar fix wait on a device). On iOS the
    native push, pop and cover need none; the step slide and the iPad place
    crossfade do (§11).
16. **The scroll edges on iOS** (§6.5, web `7ad3c23`). Four differences
    from the web, each decided in §6.5: the tab bar's and the toolbars'
    fade is the system's scroll edge effect, not drawn; the flow's arrow
    is not drawn (the scroll indicator flashes instead); the fades and
    masks lift while a hardware keyboard is connected, not only while
    keyboard focus is on the page; and a box's position is held to its
    scroll range, so a bounce reads as the end it passed (the web's
    `|position|` is there for right-to-left). The SwiftUI they rest on
    (`onScrollGeometryChange`, `scrollIndicatorsFlash`, a mask over a
    focus effect, the system's effect beside a safe-area inset) has its
    declarations in 23 §6.6 (Apple's DocC, 2026-12-18); its behaviour is
    23 §6.6's device checks 1 to 7, which A4.2 runs.

Open questions for the owner (iOS-specific; the coordinator should not guess):

1. **Icons.** Recommendation: tracker glyphs stay custom (exported from
   `icons.jsx` as template vector assets), UI glyphs become SF Symbols (§7). The
   alternative is all-custom for an exact match with the web.
2. **iPad portrait as "desktop".** Recommendation: regular width = sidebar
   layout (iPad portrait 744 to 1032pt gets the sidebar, which the web's 1000px
   rule would not). Confirm.
3. **Tab bar look.** Recommendation: the native iOS 26+/27 tab bar (Liquid
   Glass, the system's selected state) instead of redrawing the 60×30 pill.
   Confirm, or ask for the drawn pill.
4. **Liquid Glass.** System chrome (tab bar, toolbars, sheets at partial
   detents) takes glass on iOS 26 and later; Concept D content stays flat. A
   fully flat app would need `.presentationBackground` everywhere and a custom
   tab bar. Confirm the split.
5. **Number formatting.** The web formats with a fixed decimal point
   (`toFixed`) and reads what is typed as the viewer's locale writes it (04 §2.12.1). iOS idiom is the user's locale
   ("5,9 km" in many locales). Recommendation: locale-aware display
   (`FloatingPointFormatStyle` with the step's fraction length), tolerant
   parsing. Spec §7 only says times and dates follow the locale.
6. **D-8, the not-encrypted sentence. Settled** (owner, 2026-10-20; 00 §8
   I-1): the constant now reads "A space limits who can ask for the data. It
   isn’t encrypted: the server that hosts your account, and any app you sign
   in to, can still read it." (`src/constants/spaces.js`, curly apostrophe),
   and `SpaceCopy.notEncrypted` is that string.
7. **Haptics setting.** Concept D's Settings page already has it: **"Vibrate
   on a tap"** (`screens/settings/SettingsRows.jsx`, the full Settings page
   only, and only where the device can vibrate), stored in the synced
   `preferences.haptics` (absent ⇒ on). Recommendation: show the same row on
   iOS (every iPhone can) and gate every `.sensoryFeedback` on it (§5.7). Open
   only whether the iPad, which has no haptics, hides the row.
8. **Font verification.** Answered 2026-12-22 (§4.1): the names resolve and
   Gabarito carries `tnum`.
9. **Line height.** Answered 2026-12-22 (§4.2): `lineHeight(.exact(points:))`.
10. **Dynamic Type caps** on the 96/84/76pt numbers (§4.4: capped at
    `.xxxLarge` with scale-down). Confirm that is acceptable for accessibility
    review. The web has nothing to follow here: it has no Dynamic Type, and
    P7.3's rules ask only that readings reflow at 320px (spec §8, WCAG
    1.4.10). 00 §8 I-30.
11. **The launch screen colour** (§3.6): the web's installed-app splash is
    the check-in ink in both themes (P7.2); iOS keeps the page colour per
    appearance, since an asset colour set has both. Confirm, or ask for the
    ink.
12. **How the done check draws in** (§5.5, web `ddecb23`; I-73). The
    web reveals the check left to right with a clip (`doneTick`). The
    check is the SF Symbol `checkmark` (§7), which since iOS 26 can draw
    itself along its stroke (`.symbolEffect(.drawOn)`) **[unverified on
    the iOS 27 SDK; not compiled]**. Default: the mask, which matches the
    web frame for frame; the symbol effect is the native alternative if the
    owner prefers it (its timing is the system's, not 300ms ease-out).
13. **Metric lines read in the row's name** (§9.9, web `ddecb23`;
    C-190). The web reads them as a separate list after the row and
    its action; iOS folds them into the row's open element, so a row stays
    two elements (12 §2.8). The spoken form puts ", " where the drawn line
    has " · ". Recorded as a ruling to confirm, not a question, since 12
    already depends on it.

---

## 13. What lives in TrackerKit (pure, testable)

Everything here is plain Swift (no SwiftUI, no UIKit), runs on Linux, and gets
unit tests. Views call it; it never calls views.

**Tokens and colour** (built in K1.4, `Sources/TrackerKit/DesignTokens/`;
the names below are the built ones)
- `RGBA` (`init(_: UInt32, a:)`, `init?(hex:)`, `RGBA.over(top:bottom:)`
  and `over(_:)` for alpha compositing, `RGBA.mix(_:_:fraction:)` for sRGB
  `color-mix`, `rounded()` with `jsRound`, `hexString`), `ThemedColor` (with
  `ThemedColor.Theme`), `NeutralTokens` (every value in §3.2, `byCSSName`,
  and §3.5's four shadow colours) and `LabelTokens` (§3.3: `LabelRole`,
  `LabelColors`, `colors(_:)`, `color(_:_:)`, `ringWidth(_:)`), the last
  two generated by `ios/Tools/export-tokens.mjs`; `Contrast.luminance(_:)` and
  `Contrast.ratio(_:_:)` (this file's old `contrastRatio`), `Contrast.text`
  4.5 and `Contrast.ui` 3, `Contrast.color(_:theme:label:)` and
  `color(stack:theme:label:)` (a CSS token, or a stack, to a colour).
- `DesignMetrics`: radii, space, sizes, durations, easing control points (§5;
  since `71efad6` also `rise`, `sink`, `push`, `step`, `tab` and the
  `settle` curve, §5.5; since `ddecb23` the done mark's `donePopScale` 1.08
  and `donePopPeak` 0.4 of `step`, and the strip's and the toast's
  `stripRise` 4 and `toastSink` 8; since `7ad3c23` the scroll edges'
  `fadeEdge` 24 and `fadeFoot` 32, §5.3, §6.5).
- The precomputed composites of §3.4 as `Contrast.composite(_ kind:
  LabelComposite, label:, theme:)`, tested against the generated table
  (bit-identical) and §3.4's (the rounded hex, exactly).
- `ContrastPairs`: the §3.7 list as data (`all`, 122 `ContrastPair`s;
  `evaluate(_:theme:label:)` measures one, `checks(_:)` gives the 520
  `ContrastCheck`s), iterated by `ContrastTests` against the generated
  `TokenOracle`; the iOS-only
  `l.mark` on `sunken` pair (§3.7, C-191) is a separate list,
  `iosOnly`, so the parity count stays 520; `decorative` the printed,
  never asserted pairs.
- Built since: `DesignMetrics` (above) and the rest of this section
  (`ChartGeometry` in parts, `A11yText`, `StepValue`: §2's tree).

**Labels and glyphs** (04's and 05's, listed here because the design
system draws them; C-23, C-24)
- `TrackerLabel` (the seven named, Swatches order, or a hex of the owner's
  own; `displayName`, `custom(_:)`, `isCustom`) and
  `TrackerLabels` in 04's `Util/Labels.swift` (built in K1.4, D-37):
  `labelOf(_ raw: String?) -> TrackerLabel?` (ids, a hex beginning with `#`
  as itself; "grey"/"gray"/"none" and anything unread are nil),
  `colorIdOf(_:) -> TrackerLabel` (`labelOf ?? .grey`,
  what a view paints) and `labelName(_:)`.
- `CustomColor` (`DesignTokens/CustomColor.swift`, §3.3.1): a hex's fifteen
  roles in both themes; `LabelTokens.colors(_:)` answers either kind.
- `TrackerGlyph.emoji(for:kind:)` (05; §7.1) and `TrackerPickers.swift`
  (`EmojiPick`, `EmojiPickerWords`, `ColourPick`, `ColourPickerWords`,
  `DetailsMark`: what the two sheets and the Details fields hold and say,
  12 §10.4.1 and §10.4.2).
- 05's `TrackerGlyph.name(for:kind:) -> GlyphName` (port of
  `utils/trackerGlyph.js#glyphNameFor`: emoji code points, name words in
  fixed order (`film` after `book` since `7ad3c23`), a workout's sport, a
  Books or Films tracker's `book` or `film` (14's `Library`), `plug` for a
  connected number, input method, substrate, fallback `amount`).
  `GlyphName` is a TrackerKit `String`-backed enum of the 21 tracker glyph
  names (§7, `run` … `plug`, the web's `TRACKER_GLYPHS` at `7ad3c23` with
  `film` between `project` and `plug`); TrackerKit cannot see the app's
  `ConceptIcon` (which owns `Image`), so the app maps
  `ConceptIcon(rawValue: name.rawValue)!` and a test asserts every
  `GlyphName` case has a `ConceptIcon`.

**Text that primitives compose** (`A11yText`, `DesignStrings`)
- `initials(of:)` (Avatar).
- `formatElapsed(seconds:)` and `spokenDuration(seconds:)` (ClockFace): both
  take `max(0, floor(seconds))` (nil/NaN → 0). Vectors (run against the JS):
  0 → "0:00" / "0 seconds"; 42 → "0:42" / "42 seconds"; 725 → "12:05" / "12
  minutes 5 seconds"; 3972 → "1:06:12" / "1 hour 6 minutes 12 seconds"; 3600 →
  "1:00:00" / "1 hour"; 59.9 → "0:59"; −5 → "0:00"; 86399 → "23:59:59" / "23
  hours 59 minutes 59 seconds" (singular "hour"/"minute"/"second" only for 1).
- `charCountText(length:, max:)`, `countShows(length:, max:, always:)`
  (TextArea, NoteInput): `countShows` is false without a `max` (nil or 0),
  else `always || max − length ≤ ceil(max × 0.2)`; the text uses
  `max(0, max − length)`. Vectors: (39, 40) and (32, 40) show, (31, 40) does
  not; (4, 5) shows, (3, 5) does not. `length` is the JS string length
  (UTF-16 units: `text.utf16.count`), as `maxLength` on the web counts.
- `badgeText(n)` ("99+") and `badgeWords(n)` ("3 new") (TabBar, Sidebar):
  `badgeText` is `n > 99 ? "99+" : "\(n)"`; `badgeWords` is `"\(n) new"` for
  `n > 0`, else ""; a badge shows only for `n > 0` and its words follow the
  item's name after ", ".
- `likeLabel(count:)`, `repliesLabel(count:)` (FeedCard), and
  `feedFigureText(count:, one:, many:)` for the read-only figures
  (`FeedCard.jsx#Figure`): `nil` for a nil count (nothing drawn), else
  `"\(count) \(count == 1 ? one : many)"`. Vectors (run against the JS at
  `71efad6`): likes nil → nil, 0 → "0 likes", 1 → "1 like", 4 → "4 likes";
  replies 0 → "0 replies", 1 → "1 reply", 4 → "4 replies".
- `sectionActionName(label:, title:)` (SectionBlock, `Section.jsx#Action`):
  `"\(label), \(title)"` when `title` is non-empty and `label.lowercased()`
  does not contain `title.lowercased()`, else `label`. Vectors (run against
  the JS): ("See all", "Groups and challenges") → "See all, Groups and
  challenges"; ("All settings", "Settings") → "All settings"; ("See all",
  "") and ("See all", nil) → "See all"; ("Edit", "Settings") → "Edit,
  Settings"; ("SEE SETTINGS", "settings") → "SEE SETTINGS"; ("Settings",
  "All settings") → "Settings, All settings".
- `levelSummary(level:, title:, xpToNext:, nextLevel:, locale:)` and
  `levelLinkName(summary:, note:)` (LevelCard, §9.10): `xp` is `xpToNext`
  formatted with `locale`'s grouping; an empty `title` counts as none.
  Vectors (run against the JS at `71efad6`, `toLocaleString(locale)`):
  (9, "Committed", 340, 10) → "Level 9, Committed. 340 XP to 10.", drawn
  "340 XP to 10"; the same with note "23 days checked in" → link name
  "Level 9, Committed. 340 XP to 10. 23 days checked in."; (9, "Committed",
  340, nil) → "Level 9, Committed. 340 XP to 10."; (3, "Sprout", 1140, nil)
  en-US → "Level 3, Sprout. 1,140 XP to 4.", drawn "1,140 XP to 4"; de-DE →
  "Level 3, Sprout. 1.140 XP to 4."; (9, "", nil, nil) and (9, nil, nil,
  nil) → "Level 9."; (12, "Dedicated", 0, 13) → "Level 12, Dedicated. 0 XP
  to 13." (0 is printed). The old vectors ("… 340 XP to level 10", no
  period) are retired.
- `heroHeadline(state:, remaining:, done:, total:, nextTime:)` and
  `heroStartLabel(state:)` (CheckinHero).
- `progressValueText(current:, total:)` ("Question 3 of 6") (Progress).
- `sidebarCheckinLabel(text:, startLabel:, name:)` (Sidebar).
- `stepAccessibilityName(title:, value:, changeLabel:)` and the "Step 1, done:"
  prefix (StepList); `queueDoneLabel(name:, reading:, selectLabel:)`
  (CheckinQueue).
- `ordinal(_ n:)` and `monthGridText(monthName:, done:, today:)` (MonthGrid):
  `n % 100` in 11…13 → "th", else by `n % 10` (1 "st", 2 "nd", 3 "rd", other
  "th"). Vectors: 1st 2nd 3rd 4th 11th 12th 13th 21st 22nd 23rd 101st 111th
  112th. `done` is de-duplicated and sorted ascending first: ("October",
  [7, 2, 4], 18) → "October: entries on the 2nd, 4th, 7th. Today is the 18th";
  (nil, [], 0) → "no entries yet"; ("October", [], nil) → "October: no entries
  yet".
- `barsText(values:, labels:, today:, pending:, format:)` (MiniBars, MiniLine),
  `dayBoxesText(days:, noun:)`, `ringText(value:, max:, unit:, locale:)`,
  `trendText(values:, format:)`, `hbarText(segments:, total:)`.
- `ledgerRowText(cells:, days:, summary:, words:)` and the `LedgerWords`
  defaults.
- `TrackerRowDetails` (`lines: [Line(id:, label:, text:, target:)]`,
  `more: String?`; web `ddecb23`, TrackerRow's `details`, the type 05's
  `boardTiles.metricLines` returns, C-193), `detailLineText(_ line:)` (the drawn line:
  `"\(label) \(text)"` + `" · \(target)"` when there is one) and
  `trackerRowSpokenName(name:, subtitle:, details:)` (§9.9): the name, the
  subtitle when non-empty, each line as `"\(label) \(text)"` + `", \(target)"`,
  then `more` (only when there are lines, as the web draws it), joined
  with ", ". Vectors (node, `scratch/rowlines.mjs`, the
  gallery's `21-Tiles#MetricRows`): Run → drawn "This month 47.6 km",
  "Longest day 12.1 km · at least 10 km", spoken "Run, 14.1 of 20 km this
  week, This month 47.6 km, Longest day 12.1 km, at least 10 km"; Ride →
  drawn "This week’s distance 41.3 km · at least 60 km", "Longest ride
  52.4 km", "Speed 24.6 km/h · at least 25 km/h", "and 2 more", spoken
  "Ride, 2 sessions this week, This week’s distance 41.3 km, at least 60
  km, Longest ride 52.4 km, Speed 24.6 km/h, at least 25 km/h, and 2 more";
  Weight (no details) → "Weight, 71.4 kg today"; no subtitle and `lines:
  []` → "Run" (empty lines are no details, as the web's `lines.length`
  test), and so is `lines: []` with `more: "and 2 more"` (no `more`
  without lines).
- `starText(_ v: Double?) -> String` (StarRating, §9.4; web `7ad3c23`,
  `StarRating.jsx#starText`; an `Int?` overload calls it): `n =
  jsRound(v ?? 0)` (nil and NaN read as 0), "No stars" when `n < 1` or `n
  > 10`, else the whole stars `n / 2` (left out when 0), then "½" (U+00BD)
  when `n` is odd, then " star" when `n ≤ 2`, else " stars". It is 14's
  `starWords` with "No stars" where that says nothing (the web's too since
  25 December 2026). Vectors (node, `scratch/stars.mjs`, the function
  cut from `StarRating.jsx` and run as is; group "starText(v)"): 0, nil and
  NaN → "No stars"; 1 → "½ star"; 2 → "1 star"; 3 → "1½ stars"; 4 → "2
  stars"; 5 → "2½ stars"; 6 → "3 stars"; 7 → "3½ stars"; 8 → "4 stars"; 9
  → "4½ stars"; 10 → "5 stars"; 11 and −1 → "No stars"; 2.4 → "1 star";
  2.5 → "1½ stars"; 3.5 → "2 stars" (a tie rounds up); 0.5 → "½ star";
  0.49 → "No stars"; 10.4 → "5 stars"; 10.5 → "No stars".

**Geometry and values**
- `StepValue` (AmountInput, CountInput, Stepper; the three copy one
  algorithm on the web):
  - `decimals(ofStep:)`: the digits after the point of the step as JS
    `String(step)` prints it, or the exponent of an `e-` form (`0.1` → 1,
    `0.25` → 2, `1` → 0, `1e-7` → 7). Swift's `"\(step)"` differs ("1.0",
    "1e-07"), so strip a trailing ".0" and read the digits after "e-".
  - `round(_ v:, toStep:, min: = 0, max: = nil)`: `q = Double(String(format:
    "%.6f", v / step))`, `x = jsRound(q) * step` where `jsRound(t) = (t +
    0.5).rounded(.down)` (JS `Math.round` rounds a tie toward +∞; Swift
    `.rounded()` rounds it away from zero, which differs below 0), then `x =
    Double(String(format: "%.\(decimals)f", x))`, then clamp to `min` and `max`
    when set. The grid starts at 0, not at `min`. Vectors (run against the JS):
    (7.35, 0.1) → 7.4; (7.349999, 0.1) → 7.3; (0.30000000000000004, 0.1) →
    0.3; (5.25, 0.5) → 5.5; (2.5, 1) → 3; (3.5, 1) → 4; (−2, 1) → 0 (min 0);
    (1e-7, 1e-7) → 1e-7. A set that leaves the value unchanged calls nothing.
  - Since `ddecb23`: `round(_ v:, toStep:, decimals: Int? = nil, min: = 0,
    max: = nil)`. With `decimals` nil it is the rule above (`q = step`, the
    result printed at the step's places); given, `q = 10^−decimals` (the
    grid is the places, never the step) and the result is printed at
    `decimals` places (`AmountInput.jsx` and `Stepper.jsx#clamp`, one
    algorithm). V8's `10 ** -4` and `10 ** -5` are not correctly rounded
    (0.00009999999999999999) while Swift's `pow(10.0, -4.0)` is 0.0001
    (run with Swift on Linux); the `toFixed(6)` and `toFixed(decimals)`
    steps absorb it (400,000 random values at 4 and 5 places gave the same
    result both ways, the adversarial pass's `v2.mjs`), so Swift uses
    `pow` as it is. Vectors (node, `scratch/vectors.mjs` on verbatim copies of
    `clamp`): (5.23, 0.1, 2) → 5.23 but (5.23, 0.1, nil) → 5.2; (82.3, 0.5,
    1) → 82.3 but nil → 82.5; (333, 10, 0) → 333 but nil → 330; (5.876, 0.1,
    2) → 5.88; (7.35, 0.1, 2) → 7.35; (0.005, 0.1, 2) → 0.01; (1.005, 0.01,
    2) → 1.01; (2.675, 0.1, 2) → 2.68; (0.30000000000000004, 0.1, 2) → 0.3;
    (−1, 0.5, 1) → 0 (min 0); (99.999, 1, 2, max 99.5) → 99.5. A nudge from
    an off-grid value moves by the step: 5.23 ± 0.1 → 5.33 / 5.13 (`decimals`
    2), 82.3 ± 0.5 → 82.8 / 81.8 (1), 333 ± 10 → 343 / 323 (0); a drag of
    three steps → 5.53, 83.8, 363.
  - `text(_:step:decimals:locale:)` prints the figure in the reader's signs
    (04 `formatFixed`); `plain(_:step:decimals:)` is what a field is filled
    with while it is typed in: a point in every language, no grouping.
  - `stepText(step:, decimals:, locale:, format:)`: `format(step)` when
    `decimals == decimals(ofStep: step)` (or `decimals` is nil), else the step
    printed at its own places (`formatFixed`, at `decimals(ofStep:)`). Vectors (default format,
    the names "\(stepText) km less"): (0.1, 2, km) → "0.1 km less" / "0.1
    km more" while the value prints "5.00"; (0.1, nil) → "0.1 km less",
    "5.0"; (0.5, 1, cm) → "0.5 cm less"; (10, 0, ml) → "10 ml less", "5";
    (1, 2, km) → "1 km less", "5.00"; (0.25, 1, kg) → "0.25 kg less", "5.0";
    (0.5, 2, mi) → "0.5 mi less"; (0.1, 2, no unit) → "0.1 less".
  - `typed(_:locale:places:)` (over 04 §2.12.1's `typedNumber`): empty or
    non-finite is "no value" (the field reverts). "5." → 5, ".5" → 0.5, "1,5" →
    1.5, "1,500" → 1500 in English and 1.5 in German, "1,5,3" → nil. Stepper
    and CountInput first strip every character but digits (and "." "," for a
    decimal step: `TypedNumber.digits`). While it is edited a Stepper's field
    holds the plain figure (`TypedNumber.plain`: "1500"), never the grouped one
    it shows at rest, so what the app put there reads back as it was.
- `StarSteps` (StarRating, §9.4; web `7ad3c23`, in `StepValue.swift`; the
  web's code is one component, `StarRating.jsx`, cut and run as is by
  `scratch/stars.mjs`):
  - `clamp(_ value: Double?) -> Int`: `max(0, min(10, jsRound(value ??
    0)))`, NaN as 0. Vectors (group "value clamp"): nil → 0; 0 → 0; 7 → 7;
    7.5 → 8; 6.5 → 7; −3 → 0; 12 → 10; NaN → 0; 10.49 → 10.
  - `fills(_ shown: Int) -> [StarFill]` (`enum StarFill { case empty,
    half, whole }`): star `i` is `.whole` when `shown − 2i ≥ 2`, `.half`
    when it is 1, else `.empty`. Vectors (group "fills", 0 empty, 1 half,
    2 whole): 0 → [0,0,0,0,0]; 1 → [1,0,0,0,0]; 2 → [2,0,0,0,0]; 3 →
    [2,1,0,0,0]; 4 → [2,2,0,0,0]; 5 → [2,2,1,0,0]; 6 → [2,2,2,0,0]; 7 →
    [2,2,2,1,0]; 8 → [2,2,2,2,0]; 9 → [2,2,2,2,1]; 10 → [2,2,2,2,2].
  - `change(from v: Int, to n: Int) -> StarChange` (the web's `set`; `enum
    StarChange: Equatable { case unchanged, set(Int?) }`): `next = n ≥ 1 ?
    min(10, n) : nil`; `.unchanged` when `next` equals the current (`v`,
    0 read as nil), else `.set(next)`. Vectors (group "set(n)"): (0, 0)
    and (5, 5) unchanged; (5, 0) → nil; (0, 12) → 10; (10, 12) unchanged;
    (3, −2) → nil. Disabled, the view calls nothing.
  - `next(_ v: Int, key: StarKey) -> StarChange` (`enum StarKey {
    case increment, decrement, pageUp, pageDown, home, end, clear,
    digit(Int) }`, the digits 1 to 5): the target `v + 1`, `v − 1`, `v +
    2`, `v − 2`, 1, 10, 0 or `d × 2`, clamped to 0…10, then `change(from:
    v, to:)`. The view maps → ↑ to `.increment`, ← ↓ to `.decrement`, Page
    Up and Down, Home, End, Delete, Forward Delete and "0" to `.clear`, "1"
    to "5" to `.digit`, handles each of those (even when unchanged), and
    leaves every other key, and any key with Option, Control or Command,
    unhandled. Vectors (group "keys", the web's `onKeyDown` with a fake
    event): from 7, → and ↑ give 8, ← and ↓ 6, Page Up 9, Page Down 5,
    Home 1, End 10, Delete, Backspace and "0" nil, "1" 2, "3" 6, "5" 10;
    "6", "a", Space and Return are not handled; → with Option or Control
    is not handled, nor Command-"4". Handled and unchanged: 10
    with →, Page Up or End; 1 with Home; 0 with ← or Delete; 8 with "4".
    At the ends: 9 with Page Up gives 10; 1 with ←, and 1 or 2 with Page
    Down, give nil; 0 with → gives 1; 0 with Page Up gives 2; nil with →
    gives 1.
  - `press(x: Double, width: Double) -> Int?` (the web's `at`): nil when
    `width` is 0, else `floor(min(max(x, 0), width − 0.01) / width × 10) +
    1`; `afterPress(_ v: Int, picked n: Int) -> StarChange` is `change(from:
    v, to: n == v ? 0 : n)`. Vectors (group "press", a row 220 wide): x
    −5, 0, 10 and 21.9 → 1; 22, 22.1 and 43.9 → 2; 44 and 55 → 3; 66 → 4;
    110 → 6; 154 → 8; 197.9 → 9; 198, 219.99, 220 and 300 → 10; width 0 →
    nil. From 0 at x 55 → 3; from 3 at 55 → nil (the value shown, cleared);
    from 3 at 66 → 4; from 10 at 219 → nil; from 7 at 160 → 8; from 7 at
    140 → nil; from nil at 0 → 1.
  - The walk check-controls makes (`choosingMore()`, L671 to L690), run
    on the same code: from 7 "3½ stars", → 8 "4 stars", Page Down 6 "3
    stars", End 10 "5 stars", Home 1 "½ star", "4" 8 "4 stars", Delete nil
    "No stars"; then a press at a quarter of the width, 3, "1½ stars"; the
    read-only 9 "4½ stars". `StepValueTests` asserts it as one walk.
- `MiniBarsGeometry`: `top`, bar height fractions with the 8pt minimum, stub,
  pending height (half or amount), today index default (last).
- `MiniLineGeometry`: x per column, y with 12% padding, runs split at nil, last
  index, pending y (baseline or middle).
- `TrendLineGeometry`: points with 10% padding, nil skipping, flat line.
- `RingGeometry`: clamped fraction.
- `MonthGridModel`: leading blanks, per-day state (done, today-done, past,
  today, future) from `days`, `startWeekday`, `done`, `today`.
- `HBarModel`: shares (rounded percentages) and row fractions against the
  largest.
- `ProgressSegments`: per-segment state from `total`, `current`, `states`.
- `BoardColumns`: column count from the board width (`min(220, half)`, at least
  two) and span placement (BoardLayout's maths).
- `DayBoxesCounts` (done, total excluding future, pending).
- `DashedOutlineGeometry`: the "still to come" outline's dash and gap for a
  box and its corner (the web's `ui/dashes.js`).
- `AmountFit` (AmountInput's figure, §4.4; web `ddecb23`):
  `fitLength(_ text: String) -> Double` (each `Character`, a "." or ","
  counting 0.5 and anything else 1; the web spreads the string by code
  point, which is the same for every figure it prints) and `size(base:,
  slot:, text:) = min(base, slot / (max(fitLength(text), 1) × 0.55))`.
  Vectors (node, `scratch/vectors.mjs`): `fitLength` "157.4" → 4.5,
  "10.00" → 4.5, "100.00" → 5.5, "5.9" → 2.5, "8" → 1, "" → 0 (so 1 in
  the size), "1,5" → 2.5, "12345.67" → 7.5, "−3" → 2; `size` "157.4" and
  "10.00" at base 96 in a 200pt slot → 80.8081, "100.00" → 66.1157, "5.9"
  → 96; "100.00" at base 76 in 240 → 76; "157.4" at 76 in 300 → 76;
  "10.00" at 96 in 237.6 → 96 and "100.00" at 96 in 290.4 →
  95.99999999999999 (the slots at which each first fits whole; the second
  is a hair under in doubles, `5.5 × 0.55` being 3.0250000000000004, so a
  test compares the sizes within 1e-9, never exactly).
- `RouteLineLayout` (RouteLine, §9.8; web `ddecb23`): `height(_ size:)` 48 /
  88 / 180; `lineWidth(_:)` 2 / 2.5 / 3; `markRadius(_:)` 3 / 4 / 5.5;
  `together(start:, end:, radius:)` (both given and `hypot(dx, dy) < 2 ×
  radius`, in viewBox units); `endRadius` `0.8 r`, or `0.4 r` when
  together; `fit(viewBox:, box:, align:) -> (scale, offsetX, offsetY)`:
  `s = min(boxW / vbW, boxH / vbH)`, `offsetX = (boxW − vbW·s) / 2` (centre)
  or `boxW − vbW·s` (end), `offsetY = (boxH − vbH·s) / 2`. Vectors: §9.8
  RouteLine. The projection itself is 09's `WorkoutRoute.projectRoute`
  (its `RouteProjection.points`, C-188), cited, not copied; this only
  places its result.
- `ProgressBarGeometry` (ProgressBar, §9.8): `fill(value:max:)` is `max(0,
  min(1, value / max))`, 0 when `max ≤ 0`; `mark(_ m: Double?) ->
  Double?` (web `7ad3c23`) is nil unless `m` is finite, else `max(0,
  min(1, m))`. The web works in percent (`pct`, `at`); these are the same
  shares, each within 1e-12 of the web's figure over 100. Vectors (node,
  `scratch/bar2.mjs`, the two lines cut from `ProgressBar.jsx`): 7 of 24,
  mark 0.42 → fill 0.2916666666666667, mark 0.42; 19 of 24, 0.7 →
  0.7916666666666666, 0.7; 0 of 1 with 0 and with 1 → 0, and the marks 0
  and 1; 5 of 10 with −0.1 → 0.5, 0, with 1.3 → 0.5, 1, with NaN, nil or
  infinity → 0.5, nil; 30 of 20 → 1; 5 of 0 → 0 (mark 0.5 kept); −2 of 10
  → 0; 14.1 of 20, 0.6 → 0.705, 0.6; 1 of 3, 1/3 → 0.3333333333333333 both.
- `ScrollEdgeState` (`DesignTokens/ScrollEdgeState.swift`, the scroll
  edges, §6.5; web `7ad3c23`, `scrollEdges.js`; suite
  `ScrollEdgeStateTests`): `box(position:contentLength:viewportLength:)`,
  `footHidden(contentEnd:endPadding:barTop:)`, `footOver(hidden:)`, the
  slack 1. Vectors (node, `scratch/edges.mjs`: `scrollEdges.js` imported
  and run on fake elements, the hook's measure cut verbatim; the
  sideways and bounce rows `reconcile/f10/scratch/bounce.mjs`: the web's
  `watchScrollEdges` run on a fake box whose position is first held to
  `0...max(room, 0)`, beside the web's own reading):
  - group "box" (a box 400 long over 600 of content): position 0 and 1 →
    start false, end true; 1.5, 100 and 198 → both true; 199, 199.5 and
    200 → start true, end false. Content 400 or 401 over 400 → neither;
    401.5 or 402 → end only. Sideways, 1000 over 300: 0 → end only; 150 →
    both; 699 and 700 → start only. Within the range these are the web's
    readings too.
  - group "bounce" (the held position, §6.5; the web's `abs` reading in
    brackets where it differs): 400 over 600, −1.5 and −30 → end only
    (web: both); 200.5 and 230 → start only (the web's too). 400 over
    400, −20 and 20 → neither (web: start only). Sideways, 1000 over 300,
    −150 → end only (web: both); 750 → start only (the web's too).
  - group "foot" (`useFootOver(16)`'s measure; content end, its padding,
    the bar's top → hidden, over): 700, 0, 700 → 0, false; 701 → 1,
    false; 701.5 → 1.5, true; 716 → 16, true; 717 → 17, true; 900 → 200,
    true; 740 with 24 padding → 16, true; with 40 → 0, false; with 23 →
    17, true; 650 → −50, false. The web's `much` (hidden > 16: false at
    16, true at 17) drove only the arrow and is not ported, nor is
    `flowBefore`'s walk past hidden and absolutely placed siblings (the
    scroll view's content end is what iOS reads), nor `watchContentOver`
    (the tab bar's fade is the system's).

**Models screens feed into primitives** (owned by the screen port files, listed
here because the design system's kinds depend on them): `tileModel`
(`utils/boardTiles.js`: the tile kinds of §9.9, values, notes, chart props,
summary; since `ddecb23` a workout's `chart.route`), `rowReading` (TrackerRow
subtitles), 05's `boardTiles.metricLines` (TrackerRow's `details`,
`ddecb23`; its Swift result is `TrackerRowDetails`, C-193), the ledger
model for Home, and `homeModel` (hero state and lines). 09's
`WorkoutRoute.projectRoute` and `Workout.routeLabel(_:day:distance:)` (web
`route.projectRoute`, `workout.routeLabel`) feed `RouteLine` through 12's
`RouteFigureView`.

---

## Appendix: web → Swift index

| Web (`src/ui/…`) | Swift view / type | File (`ios/Tracker/DesignSystem/…`) |
|---|---|---|
| `tokens.css`, `base.css` | `Palette`, `LabelPalette`, `TypeRole`, `Radius`, `Space`, `Size`, `Motion`, shapes | `Tokens/*` (+ TrackerKit `DesignTokens/*`) |
| `fonts.css` | `ConceptFont`, bundled TTFs | `Tokens/Typography.swift`, `Resources/Fonts/` |
| `labels.js` | `TrackerLabel`, `TrackerLabels`, `.trackerLabel(_:)` | TrackerKit `Util/Labels.swift` (04's), `Tokens/Environment+Design.swift` |
| `icons.jsx`, `shell/navIcons.jsx` | `ConceptIcon`, `Destination` | `Icons/ConceptIcon.swift`, `Shell/Destinations.swift` |
| `LinkOrButton` | `ActionLink`, `ActionTarget` | `Foundations/ActionLink.swift` |
| `Kbd` | `KbdHint` | `Foundations/KbdHint.swift` |
| `PageColumns` (PageBody, MainColumn, Rail) | `PageBody`, `PageColumns`, `MainColumn`, `Rail` | `Layout/` |
| `Card` | `ConceptCard` | `Layout/Card.swift` |
| `Board` | `Board` (`BoardLayout`) | `Layout/Board.swift` |
| `Inspector` | `InspectorPanel` in `.inspector` | `Layout/Inspector.swift` |
| `Button` | `ConceptButtonStyle`, `ButtonLabel` | `Actions/ConceptButtonStyle.swift` |
| `IconButton` | `IconButton` | `Actions/IconButton.swift` |
| `Pick`, `PickGroup` | `Pick`, `PickGroup` | `Actions/Pick.swift`, `PickGroup.swift` |
| `Segmented` | `Segmented` | `Choosing/Segmented.swift` |
| `ChoiceCard`, `ChoiceGroup` | `ChoiceCard`, `ChoiceGroup` | `Choosing/ChoiceCard.swift`, `ChoiceGroup.swift` |
| `Checkbox`, `CheckboxList` | `CheckboxToggleStyle`, `CheckboxList` | `Choosing/CheckboxToggleStyle.swift` |
| `Swatches` | `Swatches` | `Choosing/Swatches.swift` |
| `ChipToggle`, `ChipToggleGroup` | `ChipToggleStyle`, `ChipToggleGroup` | `Choosing/ChipToggle.swift` |
| `Select` | `SelectMenu` | `Choosing/SelectMenu.swift` |
| `ChipRadio`, `ChipRadioGroup` | `ChipRadioGroup` | `Choosing/ChipRadio.swift` |
| `DayPicker` | `DayPicker` | `Choosing/DayPicker.swift` |
| `Stepper` | `ConceptStepper` | `Choosing/Stepper.swift` |
| `Field`, `FieldLabel`, `FieldMessages`, `AlertIcon` | `ConceptField`, `FieldLabel`, `FieldMessages` | `Fields/Field.swift` |
| `TextArea`, `CharCount` | `ConceptTextArea`, `CharCount` | `Fields/TextArea.swift`, `CharCount.swift` |
| `SearchField` | `.searchable` / `ConceptSearchField` | `Fields/SearchField.swift` |
| `Avatar`, `AvatarStack` | `Avatar`, `AvatarStack` | `Lists/Avatar.swift` |
| `Chip` | `Chip`, `RemovableChip` | `Lists/Chip.swift` |
| `ListRow`, `List`, `RowIcon` | `ListRow`, `ConceptList`, `RowIcon` | `Lists/ListRow.swift`, `RowIcon.swift` |
| `Section` | `SectionBlock` | `Lists/SectionBlock.swift` |
| `Disclosure` | `ConceptDisclosure` | `Lists/Disclosure.swift` |
| `PageHeader` | `PageHeader` | `Lists/PageHeader.swift` |
| `SolidHero`, `SolidPanel` | `SolidHero`, `SolidPanel` | `Lists/SolidHero.swift` |
| `BackLink` | `BackLink` | `Lists/BackLink.swift` |
| `Empty` | `EmptyState` | `Lists/EmptyState.swift` |
| `Skeleton`, `SkeletonText`, `SkeletonRow`, `Loading` | `SkeletonBlock`, `SkeletonText`, `SkeletonRow`, `LoadingRegion` | `Lists/Skeleton.swift` |
| `PrivacyNote` | `PrivacyNote` | `Lists/PrivacyNote.swift` |
| `Toast`, `ToastRegion` | `ToastView`, drawn by 11's `ToastHost` in an overlay window over TrackerKit's `ToastCenter` (00 §3.12, C-13) | `Overlays/ToastView.swift` |
| `Sheet`, `ResponsiveSheet`, `Dialog`, `Modal` | `.sheet` + `SheetScaffold`, `.presentationSizing(.form)` | `Overlays/SheetScaffold.swift` |
| `Menu` | `MoreMenu` (native `Menu`) | `Overlays/MoreMenu.swift` |
| `charts/MiniBars` … `HBar`, `ProgressBar` | `MiniBars`, `MiniLine`, `DayBoxes`, `Ring`, `TrendLine`, `MonthGrid`, `HBar`, `ProgressBar` | `Charts/*` (+ `ChartAX.swift`) |
| `charts/RouteLine` (`ddecb23`) | `RouteLine` (+ TrackerKit `RouteLineLayout`; the `routeHole` environment) | `Charts/RouteLine.swift` |
| `useJustDone` (`ddecb23`) | `.justDone(_:)` | `Actions/JustDone.swift` |
| `ScrollFoot`, `scrollEdges.js` (`7ad3c23`) | `ScrollFoot`, `.scrollFoot(…)`, `.scrollEdges(_:)` (+ TrackerKit `ScrollEdgeState`; the `hardwareKeyboard` environment) | `Layout/ScrollFoot.swift`, `Layout/ScrollEdges.swift` |
| `StarRating`, `starText` (`7ad3c23`) | `StarRating`, `StarShape` (+ TrackerKit `StarSteps`, `A11yText.starText`) | `Choosing/StarRating.swift` |
| `Tile`, `TileSession`, `TileQuote` | `Tile`, `TileSession`, `TileQuote` | `Data/` |
| `Ledger` | `Ledger` | `Data/Ledger.swift` |
| `TrackerRow` | `TrackerRow` | `Data/TrackerRow.swift` |
| `FeedCard`, `FeedReplies` | `FeedCard`, `FeedRepliesView` | `Social/` |
| `Standings` | `Standings` | `Social/Standings.swift` |
| `LevelCard` | `LevelCard` | `Social/LevelCard.swift` |
| `Progress` | `SegmentedProgress` | `Checkin/SegmentedProgress.swift` |
| `CheckinHero`, `CheckinCatchUp` | `CheckinHero`, `CheckinCatchUp` | `Checkin/` |
| `CheckinCard` | `CheckinCard` | `Checkin/CheckinCard.swift` |
| `RatingInput`, `AmountInput`, `RepeatForm`, `YesNoInput`, `CountInput`, `NoteInput`, `ClockFace` | same names | `Checkin/` |
| `UndoStrip`, `CheckinQueue`, `CheckinPanel` | same names | `Checkin/` |
| `shell/TabBar` | native `TabView` (+ `Destination`) | the shell; `Shell/Destinations.swift` |
| `shell/Sidebar` | `SidebarColumn` in `NavigationSplitView` | `Shell/SidebarColumn.swift` |
| `shell/FocusBar` | toolbar items + `FocusBar` | `Shell/FocusBar.swift` |
| `StepList` | `StepList` | `Shell/StepList.swift` |
| `gallery/*` | `DesignGallery` (DEBUG) + `#Preview`s | `Gallery/DesignGallery.swift` |

---

## Verification log

Adversarial pass against the source (2026-10-20). Everything below was checked
against `src/ui/tokens.css`, `base.css`, `fonts.css`, every primitive and its
CSS module in `src/ui/`, `src/ui/charts/`, `src/ui/shell/`, `src/ui/README.md`,
`src/ui/index.js`, `docs/design/spec.md` §3, §4, §8, `scripts/design/check-tokens.mjs`,
`src/utils/boardTiles.js` with `src/screens/trackers/BoardTile.jsx`, and, where
the spec leans on them, `src/utils/labels.js`, `src/utils/haptics.js`,
`src/app/theme.js`, `src/app/keyboard.js`, `src/app/effects/PreferencesSync.jsx`,
`src/state/toastStore.js`, `src/app/effects/Toaster.jsx`,
`src/screens/settings/SettingsRows.jsx`, `src/constants/spaces.js`.

### What was checked (counts by category)

| Category | Checked | How |
|---|---|---|
| Neutral tokens (§3.2) | 61 tokens × 2 themes = 122 values, plus the 61 Swift names | script: parsed `tokens.css` with `check-tokens.mjs`'s own resolver and compared every table cell |
| Label palette (§3.3) | 15 roles × 7 labels × 2 themes = 210 values | same script |
| Composites (§3.4) | 12 light + 5 dark rows × 7 labels = 119 values, and the "dark equals light" claim for the first 7 rows | script: `over()` / premultiplied `color-mix(in srgb)` from the module CSS formulas |
| Contrast (§3.7) | the 24 pair rows against `check-tokens.mjs`, the 5 sanity ratios, the pair count (ran the web script: 520 checks, all pass), the Segmented/pill ratios in §12 | script + reading |
| Shadows, rings, other mixes (§3.4, §3.5) | 10 shadow/scrim values, 15 "other mixes" | reading the CSS |
| Typography (§4) | 16 scale rows (size/line/weight), every tracking claim (grep of `letter-spacing` in `src/ui`), 15 literal-size rows, the 7 font weights and the `@fontsource` versions in `package.json`/lock | reading |
| Shape, space, sizes, motion (§5) | 16 radius tokens and 22 literal radii, 12 space steps, 21 size tokens and 25 literal sizes, 6 motion tokens, the haptic vocabulary | reading |
| Icons (§7) | all 52 `Icons.*` keys and default stroke widths, the four nav icons (stroke 2 / 2.2) | reading `icons.jsx`, `navIcons.jsx` |
| Primitives (§9) | all 105 named exports of `src/ui/index.js` (every one has a section or is web-only mechanics: `useRovingRadio`, `useFieldIds`, `tabbables`, `LinkOrButton`; plus `countShows`, `badgeText`, `badgeWords`), about 350 geometry, colour, state and accessibility claims, each against its JSX and module CSS | reading |
| Strings (§9, §10) | 76 default strings and composed texts | reading |
| Algorithms and vectors | `formatElapsed`/spoken (9 inputs), `initialsOf` (7), ordinals (13), MonthGrid text (3), `countShows` (7), the step rounding (8, in JS **and** in Swift 6), `labelOf` (18), MiniBars/MiniLine/DayBoxes/Ring/TrendLine/HBar text and geometry rules, Board columns, Progress segment states, Stepper/Amount/Count clamping | node scripts on copies of the pure functions (no repo writes) |
| Tile kinds | all 10 `tileModel` kinds and BoardTile's mapping (size, span, layout, height, valueSize, meta, compact, action) | reading `boardTiles.js`, `BoardTile.jsx` |
| Swift sanity | TrackerKit snippet (`RGBA`, `ThemedColor`, `TrackerLabel.displayName` via `capitalized`, step rounding) compiled and run with `/usr/local/bin/swiftc -swift-version 6` on Linux; 12 SwiftUI snippets reviewed by eye (SwiftUI does not build on Linux) | compiler + reading |

Roughly 1,000 individual values and about 470 prose claims in all.

### Corrections made (old → new)

1. §3.4 light, on-solid-line on solid, brick: `#EEC7BF` → `#EFC7BF` (an exact
   .5 tie, rounded half up as JS `Math.round` and Swift `.rounded()` do).
2. §3.4 light, on-solid-line on solid, moss: `#BCD7CA` → `#BCD7CB` (tie).
3. §3.4 light, on-solid 25% on solid, slate: `#5C8AD6` → `#5C8AD7` (tie).
4. §3.4 light, miss-line, grey: `#888790` → `#888791` (tie).
5. §3.4 light, tint 85% + mark, moss: `#C0DDCF` → `#C1DDCF` (tie).
6. §3.4 light, tint 90% + ink, moss: `#CAE0D4` → `#CAE1D4` (tie).
7. §3.4 light, surface 65% on tint, brick: `#FDF4F2` → `#FDF5F2` (tie).
8. §3.4 dark, surface 65% on tint, slate: `#1C202C` → `#1C202D` (tie).
9. §3.4 dark, surface 65% on tint, mustard: `#26221E` → `#27221E` (tie).
   All 119 composite cells now match the script; a ±1 tolerance note was added.
10. §4.2 `.heroXL` "iPad hero number "6 to go", D13 "3rd", SolidHero figure on
    iPad" at −0.02em → only the SolidHero figure on iPad, at −0.03em (`--fs-hero-xl`
    is used by `SolidHero.module.css` alone; the iPad CheckinHero number is a
    60/62 literal).
11. §4.2 `.subtitle` "Tile `sm` number" (implied −0.02em) → at tracking 0.
12. §9.9 Tile figure "the number display 800, −0.02em: … `sm` 28/32" → `xl`
    and `md` at −0.02em, `lg` and `sm` at tracking 0.
13. §5.5 `.transition(reduceMotion ? .opacity : .cardSlide(edge))` with a
    custom iOS 17 `Transition` (a ternary over two concrete `Transition` types
    does not type-check) → an `AnyTransition.cardSlide(_:)` and
    `reduceMotion ? AnyTransition.opacity : .cardSlide(edge)`.
14–18. `.impact(.light)` (§5.7 celebrate, §9.3 Button, §9.9 TrackerRow, §9.11
    YesNoInput) and `.impact(.heavy)` (§9.11 ClockFace) → `.impact(weight:
    .light)` / `.impact(weight: .heavy)` (`SensoryFeedback` has no unlabelled
    form).
19. §5.7 "respecting a Haptics on/off preference if the You port adds one" →
    the preference exists: synced `preferences.haptics` (absent ⇒ on), shown as
    "Vibrate on a tap" in Settings where the device can vibrate.
20. §12 Q7 "Concept D's You screen has none [haptics toggle]" → Settings has
    "Vibrate on a tap" (`SettingsRows.jsx`); the open question is now only the iPad.
21. §8.2 "Key hints (`KbdHint`, §9.3)" → §9.1.
22. §9.4 ChoiceCard tile badge "12pt white check" → a 12pt `onInk` check
    (dark in dark mode), stroke 3.6.
23. §9.4 Checkbox "ink fill with a white check" → an `onInk` check.
24. §9.4 ChipRadio "a 10pt white check" → a 10pt `onInk` check, stroke 4.
25. §9.4 Stepper nudge names `"\(format(step)) \(unit) less"` → the unit only
    when given ("1 less" without one).
26. §9.11 AmountInput Log label `"Log \(format(value)) \(unit)"` → the unit only
    when given; Log drawn only with `showLog` **and** `onLog`.
27. §9.11 AmountInput nudge names, same fix as 25.
28. §9.6 Avatar initials "grapheme-safe" → the web splits by code point
    (`Array.from`); the grapheme behaviour is an intended Swift difference.
29. §9.7 Toast "an action toast gets a longer ttl" → the store does not; the
    caller passes it; a falsy ttl never auto-dismisses.
30. §9.8 MiniBars "BoardTile uses 52 on a phone half tile" → 52 on iPad; on a
    phone a `bars` tile is always the 72pt row tile.
31. §9.8 MiniLine text "as MiniBars" → only nil is "nothing" (a 0 is a value),
    unlike MiniBars where ≤ 0 is nothing.
32. §9.8 MiniLine / DayBoxes on a solid: pending colour (unstated, implied
    `l.mark`) → `l.onSolid`; DayBoxes' future outline on a solid `onSolid @ 40%`.
33. §9.8 TrendLine "x spread from first to last index" → by original index,
    `i / max(1, count − 1)`, nils keep their slots.
34. §9.8 MonthGrid today-and-done "the same plus a 2pt surface gap and a 2pt
    ink outer ring" → the gap and ring replace the `solidRing`.
35. §9.9 Tile kinds "A half tile on a phone shows no long meta" → no meta at
    all; a `compact` model also drops the chart; every iPad tile is `size .lg`
    (the table said so only for `bars`).
36. §9.10 FeedReplies "an `ink` 36pt pill" → a 36pt-high rounded rectangle,
    radius 12 (the CSS uses `--r-segment`, not a capsule).
37. §9.11 CheckinHero iPad "catchup/upcoming 40/44 when the hero is narrower
    than 520" → under 520 the number also returns to 48/50 (the phone sizes).
38. §9.11 CheckinQueue "a done item without it reads "Water, done"" → the web
    reads name, reading, ", done" ("Water 8 of 8, done").
39. §10 "Menu | More •" → the default belongs to FeedCard's plain more button;
    `Menu` has no default label.

### Added (missing before)

- §2 and §3.1: `RGBA`/`ThemedColor` must be `Sendable` (Swift 6: the
  `@Sendable` dynamic-colour closure captures them), and the Double→CGFloat note.
- §3.3: the `solidRing` list now includes the ChoiceCard swatch, TrackerRow's
  `solid` action and the page-surface primaries.
- §3.4: rounding rule and ±1 test tolerance. §3.7: the 520-check count and its
  breakdown per theme.
- §5.6: the web focus ring (3px at 2px offset) the system halo replaces.
- §8.2: which keys the shortcuts setting gates (Esc and arrows stay on), modal
  and modifier rules, underlined running-text links, reduced-motion scrolling.
- §9.1: `labelOf`'s exact rules (trim, case-insensitive ids, 3/6-digit hex
  only, HSL thresholds 0.12 / 0.08 / 0.94, the six hue angles, tie order) with
  vectors run against the JS; `labelAttr` with an unknown id draws grey.
- §9.2 Card head drops the 6pt inset. ChipToggle's 6% hover / no pressed layer;
  ChipRadio's hover mix. Stepper and AmountInput hardware-keyboard keys.
- §9.8: `todayIndex` default, value formatting, MiniLine one-value runs and the
  pending condition, Ring `frac` and JS-style number printing, HBar share formula.
- §9.9: how BoardTile maps the model (size, span, layout, meta, compact chart,
  note, valueSize, the "+" action's conditions and name), Tile row layout has
  no caption, phone padding and min-height rules.
- §9.10/§9.11: FeedCard count colours and nil counts; LevelCard's exact label
  composition; CheckinHero headline counting rules; CatchUp "Let it go" only
  with `onLetGo`; AmountInput `format` default, pick selection, drag formula;
  CountInput unit line, Log label and value text; StepList colours and the
  exact accessible names.
- §10: the adjustable value text row and Empty's live announcement.
- §13: `StepValue` (decimals, JS-compatible rounding with `jsRound`, clamp,
  vectors verified in both JS and Swift 6), `typed` semantics,
  `formatElapsed`/spoken vectors, `countShows` vectors and UTF-16 length, badge
  rules, ordinal and MonthGrid vectors, and how `ConceptIconName` (TrackerKit)
  maps to the app's `ConceptIcon`.

### Cross-spec conflicts (noted, not resolved)

- **TrackerKit location.** This file uses `ios/TrackerKit/`; `01`–`06` and `23`
  use `ios/Packages/TrackerKit/Sources/TrackerKit/`.
- **App-target folder for primitives.** This file (and `11`, `12`) use
  `ios/Tracker/DesignSystem/`; `23-swiftui-xcode27.md` §3 lists the app's
  synchronized folders as `App/, Screens/, UI/, Platform/, Resources/` (no
  `DesignSystem/`).
- **Label type.** This file: `TrackerLabel` (seven cases incl. `grey`),
  `labelOf(_:) -> TrackerLabel` in `TrackerKit/Labels/TrackerLabel.swift`.
  `04-utils-core.md`: `LabelID` (six cases, no grey) and
  `TrackerLabels.labelOf(_:) -> LabelID?` in `Util/Labels.swift`. `23` uses
  `TrackerLabel`.
- **Glyph API.** This file §13: `glyphNameFor(tracker:kind:) -> ConceptIconName`
  and `colorIdOf(tracker:)`; `05-utils-trackers.md`: `TrackerGlyph.name(for:kind:)`
  returning `GlyphName`, `TrackerGlyph.colorId(of:)`; `11` has a
  `Screens/Shared/TrackerGlyph` view.
- **ToastCenter ownership.** This file: `ToastCenter` an app-side `@Observable`
  in `DesignSystem/Overlays/ToastCenter.swift` drawn in an overlay window.
  `02-store.md` and `11`: `ToastCenter` is TrackerKit's `@MainActor @Observable
  public final class` (the store pushes into it), drawn by
  `App/Toasts/ToastHost.swift`.
- **Sidebar.** This file: `SidebarColumn` in `DesignSystem/Shell/SidebarColumn.swift`,
  `.navigationSplitViewColumnWidth(232)`. `11`: `App/AppSidebar.swift` with
  `.navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 260)`.
- **Shell files.** This file names `App/RootView.swift` for the TabView; `11`
  has `App/PhoneShell.swift`/`PadShell.swift` and `App/ThemeController.swift`.
- **Progress name.** This file: `SegmentedProgress`; `11` lists the primitive as
  `Progress` when naming what it uses.

### Residual concerns

- Font PostScript names (`Gabarito-Bold`, `RethinkSans-SemiBold`, …) and
  whether Gabarito carries `tnum` could not be verified offline; §4.1's DEBUG
  assertion stays the safety net.
- SwiftUI snippets (`@Entry` defaults, `UIColor(dynamicProvider:)` being
  `@Sendable` in the iOS 27 SDK, `presentationSizing`, `Tab(_:systemImage:value:)`)
  were reviewed by eye only; SwiftUI does not build on Linux.
- The artboard PNGs were not re-inspected in this pass; geometry was checked
  against the CSS, which is the implemented truth.
- The composite table's ties mean a browser's own quantisation may differ by 1
  from both the table and Swift; keep the ±1 tolerance.
- `spec.md` §3.5 says unselected answers use a dark wash "except on plum";
  the tokens (which win) also give mustard white glass; this file follows the
  tokens.
- §12 Q7 (iPad haptics row) and the open owner questions in §12 remain open.

---

## Update log (2026-11-22: web 80b1978 → 71efad6)

Brought up to date against `git diff 80b1978 71efad6` of `src/ui/**` (the
primitives that changed, `tokens.css`, `base.css`, `README.md`, the gallery
sections 13, 21, 22 and 23), `docs/design/spec.md` (§3.5, §4.2, §5, §6,
§8, §10), `docs/design/architecture.md` (rule 6, Theme, Overlays),
`docs/design/decisions.md` (D-8, D-22), and, where a primitive leans on
them, `src/app/pageTransition.js`, `src/app/viewTransitions.js`,
`src/state/toastStore.js`, `src/app/effects/Toaster.jsx`, `src/app/Shell.jsx`,
`src/app/syncWords.js`, `src/app/nav.js#usePublicBack`,
`src/screens/trackers/BoardTile.jsx`, `src/screens/checkin/Checkin.jsx`,
`src/utils/mobileAutofocus.js`, `src/utils/youSettings.js#levelCardProps`,
`src/constants/app.js`, `src/constants/spaces.js`, `scripts/icons/*.svg`,
`scripts/icons/render-icons.mjs`, `vite.config.js`, `index.html`,
`scripts/design/check-tokens.mjs` and `check-controls.mjs`, and the session
rows for #158 to #164 in `docs/design/plan.md`.

### Sections changed

| Section | What changed | Follows (web at `71efad6`) |
|---|---|---|
| Head | one line: written from `80b1978`, updated to `71efad6`, see this log | |
| §2 | `ToastCenter.swift` taken out of `DesignSystem/Overlays/` (the queue is TrackerKit's) | 00 §3.12, C-13 (no web change) |
| §3.1 | what the dark surface covers (the flow's page, FocusBar, queue, panels, undo strip; the sidebar's check-in button sets none); the check-in cover's root sets `.checkin` | `src/ui/README.md` Surfaces, `base.css` |
| §3.5 | `--shadow-page` row: the native push draws its own | `tokens.css` |
| §3.6 | launch screen: the web's splash is the ink, iOS keeps `page` per appearance, with the reason and the one case that still jumps; the app icon, from the iOS master | P7.2: `scripts/icons/icon-apple.svg`, `render-icons.mjs`, `vite.config.js`, spec §10.6, architecture.md Theme |
| §3.7 | the 520-check count re-run and noted | `check-tokens.mjs` |
| §4.4 | the caps have no web counterpart (I-30); the reflow rule for TrackerRow (two lines each) and ListRow (wraps, never under the value) | spec §8 (WCAG 1.4.10), `TrackerRow.module.css`, `ListRow.module.css` |
| §5.3 | TrackerRow grows past 58 when it wraps | `TrackerRow.module.css` |
| §5.5 | `--dur-sheet` re-described; `--dur-rise`, `--dur-sink`, `--dur-push`, `--dur-step`, `--dur-tab`, `--ease-settle` added with their SwiftUI form; the reduced-motion set; `DesignMetrics` durations; sheets (native kept, the scrim hand-off); the dialog's timing; **page and step transitions**: every `transitionFor` kind mapped to native (push and pop, `TabView` and an iPad crossfade, the cover, `stepSlide`, none) with the rules for all kinds | `tokens.css`, `base.css`, `Sheet.jsx`, `Sheet.module.css`, `app/pageTransition.js`, `app/viewTransitions.js`, spec §3.5 |
| §5.6 | FeedCard's person as the ringed element; spec §8's two ring rules (never clipped, never over the words beside it) | spec §8, `FeedCard.module.css`, README "Type and focus" |
| §6.2 | a page opened cold keeps its back row; who fills it | `app/nav.js#usePublicBack`, `BackLink.jsx` |
| §6.3 | focus mode covers every flow; the signed-out layout (PublicBar, owner 11) | spec §4.2, D-22 |
| §6.4 | `MainColumn` reports its frame for the iPad toast band | `PageColumns.jsx` (`data-column="main"`) |
| §8.1 | rows changed or added: `aria-current` page and "true"; a status per event; landmarks are a page's few parts; `aria-disabled` split into "at a limit" and "held"; `aria-busy`; `aria-keyshortcuts`; `document.title` (not ported: the h1 words become the navigation title); WCAG 2.5.3's "starts with" rule and `.accessibilityInputLabels`; focus when a sheet's opener has gone; the `mobileAutofocus` rule | spec §8, §10.5, §10.25; `useDocumentTitle.js`, `mobileAutofocus.js`, `Sheet.jsx`, `FocusBar.jsx`, `Tile.jsx` |
| §8.2 | targets: the web kept the Ledger at 37px (owner), iOS per I-30; the shortcuts row in You and Settings; the statuses spec §8 lists (quoted from the JSX); 2.4.11 as safe-area insets; where focus goes; toasts and 2.2.1; reduced motion; the skip link not ported | spec §8, §10.8, §10.12 |
| §9 conventions | "Held" and "Read only when signed out" | `Tile.jsx`, spec §10.5, D-22 |
| §9.2 Inspector, §9.3 Button | "Log Run", not "Log a run" (owner, 2026-10-20) | spec §5 |
| §9.4 Segmented | the gap is still open on the web | spec §10.20, §10.25 |
| §9.6 ListRow | wrapping; a handle's break points; real spaces | `ListRow.jsx`, `ListRow.module.css` |
| §9.6 SectionBlock | no title appended when the words already hold it ("All settings") | `Section.jsx#Action` |
| §9.6 PageHeader, SolidHero | `BackTarget` (`plain`, `link`; the web's `state` rides the route); `back.link` geometry; the h1 as navigation title | `PageHeader.jsx`, `SolidHero.jsx` and their CSS |
| §9.6 BackLink | the `link` form; `target: ActionTarget` in place of `action:` (no other spec calls it) | `BackLink.jsx`, `BackLink.module.css` |
| §9.7 Toast | the 8s floor for action toasts, `holdToast`, `toastShowing`, a toast that stays; `onHold`; "Messages"; placement on the check-in's page (top, a staying toast first) and the iPad band; a staying toast makes room; focus when a toast goes; aligned with C-13 | `toastStore.js`, `Toaster.jsx`, `Toast.jsx`, `Toast.module.css`, spec §10.5 |
| §9.7 Sheet, Menu | opener gone; motion; the keyboard rule; long menu items | `Sheet.jsx`, `Sheet.module.css`, `Menu.module.css` |
| §9.9 Tile | held and busy actions; the tile's link named by the tracker | `Tile.jsx`, `Tile.module.css`, `BoardTile.jsx` |
| §9.9 Ledger | the 37pt pitch per I-30; one-run hidden words | `Ledger.jsx#Spoken`, spec §10.12 |
| §9.9 TrackerRow | two lines each; an action that repeats the row's own target hidden | `TrackerRow.jsx`, `TrackerRow.module.css` |
| §9.10 FeedCard | read-only figures; replies as a link to the thread; the ring round the person; the real space after "On Run"; empty rows and threads draw nothing | `FeedCard.jsx`, `FeedCard.module.css`, gallery 23 |
| §9.10 LevelCard | XP in the locale's digits; the name now "Level 9, Committed. 340 XP to 10."; a static card is a plain box; the note example | `LevelCard.jsx`, `youSettings.js`, spec §10.11 |
| §9.11 CheckinCard, CheckinPanel, AmountInput | `position` ("Question 3 of 6") as the question's value; the column named "About Mood"; the typing field keeps focus on a tap | `CheckinCard.jsx`, `CheckinPanel.jsx`, `AmountInput.jsx`, `Checkin.jsx` |
| §9.12 TabBar, Sidebar, FocusBar | You's badge words; `currentSub`; the PWA tab-bar fix not ported; `AppInfo.name`; the sync words and "Updating the app" (not ported); the iPad exit's name | `Shell.jsx`, `TabBar.jsx`, `Sidebar.jsx`, `FocusBar.jsx`, `base.css`, `syncWords.js`, `constants/app.js` |
| §10 | rows for Section, the toast region ("Messages"), FeedCard read only, LevelCard, CheckinCard `position`, CheckinPanel's column, the Sidebar brand, BackLink `link`, PrivacyNote (D-8 wording) | as above; `constants/spaces.js` |
| §11 | the gallery's new demos; the Ledger exception in the audit; the P7.3 and P7.4 harness passes (not ported) and their iOS counterparts | README "The gallery", `check-controls.mjs` |
| §12 | items 1 to 3 and 12 updated (2 still open on the web, 3 decided for the web); 13 to 15 added; Q6 settled (D-8); Q10 noted; Q11 (launch colour) added | spec §10.3, §10.12, §10.20, §10.25; decisions.md D-8 |
| §13 | `feedFigureText`, `sectionActionName`, the new `levelSummary` with vectors; `DesignMetrics`' new durations | as above |
| Appendix | the Toast row | C-13 |

### Vectors

Computed with Node 22 by running copies of the HEAD logic in a scratch
script outside the repo (the primitives are JSX, so their pure parts were
copied verbatim): `LevelCard.jsx`'s summary, drawn XP and link name (9
inputs, `toLocaleString` in en-US and de-DE), `Section.jsx#Action`'s name
(7), `FeedCard.jsx#Figure`'s words (4 counts, likes and replies),
FocusBar's desktop exit name (4: always `ariaLabel || label`, so nothing
changes on iOS), `app/Shell.jsx`'s You badge words (1 and 5), and the step
timing from `base.css` (180ms out, 45ms delay). The old LevelCard vectors
were retired. §3.7 was re-run with `node scripts/design/check-tokens.mjs
--verbose`: 520 checks, all pass, and the five sanity ratios are unchanged
(17.97/16.58, 5.70/6.06, 5.07/5.87, 3.39/3.77, 3.37/3.50). §12's
selected-state ratios were recomputed with the same luminance and ratio
functions: raised on `fill` 1.13/1.29, on `fill2` 1.19/1.22, `dim`→`ink`
2.66/2.11, `ink3`→`ink` 2.03/1.56, all unchanged.

### Checked and unchanged

- Every colour token in both themes: `tokens.css` gained only
  `--shadow-page` and the motion tokens, so §3.2 to §3.4 and the 520 pairs
  stand.
- Unchanged since `80b1978` (no diff to the JSX or the module CSS):
  `Chip`, `Segmented`, every chart (`charts/*`, `ProgressBar`), `icons.jsx`,
  `labels.js`, `fonts.css`, `index.js`, `shell/navIcons.jsx`, `Avatar`,
  `Card`, `Board`, `Inspector`, `Button`, `IconButton`, `Pick`, `Kbd`,
  `LinkOrButton`, `ChoiceCard`, `Checkbox`, `Swatches`, `ChipToggle`,
  `Select`, `ChipRadio`, `DayPicker`, `Stepper`, `Field`, `TextArea`,
  `SearchField`, `Disclosure`, `Empty`, `Skeleton`, `PrivacyNote`, `Dialog`,
  `Standings`, `Progress`, `CheckinHero`, `RatingInput`, `RepeatForm`,
  `YesNoInput`, `CountInput`, `NoteInput`, `ClockFace`, `UndoStrip`.
- CheckinQueue's, StepList's and the Sidebar check-in's new real spaces
  change nothing on iOS: their composed names already read "Water 8 of 8",
  "What kind: An amount. Change it", "6 to go, Start Evening check-in".
- The haptics row ("Vibrate on a tap", shown where `canVibrate()`) and
  `PreferencesSync` (a comment only); `keyboard.js`, `theme.js`,
  `utils/haptics.js`, `utils/labels.js`, `utils/boardTiles.js` (no diff).
- Spec §10 items 1 to 11 keep their numbers, so this file's citations
  (§10.1, §10.3, §10.4, §10.5, §10.10) still resolve.

### Not ported (web mechanism), said where the spec touches it

The View Transitions API and its `html[data-vt]` CSS (§5.5); the iOS-PWA tab
bar fix (§9.12 TabBar); the launch update gate and "Updating the app"
(§9.12 Sidebar); `document.title` (§8.1); `mobileAutofocus` as a guard
(§8.1, its rule kept); the scroll-padding properties `--tabbar-h`,
`--toast-room`, `--toast-foot-room`, `--toast-hold`, `--toast-band` (§8.2,
§9.7, as insets and a published height); the skip link and `.sr-focusable`
(§8.2); the harness's `--axe`, `--aria`, `--focus-walk` and `--motion`
(§11).

### Could not verify

- The SwiftUI in §5.5 (`stepSlide` with per-side animations, the iPad
  detail crossfade) was reviewed by eye; SwiftUI does not build on Linux.
- The 27 SDK's layered app-icon format and how it derives dark, tinted and
  clear looks (§3.6, marked).
- Whether a native pop restores VoiceOver focus to the control that opened
  the page by itself (§8.2 states the rule; 11 applies it and should test
  it).

## Update log (2026-12-16: web 71efad6 → ddecb23)

Brought up to date against `git diff 71efad6 ddecb23 -- src/ui` (32 files,
857 lines in and 55 out), read at web `ddecb23`; `src/ui/` is the same at
this branch's HEAD. The diff falls into three groups. #167's motion polish is
`useJustDone.js` (new), the done mark in `Tile` and `TrackerRow`,
ProgressBar's moving fill, Toast's and Menu's fade-out, and UndoStrip's
words. Phase 8's primitives are `charts/RouteLine.jsx` and its CSS (new),
TrackerRow's `details`, Tile's pending figure, AmountInput's and Stepper's
`decimals` and fitted figure, ListRow's `density`, `RowIcon` 36, Disclosure's
`controls`, FeedCard's `media`, and the Field, RepeatForm and CheckinQueue
CSS. The rest is `index.js`, `README.md`, and gallery sections 20 to 23.

Also read at `ddecb23`: `docs/design/spec.md` §3.5, §5, §6 "Routes", §7
and §8; `scripts/design/check-tokens.mjs`; `tokens.css`,
`base.css`, `fonts.css`, `icons.jsx`, `labels.js` and `shell/*`, all with no
diff; `src/state/toastStore.js` and `src/app/effects/Toaster.jsx` (the
toast's going). The following were read and are only cited here, because
another spec ports them:
- for 12: `src/screens/shared/RouteFigure.jsx`;
  `src/screens/tracker/MetricTiles.jsx`, `TrackerBody.jsx`, `History.jsx`,
  `Tracker.module.css` and `workout/ImportSheet.jsx` with its CSS;
  `settings/MetricsEditor.jsx`; `src/screens/trackers/BoardTile.jsx`;
  `src/screens/create/Preview.jsx` (New tracker's preview tile and row);
- for 09: `src/utils/route.js#projectRoute` and `src/utils/workout.js#routeLabel`;
- for 13: `src/screens/friends/FriendCard.jsx` and
  `src/screens/groups/Groups.jsx#ChallengeRow`;
- for 11: `src/screens/checkin/CheckinDone.jsx`.

### Sections changed

| Section | Change | Web source at HEAD |
|---|---|---|
| Head | one line on `ddecb23` and the files read; "Update logs" | |
| §2 | `Actions/JustDone.swift`; `Charts/RouteLine.swift`; `Environment+Design.swift` gains `routeHole`; TrackerKit `ChartGeometry.swift` also holds `RouteLineLayout` and `AmountFit` | `useJustDone.js`, `charts/RouteLine.jsx`, `AmountInput.jsx` |
| §3.1 | `@Entry var routeHole: RouteHole = .page` and `enum RouteHole { case page, canvas, surface, sunken }` (the web's `--route-hole`) | `charts/RouteLine.module.css`, `FeedCard.module.css`; 12's `ImportSheet.module.css`, `Tracker.module.css` |
| §3.7 | still 520 checks, all pass; Phase 8's drawings sit on pairs already asserted. `l.mark` on `sunken` (the import sheet's route) measured and asserted as an iOS-only pair (C-191). `l.mark` on `l.soft` (ProgressBar's tint tone) measured and called decorative | `check-tokens.mjs`, `tokens.css` (no diff) |
| §4.3 | AmountInput's rows step down to fit their slot | `AmountInput.jsx`, `AmountInput.module.css` |
| §4.4 | `AmountFit` (`min(base, slot / (max(fitLength, 1) × 0.55))`, the slot through `onGeometryChange`, the draft field too; `.minimumScaleFactor(0.5)` stays as a backstop); the reflow rule for TrackerRow's metric lines (no line limit, a figure never split, a break before the target) | `AmountInput.jsx#fitLen`, `TrackerRow.module.css` |
| §5.1, §5.3 | `RowIcon` 36; TrackerRow taller with metric lines; RouteLine's boxes 64×48, full × 88, full × 180 | `ListRow.module.css`, `TrackerRow.module.css`, `charts/RouteLine.module.css` |
| §5.5 | the token table: `--dur-card` the undo strip's words, `--dur-step` the done mark and the bar's fill, `--dur-fade` a toast going, `--dur-quick` a menu closing. New bullets: a toast going (fades and sinks 8pt over 120ms ease-in-out, untouchable and hidden at once); a menu closing (native, nothing ported); **the done mark** (`justDone`: a 1.08 pop on the settle curve over 300ms through `keyframeAnimator`, the check revealed left to right by a mask over 300ms ease-out, an opacity fade of 120ms under Reduce Motion, triggered only on false to true); the bar's fill (300ms settle, none under Reduce Motion); the undo strip's words; spec §3.5's motion sentence quoted | `useJustDone.js`, `Tile.module.css`, `TrackerRow.module.css` (`donePop`, `doneTick`), `ProgressBar.module.css`, `Toast.module.css`, `Menu.jsx`, `Menu.module.css`, `UndoStrip.module.css`, spec §3.5 |
| §8.1 | `role="img"` adds RouteLine; new rows `aria-controls` (no counterpart), `inert` and `aria-hidden` on a going overlay (`.allowsHitTesting(false)`, `.accessibilityHidden(true)`), and a static list beside a link (TrackerRow's lines folded into the open element) | `charts/RouteLine.jsx`, `Disclosure.jsx`, `Menu.jsx`, `TrackerRow.jsx` |
| §9.4 Stepper | `decimals: Int? = nil`; the keyboard and typing filter follow the effective places; rounding to the step, or to the places when given; nudge names through `stepText` | `Stepper.jsx` |
| §9.5 Field | a field in error that has keyboard focus: the web's 3px outline 2px out, iOS the system focus effect, never `.focusEffectDisabled()` on a field in error | `Field.module.css` |
| §9.6 ListRow, RowIcon, Disclosure | `density: .standard \| .tracker` (min 58, padding 7/6, text padding 0, title 700; `.standard` is the web's `'default'`); `RowIcon size 32 \| 36 \| 40` (36: radius 11, glyph 20); Disclosure's row alone (the web's `controls`), 8pt kept under an open row | `ListRow.jsx`, `ListRow.module.css`, `Disclosure.jsx` |
| §9.7 Toast, Menu | the going transition (`.asymmetric`, removal opacity and 8pt down over 120ms ease-in-out), applied by 11's `ToastHost`, no new `ToastView` parameter; the menu's close is native | `Toast.module.css`, `toastStore.js`, `Toaster.jsx`, `Menu.jsx` |
| §9.8 RouteLine (new) | `RouteLine(points:, start:, end:, viewBox:, label:, size:, tone:, align:, color:)`: points, not an SVG `d` (C-188); boxes; the meet fit, nothing clipped; non-scaling 2 / 2.5 / 3pt line, round caps and joins, no line under 2 points; marks r 3 / 4 / 5.5 in viewBox units, the end dot 0.8 r, the start ring r filled with the hole, together (under 2 r apart) the dot 0.4 r; the colours by tone and `routeHole`; one image named `label`, else "Route"; iPad; no motion; vectors | `charts/RouteLine.jsx`, `charts/RouteLine.module.css`, `README.md`, gallery 20 |
| §9.8 ProgressBar | the `.tint` tone (track `l.soft`, fill `l.mark`, no ring); the moving fill | `ProgressBar.jsx`, `ProgressBar.module.css` |
| §9.9 Tile | `valuePending` (C-189); the done mark on a toggle; the static tile; its accessibility (one element, the title as label, the figures as value, a pending figure reading nothing) | `Tile.jsx`, `Tile.module.css`, gallery 21 |
| §9.9 Tile kinds | the `session` kind's `chart.route` as `RouteFigureView(size: .md, tone: .tint)`; a compact half tile draws no route | `utils/boardTiles.js` (12), `BoardTile.jsx` |
| §9.9 TrackerRow | `details: TrackerRowDetails?` (lines, `more`): the metric lines' geometry and type, U+00A0 inside a figure, `ViewThatFits` breaking before the target; the done mark on a button action only; the lines spoken in the row's open element (C-190) | `TrackerRow.jsx`, `TrackerRow.module.css`, gallery 21 `MetricRows` |
| §9.10 FeedCard | `media` (a trailing builder, default `EmptyView`), the hole `surface`, the route's name | `FeedCard.jsx`, `FeedCard.module.css`, gallery 23 |
| §9.11 AmountInput | `decimals: Int? = nil`; the figure and the draft fitted (`AmountFit`); the format's default places; commit rounds to the places; nudge names through `stepText` | `AmountInput.jsx`, `AmountInput.module.css`, gallery 22 |
| §9.11 RepeatForm, UndoStrip, CheckinQueue | RepeatForm wraps (`ViewThatFits`: an HStack, else a trailing VStack 2 apart); UndoStrip's words rise 4pt and fade in on each change (`.id(text)`, 220ms ease-out, 120ms opacity under Reduce Motion), its buttons fade; the queue's reading one line, truncated, at most 55% of the row | `RepeatForm.module.css`, `UndoStrip.jsx`, `UndoStrip.module.css`, `CheckinQueue.module.css` |
| §10 | the nudge names with `decimals`; a RouteLine row ("Route"; callers pass 09's `routeLabel`) | `Stepper.jsx`, `AmountInput.jsx`, `charts/RouteLine.jsx` |
| §11 | the gallery's `ddecb23` demos (sections 20 to 23), a done-mark toggle and a ProgressBar driven by a button; the harness's `--motion` frames for the new motions | `README.md` "The gallery", gallery 20 to 23 |
| §12 | items 12 (how the done check draws in, I-73) and 13 (metric lines in the row's name, C-190) | as §5.5 and §9.9 |
| §13 | `DesignMetrics` `donePopScale` 1.08, `donePopPeak` 0.4, `stripRise` 4, `toastSink` 8; the iOS-only contrast pair; `A11yText` `TrackerRowDetails`, `detailLineText`, `trackerRowSpokenName`; `StepValue` `round(_:toStep:decimals:min:max:)` and `stepText`; `AmountFit` and `RouteLineLayout` (with the geometry, after `DayBoxesCounts`); the models screens feed (`chart.route`, `metricLines`, 09's `projectRoute` and `routeLabel`), all with vectors | as above |
| Appendix | `charts/RouteLine` → `RouteLine`; `useJustDone` → `.justDone(_:)` | |

### Vectors

Every vector below was computed with Node v22.23.5, `TZ=Europe/London`,
`en-US`, by scripts in a scratch folder outside the repo (named
`scratch/…` in the body). Each script runs verbatim copies of the pure
parts of the `ddecb23` JSX, because the primitives are components.
- `scratch/vectors.mjs`:
  - `clamp` from `Stepper.jsx` and `AmountInput.jsx` (one algorithm): 15
    inputs with and without `decimals`, the nudges and a three-step drag.
  - `stepText` and the nudge names: 8 steps, places and units.
  - `fitLen` and the figure size: 9 texts, and 8 sizes at bases 96 and 76.
  - `route.js#projectRoute`, run on a copy of `src/utils/route.js` and
    `tid.js` from `ddecb23`, over the gallery's `LOOP` (562 characters,
    160 points) at the three sizes: the start, the end, their distance
    against 2 r (16.022 / 6, 37.325 / 8, 69.411 / 11, so never together),
    and the box; a closed square (together, dot 1.6); the edges at r 4
    (7.9 together, 8 not) and r 3 (5.9, 6); r 5.5 at (6.6, 6.6) together
    (dot 2.2); one point and two equal points (null); a north-south line
    (`M80 93L80 7`); `align="end"` widths (126.3 → 141, 54 → 64, 10).
- `scratch/routeline.mjs`: RouteLine's `together` and the SVG meet fit
  over 8 boxes (the scale, x offset and y offset in §9.8). The meet rule
  is the SVG default written out (`preserveAspectRatio` `xMidYMid meet`,
  or `xMaxYMid` for `align="end"`), not a function copied from the web.
- `scratch/rowlines.mjs`: TrackerRow's drawn lines and the spoken name
  over gallery 21's `MetricRows` (Run, Ride), a row with no details
  (Weight) and empty lines (Run).
- `scratch/marksunken.mjs` and a probe run of `check-tokens.mjs`'s own
  luminance and ratio functions on a copy of `tokens.css` at `ddecb23`:
  - `l.mark` on `sunken` (light: brick 4.43, slate 5.13, mustard 3.65,
    moss 4.81, plum 5.73, kraft 4.27, grey 4.82; dark: 4.75, 5.54, 9.70,
    5.85, 5.45, 6.42, 5.25), so all are 3:1 or more;
  - `l.mark` on `l.soft`, lowest at 2.91 (mustard, light) and 2.79
    (brick, dark), the rest 3.01 to 4.66.
- `node scripts/design/check-tokens.mjs --verbose` on a `git archive` of
  `ddecb23`: 520 contrast checks, all ok. The five sanity ratios are
  unchanged (17.97/16.58, 5.70/6.06, 5.07/5.87, 3.39/3.77, 3.37/3.50).

### Checked and unchanged

- `tokens.css`, `base.css`, `fonts.css`, `icons.jsx`, `labels.js`,
  `shell/*`: no diff. So §3.2 to §3.6, §4.1, §4.2, §5.2, §5.4, §5.6, §5.7,
  §6 and §7 stand. There are no new icons: the done check is the SF Symbol
  `checkmark` §7 already maps.
- Every chart but ProgressBar (`MiniBars`, `MiniLine`, `DayBoxes`, `Ring`,
  `TrendLine`, `MonthGrid`, `HBar`, `ChartAX`), and every primitive the
  diff does not name (CountInput, Ledger, Standings, LevelCard, CheckinCard,
  CheckinPanel, the shell): no diff.
- `check-tokens.mjs` at `ddecb23` reports 2 failures. Both are its hex lint
  flagging a mailbox number in a postal address ("Suite 400 #747") in
  `src/constants/legal.js` (lines 38 and 176, from #168's legal pages),
  which is not a colour. The contrast checks
  all pass. iOS's colour lint greps Swift colour constructors, so it is not
  affected. Fixed on main by #175 (`42a9fe7`): `check-tokens.mjs`'
  `NOT_COLOURS` lists such words per file and blanks them before the hex
  rule reads the line; on the merged tree it prints "520 contrast checks
  … All passed."
- 12, 11 and 13 already cite what this update defines:
  - 12: RouteLine's heights 48 / 88 / 180 and marks 3 / 4 / 5.5,
    `TrackerRow(details:)`, `Tile(size: .auto)`, `ProgressBar(tone:
    .tint)`, the 88pt skeleton, and C-198 (no MapKit);
  - 11: a toast going, and the summary's route at `.sm` on `surface`;
  - 13: FeedCard's `media` route, and `ChallengeRow`'s compact form (36pt
    tile, tracker density).

### Not ported (web mechanism), said where the spec touches it

- `onAnimationEnd` as the end of the done mark (§5.5: the keyframes end by
  themselves).
- The `inert` attribute on a going toast (§8.1, §9.7: hit testing and the
  accessibility tree instead).
- `aria-controls` on Disclosure's row (§8.1, §9.6).
- The SVG path string `d` (§9.8: points instead, C-188).
- `vector-effect: non-scaling-stroke` (§9.8: the stroke is drawn after the
  transform).
- A metric line's CSS breaking (`TrackerRow.module.css`: `white-space:
  nowrap` on the figure, its `::after` space standing for the target's,
  the target an `inline-block`, `overflow-wrap: anywhere` on the list):
  §9.9 uses U+00A0 inside the figure and `ViewThatFits`.

### Not verified

- No Swift was compiled (SwiftUI does not build on Linux). This covers:
  - the `keyframeAnimator` with `LinearKeyframe(timingCurve:
    UnitCurve.bezier(...))` and the `onChange(of:)` trigger (§5.5);
  - `ViewThatFits` choosing the target's line break in a metric line, and
    RepeatForm's wrap (§9.9, §9.11);
  - the check's mask, and `.symbolEffect(.drawOn)` on `checkmark` in the
    iOS 27 SDK (§5.5, §12 item 12, marked);
  - `.id(text)` with an asymmetric transition on UndoStrip's words (§9.11).
- No screenshot was taken of the web gallery's `ddecb23` sections; the
  geometry is read from the CSS.
- RouteLine's fit is the SVG `meet` rule written out, not web code, and its
  vectors are computed, not measured from a render.
- 09's Swift `RouteProjection` (written at the same time as this pass)
  carries `d`, `start`, `end`, `box`, `width`, `height` and `viewBox`,
  with no list of points; RouteLine's `points` wait on C-188.

**Verification (adversarial), 2026-12-16.** Re-read `git diff 71efad6
HEAD -- src/ui` (32 files; `src/ui` is byte-identical at `ddecb23` and
HEAD, the later `src` changes all lying outside it, none touching a
primitive or a gallery section) and checked about 120 of the
update's claims against the JSX and CSS at HEAD and the callers
(`RouteFigure.jsx`, `MetricTiles.jsx`, `BoardTile.jsx`, `FriendCard.jsx`,
`CheckinDone.jsx`, `Groups.jsx`, `MetricsEditor.jsx`, `Tracker.module.css`,
`ImportSheet.module.css`, `toastStore.js`, `Toaster.jsx`, `tokens.css`'s
reduced-motion block, spec §3.5): every `clamp`, nudge and drag vector,
every `stepText` name, every `fitLen` and size, the RouteLine `together`,
projection and fit vectors, the two unasserted contrast rows, the 520
checks and the two hex hits, the TrackerRow drawn and spoken lines, and
the CSS numbers (the metric lines' 8 gap, 48 indent and 2 below, 1.08
at 40%, the 4pt and 8pt moves, 55%, 58 and 7/6, 36/11/20, the 88pt
block and its heights, `LEAVE_MS` 160 and 120). All were recomputed with Node
v22.23.5 over the web code copied from HEAD, in a scratch folder of their
own, and the float vectors and `pow` once more with Swift on Linux. Corrections:
- RouteLine's input (§9.8, C-188, Not verified): 09's
  `RouteProjection` exists now and has no list of points, only `d`;
  the ruling now asks 09 for `points` beside `d` and names its fields.
- The `AmountFit` vector "100.00" at 96 in 290.4 is 95.99999999999999,
  not 96 (`5.5 × 0.55` is 3.0250000000000004; Node and Swift agree).
- `metricLines` is 05's (`boardTiles.js`), not 12's (§9.9, §13); new
  C-193 makes its Swift result `TrackerRowDetails`, with a K2.6
  build-order note.
- §5.5: spec §3.5's sentence lists five new behaviours, not four; its
  reduced-motion sentence is quoted too.
- §5.5: the done mark is on any button action whose `pressed` turns true
  (TrackerRow without `href`, any Tile action), not only a toggle; the
  "check" is the action's icon, a words-only action only pops, it replays
  on each later false → true and an undo clears it.
- Not ported: the metric line's mechanism is `nowrap`, an `::after` space
  and an `inline-block` target; there is no `text-wrap` there.
- The two `check-tokens` hex hits are the mailbox number "#747" in a
  postal address, not a suite number (gone on main since #175's
  `NOT_COLOURS`, `42a9fe7`).
- The gallery's long figures are `22-Checkin`'s "Long figures"
  (`LONG_FIGURES`); there is no `LongFigures` identifier.
- ListRow `.tracker`: min 58 whatever `size` says (the web's rule
  outranks the size classes, so a subtitle row is 58, not 64).
- The iPad canvas hole covers History's thumbnails as well as the head
  route (§9.8, C-192); the import sheet's hole is its list's.
- `trackerRowSpokenName`: `more` only with lines, with a vector.
- §11: the gallery's surface panel sets `routeHole` `.surface`, the
  per-label bars are 30 to 90 of 100, and the card's route is a second
  made-up line (out and back, 140 points).
- §9.1 names `useJustDone` as §5.5's modifier; §13 notes V8's
  `10 ** -4` (harmless here).
Still unverified: all SwiftUI (none compiles on Linux), including whether
`.minimumScaleFactor` applies to a `TextField` (§4.4 sizes the field
itself either way); C-188 and C-193 need 09 and 05 to agree;
no web screenshots were taken.

### Reconcile (2026-12-17: web ddecb23 → 2ac5180, and what the build found)

Carried to web `2ac5180` (`git diff ddecb23 2ac5180`; this branch's HEAD
is the same for `src/ui`, `src/app`, `scripts/design` and spec.md). Of
the files this spec cites, the diff changes `tokens.css` (one token,
`--dur-reveal`), `base.css` (#172's reveal), `ListRow.module.css` and
`ui/README.md` (#173: a lit row's rules give way), `viewTransitions.js`
(`revealTransition`), spec.md §3.5, §6 (the sign-in's steps, the
Accounts sheet) and §10.5 (the update gate's reveal, not ported),
`spaces.js` (only the alpha line, which this spec does not quote;
`notEncrypted` unchanged), `SettingsRows.jsx` (the Accounts row; Vibrate
on a tap unchanged) and `legal.js` (the hex lint's line moved). It also
changes, with nothing here resting on it: spec.md's screen table and §7
(the Atmosphere words; no string here names the protocol),
`architecture.md`, `decisions.md` (D-29), `plan.md`, `youSettings.js`
(only `signOutMessage`; `levelCardProps` unchanged), and
`scripts/preview/README.md` and `shoot.mjs` (`--accounts`, and the
reveal frames §11 says have nothing to check on iOS). Read for P9.1 and
#172, not cited before: `useBootReveal.js`, `updateGate.js`,
`gate.js#drawnPhase`, `SyncStatus.module.css`,
`checkinDevice.js`, `SignIn.jsx` (its steps' transition), and the
screens' `Accounts.module.css`, `AccountFace.jsx` and `Auth.module.css`,
which are 11's (§11.1, §11.3): they compose Avatar, ListRow `size: .lg`
and Button and add no primitive and no token. Read again, unchanged:
`theme.js` and `PreferencesSync.jsx` (an account change, §3.6, §5.7).
Also applied: r-tk-verify §4's items for this spec (K1.4 as built), and
the renames 00 §5 lists for it (C-23, C-24, C-25, C-14's shell), and
09's taking of C-188.

| Section | Change | Rests on |
|---|---|---|
| Head | names `2ac5180` and what the build found | |
| §1 | a tracker's colour is `TrackerLabels.colorIdOf(_:)` | C-23, 00 §5, `Util/Labels.swift` |
| §2 | the tree as built: root `ios/Packages/TrackerKit/`, `Tools/export-tokens.mjs`, "(built)" on `RGBA`, `ThemedColor`, `NeutralTokens`, `LabelTokens`, `Contrast`, `Util/Labels.swift` (04's), `ContrastTests`, the generated `TokenOracle`, `LabelsTests`; `StepValue.swift` named; its sources import only Foundation; the generated files are never edited by hand | r-tk-verify §4 (§2, §13), the code, 00 §4.1 |
| §3.1 | the label code block is 04's built `TrackerLabel` (an explicit `displayName` switch) and `TrackerLabels` (`labelOf -> TrackerLabel?`, `colorIdOf -> TrackerLabel`); `LabelRole`, `LabelColors`, `LabelTokens.colors(_:)`, `color(_:_:)`, `ringWidth(_:)`, `ThemedColor.Theme` named | r-tk-verify §4 (§3.1, §3.2–3.3) |
| §3.2 | generated into `NeutralTokens` (61 tokens, `byCSSName`); an alias only when the same `var()` in both themes, so `--chip-fill`, `--checkin-sidebar`, `--checkin-sidebar-go` and `--checkin-sidebar-go-ink` are full `ThemedColor`s | r-tk-verify §4 (§3.2), `tokens.css`, `export-tokens.mjs` |
| §3.3 | `ringWidth` is `LabelTokens.ringWidth(_:)`; `displayName` and `labelName` named | the code |
| §3.4 | `Contrast.composite(_:label:theme:)` over `LabelComposite`, the 12 cases in the table's order, `missLine` and `tint90Ink` spelled out; all 168 bit-identical to the oracle and equal to the table rounded, so no ±1 allowance | r-tk-verify §4 (§3.4), the probe below |
| §3.6 | an account change keeps the device's `ui-theme` until the new account's preferences record lands, then the record wins | P9.1, 03 §2.2a, 11 §2.11, `theme.js`, `PreferencesSync.jsx` |
| §3.7 | the list is `ContrastPairs.all` (122 pairs → 520), tested against `TokenOracle`; ratios within 1e-12 relative (27 of 534 differ in the last bit); still 520 at `2ac5180`, all pass, no colour changed; the page check is `NeutralTokens.page` = `PAGE_COLORS`, the asset half A4.1's; the sunken pair is `ContrastPairs.iosOnly`, 14 checks; `RGBA(hex:)` takes 3, 4, 6 or 8 digits | r-tk-verify §4 (§3.7), the runs below |
| §5.3 | `--sidebar-w`: the column width is `(min: 220, ideal: 232, max: 260)` | 00 §5, C-14 (11's `AppSidebar`) |
| §5.5 | `--dur-reveal` 480ms, not ported (no update gate), no `Motion` or `DesignMetrics` value; the reduced-motion paragraph names the hand-off (through `canTransition`; the page and step kinds read reduced motion themselves) and the tokens it leaves alone; spec §3.5's new sentence quoted and its reduced-motion sentence's new ending; the `reveal` kind described after the kinds table, no iOS counterpart; an account change is no page transition; the step kinds also carry the sign-in's steps (Welcome back, the handle, Is this you?), inside its own frame on iOS | #172: `tokens.css`, `base.css`, `viewTransitions.js`, `useBootReveal.js`, `SyncStatus.module.css`, spec §3.5; 11 §2.1; #173: `SignIn.jsx`, spec §6, 11 §11.1 |
| §5.7 | `Haptics.enabled` keeps its value across an account change until the new record lands | P9.1, 11 §2.11 |
| §7 | the glyph is 05's `TrackerGlyph.name(for:kind:) -> GlyphName`; its order names a workout's sport and `plug` for a connected number, as the web's does | C-24, 00 §5; `trackerGlyph.js#glyphNameFor` |
| §9.1 | TrackerLabel: `TrackerLabels.colorIdOf(_:)` and `labelOf(_:)`, 04 owns the rules; KbdHint: the shortcuts setting is the device's, so an account change leaves the hints alone | C-23, 00 §5; `checkinDevice.js`, 11 §2.12 |
| §9.6 | ListRow: the rules either side of a lit row (current, keyboard focus, an iPad pointer on an interactive row) give way over 120ms ease-out; `ConceptList` draws the rules from the rows' lit preference; a native `List` hides the lit row's separator (marked unverified); the hover and `current` fills and the focus ring are one rounded block on the row's main part, a `trailing` control outside it; the fill's fade stays under Reduce Motion, as `--dur-quick` does on the web | #173: `ListRow.module.css`, `ui/README.md`; `tokens.css`, `base.css` |
| §9.8 | RouteLine's `points` are 09's `RouteProjection.points` (C-188 taken by 09 3.2, 5.1.9), mapped to `CGPoint`; the Swift names `WorkoutRoute.projectRoute` and `Workout.routeLabel(_:day:distance:)` | 09 3.2, 09's For 00 |
| §9.11 | CheckinQueue's rows are `CheckinQueue.Row` (04's `QueueItem` keeps its name) | 00 §5, C-25 |
| §9.12 | TabBar: in 11's `App/PhoneShell.swift` under `AppRootView`; Sidebar: the column width `(min: 220, ideal: 232, max: 260)`, #172's going of "Updating the app" not ported either, an account change puts the new account in the foot with no motion | 00 §5, C-14; `SyncStatus.module.css`, 11 §2.1 |
| §10 | RouteLine's row names `Workout.routeLabel(_:day:distance:)` | 09 |
| §11 | the `--motion` row: the reveal frames have nothing to check on iOS | `scripts/preview/README.md` |
| §13 | Tokens and colour as built (`RGBA.over`, `RGBA.mix`, `rounded()`, `hexString`, `Contrast.luminance`, `Contrast.ratio` for `contrastRatio`, `Contrast.color`, `Contrast.composite`, `LabelComposite`, `ContrastPairs.all/iosOnly/decorative/evaluate/checks`, `NeutralTokens.byCSSName` and its shadow colours), what is not built yet; Labels and glyphs: 04's `TrackerLabels`, 05's `TrackerGlyph.name(for:kind:) -> GlyphName` in §7's order; RouteLine's and the screens' route names | r-tk-verify §4, C-23, C-24, 09 |
| Appendix | `labels.js` → TrackerKit `Util/Labels.swift` (04's), `TrackerLabels` | C-23 |
| For 00 | 00 §5's rows for 10 all applied; C-193 taken by 05 and 12; `export-tokens.mjs` is 00 §1.1's tree row; the launch-colour check's asset half is A4.1's | 00 §1.1, §5; 05 2.13.3, 3.1; 12 §2.5 |

Checks run for this pass (scratch under `rec-10/`, nothing written to
the repo):
- `node ios/Tools/export-tokens.mjs` on a `git archive` of HEAD: "61
  neutral tokens and 4 shadow colours, 7 labels × 15 roles, 520 contrast
  checks (matching scripts/design/check-tokens.mjs), 3 files, 0 written",
  so `--dur-reveal` changed no generated file.
- `node scripts/design/check-tokens.mjs --verbose`: 520 contrast checks,
  all ok; the five sanity ratios unchanged. It still exits with the two
  hex-lint hits on "#747" in `legal.js`, now lines 38 and 178 (at
  `2ac5180`; #175 ended them, and at `42a9fe7` the check passes).
- `swift test --package-path ios/Packages/TrackerKit --filter
  'ContrastTests|LabelsTests'` (Swift 6.4.1, Linux): 25 tests in 2 suites
  passed.
- A probe package over TrackerKit and a copy of `TokenOracle.swift`:
  `ContrastPairs.all.count` 122, 520 checks; 27 of the 534 ratios (the
  520 and the 14 sunken) differ from V8's in the last bit, at most
  3.48e-16 relative; all 168 composites bit-identical.

Rerun by the reconcile's check (scratch under `rec-10-check/`):
`export-tokens.mjs` on an archive of the whole of HEAD (0 written, the
same counts), `check-tokens.mjs` (520, the same two hex hits), the
`swift test` filter (25 passed) and the probe (122 pairs, 520 checks, 27
of 534 in the last bit, 168 composites bit-identical), all as above.

Not verified: no SwiftUI was compiled (ListRow's lit preference and
`Group(subviews:)`, the native `List` separator, §9.6); 11's no-reveal
decision is taken as given (11 §2.1), and so is its account-change
restart (C-197).

### For 00 and the README

**New Swift files for 00 §4**

| Path | Contents | Owner | Suite |
|---|---|---|---|
| `ios/Tracker/DesignSystem/Charts/RouteLine.swift` | `RouteLine`, its `Size`, `Tone`, `Align` (the path is 23 §6.19's `RoutePath: Shape`) | 10 | previews; the gallery |
| `ios/Tracker/DesignSystem/Actions/JustDone.swift` | `.justDone(_ done: Bool)`, the done pop and check (§5.5) | 10 | previews; the gallery |
| TrackerKit `DesignTokens/ChartGeometry.swift` (existing file, new types) | `RouteLineLayout`, `AmountFit` | 10 | `ChartGeometryTests` |
| TrackerKit `DesignTokens/A11yText.swift` (existing file, new types) | `TrackerRowDetails`, `detailLineText`, `trackerRowSpokenName` | 10 | `A11yTextTests` |
| TrackerKit `DesignTokens/StepValue.swift` (existing file) | `round(_:toStep:decimals:min:max:)`, `stepText(step:decimals:format:)` | 10 | `StepValueTests` |
| TrackerKit `DesignTokens/DesignMetrics.swift` (existing file) | `donePopScale`, `donePopPeak`, `stripRise`, `toastSink` | 10 | |
| `Tests/TrackerKitTests/Design/ContrastTests.swift` (existing file) | the iOS-only `l.mark` on `sunken` pair, outside the 520 | 10 | `ContrastTests` |

`Environment+Design.swift` gains `routeHole` and `RouteHole`; it is an
existing file.

**Renames for 00 §5:** none. One spelling to note: ListRow's `density:
.standard` is the web's `density="default"` (`default` is a Swift keyword).

**Proposed rulings**

- **C-188.** 09's `RouteProjection` (the Swift result of
  `route.projectRoute`, which as 09 writes it holds `d`, `start`, `end`,
  `box`, `width`, `height` and `viewBox`) gains `points: [Point]`: the
  points `d` prints, in its order (rounded to the projection's places, a
  point equal to the last one written left out), so `d` is exactly those
  points as `M` and `L` commands. `RouteLine` takes `points`, `start`,
  `end` and `viewBox` (`width` × `height`, never `box`) and never parses an
  SVG path. 12's `RouteFigureView` passes them through (re-projecting for
  `align: .end` as `RouteFigure.jsx` does), and 23 §6.19's
  `RoutePath(points:viewBox:)` already assumes the list.
- **C-189.** A pending metric figure is `Tile(valuePending: true)`,
  an 88pt skeleton in the figure's place. 12's `MetricTilesView` uses it
  rather than passing a view as the value.
- **C-190.** TrackerRow's metric lines are spoken inside the row's
  open element, after the subtitle, as `label text, target`, then `more`.
  The lines themselves are hidden, so a row stays two elements. 12 §2.8
  already does this.
- **C-191.** `ContrastTests` asserts `l.mark` on `sunken` at 3:1 or
  more in both themes for all seven labels. The web asserts nothing there,
  so this pair sits outside the 520-check parity count.
- **C-192.** RouteLine's start ring is filled from the environment's
  `routeHole`. 12 sets `.canvas` on the iPad tracker page (its head route
  and History's thumbnails) and `.sunken` in the import sheet's list, and
  FeedCard's `media` sets `.surface`. Everywhere else it defaults to
  `.page`.
- **C-193.** 05's `boardTiles.metricLines` returns 10's
  `TrackerRowDetails?` (TrackerKit `DesignTokens/A11yText.swift`: `lines`
  of `Line(id:, label:, text:, target:)`, the web's `key` as `id`, and
  `more`), so 12's rows hand it to `TrackerRow(details:)` unchanged. It is
  a plain value type with no dependency: port it with K2.6 (05's
  `metricLines`) or before, not with the rest of K2.9.

**Owner question**

- **I-73.** How the done check draws in:
  - (a) a left-to-right mask over 300ms ease-out, matching the web frame
    for frame (default);
  - (b) the system's `.symbolEffect(.drawOn)` on `checkmark` (its own
    timing; unverified in the iOS 27 SDK).

  Reduce Motion is an opacity fade of 120ms either way.

**Cross-spec notes (no ruling needed)**

- 12's area page draws 13's `ChallengeRow(compact: true)`, which is
  `ListRow(density: .tracker)` with `RowIcon(size: 36)` (web
  `Groups.jsx#ChallengeRow` with `compact`). 13 says "36 pt tile, tracker
  density", which matches this file's names.
- 12's Metrics editor uses Disclosure's row-alone form (web
  `MetricsEditor.jsx`, `controls=`).
- 11's summary draws 12's `RouteFigureView` (11 writes the web's name,
  `RouteFigure`) small on `surface` and names no alignment. The web passes
  `align="end"` there (`CheckinDone.jsx`), so the drawing sits against the
  row's trailing edge; 11 should pass `align: .end`.

**Build plan**

- **K2.9:** add `RouteLineLayout`, `AmountFit`, `StepValue`'s `decimals`
  rounding and `stepText`, and `A11yText`'s TrackerRow words
  (`detailLineText`, `trackerRowSpokenName`), with their vectors.
- **K2.6:** `TrackerRowDetails` itself lands with (or before) 05's
  `metricLines`, which returns it (C-193).
- **K1.4:** add the iOS-only sunken pair to the contrast tests.
- **A4.2:**
  - add `RouteLine`, `.justDone`, ProgressBar's `.tint` tone and moving
    fill, TrackerRow's `details`, Tile's `valuePending`, AmountInput's and
    Stepper's `decimals` and fitted figure, ListRow's `density`, `RowIcon`
    36, Disclosure's row alone, FeedCard's `media`, and the toast's and
    UndoStrip's motion;
  - add gallery pages matching web sections 20 to 23.

**Added by the reconcile:**

*New files for 00 §4* (none new; built paths and names to carry in)
- 00 §4.1 DesignTokens: the root is `ios/Packages/TrackerKit/`, not
  `ios/TrackerKit/` (the "Proposed as" column). Built in K1.4: `RGBA.swift`
  (`RGBA`, `init(_: UInt32, a:)`, `init?(hex:)`, `over(top:bottom:)`,
  `over(_:)`, `mix(_:_:fraction:)`, `rounded()`, `hexString`),
  `ThemedColor.swift` (`ThemedColor`, `ThemedColor.Theme`),
  `NeutralTokens.swift` (generated; `byCSSName`, and §3.5's four shadow
  colours), `LabelTokens.swift` (generated; `LabelRole`, `LabelColors`,
  `colors(_:)`, `color(_:_:)`, `ringWidth(_:)`), `Contrast.swift`
  (`Contrast`, `LabelComposite`, `ContrastPair`, `ContrastCheck`,
  `ContrastPairs`: `all`, `iosOnly`, `decorative`, `evaluate`, `checks`).
  Not built: `DesignMetrics.swift`, `ChartGeometry.swift`,
  `A11yText.swift`, `StepValue.swift`.
- 00 §1.1's `export-tokens.mjs` row (the tree): it also writes
  `Tests/TrackerKitTests/Design/TokenOracle.swift` (check-tokens' own
  checks and ratios, the decorative pairs, the sunken pair, the 168
  composites, `PAGE_COLORS`), and reads `check-tokens.mjs` (its own code
  and pairs, and its `--verbose` output to match) and `src/app/theme.js`
  as well as `tokens.css`.
- 00 §4.6 `Tests/TrackerKitTests/Design/`: `TokenOracle.swift` (generated,
  not a suite) beside `ContrastTests`.

*Renames for 00 §5*
- None new. 00 §5's rows for 10 (`labelOf(_:) -> TrackerLabel` →
  `TrackerLabels.colorIdOf(_:)`, `Util/Labels.swift`; `glyphNameFor` →
  `TrackerGlyph.name(for:kind:) -> GlyphName`; `ConceptIconName` →
  `GlyphName`; `colorIdOf(tracker:)` → `TrackerLabels.colorIdOf(_:)`) are
  now applied in §1, §2, §3.1, §7, §9.1, §13 and the Appendix, and so is
  the root `ios/Packages/TrackerKit/` (§2). Its last three rows are applied
  too: `QueueItem` → `CheckinQueue.Row` (§9.11, C-25), `App/RootView.swift`
  → 11's `AppRootView` and `PhoneShell` (§9.12), and the sidebar's
  `.navigationSplitViewColumnWidth(min: 220, ideal: 232, max: 260)` (§5.3,
  §9.12); `ToastCenter` and `BackLink(_:plain:link:target:)` were before.
  `contrastRatio` is `Contrast.ratio(_:_:)` as built. 09's
  `route.projectRoute` and `workout.routeLabel` are written
  `WorkoutRoute.projectRoute` and `Workout.routeLabel(_:day:distance:)`.

*Pitfalls for 00 §6.4*
- Foundation's `pow` on Linux and V8's `Math.pow` can differ in the last
  bit (27 of 534 contrast ratios, at most 3.5e-16 relative). Compare a
  ratio ported from the web within 1e-12 relative, never for equality; the
  printed two places and the compositing (`+`, `*`, `/`) agree exactly.

*C-new and I-new*
- C-188: taken by 09 (3.2's `RouteProjection.points`, vectors in
  5.1.9); §9.8 now cites it, so nothing is left to rule.
- C-193: taken by 05 (2.13.3, 3.1 and its For 00 renames:
  `metricLines` returns `TrackerRowDetails?`, `MetricLines` and
  `MetricLine` gone, `key` → `id`) and by 12 §2.5, so nothing is left to
  rule and this file records no conflict with 05. 05's 3.1 row and 3.3
  block no longer name `TrackerGlyph.colorId(of:)` either: 00 §5's
  `TrackerLabels.colorIdOf(_:)` (built, K1.4) is the one name.
- No new C-new or I-new. `--dur-reveal` needs none: 11 §2.1 drops the
  reveal with the update gate, and this file agrees.

*README build plan*
- K1.4: done as built (`TrackerLabel`/`TrackerLabels`, `RGBA`,
  `ThemedColor`, `Contrast`, the generated tokens and `TokenOracle`, the
  contrast tests with the iOS-only sunken pair); tick it, and S0.4's
  "`export-tokens.mjs` waits for K1.4" is done too.
- `DesignMetrics` (10 §5, §13) is in no item: add it to K2.9's list (A4.1
  reads it).
- A4.1: the asset half of the launch-colour check (`LaunchBackground`
  equal to `NeutralTokens.page`) moves here, since it needs the app.
- A4.2: add ListRow's lit-row rules (§9.6).
- `--dur-reveal` adds nothing to the plan.

### Update (2026-12-17: web 7ad3c23, #177's rest and #176)

Carried to web `7ad3c23` (main). From #177 (`git diff 2ac5180 9c1794f --
src/ui`): ProgressBar's `mark`, SolidHero's `progress.mark`, the
gallery's `20-Data` and `src/ui/README.md`. From #176 (`git diff
3ecea517 7ad3c23e -- src/ui scripts/design`): `StarRating.jsx` and its
CSS, `ScrollFoot.jsx` and its CSS, `scrollEdges.js`, `base.css`,
`tokens.css` (`--fade-edge`, `--fade-foot`), `Sheet.*`, `Inspector.jsx`,
`Ledger.jsx`, `shell/TabBar.*`, `icons.jsx` (`film`), `index.js`, the
gallery's `11-Choosing` and `24-Shell`, `src/ui/README.md` and
`check-controls.mjs` (`choosingMore()`). Read too: spec.md §5 "Scroll
edges", §8 and §10.35, the screens that call `ScrollFoot` and
`useScrollEdges` (for §6.5's callers), and `utils/trackerGlyph.js` (the
glyph order). This branch's HEAD is the same as `7ad3c23` for `src`,
`scripts`, `lexicons`, `backend` and `ios/Tools`.

| Section | Change | Rests on |
|---|---|---|
| Head, Contents | Update (2026-12-17, web `7ad3c23`): the spec follows `7ad3c23`; the files read; item 6 names §6.5 | |
| §2 | Update (2026-12-17, web `7ad3c23`): `Layout/ScrollEdges.swift` and `ScrollFoot.swift`, `Choosing/StarRating.swift`; `hardwareKeyboard` in `Environment+Design.swift`; TrackerKit `DesignTokens/ScrollEdgeState.swift` (new), `fadeEdge`/`fadeFoot` in `DesignMetrics`, `ProgressBarGeometry` in `ChartGeometry`, `starText` in `A11yText`, `StarSteps` in `StepValue`; the suite `ScrollEdgeStateTests` | names.md (the three app paths); #176 |
| §3.1 | Update (2026-12-17, web `7ad3c23`): `@Entry var hardwareKeyboard: Bool = false`, which lifts the scroll edges | spec §8; §6.5 |
| §5.3 | Update (2026-12-17, web `7ad3c23`): rows `--fade-edge` 24 and `--fade-foot` 32; literal sizes for the bar's mark (2 wide, 4 past each edge, a 1.5 ring) and the stars (`.md` 44 boxes, 32 star; `.sm` 16 boxes, 14 star) | `tokens.css`, `ProgressBar.module.css`, `StarRating.module.css` |
| §5.5 | Update (2026-12-17, web `7ad3c23`): the scroll edges' fades come and go over 120ms ease-out and stay under Reduce Motion; the arrow's motion is not ported; the mark moves at once | `ScrollFoot.module.css`, `base.css`, `tokens.css`, `ProgressBar.module.css` |
| §6.2 | Update (2026-12-17, web `7ad3c23`): a page's flow foot is placed through `.scrollFoot`, which adds the fade | `ScrollFoot.jsx` |
| §6.5 (new) | Update (2026-12-17, web `7ad3c23`): the scroll edges: spec §5, §8 and §10.35 quoted; the web's parts set against iOS; the system's scroll edge effect does the tab bar's and the toolbars' fade; `ScrollEdgeState`; `.scrollEdges(_:)` (a drawn mask); `ScrollFoot` and `.scrollFoot(…)` (a safe-area inset with a drawn fade); the fades lift while a hardware keyboard is connected; the flow's arrow is not drawn, the scroll indicator flashes instead; the callers by spec | `scrollEdges.js`, `ScrollFoot.*`, `base.css`, `TabBar.*`, `Sheet.*`; 00 §8 I-25; 23 §6.6; 11's `GCKeyboard` reading |
| §7 | Update (2026-12-17, web `7ad3c23`): `ConceptIcon.film` and its row (stroke 2, the rect and the sprocket path); the glyph order gains a Books or Films tracker's own glyph before the plug | `icons.jsx`, `trackerGlyph.js` (D-31) |
| §8.1 | Update (2026-12-17, web `7ad3c23`): StarRating's slider (one adjustable element, its words as the value) and its read-only image | `StarRating.jsx` |
| §8.2 | Update (2026-12-17, web `7ad3c23`): the scroll edges lift for the keyboard | spec §8 |
| §9.2 | Update (2026-12-17, web `7ad3c23`): InspectorPanel's body takes `.scrollEdges()`; entries for ScrollFoot and the scroll edges, pointing at §6.5 | `Inspector.jsx`, `ScrollFoot.jsx`, `scrollEdges.js` |
| §9.4 | Update (2026-12-17, web `7ad3c23`): StarRating: signature, `StarShape`, geometry, fills, a tap's half or whole star and clearing, the iPad pointer's preview, the hardware keys, the change rule, a `.selection` haptic (iOS only), read only, accessibility, contrast | `StarRating.jsx`, `StarRating.module.css`, check-controls L671 to L690; §5.7 |
| §9.6 | Update (2026-12-17, web `7ad3c23`): SolidHero's `progress` carries `mark`, passed to its on-solid bar | `SolidHero.jsx` (#177) |
| §9.7 | Update (2026-12-17, web `7ad3c23`): SheetScaffold's body takes `.scrollEdges()`; the web's body scroll padding is not ported | `Sheet.jsx`, `Sheet.module.css`; `ReportSheet.module.css`'s own fade retired |
| §9.8 | Update (2026-12-17, web `7ad3c23`): ProgressBar's `mark: Double?`: where the tick stands, its geometry, tick and ring by tone, no animation, hidden; `fill` through `ProgressBarGeometry` | `ProgressBar.jsx`, `ProgressBar.module.css` (#177), `TrackerBody.jsx#TrackerFigure` |
| §9.9 | Update (2026-12-17, web `7ad3c23`): Ledger's sideways scroller takes `.scrollEdges(.horizontal)` | `Ledger.jsx` |
| §9.12 | Update (2026-12-17, web `7ad3c23`): the tab bar's fade (`watchContentOver`) is the system's scroll edge effect | `TabBar.jsx`, `TabBar.module.css` |
| §10 | Update (2026-12-17, web `7ad3c23`): StarRating's "Stars" and its value words | `StarRating.jsx` |
| §11 | Update (2026-12-17, web `7ad3c23`): the gallery's mark specimens (Data), the star rating (Choosing) and the scroll edges (Shell, its first frame without the arrow); a StarRating UI test mirroring `choosingMore()`; the scroll edges in the motion row | gallery `20-Data`, `11-Choosing`, `24-Shell`; check-controls |
| §12 | Update (2026-12-17, web `7ad3c23`): known gap 16, the scroll edges' three iOS differences and the unverified SwiftUI | §6.5 |
| §13 | Update (2026-12-17, web `7ad3c23`): `DesignMetrics.fadeEdge`/`fadeFoot`; `GlyphName` has 21 cases, `film` between `project` and `plug`; `starText` (22 vectors), `StarSteps` (clamp 9, fills 11, change 6, keys 35, press 25, the check-controls walk of 9 readings), `ProgressBarGeometry` (14), `ScrollEdgeState` (box 16, foot 10) | `scratch/stars.mjs`, `bar2.mjs`, `edges.mjs` (below) |
| Appendix | Update (2026-12-17, web `7ad3c23`): rows for `ScrollFoot`/`scrollEdges.js` and `StarRating`/`starText` | |
| §6.5 | Update (2026-12-17, web `7ad3c23`): `.scrollEdges`' mask and `ScrollFoot`'s fade are drawn by this file, measured with `onScrollGeometryChange` over `ScrollEdgeState`, never setting or wrapping `scrollEdgeEffectStyle` (the native chrome's, `.automatic`); Edit profile's foot is a `.scrollFoot` only when 13 draws one rather than its sheet's toolbar | the reconcile's correction to names.md; 13 §15.1, §15.2 item 8 |
| §8.1 | Update (2026-12-17, web `7ad3c23`): the `mobileAutofocus` exceptions gain a book's or film's search field that a tap on Back brings back (the keyboard rises) | `BookSheet.jsx`, `FilmSheet.jsx` (`back`: `requestAnimationFrame(() => fieldRef.current?.focus())`), `mobileAutofocus.js#autoFocusedField`; 14 §9.3 |
| §9.2 | Update (2026-12-17, web `7ad3c23`): the scroll edges' entry says the mask is drawn and measured, not `scrollEdgeEffectStyle` | §6.5 |
| §9.4 | Update (2026-12-17, web `7ad3c23`): DayPicker binds TrackerKit's `DayChoice` (05's `TrackerPageLog.swift`) and the app declares none (C-25); `range` is `PartialRangeThrough<Date>` (the web's `max`; the anatomy's `…today`); `legend`, `labels` and `dateHint` defaults; the date field labelled `labels.field` | `DayPicker.jsx`, `LogSheet.jsx`, `FilmSheet.jsx`; 05 §3 (`DayChoice`, `logDate(for:picked:now:cal:)`); 14 §8.3 |
| §9.5 | Update (2026-12-17, web `7ad3c23`): `ConceptTextArea`'s cap is a browser's `maxLength`: growth past it is undone (cut to the cap from within it, put back from over it), a value already over it is never cut, lengths in UTF-16 units | `TextArea.jsx` (`maxLength` on the `<textarea>`, `CharCount`'s `Math.max(0, max - length)`); 14 §9.6 |
| §9.6 | Update (2026-12-17, web `7ad3c23`): ListRow's drawn slots, a second initialiser taking `subtitle` and `value` as views with `a11yValue`; the enums named `ListRowSize`, `ListRowVariant`, `ListRowDensity`; the accessibility bullet reads `a11yValue` | `ListRow.jsx`, `ListRow.module.css` (`.text`, `.subtitle`, `.value`, `.hasSub`), `LibraryParts.jsx` (`BookRow`, `FilmRow`), `Library.module.css` (`.lines`, `.bar`); 14 §6.3, §6.4, §10.2 |
| §9.7 | Update (2026-12-17, web `7ad3c23`): SheetScaffold's head in full (`HStack(spacing: 12)` padded 0 6; top-aligned with the titles 4 down and the description 4 below without a leading; centred, nothing above, the description straight under with one; the × 6pt into the padding; no top margin on iPad); one rule for a foot `Close` beside the ×: the web's words sheet by sheet, both stay, the foot's carries `.cancelAction` | `Sheet.jsx`, `Sheet.module.css` (`.head`, `.withLeading`, `.titles`, `.desc`, `.close`, `.responsive .head`); `LogSheet.jsx`, `LibrarySheet.jsx`, `BookSheet.jsx`, `FilmSheet.jsx`, `ReportSheet.jsx`, `MatchSheet.jsx`, `ImportSheet.jsx`, `PhotoViewer.jsx`, `SettingsRows.jsx` L534; 24 §8.6; 14 §9.1, §9.2 |
| §6.5 | Reconcile (2026-12-17, web `7ad3c23`): `ScrollEdgeState.box` holds the position to `0...max(room, 0)`, so a bounce reads as the end it passed (no start fade on a pull past a box's top, none at either end of a box whose content fits); iOS takes no `abs`, the web's being there for a right-to-left `scrollLeft`; `footHidden` takes the offset as it is (decided here, not a ruling) | `scrollEdges.js` (`watchScrollEdges`: "Sideways in a right-to-left page counts down from 0."); spec §5 ("a page at its end shows none"); 23 §6.6 (`contentOffset` "may extend before zero … when rubber banding") and its device check 1 |
| §6.5, §12 item 16 | Reconcile (2026-12-17, web `7ad3c23`): `safeAreaBar` and `onScrollGeometryChange` cite their declarations in 23 §6.6, not "23's verified list"; each **[unverified]** names its device check there (1 the offsets, 2 a `List`, 4 the indicator flash, 6 the system's effect beside a bar, 7 a mask over the focus effect); item 16 lists the held position as a fourth difference and its SwiftUI as 23 §6.6's checks 1 to 7 | 23 §6.6 ("Scroll edges: what 10 §6.5 rests on", Apple's DocC, 2026-12-18) |
| §9.6 | Reconcile (2026-12-17, web `7ad3c23`): ListRow's drawn slots: 14 §6.3's bar sits 8 below the last line (the column's 2 and the bar's own 6), at most 220 wide | `Library.module.css` (`.lines` gap 2px, `.bar` margin-top 6px, max-width 220px), `LibraryParts.jsx` (`BookRow`: the bar inside `.lines`); 14 §6.3 |
| §13 | Reconcile (2026-12-17, web `7ad3c23`): `ScrollEdgeState`'s group "box" reads its sideways rows from the leading edge (0, 150, 699, 700; the web's −150, −699, −700 were its right-to-left reading); a new group "bounce", 8 rows, with the web's reading beside the 5 that differ | `reconcile/f10/scratch/bounce.mjs` (below) |

Checked and already carried, no change: `starText` (10's, §13) beside
14's `Library.starWords` (the record's), §13 says so; ProgressBar's
`mark` (§9.8) and SolidHero's `progress.mark` (§9.6); `ConceptIcon.film`
(§7); `.scrollFoot`'s `background` comment (§6.5: `Palette.page` on a
phone, `Palette.surface` or `Palette.canvas` on iPad, each screen's CSS
at `7ad3c23`). Not this file's: the `.onCard` card inside a chosen
ChoiceCard is `settings/Form.module.css`'s, a screen's style that 12
§10.6 draws itself; `src/ui/` has no such primitive.

Checks run for this pass (scratch under `s09p10/10w/scratch/`, nothing
written to the repo; Node 22 at `/opt/node22/bin/node`,
`TZ=Europe/London`; none of these vectors reads a date):
- `git diff --stat 7ad3c23e HEAD -- src scripts lexicons backend
  ios/Tools`: empty.
- `node scripts/design/check-tokens.mjs`: "520 contrast checks in 2
  themes x 7 labels, 724 source files scanned (hex allowed only in
  src/ui/tokens.css). All passed."
- `node ios/Tools/export-tokens.mjs` on a `git archive` of HEAD: "61
  neutral tokens and 4 shadow colours, 7 labels × 15 roles, 520 contrast
  checks (matching scripts/design/check-tokens.mjs), 3 files, 0 written".
  `--fade-edge` and `--fade-foot` are sizes, so no generated file
  changes; the three generated files are identical to the repo's.
- `stars.mjs`: `starText`, the value clamp, `set`, `at` and `onKeyDown`
  cut from `StarRating.jsx` and run as is (fake events and a fake box
  220 wide); the groups "starText(v)", "value clamp", "fills", "keys",
  "check-controls L671-L690 walk", "press" and "set(n)" give §13's
  vectors. `star-path.mjs`: the star's ten absolute points (§9.4).
- `bar.mjs` and `bar2.mjs`: the `pct` and `at` lines cut from
  `ProgressBar.jsx`; the Swift shares agree with the web's percent within
  1e-12 for all 14 rows.
- `edges.mjs`: `scrollEdges.js` imported and run on fake elements
  (`watchScrollEdges`, `watchContentOver`), `useFootOver`'s measure with
  `hiddenUnder` and `flowBefore` cut verbatim; the groups "box", "foot"
  and "tab bar" (the last not ported).
- `scripts/design/check-controls.mjs` was not run (it needs Playwright,
  which is not installed here); its StarRating rows (L671 to L690) were
  reproduced on the component's own code above.

Not verified: no SwiftUI was compiled (no Apple SDK on Linux):
`onScrollGeometryChange` and its offsets, `scrollIndicatorsFlash`, a mask
over the system's focus effect, the system's scroll edge effect beside a
`safeAreaInset` bar, a VoiceOver double-tap on StarRating, and
`onContinuousHover` (§6.5, §9.4, §12 item 16). Their declarations are in
23 §6.6 (Apple's DocC, fetched 2026-12-18); their behaviour is its device
checks 1 to 7, a bounce's offsets among them (check 1).

The reconcile's `bounce.mjs` (scratch `s09p10/reconcile/f10/scratch/`,
Node 22, `TZ=Europe/London`; no date read) imports `src/ui/scrollEdges.js`
and runs `watchScrollEdges` on fake boxes twice per row: on the position
as given (the web) and on the position held to `0...max(room, 0)` (iOS).
24 rows: the 16 in range agree; of the 8 out of range, 5 differ (a pull
before zero, and a box whose content fits pulled either way).

### For 00 and the README (web 7ad3c23)

**New Swift files for 00 §4.1**

| Path | Contents | Owner | Suite |
|---|---|---|---|
| `ios/Tracker/DesignSystem/Layout/ScrollEdges.swift` | `.scrollEdges(_ axis: Axis = .vertical)`, its modifier and `EdgeFade` (§6.5) | 10 | previews; the gallery |
| `ios/Tracker/DesignSystem/Layout/ScrollFoot.swift` | `ScrollFoot`, `.scrollFoot(background:endPadding:hint:_:)` (§6.5) | 10 | previews; the gallery |
| `ios/Tracker/DesignSystem/Choosing/StarRating.swift` | `StarRating`, `StarRating.Size`, `StarShape` (§9.4) | 10 | previews; the gallery; the UI test in §11 |
| TrackerKit `DesignTokens/ScrollEdgeState.swift` (new) | `ScrollEdgeState` (`box`, `footHidden`, `footOver`, `slack`, `none`) | 10 | `ScrollEdgeStateTests` |
| TrackerKit `DesignTokens/StepValue.swift` (existing file, new types) | `StarSteps` (`clamp`, `fills`, `change`, `next`, `press`, `afterPress`), `StarKey`, `StarChange`, `StarFill` | 10 | `StepValueTests` |
| TrackerKit `DesignTokens/A11yText.swift` (existing file) | `starText(_:)` (`Double?` and `Int?`) | 10 | `A11yTextTests` |
| TrackerKit `DesignTokens/ChartGeometry.swift` (existing file, new type) | `ProgressBarGeometry` (`fill(value:max:)`, `mark(_:)`) | 10 | `ChartGeometryTests` |
| TrackerKit `DesignTokens/DesignMetrics.swift` (existing file) | `fadeEdge` 24, `fadeFoot` 32 | 10 | |

`Environment+Design.swift` (existing) gains `hardwareKeyboard`.

**00 §4.6:** a new suite, `Tests/TrackerKitTests/Design/ScrollEdgeStateTests.swift`;
`StepValueTests`, `A11yTextTests` and `ChartGeometryTests` gain the cases
§13 lists.

**00 §4.1's `GlyphName` row** (05's `Util/Trackers/TrackerGlyph.swift`):
21 cases in `TRACKER_GLYPHS` order, `film` between `project` and `plug`.
The unbuilt export script for the custom glyph assets (§7) takes `film`
with the rest.

**Rulings and owner questions:** none. The scroll edges' split (the
system's effect for the native chrome, drawn fades for Concept D's own
bars and boxes), the hardware-keyboard lift, the arrow not drawn and a
box's position held to its scroll range (a bounce reads as the end it
passed; the reconcile) are this spec's own decisions (§6.5), under 00 §8
I-25's default and §1.

**Build plan**
- **K2.9:** add `ScrollEdgeState`, `StarSteps`, `A11yText.starText`,
  `ProgressBarGeometry` and `DesignMetrics.fadeEdge`/`fadeFoot`, with
  §13's vectors (and `ScrollEdgeStateTests`).
- **A4.2:** add StarRating, `ScrollFoot` and `.scrollFoot`,
  `.scrollEdges` (on SheetScaffold's and InspectorPanel's bodies and the
  Ledger), ProgressBar's mark and SolidHero's `progress.mark`, the `film`
  glyph asset, the gallery's new specimens (§11) and the StarRating UI
  test; check on a device what §6.5 and §12 item 16 mark unverified
  (23 §6.6's device checks 1 to 7).
  Also (the reconcile): ListRow's drawn-slot initialiser (§9.6),
  DayPicker over TrackerKit's `DayChoice` with `range:
  PartialRangeThrough<Date>` (§9.4, after 05's `TrackerPageLog`),
  `ConceptTextArea`'s cap (§9.5), SheetScaffold's head with and without a
  leading and the foot `Close` rule (§9.7); a gallery specimen each for a
  sheet with a leading and a row with drawn slots.
- **A4.3:** the shell sets `hardwareKeyboard` at the scene root (11).

**For other specs** (each carries its own; listed here so the reconcile
can check)
- 11: set `EnvironmentValues.hardwareKeyboard` at the scene root from
  `GCKeyboard.coalesced != nil` (not gated by the shortcuts setting); its
  feet use `.scrollFoot` (the check-in summary, a check-in setup's Save,
  first run with `hint: step`, the landing, the public bar on iPhone).
- 12: `.scrollFoot` on New tracker (`hint: step`), a tracker's settings
  Save and the tracker page's sticky foot; `.scrollEdges(.horizontal)` on
  the scorecard's rounds table and cricket board; the head's and the
  inspector figure's bar take `mark` (12's `heroModel` progress).
- 13: `.scrollFoot` on a challenge's foot, Groups' phone foot, Start
  something together (`hint: step` on the step foot, none on the "is
  ready" foot) and Edit profile; `.scrollEdges(.horizontal)` on the
  Friends groups row; the report sheet drops its own fade and hairline
  (SheetScaffold's body fades).
- 14: `StarRating` (10 §9.4) in the book and film sheets with `label:
  "Your stars"`, and read only `.sm` as a row's value; its sheets'
  bodies fade through SheetScaffold. From the reconcile: §6.3's book
  rows and §6.4's diary and watch rows use ListRow's drawn-slot
  initialiser (§9.6: `ListRow(title:a11yValue:chevron:target:size:current:variant:density:leading:subtitle:value:trailing:)`,
  `a11yValue` §10.2's reading) in place of drawing to `.lg`'s measure
  (a watch row, whose subtitle is text or absent, may keep the text
  form); §8.3's `DayPicker` passes `range: ...today` (§9.4); §9.6 and
  §9.2 cite 10 §9.5's cap and §9.7's foot `Close` rule as decided, and
  §9.1 cites §9.7's leading head.
- 11, 12, 13: a sheet with a foot `Close` beside the × (11 §8.2's
  refusals; 12's import sheet when the tracker is gone, the match sheet,
  the photo viewer; 13 §3.2's not-set-up report sheet) follows §9.7's
  rule: both stay, the foot's `Close` carries
  `.keyboardShortcut(.cancelAction)`. 11 §8.2's `DayPicker` binds 05's
  `DayChoice` (§9.4).
- README: Phase 4's A4.2 item cites the Ledger's `.scrollEdges` at
  "10 §6.5, §9.6"; the Ledger is §9.9 (SolidHero, also named there, is
  §9.6).
- 23: §6.6 carries the declarations of `onScrollGeometryChange`,
  `scrollIndicatorsFlash`, `onContinuousHover`, `safeAreaBar` and the
  mask, and device checks 1 to 7 for their behaviour. Check 1's last
  sentence follows §6.5's held position: `ScrollEdgeState.box` holds the
  position to the scroll range, so a pull past a box's top should show no
  start fade while it bounces, and a box whose content fits none at all;
  check that the offsets run before zero there, as DocC says.

## Update log (2026-12-25: as built)

The design system is built (README A4.1 to A4.3) and every screen drawn from
it was compared with its artboard and shot in both themes and at the largest
text. Corrected in place: §4.1, §4.2, §6.3, §9.5, §9.12, §12's items 8 and 9,
§13. The rest, where this spec and the files differ:

| Section | As built |
|---|---|
| §2 | the tree also has `Tokens/PressState.swift`, `Layout/PullToRefresh.swift`, `Layout/WindowControls.swift`, `Lists/RemoteImage.swift`, `Gallery/GalleryParts.swift`; motion is in `Tokens/Metrics.swift`; `Icons.xcassets` is in `Tracker/Resources/`, compiled into the app and the widgets |
| §3.7 | Increase Contrast draws the next stronger token of each colour (`Color(_:stronger:)`: words at 7:1, outlines at 3:1); `Palette.stepTodo` keeps its grey |
| §4.4, §5.5, §5.7 | I-30, I-73 and I-50 on their defaults: display figures stop growing at `xxxLarge` and shrink to half on one line; the tick draws in behind a left-to-right mask; a row, a tile and a ledger play no haptic of their own, since the store fires it |
| §6.4 | `--rail-w-max` holds only beside the main column: under it a rail is as wide as the page |
| §6.5 | the fades read the scroll view's `visibleRect`, not `containerSize` (SwiftUI leaves the insets out of it). `scrollFoot(…)` takes no `yieldsToTyping`: on a phone a foot goes while the keyboard is up, where the phone is on its side or the text at an accessibility size, and leaves 16 pt; `footHairline()`, `PageBody(bleeds:)` and `placePage(_:)` are new |
| §8 | a button's name starts with its visible words but for a plan's (24 §8.6, I-128) |
| §9.2 | `Board` goes to one column at the accessibility sizes; `InspectorPanel`'s title has a line of its own there, still read first |
| §9.4 | the radio kind of `Segmented` is a native `Picker` to VoiceOver only at the ordinary sizes; the option type is `SelectItem`; `CheckboxRow` and `CheckboxList` (rows past 60 are lazy) are new; a star is not said to be a button |
| §9.6 | an empty state's line is 281 pt (34ch) |
| §9.7 | a sheet's middle scrolls to the field being typed in; `escapeCloses:` and `onEscape:` say what Esc does, and the first Esc empties a search; a toast on an iPad at an accessibility size is `min(420, window − 48)` wide; an undo strip's words wrap |
| §9.8, §9.9 | `Ledger` is equal `HStack`s with fixed columns, not a `Grid` (a modifier on a `GridRow` applies to each cell), takes `scrollLabel:`, and its `.space` footnote carries `notEncrypted`; `PreviewModel.BoardTile`, `ProfilePage.TrackAction` and `TileActionModel` are the names (C-25) |
| §9.10 | `FeedCard` and `FeedReply` take `badgeName`, read after the person's name; the types are `FeedCardItem`, `FeedCardNote`, `Standings.Row`; strangers' pictures are drawn by `RemoteImage` (C-240) |
| §9.11 | a check-in's card on a phone's side has its question beside its answer (`CheckinCardLayout`, I-129); long readings wrap in the queue |
| §9.12 | the bar's middle gives way to its sides; `badgeWords:`; `ActionLink` reads `\.pageOpener` |
| §13 | a ledger day's `long` is the weekday alone ("Monday"), not `HomeModel.weekLedger`'s "Monday 12"; initials keep a whole emoji |

## Update log (2026-12-26: the web's faults, mended in both)

`../web-faults.md` §2 has each. Here: a standing with no figure has no bar (C-252), a
number field reads a figure as the viewer's locale writes it (04 §2.12.1), and
what reads a form's draft ends typing first (C-254). The board's inspector draws its section titles small
on the web too (12 §7.3).

## Update log (2026-12-26: the web's last round)

`../web-faults.md` §2; 00 C-274, C-275. Here: the number inputs, the ring and
their spoken names print in the reader's signs, while a field being typed in
holds a plain figure (§9.4, §9.8, §9.11, §13), and `ConfirmSheet`'s two buttons
answer only once it has been up for `AskedAgain.reading`, 0.6 s (13 §1.4).

## Update log (2026-12-28: Atmosphere Groups' sheets)

§9.4: a row of a `CheckboxList` has 8 over and under its words, as the web's.
§9.7: a sheet keeps what is wrong with the field being typed in in sight too
(`FieldStack(isTyping:)`, `staysInViewUnderTyping(_:)`), where a press refused
leaves the keyboard up.

## Update log (2026-12-28: groups in the app's other places)

§9.4: a `SelectMenu`'s face has 6 over and under its words, so that a choice on
several lines (a group's long name) stands clear of its edge; one on a line is
as it was. A `ChoiceGroup`'s legend is read beside the container's name
where controls share a line (`namesItsControl()`), as a field's label is: the
system's audit takes a hidden one for words left unread. §9.5: on a page with a
foot, a field and its own error are kept clear of the foot while it is typed in
(`keptOverFoot(while:saying:)`, `OverKeyboard.swift`): the keys push the foot
up over it.

## Update log (2026-12-28: groups, heard with VoiceOver)

§8 and §9.7: every toast is announced with high priority, not an error alone.
§9.7: `takesVoiceOver(_:)`, since SwiftUI's own focus state does nothing in a sheet,
and `SheetTitleFocus`. §9.6: `ListRow` has `placed(_:)`, a place read before the
rest of its value ("2 of 5"), and `hinted(_:)`, a hint for a row that can't be
opened yet.

## Update log (2026-12-31: someone else's tracker's tile)

§9.9, from the web's `e49254e4` (web spec §10.46). `Tile` has `emoji` (a chip
of 40 at its head), `more` level with the chip and ending on the words' edge,
`titleSize: .lg` (the name at a section's size), `byline` (whose it is, at
the foot) and a `TileNote`'s `phrases` (where its line breaks). The signature
also names `more`, `noteLines` and `notes`, which the tile had and this file
didn't. The gallery's "Tile actions" group draws the four tiles of the web's
"Someone else’s trackers". Suites: `TileTests` (`someoneElsesTracker`,
`whoseItIsStandsAtTheFoot`, `aNoteBreaksBetweenItsPhrases`), `PrimitivesTests`,
`GalleryAuditTests`.

Two things the gallery's audit found at the largest text. A long name was
cut at its two lines: at the accessibility sizes it now takes every line it
needs. And the audit calls the chip's emoji clipped text. It is given the
glyph's own bounds (26 by 26 at 22 points), a frame no larger than its
words, whatever the chip's size or however the chip is marked for
accessibility (hidden, its children ignored, the chip as the emoji's own
box: each was tried); a check-in card's emoji, at 24, passes. The emoji is
drawn whole on its chip on both simulators, so `GalleryAuditTests` passes
over the three in the tiles section, with that reason beside them, and the
long name on an iPad, which is among the wrapped words whose frame is as
wide as their longest line.

## Update log (2026-12-31: a Discover tile says only its kind)

§9.9, from the web's change of the same day (web spec §10.46; 13 §2.10). A
Discover tile's one line under its name is the kind of tracker, the tile's
plain `note`, so `TileNote` and `Tile`'s `notes` are gone: nothing else drew
several unlike lines, a description or a line broken between phrases. The
gallery's "Tile actions" tiles say "An amount" and "Yes or no". Suites:
`TileTests` (`aDiscoverTileSaysItsKind`, a Discover tile's 202 and 206, in
place of `aNoteBreaksBetweenItsPhrases`), `GalleryAuditTests`.

## Update log (2026-12-31: the app's mark, D-42)

The web replaced its mark (the ink tile with a white dot and its halo) with
the tilted sheet on two sheets of paper (D-42). What this file carries:

| Section | What changed | Follows |
|---|---|---|
| §3.2 | ten `--brand-*` tokens (71 neutral tokens now), the same in both themes; what they are for | `src/ui/tokens.css` "The app's mark"; `NeutralTokens.swift` regenerated by `ios/Tools/export-tokens.mjs`; `ContrastTests`' table has the ten rows and counts 71 |
| §3.4 | the Sidebar mark's halo composite is gone | `ui/BrandMark.module.css` |
| §3.6 | the app icon and the in-app mark: the drawing's numbers, the icon and the stack's image written by `ios/Tools/export-mark.mjs`, the tile's radius 22.37% | `src/ui/brandMark.js`, `src/ui/BrandMark.jsx`, `scripts/icons/render-icons.mjs`, `scripts/brand/render-brand.mjs` |
| §5.1 | the mark's tile radius (was "Sidebar mark 11") | `ui/BrandMark.module.css` (`border-radius: 22.37%`) |
| §9.12 | the Sidebar's brand is the mark at 34pt | `ui/shell/Sidebar.jsx` |

Earlier logs in this file that name `scripts/icons/icon-apple.svg`, the dot
or its halo describe the web as it was then; that SVG master is gone (the
web's icons are generated from `brandMark.js`).

The Swift follows, written when the web's branch was merged with `main`
(where the app had been built since): `AppIcon.png` and the `AppMark` image
from `ios/Tools/export-mark.mjs` (new), `AppMark` drawing that image on its
tile in place of the dot, `Radius.sidebarMark` 7.6 (was 11), and the ten
`brand*` colours in `Palette` and the gallery's token lists.

Not verified: the two **[unverified]** points in §3.6 (a layered icon's
looks, an asset catalogue drawing an SVG filter). And the app itself: the
session was on Linux, so TrackerKit's tests were run and the app's Swift
was only parsed. Nobody has built the app with the new mark or seen it in
a simulator.

## Update log (2027-01-01: the splash's hand-off and a quiet mark)

`--dur-reveal` is ported for the splash (§5.5; 11 §2.1a), so the
token test compares it like the others; the lines of earlier logs that call it not
ported were written before. `RowIcon` has `quiet` (§9.6), and `ToastView` says where
its buttons are (§9.7), for a toast that is swiped away (11 §2.10). Written on
Linux: parsed, not built or run.
