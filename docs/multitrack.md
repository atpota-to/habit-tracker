# MULTITRACK — the design contract

> **LEGACY.** Multitrack is being replaced by Concept D
> (`docs/design/spec.md`, built per `docs/design/plan.md`). This document still
> describes the UI being replaced, and binds fixes to that UI only. Don't
> build new screens against it, and don't import its components into the new
> UI. The code it describes is deleted at the swap (plan item P2.11) and this
> document afterwards (P7.1).

**Status (legacy): binding for the shipped UI.** Every agent building or converting this app builds against
this document literally. It replaces **GRAIN** (`docs/grain.md`, now historical)
the way GRAIN replaced the Observatory. If something you need is not in here,
build it in the spirit of the reference artboards and add it to this document in
the same change; never invent a token, a class or a component silently.

The reference artboards are `docs/multitrack/artboards/*.dc.html` — plain HTML
mocks with inline styles. **Their geometry, type, colour and copy are
normative** (read the source; they do not need a runtime to be read). §M lists
which artboard governs which screen.

---

## 0. The idea, and the six rules

Time runs across the screen and every tracker is a **track**. Now is a
**playhead** with the empty future to its right. Sessions are clips, numbers are
bars, notes are flags, rows are stacks, projects are regions with milestone
diamonds. The same records also read as a **Log**, the ledger's grammar: time
down the page, today at the bottom, a running total per track. Nothing is a
card, nothing glows, and colour does exactly one job: it names the track.

1. **THE PLAYHEAD.** Every timeline places its marks relative to now. The one
   live thing on screen is the clip touching the playhead, and the only red in
   the app is the record dot beside it.
2. **TWO READINGS OF ONE RECORD.** Every collection of marks can be shown as a
   timeline (across) or a Log (down). Both are first-class; the top bar toggles
   between them. Neither hides data the other shows.
3. **COLOUR NAMES THE TRACK.** A track wears one of six tape labels (or none,
   grey). Status is never a colour: kept is a mark, missed is empty paper, live
   is the record dot. There is no success green and no failure red.
4. **WORDS, NOT WIDGETS.** Navigation is words. Choices are rows of words with an
   ink underline on the chosen one. Icons appear only where a word cannot
   (the record dot, the stop square, the diamond of a milestone). No switches,
   steppers, pickers, sliders, stars, rings, FABs.
5. **EVERYTHING IS A ROW, AND EVERY ROW IS REACHABLE.** Settings are rows,
   settings that lock print the word "locked" and the reason. Nothing is gated
   by usage or hidden behind a menu except destructive actions.
6. **ONE PAPER, TWO FACES, HAIRLINES.** Paper and ink, a dim ink, a rule and a
   grid line. Structure is a 1px rule or a 1px ink line. No radius, no
   shadow, no blur, no gradient, no panel.

### 0.1 What stays exactly as it is

The store (`src/state/*`), services, utils (`goals`, `metrics`, `analytics`,
`scale`, `duration`, `format`, `tid`, `pace`, `connection`, `leveling`,
`navConfig` mirroring, `haptics`), routes and page URLs (`utils/sheetRoutes.js`,
`state/uiStore.js` — every `open*` navigates to a page, §C.3), the offline-first
snapshot and outbox, the OAuth/BFF client,
lexicons and the consumer. **Multitrack is presentation only: no derivation
logic changes.** The pointer engine moved from the retired GRAIN library to
`src/components/mt/useScrub.js` unchanged (it is mechanics, not looks).

### 0.2 What goes

**All of it is gone** (the final sweep; see §K.1): `src/components/grain/*`
(every primitive — `useScrub.js` and `spec.js` moved to `mt/`), the 15 GRAIN
stylesheet partials, the GRAIN token block of `public/theme.css`, the
`--color-*` compatibility aliases, the `--ac`/`--acs`/`--acw` accent tokens,
`--u` and the unit system, every `.g-*` class, `utils/grain.js` (`cx` is
`mt/cx.js`), the dock with its util shelf and action cell, the `SkyKicker`-era
leftovers, and every lucide icon — the dependency itself is uninstalled, along
with `motion` and `@dnd-kit/*`. `docs/grain.md` carries a "RETIRED" head like
`docs/observatory.md`.

**The bottom sheet went with it.** `mt/Sheet.jsx`, `30-sheet.css`, the scrim,
`--sheet-w`, `--kb`, the shell's overlay mode (`classifyLocation`,
`location.state.background`) and the `uiStore` sheet registry are gone:
everything a sheet used to hold is a page with an address (§C.3, §H), the
primary action of every flow sits in the dock's action row under the thumb,
and the only overlay left in the app is a toast.

---

## A. Tokens — `public/theme.css`

Rewritten from scratch. The file has three parts: `:root` primitives (day),
`:root[data-theme-mode='dark']` (night), and the label palette. `color-scheme`
accompanies each mode. Nothing else lives there.

### A.1 Paper and ink

| token | day | night | purpose |
| --- | --- | --- | --- |
| `--pa` | `#ECEBE6` | `#1C1D1F` | Paper. The only background. Chrome (top bar, dock) is paper too; a page is separated from its chrome by a 1px ink line, never a second surface colour. |
| `--tx` | `#1B1B1A` | `#E6E4DE` | Ink. Text, filled marks, primary button fill, strong rules, the playhead. |
| `--dim` | `#6B6A66` | `#9A9891` | Dim ink. Keys, meta, timestamps, inactive nav words, captions. Day 4.9:1 on paper, night 6.0:1: both clear AA for normal text. Never lighten. |
| `--hr` | `#D2D0C9` | `#34342F` | Rule. Row separators, table lines, the ruler's minor ticks. |
| `--grid` | `#DEDCD5` | `#2A2B2E` | Grid line. Day/hour columns behind lanes. Also ghost marks (an unfilled tick, a planned slot). |
| `--pr` | `color-mix(in srgb, var(--tx) 6%, transparent)` | `… 8% …` | Press wash on rows and buttons while :active. Never at rest. |
| `--rec` | `#C0392B` | `#C0392B` | The record dot. Recording state only. |
| `--neg` | `#A6372A` | `#E0806F` | Destructive confirm text and error copy only. Not misses, not "behind". |
| `--paper-off` | `color-mix(in srgb, var(--tx) 4%, var(--pa))` | same formula | The one permitted resting tint: the selected row/cell in a ledger (`.mt-cell--sel` background) and a skeleton bone. Nothing else may take a resting fill that is not paper or ink. |

### A.2 Tape labels — the track palette

A track's `color` field (already in every tracker lexicon: `string ≤32`) holds
one of six label ids. Absent or unknown ⇒ grey. `utils/labels.js#labelOf(t)`
maps the field (and legacy hex values, by nearest hue) to an id; `labelHex(id)`
returns the CSS variable name, never a literal.

| id | token | day = night |
| --- | --- | --- |
| `brick` | `--label-brick` | `#A5432F` |
| `slate` | `--label-slate` | `#3E6CA0` |
| `mustard` | `--label-mustard` | `#C9A227` |
| `moss` | `--label-moss` | `#6F8A2F` |
| `plum` | `--label-plum` | `#7D3F70` |
| `kraft` | `--label-kraft` | `#B8843A` |
| (none) | `--label-grey` | `#8A8983` |

Rules: a label colours the track's swatch, its marks and its clips. It never
colours text (text is ink or dim), never a background behind text, never
chrome. Category tints inside a time track are opacities of the label: 1, .7,
.45, .3, .2, .15 in category order. Mustard and kraft fall under 3:1 against
paper, so a mark is never colour alone: it always sits in a named lane or beside
its figure. `preferences.scheme` (12 ids) is **kept in the lexicon and in
Settings** but no longer changes anything visible; the Settings row says so.

### A.3 Type

```css
--font-sans: 'Archivo', ui-sans-serif, system-ui, -apple-system, 'Segoe UI', Helvetica, Arial, sans-serif;
--font-narrow: 'Archivo Narrow', 'Archivo', ui-sans-serif, system-ui, sans-serif;
```

Loaded from Google Fonts in `index.html` (`Archivo:wght@400;500;600;700`,
`Archivo+Narrow:wght@400;500;600;700`, `display=swap`) and cached by the
service worker (`vite.config.js` workbox `runtimeCaching` for
`fonts.googleapis.com` / `fonts.gstatic.com`, CacheFirst, one year). Offline
before the first fetch the system stack stands in; nothing may depend on the
metric of the web font.

`font-variant-numeric: tabular-nums` globally. Weights: 400 body, 500 rarely,
600 names/figures/heads, 700 the active tab word and the big caps titles.

| token | value | use |
| --- | --- | --- |
| `--fs-caps-s` | `10px` | ruler labels, column heads, section heads (narrow, caps, `.1em`) |
| `--fs-caps` | `11px` | track labels in lanes (narrow, caps, `.08em`, 600) |
| `--fs-caps-l` | `12px` | top bar titles, zoom words, tab-row words (narrow, caps, `.12em`) |
| `--fs-caps-xl` | `13px` | desktop top bar title (narrow, caps, `.12em`, 600) |
| `--fs-micro` | `10px` | mark stubs inside lanes |
| `--fs-meta` | `12px` | timestamps, readings under labels, notes |
| `--fs-s` | `13px` | row keys, secondary text, tab words on phone |
| `--fs-m` | `14px` | body, row values, log lines |
| `--fs-l` | `15px` | option names in the wizard |
| `--fs-input` | `16px` | text inputs (never smaller: iOS zooms) |
| `--fs-h` | `22px` | screen and page titles (600, `-.01em`) |
| `--fs-fig` | `28px` | the one big figure in an inspector or solo head (600, `-.01em`) |
| `--lh` | `1.3` | default; `1.45` for running copy |

### A.4 Space and size

| token | value | note |
| --- | --- | --- |
| `--gut` | `14px` phone, `24px` at `≥1000px` | page side gutter |
| `--tap` | `44px` | minimum touch target and the default row |
| `--row` | `44px` | settings/log rows |
| `--row-l` | `52px` | option rows in the wizard, field rows |
| `--line` | `30px` | a log line (read-only; the whole line is a 30px button, and lines are grouped under a 34px day head) |
| `--topbar-h` | `44px` (`52px` desktop) | |
| `--act-h` | `72px` | the dock's action row |
| `--zoom-h` | `40px` | the dock's zoom / filter word row |
| `--tabs-h` | `48px` | the dock's tab row |
| `--foot-h` | `56px` | the desktop `.mt-desk-foot`. On a phone a page's action row is the dock's 72px `--act-h` (§C.3), which is what the artboards draw at the foot of `New-2-Tune` and `New-3-Goal`. |
| `--lane` | `90px` phone, `82px` desktop | one track lane in the multitrack |
| `--lane-s` | `62px` | a lane in a mini multitrack (profile, wizard preview `72px`) |
| `--label-col` | `96px` phone, `220px` desktop | the track-name column left of the lanes (the artboard drew 84px; real names need two lines at 11px caps, so the token is 96px and a label wraps to two lines rather than clipping) |
| `--insp-w` | `320px` | the desktop inspector column (`340px` for the feed) |
| `--narrow-w` | `680px` | a page that used to be a sheet, on desktop: the centred reading column `.mt-page--narrow` (§C.3) |
| `--dock-h-base` | `100px` | the standing `--dock-h` fallback (action + zoom + tabs) a page reserves before `Dock` has measured |
| `--dock-h` | set by `Dock` | the band pages reserve at the bottom = the sum of the rows it shows |
| `--scroll-buffer` | `24px` | LOAD-BEARING iOS PWA overflow (keep from GRAIN, verbatim comment) |
| `--safe-top` / `--safe-bottom` | `env(safe-area-inset-top, 0px)` / `env(safe-area-inset-bottom, 0px)` | the device's own insets (the status bar and the home indicator; `viewport-fit=cover` puts the page under both). The top bar and the onboarding head grow by `--safe-top`; the dock, the desk foot and the toaster pad by `--safe-bottom`; every sticky offset under the bar adds `--safe-top`. Nothing reads `env()` directly, so the preview harness's `--safe-area` can stand in for a notch phone. |
| `--sw` | `8px` | a swatch in a line; `10px` in a lane label; `12px` in a head; `14px` in a solo head |
| `--jot-gut` | `44px` | the margin-jot timestamp gutter (§D, `Jot`) |

Besides the three parts above, `public/theme.css` may carry one bootstrap
block: `html { background/color/font-family }` and `html, body { margin/padding }`,
so first paint is right if `main.css` is late. `00-base.css` owns the real reset.

**`--tap` is the floor for what a finger touches, not for what the eye reads.**
A word, a swatch, a mark and a tick are drawn at their true size and given the
44px through a TRANSPARENT `::after` box centred on them (`.mt-word`,
`.mt-toggle > *`, `.mt-swatch`, `.mt-mark`), so the artboards' geometry is
unchanged and the thumb still lands. Never buy a touch target with padding or
height on those. A mark's box stops at 28px, not 44: a full one would reach
into the neighbouring lane, and a rating line or a dataset row (several to a
lane) grows sideways only, to 12px. Two words stacked in one row (the `up` /
`down` pair) split the 44 between them, 22px each. Where a control has a box
of its own — a row, an input, a button inside a row — the floor is real
height: `.mt-input`, `.mt-sb-step` (the Solo-Project artboard's static mock
draws 33px; a pressable row is `--tap`) and `.mt-sb-stepin` all stand at
`--tap`. A `.mt-btn` is the one exception: it sits INSIDE a row that already
clears the floor, so `mt-btn--s` 36px and `mt-btn--m` 40px stand as §B.4
defines them.

### A.5 Motion

Animatable: `opacity`, `transform: translateX/Y`, `width`, `height`,
`background-color`, `border-color`. `--ease-out: cubic-bezier(.22,1,.36,1)`,
`--dur-1: 60ms` (mark feedback), `--dur-2: 120ms` (values, the tab crossfade),
`--dur-3: 180ms` (the longest permitted for anything but a page),
`--dur-page: 300ms` (the page push). The playhead does not animate; it
re-renders once a minute. A recording clip grows by re-render, not by CSS
animation.

**Page motion.** A page you OPEN slides in from the right over the one you
came from, which eases back a little under it (`translateX(-24%)`, opacity
.6); Back slides it out the way it came. This is a view transition the router
starts for navigations that ask for one (every `open*` in `state/uiStore.js`,
every `Row`/`Btn` link and every `BackLink` pass `viewTransition: true`) and
`00-base.css` animates: `.mt-page` carries `view-transition-name: mt-page`,
the root's own old/new pair is told `animation: none` (so the bar and the dock
stay put and simply show their new words), and `RouterBridge` names the
direction on `<html data-nav="push|pop">` (a POP is a pop; an in-app open
hints `push`, a `BackLink` or `useClosePage` hints `pop`). A tab switch is
lateral, not a push: it asks for no transition and keeps the `mt-fade`
crossfade `.mt-page` carries (a route change re-runs it because the shell keys
`<main>` on the pathname). `prefers-reduced-motion` removes both: no slide, no
fade, the page simply changes. A browser without view transitions keeps the
fade alone. There is no animation library in the tree.

### A.6 Root attributes (preserved)

`data-theme-mode` (`light`/`dark`, written by `utils/theme.js` and the pre-paint
script; PAPER literals there become `#ECEBE6` / `#1C1D1F`, also in
`vite.config.js` manifest and `index.html` theme-color), `data-hand`
(`right`/`left` — mirrors the dock's action row and the top bar's clusters),
`data-clock` (`running` — the page reserves the running strip), `data-color-scheme`
and `data-ui-style` (still written for the preferences enums; **no CSS keys off
them**).

---

## B. Class vocabulary (closed)

Prefix `mt-`. Only these classes may appear in JSX. Geometry-only inline styles
are allowed as in GRAIN (grid templates, widths, gaps, positions in lanes);
colour, font and border never go inline. Amend this list in the same change
that adds a class.

### B.1 App, page, chrome

`mt-app` `mt-page` `mt-page--flush` (no gutter: timelines and ledgers)
`mt-page--insp` (≥1000px: the `1fr | --insp-w` grid that puts the inspector beside the screen)
`mt-page--narrow` (≥1000px: a page that used to be a sheet keeps a `--narrow-w` reading column, centred)
`mt-pagefoot` (a page's action row, inside `mt-dock-act` or `mt-desk-foot`: text secondary left, ink primary right)
`mt-pagerow` `mt-pagerow-l` `mt-pagerow-c` `mt-pagerow-r` (a page's row in the dock on a phone: the way out left, step words centre, the page's words right)
`mt-page--bottom` (phone: a short page sits against the dock instead of hanging from the bar — the default for a page)
`mt-pageway` (the way out, a caps word in ink, in the page bar or the page row) `mt-pagefoot--bar` (the page bar: the way out and the foot in one action row)
`mt-topbar` `mt-topbar-l` `mt-topbar-c` `mt-topbar-r` `mt-topbar-title`
`mt-toggle` (the Timeline | Log word pair) `mt-toggle--on`
`mt-status` `mt-status--warn` (the offline / syncing words in the top bar)
`mt-dock` `mt-dock-act` `mt-dock-zoom` `mt-dock-tabs` `mt-tab` `mt-tab--on`
`mt-tab-count` (the unread count after "You")
`mt-desk-foot` (desktop bottom bar: the action row left) `mt-desk-nav` (the five nav words at its right)
`mt-clock-strip` (the running-clock telltale: the dock's first row on a phone, under the top bar on desktop; replaces `.g-clock-chip`) `mt-dock-clock`

### B.2 Type and text

`mt-caps` `mt-caps--s` `mt-caps--l` `mt-caps--xl` (narrow, uppercase, tracked, dim unless `mt-ink`)
`mt-ink` `mt-dim` `mt-neg` `mt-h` (22px title) `mt-fig` (28px figure) `mt-meta` `mt-s` `mt-m`
`mt-num` (600, tabular) `mt-copy` (running text, 1.45)

### B.3 Rows, sections, lists

`mt-sec` `mt-sec-head` `mt-sec-note`
`mt-row` `mt-row--l` `mt-row-k` `mt-row-v` `mt-row-t` (trailing tag/word) `mt-row--press` (pressable)
`mt-row--on` (the row IS the choice in a run of them: the key 600 ink, an optional trailing "Chosen")
`mt-lock` (the boxed LOCKED tag) `mt-note` (the 11px explanation under a row)
`mt-group` (a run of rows, hairline between) `mt-group--bare` (no opening ink line: a group under one)
`mt-rule` (1px ink line) `mt-hr` (1px rule)
`mt-opt` `mt-opt--on` (a wizard option row with its mini lane) `mt-opt-lane` `mt-opt-hit` (its full-row button, under the lane)
`mt-words` `mt-word` `mt-word--on` (a row of word choices)
`mt-swatches` `mt-swatch` `mt-swatch--on` (tape-label choice)
`mt-sw` (an inline label swatch, `--sw` sized) `mt-sw--l` `mt-sw--xl`

### B.4 Buttons and inputs

`mt-btn` (ink fill) `mt-btn--line` (outline) `mt-btn--text` (underlined text)
`mt-btn--rec` (ink fill carrying the record dot) `mt-btn--stop` (ink fill carrying the stop square)
`mt-btn--s` (36px) `mt-btn--m` (40px, default) `mt-btn--l` (48px) `mt-btn--block`
`mt-dot` (the record dot, 6px; `mt-dot--l` 10px) `mt-square` (the stop square, 10–12px)
`mt-input` `mt-input--ink` (bottom ink line while focused/filled) `mt-textarea` (1px ink border)
`mt-field` (label + input row) `mt-field-k` `mt-field--top` (the key above the input, not beside it)
`mt-scrub` `mt-scrub-fill` `mt-scrub-tick` `mt-scrub-fig` (a drag-or-type figure row; the fill is the label at .25 opacity)
`mt-scrub-tick--target` (the goal notch among the ticks) `mt-scrub-hint` (the dim sub under the figure: the target, the fine multiplier)
`mt-tapper` (tap-to-count row; the count is drawn as ticks) `mt-taps`
`mt-tapper-fig` (its reading at the right — the typed door: tap it and it becomes an input)
`mt-hold` (press-and-hold to record row) `mt-hold-t` (its elapsed figure)
`mt-jot` `mt-jot-gut` `mt-jot-in` (timestamp gutter + input; Enter commits)

### B.5 Timeline

`mt-tl` (the multitrack block) `mt-tl-ruler` `mt-tl-ruler-l` `mt-tl-ruler-c` `mt-tl-ruler-c--today` `mt-tl-ruler-c--future`
`mt-tl-grid` `mt-tl-gridline`
`mt-track` `mt-track-label` `mt-track-name` `mt-track-read` `mt-track-live`
`mt-lane` `mt-lane-drag` (the today column when the lane accepts a drag: a focusable button, not a mark) `mt-lane-fill` (the ink the drag tracks)
`mt-mark` and its kinds: `mt-mark--bar` `mt-mark--tick` `mt-mark--ghost` `mt-mark--yes` `mt-mark--no` `mt-mark--step` `mt-mark--clip` `mt-mark--flag` `mt-mark--flag-stub` `mt-mark--flag-stub-end` `mt-mark--row` `mt-mark--game` `mt-mark--region` `mt-mark--region-plan` `mt-mark--diamond` `mt-mark--diamond-plan` `mt-mark-label` `mt-mark-label--beside` (a dataset stack's own words) `mt-mark-label--end` `mt-mark--live` `mt-mark--backfill` `mt-mark--sel`
`mt-playhead` `mt-playhead-tag` `mt-paceline` `mt-goalline`
`mt-tl-group` (a 24px caps divider between two runs of lanes: a folder, inside the block)
`mt-tl--mini` (profile / wizard / feed inspector sizes; it draws no mark labels and no NOW tag)
`mt-dayrows` `mt-dayrow` `mt-dayrow--today` (solo day-zoom: one row per day of the week)

### B.6 Log and ledger

`mt-log` `mt-log-head` (the column heads) `mt-log-day` `mt-log-day-l` `mt-log-day-r`
`mt-line` (a 30px line, a button) `mt-line-t` `mt-line-track` `mt-line-e` `mt-line-total` `mt-line--live`
`mt-line--sel` (the open line, wearing the 2px ink outline a selected mark wears)
`mt-line-x` (the expansion under a selected line: noted · Note it · Reply · …)
`mt-notyet` (the "Not yet today:" line with track words)
`mt-ledger` `mt-ledger-head` `mt-ledger-row` `mt-cell` `mt-cell--sel` `mt-cell--blank` `mt-cell-prev` (struck) `mt-corr` (the CORR. tag) `mt-ledger-total` (double-rule totals row)

### B.7 Inspector, feedback

There is no `mt-sheet*`: a flow is a page (§C.3), and its foot is the dock's action row.
`mt-insp` `mt-insp-sec` (desktop inspector column and its blocks)
`mt-toast` `mt-toast--neg` (an error) `mt-toast-act` (its one undo/retry word) `mt-toaster`
`mt-skel` `mt-skel-bone` `mt-empty` `mt-empty-t` `mt-empty-c`
`mt-avatar` (a square; the initial when no image) `mt-avatar--l`
`mt-pill` **does not exist.** There are no pills.

### B.8 Utilities (geometry only)

`mt-flex` `mt-col` `mt-grow` `mt-between` `mt-center` `mt-gap-1` (4px) `mt-gap-2` (8px) `mt-gap-3` (14px)
`mt-mt-1/2/3` `mt-mb-1/2/3` `mt-nowrap` `mt-ellipsis` `mt-right` `mt-sr` (visually hidden)

### B.9 Screens (`40-screens.css`)

Geometry no primitive owns, one delimited block per area (§K). Listed here so
the vocabulary stays closed; a screen that needs a new one adds it in the same
change.

Every class below is defined inside its area's delimited block in
`40-screens.css` and nowhere else.

**chrome + login** — `mt-landing` (the logged-out page, flush) `mt-landing-main` `mt-landing-intro` (the phone's headline over the board)
`mt-landing-alert` `mt-landing-board` `mt-landing-kept` (the count line under the board) `mt-landing-pad` `mt-landing-sec` `mt-landing-lede`
`mt-landing-nav` (the section words in the dock's word row) `mt-landing-armed` (the transport's two quiet lines) `mt-landing-end` `mt-landing-form`

**home (tracks · log · mark)** — `mt-home-main` `mt-home-pad` (the gutter back, for prose inside a flush page)
`mt-home-filter` `mt-home-pull--settling` (pull-to-refresh's settle back) `mt-home-armed` (the transport's two quiet lines)
`mt-home-log` `mt-home-older` `mt-home-logfilter` `mt-home-lognames` (the Filter word's wrapping strip)
`mt-home-filter-r` `mt-home-year` `mt-home-pastword` `mt-home-capwords` `mt-home-markrow` `mt-home-editrow`
`mt-home-moves` `mt-home-spec`

**solo (number · time)** — `mt-solo-screen` `mt-solo-page` `mt-solo-pagefoot` `mt-solo-head` `mt-solo-head-main`
`mt-solo-title` `mt-solo-icon` `mt-solo-figure` `mt-solo-lede` `mt-solo-block` `mt-solo-tl` `mt-solo-tlwrap`
`mt-solo-days` `mt-solo-daysgrid` `mt-solo-pace` `mt-solo-lines` `mt-solo-lines--time` `mt-solo-week`
`mt-solo-cats` `mt-solo-cat` `mt-solo-catbar` `mt-solo-catfill` `mt-solo-foot` `mt-solo-foot-row`
`mt-solo-spec` `mt-solo-speclines`

**solo (list · dataset · game · project)** — `mt-sb-block` `mt-sb-tl` `mt-sb-lines` `mt-sb-oneline`
`mt-sb-linefoot` `mt-sb-more` `mt-sb-lede` `mt-sb-words` `mt-sb-strong` `mt-sb-side`
`mt-sb-best` `mt-sb-rows` `mt-sb-rowhead` `mt-sb-row` `mt-sb-vol` `mt-sb-volrow` `mt-sb-volbar` `mt-sb-volfill`
`mt-sb-proj` `mt-sb-projlane` `mt-sb-steps` `mt-sb-step` `mt-sb-step--press` `mt-sb-steprow`
`mt-sb-steprow--edit` `mt-sb-steplist` `mt-sb-stepn` `mt-sb-stepmain` `mt-sb-stepnote` `mt-sb-stepdate`
`mt-sb-stepacts` `mt-sb-stepin` `mt-sb-dia` `mt-sb-dia--done` `mt-sb-cricket` `mt-sb-crickethead`
`mt-sb-cricketrow` `mt-sb-cricketcell` `mt-sb-crickettarget` `mt-sb-cricketacts` `mt-sb-drafts` `mt-sb-draft`
`mt-sb-draftmain` `mt-sb-draftimg` `mt-sb-imgs` `mt-sb-img` `mt-sb-picker`

**track settings** — `mt-tset` `mt-tset-head` `mt-tset-title` `mt-tset-sub` `mt-tset-sub-block`
`mt-tset-group` `mt-tset-save` `mt-tset-foot` `mt-tag` (a boxed narrow-caps tag, the `mt-lock` box with another word)
`mt-kinds` `mt-kind` `mt-kind--on` `mt-goalopts` `mt-goalopt` `mt-goalopt--on` `mt-goalopt-b` `mt-goalopt-n`
`mt-goalopt-s` `mt-goalopt-x` `mt-gb` `mt-gb-head` `mt-gb-plot` `mt-gb-col` `mt-gb-bar` `mt-gb-fig` `mt-gb-l`
`mt-gb-line` `mt-gb-linel` `mt-catbar` `mt-catbar-seg` `mt-cat` `mt-cat--add` `mt-cat-tint` `mt-cat-name`
`mt-cat-n` `mt-cat-s` `mt-cat-move` `mt-cat-acts` `mt-fld` `mt-fld-x` `mt-emoji` `mt-emoji--on`
`mt-emoji--trigger` `mt-emoji-grid` `mt-emoji-search` `mt-emoji-read` `mt-lex-search` `mt-conn` `mt-conn-filters`

**create (the wizard and its editors)** — `mt-new-h` `mt-new-lede` `mt-new-optgroup` `mt-new-opt-n` `mt-new-opt-s`
`mt-new-doors` `mt-new-form` `mt-new-name` `mt-new-read` `mt-new-prev` `mt-new-prev-head`
`mt-new-prev-lane` `mt-new-prev-tl` `mt-new-prev-note` `mt-new-goalh` `mt-new-goalsub` `mt-new-spec`
`mt-new-errs` `mt-new-verdict`
`mt-ed` `mt-ed-block` `mt-ed-row` `mt-ed-row--field` `mt-ed-row--preset` `mt-ed-row--rollup` `mt-ed-row--step`
`mt-ed-row--tint` `mt-ed-keys` `mt-ed-pair` `mt-ed-name` `mt-ed-n` `mt-ed-s` `mt-ed-num` `mt-ed-tag`
`mt-ed-tint` `mt-ed-step-n` `mt-ed-move` `mt-ed-acts` `mt-ed-add` `mt-ed-x`

**feed (sessions)** — `mt-feed` `mt-feed-main` `mt-feed-pad` `mt-feed-more` `mt-feed-scope` `mt-feed-scopewords`
`mt-feed-tl` `mt-feed-tl--h0` `mt-feed-tl--h1` `mt-feed-tl--h2` `mt-feed-board`
`mt-feed-key--block` `mt-feed-key--tick` `mt-feed-key--flag`
`mt-feed-lines` `mt-feed-sel` `mt-feed-sel-t` `mt-feed-sel-acts` `mt-feed-x-word` `mt-feed-x-end` `mt-feed-replies`
`mt-feed-showrow` `mt-feed-showend` `mt-feed-footrow` `mt-feed-disc` `mt-feed-search` `mt-feed-filters` `mt-feed-desk`

**you (profile)** — `mt-ident` `mt-you-head` `mt-you-banner` `mt-you-name` `mt-you-bio` `mt-you-counts`
`mt-you-count` `mt-you-level` `mt-you-xp` `mt-you-xp-fill` `mt-you-tl` `mt-you-recent` `mt-you-pick`
`mt-you-foot-r` `mt-notif` `mt-notif--unread`

**leagues** — `mt-leagues` `mt-league-scope` `mt-league-name` `mt-league-goal` `mt-league-dark` `mt-league-row`
`mt-league-row--you` `mt-league-rank` `mt-league-who` `mt-league-fig` `mt-league-pace` `mt-league-title`
`mt-league-icon` `mt-league-desc` `mt-league-you` `mt-league-bar` `mt-league-bar-fill` `mt-league-invite`
`mt-league-notes` `mt-league-acts` `mt-league-page` (the same body as a desktop permalink)
`mt-league-row--norank` `mt-league-pagefoot` `mt-league-step` `mt-league-lede`
`mt-lb` `mt-lb-page` `mt-lb-head` `mt-lb-row` `mt-lb-row--you` `mt-lb-flair` `mt-lb-more`

**charts (insights)** — `mt-charts` `mt-chart` `mt-chart-add` `mt-chart-head` `mt-chart-name` `mt-chart-acts`
`mt-chart-tools` `mt-chart-fig` `mt-chart-body` `mt-chart-lane` `mt-chart-bars`
`mt-chart-bar` `mt-chart-bar-k` `mt-chart-bar-lane` `mt-chart-bar-fill` `mt-chart-bar-goal` `mt-chart-bar-v`
`mt-chart-cal` `mt-chart-cells` `mt-chart-cell` `mt-chart-cell--on` `mt-chart-cell--future` `mt-chart-ends`
`mt-chart-pick` `mt-chart-moves` `mt-chart-editrow`

**app settings + onboarding** — `mt-set` `mt-ob` `mt-ob-head` `mt-ob-body` `mt-ob-opt-name` `mt-ob-foot` `mt-ob-act` `mt-ob-row`

### B.10 Custom properties on a class

A handful of classes read a value the JSX sets inline, so geometry and tint
stay out of the stylesheet's way and colour stays out of the JSX. They are
properties, not classes, and `--mt-` names them: `--mt-labelcol` (the track-name
column width), `--mt-lane-h` (`--lane` or `--lane-s`), `--mt-label` (the tape
label a mark resolves to), `--mt-tint` (a time category's opacity),
`--mt-logcols` / `--mt-ledgercols` / `--mt-lbcols` (the Log's, the Ledger's and
the leaderboard's grid templates), `--mt-av` (an avatar's side), `--mt-thumb`
(an attached image's side). Nothing else may be set inline.

---

## C. Layout grammar

### C.1 A screen (phone)

```
.mt-topbar     44px  ← left: the title (caps) · centre/right: toggle, scope words, status words
                       (a page's ‹ back and its words are NOT here on a phone — they are the dock's page row)
                       (the running clock is NOT under the bar on a phone: it is the dock's first row, below)
.mt-page             ← the content; timelines and ledgers are .mt-page--flush
.mt-dock             ← sticky at the bottom, opaque paper, 1px ink line on top:
   .mt-dock-clock 44px the running clock's strip — only while a clock runs, this screen is not its
                       solo view, and its own action row does not already carry the clock (Tracks and
                       the Log carry Stop in the transport, so they draw none — Week.dc.html and
                       Log.dc.html have no strip). Record dot · Name · Category · 0:42 · Stop, at the
                       thumb with the rest of what you press. Desktop has no dock, so there the strip
                       is in flow directly under the top bar and --clock-h lets what sticks clear it.
   .mt-dock-act  72px  action row  (screen-specific: Record/Stop + secondary + trailing; a page's
                       primary and its text secondary; on a phone a solo's mechanic — the row is a
                       minimum and the Dock measures it when it grows)
   .mt-dock-zoom 40px  word row    (zoom words on Tracks, filters elsewhere; on a PAGE it is the page row:
                       ‹ back or Cancel at the left, step words centred, the page's words at the right)
   .mt-dock-tabs 48px  the five tab words
```

The document is the scroll region; the dock is `position: sticky; bottom: 0`
(never fixed) and `--scroll-buffer` is kept verbatim from GRAIN. `--dock-h` is
the sum of the rows the dock currently shows; `Dock` sets it as an inline
custom property on `.mt-app`, and `.mt-page` pads its bottom by it.

**Who renders what.** The shell (`Layout.jsx`) renders the chrome once: the
`TopBar` at the top and the `Dock` at the bottom. A screen declares its chrome
through `src/state/chromeStore.js` (`setChrome(spec)`, `useChrome()`; a
`useSyncExternalStore` module holding React nodes, never serialized) via the
hook `src/hooks/useChrome.js#useChrome(spec)` (registers on mount, clears on
unmount, re-registers when the spec changes). The spec:

```
{ title,            // caps text for the top bar's left slot ("WEEK 38"), or
  left,             // a node that replaces it (a <BackLink/>, a Cancel word)
  centre, right,    // nodes (scope words, the Timeline | Log toggle, the kept count)
  act, zoom,        // the dock's action row and word row (nodes; omitted rows collapse)
  page,             // 'flush' | 'insp' | 'narrow' (which shape <main> takes)
  clockStrip,       // false: this screen's own row already carries Stop
  tabs }            // false: hide the tab row while inside a flow that holds a draft
```

The shell adds what every screen shares: `Status` words in the top bar's right
slot when offline or syncing, the tab row on phone (with the unread count on
"You"), and on desktop the `.mt-desk-foot` holding the `act` slot at the left
and the five nav words (`.mt-desk-nav`, from `navConfig`) at the right. A screen that declares nothing gets a top bar with the route's
name and a dock with only tabs. A page that used to be a sheet declares the
same way, through `components/PageFrame.jsx` (§C.3): its head is the bar and
its foot is the action row.

### C.2 A screen (desktop, ≥1000px)

No dock. `.mt-topbar` is 52px, a `1fr auto 1fr` grid: title (narrow caps 13px
600) + the Timeline | Log toggle at the left, scope or zoom words in the centre,
and at the right the screen's **status line** in narrow caps 12px dim ("NOW 14:32
· SAT 19 · 4 OF 6 KEPT SO FAR" — declared through the chrome spec's `right`)
followed by the shell's offline/syncing words. Content is a grid
`1fr | var(--insp-w)`: the screen on the left, an **inspector** on the right
(`.mt-insp`) holding whatever is selected (a clip, a cell, a feed line, a step)
with its actions, then "this week" figures, then the spec. A `.mt-desk-foot`
(56px, 1px ink line on top, `--gut` side padding) carries the screen's action
row at the left (38px buttons: the rec/stop button, then the outline secondary)
and **the five nav words at the far right** (`.mt-desk-nav`: 13px sans, gap 26px,
dim, the active word 600 ink — `Desktop-Timeline.dc.html` line 106 onwards; an
earlier draft of this section put them in the top bar, the artboards do not).
Sheets open as right-side panels `--sheet-w` wide over a scrim.

### C.3 A page that used to be a sheet

There are no sheets. Everything a sheet held — the wizard, Mark, a solo, its
settings and their editors, a composer, a history, a confirm, a chooser,
notifications, a profile, a league, a compose box — is a PAGE with an address
(`utils/sheetRoutes.js#pathForSheet`; every `open*` in `state/uiStore.js`
navigates to it, passing what it knows as `location.state.hint`), rendered by
the shell like any screen, in the same chrome. Such a page declares through
`components/PageFrame.jsx`:

- **the bar**, on a phone: the caps title, and nothing you press. On desktop
  the bar also carries `‹ <what you go back to>` (or a `Cancel` word) at the
  left and the page's words at the right, as the artboards draw it;
- **the dock, in as few rows as the page needs** (phone). The usual page — a
  foot, no step words, no bar words — has ONE row, the **page bar**: the 72px
  action row with `‹ <what you go back to>` (or `Cancel`) at its left, the
  foot's text secondary, and its ink primary at the right (`‹ Run … Done`,
  `‹ Solo … Write it`, `‹ Charts · Discard it · Create report`). A dim
  reading beside the primary is dropped there; it only ever truncated. A page
  with step words or with bar words has two rows: the foot in the action row
  and under it the **page row** (the 40px word row): the way out at the left,
  the step words dead centre, the page's words at the right (`Edit`, `Mark
  all read`, `Keep awake · Focus`). A page with no foot has the page row
  alone. Every control a page has is in the dock; the bar only names it;
- **the dock's 72px action row**: the sheet's old foot — ONE ink primary at
  the right, a text secondary or a dim reading at the left (`.mt-pagefoot`);
  on desktop the same row sits in `.mt-desk-foot` beside the nav words. THIS
  IS WHERE THE PRIMARY GOES: under the thumb, never at the top of the screen
  and never at the end of a long body. On a phone a solo's mechanic (a
  `Scrub`, the transport) is this row, and the row grows to hold it;
- a flow's step words (`KIND · TUNE · GOAL`, the current one underlined, each
  a way to go there) are the page row's centre; on desktop they sit in the
  bar's centre, as the zoom words do on Tracks;
- **`tabs: false`** while you are inside a flow that holds a draft (the
  wizard, a composer, an editor): the five words would only be five ways to
  lose it. A page that is a question or a list keeps them;
- on desktop, **`mt-page--narrow`**: a `--narrow-w` reading column, centred
  (a run of rows across the whole width is not a form); a solo keeps its own
  grid;
- on a phone a short page **sits against the dock**, where the thumb is,
  instead of hanging from the bar over empty paper (`align: 'bottom'`, the
  default; `mt-page--bottom`). A page that must read from its head — a solo,
  a league — says `align: 'top'`, and a `flush` page (a table: History, a
  thread) gets it by default. A page that fills the screen is unaffected.

The body is simply the page: it scrolls with the document, the keyboard lifts
the dock (`hooks/useKeyboardInset.js` writes `--kb` from the visual viewport),
focus lands on the page when it opens (unless the page put focus in a field
itself), and Back — the row's word, the system button, the edge swipe —
unwinds it (`hooks/useClosePage.js`: pop when the app pushed it, else
replace with the page's parent, so a shared link still has a way in). A
nested editor is a page of its own (`/…/edit/goal`); a picker or a confirm
expands IN PLACE under its row, with its buttons in the action row; a level-up
is a toast. It moves as §A.5 says: in from the right, out the way it came.

### C.4 A row

`mt-row`: `grid-template-columns: 118px 1fr auto` on phone (`104px` in the
wizard), min-height `--row`, a 1px `--hr` on top (the first row in a group takes
the section's ink line instead). Key dim 13px, value 14px ink, trailing word or
tag dim. A pressable row is a real `<a>` or `<button>` and shows `--pr` while
active. A locked row shows `.mt-lock` (10px narrow caps, 1px ink box, 2px 6px
padding) and, when it has one, a `.mt-note` under the row with the reason.

**A run you can put in order** (categories, fields, the tab order, a
folder's tracks, a report's charts, a project's steps, Mark's rows) carries
nothing on its rows that says "move": no arrows, no grip, no `Move up ·
Move down` words. The one word is **`Reorder`** at the section head (a
`Section`'s `action`, or a `.mt-run-head` over a bare run). It turns the run
into handles — press a row and drag it up or down, or focus it and press ↑/↓
— and reads `Done` until you leave; while it is on, the rows' own words and
fields go inert, so a press is never a Remove (`mt/Reorder.jsx`, the fifth
mechanic, §D). A run's foot is **`+ Add a …`**, a pressable row at the touch
floor that becomes the field itself when pressed, `Add` as its word
(`mt/AddRow.jsx`) — never an idle field with a placeholder pretending to be
a label, never a button beside it.

### C.5 Words

`mt-words` is a flex row of `mt-word` buttons, gap 16–18px, 14px. The chosen one
is 600 with a 2px ink bottom line. Enums, cadences, scopes, zooms, filters and
segmented choices are all `mt-words`. When there are more than five options they
wrap; they never become a select. A native `<select>` exists only for lists of
more than ~12 items (time zones, collections) and wears `.mt-input`.

---

## D. The primitive library — `src/components/mt/`

Presentational only: nothing here imports from `src/state` or `src/services`.
Every primitive is a named default export in its own file plus a barrel
`index.js`. Signatures are normative; extra props are allowed only when the
artboard needs them.

```
cx.js                        cx(...classes)  (was utils/grain.js#cx)
num.js                       clamp / snapToStep / ratio / pct / pctStr / hhmm / initials (was utils/grain.js)
useScrub.js                  the pointer engine, verbatim from the retired GRAIN library
spec.js                      serializeSpec / parseSpec / specItems, verbatim from the same

TopBar.jsx    <TopBar title left centre right nav status/>  — `nav` is the desktop word row, `status` the offline/syncing words (plain props; no context)
BackLink.jsx  <BackLink to onClick>‹ Label</BackLink>
Toggle2.jsx   <Toggle2 value onChange options=[{id,label,to?}]/>  the Timeline | Log pair (links when `to`)
Dock.jsx      <Dock act zoom tabs/>  sets --dock-h from the rows given; `act`/`zoom` optional (rendered by the shell only)
Tabs.jsx      <Tabs items=[{key,to,label,active,count}]/>  the five words (the shell maps navConfig into items)
Status.jsx    <Status online pending syncing/>  renders nothing when synced
ClockStrip.jsx<ClockStrip name category elapsed onStop to/>  the running telltale

Btn.jsx       <Btn variant='ink'|'line'|'text'|'rec'|'stop' size='s'|'m'|'l' block to href onClick ariaLabel>
Words.jsx     <Words value onChange options=[{id,label,disabled?}] ariaLabel/>  (role=radiogroup, arrow keys)
Swatches.jsx  <Swatches value onChange allowNone/>  the six labels + "none"
Field.jsx     <Field k children note/>  + <TextInput/> <NumberInput/> <TextArea/>
Row.jsx       <Row k v t to onClick lock note swatch/> + <Group/> + <Section label note action/>
Scrub.jsx     <Scrub value min max step unit onChange onCommit target format parse fine/>  drag-or-type figure row
Tapper.jsx    <Tapper count goal onTap onSettle/>  tap-to-count; ticks + ghosts
Hold.jsx      <Hold running onStart onStop label/>  press-and-hold to start, tap to stop
Jot.jsx       <Jot placeholder onCommit stamp/>  timestamp gutter + input
Reorder.jsx   <Reorder active count onMove label className>{(rowProps) => rows}</Reorder>  the fifth mechanic: press a row and drag it; + <ReorderWord on onToggle count/> for a section head
useReorder.js the vertical pointer engine behind it (the same 4px intent, capture, haptics and keyboard path as useScrub, one axis over)
AddRow.jsx    <AddRow label="+ Add a …" placeholder onAdd maxLength disabled/>  the pressable add row that becomes the field
Inspector.jsx <Inspector head children/>  desktop column; <InspectorSection label/>
Avatar.jsx    <Avatar src name size/>  square, initial fallback
Empty.jsx     <Empty title copy action/>
Skeleton.jsx  <Skeleton w h/> <SkeletonLines n/>
Toast.jsx     (styles only; Toaster.jsx stays in components/)
Sw.jsx        <Sw label size/>  the inline swatch for a track label

timeline/
  Timeline.jsx  <Timeline zoom anchor now tracks marksByTrack onSelect selected onZoom labelCol size='full'|'mini' rulerLabels decorative/>
  Ruler.jsx     <Ruler zoom anchor now labelCol/>
  Track.jsx     <Track label reading live color onOpen>lane</Track>
  Lane.jsx      <Lane marks color onSelect selected onScrub/>  absolutely positioned marks in a relative box
  Mark.jsx      <Mark m color/>  one mark, by m.kind
  Playhead.jsx  <Playhead x label/>
  PaceLine.jsx  <PaceLine y label/>
  DayRows.jsx   <DayRows days marksByDay now color/>  solo day-zoom rows
log/
  Log.jsx       <Log days selected onSelect columns='personal'|'feed'/>
  LogDay.jsx    <LogDay label sub count>lines</LogDay>
  Line.jsx      <Line time swatch track entry total live open onPress>expansion</Line>
  Ledger.jsx    <Ledger rows tracks totals selected onSelect/>  desktop days-down/tracks-across sheet
```

The signatures above are the minimum. The built library carries a few more
props where an artboard needed them, and those are normative too (the docblock
in each file is the reference): `Dock onHeight` (the shell writes `--dock-h`
from it), `TopBar desktop`, `Scrub tape hint ariaLabel disabled`, `Row large
disabled`, `Field k2 top as`, `Sheet scrim flush`, `Tapper label unit`, `Hold
label elapsed idle`, `Timeline`/`Ruler onShift onToday rulerLabels`, `Lane cols
todayCol scrub`, `Mark selected onSelect`, `Log renderExpansion`. `Toast.jsx` has
no component: `components/Toaster.jsx` wears the `m31` classes directly.

Accessibility contract for every mechanic (`Scrub`, `Tapper`, `Hold`, `Jot`, a
`Lane` that accepts a drag): pointer capture from `useScrub`, a 4px intent
threshold so a tap never commits, `touch-action: pan-y`, haptics through
`utils/haptics.js`, and a keyboard path: arrow keys step a `Scrub`, Enter/Space
tap a `Tapper`, Space starts/stops a `Hold`, a `Lane` exposes each mark as a
focusable button with an `aria-label` that reads the figure. Every mark
`aria-label` follows "Track, day, figure" ("Run, Wed 16, 8.0 km").

---

## E. The timeline engine

### E.1 Zoom and window

`utils/timeline.js` (pure):

```
ZOOMS = ['day','week','year']
windowFor(zoom, anchor)      → { start: Date, end: Date, cols: [{start,end,label,short,today,future}] }
   day  : local 00:00–24:00 of anchor; cols = 24 hours (labels 00…23, every 3rd drawn)
   week : ISO Monday–Sunday containing anchor; cols = 7 days ("Mon 14" for the first and today, else "Tue")
   year : Jan 1–Dec 31 of anchor's year; cols = 12 months
xOf(date, window)            → 0..1 fraction (clamped)
nowX(window, now)            → fraction or null when now is outside
marksFor(tracker, entries, { zoom, window, now, runningTimer }) → Mark[]
runningTotal(tracker, entries, date, now) → { text, cadence }   the Log's TOTAL
logLines(trackers, entriesByTracker, { from, to, now })  → LogDay[]   the personal Log
keptSummary(trackers, entriesByTracker, date)  → "4 of 6 kept so far"
```

A `Mark`: `{ id, kind, x0, x1, y0?, y1?, tint?, label?, stub?, live?, ghost?, backfill?, plan?, entry?, milestone?, count? }`
with x as fractions of the lane width and y as fractions of the lane height
(0 = top). The renderer converts to px; nothing in `utils/timeline.js` knows a
pixel.

State: `src/state/timelineStore.js` holds `{ zoom, anchor, selected }` for the
Tracks screen and `{ zoom: 'day', anchor }` for Sessions; `setZoom`, `shift(±1)`
(previous/next window by drag on the ruler or the arrow keys), `today()`,
`select(markId|null)`. Persist `zoom` in localStorage only.

### E.2 Marks per substrate

At **week** zoom (the home): one column per day, lane `--lane` high, a
6px inset from the column edges.

| substrate · input | mark | figure |
| --- | --- | --- |
| number · value | `bar`: bottom-anchored, width col−12, height ∝ value / max(pace×2, max in window); label above the bar on desktop (`0.0`) | today's value in `.mt-track-read` ("14.2 of 20 km") |
| number · counter | `tick`: 3×14px per unit from the column's left, gap 4.6px; `ghost` ticks up to the goal (max 12 drawn, else a bar) | "3 of 8 today" |
| number · toggle | `yes`: a 10px filled square centred; `no`: a 10px 1.5px-outlined square (a logged miss); nothing when unlogged | "kept 5 of 6" |
| number · rating | `step`: a 3px line at height level/max, width col−8; the words (low…high) on desktop | "okay · 3" |
| time | `clip`: one per session at day zoom (x by start/end); at week zoom one clip per day, width ∝ minutes / 90 (cap col−6); tint by category index; a running session is `live`: it ends at the playhead and carries the record dot | "2 h 44 wk" and the live "0:42 ●" line |
| list | `flag`: a 2px stem 30px high + a 10px text stub of the first words; one per entry, x by time. A stub has WIDTH (68px capped, 11px off the stem — `STUB_SPAN` of a phone lane), so `marksFor` places each in turn: to the right of its stem when that box is clear of the last one AND inside the lane, else reversed to its left (`stubEnd`), else it stands down and only the stem is drawn. The mark never moves — the words do, or they go | "3 notes wk" |
| dataset | `row`: 5px rows stacked from the top, 9px apart, width col−12, one per row logged that day (max 4, then "+n" stub). The first row also carries the first row's first text field ("Squat 3×5 80", Solo-Dataset.dc.html), placed by the same rule a flag's stub is and drawn in the clear band directly above the stack, since a stack's bars run the width of their column. It is painted only where a column has the ~90px the words need — a solo lane (no name column) and any desktop lane; a phone BOARD column is 42px and Week.dc.html draws no text on that lane at all | "3 sessions wk" |
| game | `game`: a 22px block per session, width 16px + 6px per round (cap col−6), the result letters (W/L/D or score) as its stub | "2 played · 1 won" |
| project | `region`: a 10px band from `startDate` (or first milestone) to `targetDate` (or now + 30 d), `plan` beyond now at .35 opacity; `diamond` per milestone (14px, rotated square, 2px ink border, filled with the label when done, paper when planned) with `label` alternating above/below | "5 of 9 steps" |

`backfill: true` entries draw at .5 opacity. Connected trackers draw like their
substrate; their `.mt-track-read` appends "· auto". Archived tracks are not in
the multitrack (Settings lists them).

At **day** zoom the same kinds place by time of day (`x0`/`x1` from
`startedAt`/`createdAt`); numbers keep one mark at the hour they were logged.
At **year** zoom each column is a month and each mark is the month's aggregate:
number = a bar of the month's sum (or mean for `latest`/`mean` goals), counter =
a bar of days kept, toggle = a bar of days kept, time = a clip of minutes,
list/dataset/game = a bar of entries, project = the region with diamonds.

### E.3 The playhead

A 1px ink line from the ruler to the bottom of the last lane at `nowX`; a
reversed tag `NOW 14:32` (`.mt-playhead-tag`, narrow caps 10px, paper on ink)
sits at the top, right-aligned to the line (flipped to its right only near the
left edge, where the tag would otherwise sit over the track-name column). It is
absent when now is outside the window (a past week). Columns after today's are
`mt-tl-ruler-c--future` (labels at `--grid`). The ruler's current column label
is 600 ink.

**THE TAG WINS.** The tag is wider than one column of a phone week, so the
ruler leaves the label of every column it lands across BLANK — the tag is the
label there, and two words in one cell read as neither. `Timeline` works out
which columns those are and hands `Ruler` a `tagFrom`..`tagTo`; the tag never
gives way to a label.

### E.4 Interaction

- Tap a mark → `select(id)`: the mark takes `mt-mark--sel` (2px ink outline)
  and the inspector (desktop) or the Log line (phone: the Log opens scrolled
  to it) shows it. Tap the lane's label → the solo view (`openDetail(uri)`).
- Drag in a **number** lane (value input, unlogged today) sets today's bar:
  `useScrub` armed on the today column (`.mt-lane-drag`), a **horizontal**
  drag — right raises, left lowers, and the pointer may leave the column once
  captured — with the live fill (`.mt-lane-fill`) and `.mt-track-read` tracking
  the value and the commit on release (`logNumber`). Horizontal, not vertical,
  because the page keeps `touch-action: pan-y`: a vertical drag would fight the
  scroll, and the shared engine is one axis by design. Counters take a tap on
  the today column (`stepCounter`); toggles a tap (`tapToggle`); ratings the
  same horizontal drag across the rating steps.
- Horizontal drag on the ruler shifts the window by one unit; ← → do the same
  with the ruler focused; `T` returns to today.
- Pinch (two pointers) on the block changes zoom; the zoom words in the dock
  do the same and are the discoverable path.

---

## F. The Log

The personal Log (`Log.dc.html`): columns `TIME 44px · TRACK 1fr · ENTRY 96px ·
TOTAL 84px` on phone. Its items come from `utils/feed.js#buildFeed` plus the
backfilled entries it excludes (those lines read "imported" in the TOTAL
column, dim), and project milestones completed by hand appear as lines too. A day is a `LogDay` with a 34px head ("Fri 18" 600 +
"5 of 6 kept" caps dim at the right; today reads "Sat 19 · today" and "2 of 6
so far"), then `Line`s: time (dim 12px), swatch + track name (+ " · category"
for time), entry (right, 600 when live), total (dim 12px). The list is
chronological: **the newest line sits at the bottom, above the dock, and the
list opens scrolled there.** Under today's lines, `.mt-notyet` lists the tracks
with nothing logged yet as tappable words ("Not yet today: Run · Strength ·
Garden · Mood") — tapping opens that track's Mark. A selected line expands with
`.mt-line-x` (its actions). The dock's word row on the Log reads
`All tracks · Filter` left and `Add a past entry` right.

The feed Log (`Feed-Log.dc.html`) adds the person: `TIME 44 · WHO · TRACK 1fr ·
ENTRY 84 · THEIR TOTAL 76`; the swatch is the **owner's** label; the expansion
holds `noted by n · Note it · Reply · Their tracks ›`. Imports and unlisted
tracks never appear; the word row says "Imports hidden".

The desktop **Ledger** (`Desktop-Log.dc.html`): days down, tracks across
(`84px | repeat(n, 1fr) | 64px`), 29px rows, the month totals under a 3px
double ink rule, today's row with `.mt-cell--blank` underlines for the unlogged.
The store keeps no edit history (a re-logged day overwrites the day record),
so a cell shows the value as it stands; the artboard's struck-through
correction is **not** built until an edit history exists. The selected cell has
a 2px ink outline and the inspector shows its figure, note and actions.

---

## G. Screens

Each entry names its artboard; measurements not restated here are in the
artboard.

**Tracks (home) — `Week.dc.html`.** Top bar: `WEEK 38` left; right: "4 of 6
kept" caps dim. The multitrack at week zoom fills the page flush: ruler, then one
`Track` per non-archived tracker in the user's order (folders become a 24px caps
divider line with the folder name, not a separate screen; the filter words can
pin one folder). Dock: action row = `Stop 0:42` (`rec`) when a clock runs, else
`Record` (`rec`, arms the last-used time track, or opens the `/record` page of
rows listing the time tracks when there is more than one and none was used);
the armed track's name in two lines; `+ Mark` outline button at the right
(opens the Mark page, §H). Zoom row: `Day · Week · Year` centred, and `+ Track`
as the row's last word at the right edge — the wizard opens from the thumb,
not from the top of the screen (on desktop the boxed `+ Track` sits in the
desk foot beside `+ Mark`). Tab row.

**Log — `Log.dc.html`.** Same top bar with the toggle at the right; §F.

**Solo (detail) — `Solo-Time.dc.html`, `Solo-Project.dc.html`,
`Solo-Dataset.dc.html`, plus the number and list solos built the same way.**
A page at `/profile/:actor/:nsid/:rkey` on both sizes (`RecordView`). Top bar
`‹ Tracks` and `SOLO · <kind>`, the two screen words `Keep awake · Focus` at the
right (focus mode hides the bar, the word row and the tabs and leaves the
mechanic), and on desktop the boxed `Settings` word; on a phone Settings is the
page's last row. The foot below is the solo's one place to write: on a phone it
IS the dock's action row, on desktop it sits at the end of the column.
Head: swatch 14px + name 22px + the spec line in dim 12px ("Time · clock ·
goal 30 min a day"); a figure block at the right where there is one (`5 of
9` steps, `14.2 of 20` km this week). One fact, one place (§I): the figure
carries the goal and its scope, so the spec line spells a goal out only when
there is no figure to; what the body draws (the categories, the fields, the
steps) is not listed in the line as well. Then, per substrate:

- time: hour ruler (06–24 by default, widened to include any session) → seven
  `DayRows` (Sun…Sat, today last and 60px high with the playhead) → "This week
  by category" bars (tints) → today's session list (30px lines) → foot: the
  category words over `Stop 0:42` · `Discard` · `Add past` (two lines; the
  action row grows and the Dock measures it). (The artboard's DAY zoom word
  is the dock's; the solo declares none, so the phone solo simply draws the
  day band.)
- number: the ruler and one lane at week zoom, 120px high, with the pace line
  and figures over the bars → "This week" figures (kept–short, best; the total
  only when the head figure is not already it, the pace only when it differs
  from a daily goal) → the log rows for the window → foot: the `Scrub` for
  today (value), the `Tapper` (counter), the yes/no words (toggle) or the
  rating words.
- list: the lane at week zoom (flags) → the entries as `Line`s grouped by day
  with the note text and image thumbnails (`EntryImages`) → foot: a `Jot`
  (note) or "Write" (composer) / the vocabulary words (choice).
- dataset: the lane (row stacks) → "Volume this week" (or the first rollup)
  bars per session → the last session's rows as a table → best-per-field line →
  foot: `+ Row` / `Repeat <day>` / `Fields`.
- game: the lane (session blocks) → results list → foot: `New match`.
- project: a month ruler from start to due with the region, milestones and
  the playhead (150px) → one `Pace` row (`Behind · 56% done`) → the steps
  list (number, diamond, name, note, date; no header row) under a head whose
  words are `Reorder · Edit list` → the linked-step note → foot: `Mark step n
  done` / `Add a step`. The count lives in the head figure alone, the due
  date and its run-out in the spec line alone.

Every solo ends with a `Settings ›` row that opens the track settings (§G
"Settings"). The GRAIN "Full spec" link becomes the Spec section of Settings.
On desktop the inspector holds the spec lines only ("This week" is the body's,
once); on a phone there is no inspector at all.

**Sessions (feed) — `Feed-Timeline.dc.html`, `Feed-Log.dc.html`,
`Desktop-FeedLog.dc.html`.** Timeline: an hour ruler 06–24, one track per person
(you first, then followed accounts with activity today), marks in ink only
(block = timed session, tick = a logged figure, flag = a note or row — the
marks the Tracks board draws, so no legend), the selected mark's block under
the lanes on phone only while one is selected. Log: §F.
Scope words `Global · Following · Discover` in the 32px row under the top bar;
Discover renders the existing discovery list as `Line`s with a `Save` word.
"Dark until the consumer deploys" states use `Empty` with the existing copy.

**You (profile) — `Profile.dc.html`.** Top bar `‹ Back` / `PROFILE` for others,
`YOU` for yourself. Header: square avatar 56px (initial fallback), name 20px,
handle, bio, then the counts line (Level n · rank word · followers · following).
"Their tracks · week 38" mini multitrack (`--lane-s`, public tracks only) then
"Recent" lines. Foot for others: `Follow` / `Invite to a league` / Report ·
Block words. For yourself the foot is `Edit profile` and the top of the page
carries three rows: `Notifications · n ›`, `Settings ›`, `Paper · Day | Night`
(the theme words). The bell, theme toggle and settings cog leave the chrome.

**Leagues — challenges and the leaderboard.** The existing views restyled:
a league is a `Row` group with rank, name, total, pace; the leaderboard is the
same table; a league's detail is its record page with the standings and its
actions (join · bind · invite) in the dock's action row; `+ League` is the
dock's action row on a phone and the desk foot's button on desktop. Design in
the spirit of `Feed-Log.dc.html` lines; keep all behaviour.

**Charts (insights).** Dashboards as sections; each widget is a `Timeline`
(`mini`) or the existing D3 chart redrawn in ink/dim/`--hr` with the track's
label for the series and no other colour; a `Share to Bluesky` word per widget;
`+ Report` is the dock's action row on a phone and the desk foot's button on
desktop.

**New track — `New-1-Kind.dc.html`, `New-2-Tune.dc.html`, `New-3-Goal.dc.html`,
`New-Spec.dc.html`.** A page (`/trackers/new`) with the tab row hidden:
`Cancel` / `‹ Back` in the bar, the primary in the dock's action row, and the
three step words `KIND · TUNE · GOAL` in the dock's word row, each a way to go
there (on desktop they sit in the bar's centre and the primary in the desk
foot). Step 1: option
rows grouped by substrate, each with a 96×32 mini lane drawing its mark in grey;
`Paste a spec ›` and `Connect a collection ›` under them; foot `Next: tune it`.
Step 2: a live 72px lane preview at the top (name, unit and label update as you
type; sample figures), then rows Name · Unit · Step · Quick figures · Tape label
(`Swatches`) · Description · Visibility (words + the honest note); foot `Create
without a goal` / `Next: a goal`. Step 3: the preview with the pace line, the
goal kinds as rows (the chosen one expands with Target / Count / Every word
rows and the "That is 2.9 km a day" line); foot `Create track`. The spec path:
a `mt-textarea`, the "9 of 10 lines understood" line, the read-back lane and
key: value grid; foot `Create from spec`. Per-substrate step 2 rows follow the
existing config components' fields (categories for time, vocabulary for choice,
fields/rollups for dataset, milestones for project, format for game), restyled
as rows and word rows.

**Track settings — `Settings.dc.html`, `Settings-Goal.dc.html`,
`Settings-Fields.dc.html`, `Settings-Categories.dc.html`.** Sections
`Details · Input · Goal · Sharing · Social · Connection · Spec · More`, each row
per the artboard; `Input method` and `Step`/`scale` rows carry `LOCKED` once
entries exist with the note under them. `More` holds Archive · Export · Delete
(with the entry count; the confirm opens in place under the Delete row and the
dock's action row becomes `Keep it · Delete Run and 71 entries`, the count in
the button). `Done` is the action row otherwise. The three editors are pages of
their own — `/…/edit/goal`, `/…/edit/fields`, `/…/edit/categories` — with
`‹ Settings` in the bar and Save in the action row. The goal editor: the last
four periods as bars with the goal line, the kind as
outlined word buttons (the chosen one 2px), Target as a `Scrub`, Count and
Every as word rows, the "Reads as …" line with the standing so far, `Remove
the goal` text. Fields: rows with a `move` handle word, type tag, `Edit`;
rollups. Categories: the this-week split bar; tint swatch, name, session
count, this week's time, `Edit` (the rename and Remove open in place); the
`+ Add a category` row; one note ("Removing a category keeps its sessions").
Both runs are ordered by the `Reorder` word at their head (§C.4), never by
words on the rows. Neither editor opens on a lede, and neither repeats a row
that lives on the settings page (the goal, the start-with behaviour) — §I.

**App settings (You › Settings).** The existing sections as `Section`s of
rows: Support the app, Sharing, Referrals, Moderation (default engagement,
blocked accounts), Private spaces and Groups (atproto Spaces — `SpacesSection`:
the private space as one row, each group as a row opening `SpaceMembersSheet`,
`New group` as the Groups section's action word; the caps word ALPHA is the
Private spaces section's note, never a coloured badge), Handedness (words),
Paper (Day · Night words), Colour scheme
(a row that says the scheme no longer changes the look; the twelve ids remain
selectable for the lexicon), Tab order (`NavOrderEditor` restyled as rows with
`move`), Achievements, Data (Download my data), Agent access, About (version).

A space is offered as **rows, never option cards**: `SpaceDestination` is a
`Section` ("Where it's saved" in the wizard, "Run it in" on a league) over a
`Group` whose chosen row wears `mt-row--on` and the word `Chosen`, with the
chosen option's own sentence and `SPACE_COPY.notEncrypted` **verbatim** in the
`mt-note` under the run. Every surface that offers a space prints that
sentence; nothing in the app ever calls a space encrypted or private from its
host (`docs/SPACES.md`). Where a space makes a setting inert — Visibility, the
engagement gate, auto-share to Bluesky — the row prints `LOCKED` and the
reason (rule 5) rather than offering a control with nothing to act on, and a
destination is **fixed at create**, so no settings row offers to move a track.
The Spaces surfaces add no class of their own: they are built from §B.3, §B.4
and §B.7 alone.

**Landing (logged out) — `Landing.dc.html`, `Landing-Log.dc.html`,
`Desktop-Landing.dc.html`.** The app is the page. `Login.jsx` sits outside the
shell and renders the chrome itself from the shell's own pieces (`TopBar`,
`Dock`, `.mt-desk-foot`, `Inspector`). Phone: top bar `TRACKER` at
the left and `WEEK 38 · SAMPLE` at the right; a one-line headline ("Your week,
across the screen." with one dim line under it); then the board, flush: the
same `Timeline` the home screen draws, at week zoom, over the **sample week**
(`utils/landingSample.js` — seven tracks, one of every substrate, in the
store's own record shapes, dated relative to now, with a clock running on
Reading for 42 minutes), `decorative` (the marks are a picture, the labels
open nothing), the ruler headed `SAMPLE WEEK`, the playhead at the real now
ticking once a second; under it a 26px line with the day's count in caps
(`2 OF 3 KEPT SO FAR`) and `Read it as a Log ›`. Dock: action row = `Sign in`
(ink, where Stop sits) · the two quiet lines `Sample week / See your own` ·
`Create an account` (line, where + Mark sits); word row = the section words
`Board · Log · Your data · Kinds`, links that move the page (the one the page
is at reads as chosen); no tab row. `Sign in` opens the `/sign-in` page (it
slides in like any page): `SIGN IN` in the bar, the handle `Field` with the
typeahead rows and `Create an account` sitting against the dock (`align:
bottom`), `How your data works` (text) and `Sign in` (ink) in the dock's
action row and `‹ Back` in its page row. `Create an account` opens
`/create-account`: the host rows (`PdsHostChooser`) the same way. Both are
the same pages on desktop (there the bar carries `‹ Back`), where the
inspector already holds the form. Under the board, each section a caps
`Section` head with a 22px title: **Log** (the same records read down —
yesterday and today, the real `Log`), **Your data** (`AtmosphereExplainer`
verbatim, so the landing and the wizard never disagree about the tiers),
**Kinds** (six rows, one per substrate: the mark in the value, the sentence in
the note), **Get started** (the open-source line and the two buttons again).
Desktop: no headline over the board; the top bar reads `TRACKER · WEEK 38 ·
MON 14 – SUN 20 · SAMPLE` at the left and the status line at the right; the
page is `flush insp`: the board (220px labels, every column dated) in the
column and the **inspector** holding `SIGN IN` — the headline, the sentence,
the form inline, then `In short` rows; the desk foot carries the open-source
line at the left and the section words at the right. The sample wears its
tape labels because the page names it as a sample week (the ruler, the top bar
and the transport all say so); on a Monday morning the board is a fresh week
with the playhead at its left edge, which is what the app looks like on a
Monday morning — rule 1 holds for the sample too. An auth error prints under
the headline on a phone and above the field on desktop, in `--neg`.

**Onboarding.** The existing steps as full-screen pages in the new vocabulary: option rows
(personas), `Row` lists (recommended tracks) with a mini lane per row. It replaces the
shell, so it draws the shell's chrome itself, to §C.3's phone rules: the bar only names
it (`GETTING STARTED · 1 OF 5`); the foot is the action row — the step's reading at the
left, the one ink action (`Next: how it works`, `Add 3 tracks`, `Start tracking`) at the
right — with a page row under it, `‹ Back` at the left once there is a step to go back
to and `Skip` at the right on every step until the outro, where the tracks are written
and there is nothing left to skip; and a short step sits against the foot, as a short
page sits against the dock. On desktop Skip sits in the bar at the left of the title, as
the wizard's Cancel does, and Back in the foot.

---

## H. Pages that used to be sheets

Every one of these is a route (`components/AppRoutes.jsx`), reached through an
`open*` in `state/uiStore.js` that navigates to it, drawn with
`components/PageFrame.jsx` (§C.3). The `*Sheet.jsx` file names are history:
the components are pages.

| page | route | what it is |
| --- | --- | --- |
| Mark (`QuickLogSheet`, `QuickLogEditor`) | `/quick-log`, `/quick-log/edit` | title `MARK · SAT 19`, one row per track: swatch, name, and the mechanic inline (`Scrub`/`Tapper`/words/`Jot`/`+ Row`/`Start`); the running clock pinned first. No action row: every mechanic writes when it settles. `Edit` in the bar opens the arrangement. |
| New track (`CreateTrackerSheet`) | `/trackers/new` | the wizard (§G): primary in the action row, step words in the word row, no tab row. |
| Solo (`RecordView`) | `/profile/:actor/:nsid/:rkey` | §G; the mechanic is the action row on a phone. |
| Settings (`RecordEdit` + `TrackerSettings`) | `…/edit` | `Done` in the action row; the delete confirm in place under its row with `Keep it · Delete …` taking the row. |
| Goal · Fields · Categories (`RecordEditSection`) | `…/edit/goal`, `…/edit/fields`, `…/edit/categories` | the editors, Save in the action row. |
| History (`HistorySheet`) | `…/history` | the Log for one track with `Add a past entry`. |
| Composer (list) · Form composer (dataset) · Time entry · Scorecard (game) | `…/log` (`RecordLog` picks by collection) | `mt-textarea` + title + images, foot `Write it` · fields as `Field` rows, foot `+ Row` · start/end as `Scrub`s over a 24h band, category words · rounds as rows, result words. The rkey to edit (or the row to repeat) rides the hint. |
| Log detail (`LogDetailSheet`) | `/log/entry` | the entry as a `Line` plus its text/images, `Edit · Delete` words. |
| Which track? (`ChooserPage`) | `/record`, `/log/past` | a short page of rows: which clock should run; which track takes a past entry (it then REPLACES itself with that track's composer or history, so Back returns to the Log). |
| Folder (`FolderSheet`) | `/folder/new`, the folder's record path | rows with `move`; members as toggle rows (yes/no words). |
| Notifications (`NotificationsSheet`) | `/notifications` | `Line`s grouped by day; `Mark all read` in the bar. |
| Activity detail (`ActivityDetailSheet`) | `/activity/:did/:rkey` | the mark's inspector block + replies as lines + a reply `Jot`. |
| Profile (`ProfilePage`) | `/profile/:actor[/:tab]` | the public profile; Follow · Invite to a league · Report · Block as the action row. |
| League (`ChallengeDetailSheet`), New league (`CreateChallengeSheet`) | the league's record path, `/challenges/new` | standings and the actions in the action row; the league wizard like the track wizard. |
| Reconcile timer (`ReconcileTimerSheet`) | `/timer/reconcile` | two candidate sessions as rows; `Keep this one` buttons. |
| Compose to Bluesky (`BskyComposeSheet`) | `/compose` | the post text in a `mt-textarea`, the link card as a row, `Post` in the action row. |
| Moderation · Report (`ModerationSheet`, `ReportSheet`) | `/moderate`, `/report` | the words Report · Block; the reason rows. |
| Achievements (`AchievementsSheet`) | `/achievements` | rows; the level as `.mt-fig`. A level-up is a TOAST (`Level 7 · Sapling`, `See it`), never a modal. |
| Edit profile (`EditProfileSheet`) | `/profile/edit` | the profile fields, Save in the action row. |
| Blocked accounts · New group · Members (`BlockedAccountsSheet`, `CreateGroupSheet`, `SpaceMembersSheet`) | `/settings/blocked`, `/settings/groups/new`, `/settings/spaces/members` | rows. |
| Report · Chart (Charts) (`DashboardSheet`, `WidgetSheet`) | `/insights/report`, `/insights/chart` | the report's fields; the chart's fields, Save in the action row. |
| Sign in · Create an account (`Login.jsx`) | `/sign-in`, `/create-account` | the landing's two ways in (§G "Landing"). |

A record in an atproto space (a private track, a group's league) has the
same pages under `/space/:authority/:type/:skey/:did/:nsid/:rkey[/…]`: the
address names the permissioned repo it lives in (`utils/sheetRoutes.js`,
`utils/spaceUri.js`), and nothing outside its membership can read it.

A page opened from inside the app is handed what its opener knew
(`location.state.hint`: a composer's rkey, a feed row, a compose payload) and
paints without a round-trip; the same page opened cold reads what it can from
the URL and, where the hint was the whole point, says so and offers Back. The
preview harness shoots any of them by path (`scripts/preview/README.md`).

---

## I. Copy rules

Caps labels are nouns: `WEEK 38`, `SOLO · TIME`, `NEW TRACK · 2 OF 3`. Buttons
are verbs with the object: `Stop 0:42`, `Mark step 6 done`, `Create from spec`.
Readings are figures with a unit and a scope: `14.2 of 20 km`, `2 h 44 wk`,
`3 of 8 today`. Misses are counted, never scolded ("2 of 6 so far"). Live values
carry the dot, not a word. Visibility copy stays honest: "Every record is public
on the network either way. Unlisted only keeps this track off the feed and your
profile."

**A line earns its place.** A sentence under a row, beside a section head or
on its own stays only when it changes what you do. Three kinds do:

- **a lock and its reason** — `LOCKED` and why, with the count ("Changing how
  a figure is read would re-interpret 10 stored entries");
- **a consequence the control cannot show** — an irreversible act and its
  count ("Deleting Run also deletes 10 entries"), a surprise ("Removing a
  category keeps its sessions", "Auto-sharing is paused for the whole app"),
  the honest sentence about public records once per screen that offers a
  visibility or engagement choice, and `SPACE_COPY.notEncrypted` wherever a
  space is offered;
- **a reading** — a count, a scope or a handle beside a head (`24 rows in
  all`, `as @handle`, `about 900 characters`, `3 of 8`).

**One fact, one place.** A reading is printed once per screen. A figure the
head carries (`5 of 9` steps, `6.1 of 20 km this week`) is not said again by
a row, a section note, the spec line or a percentage beside something else;
a count in the bar is not repeated in the word row; a level on the profile
card is not a row under it as well. When two places want the same fact, the
bigger one keeps it and the other is cut, and a second figure stays only
when it adds something (`56% done` beside the pace, `6 weeks left` beside
the due date).

Everything else is cut: what the row already says (the key and its words —
"How much one tap adds", "A row cannot be saved without it"), how the app is
built ("every setting is a row", "derived, never stored", "which thumb the app
reaches for", "the one colour in the app"), reassurance about internals
("nothing here runs code from the network", "the AppView drops them"), a
cross-reference to a setting that lives on another screen, and a second
sentence about the same thing on one screen. A section note is never a
slogan. The settings head is a reading — "Number · km · 71 entries since
Jun 2 · public" — and an editor page opens on its rows, not on a lede.

---

## J. Banned

A grep for each must return nothing under `src/`, `public/theme.css` or
`index.html` outside comments that explain the ban.

| banned | includes |
| --- | --- |
| Radius | any non-zero `border-radius` except `50%` on `.mt-dot`. No pills, no rounded avatars, cards or chips. |
| Shadow, blur, glass, gradient | `box-shadow` (an inset 1px outline is allowed via `outline`, not shadow), `filter`, `backdrop-filter`, `*-gradient`, translucent panels. |
| Accent | `--ac`, `--acs`, `--acw`, any "success" colour, colouring text with a label. |
| Status colour | green for kept, red for missed/behind. `--neg` is destructive confirm and error copy only. |
| Per-substrate colour | `--kind-*`, `SUBSTRATE_META[x].color`, tinted icons. |
| Icons doing a word's job | tab icons, a bell, a cog, chevrons in nav, a plus in a circle. Allowed marks: the record dot, the stop square, the milestone diamond, `‹` in a back link, `›` at the end of a row that opens something. |
| Widgets | `<input type="range">`, steppers, switches, star ratings, picker wheels, rings, FABs, `layoutId` pills, springs, bounce, `scale()` past 1. |
| GRAIN | `g-*` classes, `components/grain/*` imports, `--u`, `--fs-h1…`, `--sp-*`, the dock util shelf, the action cell, `CoreSample`, `Strata`, `Comb` as a rating comb (ratings are words or a step drag). |
| Monospace | none; two families only (Archivo, Archivo Narrow). |
| Emoji as UI | tracker `icon` emoji still exist in data; they render only in the solo head beside the name at 14px (a league's icon likewise in its sheet head) and nowhere in a lane, a line or a tab. The one other emoji on screen is the **equipped badge flair** (the reward the user chose to wear) beside a name at 12px and in the Achievements rows — it is content, not chrome. |

---

## K. Files and ownership

Stylesheet partials, one owner each, concatenated by `scripts/build-main-css.js`
in name order (the script reads the folder — nothing is hardcoded):

```
00-base.css      reset, fonts, root sizes, --scroll-buffer, keyframes (`mt-fade` and the four page-slide keyframes), the view-transition rules
01-type.css      mt-caps*, mt-h, mt-fig, mt-meta, mt-s, mt-m, mt-num, mt-copy, mt-ink/dim/neg
02-layout.css    mt-app, mt-page (--flush, --insp, --narrow), gutters, utilities (B.8), the desktop grid, mt-insp
03-chrome.css    mt-topbar*, mt-toggle, mt-status, mt-dock*, mt-pagefoot, mt-tab*, mt-desk-nav, mt-desk-foot, mt-clock-strip, focus mode
10-rows.css      mt-sec*, mt-row*, mt-group, mt-rule, mt-hr, mt-lock, mt-note, mt-opt*, mt-words, mt-word, mt-swatches, mt-sw*
11-controls.css  mt-btn*, mt-dot, mt-square, mt-input*, mt-textarea, mt-field*, mt-avatar
12-mechanics.css mt-scrub*, mt-tapper, mt-taps, mt-hold, mt-jot*
20-timeline.css  mt-tl*, mt-track*, mt-lane, mt-mark*, mt-playhead*, mt-paceline, mt-goalline, mt-dayrows
21-log.css       mt-log*, mt-line*, mt-notyet, mt-ledger*, mt-cell*, mt-corr
31-feedback.css  mt-toast*, mt-skel*, mt-empty*
40-screens.css   screen-specific geometry that no primitive owns (wizard preview, solo heads, feed legend, landing)
```

### K.1 The transition is complete

The rebuild landed in stages while the app kept building and booting. It is
finished, and this section is kept only so a reader of an old diff knows what
the staging scaffolding was and that none of it is left:

- The partials were created with an `m` prefix so they sorted after the GRAIN
  ones and won the cascade. The GRAIN partials are deleted and **the `m` is
  dropped**: the files carry the final names §K lists.
- `public/theme.css` ended with a `TRANSITION ALIASES` block defining the old
  GRAIN custom properties on Multitrack values. **It is gone.** There is no
  `--u`, `--hr2`, `--ac`/`--acs`/`--acw`, `--band`, `--neg-w`, `--sp-*`,
  `--fs-h1`, `--page-max`, `--header-h`, `--font-mono`, `--color-*` or
  `--kind-*` anywhere. A caller that wants one is the thing to fix; never
  re-add an alias.
- `src/components/grain/` is **deleted**, and so is `src/utils/grain.js`. Its
  pure helpers live in `src/components/mt/num.js` (`clamp`, `snapToStep`,
  `ratio`, `pct`, `pctStr`, `hhmm`, `initials`) and `src/components/mt/cx.js`;
  `useScrub.js` and `spec.js` are the only copies. `src/utils/motion.js` went
  with the animation library — `prefersReducedMotion` is
  `src/utils/geom.js`, and page and toast motion are CSS: the view-transition
  slide and the `mt-fade` keyframe (§A.5). `lucide-react`, `motion`,
  `@dnd-kit/core`, `@dnd-kit/sortable` and `@dnd-kit/utilities` are removed
  from `package.json`.
- `utils/timeline.js` imports only pure utils (`scale`, `duration`, `format`,
  `metrics`, `goals`, `analytics`, `tid`); never `services/` or `state/`.
- `mt/timeline/index.js` and `mt/log/index.js` are the engines' barrels; the
  primitive barrel `mt/index.js` does not re-export them.
- The bottom sheet is retired too (the pages conversion, §C.3): `mt/Sheet.jsx`,
  `30-sheet.css`, `TrackerDetailSheet.jsx`, `UserProfileSheet.jsx`,
  `RecordChooserSheet.jsx`, `LevelUpSheet.jsx`, `RecordPage.jsx`,
  `state/levelStore.js` and the shell's overlay mode are deleted. The
  `*Sheet.jsx` files that remain are pages that kept their file names.

Component ownership during the build: `src/components/mt/**` (primitives and
the timeline/log engines) is owned by the foundation; feature owners write
screens only and may add classes **only to `40-screens.css`** through their own
clearly delimited block (`/* ==== <area> ==== */` … `/* ==== end <area> ==== */`),
or ask for a primitive. Everything in
`src/components/*.jsx` was rewritten in place under the same file name unless
this document renames it; `TrackerCard.jsx`, the `CoreSample`-based views,
`Skeletons.jsx`, `Sheet.jsx`, `SwipeRow.jsx`, `Segmented.jsx`,
`TrackerGlyph.jsx`, `SubstrateIcon.jsx`, `NsidText.jsx`, `Crossfade.jsx` and
`FadeImg.jsx` are deleted.

---

## L. Preserved — do not break

`preferences.scheme` (12 ids), `preferences.hand`, `preferences.navOrder`,
`preferences.theme` (`light`/`dark`/legacy `system`), `preferences.autoShareEnabled`,
`preferences.defaultEngagement`, `preferences.onboardedAt`, `preferences.haptics`,
`preferences.quickLog`; `isSchemeUnlocked()` and the premium-scheme rewards
(they now unlock nothing visible, and the Settings row says so); every store
function's behaviour; the offline snapshot; the iOS sticky-dock mechanics
(`--scroll-buffer`, sticky not fixed, `overscroll-behavior`); the page router
(every open is a URL and Back unwinds it); focus moving to a new page and
`aria-live` on the toaster; haptics; the
per-day/TID rkey rules; the "Every record is public" honesty.

---

## M. Artboard index

| artboard | governs |
| --- | --- |
| `Main.dc.html` | the language: type, colour, marks, decisions |
| `Sheet.dc.html` | the direction sheet (rationale) |
| `Week.dc.html` | Tracks at week zoom, the dock |
| `Log.dc.html` | the personal Log |
| `Solo-Time.dc.html` | time solo (day rows, categories, sessions, transport) |
| `Solo-Project.dc.html` | project solo (month ruler, steps) |
| `Solo-Dataset.dc.html` | dataset solo (rows, volume, table) |
| `Profile.dc.html` | profile head, mini multitrack, recent, foot |
| `Feed-Timeline.dc.html` | Sessions as a timeline, legend, inspector block |
| `Feed-Log.dc.html` | Sessions as a Log |
| `Desktop-FeedLog.dc.html` | desktop feed Log with the inspector and reply box |
| `New-1-Kind.dc.html` … `New-Spec.dc.html` | the wizard; their foot is the dock's action row and their word row the step words (§C.3) |
| `Settings.dc.html`, `Settings-Goal.dc.html`, `Settings-Fields.dc.html`, `Settings-Categories.dc.html` | track settings and its editors |
| `Desktop-Timeline.dc.html` | desktop Tracks: track list, timeline, inspector, foot |
| `Desktop-Log.dc.html` | the desktop ledger |
| `Landing.dc.html` | the logged-out page: the headline, the sample week, the transport dock |
| `Landing-Log.dc.html` | the landing scrolled: the same week as a Log, the data rows |
| `Desktop-Landing.dc.html` | the desktop landing: the board, the sign-in inspector, the desk foot |
