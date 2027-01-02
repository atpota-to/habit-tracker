# src/ui: the Concept D primitives

The presentational layer of the new UI (`docs/design/spec.md` section 5,
`docs/design/architecture.md`). Every screen is built from these pieces.

- **Presentational only.** Nothing in `src/ui/` imports `src/state`,
  `src/services` or `src/app` (architecture rule 1). Props in, callbacks out.
  A router link is passed in as `linkAs` (it receives `to={href}`), so no
  primitive imports react-router either. The one exception is the dev-only
  gallery (`src/ui/gallery/`), whose files may import `app/theme.js` for the
  theme switch and nothing else from `src/app`.
- **CSS Modules.** `Name.jsx` with `Name.module.css` beside it. The only global
  CSS is `fonts.css`, `tokens.css`, `base.css` and `splash.css` (the splash,
  whose node is `index.html`'s, outside the root). `base.css` also defines the
  two global utility classes, `.sr` (visually hidden) and `.sr-focusable`
  (hidden until it takes focus).
- **No hex outside `tokens.css`.** Components read `var(--token)`. In `src/ui`,
  `rgb()` and `hsl()` literals are banned too; mix colours with
  `color-mix(in srgb, …)` over tokens.
- **Both themes, no branching.** Light lives on `:root`, dark on
  `:root[data-theme="dark"]`. No component reads the theme in JS.

Import from the barrel or from the file:

```js
import { Button, Sheet, Tile, MiniBars, Icons } from '../ui'
import Button from '../ui/Button.jsx'
```

A few helpers are exported only from their file, not the barrel:
`usePicture` (the first of some picture addresses that draws),
`useIsoLayoutEffect`, `useJustDone`, `useLateWords` (Skeleton), `countShows` (TextArea),
`NavLink`, `badgeWords` and `badgeText` (`shell/navIcons.jsx`), and the scroll
edges' `useScrollEdges`, `watchScrollEdges`, `useFootOver`, `watchContentOver`
and `scrollerOf` (`scrollEdges.js`).

The app's entry imports the global stylesheets once, before any component, in
this order: `./ui/fonts.css`, `./ui/tokens.css`, `./ui/base.css`,
`./ui/splash.css`. The barrel does not import them.

Each file's header comment repeats its props with examples. This README is the
overview. Where they disagree, the code is right; fix this file.

---

## How colour works

### Label colours

A tracker's colour is its `color` field: one of seven label ids (`brick`,
`slate`, `mustard`, `moss`, `plum`, `kraft`, or `grey` for absent or
unknown), or a hex of the owner's own, `#RRGGBB` (D-37). A screen resolves it
with `utils/trackerGlyph.js#colorIdOf` (`utils/labels.js#labelOf`, with
`'grey'` for none) and passes the id down; `labelOf` alone returns `null` for
grey, which a component reads as "inherit an ancestor's label". Components
put it on an element as `data-label={labelAttr(color)}` (`ui/labels.js`; the
id itself, a hex included). `tokens.css` maps a label's attribute to a set of
roles that every descendant reads; for a hex `labelAttr` has the same roles
written into one `<style data-custom-labels>` the first time the colour is
seen (`utils/labelStyles.js`, the values from `utils/customColor.js`: spec
§3.3 "A colour of your own"), light and dark, so a component never tells the
two apart. A colour still being picked is `data-label="preview"`
(`setPreviewLabelStyle`), which the colour sheet alone uses.

| Role | Use |
|---|---|
| `--l-solid` | Card, swatch, bar, progress fill |
| `--l-on-solid` | Text and icons on the solid (white, or ink on mustard) |
| `--l-on-solid-dim` | Secondary text on the solid (hints) |
| `--l-on-solid-line` | An outline button on the solid (3:1) |
| `--l-on-white` | Label-coloured text on a white pick or button on the solid |
| `--l-glass` | The unselected answer or pick on a card |
| `--l-tint` | Tile, chip, ledger cell, your standings row |
| `--l-ink` | Text on the tint |
| `--l-ink-deep` | The strongest label text on the tint |
| `--l-mark` | Bars, lines, rings and filled boxes drawn on the tint or a page (3:1) |
| `--l-soft` | Empty-day bars, ring tracks, goal lines (decorative) |
| `--l-mid` | Other people's standings bars, a second category shade |
| `--l-dot` | The queue-chip dot on the dark check-in |
| `--l-bright` | The current progress segment and lines on the check-in page |
| `--l-ring`, `--l-ring-shadow` | The inner ring a solid needs on a surface: mustard's outline in light, a white 18% ring on every label in dark |

Rules:

- Never read the raw palette (`--brick-solid`) from a component; read `--l-*`.
- **`color` is always a label id, `label` is always words.** Every component
  that paints a tracker's colour takes `color` (and every data item that does
  carries `color`: feed items and notes, queue entries, ledger rows); `label`
  is only ever an accessible name or a legend. Components put `color` on
  `data-label` through `labels.js#labelAttr`, which warns in dev when the value
  is not one of the seven (so a name passed as a colour shows up in the
  console; the gallery shoot fails on it). `LABEL_IDS` (all seven, grey
  included) and `LABEL_NAMES` live in `ui/labels.js`;
  `utils/labels.js#LABEL_IDS` is the six a tracker can choose, without grey.
- Any component also inherits a `data-label` from an ancestor, so a `Pick` or
  `Button variant="label"` inside a `CheckinCard` takes the card's colour with
  no prop.
- Status is never a colour (spec 2.3): done is the tint with a check, missed is
  an empty outline, still to come is a dashed outline. People are never
  coloured; `Avatar` is always neutral.
- Solids keep the same value in both themes. In dark, anything that relies on
  a solid sitting on a surface (a swatch, a bar, a fill) adds
  `box-shadow: var(--l-ring-shadow)`.

### Surfaces

Put `data-surface` on an element that paints a dark or solid background, so
focus rings, `Kbd` hints and native controls inside it stay visible
(`base.css`):

- `data-surface="dark"`: the check-in (the hero; the flow's page, which
  `app/FocusLayout.jsx#FocusScreen` marks; its FocusBar, queue, panels and
  undo strip).
  The focus ring turns white and `Kbd` takes the dark key colours. The
  sidebar's check-in button is styled with `--checkin-sidebar*` and sets no
  surface.
- `data-surface="solid"`: a label solid such as a check-in card. The focus ring
  takes `--l-on-solid`.

`CheckinHero`, `CheckinCard`, `CheckinQueue`, `CheckinPanel`, `UndoStrip`,
`FocusBar` and `SolidHero` set these themselves.

### Themes

- `tokens.css` holds every value twice: light on `:root`, dark on
  `:root[data-theme="dark"]` (spec 3.3a). In dark the check-in becomes the one
  raised surface (`--checkin` is a lifted grey, not black).
- `src/app/theme.js` resolves System, Light or Dark, sets `data-theme` and
  `color-scheme` on `<html>`, sets every `theme-color` meta to the resolved
  page colour (`index.html` ships two, one per `prefers-color-scheme`) and
  caches the choice in local storage (`ui-theme`). `PREPAINT_SCRIPT` is the
  inline snippet that applies it before first paint; `index.html` carries it
  verbatim (check-tokens fails if they drift). The synced source of truth is
  `preferences.theme`. While the check-in's dark page is up, `FocusScreen`
  points the metas at `--checkin-page` (`setChromeColor`).
- Motion (spec §3.5): durations are tokens (`--dur-card` 220ms, `--dur-sheet`
  240ms for toasts, `--dur-rise` 420ms and `--dur-sink` 280ms for a sheet,
  `--dur-push` 380ms, `--dur-step` 300ms and `--dur-tab` 160ms for page and
  step transitions), and a sheet, a page or a step settles on `--ease-settle`.
  `base.css` draws the page transitions `app/viewTransitions.js` starts
  (`html[data-vt]`); a primitive that must hold still while the page moves
  (TabBar, Sidebar, the toast region) names itself under `html[data-vt]`, and
  a flow's step container carries `data-step`.
- Reduced motion: `tokens.css` turns `--dur-card`, `--dur-sheet`,
  `--dur-rise`, `--dur-sink` and `--dur-step` into `--dur-fade` (120ms) and
  sets `--motion-slide` to 0, so slides become fades (a sheet fades in place).
  Page and step transitions don't start. `base.css` stops loops and smooth
  scrolling.

### Type and focus

Gabarito (700, 800) for display, Rethink Sans (400 to 800) for text, both
self-hosted through `@fontsource` in `fonts.css` (SIL OFL 1.1).
`tabular-nums` is global. Every interactive element gets a 3px ring at a 2px
offset on `:focus-visible` (`--focus`, ink, or white on dark). Text fields draw
their focus as a 2px ink inset ring on the field box instead (spec 5, Field).
Anything that sits at a screen edge keeps 5px between itself and the edge so
the ring is never cut (FocusBar's exit, the back rows of PageHeader and
SolidHero); a ring that would be clipped by an ellipsis is drawn on the row
instead (Standings, Tile). FeedCard's name rings its hit area: round the
name alone the ring would cut into the meta line under it.

### Conventions

- **Callbacks.** A custom control calls `onChange(value)` with the value
  (Segmented, PickGroup, Swatches, Select, ChipRadioGroup, ChoiceGroup with
  `value`, Stepper, AmountInput, CountInput, RatingInput, NoteInput,
  FeedReplies, ChipToggle). A field that wraps one native element passes the
  native event instead (Field, TextArea, SearchField, Checkbox, ChoiceCard
  alone), as React's own inputs do. Opening the item a row stands for is
  `onOpen` (TrackerRow, LevelCard, Tile's `href`); `onSelect` chooses in place
  without leaving the page (Tile in the inspector, CheckinQueue, StepList,
  Menu items); `onName` opens a person from a FeedCard; anything else is an
  action verb (`onLog`, `onEdit`, `onUndo`, `onLater`). With only a callback
  and no `href`, every one of them renders a `<button>` (`LinkOrButton`).
- **Headings.** The heading level prop is `headingLevel` everywhere (Section,
  PageHeader, Empty, Card, CheckinCard, CheckinHero, CheckinCatchUp, FeedCard,
  RepeatForm, Disclosure, SolidHero, CheckinQueue, CheckinPanel, Inspector).
- **Phone and desktop.** Most pieces switch at 1000px in CSS (media or
  container queries): Segmented, Swatches, PageHeader, Tile, Board, PageBody,
  Rail, ResponsiveSheet, SolidHero. The check-in pieces and the focus bar take
  `layout: 'phone' | 'desktop'` (CheckinCard, CheckinHero, RatingInput,
  YesNoInput, Progress, UndoStrip, FocusBar, FeedCard) because the gallery and
  the summary show both side by side and the check-in screen picks one for the
  whole flow; the screen reads one breakpoint hook and passes it down.
- **A `--sunken` card wears its hairline.** A card, a list box or a chip on
  `--sunken` adds `box-shadow: var(--sunken-ring)`: nothing on a phone in
  light (as drawn), a 1px `--line` ring on the desktop canvas and in dark,
  where the fill alone is 1.03:1 and 1.05:1 off its ground (ChoiceCard, a
  Checkbox list, Disclosure, Empty, LevelCard, Card's `sunken` tone,
  ChipToggle, a removable Chip, Select's `sunken` look). A chosen state's
  ring replaces it.
- **The check-in surface or a light page** is `surface: 'checkin' | 'light'`
  (Progress, FocusBar); an input's background is `surface: 'card' | 'page'`.
  Stepper's is `'sunken' | 'page'`; Segmented's and Swatches' name what sits
  behind them.
- **Refs and focus hand-off.** Every input forwards its ref to the control
  that holds its tab stop: AmountInput (the slider, or the field while it is
  open), CountInput and Stepper (the spinbutton), RatingInput (the radio with
  the tab stop), YesNoInput (the answer logged, else Yes), NoteInput and
  TextArea (the textarea), Select (the select), ChipRadio (the input), Chip
  (the chip; `removeRef` for its remove button). CheckinCard forwards its ref
  to the card and takes `questionRef` for its `h1` (tabIndex -1). When an
  answer swaps the card, the screen moves focus to the new question or input;
  when "Add a note" opens, to the NoteInput (not on touch: see Sheet); when a chip is removed, to the
  next chip's remove button or Add (the 13-Lists demo does this); a sheet
  passes one of these refs as `initialFocus`.
- **Disabled at a limit.** A control that becomes unavailable while it has
  focus (a nudge at min or max, Log with an empty note, Reply with nothing
  typed) uses `aria-disabled` and ignores presses, so focus never falls to
  `<body>`.

---

## Checks

| Command | What it asserts |
|---|---|
| `node scripts/design/check-tokens.mjs` | AA contrast for every declared token pair in both themes and all seven labels (4.5:1 text, 3:1 non-text); every `--l-*` role resolves; every `var()` used in `src/ui`, `src/app`, `src/screens` and `src/main.jsx` is defined (a property code publishes with `setProperty`, such as the Toaster's `--toast-room`, counts); no hex anywhere in `src/` outside `tokens.css` (and no `rgb()` or `hsl()` in `src/ui`); rule 1 imports, and no import of the deleted legacy UI from `src/app`, `src/screens` or `main.jsx`; `theme.js` `PAGE_COLORS` match `--page`, and `index.html` carries `PREPAINT_SCRIPT` verbatim with its two theme-color metas at those colours. Add a pair when you add a role or put a text token on a new surface. |
| `node scripts/design/check-controls.mjs` | Drives sections 10 to 14 and 20 to 24 with keyboard and pointer. In every section at both sizes: names, dangling ids, every target at least 44px (hit-tested, so a pseudo-element that extends a link counts; the documented exceptions are listed in `SMALL_OK`), and a Tab walk that asserts every stop draws a ring and no ring is cut off by an overflow ancestor. Then: sheets and dialogs trap and restore focus, close on Esc and the scrim, make the page inert; a `data-final` answer waits to be read; a bottom sheet's fill under a simulated iOS keyboard (the visual viewport faked a keyboard short, the layer pushed up and clipped as WebKit clips it, the iOS-only rules copied out of their `@supports`: on at a field's focus, where the layer ends, down to the screen's bottom, following a scroll, a screen past the page's end at the most, gone with the keyboard and the sheet; never on off iOS or under a dialog); the menu button pattern (also in a FeedCard); roving and native radiogroups (the day chips); ChoiceGroup's managed name; Stepper and the nudges keep focus at a limit; AmountInput's slider takes "5.9", "12", "7.35" as typed; RatingInput's arrows never change aria-checked until a commit; the Disclosure, the Select, the Ledger's `rowgroup` heads, the queue's `aria-current="step"`, the sidebar check-in's name order. |
| `node scripts/design/shoot-gallery.mjs [regex] [--size phone,desktop] [--theme light,dark]` | Shoots each gallery section full page at phone (390, 2x, touch) and desktop (1280) in both themes to `scripts/design/out/gallery/`. Fails on any console error or warning (StrictMode warnings and the primitives' dev warnings included), a failed or external request, missing web fonts, or a page wider than its viewport. |

Then read the PNGs and compare them with `docs/design/artboards/png/`.

## The gallery

`ui-gallery.html` (repo root, dev only; the production build bundles only
`index.html`) renders every primitive and state. Run `npm run dev` and open
`/ui-gallery.html`.

- `?section=<name>` shows one section (`20-Data` or `data`); `?theme=light|dark`
  pins the theme without saving it.
- Each section is `gallery/sections/NN-Name.jsx` exporting `title` (a string)
  and `Section` (a component that receives `{ theme }`). The number orders
  them; `gallery/sections.js` picks them up with `import.meta.glob`, and the
  shoot script finds them by file name, so a new section needs no wiring.
- Helpers, gallery only: `controls-demo.jsx` (`Demos`, `Demo`, `Stack`, `Row`,
  `Note`) for sections 10 to 14; `alexWeek.jsx` (Alex Rivera's sample week
  from the artboards) for sections 20 to 24; `contrast.js` for the on-page
  contrast readouts. Their icon names (`I` in `controls-icons.jsx`, `Icon` in
  `alexWeek.jsx`) are the shared `Icons` set under the names the demos use.
- The gallery sets `data-gallery-ready="1"` on `<html>` once fonts are loaded;
  the scripts wait for it.

| Section | Shows |
|---|---|
| `00-Tokens` | Every token in the current theme, the text-on-surface contrast table, each label's roles drawn on a card, a tile and the check-in, and the type scale |
| `10-Actions` | Button (incl. the two-line primary), IconButton, Pick, PickGroup, Kbd |
| `11-Choosing` | Segmented (three kinds), ChoiceCard, ChoiceGroup (managed), Checkbox, Swatches (and with Any colour), ColorField, ChipToggle, Select (three looks), ChipRadioGroup and DayPicker, Stepper |
| `12-Fields` | Field, TextArea, SearchField and their states |
| `13-Lists` | Avatar, Chip (editable, with the focus hand-off), ListRow (a long handle in a 300px rail, and a subtitle of parts laid out by DotLine), Section, PageHeader (a cold shared link's `back.link` among the sub-page headers), SolidHero and SolidPanel (and the same link on the band), BackLink, Empty, Skeleton |
| `14-Overlays` | Toast, Sheet (D4b built from DayPicker, AmountInput and PrivacyNote), Dialog, ResponsiveSheet, Menu (live and inline) |
| `20-Data` | MiniBars, MiniLine, DayBoxes, Ring, TrendLine, MonthGrid, HBar, RouteLine (on a tile, on a page, small in a History row), ProgressBar (its tint tone on a tile and on each label, a mark on a solid and on a panel, and a partial on both), metric tiles on a Board (and loading) |
| `21-Tiles` | Tile on a Board (phone and desktop, with Select tools and the Inspector), someone else's tracker's tile (emoji, More, byline) with its action held and busy, Ledger in a Card, TrackerRow (and with its metrics), Disclosure |
| `22-Checkin` | Progress, CheckinHero (every state), CheckinCatchUp, CheckinCard with each input, the DD2 desktop check-in with CheckinQueue and CheckinPanel, the inputs on a page, UndoStrip |
| `23-Social` | FeedCard (with a Menu, with chips that open, with a public route as its `media`, and read only as a visitor sees it: the likes as a figure with Replies on a phone, both figures over a read-only thread on desktop), FeedReplies, Standings, LevelCard (link and button), Card |
| `24-Shell` | BrandMark, the splash (loading, and a new build installing, each with Play again), TabBar, Sidebar, PageBody with PageColumns, MainColumn, Rail and Cards, scroll edges (ScrollFoot with and without the arrow, a box and a row that scroll), FocusBar, StepList |
| `25-Trends` | SeriesChart (bars against a goal, a line against its average), MonthHeat (totals, a rating), WeekdayBars, SparkPair, WeekGrid (your week, a group's week), LinesChart, Standings with a note; drawn from the real models (`utils/trend.js`, `utils/challengeLines.js`) over made-up entries |

---

## Components

Notation: `prop = default`. `...rest` goes to the root element (or the native
input where noted). `linkAs` is always a router link component that receives
`to={href}`. A label id is one of the seven above.

### Foundations

#### Icons (`icons.jsx`)
Every UI and tracker glyph the artboards draw, on one 24px grid. Primitives import from here; screens do too.
- Props (each icon): `forwardRef({ size = 20, strokeWidth, className, style })`; `Icons.heart` also takes `filled`, and defaults to 18px.
- Glyphs: trackers `run`, `water`, `mood`, `stretch`, `strength`, `garden`, `book`, `meditate`, `weight`, `sleep`, `trophy`; kinds `yesNo`, `count`, `amount`, `rating`, `time`, `notes`, `form`, `project`, `plug`; UI `check`, `dash`, `plus`, `minus`, `close`, `arrowRight`, `chevronLeft`, `chevronRight`, `chevronDown`, `dots`, `search`, `invite`, `bell`, `share`, `globe`, `eyeOff`, `lock`, `pencil` (Add a note), `edit`, `noteDoc`, `alert`, `calendar`, `bubble`, `heart`, `supporter` (the supporter badge's seal, filled, D-47), `flag`, `trend` (Insights), `block`, `leave`, `people`, `star`, `offline`, `play`, `stop`, and Search and commands' four: `sliders` (Settings; not a cog, which reads as a sun at 18px), `keyboard`, `contrast` (the theme), `folder` (an area).
- Accessibility: always `aria-hidden` and `focusable="false"`; the control carries the name.

#### BrandMark (`BrandMark.jsx`, `brandMark.js`)
The app's mark (D-42): a sheet of days, tilted, on two sheets of paper, on the ink tile. Not drawn on an artboard (they show the earlier dot).
- Props: `{ size = 34, className }`. The sidebar, the sign-in, the landing and a public page's bar draw it at 34px, first run's top row at 30px (`screens/auth/Brand.jsx`'s `sm`).
- Drawing: `brandMark.js` holds the geometry on a 1024 grid and no colour (the sheet, its three turns round one pivot, the fifteen cells and which row colours each, the shadow) and `markSvg(paints, opts)`, which builds the same drawing as an SVG file for everything that can't run a component: `scripts/icons/render-icons.mjs` (`public/`'s icons, the favicon, the badge), `scripts/brand/render-brand.mjs` (`brand/`) and `api/og.js` (the share card). Change the drawing there and all of them follow.
- Colour: the `--brand-*` tokens, the same in both themes, since the mark is a picture; the tile is `--checkin` with `--solid-ring` inset, so in dark it lifts off the page as every solid does.
- Accessibility: `aria-hidden`; the name beside it says what it is. Each mark's shadow filter has its own id (`useId`), so two on a page don't share one.

#### The splash (`splash.js`, `splash.css`)
The loading screen where there is no page shape to draw (spec §10.5 "Loading", §3.5): the mark on its tile, in motion, the app's name under it and a line for "Updating the app". Not a component: a string, since the page needs it before React is there.
- `splashHtml({ name, words = '', carried = '', id, wordsId })` is the node (`id` defaults to `SPLASH_ID`, the words' line to `SPLASH_WORDS_ID`); `splashMarkSvg({ id })` the mark alone, drawn from `brandMark.js` so its parts can move (each sheet's turn as `--turn`, the pivot as `--px` and `--py`, a day's place in the E as `--n`); `SPLASH_DAYS` how many days the E has. `vite.config.js` writes the node into `index.html`; `app/splash.js` shows and hides it (`html[data-splash]`), writes its words, and makes it where a page came without one.
- Look and motion: `splash.css`, global because the node is outside the root. Colours are the `--brand-*` tokens on a `--checkin` tile with `--solid-ring`, as `BrandMark`; the timings are the splash's own custom properties (`--at`, the wait before anything is drawn, 600ms; `--fan`, `--day`, `--wave`). `html[data-splash='carried']` draws it settled from its first frame (a negative `--at`) with `carried` as its words: the build an update reloaded into.
- States: hidden (`hidden`, until the stylesheet and the switch show it); on; carried. Under reduced motion nothing moves: it fades in whole.
- Accessibility: `aria-hidden`. The page under it carries the `Loading` status a screen reader hears.

#### LinkOrButton (`LinkOrButton.jsx`)
The one decision between a link and a button: `href` renders `linkAs` (or `<a>`), otherwise a `<button type="button">`. `forwardRef({ href, linkAs, type = 'button', children, ...rest })`. Used by Section, LevelCard, FeedCard, Standings, TrackerRow, CheckinHero, Ledger, FocusBar, StepList and the shell (`NavLink` is this).

#### labels.js
`LABEL_IDS`, `LABEL_NAMES`, `labelAttr(color, where)` (see How colour works).

#### useIsoLayoutEffect (`useIsoLayoutEffect.js`)
`useLayoutEffect` in a browser, `useEffect` without a DOM; Sheet, Ledger and Menu use it, and so do `app/AppRoot` and `app/FocusLayout`. Import it from the file (it is not in the barrel).

#### useJustDone (`useJustDone.js`)
`useJustDone(done)` returns `[justDone, onAnimationEnd]`: true from the moment a one-tap action turns done (false to true) until its own animation ends, never on first draw. TrackerRow and Tile set it as `data-just-done` on the action for the pop and the check drawing in (spec §3.5). Import it from the file.

### Layout

#### PageBody, PageColumns, MainColumn, Rail (`PageColumns.jsx`)
Desktop page structure (spec 4.2). Artboards: DD1, DD5.
- Props: `PageBody({ as = 'div', wide = false })` (the phone gutter under 1000px, `--main-pad` from 1000px, centred at `--content-max`); `PageColumns({ gap = 'md' })` (`'md'` 24 · `'lg'` 32, a wrapping row); `MainColumn({ as = 'div' })` (flex 999 1 560px, blocks 16px apart; marked `data-column="main"`, so a desktop toast keeps to the band beside it); `Rail({ as = 'aside', label, hideOnPhone = false })` (flex 1 1 300px, at most 340px beside the main column, wraps below it when narrow).
- Accessibility: the rail is an `<aside>` named by `label`.

#### Card (`Card.jsx`)
A panel: DD1 "This week", "Friends today", DD5's rail cards, a promo on the tint.
- Props: `{ title, headingLevel = 2, meta, action, id, tone = 'surface', color, pad = 'md', as, className, children, ...rest }`; `tone`: `'surface'` (a 1px `--fill-2` ring) · `'sunken'` · `'tint'` (with `color`); `pad`: `'md'` 20 · `'lg'` 22 24 16 · `'list'` 20 20 8.
- Accessibility: with a title it is a `Section` (a `<section>` labelled by its heading, the action named with the title appended); without, a plain `<div>`.

#### Board (`Board.jsx`)
The tile grid. Artboards: D5 (two columns, 10px), DD3 (auto-fill, 220px or wider, 14px).
- Props: `{ as = 'ul', label, labelledBy, min = 220, dense = false, className, children }`; give each Tile `as="li"`. The column rule depends on the board's own width (`min(220px, half)`), so a board is never fewer than two across; `span={2}` tiles take two columns.
  - `dense`: a later tile is drawn in the gap a wide tile would leave (a lone half tile, then a `span={2}` one), so the board has no hole. That tile is then drawn before the wide one it follows in the list, so it is for Trackers' board, not a custom one (spec §10.66).
  - `ref`: the grid's element, for `hooks/useTileDrag.js` (D-80), which marks it `data-movable` while its tiles can be dragged and `data-dragging` while one is, and that tile `data-held` (`up`, then `down` as it lands); `Board.module.css` draws them.

#### Inspector (`Inspector.jsx`)
The desktop panel for the selected item. Artboard: DD3.
- Props: `{ title, headingLevel = 2, titleId, icon, titleFocusable = false, actions, onClose, closeLabel = 'Close panel', foot, label, sticky = true, as = 'aside', className, children }`; `icon` is a leading mark before the title (DD3's tracker swatch, a `RowIcon`); `titleFocusable` lets a screen move focus to the heading when the panel opens (and back to the item that opened it on close, which is the screen's job).
- States: 340px on `--surface` with a rule on its left; the body scrolls, fading at its top or foot while more is hidden there (scroll edges, under Shell); `foot` (the primary, "5 km · Log a run") stays at the bottom; `sticky` keeps it in view (`--inspector-h`, the viewport by default).
- Accessibility: an `<aside>` labelled by its title; Close is a 44px named button.

### Actions

#### Button (`Button.jsx`)
The one button. Artboards: D1, D4b, D7 to D16, DD4, DD5.
- Props: `forwardRef({ variant = 'primary', size = 'lg', color, full = false, sub, pill = false, icon, iconEnd, kbd, busy = false, busyLabel, disabled = false, href, linkAs, type = 'button', className, children, onClick, ...rest })`
  - `variant`: `'primary'` (ink, one per screen) · `'secondary'` (`--fill`; it wears `--fill-ring` where a parent sets one, which only `Empty`'s sunken card does) · `'label'` (the tracker's solid; from `color` or an ancestor's `data-label`) · `'on-dark'` (white on the check-in) · `'on-solid'` (white with `--l-on-white` text on a card, D2b "Log 5.9 km") · `'on-solid-outline'` (D2c "Change it first") · `'outline'` (surface with a field outline, DD4) · `'text'`
  - `size`: `'lg'` 56 · `'md'` 52 (desktop panel) · `'sm'` 44. A size has one label whatever the variant (display 20 at 800, 18, the text face's 15): the fill says which is primary, so a secondary or an outline beside a primary is never a smaller, lighter word (spec §10.56).
  - `full` takes what is left of a flex row; every other button (and a Pick) beside it keeps its natural width (it never shrinks below its words: "Cancel" is 22 + words + 22, as D4b and D14 draw it).
  - `sub`: a second line under the words (D0b "First check-in" over "4 questions, about a minute"): 60px, the words at 18/22, the line at 12/600. Part of the accessible name.
- States: hover and press (a `currentColor` state layer, same rule in both themes), disabled, busy (spinner; a static arc under reduced motion).
- Accessibility: `busy` sets `aria-busy` and `aria-disabled`, keeps focus and the name, ignores presses; `busyLabel` adds hidden words. A disabled link gets `aria-disabled` and loses its `href`. Icons are `aria-hidden`; the `kbd` hint is a `Kbd`.

#### IconButton (`IconButton.jsx`)
A round button with an icon and no words. Artboards: D1, D4b, D9, D11, D13, D15.
- Props: `forwardRef({ label, icon, variant = 'fill', size = 'sm', badge = false, pressed, href, linkAs, type = 'button', className, children, ...rest })`
  - `label` is required (the `aria-label`); `variant`: `'fill'` · `'bare'` (inherits colour) · `'wash'` (on a solid) · `'outline'` (D9's minus and plus; the Button's outline, 1.5px of `--line-field`: every outlined thing you press wears the one edge, a Button, an IconButton, a Select, spec §10.66); `size`: `'sm'` 44 · `'md'` 48 · `'lg'` 52
- States: hover, press, `pressed` (a toggle on `--fill-on`), `badge` (a 9px dot ringed in the fill).
- Accessibility: logs a console error in dev when `label` is missing (so the gallery shoot fails). Put a badge's count in the label ("Notifications, 2 new").

#### Pick, PickGroup (`Pick.jsx`)
A quick-pick button ("5 km", "5.9 km reaches 20"). Artboards: D2b, D4b, D6, D8, DD3.
- Props: `Pick: forwardRef({ color, onCard = false, sub, selected, size = 'md', className, children, type = 'button', ...rest })`; `PickGroup({ options: [{ value, label, sub?, disabled? }], value, onChange(value), label, labelledBy, color, onCard = false, size, columns, className })`
  - `onCard`: translucent `--l-glass` on a solid, 60px, white with `--l-on-white` when chosen. On the page: the label's tint and ink with a 2px ink ring when chosen. `size`: `'md'` 52 · `'lg'` 56.
  - A pick takes the height and the radius of the control it sits with: a field's 52px and 16px (`'md'`, among a sheet's fields), the card's button's 60px and 20px (`onCard`), the button's 56px and 20px (`'lg'`, a page's foot).
  - A label longer than its cell ("Non-fiction", "Same as Thursday") wraps onto a second line inside the pick, which grows; it never runs into the edges.
- States: hover, chosen, disabled.
- Accessibility: a lone `Pick` with `selected` is `aria-pressed`. `PickGroup` is a `radiogroup` with roving tabindex (arrows move and choose, wrap, Home and End).

#### Kbd (`Kbd.jsx`)
A key hint ("N", "/", "Esc"). Artboards: DD2, DD3, DD4.
- Props: `{ children, className, always = false }`
- Accessibility: always `aria-hidden` (the control it sits in has its name); hidden on `(hover: none) and (pointer: coarse)` through `[data-kbd]`. `always` keeps it there too, for a list whose content is the keys (the shortcuts sheet, D-49), where the caller says each row's keys in hidden words. Colours come from `--kbd-*`, which dark surfaces and ink buttons re-point.

### Choosing

#### Segmented, useRovingRadio (`Segmented.jsx`)
A track with a raised selected segment; one look, three semantics. Artboards: D4, D8, D9, D11, D15, DD3, DD5.
- Props: `{ kind = 'radio', items: [{ value, label, href?, disabled? }], value, onChange(value), label, labelledBy, stretch = true, surface = 'page', linkAs, className, id }`
  - `kind`: `'nav'` (links with `aria-current="page"`; an item without `href` is a button) · `'filter'` (a `role="group"` of `aria-pressed` buttons) · `'radio'` (a `radiogroup`)
  - `stretch = false` sizes segments to their words (desktop headers); `surface`: `'page'` (`--fill` on phone, `--fill-2` from 1000px) · `'sunken'` (`--fill-3`)
- `useRovingRadio({ count, selectedIndex, onSelect(i), isDisabled?(i) })` returns `itemProps(i) => { ref, tabIndex, onKeyDown }`: the keyboard model for any custom radiogroup.
- Accessibility: radio has one Tab stop; arrows move and choose with wrap; Home and End. Segments are at least 44 by 44. Words that do not fit (320px, larger text, text-spacing overrides, WCAG 1.4.10 and 1.4.12) wrap onto a second line inside the segment, and a track narrower than 360px (a container query) tightens its segments' padding; nothing is cut. In a sunken track the words are 15px (D9).

#### ChoiceCard, ChoiceGroup (`ChoiceCard.jsx`)
A radio or checkbox inside a light card, the one selection style for cards. Artboards: D7, D9, D10, D14, DD4.
- Props: `ChoiceCard: forwardRef({ type = 'radio', layout = 'row', title, description, badge, icon, color, outline = false, align = 'start', checked, disabled, id, className, children, ...inputProps })`; `ChoiceGroup({ legend, hideLegend = false, hint, layout = 'stack', type = 'radio', name, value, onChange(value), className, children, ...fieldset })`
  - With `value` and `onChange`, ChoiceGroup runs its cards: each ChoiceCard gives only its `value` and the group supplies one generated `name` (so the platform's arrow keys work), `checked` and `onChange`. `type="checkbox"` takes and returns an array. Without them, each card takes its own `name`, `checked` and `onChange`.
  - `layout`: `'row'` (dot leading) · `'tile'` (D7's kinds, check badge top right) · `'wide'` (icon leading, check badge right); `outline` only inside a filled card, where a fill wouldn't show (a form column's Who can see it; D7's "From another app" is filled as the other kinds are, spec §5 "Cards"); with `color` and `icon` the tracker's solid tile sits beside the title (D14).
  - ChoiceGroup's `layout`: `'stack'` · `'grid'` (auto-fill, 150px or wider). Its other props go to the `<fieldset>` (`aria-invalid` and `aria-describedby` while a choice is missing, as the report sheet does).
  - `children`: settings shown inside the chosen card (D9 "Reach an amount"); render them only when checked.
  - A row with a title and no `description` is `--row-h-min` (50px) with the dot and the title centred, not the 62px a title and a description take (spec §10.50).
- States: unchecked, checked (2px ink inset ring plus a filled dot or the native ink checkbox), disabled, focus.
- Accessibility: a native `input` inside a `label`, named by the title (`aria-labelledby`) and described by the description. The focus ring goes round the whole card through `:has(input:focus-visible)`. Children are a group named by the title. `ChoiceGroup` is a `fieldset` with a `legend`.

#### Checkbox, CheckboxList (`Checkbox.jsx`)
A native 22px checkbox in ink. Artboards: D0b, D10.
- Props: `Checkbox: forwardRef({ label, description, trailing, row = false, id, className, ...input })`; `CheckboxList({ legend, hideLegend = false, hint, className, children })`
  - `trailing` sits outside the label, so it may be a control (D0b's time field); `row` is D10's 54px sunken list row (label at 800 when checked). Without `label` it renders the bare input (name it with `aria-label`).
  - Which to use (spec §10.66): a lone yes or no ("Post to Bluesky as you log") is a bare `Checkbox`; several under one legend, where any may be ticked (a tracker's areas, its check-ins), are a `CheckboxList` of `row`s. The legend over a group of cards (`CheckboxList`, `ChoiceGroup`) is ink 14/800; the label over one control (`Field`, `ChipRadioGroup`, `Swatches`) is `--dim` 13/700. Both start 6px in, where a section's heading and a row's text do.
- Accessibility: the native input, drawn (`appearance: none`: the radio's 2px `--faint` ring and a 7px corner; checked, an ink fill and an `--on-ink` check cut by a mask, fading in over 120ms; the system's own box under forced colours), named and described through ids. A parent may re-colour it with `--cb-bg`, `--cb-ring`, `--cb-fill` and `--cb-check` (the check-in's card does); ChoiceCard's checkbox composes the same box. `CheckboxList` is a `fieldset`.

#### Swap (`Swap.jsx`)
A view that changes in place (spec 3.5): what a segmented control picks, held in state, fades in and rises 4px over 160ms. Never on its first draw.
- Props: `{ view, className, children }` (`view` a string: a change draws the children anew)
- A view at a path of its own (Trackers and Board, a profile's views) is a route change, which `app/pageTransition.js` crossfades (`swap`): don't wrap those.

#### Tick (`Tick.jsx`)
A figure that says it changed (spec 3.5): the new words fade in, and rise 4px where the element is a block, over 220ms. Never on its first draw. TrackerRow's line, Tile's number and SolidHero's value are Ticks.
- Props: `{ as = 'span', className, children }`. It is the span itself, not a wrapper; only a string or a number moves, a node is drawn as it is.

#### Presence, usePresence (`Presence.jsx`)
A row that arrives in a list, or leaves it, in view (spec 3.5, 10.59; not drawn). One that leaves fades as its place closes up and the rows under it move up with it; one that arrives among the rows shown, or comes back (an Undo), has its place open before it shows. 240ms (`--dur-sheet`); under reduced motion the row only fades and the list closes at once. Friends' feed cards are Presences.
- `usePresence(items, { keyOf, partsOf, ready = true })` → `{ rows, done(key) }`. `rows` is what to draw, `{ key, id, item, phase }` with `phase` `'in'` · `'entering'` · `'leaving'`: a row that left is among them, with the item it had, until `done(key)`. Draw the list while `rows.length` (not `items.length`), so the last row closes before an empty state takes its place, and each row under its `id` (React's key).
  - `ready` is false until the list has loaded: what is there then is a first draw and doesn't move. Nor do rows added after the last one shown (an older page).
  - `partsOf(item)` says what a row is made of (strings). A row re-keyed over the same things (a feed card is keyed by its first entry) is the same row: it neither closes nor opens, and keeps its `id`, so what it holds is updated, not made again.
  - The rules are `utils/listPresence.js` (pure; `scripts/check-friends.mjs`).
- Presence props: `{ as = 'div', phase = 'in', onDone, className, children }`. The row is a one-track grid only while it moves (its track goes between `1fr` and `0fr`, so nothing is measured); at rest it is whatever its list made it. A list that spaces its rows with `gap` sets `--presence-gap` to that gap on itself, so the gap closes with the row.
- Accessibility: a row that is leaving is `inert`. If focus was in it, or on a control of its that went with what it showed, focus goes to the first link or button of the row after it (else the one before), without scrolling.

#### Swatches (`Swatches.jsx`)
The tracker colour picker: seven 44px circles. Artboards: D8, DD4.
- Props: `{ value, onChange(id), label = 'Colour', labelledBy, options = LABEL_IDS, names = {}, surface = 'page', spread = true, more, className }`; re-exports `LABEL_IDS`, `LABEL_NAMES` from `labels.js`
  - `more = { color, selected, label = 'Any colour', onOpen }` adds a last circle ringed with the spectrum (`--spectrum`) that opens a colour picker (D-37, not drawn). It shows a plus, or, when `selected` (the colour is none of `options`), `color` as its centre with the selected ring.
  - `surface` (`'page'` · `'canvas'` · `'surface'` · `'sunken'`) sets the gap colour; `spread` spaces them across a phone row and packs them left from 1000px. With `more`, a phone row too narrow for seven 44px circles (under about 320px of row: a 320px phone) shrinks all seven together, so the last never sits on the sixth.
- States: selected (`--l-ring-shadow`, a 3px gap in the surface colour, a 2px ink ring); a focused selected swatch moves its focus ring out to 7px.
- Accessibility: a `radiogroup` with roving tabindex; each circle is named ("Brick") with a tooltip. `more` is a button beside the group, not a radio (arrowing onto it would open a sheet), named by its `label` ("Any colour", or the screen's "Any colour, #C2267A chosen").

#### ColorField (`ColorField.jsx`)
Any colour: a field of one hue's shades over a hue slider. Not drawn (D-37).
- Props: `{ hue = 0, saturation = 0, brightness = 0, color, onChange({ h, s, v }), shadeLabel = 'Shade', hueLabel = 'Hue', className }`; hue 0 to 360, saturation and brightness 0 to 1 (HSV), `color` the hex they make, painted inside the thumb (`utils/customColor.js#hexToHsv`, `hsvToHex` convert). Controlled. Pair it with a hex field, the way in that needs neither control.
- The field is paler to the left and darker to the foot (`--shade-fall` over white to the hue); a press or a drag anywhere on it moves the thumb. The hue is a native range on `--spectrum-track`.
- The only inline styles are computed: the thumb's place, and the hue and the colour as custom properties.
- Accessibility: the thumb is a `slider` named by `shadeLabel`, saying "Saturation 80%, brightness 76%": the arrows move a step, Shift ten, Home and End the palest and the fullest, Page Up and Page Down the lightest and the darkest. The hue is named by `hueLabel` and says its degrees.

#### Emoji (`Emoji.jsx`)
An emoji drawn as a picture at a size, in the platform's emoji face (`--font-emoji`). D-37.
- Props: `{ children, size = 20, spoken = false, changes = false, className }`; `size` is the font size in px (a custom property, the one inline style); the box is square, 1.2 times the size, since an emoji's width differs by device.
- Accessibility: `aria-hidden` (the row, heading or button around it carries the words) unless `spoken`, for a picker's cell whose button has no other words.
- `changes` is for one that may become another while it is looked at (New tracker's, as the name is typed; D-77): the new one grows in as the old fades (`--dur-card`), never on the first draw; under reduced motion it only fades. Leave it off in a list, where a row drawn again isn't a change.

#### ChipToggle, ChipToggleGroup (`ChipToggle.jsx`)
Multi-select idea chips. Artboard: D0a; the second line is D-60's, with no artboard.
- Props: `ChipToggle: forwardRef({ pressed = false, onChange(next), onClick, sub, note, className, children, type = 'button', ...rest })`; `ChipToggleGroup({ options: [{ value, label, sub?, note?, disabled? }], value: any[], onChange(array), label, labelledBy, className })`. `sub` is a second line under the label saying what the chip stands for ("8 a day", "counts itself"); `note` is smaller words after the label on its own line.
- States: off, pressed (2px ink ring, 800 weight and a check, never colour alone), disabled. With `sub` the chip is two lines, 48px high; one in the same row without it is as tall.
- Accessibility: buttons with `aria-pressed` in a labelled `role="group"`; Tab moves between them.

#### Select (`Select.jsx`)
One choice from a short list, showing its value and a chevron. Artboards: D0b (each row's visibility), D4 "Grouped by check-in", D5 "This week", DD3 "Group by Check-in", "Show This week".
- Props: `forwardRef({ value, onChange(value), options: [{ value, label, disabled? }], label, lead, placeholder, look = 'sunken', size = 'md', disabled, ...select })`
  - `placeholder` ("Choose"): what the face reads while `value` is none of the options. It can't be chosen, and it goes once something is.
  - `look`: `'sunken'` (D0b: a 40px `--sunken` face, 12px radius, 14/700) · `'outline'` (DD3: `--surface` with the Button's outline, 1.5px of `--line-field`, and a `--dim` `lead` word) · `'bare'` (D4, D5: words and a chevron, 14/800) · `'field'` (among text fields, D8's anatomy: full width, 52px, `--r-field`, the 3:1 `--line-field` outline, 16/600, the 2px ink ring while focused; label it with a `FieldLabel htmlFor` its `id`); `size`: `'md'` 14px · `'sm'` 13px.
- Accessibility: a native `<select>` laid invisibly over the drawn face, so the platform supplies the picker (a sheet on a phone), the keys and the semantics; named by `label` or `aria-labelledby` (one is required: it logs an error without both; keep the visible `lead` inside it). The target is 44px; the focus ring is drawn on the face.

#### ChipRadio, ChipRadioGroup (`ChipRadio.jsx`)
A single choice as separate chips with a check badge. Artboard: D4b's day chips.
- Props: `ChipRadioGroup({ legend, hideLegend = false, value, onChange(value), options: [{ value, label, disabled? }], name, wrap = true, className, children })`; `ChipRadio: forwardRef({ label, checked, onChange, name, value, disabled, className, children, ...input })`
- States: 44px on `--chip-fill` (sunken in light, lifted in dark), 15/700; chosen: 800, a 2px ink ring and a 16px ink disc with a check; disabled.
- Accessibility: native radios inside labels in a fieldset with a legend: one Tab stop, the arrows choose. The ring goes round the chip (`:has(input:focus-visible)`).

#### DayPicker (`DayPicker.jsx`)
Which day an entry is for, outside a check-in (spec 6 "Log something", D4b).
- Props: `{ day = 'today', onDay(day), date = '', onDate(iso), min, max, legend = 'Day', labels: { today, yesterday, pick, field }, dateHint, className }`; `day` is `'today'`, `'yesterday'` or `'pick'`.
- Behaviour: three chip radios; "Pick a day" adds a native date `Field` ("Which day") under them. The caller turns the choice into a date.

#### Stepper (`Stepper.jsx`)
A compact amount inside a form, "− 20 km +". Artboard: D9's goal card.
- Props: `forwardRef({ value = 0, onChange(n), step = 1, decimals, min = 0, max, unit, label, lessLabel, moreLabel, format, surface = 'sunken', className })`; `surface`: `'sunken'` (white 48px nudges with a field outline, inside a sunken card) · `'page'` (`--fill` nudges).
  - `decimals` (default: the step's own places) is how many places the value keeps and reads at. Given, a typed or nudged value rounds to those places and never to the step: a measured km goal steps by 0.1 and keeps 2 places, so a typed 5.23 stays 5.23, and a cm goal steps by 0.5 and keeps a typed 82.3. The nudges' names keep the step's places ("0.1 km less"); `aria-valuenow` is the display number.
- Accessibility: the 44px figure is a text field with `role="spinbutton"`, `aria-valuenow`, min, max and "20 km" as its value text; arrows, Page Up and Down (ten steps), Home and End; typing commits on Enter or blur, Esc reverts. A decimal `step` (0.5) allows decimals. A grouped `format` ("1,250") shows at rest; while the field has focus it holds the plain figure (`plainFigure`, "1250"), so it can be edited in any language. At a limit a nudge keeps focus and says `aria-disabled`.

#### StarRating, starText (`StarRating.jsx`)
Five stars in halves, as Bookhive and Popfeed keep a rating (1 to 10). Not drawn; spec 6 "Books and films" (D-31).
- Props: `forwardRef({ value = null, onChange(n | null), label = 'Stars', labelledBy, describedBy, size = 'md', readOnly = false, color, disabled, className })`; `starText(v)` gives the words ("4½ stars", "½ star", "No stars").
  - `size`: `'md'` (each star a 44px target, a form's) · `'sm'` (16px, a row's figure; use with `readOnly`). `color` sets `data-label`, else the stars take the label from an ancestor.
- States: filled in the label's `--l-mark`, empty stars outlined in `--line-field` (3:1), a pointer's hover previews; disabled.
- Accessibility: one `role="slider"` (0 to 10, `aria-valuetext` from `starText`), one Tab stop: arrows a half star, Page Up and Down a whole one, Home ½, End 5, the digits 1 to 5 that many stars, Delete, Backspace or 0 none. A press on a star's left half gives the half, its right half the whole star, and pressing the value it shows takes it away. `readOnly` is an `img` named by its words.

### Fields

#### Field, FieldLabel, FieldMessages, AlertIcon, useFieldIds (`Field.jsx`)
A label above a 52px input. Artboards: D4b, D8, DD4 (outline per spec 10.1). The label, the hint and the error start 6px in (D8 drew 4): the edge a section's heading and a row's text start on, so a form's words have one left edge (spec §10.66).
- Props: `Field: forwardRef({ label, note, hideLabel = false, hint, error, unit, type = 'text', status, leading, trailing, active = false, id, className, disabled, readOnly, 'aria-describedby', ...input })`; `FieldLabel({ id, htmlFor, note, as, className, children })` (the same label for a non-text control: give the control `labelledBy={id}`); `FieldMessages({ hint, hintId, error, errorId, marked = false })`; `AlertIcon({ size = 16 })`; `useFieldIds({ id, hint, error, unit })`
  - `type = 'number'` renders a text input with `inputMode="decimal"`; the caller reads the string with `utils/scale.js#typedNumber`, given `format.js#viewerLocale()` and the places the value keeps: it takes a decimal comma, and thousands grouped as the viewer's language groups them (its comment has the whole rule). Never read one with `Number()`.
  - `status`: a value checked as it is typed (New group's address, D-83): `'checking'` (a turning arc) · `'yes'` (a filled ink disc with a check; `hint` goes bold ink) · `'no'` (a ringed cross; the words go in `error`, with no icon of their own) · `null` for nothing to say yet. Leave it out for a field nobody checks.
- States: rest (1px `--line-field`, 3:1), focused or `active` (2px ink inset ring), error, read-only (sunken, quiet outline), disabled.
- Accessibility: `aria-describedby` joins the unit, error and hint; with a `status`, a yes or a no is also announced as it comes (the mark itself is hidden); an error sets `aria-invalid` and is ink text with an icon, never red. A press on the unit or padding focuses the input. The ref is the input.

#### TextArea (`TextArea.jsx`)
A Field for more than a line. Spec 10.3 (the note card), D4b.
- Props: `forwardRef({ label, note, hideLabel = false, hint, error, rows = 3, maxLength, showCount = false, active = false, id, className, disabled, readOnly, value, defaultValue, onChange, 'aria-describedby', ...input })`; also exports `CharCount({ id, length, max, always, className })` and `countShows(length, max, always)`, the one character counter (NoteInput uses it).
- Accessibility: as Field. With `maxLength` the count ("40 characters left") appears in the last 20% and is announced politely there; `showCount` keeps it visible. It counts a controlled `value` or what is typed into an uncontrolled one (`defaultValue`).

#### SearchField (`SearchField.jsx`)
A search box with its icon and an optional key hint. Artboards: D7, DD3, DD5.
- Props: `forwardRef({ label = 'Search', size = 'md', kbd, onClear, value, className, placeholder, ...input })`; `size`: `'md'` 52 · `'sm'` 44
- States: the `kbd` hint hides on focus, with a value (controlled or not) and on touch; with `onClear` and a value, a 44px Clear search button appears. `'sm'` is typed at 15px with a mouse and 16px on touch, so a phone doesn't zoom the page when it takes focus (spec §8).
- Accessibility: `type="search"`, named by `label` (never the placeholder); Clear keeps focus in the field. The `/` shortcut belongs to the screen's keyboard layer.

### Lists, headers and states

#### Avatar, AvatarStack, initialsOf (`Avatar.jsx`)
Initials on `--avatar` in `--ink-2`, never coloured. Artboards: D1, D11, D13, D15, D16.
- Props: `Avatar({ name, initials, size = 40, src, label, tone = 'neutral', className, style })` (`size`: 32 · 36 · 40 · 44 (DD5's feed) · 60 · 76; any other size warns in dev and draws at 40; `tone = 'ink'` is your own row, D13); `AvatarStack({ names: string[], srcs: string[] = [], size = 32, max = 3, className })` (`srcs` their pictures, in `names`' order, '' for none: Friends' row of the people you follow on Bluesky, D-56); `initialsOf(name)`
- States: initials, image (falls back to initials on error, tracked per `src`; up to 44 a Bluesky avatar is asked for at 128 px first, larger at 128 px last, `utils/bskyPictures.js#smallFace`).
- Accessibility: `aria-hidden` unless `label` is given (then `role="img"`); leave it out when the name is printed beside it. In a stack earlier faces sit on top so their initials stay whole.

#### Chip (`Chip.jsx`)
A display chip, not a control. Artboards: D1, D2, D8, D10, D11, D15.
- Props: `forwardRef({ tone = 'tint', color, size = 'md', dot, icon, as = 'span', onRemove, removeLabel, removeRef, removeDisabled = false, outline = false, className, children, ...rest })`
  - `tone`: `'tint'` (D11's logged chips) · `'dark'` (the queue chip on the check-in, with an `--l-dot` dot) · `'neutral'` (D15 level chip) · `'badge'` (D10 "Default") · `'on-solid'` (the pill on a card); `size`: `'md'` 32 · `'sm'` 28 · `'lg'` 44; `as = 'li'` when chips are a list.
- Accessibility: `onRemove` makes D8's editable chip with a 44px remove button named "Remove <text>" (or `removeLabel`). The removed chip takes its focused button with it: move focus to the next chip's remove button (`removeRef`) or to Add. `removeDisabled` keeps an editable chip in place with its remove button `aria-disabled` and presses ignored, so nothing moves while a form is busy (the composer while it posts).

#### ListRow, List, RowIcon (`ListRow.jsx`)
A row in a list, 50 to 64px. Artboards: D1, D12, D16, DD3.
- Props: `ListRow: forwardRef({ title, subtitle, value, leading, trailing, chevron, href, linkAs, onClick, size = 'auto', current = false, variant = 'plain', density = 'default', as = 'li', className, titleId, ...rest })`; `List({ label, labelledBy, plain = false, className, children })`; `RowIcon({ icon, color, size = 40, tone = 'tint', className })`
  - `size`: `'auto'` (64 with a subtitle, else 50) · `'sm'` 50 · `'md'` 56 · `'lg'` 64; `variant = 'card'` is the outlined card link, a way to somewhere else (D1, D16), and `variant = 'filled'` the same row on `--sunken` with its hairline (`--sunken-ring`), a reading of your own that also opens (You's badges; spec §5 "Cards"); a `<strong>` in `value` is ink 800 ("3rd of 6").
  - `density = 'tracker'` draws the row to `TrackerRow`'s measure (58px, 7px 6px, the name at its weight with or without a subtitle), for a row among TrackerRows (an area's challenges); lead it with `RowIcon size={36}`, TrackerRow's tile. `RowIcon`'s sizes are 32, 36 and 40. `RowIcon`'s `icon` is a node (an `<Emoji>`, a line icon); `tone = 'tint'` is the label's tint, the tile a tracker's emoji sits on (D-37; D1 and D12 drew a line glyph on its solid), `'neutral'` D12's groups.
- States: static, link (`href`), button (`onClick`), hover, `current` (`--fill-on`). A title or subtitle too long for its line wraps inside the text column (`overflow-wrap: anywhere`), never running under the value; a title on two lines breaks into even ones (`text-wrap: balance`), and a subtitle that is a string of parts joined by " · " is laid out by `DotLine`, so its dot never hangs at a line's end; a handle can break before each dot with `<wbr>` (the challenge's Invited rail), the wrap then the fallback for one part too long.
- Accessibility: `List` is a `<ul role="list">`. `trailing` sits outside the link or button (a Follow button). `current` sets `aria-current` (a string value is used as given). Real spaces sit between the title, subtitle and value (the flex boxes draw none), so the row's words read apart. Rules separate rows, none after the last, and give way either side of a lit row (the current one, or the one under the pointer or the focus), so its rounded fill or ring never meets a straight line.

#### DotLine (`DotLine.jsx`)
Words joined by a middle dot ("Every day in October · 13 days left") that wrap between their parts with no dot left at a line's end or start. Not drawn (spec §10.66).
- Props: `{ text, className }`; `hasDots(text)` says whether a node is a string it would lay out. A string with no " · " is returned as it is.
- How: each part is a flex item carrying its dot in a gutter at its left; the row is shifted left by one gutter and clipped, so the dot of a part that starts a line isn't drawn.
- Accessibility: the text in the DOM is the string as given, dots included, so it reads, and is found by a test, as before.

#### Section (`Section.jsx`)
A heading, an optional action and its content. Artboards: D1, D11, D12, D16, DD3, DD5. Inside `[data-sections='quiet']` (the board's inspector, DD3) the title is 14/700 `--dim`, its meta after a dot, 6px over the rows.
- Props: `{ title, headingLevel = 2, meta, action, as = 'section', id, className, headClassName, children, ...rest }`; `action` is a node or `{ label, href, onClick, linkAs }`
- Accessibility: the `<section>` is `aria-labelledby` its heading. The action is a 44px text link whose name gets the title appended ("See all, Groups and challenges"), read from one run of hidden text over the drawn label, unless the label already holds the title ("All settings" under Settings). `as = 'div'` drops the landmark.

#### Disclosure (`Disclosure.jsx`)
A group that folds into one row. Artboard: D4 (a finished check-in on the Trackers list).
- Props: `{ title, meta, icon, headingLevel = 2, open, defaultOpen = false, onToggle(open), controls, className, children }`; `controls` is the id of what the row opens when the caller draws it itself, after controls of its own beside the row (the Metrics editor's Move up and Move down sit between the row and its settings), and the Disclosure still draws its own content box, empty
- States: a 52px `--sunken` row with a 16px radius: the icon, the title at 15/800, the meta at 13/600 `--dim`, a chevron that turns when open (no turn under reduced motion).
- Accessibility: a button inside a heading with `aria-expanded` and `aria-controls`; the content is rendered only while open.

#### PageHeader (`PageHeader.jsx`)
The top of a page and its one `h1`. Artboards: D1, D4, D11, D12, D15, D16, DD3, DD5.
- Props: `{ title, kicker, description, actions, back, backActions, headingLevel = 1, titleId, flush = false, className }`; `back` is `{ label, href, onClick, linkAs, state, plain, link }` or a node, the object drawn as a BackLink with the same props (`state` rides the router link, `plain` drops the hidden "Back to", `link` draws the back slot as a text link with no chevron)
- States: tab page (34px title, 42 from 1000px, `actions` on the right; the title never gives up a whole word to them: where its longest word and the actions can't share the line the actions go under it, wrapping among themselves if they must, and under 360px a title with a `kicker` has the row to itself, the actions up beside the kicker, spec §10.66); sub-page when `back` is set (the back row on top with `backActions`, then a 28px title, 34 on desktop). With `back.link` the link's words start on the title's edge.
- Accessibility: one `h1` per screen; `titleId` lets the page's `main` be labelled by it. On phone it adds its own gutters and the top safe-area inset (plus 8px above a back row, so its ring stays on screen).

#### SolidHero, SolidPanel (`SolidHero.jsx`)
The top of a tracker's or a challenge's page, in its colour. Artboards: D6, D13.
- Props: `SolidHero({ color, back, backActions, eyebrow, eyebrowIcon, icon, title, headingLevel = 1, titleId, description, figureLabel, value, unit, aside, progress: { value, max, mark? }, slots: { days, columns }, note, className })`; `SolidPanel({ as = 'div', className, children, ...rest })`; `back` is PageHeader's (`{ label, href, onClick, linkAs, state, plain, link }` or a node): `back.link` is a text link in the on-solid colour, its words on the title's edge at both sizes
- States: the band is the label's solid with on-solid words (`data-surface="solid"`): the back row and buttons, an eyebrow (D13 "Public challenge · 6 people"), a 44px wash circle with the icon (D6), the title (28/32; 30/36 from 1000px), the figure (56px; 62 from 1000px) with its unit or `aside` words, an on-solid ProgressBar (decorative; `progress.mark` draws its mark, D-30, and `progress.partial` its partial, P10.4) or `slots` (DayBoxes on the solid, decorative: a slot for each time a goal asks for, D-74) and a note. The SolidPanel is a `--page` panel with a 32px top radius that rises over the band; from 1000px the band is a rounded card and the panel does not overlap.
- Accessibility: the title is the page's heading; BackLink names itself "Back to Trackers".

#### BackLink (`BackLink.jsx`)
"‹ Friends", the way up from a sub-page. Artboards: D0b, D12, D13, D15, DD3.
- Props: `forwardRef({ href, linkAs, onClick, plain = false, link = false, state, className, children, ...rest })`; `state` goes to the router link (`linkAs`) only
- States: the chevron and the words; `link` is the back slot holding a way on that isn't back (a shared link opened cold on a phone signed out: "What is Ethogram?" to the landing, P6.19), a text Button at `sm` with no chevron and no "Back to", drawn as the sign-in page's own top link, its words on the title's edge in a sub-page's back row.
- Accessibility: 44px tall; the name is "Back to Friends" (the visible word is part of it, WCAG 2.5.3); `plain` when the words already say Back, and a `link` is named by its words alone. Takes the colour of where it sits (works on a solid header).

#### Empty (`Empty.jsx`)
An empty, error or offline state (spec 10.5, not drawn).
- Props: `{ title, icon, action, tone = 'card', headingLevel = 2, live = false, className, children }`; `tone`: `'card'` (a sunken card) · `'plain'`
- Accessibility: a heading that says what is missing, one `--dim` line, at most one action. Errors are ink with an icon, never red. `live` (a state that replaces content in place) adds a polite status whose hidden copy of the title and line arrives just after it mounts, so it is read once (a live region inserted with its text is often not). A secondary button in the card's action row is drawn as an outline button is (`--surface` with 1.5px of `--line-field`, through the Button's `--fill` and `--fill-ring`): a grey fill on the grey card had an edge too faint to find (spec §10.66). Give it an `icon` (22px, in a circle): every empty state has one.

#### Skeleton, SkeletonText, SkeletonRow, Loading (`Skeleton.jsx`)
Loading blocks (spec 10.5, not drawn).
- Props: `Skeleton({ width, height = 14, radius, circle = false, size, className })`; `SkeletonText({ lines = 2, widths, className })`; `SkeletonRow({ subtitle = true, className })`; `Loading({ label = 'Loading', className, children })`
- States: a colour-mix sweep that works in both themes; still under reduced motion.
- Accessibility: blocks are `aria-hidden`; wrap them in `Loading` (`role="status"` with hidden words that arrive just after it mounts, so a reader hears it once; no `aria-busy`, which makes readers hold the announcement back). Also exports `useLateWords(words, delay)`.

#### PrivacyNote (`PrivacyNote.jsx`)
The one privacy sentence on a screen (spec 2.4, 7). Artboards: D3, D4b, D14 (globe), DD1 (eye-slash).
- Props: `{ kind = 'public', notEncrypted, fold = false, size = 'sm', tone = 'dim', id, as = 'p', className, children }`; `kind`: `'public'` (globe) · `'off-profile'` (eye-slash) · `'space'` (lock, always followed by `notEncrypted`, the one constant the screen passes, decision D-8; warns in dev without it); `size`: `'sm'` 13px · `'md'` 14px; `tone`: `'dim'` · `'ink'` (`--ink-2`).
  - `fold` (a space note only): the words on one line with a chevron, and a press opens `notEncrypted` under them. Only where a screen shows something from a space and offers none (Friends' groups strip, Home's challenge card, the list of private groups; spec §7). Never where a space is chosen, made or written to.
- Accessibility: plain text with a decorative icon; give it an `id` and point the control it is about at it (`aria-describedby`), as the log sheet's note field does. Folded, it is a native `<details>`: its summary is a 44px target with the focus ring, and says expanded or collapsed itself.

### Overlays and feedback

#### Toast, ToastRegion (`Toast.jsx`)
One toast, drawn (spec 10.5, not drawn). Timing and the queue belong to `state/toastStore.js` (one confirmation at a time: a new toast replaces an earlier one that only confirmed). On a phone it is as wide as its words; one that can be closed has an 18px close button and follows a finger that swipes it away (`app/effects/Toaster.jsx#useSwipeAway`: `data-dragging` while it does, `--away-x` and `--away-y` for where it goes; a touch that went down on its action or its close button is a press for 16px before it is a swipe, `utils/toastSwipe.js`).
- Props: `Toast: forwardRef({ tone = 'default', icon, action, onDismiss, dismissLabel = 'Dismiss', className, children, ...rest })` (`action` is `{ label, onClick }`; the rest, such as `onFocus` and `onPointerEnter`, goes to the toast's root); `ToastRegion({ urgent = false, inline = false, label = 'Messages', className, children })` ("Messages": the bell and the Notifications page already say "Notifications")
- States: default (ink on `--surface`, hairline, dialog shadow), error (a 1.5px ink outline, the alert icon and a hidden "Error:" prefix, never red text). With no `onDismiss` the toast stands for a state and stays (`data-stays`): during a check-in on a phone those come first, and the page under them (the sync line, then the card) moves down by `--toast-hold`, which `app/effects/Toaster.jsx` measures and `app/FocusLayout.module.css` applies; a brief toast lays over the card's head. Elsewhere the page makes room for one (`--toast-room`, measured by the Toaster: the shell's end and scroll padding take it, and a page's own sticky foot grows on a phone by `--toast-foot-room`, which `Toast.module.css` derives from it and `--tabbar-h`).
- Accessibility: the region is a polite live region (assertive with `urgent`). Keep exactly one mounted, even when empty. Unless `inline` it portals into `<body>` with `data-toast-region`, which an open sheet leaves out of its inert sweep. On a phone it sits above the tab bar and the running clock (above whatever `--tabbar-h` says: a page's own foot, a sticky Save), and at the top while a sheet is open, during a check-in and on the landing. On desktop it sits bottom right, narrowed to the band right of the page's main column (`--toast-band`, measured by `app/effects/Toaster.jsx` from a `data-column="main"` column, at least 280px) or beside an open dialog, and top right during a check-in. The Toaster holds a toast's timer while focus or the pointer is inside it (WCAG 2.2.1; `state/toastStore.js#holdToast`, and one with an action lives at least 8s, `ACTION_TTL`), and a toast that goes with focus inside hands it to `<main>` first (an open sheet keeps it).

#### Sheet, ResponsiveSheet, Modal, tabbables (`Sheet.jsx`)
The phone bottom sheet and the modal engine. Artboards: D4b, D14; spec 4.1, 10.4.
- Props: `Modal({ kind = 'sheet', open, onClose, title, description, leading, showClose = true, closeLabel = 'Close', closeDisabled = false, toolbar, note, footer, initialFocus, labelledBy, inline = false, className, children })`; `Sheet(props)` is `kind: 'sheet'`; `ResponsiveSheet(props)` is `kind: 'responsive'` (a sheet under 1000px, a dialog from 1000px, by CSS); `tabbables(root)` lists focusable elements.
- `toolbar` sits between the title and the body and never scrolls (the emoji sheet's search and groups); `note` stays put between the body and the actions (the log sheet's privacy sentence). A form submitted inside a sheet stays in it: the sheet stops the event, which React would otherwise carry through the portal to a form on the page it was opened from.
- An answer that can't be undone (Delete, Discard, Sign out) is a button marked `data-final=""`: a pointer's press on it counts once the sheet has been up for 0.6 s (`utils/readFirst.js`), so the double click that opened the sheet never answers it. A key's press, and Cancel, answer at once. Leave it off what has an Undo.
- The title is `--fs-sheet` (26/30) with or without a `leading` mark (D4b drew 24 beside one; one size, spec §10.66).
- States: closed, rising (`--dur-rise`, solid, on `--ease-settle`; a fade under reduced motion), open, exiting (`--dur-sink`). The body scrolls, fading at its top or foot while more is hidden there (scroll edges, under Shell). One that opens as another exits takes that one's scrim over (`data-handoff` on the two portal hosts), so the page behind keeps one dimness. 32px top radius, grabber, safe-area foot; a plain Sheet is capped at 560px on desktop. `inline` renders a static, non-modal picture for docs and the gallery.
- Under the keyboard (iPhone): iOS never resizes the layout viewport for the keyboard, so a sheet with a focused field ends where the keyboard's cover begins, and from iOS 26 that cover is glass and WebKit clips every fixed layer at that edge while it draws the page on beneath. The page would show under the sheet, undimmed, and nothing fixed can cover it. A bottom sheet (`sheet`, and `responsive` under 1000px) therefore has a fill beside its layer in the portal: `position: absolute`, so page content, kept where the layer ends by `useKeyboardFill.js` (rules in `utils/keyboardFill.js`, asserted by `check-shell`). It carries the scrim's dimness across the page and the sheet's surface under the sheet. It is on from the moment a field that opens the keyboard takes focus in the sheet until the keyboard is down, a screen tall, and past the page's own end (a screen at the most) only once the keyboard is measured up. iOS only (`@supports (-webkit-touch-callout: none)`); a Dialog has none.
- Accessibility: portals to `<body>` over `--scrim`; `role="dialog"`, `aria-modal`, labelled by the title, described by the description. Focus moves to `initialFocus` or the panel (on a touch device always the panel where `initialFocus` is a field that opens the keyboard, which would cover the sheet: `utils/mobileAutofocus.js#sheetFocus`, so a screen passes the ref and needn't ask) and returns to the opener after close (to `<main id="main">` when the opener is gone); a sheet opened from one that is closing returns it to that sheet's opener. `closeDisabled` keeps the close button in place but `aria-disabled` (Esc and the scrim still call `onClose`, so the caller decides). Tab and Shift+Tab are trapped (respecting roving tabindex and one radio per group). A body that scrolls and holds nothing Tab can reach (a list of words, a listbox whose field keeps the focus) gets `tabindex="0"` while that is so, its ring drawn inside it, so the arrow keys scroll it (WCAG 2.1.1, axe's `scrollable-region-focusable`); a body with a control in it never does. Esc (topmost sheet only) and the scrim call `onClose`. Every other body child is `inert`; page scroll is locked.

#### Dialog (`Dialog.jsx`)
The desktop centred dialog with the sheet's anatomy (spec 10.4). Styles live in `Sheet.module.css`.
- Props: `Dialog(props)` is `Modal` with `kind: 'dialog'` (same props as Sheet); re-exports `ResponsiveSheet`.
- States: centred, max 520px (`--dialog-max`), `--r-card-lg` radius, `--shadow-dialog`, no grabber.
- Accessibility: as Sheet. Most screens want `ResponsiveSheet`; use Dialog alone for something that only exists on desktop.

#### Menu (`Menu.jsx`)
A small menu behind a "more" button (report, block, leave). Artboards: D13, D15, DD5 (the open menu is not drawn).
- Props: `{ label, items: [{ label, onSelect?, icon?, disabled?, separated? }], icon, variant = 'bare', align = 'end', placement = 'below', defaultOpen = false, describedBy, className }`; `describedBy` is the id of a line the trigger points at, why what it holds waits (offline, on a private group's page).
- Use it wherever a ⋯ button opens choices, including FeedCard's `more` slot (`more={<Menu … />}`). The popup is as wide as its longest item, 200 to 280px; a longer item wraps (each line 20px, one line still 44px).
- Accessibility: the APG menu button. The trigger has `aria-haspopup="menu"`, `aria-expanded` and `aria-controls`; Enter, Space or ArrowDown opens on the first item, ArrowUp on the last; arrows wrap and skip disabled items; Home, End and letter typeahead; Esc closes and returns focus (and is stopped, so a menu in a sheet closes only itself); Tab and a press outside close. Choosing returns focus to the trigger, then calls `onSelect`.

### Charts

Plain numbers in; colours from the nearest `data-label`. Every chart is
`role="img"` with a text alternative: pass `label`, or one is composed from the
data.

#### DashedOutline (`DashedOutline.jsx`)
The outline of something still to come: today's day box, tonight's bar, a rating not given yet, a ledger cell. Used by MiniBars, MiniLine, DayBoxes and Ledger; import it from the file (it is not in the barrel).
- Props: `{ radius = 0 }`, the parent's corner in px (a circle's: half its side or more). It fills its parent, which is positioned, has no border of its own and sets the line's colour as `--dashes`.
  - An SVG rect, 1.5px, its dashes counted to a whole number round the box (`dashes.js#dashesFor`, pure; `scripts/check-trackers.mjs`), so they are the same in every browser. Never a CSS `dashed` border for this: the browser picks its dash, about 6px at 2px wide, which is four of them round a day box. One `ResizeObserver` sizes them all.
- Accessibility: `aria-hidden`; the chart or the cell says "not yet" in words.

#### MiniBars (`charts/MiniBars.jsx`)
A week of amounts as bars. Artboards: D5, DD3 "Run".
- Props: `{ values: (number|null)[], labels, longLabels, todayIndex, pending = false, max, height = 56, fill = false, tone = 'tint', label, format = (v) => String(v), className }`
  - `tone`: `'tint'` (a tile) · `'solid'` (a card) · `'dark'` (the check-in). An empty day is a 4px soft stub. `pending` draws today's dashed bar (DashedOutline) when today has no value: a number is the amount still to come, `true` is half height.

#### MiniLine (`charts/MiniLine.jsx`)
Ratings or scores as a line with dots. Artboards: D2 context, D5 and DD3 "Mood", DD2 side panel.
- Props: `{ values: (number|null)[], labels, longLabels, todayIndex, min = 1, max = 5, pending = false, baseline, height = 64, tone = 'tint', label, format = (v) => String(v), className }`
  - A `null` breaks the line; `pending` draws today's dashed hollow point (DashedOutline); `baseline` a dashed reference line. SVG line with a non-scaling stroke; HTML dots stay round at any width.

#### DayBoxes (`charts/DayBoxes.jsx`)
A yes/no streak as day boxes. Artboards: D5 "Meditate", DD3 "Stretch".
- Props: `{ days: ('done'|'missed'|'pending'|'future'|'todo')[], columns = 7, size = 'md', tone = 'tint', label, noun, decorative = false, className }`; `decorative` hides it where the words beside it say both figures (the slots of "1 of 4 this month", D-74); the composed text says "5 of 6 days done", or "steps" when any box is `todo` (`noun` overrides)
  - Done is filled with `--l-mark`; missed is a 2px outline mixed from the mark (D5's weight, visible in dark); pending is dashed (DashedOutline); future is a faint outline; `todo` is a soft filled box for project steps (D5 "Kitchen reno") and for a time not done yet (D-74); with `tone: 'solid'` it is as faint as ProgressBar's track there. 14 days wrap to two rows; `size`: `'sm'` 13px · `'md'` 16px.

#### Ring (`charts/Ring.jsx`)
A daily count against its target, "5/8". Artboards: D5, DD3 "Water".
- Props: `{ value = 0, max = 1, size = 84, centre, label, unit, className }`
  - 8px stroke: `--l-soft` track, `--l-mark` arc with a round cap from 12 o'clock. Default label "5 of 8 today". `size` is the most it takes: in a box narrower than that (a half tile on a 320px phone, beside the tile's plus) it is as wide as the box, still round, its figure shrinking with it.

#### TrendLine (`charts/TrendLine.jsx`)
A measurement as one plain line, no dots. Artboard: DD3 "Weight".
- Props: `{ values: (number|null)[], min, max, height = 34, tone = 'tint', label, format = (v) => String(v), className }`
  - `tone`: `'tint'` · `'solid'` (white on a solid) · `'surface'` (`--l-mark` on a page or panel, 3:1 in both themes). Default label "From X to Y".

#### MonthGrid (`charts/MonthGrid.jsx`)
A month as a calendar. Artboards: D6, the DD3 inspector.
- Props: `{ days = 30, startWeekday = 0, done: number[] = [], today = null, weekdays, size = 'md', label, monthName, className }`
  - `startWeekday`: 0 is Monday; `today`: `null` for a month wholly past, 0 for one wholly ahead. Done days are the solid with the ring; past days without an entry are sunken; today has a 2px ink ring (a ring with a gap when done); future days are outlined and faint. `size`: `'md'` 30px · `'sm'` 26px.

#### HBar (`charts/HBar.jsx`)
A distribution in horizontal bars. Artboard: D5 "Reading".
- Props: `{ segments: [{ label, value, display? }], layout = 'stacked', total, tone = 'tint', label, className }`
  - `'stacked'`: one 12px bar split into mark, mid and soft with 2px gaps (`role="img"` listing each share). `'rows'`: a list of real text rows (name, a decorative bar, the value), aligned with subgrid. `tone`: `'tint'` · `'surface'` (tracks on `--fill`, visible in dark, so a zero row still shows its scale).

#### RouteLine (`charts/RouteLine.jsx`)
A workout's route as one line in its label's colour, with no map under it (D-28 decision 3, P8.6; no artboard): no tiles, no streets, no map library, nothing fetched.
- Props: `{ d, start, end, width, height, label, size = 'md', tone = 'surface', align = 'center', color, className }`
  - The geometry is the caller's: `screens/shared/RouteFigure.jsx` decodes the stored polyline and projects it (`utils/route.js#projectRoute`: equirectangular, aspect kept, north up) into a fixed viewBox per size, and passes `d` (the path), `start` and `end` (`{ x, y }`) and the viewBox's `width` and `height`. The drawing keeps its aspect, never squashed; the stroke is non-scaling with round caps and joins.
  - `align`: `'center'` centres the drawing in its box (`preserveAspectRatio="xMidYMid meet"`); `'end'` sits it against the box's right edge (`xMaxYMid meet`; RouteFigure then projects into a viewBox as wide as the drawing), as the check-in summary's thumbnail does.
  - `size`: `'sm'` 64 by 48 (a History row, a sheet's thumbnail) · `'md'` the width by 88px (a tile, a card) · `'lg'` the width by 180px (a tracker's page), set as `--h`, the only inline style. `tone`: `'tint'` (`--l-mark` on a tile's tint) · `'surface'` (the default, `--l-mark` on a page or panel, 3:1 in both themes, as TrendLine's) · `'solid'` (`--l-on-solid` on a solid). `color` is a label id; left out, the line takes the nearest `data-label`.
  - The marks differ by shape, never colour: the start is a ring (the line's colour round a hole of what it sits on: `--l-tint` on a tint, `--page` on a surface, or a frame's own `--route-hole`, as FeedCard's media sets `--surface`), the end a filled dot.
- Accessibility: `role="img"` named by the caller's `label` ("Route of the run on Saturday, 10.2 km", `utils/workout.js#routeLabel`); the SVG is `aria-hidden`. It draws only the line it is given: which route a viewer may see is the caller's (`utils/fieldPrivacy.js`).

#### SeriesChart (`charts/SeriesChart.jsx`)
One series over time with an axis: bars for what adds up, a line for readings (D-51, P26; no artboard: spec 6 "Trends and Insights"). The chart on a tracker's page.
- Props: `{ kind = 'bars', points: [{ key, value, tick?, before? }], axis: { min, max, ticks: [{ value, label }] }, reference, picked = 0, onPick, valueText, label, height = 200, drawKey = '', className }`
  - The geometry and every word are the caller's (`utils/trend.js#trendModel`). `value` is the number the axis draws, null for nothing (no bar, a gap in the line, never a zero); `before` marks a bucket from before the series began; `tick` is the label under the axis where one fits.
  - `reference` is `{ value, label }`, one dashed line across the plot named at its right end ("Goal 20 km", "Limit 3", "Average"): never a second axis.
  - Bars are at most 24px wide with 4px rounded tops, the picked one in `--l-mark` and the rest a step quieter; the line is 2px with 8px dots ringed in the surface under it (`--under`, the page by default: set it to `--surface` inside a Card).
  - Motion: the bars rise from the baseline one after another (`--dur-chart`, `--chart-stagger`) and the line wipes in from the left, once, and again when `drawKey` changes (another range); nothing under reduced motion.
- Accessibility: the plot is one tab stop, `role="slider"` over its points (`aria-valuetext` from `valueText(index)`): Left and Right move the pick, Home and End go to the ends, the pointer picks the column under it and a touch drags across. The screen prints the picked point beside the chart, so no value is behind a hover. Text wears text tokens, never the series colour.

#### MonthHeat (`charts/MonthHeat.jsx`)
A month as a calendar whose days are shaded by how much each held (D-51; no artboard). MonthGrid says which days have an entry; this says how big each was.
- Props: `{ days = 30, startWeekday = 0, shades: number[], steps = 4, today = null, weekdays, picked = null, onPick, dayLabel, label, drawKey = '', className }`
  - `shades[d - 1]` is 0 for a day with nothing, 1 (the faintest) to `steps` (the label's solid; 4 or 5), from `utils/trend.js#monthShades`. One hue, light to dark. The day's number sits over its block, never on it, so it reads at any shade in both themes; today has the ink ring, days to come are outlined.
  - `onPick(day | null)`: the pointer picks the day under it and lets go as it leaves; a tap picks and a second tap lets go. The screen says the picked day in words beside the calendar.
- Accessibility: `role="grid"` with one tab stop (the picked day, else today, else the 1st); arrows move a day or a week, Home and End to the ends of the week; each cell is named by `dayLabel(day)` ("Sunday 11 October: 7.8 km"). The cells fade in once, and again when `drawKey` changes.

#### WeekdayBars (`charts/WeekdayBars.jsx`)
The seven days of the week against each other (D-51; no artboard).
- Props: `{ days: [{ letter, name, value, text, best }], max, label, height = 96, drawKey = '', className }`
  - Each bar carries its own figure over it, so nothing is read off an axis; the day or two that lead (`best`) are drawn in `--l-mark` with their letter in ink, the rest in `--l-mid`. From `utils/trend.js#weekdayModel`, which also gives the caption ("Most on Saturdays · km, the last 3 months").
- Accessibility: `role="img"` named by `label`, every day with its figure. The bars rise once; nothing under reduced motion.

#### SparkPair (`charts/SparkPair.jsx`)
One period's running line over the period before's, on one scale (D-51; no artboard): a row of Insights' What changed.
- Props: `{ now: (number|null)[], before: (number|null)[], lo, hi, height = 28, label, drawKey, className }`
  - Both run along the longer one's days, so a period still under way stops part of the way across, over or under where the last one stood that day. `before` is a 1.5px grey line; `now` is 2px in `--l-mark` and ends in a dot ringed in `--under`.
- Accessibility: with `label` it is `role="img"`; without, decorative (`aria-hidden`), for a row whose words already say the change.

#### WeekGrid (`charts/WeekGrid.jsx`)
Rows down, the days of the week across, each square shaded by a step (D-51; no artboard): Insights' Your week, a group's week on a challenge, and the weeks or months of a challenge won on them (D-67: `weekdays` are then the columns' heads, and `corner`, "Week", says what they number).
- Props: `{ rows: [{ key, name, head?, color, cells: [{ step, text }] }], weekdays, weekdayNames, corner, legend, label, drawKey, className }`
  - `step` is 0 (never) to 4 (nearly always), or null for a day that hasn't come (an outline, no fill). Each row is shaded in its own `color` (a label id or a hex), one hue, light to dark; `legend` names the two ends (`['Rarely', 'Always']`) on a neutral ramp under the grid. `head` is what a row's heading draws (a glyph and the name).
- Accessibility: a real `<table>` with a hidden caption (`label`), the weekday letters as column headers with their names, each row's heading a row header; a cell's words (`text`, "9 of 12 weeks") are hidden text and the square's title.

#### LinesChart (`charts/LinesChart.jsx`)
Several running totals over the same days, one of them yours, against a dashed guide (D-51; no artboard): a challenge's "How it’s going".
- Props: `{ lines: [{ id, you?, values }], slots = 1, count, axis: { max, ticks }, xTicks: [{ slot, label }], guide, picked = 0, onPick, valueText, label, height = 220, drawKey = '', className }`
  - From `utils/challengeLines.js#challengeLines`. `values[i]` is the total after day `i`, drawn at the end of that day's slot; every line starts from nothing at the left edge; `slots` is the whole window and `count` the days drawn so far, so a challenge under way stops part of the way across. `guide` is `{ to }`, a dashed line from nothing to `to` at the right edge (the even pace to a target).
  - Emphasis, not a colour a person: your line is 2.5px in `--l-mark`, everyone else's 1.5px in `--faint`, each ending the picked day in a dot ringed in `--under` (yours 12px, the others 8px). Who is who is said by the caller's readout under the chart, which lists the picked day's figures highest first, the order the dots sit in.
- Accessibility: one tab stop, `role="slider"` over the days (`aria-valuetext` from `valueText(index)`): Left and Right a day, Page Up and Page Down a week, Home and End the ends; the pointer picks the nearest day and a touch drags. The lines wipe in from the left once; nothing under reduced motion.

#### ProgressBar (`ProgressBar.jsx`)
A linear bar toward a goal. Artboards: D6 hero, DD3 inspector, D16 level; the tint tone has none (P8.2).
- Props: `{ value = 0, max = 1, tone = 'label', size = 'md', label, valueText, mark, partial, className }`
  - `partial`: an amount in the bar's own units that is under way and not yet counted, drawn under and past the fill as a lighter stretch (45% of the bar's colour over its track, in every tone), at least 6px past the fill and never past the end: what is read of the books in progress toward a goal that counts finished ones (P10.4, a Books tracker's head and the inspector's figure). Decorative: the note beside the bar says it, and `aria-valuenow` stays `value`.
  - `mark`: a share of the bar (0 to 1) where a 2px tick stands, reaching 4px past both edges and ringed in the surface it sits on, so it reads over the fill and the track: where the pace line toward a goal's date is today (D-30, a tracker's head and the inspector's figure). Decorative: the note beside the bar says the pace.
  - `tone`: `'label'` (the solid on its tint, with the ring) · `'ink'` (the level bar) · `'on-solid'` (white on a solid hero) · `'tint'` (a bar on a Tile, whose background is the tint the `'label'` track would vanish into: `--l-mark` on `--l-soft`, no ring; a metric's target on a tracker's page); `size`: `'md'` 10px · `'sm'` 8px.
- Accessibility: with `label` it is `role="progressbar"` with `aria-valuenow` and `valueText`; without, `aria-hidden` (when the figures are printed beside it).

### Trackers and data

#### Tile, TileSession, TileQuote (`Tile.jsx`)
A board tile on the label's tint, drawn to fit what it tracks. Artboards: D5, DD3, D15.
- Props: `Tile({ as = 'div', color, icon, mark, control, badge, title, titleSize = 'md', offProfile = false, offProfileText = ', off your profile', meta, value, unit, valueSize = 'md', note, children, caption, byline, action, href, linkAs, onSelect, linkLabel, pressed, selected = false, size = 'md', span = 1, layout = 'column', className, ...rest })`; `TileSession({ when, rows })` (the last workout); `TileQuote({ text, when })` (the last note)
  - `children` is the one chart (MiniBars, Ring, DayBoxes, MiniLine, TrendLine, HBar, RouteLine on `tone="tint"`, TileSession, TileQuote); `action` is `{ label, icon?, text?, onClick, pressed?, disabled?, busy? }`, one 44px round button; `valueSize`: `'xl'` 44 (D5's wide Run) · `'lg'` 38 (D5's streak) · `'md'` 34 · `'sm'` 28; `size`: `'md'` (150 under 1000px as D5, 140 from 1000px as DD3) · `'lg'` 164 · `'auto'`; `span = 2` takes two grid columns (use a Board); `layout = 'row'` is a wide tile (D5 "Run"). Under 1000px tiles take D5's 26px radius and a half tile's 14px 16px padding. The unit is `--l-ink-deep` ("/ 20 km").
- A name at `titleSize="md"` is 15px on 17px lines, closer than a row's 20, so one of two lines reads as one name; the head's padding gives the difference back, so a name of one line sits where a row's would.
- `badge` is a 14px icon in a 26px ink disc over the tile's top right corner, past its edge, so no word is covered and nothing moves when it comes: a pencil while the board is edited, a check on the picture chosen (D-58). It is `aria-hidden` and takes no press: the tile's own name, or the input it sits under, says it. It is ringed in the ground the tile lies on (the page, from 1000px the canvas); on another ground set `--tile-ground`, as the sheet of pictures does with `--surface`.
- `caption` is the line under the chart, and in `layout = 'row'` the line under the note.
- `mark` is the tracker's emoji leading its name on the board's own tiles (a node, since `ui/` can't draw a tracker: `<TrackerGlyph size={14} />`), held to the name's first line; the meta takes what the name leaves, so its words wrap before the name's do. With `icon` it is left out.
- Someone else's tracker (Discover, a profile's Trackers; `screens/profile/PublicTiles.jsx`): `icon` is the tracker's emoji on a 40px `--surface` chip at the head, the title under it; `control` is one control in the top right corner (a More menu), level with the chip, or with the title's first line when there is no `icon`, its 44px target reaching 14px into the tile's padding so the dots, not the button's box, sit on the content's edge (never put a control in `meta`, which is baseline-aligned text); `titleSize = 'lg'` is the name as the tile's heading (19px display, two lines at most; `'md'` is the 15px label over a figure); `byline` is whose it is, held at the foot above the action, so it and the action are level across a row whatever the words above run to.
- States: static, linked or selectable (hover), `selected` (a 2px canvas gap and a 4px ink ring: the tile in the inspector). With `onSelect` and `pressed` (true or false) the tile is a toggle: its button carries `aria-pressed` and keeps one name (`linkLabel`), as the landing's Run and Stretch do; left out, the button is a plain one. Without `href`, `onSelect` or `action` a tile is static, a figure to read with no control in it: a tracker's metric tiles (P8.2, `screens/tracker/MetricTiles.jsx`), each its name, figure, note and, toward an at-least target, a `tone="tint"` ProgressBar as its child. The action: pressed (the solid), held (`disabled`: its words in `--dim`, as Button's secondary) and `busy` (Button's spinner over its words, which keep the button's size).
- Accessibility: with `href` or `onSelect` the title becomes the link or button and its hit area stretches over the tile, so the action stays a separate control. The focus ring is drawn on the tile. `selected` sets `aria-current="true"` on the link. `offProfile` adds an eye-slash with hidden words. A held action is `aria-disabled="true"` and stays focusable; a press still calls `onClick`, so the screen can say why it holds (put the reason in `label` too). A busy one is `aria-busy` and `aria-disabled`, keeps its name, and ignores presses.

#### Ledger (`Ledger.jsx`)
The week as a real table, one row per tracker grouped by check-in. Artboard: DD1 "This week".
- Props: `{ caption, days: [{ short, long?, today? }], summaryLabel = 'This week', groups: [{ id, title, rows: [{ id, name, color, emoji?, offProfile?, href?, cells, summary }] }], footnote, footnoteKind = 'off-profile', minWidth = 620, nameWidth = 132, summaryWidth = 118, words, scrollLabel, linkAs, className }`
  - A row leads with its tracker's `emoji` (its label's dot where none is given).
  - Each cell is a string (the value on the tint) or `{ kind: 'value'|'done'|'note'|'nothing'|'pending'|'partial'|'future', text?, sr? }` (`'future'` is a day still ahead, blank); `words` overrides the hidden words; `footnote` is drawn as a PrivacyNote of `footnoteKind`; `scrollLabel` names the scroller's group while it overflows (default: the caption).
- Accessibility: a `<table>` with a hidden caption and a colgroup; day heads carry hidden long names, today has `aria-current="date"`; each group is a `tbody` headed by a `th scope="rowgroup"`, so "Evening check-in" heads its own rows; row heads are `th scope="row"`. A row name with `href` is a link whose hit area fills DD1's 37px row pitch (Known gaps). Visual-only cells carry hidden text (Nothing, Done, A note, Still to come tonight, ", so far", Not yet). A figure or a name with hidden words after it ("5, so far", "Mood, off your profile") is read from one run of hidden text over the drawn words, which are `aria-hidden`, so no space comes before the comma. On phone the table scrolls inside a positioned scroller (spec 8 pitfall), which becomes `tabIndex=0 role="group"` only while it overflows; each side fades while more of the week is hidden there (scroll edges, under Shell).

#### TrackerRow (`TrackerRow.jsx`)
A tracker with its one-tap action on the right, and its metrics under it. Artboard: D4 (the metric lines have none, P8.2).
- Props: `{ as = 'li', color, icon, name, subtitle, href, linkAs, onOpen, action, details, className, ...rest }`; `action` is `{ label?, text?, icon?, onClick?, href?, pressed?, kind?: 'tint'|'toggle'|'solid', wide? }`; `details` is `{ lines: [{ key, label, text, target? }], more? }`: static lines under the row (a tracker's metrics, D-26 B; `utils/boardTiles.js#metricLines` gives up to three and `more`, "and 2 more"), each its label, its figure and an optional target ("Longest day 12.1 km · at least 10 km"). They sit outside the link and the action, starting under the name, laid out by `data-details` on the row (it wraps); left out or with no lines, the row is exactly the one-line row.
- States: tint action, toggle (the tint with its check, as every other action; pressed fills it with the tracker's solid, as a Tile's pressed action), solid (Stop while a clock runs); `wide` is 76px for a word with an icon. Screens build `action` once for Home and Trackers with `screens/shared/rowAction.jsx`.
- Accessibility: 58px row (more when the name or subtitle wraps: two lines each, then an ellipsis, so 320px keeps the reading, and more again with `details`); the open target (icon, name, subtitle) is a link or button separate from the 64 by 44 action; the `details` lines are a plain list with no focus stop of their own; a pointer's tap on them is the open target's click (its modifier keys kept, not when it ends a text selection), so the whole row opens the tracker while the keyboard and the accessibility tree see one stop; a toggle is `aria-pressed` under one name ("Stretch done today"); `label` names an icon-only action. An action whose `href` is the row's own (a project's "Open") is out of the tab order and the accessibility tree, so the page is one stop.

### Friends and You

#### FeedCard, FeedLike, FeedReplies (`FeedCard.jsx`)
A friend's check-in in the feed. Artboards: D11, DD5.
- Props: `FeedCard({ name, badge, initials, avatarSrc, nameHref, linkAs, onName, meta, items: [{ id, text, color, onClick? }], notes: [{ id, tracker, color, text, opens? }], notePrefix = 'On', media, mediaOpens, likes, replies, more, children, layout = 'phone', headingLevel = 3, className })`; `media` is a node drawn after the notes and before the actions (a public route, `screens/shared/RouteFigure`, P8.6; its start ring holed in the card's surface), and a card without it is as before; `likes` is `{ count, pressed, onToggle }`, `replies` is `{ count, onClick, href?, expanded?, controls? }` (with `href` a link to the thread's page through `linkAs`, its `onClick` still run) (a `count` of null prints no figure, for a count the app can't know yet, and the button is named "Like" or "Replies"); either may be `{ count, readOnly: true }` instead, the figure alone and not a button, for someone who can't respond (signed out, P6.19): the outline heart or the bubble and the count, read "4 likes", "2 replies", and nothing at all while `count` is null; `more` is a node, normally `<Menu label="More: mute or report" items={…} />` (which owns its button and popup), or `{ label, onClick }` for a plain button that opens something else (it claims no popup). `FeedReplies({ id, replies: [{ id, name, initials?, avatarSrc?, text, badge?, more? }], value = '', onChange, onSend, replyTo, fieldLabel, sendLabel = 'Reply', note = 'Replies are public, like the check-in.', readOnly = false })` (`fieldLabel` names the field outright when it isn't a reply, "Add a note"; a reply's `more` is a node at its end, normally a `<Menu>` to report or block its author; `readOnly` draws the replies alone, without the field or the line)
  - `layout`: `'phone'` (an outlined card) · `'desktop'` (a surface, 44px avatar, the thread inline).
  - States: the actions row draws only when it holds something; a read-only figure has the button's look at rest in the same 44px row, with no hover, so a card keeps its shape; `children` that render nothing draw no rule above them.
  - An item with `onClick` is a button that opens a dialog (`aria-haspopup`): the same 32px chip in a 44px target, its ring round the chip. A note's `opens` and `mediaOpens` name the item they say more of: a press there focuses that chip and presses it, so what it opens hands focus back to the chip; text being selected is left alone. They are a bigger place to hit, never the only one, so a keyboard and a reader have the chip.
  - `FeedLike({ count, pressed, onToggle, readOnly })`: the card's like alone, for a sheet that one of its chips opens.
  - `badge` (and a reply's `badge`): a node after the name, in the heading but outside the link: the supporter badge (`screens/you/SupporterBadge`).
- Accessibility: an `article` labelled by the name heading. With `nameHref` the name is a link, with only `onName` a button; its hit area covers the avatar and the words (44px or more), and its focus ring is drawn round that area (round the name alone it cut into the meta line). Logged items are a list of tint chips; each note is attached to its tracker ("On Run", ended by a real space, so a reader hears "On Run Canal loop", not "RunCanal"). Like is `aria-pressed` and named "Like, 3 likes" (a brick heart when pressed); a read-only figure is text, not a target, read by its hidden words ("4 likes"); replies is named "Replies, 1" with `aria-expanded` and `aria-controls` when the thread is inline, and is a link when it opens the thread's own page. No scores on people. `FeedReplies` is a form with a labelled field ("Reply to Mira") and the one privacy sentence; the field is 15px with a mouse and 16px on touch, so a phone doesn't zoom the page when it takes focus (spec §8).

#### Standings (`Standings.jsx`)
A challenge's ranking. Artboards: D13; compact in the DD1 rail.
- Props: `{ rows: [{ id, rank, name, initials?, avatarSrc?, value, fraction, you?, href?, note? }], color, youLabel = 'You', unit, compact = false, linkAs, ariaLabel, className }`
  - `fraction` (0 to 1) is the bar's length (the leader is 1); `color` is the challenge's label id; `compact` drops avatars and bars (40px rows; 44 for a row with a link). `note` is a short line under a row's figure, where it stands against the pace ("3.1 km ahead", "7.2 km behind"; D-51, `utils/challengeLines.js#paceStandings`): 12px in `--dim`, `--l-ink` on your row, read after the value; a list without notes is as before.
- Accessibility: an `ol` of 56px rows with hidden "Rank"; a face each (`avatarSrc`, or initials); your row is on the tint with an ink "You" avatar, the solid bar and `aria-current="true"`; `unit` is read after each value. A row with `href` is a link whose hit area is the whole row, and its focus ring is drawn round the row (the name's ellipsis never clips it). Copy around it names ranks, not people.

#### LevelCard (`LevelCard.jsx`)
Your level on You's Badges. Artboard: D16. Titles come from `utils/leveling.js`; the screen passes them in.
- Props: `{ level, title, xpToNext, nextLevel, progress = 0, note, href, linkAs, onOpen, label, className }`; `xpToNext` as a number is printed in the locale's digits ("1,140"), a string as given
- States: static (a plain box, its words read as they are, not a landmark); with `href` a link, with only `onOpen` a button, either with a chevron, to achievements.
- Accessibility: the ink ProgressBar is decorative (the figures are printed, the XP in the locale's digits); the link's or button's default name is the card's words in order, "Level 9, Committed. 340 XP to 10.", with real spaces between the level, the XP and the note (WCAG 2.5.3), and the link's name includes the note.

### The check-in

#### Progress (`Progress.jsx`)
Segmented progress through a check-in or a flow. Artboards: D2, D2b, DD2; D8 for a light flow.
- Props: `{ total = 1, current = 1, states, color, surface = 'checkin', layout = 'phone', ariaLabel = 'Check-in progress', valueText, showCount = false, countText, className }`
  - `color` is the current card's label id; `states`: one `'done'|'todo'` per segment (a card saved for later stays todo); `surface = 'light'` uses ink and `--icon-dim`; `layout`: `'phone'` 5px · `'desktop'` 6px.
- Accessibility: `role="progressbar"` with min 1, max `total`, now `current` and `aria-valuetext` ("Question 3 of 6"; pass "Step 2 of 4" in a flow). The printed count is `aria-hidden`.

#### CheckinHero, CheckinCatchUp (`CheckinHero.jsx`)
The next check-in on Home, the one dark thing on the page. Artboards: D1, D1b, DD1; other states from spec 5.
- Props: `CheckinHero({ name, state = 'due', remaining = 0, done = 0, total = 0, nextTime, headline, line, streak, streakHref, onStreak, queue: [{ id, name, color, emoji? }], queueLabel = 'In the order it will ask', startLabel, onStart, startHref, startKey, linkAs, layout = 'phone', headingLevel = 2, className })`; `CheckinCatchUp({ color, title = 'One left from last night', text, answerLabel = 'Answer it now', letGoLabel = 'Let it go', onAnswer, answerHref, onLetGo, linkAs, headingLevel = 2, className })`
  - `state`: `'due'` ("6 to go") · `'upcoming'` ("Next at 20:30") · `'waiting'` ("One is waiting") · `'partial'` ("2 of 3 today") · `'catchup'` ("One left from last night"), each with a default Start label. `layout = 'desktop'` (DD1) puts the number and Start side by side with the "or press Space" hint; its number steps down to the phone size when the hero is narrower than 520px (a container query). When Start no longer fits beside the words (a long headline such as "One is waiting" or "One left from last night", a hero narrower than a desktop main column), it wraps onto its own row at the full width, as the phone's Start is, with the hint centred under it; the time line never leaves one word on its last line.
  - The caller writes `line`; copy for times and random schedules mentions a reminder only when this device has one on for that check-in (spec 10.10; Home's `utils/homeModel.js#remindsHere`).
- In dark the hero is a raised grey among dark cards, so it also wears an edge (`--checkin-ring`: none in light, 1.5px of `--line-field` in dark, spec §10.66).
- Accessibility: `data-surface="dark"` on `--checkin`; the name is a heading; the streak link has a 44px hit area (13px above and below its 18px line); the queue is an `ol` of 32px chips, each leading with its tracker's `emoji` (its `--l-dot` dot where none is given); Start is the 60px white `--checkin-on` button. `CheckinCatchUp` is D1b's tinted card.

#### CheckinCard (`CheckinCard.jsx`)
One card of a check-in. Artboards: D2, D2b, D2c, DD2; spec 10.3 for the undrawn kinds.
- Props: `forwardRef({ as = 'section', color, icon, name, offProfile = false, offProfileLabel = 'Off your profile', inSpace = false, meta, question, position, hint, headingLevel = 1, context, children, onBack, backLabel = 'Back', backDisabled = false, onNote, noteLabel = 'Add a note', no, onLater, laterLabel = 'Later', keys = false, peekColor, layout = 'phone', enter, questionRef, className })`
  - `children` is the input, or a function receiving `{ questionId, hintId }` for `aria-labelledby` and `aria-describedby`; `no` is `{ label: 'No run today', onClick }`, the real no; `context` is centred in the free space above the input; `peekColor` draws the next card peeking 16px behind (phone); `enter`: `'forward'` or `'back'` slides in over `--dur-card` (a fade under reduced motion); `keys` shows ←, N and L hints on desktop.
- Accessibility: the label solid with `data-surface="solid"`, a 36px radius and `--shadow-card`; the question is the screen's `h1`, with tabIndex -1 so the screen can move focus to it when the card changes (`questionRef`, or the ref's `[data-question]`), described by `position`'s hidden words ("Question 3 of 6"; the bar's count is `aria-hidden`); the ref is the card. The foot's buttons are at least 44 by 44. Swapping cards by key and the exit animation belong to the screen; the shortcut layer belongs to `app/keyboard.js`.

#### RatingInput (`RatingInput.jsx`)
Five answers, 1 to 5 left to right, each with its word. Artboards: D2, DD2.
- Props: `forwardRef({ options = DEFAULT_RATING, value = null, onChange(v), labelledBy, describedBy, label, surface = 'card', layout = 'phone', digitKeys = true, className })`; also exports `DEFAULT_RATING` (Awful, Low, Okay, Good, Great)
- States: unselected (`--l-glass` on a card, the tint on a page), logged (white with `--l-on-white`; the solid on a page), under focus but not logged (`data-cursor`: a light wash beside the ring). 132px tall on a card, 96 on a page. The desktop layout takes the phone's metrics in a column narrower than 360px.
- Accessibility: a `radiogroup` of `role="radio"` buttons with one Tab stop. `aria-checked` is only ever the logged answer. Arrows, Home and End move focus and the tab stop without logging; Space, Enter, a click or a digit (while focus is in the group) logs. Each radio is named "4, Good". The ref is the radio with the tab stop.

#### AmountInput (`AmountInput.jsx`)
One big value you drag or type, with nudges and quick picks. Artboards: D2b (card), D4b (page).
- Props: `forwardRef({ value, onChange(n), step = 1, decimals, min = 0, max, unit, label, picks = [], picksLabel = 'Quick picks', onLog, logLabel, showLog = true, hint, hintId, lessLabel, moreLabel, surface = 'card', color, format, dragPx = 8, className })`
  - `decimals` (default: the step's own places) is how many places the value keeps and reads at, in the default `format` and when a typed or nudged value is rounded. Given, a typed, nudged or picked value is never snapped to the step: a measured km amount steps by 0.1 but keeps 2 places, so 5.23 stays 5.23 and a 5.87 km "reaches" pick stays 5.87. The nudges' names keep the step's places ("0.1 km less"); `aria-valuenow`, min and max are display numbers.
  - `picks` feed a `PickGroup` (one can read "reaches 20"); the Log button defaults to "Log 5.9 km" (white on a card, the solid on a page); `showLog = false` leaves it to a sheet's foot (D4b); `color` paints the picks and Log on a page (a card gives its own).
- Accessibility: the number is a `role="slider"` with `aria-valuenow` and `aria-valuetext` ("5.9 km"). Drag sideways (one step per `dragPx`), arrows (one step), Page Up and Down (ten), Home and End. A tap, Enter or a digit swaps in a real `input type="text"` with `inputMode="decimal"`, or `"numeric"` where the value keeps no places (focused inside the tap so a phone opens its keyboard; it carries `data-tap-focus`, so `utils/mobileAutofocus.js` leaves it focused on a touch device). A tap or Enter selects the current value, so typing replaces it; a digit starts the new value with that digit and the caret after it ("5", ".9" is 5.9). Enter or blur commits, rounded to the step, or to `decimals` when that is given (never to the step then: a cm amount steps by 0.5 and keeps a typed 82.3); Esc reverts and returns focus to the slider. Nudges are 56px on a card, 52 on a page; at a limit they keep focus and say `aria-disabled`. The ref is the slider, or the field while it is open.

#### RepeatForm (`RepeatForm.jsx`)
The fast path for a workout card: "Same as Thursday?". Artboard: D2c.
- Props: `{ title, rows: [{ name, detail, id? }], onRepeat, repeatLabel = 'Log the same again', onEdit, editLabel = 'Change it first', surface = 'card', headingLevel = 2, className }`
- Accessibility: the title is an `h2` inside the card (the question is the `h1`); a white 56px primary and an `--l-on-solid-line` outline secondary.

#### YesNoInput (`YesNoInput.jsx`)
Two large buttons, Yes and the real no (spec 10.3, not drawn).
- Props: `forwardRef({ value = null, onYes, onNo, yesLabel = 'Yes', noLabel = 'No, not today', labelledBy, label, surface = 'card', layout = 'phone', className })`; the ref is the answer logged, else Yes
- Accessibility: a `role="group"` named by the question; two 132px buttons with a check and a dash; a tap logs; `aria-pressed` shows an answer already logged when you come back.

#### CountInput (`CountInput.jsx`)
The number with minus and plus (spec 10.3, not drawn).
- Props: `forwardRef({ value = 0, onChange(n), min = 0, max, step = 1, unit, target, label, picks = [], picksLabel = 'Quick picks', onLog, logLabel, lessLabel = 'One less', moreLabel = 'One more', surface = 'card', color, className })`
  - `target` prints after the unit ("glasses of 8"); omit `onLog` when a tap on plus is the log; a decimal `step` (0.5) allows decimals. For a compact number in a form use Stepper.
- Accessibility: a text input (`inputMode="numeric"`, or `"decimal"` with a decimal step) with `role="spinbutton"`, `aria-valuenow`, min and max; arrows, Page Up and Down, Home and End step it; typing commits on Enter or blur, Esc reverts. Minus and plus are 56px on a card, 48 on a page (as AmountInput's and Stepper's); at a limit they keep focus and say `aria-disabled`. The ref is the field.

#### NoteInput (`NoteInput.jsx`)
A text area with Log (spec 10.3, not drawn); also the "Add a note" field.
- Props: `forwardRef({ value = '', onChange(s), onLog(s), logLabel = 'Log', allowEmpty = false, label, hideLabel = false, labelledBy, describedBy, placeholder, rows = 4, maxLength, surface = 'card', id, autoFocus, className })`
- States: on a card a dark wash with a 1.5px `--l-on-solid-line` outline (3:1); on a page a surface with `--line-field`. Log is `aria-disabled` while empty unless `allowEmpty` (it keeps focus).
- Accessibility: named by `label` or `labelledBy` (the card's question); Cmd or Ctrl + Enter logs, plain Enter adds a line; the count is TextArea's `CharCount` ("40 characters left", the last 20%), wired to `aria-describedby`. The ref is the textarea, so a screen can focus it after "Add a note" or as a sheet's `initialFocus`.

#### ClockFace, formatElapsed (`ClockFace.jsx`)
A time tracker's clock (spec 10.3, not drawn). The caller ticks `elapsed` and owns the clock.
- Props: `{ running = false, elapsed = 0, line, onStart, onStop, startLabel = 'Start', stopLabel = 'Stop', categories = [], category, onCategory, categoriesLabel = 'Category', timerLabel = 'Time', surface = 'card', className }`; `formatElapsed(seconds)` gives "0:42" or "1:06:12"
- States: stopped (white Start with a play icon), running (a ringed wash Stop with a square, so the two never look alike; categories lock).
- Accessibility: the time is `role="timer"` with `aria-live="off"` and a spoken name ("Reading, 1 hour 6 minutes"); categories are a `PickGroup`.

#### UndoStrip (`UndoStrip.jsx`)
The last answer, still changeable, until the next. Artboards: D2b, DD2.
- Props: `{ text, onUndo, undoLabel = 'Undo', onNote, noteLabel = 'Add a note', layout = 'phone', keys = false, undoKey, className }`; `layout`: `'phone'` (a 48px strip) · `'desktop'` (a 44px pill)
- Accessibility: `data-surface="dark"` on `--checkin-strip`. The `role="status"` region wraps only the check and the words and is always mounted, so the buttons are not re-read on each answer. Buttons keep 44px hit areas through pseudo-elements.

#### CheckinQueue (`CheckinQueue.jsx`)
The desktop check-in's left column, the queue in the order it asks. Artboard: DD2 "Tonight".
- Props: `{ title, headingLevel = 2, items: [{ id, name, color, emoji?, state: 'done'|'current'|'todo', reading?, onSelect?, selectLabel? }], nowLabel = 'Now', doneLabel = 'Done', as = 'nav', className }`
- States: 44px rows, 14px radius, 15px words: done (a check, `--checkin-ink-2`, the reading at the right), current (`--checkin-chip`, 800, "Now"), to come (the tracker's `emoji`, or its label's `--l-dot` where none is given; `--checkin-faint`).
- Accessibility: a `nav` labelled by its heading holding an `ol`; the current row has `aria-current="step"`; a done item with `onSelect` is a button named "Water, 8 of 8. Change it"; real spaces sit between a row's words ("Water 8 of 8", "Mood Now"). Lay it out as a 240px column (`flex: 0 1 var(--focus-col-w)`) and hide it under 1000px.

#### CheckinPanel (`CheckinPanel.jsx`)
A context panel in the desktop check-in's right column. Artboard: DD2 "Mood, this week", "Your note yesterday".
- Props: `{ title, headingLevel = 2, text, note, className, children }`; `children` is a chart (`MiniLine tone="dark"`), `text` a 15/21 line, `note` a 13px foot line.
- States: `--checkin-raised` (the one raised grey on the check-in page in both themes), 24px radius, 18px padding, a 13/700 `--checkin-dim` heading.
- Accessibility: a `section` labelled by its heading; stack panels in an `<aside>` named for the tracker ("About Water"), hidden under 1000px.

### Shell

#### TabBar (`shell/TabBar.jsx`)
The phone's bottom bar: four destinations, an icon over a 12px word, and an action in the middle of them (the plus, D-76: no artboard). Artboard: D1.
- Props: `{ items = DESTINATIONS, current, currentSub = false, onNavigate(id, event), linkAs, action, label = 'Main', fixed = false, className }`; items are `[{ id, label, href, icon?, badge?, badgeLabel? }]` (a known id draws its own icon); `action` is `{ label, onClick? }`, drawn as a plus on a 56 by 44px `--ink` shape (`--r-field`) with no word. It opens a sheet, so it is never current. Left out, the four places have the whole bar.
- States: current (the icon and the word together on one `--fill-on` shape, 50px tall and at most 84px wide, the word at 800, a heavier icon stroke; the shape gives 4% under a press), badge (a count on the icon, ringed in the shape's colour), an action with no `onClick` (the app is still loading: drawn quiet, its place kept, so nothing moves when it wakes).
- Accessibility: a labelled `nav` holding a `ul`; the action is a `button` named by its `label` with `aria-haspopup="dialog"`, its target the whole column (`aria-disabled` while it does nothing); `aria-current="page"` on the current link, `"true"` with `currentSub` (one of its sub-pages: Settings under You); a badge adds ", 3 new" to the link's name. 60px and `--tabbar-inset` (`max(8px, safe-bottom)`). `fixed` pins it (the shell does).
- Scroll edges: fixed, it fades the page into its top edge (24px of `--page`, `--fade-edge`; above the running clock by `--clock-h`) while `<main>`'s content runs on under it (`watchContentOver`, measured), unless a page's own `ScrollFoot` is over content, which fades above itself, or keyboard focus is in `<main>`.

#### Sidebar (`shell/Sidebar.jsx`)
The desktop navigation column, 232px with a rule on its right edge. Artboards: DD1, DD3, DD5.
- The head is `BrandMark`, `appName` and, with `stage`, a badge Chip after the name ("Beta"), unless `brand` gives a node of its own.
- Props: `{ as = 'div', brand, appName = 'Ethogram', stage, items = DESTINATIONS, current, currentSub = false, onNavigate, linkAs, navLabel = 'Main', search, newTracker, checkin, invite, support, account, sync, label, className }`; the shell passes `as="aside"` with `label="App"`, so everything in the column sits in a landmark
  - `search`: `{ label = 'Search', onClick, kbd?: string[], keys? }` (D-49): the button under the brand that opens Search and commands, drawn as the field it leads to (`--fill`, 44px, the search icon, the word in `--dim`). `kbd` is the hint's keys (`['⌘', 'K']`), `keys` its `aria-keyshortcuts` (`'Meta+K'`). Left out, nothing is drawn.
  - `newTracker`: `{ label?, href | onClick, kbd = 'N' (null hides) }`; `checkin`: `{ name, text, startLabel?, href | onClick, ariaLabel? }` (pages other than Home); `support`: `{ label = 'Support the app', href | onClick, dialog? }`, a quiet 44px link with the heart over the account (D-47; `dialog` when it opens a sheet: `aria-haspopup`), which the shell passes only to someone who isn't a supporter; `invite`: the same shape, Invite friends with the invite mark, over it (D-78); `account`: `{ name, handle, initials?, avatarSrc?, href | onClick }` or a node; `sync`: a node under the account (spec 10.5).
- States: the check-in button is `--checkin-sidebar`: the dark check-in in light; in dark, where the sidebar is the surface grey, it lifts to the chip grey and its Start becomes the hero's white button, so it stays the sidebar's one strong thing.
- Accessibility: a labelled `nav` of 44px items with `aria-current="page"` (`"true"` with `currentSub`, as TabBar); items take `badge` and `badgeLabel` as TabBar's do (the shell puts You's unread count there); the check-in button is named in the order it reads, "6 to go, Start Evening check-in" (WCAG 2.5.3), with a real space between its two words. The inner column is sticky and paints the surface and the rule, so it is the whole sidebar a page transition holds still; its height is `--sidebar-h` (the viewport by default), and a window too short for the column scrolls it with room for a focus ring at either edge (`scroll-padding-block`).

#### FocusBar (`shell/FocusBar.jsx`)
The top bar of a flow: the way out, progress or a title, the step count. Artboards: D2, DD2 (check-in), D8, DD4 (new tracker).
- Props: `{ as = 'header', surface = 'checkin', layout = 'phone', exit, progress, title, step, context, linkAs, className }`
  - `exit`: `{ label: 'Leave' | 'Cancel', ariaLabel?, onClick?, href?, kbd? }`; `progress`: props for `Progress` (`color`, …; its surface and layout follow the bar's); `surface = 'light'` on desktop is a 64px surface bar with a hairline; `context` is the right side on desktop and truncates rather than overlapping the progress.
- Accessibility: on phone only the 44px X shows, so `ariaLabel` (or `label`) names it ("Leave the check-in. Answers so far are saved"). On desktop the name is the button's words, no `aria-label`: the word, then the rest of `ariaLabel` as hidden text, so it starts with what you see (WCAG 2.5.3); the `kbd` hint is `aria-hidden` (Kbd always is), outside the name, and "Esc" sets `aria-keyshortcuts="Escape"`. An `ariaLabel` that doesn't start with the word keeps the `aria-label`. `step` is `aria-hidden` when the progress already says it.

#### ScrollFoot (`ScrollFoot.jsx`) and scroll edges (`scrollEdges.js`)
Content never stops at a hard cut where it runs on under something (spec 5 "Scroll edges", 10.35; not drawn).
- `ScrollFoot`: a bar stuck to the bottom of the page (a flow's foot, a sticky Save, a tracker's "5 km · Log Run", the public bar). Props: `{ as = 'div', hint = false, className, children, ...rest }`; forwards its ref to the bar. The screen's class places the bar (sticky, bottom 0) and paints its background; the bar must be positioned (sticky is). While the content before it runs on under it (measured from the element laid out before it, its bottom padding not counted), a 32px fade (`--fade-foot`) rises from its top edge in its own background (`background: inherit` under a mask). `hint` (true, or a key such as the flow's step or a page's record that starts it afresh when it changes) adds the arrow: a tab on the bar's top edge in the bar's own background (`--hint-w` by `--hint-h`, 56 by 26px, a `--line` hairline on its top and sides, its target 44px tall through the fade's band and the bar's top padding), so it stays inside the band the fade takes and never sits over a control further up the page. It is shown 500ms after more than 16px is hidden while the page stays still, growing out of the bar on `--ease-settle`, bobbing twice (not under reduced motion), gone at the first scroll away from where it was (a page put back at its top keeps it), and scrolling its scroller on by 60% of the view when pressed (smooth, instant under reduced motion).
- `useScrollEdges(axis = 'y')`: a callback ref for a box that scrolls itself (`'x'` sideways). It sets `data-scroll-edges` and `data-more-start` / `data-more-end` while part of the box is hidden at that edge, and `base.css` fades that edge by 24px (`--fade-edge`) with a mask, its stops registered lengths so they ease in. `watchScrollEdges(box, axis)` does the same for a box held in a ref of its own and returns the stop. Not for a box that draws a shadow or a rule outside itself (a popup, the sidebar): a mask cuts it. Used by Sheet's and Inspector's bodies, Ledger, the Friends groups row and a game's scorecards.
- Accessibility: the fades are drawn only. The arrow is `aria-hidden`, `tabIndex=-1` and takes no focus when pressed (a pointer's shortcut: a keyboard scrolls with focus, a screen reader reads on). The fades and the arrow lift while keyboard focus is on the page (a bar's own controls and a heading focused on arrival, `tabindex="-1"`, don't count), and a box's mask while focus is in or on it, so neither dims a focus ring the scroll padding keeps 16px above a bar (spec 8).

#### StepList (`StepList.jsx`)
The steps of a desktop flow beside its form. Artboard: DD4 (What kind · Details · Goal · When and who).
- Props: `{ steps: [{ id, title, value?, state: 'done'|'current'|'todo', href?, onSelect? }], label = 'Steps', linkAs, changeLabel = 'Change it', className }`
- States: rows at least 60px, 16px radius, a 30px disc: done (`--fill-on` with a check, the chosen value under the name), current (a surface card with a 2px ink ring, an ink disc with the number), to come (a `--line-field` ring, `--dim`).
- Accessibility: a `nav` named "Steps" with an `ol`; the current step has `aria-current="step"`; a done step with `href` or `onSelect` is a link or button back to it ("What kind: An amount. Change it"), with a real space between its name and value; numbers are read as "Step 1, done". Hide it under 1000px (the FocusBar's "2 of 4" carries it).

#### DESTINATIONS, NAV_ICONS, NavLink, badgeWords, badgeText (`shell/navIcons.jsx`)
The four places in order (`[{ id, label, href }]`: home `/`, trackers `/trackers`, friends `/friends`, you `/profile`) and their icons (`NAV_ICONS[id]({ size = 22, current })`). Screens pass their own hrefs when they differ. TabBar and Sidebar share the rest (file only, not in the barrel): `NavLink` is LinkOrButton; `badgeText(n)` is the drawn count, capped at "99+"; `badgeWords(n)` is the hidden "3 new" (an item's `badgeLabel` overrides it).

---

## Known gaps

- **Not drawn, needs review:** the yes/no, count, note and clock cards, and the
  hero's upcoming, waiting, partial and catch-up states, are built from spec
  5 and 10.3. They need an artboard or an owner review.
- **Selected and current states rest on low-contrast fills** (WCAG 1.4.11):
  Segmented's raised white segment on its track (1.13:1 light, 1.29:1 dark),
  the current TabBar and Sidebar pill (1.22:1, 1.50:1); the other cues are
  weight and a `--dim` to `--ink` text change (2.66:1, 2.11:1). Spec 5
  mandates the raised-white look, so this needs the owner: a 2px ink ring or
  underline on the selected segment and current item, or accept weight plus
  colour and record it as a spec 10 override. Spec 10.20 keeps it open for
  the owner (the P7.3 pass left it to them). Pick on a page already uses a
  2px ink ring.
- **Ledger row-name links are 37px tall**, the row pitch DD1 draws (32px cells
  with 5px spacing), under spec 8's 44px: kept on purpose (owner,
  2026-10-20). The week ledger is a desktop list read with a pointer, and
  the hit area fills the whole pitch without overlapping the next row;
  44px would mean 12px between rows. check-controls lists it in `SMALL_OK`;
  spec 10.12 records it.
- **Composed, not primitives:** D0b's compact time field in a checkbox row
  (use `Field type="time"` as the Checkbox's `trailing`; a compact field size
  is not built), D16's "12 badges" stack of label-coloured badge icons
  (RowIcons in a row), D3's "Check-in streak 24 days" stat card and DD5's
  challenge promo (a `Card`, `tone="tint"` for the promo).
- **Portals on the first render.** Sheet (an initially open Modal) and
  ToastRegion portal into `<body>` on their first render, and render in place
  when there is no document; a server render would not match the client's.
  The app is client-only, so they stay as they are (moving the portal after
  mount would delay the sheet's focus move by a frame); layout effects use
  `useIsoLayoutEffect`.
- **Rounded to tokens:** Field values and Pick labels are 16px (artboards 17),
  the primary button text is 20px (D7 has 19), fields are 52px (D8 draws 50).
- **Literal sizes without a token:** the 60px Start, the 132px rating answer,
  and the 96, 84 and 76px display numbers in AmountInput, CountInput and
  ClockFace are pixel values in module CSS (sizes, not colours).
- **The unchecked radio ring** uses `--faint`, the nearest token to the
  artboards' grey; a dedicated control-ring token would be cleaner.
- **Sheet** has no drag-to-dismiss; the grabber is decorative. The scroll lock
  sets `overflow: hidden` on `<html>` without scrollbar-gutter compensation,
  so a desktop page with a visible scrollbar can shift slightly while a dialog
  is open. Its fill under the iOS keyboard is checked here only as geometry
  (`check-controls`, in Chromium, with the layer pushed up and a faked visual
  viewport); what iOS paints has to be looked at on an iPhone. The lock doesn't hold on iOS while
  the keyboard is up (the page behind can be dragged), and near the page's
  end the fill gives it up to a screen more to scroll.
- **Menu** is not portaled: an ancestor with `overflow: hidden` clips it, and it
  does not flip near the bottom of the viewport (`placement="above"` is
  manual). Sideways it slides back inside the viewport (8px from the edge)
  when its alignment would run it off one, as a tile's menu in a phone's left
  column would.
- **CheckinCard** slides in on mount only; swapping cards by key and an exit
  animation are the screen's job (P3.4). The keyboard layer (Esc, 1 to 5, N,
  L, Space, /) belongs to the screen and `app/keyboard.js`.
- **Tile** has no built-in project-steps chart; use `DayBoxes` with `'todo'`
  (its text alternative then says "steps").
- **Sidebar's** `appName` defaults to "Ethogram", a copy of the name, since
  `ui/` imports nothing outside itself; the shell passes
  `constants/app.js#APP_NAME`, the same name (spec 10.7), and its
  `APP_STAGE` as `stage` (spec 7, "Beta"),
  and fills its `sync` slot with `app/SyncStatus.jsx`.
- **TabBar and Sidebar** take hrefs as data; `app/Shell.jsx` maps the route to
  `current` (`app/nav.js#tabForPath`) and sets `currentSub` on the place's
  sub-pages.
- **A badge's words** follow the item's word in a hidden span of their own,
  so a reader hears "You , 5 new notifications", a space before the comma.
  One run of hidden text over the drawn word, as Section's action and the
  Ledger's figures use, would fix it (spec 10.25).
- **ToastRegion** portals to `<body>`; `app/effects/Toaster.jsx` is the one,
  mounted above the gate. On desktop its band beside the main column is at
  least 280px, so between 1000 and about 1240px, and on a page with no column
  marked `data-column="main"`, a brief toast reaches over the column's end
  (spec 10.25).
