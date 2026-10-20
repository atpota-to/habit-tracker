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
(`docs/design/artboards/png/`).

**Contents**

1. Porting principles (native vs Concept D)
2. Where the code lives (files, targets)
3. Colour: the system, every token, the label palette, composites, themes,
   contrast tests
4. Typography: fonts and licence, the scale, Dynamic Type
5. Shape, space, sizes, depth, motion, press states, haptics
6. Layout: phone and iPad, the one breakpoint, page structure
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
  `kraft`, else `grey`) by TrackerKit's port of `utils/labels.js#labelOf`, and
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
  TrackerKit/                         Swift package (builds and tests on Linux)
    Sources/TrackerKit/DesignTokens/
      RGBA.swift                      a plain RGBA value, hex init, over(), mix()
      ThemedColor.swift               { light: RGBA, dark: RGBA }
      NeutralTokens.swift             every non-label colour token (§3.2), raw
      LabelTokens.swift               TrackerLabel × role × theme (§3.3), raw
      Contrast.swift                  WCAG luminance and ratio
      DesignMetrics.swift             radii, space, sizes, durations (§5), as CGFloat-free Doubles
      ChartGeometry.swift             MiniBars/MiniLine/TrendLine/Ring/MonthGrid maths (§13)
      A11yText.swift                  the composed text alternatives (§13)
    Sources/TrackerKit/Labels/
      TrackerLabel.swift              enum + labelOf(raw:) (port of utils/labels.js)
    Tests/TrackerKitTests/
      ContrastTests.swift             the port of check-tokens.mjs pairs (§3.7)
      ChartGeometryTests.swift, A11yTextTests.swift, StepValueTests.swift
  Tracker/                            the iOS 27 app target
    DesignSystem/
      Tokens/
        Color+Tokens.swift            Color(ThemedColor), Palette.*, LabelPalette
        Environment+Design.swift      trackerLabel, surfaceTone, layoutMode, keyboardHints
        Typography.swift              TypeRole, ConceptFont, .type(_:) modifier
        Metrics.swift                 Radius, Space, Size, Motion (CGFloat / Animation)
        Shapes.swift                  hairline(), insetRing(), dashedOutline(), solidRing()
      Icons/
        ConceptIcon.swift             enum ConceptIcon + Image resolution (§7)
      Foundations/  ActionLink.swift  KbdHint.swift
      Layout/       PageBody.swift  PageColumns.swift  Card.swift  Board.swift  Inspector.swift
      Actions/      ConceptButtonStyle.swift  IconButton.swift  Pick.swift  PickGroup.swift
      Choosing/     Segmented.swift  ChoiceCard.swift  ChoiceGroup.swift  CheckboxToggleStyle.swift
                    Swatches.swift  ChipToggle.swift  SelectMenu.swift  ChipRadio.swift
                    DayPicker.swift  Stepper.swift
      Fields/       Field.swift  TextArea.swift  CharCount.swift  SearchField.swift
      Lists/        Avatar.swift  Chip.swift  ListRow.swift  RowIcon.swift  SectionBlock.swift
                    Disclosure.swift  PageHeader.swift  SolidHero.swift  BackLink.swift
                    EmptyState.swift  Skeleton.swift  PrivacyNote.swift
      Overlays/     ToastView.swift  ToastCenter.swift  SheetScaffold.swift  MoreMenu.swift
      Charts/       MiniBars.swift  MiniLine.swift  DayBoxes.swift  Ring.swift  TrendLine.swift
                    MonthGrid.swift  HBar.swift  ProgressBar.swift  ChartAX.swift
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
UIKit. The app target turns them into SwiftUI `Color`s.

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
- `data-surface="dark"` (the check-in) re-points the focus ring to white and
  the key-hint colours to dark keys; `data-surface="solid"` (a label solid)
  makes the focus ring the on-solid colour.
- Naming rule: `color` is always a label id; `label` is always words a reader
  hears.

In Swift:

```swift
// TrackerKit/Labels/TrackerLabel.swift
public enum TrackerLabel: String, CaseIterable, Sendable {
    case brick, slate, mustard, moss, plum, kraft, grey   // Swatches order
    public var displayName: String { rawValue.capitalized } // "Brick" … "Grey"
}
public func labelOf(_ raw: String?) -> TrackerLabel   // port of utils/labels.js (legacy hex by hue)

// DesignSystem/Tokens/Environment+Design.swift
extension EnvironmentValues {
    @Entry var trackerLabel: TrackerLabel = .grey        // data-label
    @Entry var surfaceTone: SurfaceTone = .page          // data-surface
    @Entry var layoutMode: LayoutMode = .phone           // the 1000px breakpoint (§6)
    @Entry var keyboardHintsVisible: Bool = false        // Kbd (§9.1)
}
enum SurfaceTone { case page, checkin, solid }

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
extension TrackerLabel { var palette: LabelPalette { … } }   // built from LabelTokens
```

A view that paints a tracker's colour reads
`@Environment(\.trackerLabel) private var label` and uses `label.palette.tint`.
Every primitive that takes a `color` parameter (`TrackerLabel?`) applies it
with `.trackerLabel(color)` on its root, so `nil` inherits.

`SurfaceTone` replaces `data-surface`: `CheckinHero`, `CheckinCard`,
`CheckinQueue`, `CheckinPanel`, `UndoStrip`, `FocusBar` (check-in variant) and
`SolidHero` set it themselves. It changes three things: the keyboard focus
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
`:root[data-theme="dark"]`). `@ 18%` is the alpha. Aliases (`--paper`,
`--placeholder`, `--chip-fill`, `--kbd-*`, `--night-*`, `--focus`) are listed
so code can use either name; implement them as aliases (`static var paper:
Color { page }`), not as separate values.

| CSS token | Swift (`Palette.`) | Light | Dark |
|---|---|---|---|
| `--page` | `page` | `#FFFFFF` | `#131218` |
| `--paper` | `paper` | `#FFFFFF` | `#131218` |
| `--canvas` | `canvas` | `#F7F6FA` | `#0E0D12` |
| `--surface` | `surface` | `#FFFFFF` | `#1C1B22` |
| `--sunken` | `sunken` | `#F4F3F8` | `#18171E` |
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
| `solid` | Check-in card, swatch, bar, progress fill, RowIcon, TrackerRow icon tile, MonthGrid done day, ledger dot |
| `onSolid` | Text and icons on the solid (white, or ink on mustard); the focus tint on a solid |
| `onSolidDim` | Secondary text on the solid (a card's hint, MiniBars day letters on a card) |
| `onSolidLine` | An outline button or field outline on the solid (3:1): "Change it first", NoteInput on a card |
| `onWhite` | Label-coloured text on a white pick or button on the solid ("Log 5.9 km", a chosen pick, a logged rating) |
| `glass` | The unselected answer or pick on a card (white glass on plum and mustard as drawn; a dark wash elsewhere, so white text keeps 4.5:1) |
| `tint` | Tile, chip, ledger cell, your standings row, a page-side pick, TrackerRow action |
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
where `ringWidth` is 1.5 in light and 1 in dark (read it from
`@Environment(\.colorScheme)` inside the modifier: this is the one sanctioned
place a value, not a colour, depends on the appearance). Apply it to every
solid that sits on a surface: swatches, RowIcon, TrackerRow icon, Button
`label`, ledger dot, MonthGrid done day, standings "you" fill, ProgressBar
`label` fill, Tile pressed action, HBar surface fill, RatingInput/YesNo logged
answer on a page, Sidebar mark (`solidRing` token), CheckinCard and its peek.

Label names (Swatches and VoiceOver): Brick, Slate, Mustard, Moss, Plum,
Kraft, Grey. `utils/labels.js#labelName` returns "None" for grey in legacy
contexts; the Swatches picker says "Grey".

### 3.4 Derived colours (`color-mix` and composites)

The CSS modules mix colours in a few places. In Swift use
`Color.mix(with:by:in:)` (iOS 18 and later) with `in: .device` (sRGB, the
same space as `color-mix(in srgb)`), or the precomputed opaque values below
(generated; each depends only on the label and theme). Prefer the
precomputed values where a contrast check depends on them (they are what
`check-tokens.mjs` measured).

**Light**

| Composite | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| wash on solid (icon circle, nudges, pick on card, RepeatForm panel) | `#A83B28` | `#2255AA` | `#CB9835` | `#1E6847` | `#4F3EB5` | `#755F42` | `#5C5B65` |
| wash-2 on solid (Off your profile pill) | `#A13928` | `#2252A3` | `#C29234` | `#1D6445` | `#4C3CAD` | `#715B40` | `#595862` |
| glass on solid (unselected answer / pick on card) | `#A83B28` | `#2255AA` | `#F6CB75` | `#1E6847` | `#7261DC` | `#755F42` | `#5C5B65` |
| on-solid-line on solid (outline button on card) | `#EEC7BF` | `#BED0EF` | `#6F5629` | `#BCD7CA` | `#CEC8F3` | `#DCD4C9` | `#D3D2D6` |
| on-solid 16% on solid (SolidHero icon circle) | `#D1614D` | `#487CD2` | `#CF9C35` | `#438F6C` | `#7564DD` | `#9D8667` | `#83828B` |
| on-solid 25% on solid (ProgressBar on-solid track) | `#D67260` | `#5C8AD6` | `#BB8D33` | `#579B7C` | `#8475E0` | `#A79377` | `#908F98` |
| on-solid 12% over wash on solid (RepeatForm row) | `#B35242` | `#3D6AB4` | `#B58932` | `#397A5D` | `#6455BE` | `#867259` | `#6F6F78` |
| miss-line: mark 78% + tint (DayBoxes missed outline) | `#D36652` | `#4E81D4` | `#BA9034` | `#499471` | `#7A6ADE` | `#A0896A` | `#888790` |
| tint 85% + mark (TrackerRow tint action hover/pressed) | `#F2C9C1` | `#C4D6F3` | `#EFDDB1` | `#C0DDCF` | `#D4CDF5` | `#E0D5C5` | `#DADADF` |
| tint 92% + mark (Tile hover/pressed) | `#F5D4CD` | `#D1DFF6` | `#F5E5BF` | `#CEE6D9` | `#DED8F8` | `#E7DDCF` | `#E4E3E8` |
| tint 90% + ink (RatingInput cursor on a page) | `#F1D0C8` | `#CDDAF0` | `#EFE0BB` | `#CAE0D4` | `#D8D3F3` | `#E2D8CA` | `#DEDEE2` |
| surface 65% on tint (TileSession row) | `#FDF4F2` | `#F4F8FD` | `#FEF9EE` | `#F3F9F6` | `#F7F6FE` | `#F9F7F2` | `#F9F9FA` |

**Dark** (the first seven rows are identical to light because solids do not
change)

| Composite | brick | slate | mustard | moss | plum | kraft | grey |
|---|---|---|---|---|---|---|---|
| miss-line: mark 78% + tint | `#BC4C37` | `#4D78C3` | `#CA9832` | `#368D62` | `#786CC8` | `#977F5F` | `#767580` |
| tint 85% + mark | `#542B24` | `#253759` | `#56431C` | `#1D4435` | `#383265` | `#483C2D` | `#393842` |
| tint 92% + mark | `#482722` | `#21304D` | `#493A1A` | `#1A3C30` | `#312B5A` | `#3F3527` | `#32313B` |
| tint 90% + ink | `#4E302C` | `#293752` | `#4C3E1F` | `#234337` | `#38325F` | `#453B2E` | `#393843` |
| surface 65% on tint | `#271E21` | `#1C202C` | `#26221E` | `#1A2325` | `#211E31` | `#252122` | `#212028` |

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
- Sidebar mark: the white dot with a 4pt `white.opacity(0.22)` halo.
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
| `2px dashed C` border | `.overlay(shape.strokeBorder(C, style: StrokeStyle(lineWidth: 2, dash: [4, 3])))` (the web uses the browser's dash; any 2:1.5 dash reads the same) |
| `--shadow-raised` `0 1px 2px rgba(23,22,29,.14), 0 0 0 1px var(--line)` (dark: `rgba(0,0,0,.5)`) | `.shadow(color: Palette.raisedShadow, radius: 1, y: 1)` plus a 1pt `line` outer ring; `raisedShadow` = `#17161D @ 14%` light, `#000000 @ 50%` dark |
| `--shadow-card` `0 20px 40px rgba(0,0,0,.35)` | `.shadow(color: .black.opacity(0.35), radius: 20, y: 20)` (CSS blur ≈ 2 × SwiftUI radius) |
| `--shadow-sheet` `0 -10px 40px` 20% / 50% | the system sheet shadow; for a custom panel `.shadow(color: .black.opacity(0.2 or 0.5), radius: 20, y: -10)` |
| `--shadow-dialog` `0 20px 60px` `rgba(23,22,29,.24)` / `rgba(0,0,0,.6)` | `.shadow(color: …, radius: 30, y: 20)` (toasts, menus, iPad dialogs if custom) |
| `--scrim` | the system dimming behind sheets; `Palette.scrim` only for a custom overlay |

Name the shadow colours in `Palette` as themed tokens: `raisedShadow`
(`#17161D@14%` / `#000000@50%`), `sheetShadow` (`#000000@20%` /
`#000000@50%`), `dialogShadow` (`#17161D@24%` / `#000000@60%`), `cardShadow`
(`#000000@35%` both).

### 3.6 Themes

- The setting is **System, Light or Dark**, synced in
  `preferences.theme` (the singleton `to.atpota.tracker.preferences` record);
  the web caches it on the device (`ui-theme`) for the first paint. On iOS,
  cache it in `@AppStorage("ui-theme")` and apply it at the scene root with
  `.preferredColorScheme(choice == .system ? nil : (choice == .dark ? .dark :
  .light))`. When the preferences record loads, the record wins and the cache
  is updated (the web's `PreferencesSync`).
- Never branch on the theme in a view (rule 5). The only appearance-dependent
  non-colour value is `ringWidth` (§3.3).
- The check-in's full-screen page uses `checkinPage`; the web points the
  browser chrome at it (`setChromeColor('--checkin-page')`). On iOS give the
  check-in's toolbar `.toolbarColorScheme(.dark, for: .navigationBar)` (and
  `.toolbarBackground(Palette.checkinPage, for: .navigationBar)`) so the status
  bar is light on the dark page in both themes, without forcing the subtree's
  colour scheme (§3.1 pitfall).
- Launch screen: `page` (`#FFFFFF` / `#131218`); set the UILaunchScreen
  background colour to a named asset colour with both appearances (the one
  place an asset colour is required).
- App icon tint, accent colour: the app's accent is **ink** (`AccentColor` asset
  `#17161D` / `#F2F1F6`), never a brand hue. The system uses it for toggles,
  focus, links in `Text(markdown)`.

### 3.7 Contrast checks to port (`check-tokens.mjs`)

Port the pair list to `TrackerKit/Tests/ContrastTests.swift`, evaluated for
both themes and, where marked "each label", for all seven labels. A
translucent foreground is composited over its background first (`over()`); a
stack `[a, b]` means `a` over `b` (bottom opaque).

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

Also assert completeness (every role resolves for every label in both themes)
and that `Palette.page` equals the launch-screen colour. Known values for a
sanity check: ink on page 17.97:1 light / 16.58:1 dark; dim on fill2 5.70 /
6.06; faint on surface 5.07 / 5.87; lineField on surface 3.39 / 3.77;
checkinTrack on checkinPage 3.37 / 3.50.

Decorative pairs (never asserted): `rule`/`surface`, `line`/`surface`,
`lineStrong`/`sunken`, `lineDash`/`surface`, `grabber`/`surface`,
`fill`/`page`, `sunken`/`surface`.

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
feature (Rethink Sans does in the web build; confirm for Gabarito); if a
family lacks it, `monospacedDigit()` is a no-op for that family and big
numbers may jitter while a value changes (AmountInput drag): note it in §12.

### 4.2 The type scale

CSS px map 1:1 to points. Every role scales with Dynamic Type through
`Font.custom(name, size:, relativeTo:)`; line height and tracking are applied
by one modifier, `.type(_ role:, weight:)`.

| Role (`TypeRole`) | CSS token | Size / line (pt) | Family | Default weight | Tracking | `relativeTo` | Where |
|---|---|---|---|---|---|---|---|
| `.heroXL` | `--fs-hero-xl` | 62 / 62 | display | 800 | −0.02em | `.largeTitle` | iPad hero number "6 to go", D13 "3rd", SolidHero figure on iPad |
| `.hero` | `--fs-hero` | 48 / 50 | display | 800 | −0.02em | `.largeTitle` | phone hero number, iPad card question (line 52) |
| `.question` | `--fs-question` | 40 / 44 | display | 800 | −0.02em | `.largeTitle` | phone card question; long hero headlines step down to it |
| `.titleXL` | `--fs-title-xl` | 42 / 48 | display | 800 | −0.02em | `.largeTitle` | page title on iPad |
| `.title` | `--fs-title` | 34 / 40 | display | 800 | −0.02em | `.largeTitle` | page title on phone; sub-page title on iPad |
| `.subtitle` | `--fs-subtitle` | 28 / 32 | display | 800 | −0.02em | `.title` | sub-page title (phone), SolidHero title, Tile `sm` number |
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
| AmountInput / CountInput number on a card | 96 / 100 | display 800 | −0.03em | `.largeTitle` (capped, §4.4) |
| AmountInput / CountInput number on a page | 76 / 80 | display 800 | −0.03em | `.largeTitle` (capped) |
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
  never wraps or clips. The words around them keep scaling.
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

Literal radii in modules: TrackerRow icon 11, TrackerRow action 22, MiniBars
bar 6 and stub 2, DayBoxes 5 (sm 4), MonthGrid day 9 (sm 8), Progress segment
3, ProgressBar 5 (sm 4), Standings bar 3, HBar 6/5, ChoiceCard swatch 7,
Skeleton 7, Sidebar mark 11, CheckinHero chip 16 (iPad 18), UndoStrip iPad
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
| `--tabbar-h` | 84 incl. home indicator | native TabView decides; for toast placement read the safe area instead |
| `--sidebar-w` | 232 | iPad sidebar column (`navigationSplitViewColumnWidth(232)`) |
| `--rail-w` | 320 (300 to 340) | iPad rail |
| `--inspector-w` | 340 | iPad inspector (`.inspector` width or a fixed column) |
| `--focus-col-w` | 240 | the iPad check-in's side columns |
| `--dialog-max` | 520 | iPad dialog width |
| `--safe-top` / `--safe-bottom` | env insets | SwiftUI safe areas (do not add them by hand) |

Literal sizes worth naming: Start button 60; check-in card foot buttons 44;
card nudges 56 (page 52); Stepper nudges 48; rating answer 132 (page 96);
YesNo answer 132 (page 104); TrackerRow row 58, action 64×44 (wide ≥76);
Disclosure row 52; ChoiceCard row min 62, tile min 92; Checkbox row 54;
StepList row min 60 with a 30 disc; UndoStrip 48 (iPad 44); Progress segment 5
(iPad 6); Ring 84 (phone tile 80) with an 8 stroke on an 80 box; queue dot 10;
ledger name dot 10; streak dot 8; IconButton md 48; Sheet grabber 40×5.

### 5.4 Layers

`--z-bar` 10, `--z-overlay` 100, `--z-toast` 200. In SwiftUI: tab bar and
toolbars are system chrome; sheets are presentations; toasts live in their own
overlay window above everything (§9.7), so no z-index constants are needed
beyond `.zIndex` inside a ZStack (a focused segment or swatch drawn above its
neighbours: `zIndex(1)`).

### 5.5 Motion (`Motion.`)

| Token | Value | SwiftUI |
|---|---|---|
| `--dur-card` | 220ms | the next check-in card slides in from the right: `Animation.timingCurve(0.2, 0.8, 0.2, 1, duration: 0.22)` |
| `--dur-sheet` | 240ms | a sheet rises: use the system sheet animation (do not re-time it) |
| `--dur-fade` | 120ms | the reduced-motion replacement: `.easeOut(duration: 0.12)` opacity only |
| `--dur-quick` | 120ms | press and hover feedback |
| `--ease-out` | `cubic-bezier(0.2, 0.8, 0.2, 1)` | `.timingCurve(0.2, 0.8, 0.2, 1, duration:)` |
| `--ease-in-out` | `cubic-bezier(0.4, 0, 0.2, 1)` | `.timingCurve(0.4, 0, 0.2, 1, duration:)` |
| `--motion-slide` | 1, or 0 under reduced motion | `@Environment(\.accessibilityReduceMotion)` |

- Card enter: insertion from 48pt to the right (`forward`) or left (`back`)
  with opacity 0 → 1 over 220ms ease-out. Implement as a custom `Transition`
  (iOS 17) so reduce motion swaps it for a 120ms fade:
  `.transition(reduceMotion ? .opacity : .cardSlide(edge))`. Exit animation is
  the screen's (the web has none; on iOS the outgoing card may fade).
- Dialog (iPad, if custom): from 12pt down and scale 0.98; exit fade 120ms.
- Toast: rises 12pt with a fade over 240ms. Menu: 4pt drop, 120ms (native Menu
  does its own).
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
on-solid on a solid). Where the web draws the ring round a larger element
than the control (Tile, Standings row, FeedCard name, ChoiceCard, ChipRadio),
make the larger element the focusable one (`.focusable()` on the container,
inner buttons `.focusable(false)`) so the system halo lands where the web's
ring does.

### 5.7 Haptics

The web has a `haptics.js` vocabulary (Android only). iOS gets it properly, via
`.sensoryFeedback(_:trigger:)`; never as a colour substitute, never a long
buzz, and respecting a Haptics on/off preference if the You port adds one:

| Intent (`utils/haptics.js`) | iOS feedback | When |
|---|---|---|
| `select` | `.selection` | segment, pick, swatch, chip, rating cursor moved |
| `light` | `.impact(weight: .light)` | a log saved, a like, one-tap TrackerRow action |
| `medium` | `.impact(weight: .medium)` | a toggle done, a stepper at a limit (as `.impact` on reject) |
| `heavy` | `.impact(weight: .heavy)` | a commit (Start, Stop) |
| `success` | `.success` | goal met, milestone complete, check-in finished |
| `warning` | `.warning` | a destructive reveal (Delete row, Leave group) |
| `celebrate` | `.success` then `.impact(.light)` | level up, streak burst |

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
  header, pushed sub-pages native back button with the parent's title (which
  reads "‹ Friends", the same as BackLink) plus PageHeader's sub-page title.
- Sheets rise from the bottom: native `.sheet` with detents (§9.7).
- Flow foot (New tracker, sheets): a bottom bar with 12/16/30 padding and a
  hairline on top holding the primary at 56pt and a secondary to its left:
  `.safeAreaInset(edge: .bottom) { FlowFoot { … } }`.

### 6.3 iPad (regular width)

- `NavigationSplitView` with a 232pt sidebar column (`SidebarColumn`, §9.12)
  and the detail as a `NavigationStack` per destination; canvas background
  (`Palette.canvas`) behind content, surfaces on it.
- Main content centred, max 1120pt, padding `mainPad`. Page title 42/48 with
  tools on the right.
- Two columns where a page has context: `PageColumns` (main flexible, min
  560; rail 300 to 340) wrapping the rail under the main column when narrow
  (`ViewThatFits` of HStack and VStack, or a custom `Layout`).
- The Trackers inspector: a 340pt panel on the right for the selected tracker
  with its primary pinned at the foot. Use SwiftUI's `.inspector(isPresented:)`
  (iPadOS 17+) with `.inspectorColumnWidth(340)`; it is the native form of
  exactly this pattern.
- Focus mode (the check-in, New tracker): no sidebar. Present as
  `.fullScreenCover` with a toolbar (way out, progress or title, step count).
  The check-in centres its card between two 240pt side columns (queue,
  context), hidden in compact width.

### 6.4 Page structure primitives

| Web | SwiftUI |
|---|---|
| `PageBody({ wide })` | `PageBody { … }`: horizontal padding `gutter` (phone) or `mainPad` (iPad), `frame(maxWidth: wide ? .infinity : 1120 + 2 × mainPad)`, centred |
| `PageColumns({ gap: 'md' 24 / 'lg' 32 })` | a custom `Layout` (or `ViewThatFits`) placing `MainColumn` (flex 999, min 560) and `Rail` (flex 1, 300 to 340) side by side, wrapping the rail below when the width is under 560 + gap + 300 |
| `MainColumn` | `VStack(spacing: 16)` |
| `Rail({ label, hideOnPhone })` | `VStack(spacing: 16)` with `.accessibilityElement(children: .contain).accessibilityLabel(label)`; hidden in `phone` when `hideOnPhone` |

---

## 7. Icons

`src/ui/icons.jsx` draws every glyph on one 24px grid as stroked SVG
(round caps and joins, per-glyph default stroke width). Every icon is
decorative: the control carries the name.

Recommendation (owner to confirm, §12): **tracker glyphs stay custom, UI glyphs
become SF Symbols.** The tracker glyphs are the brand and are chosen by
TrackerKit's port of `utils/trackerGlyph.js#glyphNameFor` (emoji, then name
words, then input method, then substrate), which must return a name that
exists. UI glyphs as SF Symbols get Dynamic Type sizing, Bold Text weight and
the platform's look for free.

```swift
enum ConceptIcon: String, CaseIterable {
    // tracker glyphs (custom assets "Icon-<name>", template rendering)
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep, trophy
    case yesNo, count, amount, rating, time, notes, form, project, plug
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
| `aria-current="page"` (nav) | native TabView/sidebar selection; for a custom nav Segmented, `.isSelected` |
| `aria-current="step"` (queue, StepList) / `"date"` (ledger today) / `"true"` (your standings row, selected tile) | `.isSelected` plus words in the value ("Now", "Today", "You") |
| `role="slider"` (AmountInput number) | `.accessibilityElement()`, `.accessibilityLabel(label)`, `.accessibilityValue("5.9 km")`, `.accessibilityAdjustableAction { inc/dec by one step }` |
| `role="spinbutton"` (CountInput, Stepper) | the same adjustable pattern on the figure; typing stays available via the text field |
| `role="progressbar"` (Progress, ProgressBar with a label) | `.accessibilityElement()`, label ("Check-in progress"), value ("Question 3 of 6"); `ProgressView(value:)` semantics if drawn natively |
| `role="img"` with a composed text (charts) | `.accessibilityElement(children: .ignore)`, `.accessibilityLabel(text)`; for MiniBars, MiniLine, TrendLine, Ring, HBar also `.accessibilityChartDescriptor(_:)` (audio graphs) |
| `role="timer"` `aria-live="off"` (ClockFace) | label "Reading, 1 hour 6 minutes", `.accessibilityAddTraits(.updatesFrequently)`; never announce each second |
| `role="status"` polite (UndoStrip, Loading, Empty `live`, CharCount near the limit, toasts) | `AccessibilityNotification.Announcement(text).post()` when the text changes (iOS 17); for errors an attributed announcement with `.accessibilitySpeechAnnouncementPriority(.high)` |
| `role="dialog"` `aria-modal` + focus trap + inert | native `.sheet` / `.fullScreenCover` (VoiceOver is confined to the presentation automatically) |
| focus on open (`initialFocus`) / restore on close | `@AccessibilityFocusState` to move VoiceOver focus; `@FocusState` + `.defaultFocus` for the keyboard/text field; restoration is automatic for sheets |
| `<table>` with row and column heads (Ledger) | one accessibility element per row with a composed label (§9.9 Ledger), plus a custom rotor per day if wanted |
| `<nav>`, `<aside>`, `<main>`, landmarks | containers with `.accessibilityElement(children: .contain)` and a label; VoiceOver's rotor uses headers more than landmarks on iOS, so headings matter most |
| `aria-disabled` (keeps focus, ignores presses) | `.disabled(true)` (VoiceOver says "dimmed" and still reaches it) |
| `aria-expanded` (Disclosure, replies inline) | `.accessibilityValue(open ? "Expanded" : "Collapsed")` on the toggle, or a native `DisclosureGroup` |
| `aria-haspopup="menu"` | native `Menu` (VoiceOver says "button, menu") |
| `title` tooltip (swatch name) | `.help("Brick")` (shows on iPad pointer hover) |
| WCAG 2.5.3 visible words in the name ("Back to Friends") | keep the visible word in the label: "Back to Friends" |

### 8.2 Global rules (spec §8 on iOS)

- **Targets** at least 44×44pt: `.frame(minWidth: 44, minHeight: 44)` and
  `.contentShape(Rectangle())` (or the control's shape) on every tappable.
  Where the web grows a hit area with a pseudo-element (streak link 13pt above
  and below an 18pt line; UndoStrip buttons; Ledger row names to 37pt; FeedCard
  name over the avatar; Tile title over the whole tile; Standings row), use
  `.contentShape` on the larger frame. The known exception carried over:
  Ledger row-name links fill a 37pt row pitch (§12).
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
- **Keyboard shortcuts** (iPad with a hardware keyboard): the check-in's 1 to
  5, ← (back), N (note), L (later), Esc (leave); Space starts a check-in from
  Home; N opens New tracker elsewhere; / focuses search. Implement with
  `.keyboardShortcut(KeyEquivalent("1"), modifiers: [])` etc. Single-key
  shortcuts **must be switchable off** (WCAG 2.1.4): a "Keyboard shortcuts"
  row in You, stored per device (D-17, `@AppStorage`), default on. They never
  fire while a text field has focus (SwiftUI routes keys to the field first;
  verify for unmodified letters). Key hints (`KbdHint`, §9.3) show only on iPad
  with a hardware keyboard connected (`GCKeyboard.coalesced != nil`) and
  shortcuts on; never on iPhone (the web hides them on touch).
- **Reduced motion** respected everywhere (§5.5). **Reduce Transparency**: the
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

### 9.1 Foundations

#### ActionLink (`LinkOrButton.jsx`)
Above. File: `DesignSystem/Foundations/ActionLink.swift`.

#### TrackerLabel, LABEL_IDS, LABEL_NAMES, labelAttr (`labels.js`)
`TrackerLabel` (TrackerKit) replaces `LABEL_IDS`/`LABEL_NAMES`; the web's
dev warning for an unknown id ("is not a label id … it draws as grey") becomes
a type error (the enum cannot hold an unknown id) plus `labelOf(_:)` for raw
record values (absent, empty, `grey`, `gray`, `none` → grey; legacy hex →
nearest hue; low saturation or near black/white → grey).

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
  shortcuts on). Always `.accessibilityHidden(true)`.

#### useRovingRadio, useIsoLayoutEffect
Web-only mechanics. VoiceOver navigation of grouped buttons is native. For
hardware-keyboard arrows on custom radio groups (Segmented radio, PickGroup,
Swatches, RatingInput), use `.focusable()` + `.onKeyPress(.leftArrow/.rightArrow
/.upArrow/.downArrow/.home/.end)` (iOS 17) on the group: arrows move and choose
with wrap, Home/End jump, skipping disabled items (RatingInput moves without
choosing, §9.11).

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
  10pt and has 4pt below).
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
  `secondary sm` button), a 44pt bare close; the body scrolls; the foot
  (`HStack(spacing: 8)`, 16 above) stays pinned: "5 km" `Pick lg` beside a
  `label`-variant `md` Button "Log a run" (full).
- States: open with a tracker; closing returns selection to the board (the
  screen moves VoiceOver focus back to the tile that opened it).
- Accessibility: container labelled by the title; `titleFocusable` →
  `@AccessibilityFocusState` on the title when the panel opens.
- Under compact width there is no inspector: a tile opens the tracker's page.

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
  | `label` | `l.solid` | `l.onSolid` | `solidRing` | "Log a run", "Log 5.9 km" on a page, Join on a promo |
  | `onDark` | `checkinOn` (white) | `checkinOnInk` | | Start on the check-in |
  | `onSolid` | `white` | `l.onWhite` | | D2b "Log 5.9 km" on a card |
  | `onSolidOutline` | clear | `l.onSolid` (text face) | 1.5pt `l.onSolidLine` inner | D2c "Change it first" |
  | `outline` | `surface` | `ink` (lg/md 18pt 700) | 1.5pt `lineField` inner | a secondary on the iPad canvas (DD4) |
  | `text` | clear | inherits (`foregroundStyle`) | | "See all", "Edit", text links |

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
  `.impact(.light)` on primary log actions (the screen decides).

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
  - `.filter` (Following | All | Discover): buttons with `.isToggle` semantics
    is wrong for one-of-many; use `.isSelected` on the active one and a
    container labelled "Show check-ins from".
  - `.radio` (a form value, How precise): `.accessibilityRepresentation {
    Picker(label, selection:) { … }.pickerStyle(.segmented) }` so VoiceOver
    reads it as a native segmented control (adjustable).
- Why not the native `Picker(.segmented)` for drawing: its 32pt height, system
  font and fixed look miss the 44pt segments and the Gabarito words; draw it
  custom, expose it natively. Haptic `.selection`. Animate the raised segment
  between positions with `matchedGeometryEffect` (fade under reduce motion).
- Known gap carried over: the raised segment on its track is low contrast
  (1.13:1 light, 1.29:1 dark); the other cues are weight 800 and `dim`→`ink`.
  Owner decision pending (§12).

#### ChoiceCard, ChoiceGroup (`ChoiceCard.jsx`)
A radio or checkbox inside a light card; the one selection style for cards.
D7 (kinds), D9 (goals), D10, D14 (Count it with), DD4.
- Swift: `ChoiceCard(type: .radio | .checkbox, layout: .row | .tile | .wide,
  title:, description: String?, badge: String?, icon: ConceptIcon?, color:
  TrackerLabel?, outline: Bool, align: .start | .center, isOn: Bool,
  disabled: Bool, action: () -> Void) { optional settings content }`;
  `ChoiceGroup(legend:, hideLegend:, hint:, layout: .stack | .grid) { cards }`
  plus a managed form `ChoiceGroup(legend:, selection: Binding<V>)` /
  `(selection: Binding<Set<V>>)` that drives its cards by value.
  `DesignSystem/Choosing/ChoiceCard.swift`, `ChoiceGroup.swift`.
- Row layout (D9, D10, D14): `sunken`, radius 22, min height 62, padding 12/16,
  gap 12; a 22pt radio (ring 2pt `faint` on `surface`; chosen: a 7pt `ink`
  ring = filled dot) or a 22pt checkbox (ink); title 16/22 at 800 (with an
  optional icon: in a 22pt `l.solid` rounded square, radius 7, icon 13pt
  `l.onSolid`, with `solidRing`, D14 "Your Run tracker"; or plain ink); badge
  ("Default", D10): 22 high pill, `fill3`, 12pt 700; description 13/18 at 500
  `dim` (`ink2` when chosen). Chosen card: a 2pt `ink` inner ring.
- Tile layout (D7 kinds): min height 92, padding 12/14, icon on top, title and
  description at the foot; chosen: the 2pt ring and a 22pt `ink` check badge
  (12pt white check) at top 10, right 10. In a grid on iPad, descriptions keep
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
  1.5pt `lineField` border off, `ink` fill with a white check on);
  `CheckboxList(legend:, hideLegend:, hint:) { rows }`.
  `DesignSystem/Choosing/CheckboxToggleStyle.swift`.
- Geometry: inline: min height 44, gap 12, label 16/22 at 600, description
  13/18 at 500 `dim`, trailing 14/20 at 600 `dim` (a value like "20:30" or a
  control such as a compact `DatePicker` for D0b's time). Row (D10): 54pt,
  padding 0 16, label turns 800 when on, `dim` when disabled. CheckboxList: a
  `sunken` box radius 22 with 1pt `line` rules between rows; legend and hint
  as ChoiceGroup.
- Accessibility: native `Toggle`; trailing control is a separate element.

#### Swatches (`Swatches.jsx`)
The tracker colour picker: seven 44pt circles. D8, DD4.
- Swift: `Swatches(selection: TrackerLabel, onChange:, label: String = "Colour",
  options: [TrackerLabel] = TrackerLabel.allCases, names: [TrackerLabel:
  String] = [:], surface: .page | .canvas | .surface | .sunken, spread: Bool =
  true)`. `DesignSystem/Choosing/Swatches.swift`.
- Geometry: 44pt circles of `l.solid` with `solidRing` (mustard's outline in
  light). Selected: a 3pt gap in the surface colour (`surface` param picks
  `page`, `canvas`, `surface` or `sunken`) then a 2pt `ink` ring (an outer
  ring at radius +5). Phone with `spread`: spaced across the row
  (`HStack` with flexible spacers, wrapping only when narrower than 7×44);
  iPad: packed left, 10 apart.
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
  12/16 at 700 `dim`. Disabled: `dim` text.
- Accessibility: native `Toggle` (`.isToggle`), label "Bluesky posts, counts
  itself"; group labelled by the heading.

#### Select (`Select.jsx`) → `SelectMenu`
One choice from a short list, showing its value and a chevron. D0b (each row's
visibility "Public ⌄"), D4 "Grouped by check-in ⌄", D5 "This week ⌄", DD3
"Group by Check-in ⌄", "Show This week ⌄".
- Swift: `SelectMenu<V: Hashable>(label: String, lead: String? = nil, look:
  .sunken | .outline | .bare | .field, size: .md | .sm, options:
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
  ring, padding-right 30 and a 16pt `ink` disc with a 10pt white check at
  right 8. Disabled 55%. Row gap 8, wraps. Legend 13/18 at 700 `dim` (hidden
  in D4b, where the sheet title says it).
- Accessibility: buttons with `.isSelected` in a container labelled by the
  legend; or `.accessibilityRepresentation` with a `Picker`.

#### DayPicker (`DayPicker.jsx`)
Which day an entry is for, outside a check-in (D4b, spec §6 "Log something").
- Swift: `DayPicker(day: Binding<DayChoice>, date: Binding<Date>, range:
  ClosedRange<Date>, legend: "Day", labels: (today: "Today", yesterday:
  "Yesterday", pick: "Pick a day", field: "Which day"), dateHint: String?)`;
  `enum DayChoice { case today, yesterday, pick }`.
  `DesignSystem/Choosing/DayPicker.swift`.
- Anatomy: a ChipRadioGroup of the three, 12 above a
  `DatePicker("Which day", selection:, in: …today, displayedComponents:
  .date).datePickerStyle(.compact)` shown only for `pick` (max width 240),
  with the hint under it. The screen turns the choice into a date (TrackerKit
  `dayKey`).
- Accessibility: native DatePicker; the field is labelled "Which day".

#### Stepper (`Stepper.jsx`) → `ConceptStepper`
A compact amount in a form, "− 20 km +" (D9's goal amount; any numeric
setting).
- Swift: `ConceptStepper(value: Binding<Double>, step: Double = 1, range:
  ClosedRange<Double>? (min 0), unit: String?, label: String, lessLabel:,
  moreLabel:, format: ((Double) -> String)?, surface: .sunken | .page)`.
  Named to avoid clashing with SwiftUI's `Stepper`.
  `DesignSystem/Choosing/Stepper.swift`.
- Geometry: two 48pt circular nudges (`sunken` surface: `surface` fill with a
  1pt `lineField` ring; `page`: `fill`, no ring) with 18pt minus/plus, `ink`;
  between them the figure as a `TextField` (display 44/46 at 800, centred,
  min height 44, radius 12, width hugging its text) and the unit 16/22 at 700
  `dim`, 6 apart, baseline-aligned. Nudge at a limit: 45% opacity, disabled.
- Behaviour: a nudge steps by `step`; typing commits on return or leaving the
  field (`.onSubmit`, focus loss), escape (hardware keyboard) reverts; decimals
  allowed when `step` has decimals (`keyboardType(.decimalPad)`, else
  `.numberPad`); the value is clamped to the range and rounded to the step
  without float drift (TrackerKit `StepValue`, §13). Default nudge names
  "1 km less" / "1 km more" (`"\(format(step)) \(unit) less"`).
- Accessibility: the figure is adjustable (`.accessibilityAdjustableAction`)
  with label `label` ("Goal in km") and value "20 km"; the nudges are buttons
  with their names.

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
- `kind: .number`: a text field with `.keyboardType(.decimalPad)`,
  `.autocorrectionDisabled()`, `.textInputAutocapitalization(.never)`; the
  caller parses (accept both "," and "." as the decimal separator; TrackerKit
  `parseDecimal`). `.email`/`.url` set the matching keyboard and content type.
- Accessibility: the `TextField` is labelled by `label` (also when hidden);
  `.accessibilityHint` joins the unit, error and hint (in that order, as the
  web's describedby); an error additionally announces when it appears. Return
  key: `.submitLabel(.next/.done)` per screen.

#### TextArea, CharCount (`TextArea.jsx`)
A Field for more than a line: a note, a bio, a journal entry.
- Swift: `ConceptTextArea(label:, note:, hideLabel:, text: Binding<String>,
  prompt:, hint:, error:, minLines: Int = 3, maxLength: Int? = nil, showCount:
  Bool = false, active:, disabled:, readOnly:)` using `TextField(_, text:,
  axis: .vertical).lineLimit(minLines...)`; `CharCount(length:, max:, always:)`.
  `DesignSystem/Fields/TextArea.swift`, `CharCount.swift`.
- Geometry: the Field box grown: padding 12/16, min height 3 × 21 (body line);
  text 16/22 at **400** (notes are body text, not values).
- CharCount: shows when `always`, or when `max − length ≤ ceil(max × 0.2)`
  (the last 20%). Text: **"1 character left"** / **"N characters left"**,
  12/16 at 700 `dim`, right-aligned under the box. Enforce `maxLength` by
  trimming in `onChange` (SwiftUI has no `maxLength`). While in the last 20%
  announce politely when the count changes by a step worth hearing (each 10,
  then each one under 10) so VoiceOver is not flooded.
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
  .s40, imageURL: URL? = nil, label: String? = nil, tone: .neutral | .ink)`;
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
- Initials (TrackerKit `initials(of:)`): strip a leading "@", split on
  whitespace; first letter of the first word plus first letter of the last
  word, or the first two letters of a single word; uppercased; grapheme-safe
  ("Mira Okafor" → "MO", "alexrivera.bsky.social" → "AL").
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
  variant: .plain | .card)`; `ListRowValue` is plain text or a
  rich value with a strong part (`"3rd"` + `" of 6"`); `RowIcon(icon:, color:,
  size: 32 | 40, tone: .solid | .neutral)`; `ConceptList(label:) { rows }`
  draws rules between rows. `DesignSystem/Lists/ListRow.swift`, `RowIcon.swift`.
- Geometry: `auto` = 64 with a subtitle, else 50; `sm` 50, `md` 56, `lg` 64.
  Inner padding 0 6, gap 12 (row gap 8 to a trailing control). Title 16/22 at
  700 (800 with a subtitle); subtitle 13/18 at 500 `dim`; value 15/20 at 600
  `dim`, right-aligned, at most 55% of the row, its strong part `ink` at 800
  ("**3rd** of 6"); chevron 16pt `iconDim` (default on for an interactive row
  without trailing). Rules: 1pt `rule` under each row but the last. Hover
  `sunken`; `current` (the tracker in the inspector) `fillOn` and `.isSelected`.
  Card variant (D1 "3 people checked in today", D16 "12 badges"): radius 20, a
  1.5pt `line` inner ring, min 56, padding 0 14, title 15 at 600.
- RowIcon: 40 (radius 12) or 32 (radius 10); `solid` = `l.solid` with
  `l.onSolid` icon and `solidRing`; `neutral` = `avatar` with `ink` icon (D12's
  groups). Hidden from accessibility.
- iOS idiom: settings-style lists (You, a tracker's settings) may use a native
  `List` with `.listStyle(.plain)`, `.listRowSeparatorTint(Palette.rule)` and
  `.listRowInsets(…)`, which brings `.swipeActions` and native navigation
  chevrons (then pass `chevron: false` so there is one chevron, not two).
  Elsewhere a `VStack` of rows is fine.
- Accessibility: one element per row: label title, value subtitle and value
  ("Weight, 71.4 kg · 07:05"); a navigating row has `.isButton`; `trailing`
  (a Follow button) is a separate element.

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
  **"See all, Groups and challenges"**.

#### Disclosure (`Disclosure.jsx`)
A group that folds into one row. D4: "✓ Morning check-in · Done 07:12 · 2 ⌄".
- Swift: `ConceptDisclosure(title:, meta:, icon: ConceptIcon?, headingLevel: 2,
  isExpanded: Binding<Bool>) { content }` (a `DisclosureGroup` with a custom
  `DisclosureGroupStyle` is the native route and gives VoiceOver
  expanded/collapsed for free). `DesignSystem/Lists/Disclosure.swift`.
- Geometry: a 52pt `sunken` row, radius 16, padding 0 12 0 14, gap 10: icon,
  title 15/20 at 800, meta 13/18 at 600 `dim`, a 16pt chevron that turns 180°
  when open. Content 8 below, rendered only while open. Hover `fill`.
- Accessibility: a header button; value Expanded/Collapsed.

#### PageHeader (`PageHeader.jsx`)
The top of a page and its one `h1`. D1, D4, D11, D12, D15, D16, DD3, DD5.
- Swift: `PageHeader(title:, kicker: String? = nil, description: String? = nil,
  headingLevel: 1) { actions }` and the sub-page form `PageHeader(title:,
  back: BackTarget?, …) { backActions }`. `DesignSystem/Lists/PageHeader.swift`.
- Tab page (phone): padding top 12 (below the safe area), sides 16 right / 22
  left; title display 34/40 at 800, −0.02em; kicker 14/20 at 600 `dim` 2 above
  ("Sunday 18 October"); description 15/21 at 500 `dim`; actions (up to two
  44pt IconButtons or a small Button) on the right, 8 apart, aligned to the
  title's foot when there is a kicker. iPad: no gutters (the page pads), title
  42/48.
- Sub-page: the back row (44 high) with the page's own buttons on its right
  (a Menu, Edit, Share), then the title 28/32 (34/40 on iPad) 6 below at 22.
  On iOS, prefer the native back button on pushed pages (§6.2); then omit
  `back` and keep only the title block.
- Accessibility: the title is `.h1`; the header is the screen's first element.

#### SolidHero, SolidPanel (`SolidHero.jsx`)
The top of a tracker's or a challenge's page in its colour. D6 ("Run · This
week 14.1 of 20 km"), D13 ("Autumn kilometres · 3rd").
- Swift: `SolidHero(color:, back: BackTarget?, eyebrow: String?, eyebrowIcon:
  ConceptIcon?, icon: ConceptIcon?, title:, headingLevel: 1, description:,
  figureLabel:, value:, unit:, aside: SolidHeroAside?, progress: (value:
  Double, max: Double)?, note:) { backActions }`; `SolidPanel { body }`.
  `DesignSystem/Lists/SolidHero.swift`.
- Band (phone): `l.solid` with `l.onSolid` words, padding top 8 (below the
  safe area, extending the solid under the status bar with
  `.ignoresSafeArea(edges: .top)` on the background), 20 right, 44 bottom, 22
  left; `SurfaceTone.solid`. Back row 44 high (BackLink "‹ Trackers" in
  on-solid, and buttons: Edit `text`, share and more `bare`). Eyebrow 13/18 at
  700 with a 14pt icon ("Public challenge · 6 people"), 12 above. Title row 10
  below (4 after an eyebrow): a 44pt circle of `onSolid @ 16%` holding the
  icon, then the title 28/32 at 800, −0.02em. Description 15/21 at 600.
  Figure block 18 below (28 with `aside`): label 14/20 at 700 ("This week"),
  value 56/60 (iPad 62/62) display 800 −0.03em, unit 18/22 at 700 ("of 20
  km"), or `aside` (a column: strong 17/22 at 800 "47.6 km" over 14/20 at 600
  "4.4 km to 2nd"), aligned to the figure's foot, 14 apart. ProgressBar
  `onSolid` 8 below (decorative). Note 15/21 at 600, 10 below ("5.9 km to go
  this week.").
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
- Swift: `BackLink(_ parent: String, plain: Bool = false, action:)`.
  `DesignSystem/Lists/BackLink.swift`.
- Geometry: 44 high, padding 0 8, gap 2, `chevron.left` 22pt (stroke 2.4), the
  word 16/22 at 700; inherits colour (works on a solid header).
- Accessibility: named **"Back to Friends"** (visible word kept, WCAG 2.5.3);
  `plain` when the words already say Back. Prefer the native back button where
  the page has a navigation bar.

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
