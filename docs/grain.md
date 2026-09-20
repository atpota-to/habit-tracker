> # ⚠ RETIRED
>
> **GRAIN was superseded by MULTITRACK. Nothing in this file describes the
> current app.** The final sweep deleted every line of it: `src/components/
> grain/*`, `src/utils/grain.js`, the fifteen `g-` stylesheet partials and the
> GRAIN token block of `public/theme.css` are gone, no `g-` class is served,
> and the tokens it names (`--u`, `--ac`/`--acs`/`--acw`, `--hr2`, `--sp-*`,
> the `--fs-*` rem ladder, `--color-*`, `--kind-*`) no longer exist. The unit
> system, the core sample, Strata, the rating comb, the dock's util shelf and
> its action cell went with them. The two things that survived are mechanics,
> not looks, and they moved: the pointer engine is
> `src/components/mt/useScrub.js` and spec text is `src/components/mt/spec.js`.
>
> **The binding design contract is now [`multitrack.md`](./multitrack.md)**,
> with the artboards in [`multitrack/artboards/`](./multitrack/artboards/) as
> the reference. Build against those; do not follow anything below.
>
> This file is kept as the record of a real design era — it is the only place
> the reasoning behind the mechanics (why the row is the control, why a tap
> must never commit, why a spec is text) is written down. Read it as history,
> never as instruction. [`grain-rig.html`](./grain-rig.html) is kept beside it
> for the same reason: its pointer-event behaviour is still what `useScrub`
> implements.

---

# GRAIN — the design contract

The original head follows.

**Status: binding.** Every agent converting this app builds against this document
literally. If something you need is not in here, it does not exist yet — ask for the
contract to be amended rather than inventing a class, a token or a component.

Grain replaces **the Observatory** (`docs/observatory.md` — now historical, do not
follow it). The working reference for the six input mechanics is
`docs/grain-rig.html`: real, tested pointer-event code. Its **behaviour** is
normative. Its **class names are not** — this document renames every class with a
`g-` prefix (see §0.3) so Grain can land alongside the old stylesheet without
collision.

---

## 0. The five rules, restated as engineering constraints

1. **THE UNIT.** `--u: 28px`. Every vertical measure is `1u`, `2u` or `4u`.
   Read-only rows are `1u`. **Interactive rows are `2u` (56px)** because 28px is
   under the 44px touch minimum. This is non-negotiable and was found by building
   the rig.
2. **HAIRLINES CARRY ALL STRUCTURE.** A 1px `--hr` line is the only separator.
   No cards, no panels, no glass, no `backdrop-filter`, no `box-shadow`, no
   gradients, no blur. `border-radius: 0` everywhere. Circles exist only as
   tap-dots (`.g-taps i`) and pulse rings (`.g-pulse`).
3. **ONE ACCENT.** `--ac` appears **only** on: a derived value (a rollup, a
   percentage, a goal status), a live value (a running clock, the value under
   your finger), or a target notch. Never on chrome. Never on an inactive nav
   item. Never on an active nav item (nav is chrome). Never on an ordinary row's
   border. `--neg` (semantic red) is for destructive and error only. **There is
   no success green** — a met goal is a *derived* value, so it reads in `--ac`.
4. **ONE TYPE FAMILY.** One system sans, weights `400 / 600 / 700`,
   `font-variant-numeric: tabular-nums` globally. **No monospace.** The old
   mono-for-all-data instrument voice is retired. Small labels are the same sans,
   uppercase, `.61rem`, `letter-spacing: .16em`, `--dim`.
5. **DENSITY IS A RECORD, NOT A PERMISSION LEVEL.** Nothing is gated, hidden
   behind a usage threshold, or "unlocked" by activity. Every configuration option
   is reachable from the first second. Every tracker/detail/settings screen must
   expose a **Full spec** link (`.g-spec-link`) to its complete `SpecList`.

### 0.1 The row is the control

No widget is ever added to a row. There are **no steppers, no sliders, no star
ratings, no picker wheels, no switches**. The row you read is the row you touch.
A toggle is a row that flips. A rating is a comb the width of the row. A number is
a scrub along the row itself.

### 0.2 Ownership model (15 agents, parallel)

- **Stylesheet partials (§E) have exactly one owner each.** Feature agents write
  JSX only.
- **The class vocabulary (§C) is closed.** You may only use classes listed there.
- If a screen needs geometry the vocabulary cannot express, use an inline `style`
  containing **geometry properties only**: `display`, `grid-template-*`, `gap`,
  `order`, `flex`, `width`, `min-width`, `max-width`, `height`, `margin`,
  `padding`, `text-align`, `position`, `inset`, `left/right/top/bottom`,
  `transform`. Values must come from the spacing/unit tokens (`var(--sp-3)`,
  `calc(var(--u) * 2)`).
- **Forbidden in inline styles and in any new CSS outside the owned partials:**
  `color`, `background`, `background-color`, `border*`, `border-radius`,
  `box-shadow`, `filter`, `backdrop-filter`, `font-family`, `font-size`,
  `font-weight`, `letter-spacing`, `opacity` used as a visual style.
- Amending the vocabulary = edit this document **and** the owning partial, in one
  change, by the partial's owner.

### 0.3 Rig class → Grain class

`docs/grain-rig.html` is the mechanics reference; use these names in the app.

| rig | Grain | rig | Grain |
| --- | --- | --- | --- |
| `.u` | `.g-u` | `.strata` | `.g-strata` |
| `.u2` | `.g-u2` | `.strata i.on/.sel` | `.g-strata i.on/.sel` |
| `.u.t` / `.u.n` | `.g-u--top` / `.g-u--bare` | `.jot` | `.g-jot` |
| `.row` | `.g-row` | `.jot .gut` | `.g-jot-gut` |
| `.k` / `.v` | `.g-k` / `.g-v` | `.jot input` | `.g-jot-in` |
| `.v.ac` / `.v.q` | `.g-v--ac` / `.g-v--q` | `.jot.done` | `.g-jot--done` |
| `.hd` | `.g-label` | `.chip` | `.g-chip` |
| `.drag` | `.g-scrub` | `.chip[aria-pressed=true]` | `.g-chip--on` |
| `.drag.tapper` | `.g-tapper` | `.chip.warn` | `.g-chip--ghost` |
| `.fill` / `.fill.live` | `.g-fill` / `.g-fill--live` | `.logline` | `.g-u` (1-unit row) |
| `.mark` / `.mark.end` / `.mark.ghost` | `.g-mark` / `.g-mark--end` / `.g-mark--ghost` | `.empty` | `.g-empty` |
| `.float` / `.float.on` | `.g-float` / `.g-float--on` | `.out` | `.g-lede` |
| `.scrubwrap` | `.g-scrubwrap` | `.ask` | `.g-lede` |
| `.comb` / `.combwrap` | `.g-comb` / `.g-combwrap` | `.mh h2` | `.g-h2` |
| `.taps` / `.pulse` | `.g-taps` / `.g-pulse` | `.for` | `.g-label` |

---

## A. Tokens

All tokens live in **`public/theme.css`** (rewritten from scratch — every
`--sky-*`, `--glow-*`, `--shadow-*`, `--kind-*` original definition is deleted).
`public/theme.css` loads before `public/main.css`.

### A.1 Grain primitives

Defined on `:root` (day fallback, so first paint before `initTheme` is correct)
and overridden by `:root[data-theme-mode='dark']`.

| token | day | night | purpose |
| --- | --- | --- | --- |
| `--u` | `28px` | `28px` | THE UNIT. Every vertical measure is a multiple. |
| `--pa` | `#DEDCD6` | `#1C1D1B` | Paper. The only background colour in the app — the chrome bands (`--band`: the dock's nav band and the sticky action bars) are the single exception, and they are the `--pr` wash over this, not a second surface colour. |
| `--tx` | `#1D1F1E` | `#E3E1D9` | Ink. Primary text, filled marks, primary button fill. |
| `--dim` | `#5D5F5B` | `#8B8C85` | Secondary ink. Labels, keys, timestamps, inactive nav. **Both values clear WCAG AA 4.5:1 on their paper** (day 4.71:1, night 4.99:1) — this token carries every `.g-label` and every `.g-sub`, which are normal-size text. The original day `#6F716C` measured 3.6:1 and failed; never lighten it back. Against `--tx` (12.1:1 on paper) the day dim is 2.57:1, so the two inks stay clearly ranked. |
| `--hr` | `#C5C3BC` | `#33342F` | Hairline. Every separator and ordinary border. |
| `--hr2` | `#ADAAA1` | `#4A4B44` | Strong hairline. Button/chip/input borders, comb teeth at rest — and the opening edge of a `--band` chrome surface (the dock band, the action bars): a rule separating surfaces outranks a rule separating rows, and `--hr` sits within a few RGB points of the band. |
| `--ac` | `#2E4A6B` | `#86A9CE` | The accent. Derived / live values and target notches ONLY. |
| `--acs` | `rgba(46,74,107,.13)` | `rgba(134,169,206,.16)` | Accent wash — scrub/band fills. |
| `--acw` | `rgba(46,74,107,.30)` | `rgba(134,169,206,.34)` | Accent weak — accent-tinted hairlines on live rows. |
| `--pr` | `color-mix(in srgb, var(--tx) 6%, transparent)` | `color-mix(in srgb, var(--tx) 8%, transparent)` | Press / hover wash on interactive rows and buttons. Its resting use is `--band` below. |
| `--band` | `color-mix(in srgb, var(--tx) 6%, var(--pa))` | `color-mix(in srgb, var(--tx) 8%, var(--pa))` | The `--pr` wash **composited over paper — opaque** — and the whole licence for a resting surface that is not paper: **chrome bands only** — the dock's nav band (`.g-dock-main::before`) and the sticky action bars (`.g-form-foot`/`.g-sheet-foot`), so the layer a thumb operates reads as a bar with depth rather than more page. Opaque because content scrolls beneath a sticky bar and the translucent wash would ghost it through. A wash is not a panel: nothing in the page body may take one at rest. |
| `--neg` | `#A6372A` | `#E0806F` | Semantic red. Destructive + error ONLY. |
| `--neg-w` | `rgba(166,55,42,.12)` | `rgba(224,128,111,.16)` | Destructive wash. |
| `--scrim` | `rgba(29,31,30,.42)` | `rgba(0,0,0,.58)` | Sheet backdrop. Flat colour — never blurred. |

Day is `:root` and `:root[data-theme-mode='light']`; night is
`:root[data-theme-mode='dark']`. `color-scheme: light` / `dark` accompanies each.

### A.2 Scheme accent seeds — PRESERVED lexicon values

`preferences.scheme` is a lexicon enum; **no id may ever be deleted**. In Grain a
scheme changes **only the accent hue**. Paper, ink, dim and both hairlines are
constant across all twelve schemes.

Each `[data-color-scheme='<id>']` block sets four seeds and nothing else:

```css
[data-color-scheme='sky'] { --ac-h: 212; --ac-s: 41%; --ac-l-day: 30%; --ac-l-night: 67%; }
```

The mode blocks derive the accent triplet:

```css
--ac:  hsl(var(--ac-h) var(--ac-s) var(--ac-l-day));
--acs: hsl(var(--ac-h) var(--ac-s) var(--ac-l-day) / .13);
--acw: hsl(var(--ac-h) var(--ac-s) var(--ac-l-day) / .30);
/* dark block uses --ac-l-night and .16 / .34 */
```

| id | label | `--ac-h` | `--ac-s` | `--ac-l-day` | `--ac-l-night` | unlock |
| --- | --- | --- | --- | --- | --- | --- |
| `sky` | Sky (**default**) | 212 | 41% | 30% | 67% | free |
| `indigo` | Starlight | 245 | 34% | 34% | 70% | free |
| `violet` | Twilight | 278 | 30% | 36% | 72% | free |
| `ocean` | Moontide | 192 | 38% | 28% | 64% | free |
| `emerald` | Verdant | 152 | 32% | 26% | 62% | free |
| `rose` | Afterglow | 342 | 34% | 34% | 72% | free |
| `amber` | Ember | 28 | 44% | 32% | 62% | free |
| `slate` | Mist | 215 | 12% | 32% | 68% | free |
| `sunset` | Horizon | 12 | 46% | 34% | 68% | Lv 3 |
| `nebula` | Nebula | 300 | 32% | 34% | 72% | Lv 6 |
| `aurora` | Aurora | 168 | 36% | 26% | 62% | Lv 10 |
| `gold` | Solstice | 42 | 48% | 30% | 60% | Lv 16 |

`sky`'s seeds reproduce the exact spec hexes `#2E4A6B` / `#86A9CE`. `--sky-filter`
is **deleted** — schemes no longer change "the world", only the signal.

`src/constants/schemes.js` gains `accent: { h, s, lDay, lNight }` per scheme and
keeps `id`, `label`, `unlockLevel`, `DEFAULT_SCHEME = 'sky'`,
`isSchemeUnlocked()` **unchanged**. The picker renders its swatch from `accent`
via inline style on `.g-scheme-dot` (a **14px square**); the legacy `swatch` hex
field stays for compatibility and is not read.

### A.3 Type

| token | value | purpose |
| --- | --- | --- |
| `--font-sans` | `ui-sans-serif, system-ui, -apple-system, 'Segoe UI', Roboto, Helvetica, Arial, sans-serif` | The only family. |
| `--fs-micro` | `.64rem` | Jot-gutter timestamps, dense meta. |
| `--fs-label` | `.61rem` | The caps label (`.16em` tracking, 600, `--dim`). |
| `--fs-tiny` | `.72rem` | Chips, table headers. |
| `--fs-k` | `.82rem` | Row key / left side. |
| `--fs-lede` | `.84rem` | One-sentence explanatory text. |
| `--fs-v` | `.88rem` | Row value / right side (600). |
| `--fs-body` | `.94rem` | Paragraph body, inputs. |
| `--fs-h3` | `.98rem` | Sub-heading (600, `-.01em`). |
| `--fs-h2` | `1.12rem` | Section heading (700, `-.025em`). |
| `--fs-h1` | `1.5rem` | Page title (700, `-.035em`). |
| `--fs-hero` | `2rem` | The one big number on a detail screen (700, `-.04em`). |

`body { font-size: 15px; line-height: 1.55; font-variant-numeric: tabular-nums; }`.
Rows override to `line-height: 1` (flex-centred). Only weights 400, 600, 700 exist.

### A.4 Space, size, motion

| token | value | purpose |
| --- | --- | --- |
| `--sp-1` | `2px` | Hairline-adjacent nudges. |
| `--sp-2` | `4px` | Icon/label gap. |
| `--sp-3` | `7px` | Inline gap (`u/4`). |
| `--sp-4` | `14px` | Block gap (`u/2`). |
| `--sp-5` | `28px` | Section gap (`1u`). |
| `--sp-6` | `56px` | Major break (`2u`). |
| `--gut` | `16px` | Page side gutter. Matches the existing `.page` grid. |
| `--jot-gut` | `calc(var(--u) * 2)` | The permanent margin-jot timestamp column. **2u, not 44px** — a 12-hour stamp ("2:05 PM" ≈ 40px at `--fs-micro`) had 35px of usable gutter and wrapped to two lines on every row of a timeline, dragging the jot rows to 45/47/65/108px. |
| `--tap` | `44px` | Minimum touch target. Still the floor for a control that is a *mark* (`.g-btn--icon`, `.g-chip`); anything that sits in the row rhythm is `2u`. |
| `--page-max` | `680px` | Page content max-width. |
| `--dock-h-base` | `calc(var(--u) * 2 + var(--tap))` | 100px — the dock's own box: the util tool **shelf** (`--tap`, 44px) + main row (2u). The util row was 1u, but its three children are real buttons at the 44px floor: they overhung the dock's own top hairline by 8px and `elementFromPoint` above the dock returned the bell, not the page row — the same tap-swallowing failure recorded for the old floating clock chip. It was then 2u (rule 7 pads the target), which fixed the overhang but padded 12px of dead paper into permanent chrome. The shelf now sits at the floor itself: its children are the 44px *marks* §B.6 already excepts (`.g-btn--icon`, named for exactly this cluster), the shelf hugs them, and nothing crosses the dock's border. |
| `--dock-h` | `var(--dock-h-base)` | The whole bottom BAND every page reserves (`.g-page` bottom padding) and the toaster floats above. `:root[data-clock='running']` grows it by `2u` so the running-clock strip is reserved in the layout instead of floating over the page. |
| `--scroll-buffer` | `24px` | Permanent overflow so iOS never reflows the sticky dock. **Keep — load-bearing.** |
| `--header-h` | `env(safe-area-inset-top)` | There is no top chrome. Set on `.g-app`. |
| `--ease-out` | `cubic-bezier(0.22, 1, 0.36, 1)` | The only easing. |
| `--dur-1` | `60ms` | Mechanic feedback (tooth rise, strata select). |
| `--dur-2` | `120ms` | Value/opacity changes. |
| `--dur-3` | `180ms` | The longest transition permitted, except sheets. |
| `--dur-sheet` | `300ms` | Sheet slide only. |

**Animatable properties (exhaustive):** `opacity`, `transform: translate*`,
`width`, `height`, `background-color`, `color`, `border-color`. Nothing else.
No `filter`, no `blur`, no `scale` past 1, no bounce, no springs.
`@media (prefers-reduced-motion: reduce)` clamps all durations to `0.001ms` and
disables `.g-pulse--go`.

### A.5 Z-index scale

| layer | z | |
| --- | --- | --- |
| page content | `0` | |
| `.g-row` above a `.g-fill` | `1` | |
| `.g-float` | `4` | the value bubble |
| `.g-dock` | `20` | |
| `.g-clock-chip` | `30` | |
| `.g-sheet-scrim` | `40` | |
| `.g-sheet-layer` | `41` | |
| `.g-toaster` | `60` | |

### A.6 App-wide compatibility aliases

**Keep these names.** Non-visual code across the app reads them; remapping means
that code keeps working. Declared once on `:root` after the Grain primitives, in
both modes. **New Grain code must use the Grain primitives, never these aliases.**

| alias | remapped to | note |
| --- | --- | --- |
| `--color-bg` | `var(--pa)` | |
| `--color-bg-elevated` | `var(--pa)` | there is no elevation |
| `--color-surface` | `transparent` | there are no panels |
| `--color-surface-2` | `var(--pr)` | press wash |
| `--color-surface-3` | `var(--pr)` | press wash |
| `--color-border` | `var(--hr)` | |
| `--color-border-strong` | `var(--hr2)` | |
| `--color-border-accent` | `var(--acw)` | |
| `--color-text` | `var(--tx)` | |
| `--color-text-secondary` | `var(--dim)` | Grain has two inks, not three |
| `--color-text-muted` | `var(--dim)` | |
| `--color-accent` | `var(--ac)` | |
| `--color-accent-strong` | `var(--ac)` | |
| `--color-accent-soft` | `var(--acs)` | |
| `--color-on-accent` | `var(--pa)` | |
| `--color-data` | `var(--tx)` | charts are ink |
| `--color-data-soft` | `var(--hr)` | |
| `--color-positive` | `var(--tx)` | no green; a met goal is `--ac` (derived) |
| `--color-positive-soft` | `transparent` | |
| `--color-on-positive` | `var(--pa)` | |
| `--color-negative` | `var(--neg)` | |
| `--color-negative-soft` | `var(--neg-w)` | |
| `--color-on-negative` | `var(--pa)` | |
| `--color-warning` | `var(--dim)` | warnings are quiet, not amber |
| `--color-warning-soft` | `transparent` | |
| `--color-success` | `var(--tx)` | |
| `--color-error` | `var(--neg)` | |
| `--color-input-bg` | `transparent` | |
| `--color-input-border` | `var(--hr2)` | |
| `--color-ring-track` | `var(--hr)` | |
| `--color-skeleton` | `var(--hr)` | |
| `--color-skeleton-highlight` | `var(--hr2)` | |
| `--color-overlay` | `var(--scrim)` | |
| `--radius-sm` `--radius` `--radius-lg` `--radius-pill` `--radius-tile` | `0px` | all five |
| `--shadow-sm` `--shadow` `--shadow-lg` | `none` | |
| `--glow-accent` | `none` | |
| `--font-mono` | `var(--font-sans)` | **deprecated alias.** Never reference in new code. |
| `--kind-*` (`-number/-time/-list/-dataset/-project/-game/-habit/-target/-average/-logbook`, `-neutral`, and every `*-soft`) | `var(--dim)` / `transparent` | per-substrate colour is retired; aliases exist only so straggler call sites compile |

**Deleted with no alias — any reference is a build error to fix:** every
`--sky-*` (`--sky-0..3`, `--sky-horizon`, `--sky-horizon-a`, `--sky-stars`,
`--sky-sun`, `--sky-sun-color`, `--sky-lum`, `--sky-cloud`, `--sky-cloud-soft`,
`--sky-filter`, `--sky-pan`), `--dock-ink`, `--scheme-h`, `--scheme-s`,
`--scheme-ch`, `--scheme-on`, `--accent-h*`, `--accent-s*`, `--accent-l-*`,
`--on-accent-*`, `--k`.

### A.7 Root attributes

| attribute | on | values | Grain behaviour |
| --- | --- | --- | --- |
| `data-theme-mode` | `<html>` | `light` \| `dark` | Day / night paper. Set by `utils/theme.js`. |
| `data-color-scheme` | `<html>` | the 12 ids in A.2 | Accent hue only. |
| `data-hand` | `<html>` | `left` \| `right` | Mirrors the dock's action cell + util cluster. |
| `data-ui-style` | `<html>` | `default` \| `anisota` | **Retained for the preferences enum; no CSS keys off it.** Grain is the only style. `constants/uiStyles.js` keeps its ids unchanged. |
| `data-clock` | `<html>` | `running` (or absent) | Set by `RunningClockChip` while a Time session runs. Grows `--dock-h` by `2u` so the clock strip has reserved space in the dock band. Presentation only — the clock's source of truth is the `…tracker.timer` PDS singleton. |

**The theme choice is two-state** — Day or Night, one tap between them; the
`auto` option is retired from every surface (the dock toggle and the Settings
segmented control both offer exactly two cells). `'system'` survives only as a
**legacy stored value** (the preserved `preferences` lexicon enum; old devices'
synced records): it means *no pin*, and an unpinned account gets the clock's
paper (light `08:00–18:30` local) until its first explicit choice pins one.
`utils/theme.js#initTheme` must keep its existing contract: when no pin is
stored it sets `data-theme-mode` **without writing localStorage** (a persisted
clock-derived mode would silently freeze the unpinned default), and
`refreshAutoTheme` keeps an unpinned account's paper on the clock while the
app stays open — a pinned mode is never touched.

---

## B. The unit system

```
1u  =  28px   read-only row, section head, table row, chart axis strip
2u  =  56px   INTERACTIVE row (scrub, comb, tap, band, jot, toggle, nav tab, button row)
4u  = 112px   a hero readout, a chart block, a core-sample band with label
```

**Rules**

1. Any row a finger can act on is `2u`. No exceptions. `1u` rows may be *links*
   (whole-row navigation) only when they sit in a scrolling list where the target
   is unambiguous and the row also carries a `.g-chev`; prefer `2u`.
2. Section vertical rhythm: blocks are separated by `--sp-5` (`1u`) or by a
   hairline, never both.
3. Horizontal padding inside a row is `--gut` when the row is full-bleed, `0`
   when the row sits inside an already-guttered container. `.g-u--flush` removes it.
4. A row's bottom hairline is its separator. The **last** row in a `.g-group`
   drops it (`.g-group > :last-child { border-bottom: 0 }`). Use `.g-u--top` to
   open a group.
5. Charts are sized in units: `--chart-h` defaults to `calc(var(--u) * 4)`;
   sparkline strips are `1u`; the core sample is `1u` of cells.
6. Nothing between `1u` and `2u` exists. Do not write `height: 40px`. **This
   binds controls as well as rows:** `.g-btn` (every size), `.g-seg`, `.g-jot`
   and `.g-toast` are `2u`, because a 44–47px control standing between 56px rows
   aligns with nothing — a section head with an action measured 45px, a
   segmented control 46px beside a 56px input, a jot row 47px. The two
   exceptions are the controls that are *marks* rather than rows —
   `.g-btn--icon` and `.g-chip` — which stay at the 44px floor so a cluster of
   them (a sheet head, the dock's util row) still fits a 320px screen. Where an
   icon button shares a line with a 2u control (the action bar) it squares up to
   2u. A head that carries a `.g-btn` gives back its own padding and hairline so
   the block still measures exactly 1u/2u. A `.g-btn` **nested inside a `.g-u2`
   row** is a mark on the 44px floor too (`.g-u2 .g-row .g-btn`): at 2u its
   border fused with the group hairlines above and below — the row, not the
   button, carries the grid.
7. **The 44px floor is absolute and applies to every control, not just rows.**
   Buttons, chips, segmented cells, the clock chip and every drag surface
   (`.g-combwrap`, `.g-strata`) are ≥ `var(--tap)` in their smaller dimension.
   A control may *look* small — thin teeth, a 3px sediment bar, a 14px mark —
   but the box a finger lands on never is. Where the ink and the target
   disagree, pad the target; never shrink it.

---

## C. The CSS class vocabulary

This is the API. **Agents may use only these classes.** `MARKUP` states what the
class expects; deviating breaks the mechanic.

### C.1 Layout

| class | renders | markup |
| --- | --- | --- |
| `.g-app` | Root shell. `flex column`, `min-height: calc(100dvh + var(--scroll-buffer))`, `background: var(--pa)`, sets `--header-h`. `data-dock="none"` (an attribute, keeping the vocabulary closed) marks a **dockless shell** — login, onboarding: `.g-page` drops the reserved dock band from its bottom padding (safe area + 1u remain), since a sticky `.g-form-foot` is a flex sibling that never overlays content and the reservation was ~100px of dead paper above every wizard footer. | `<div class="g-app">` wrapping `<main class="g-page">` + `<nav class="g-dock">`. |
| `.g-page` | Page container: `max-width: var(--page-max)`, centred, `padding: calc(var(--sp-4) + env(safe-area-inset-top)) var(--gut) calc(var(--dock-h) + env(safe-area-inset-bottom) + var(--sp-5))`, `flex: 1 0 auto`. | `<main class="g-page">` |
| `.g-page-head` | Page title block: **2u** min, bottom hairline, centred. ONE block: `.g-page-head-main` (the title with its `.g-page-note` stacked directly beneath) left, `.g-page-actions` right. It was 4u and bottom-aligned, which bought 76px of blank paper above the title on every screen — and the note then sat as a separate paragraph *below* the hairline, spending another ~1u of chrome while the head's right half stood empty. Name + state now read in one glance and the tools sit beside them. A `.g-btn` inside it takes `2u − --sp-3 − 1px` so the block still measures 2u (`.g-btn--icon` keeps its 44px square). | `<header class="g-page-head"><div class="g-page-head-main"><h1 class="g-h1">…</h1><p class="g-page-note">…</p></div><div class="g-page-actions">…</div></header>` |
| `.g-page-head-main` | The title + note column (+ an optional `.g-page-meta` record line under them): `flex column; gap: var(--sp-1); min-width: 0; flex: 1 1 auto`. | |
| `.g-page-actions` | The head's tool cluster: `flex; align-items:center; gap: 0; flex: none`. **A RUN OF CELLS, not strewn glyphs** — an icon button here keeps the button's `--hr2` border (quiet drops it elsewhere) and packs at `margin-inline-start: -1px`, so neighbours share one hairline exactly as `.g-seg`'s cells and the dock's tabs do; a 16px glyph centred in a 44px target carries 14px of air each side, and without the boxes that air read as gap between three loose marks. A tool that is ON (`[aria-pressed='true']` — these toggle their chip strip open) fills with **ink**, like `.g-chip[aria-pressed]`; never the accent. A `.g-count` in the cluster keeps `margin-inline-end: var(--sp-3)`; a text `.g-btn` keeps `margin-inline-start: var(--sp-3)` and no box. | `<div class="g-page-actions"><button class="g-btn g-btn--quiet g-btn--icon" aria-pressed="false">…</button>…</div>` |
| `.g-page-note` | One dim sentence directly under the title, inside `.g-page-head-main` (margin 0 there — the column gap is the spacing; a standalone use keeps `margin-top: var(--sp-3)`). **No user text in it** — a tracker, folder or challenge name is of any length, and this line wraps the whole head and shoves the page down; count them and let the sections below do the naming. Replaces `PageGreeting`/`SkyKicker`. | `<p class="g-page-note">4 of 6 kept. 2 short.</p>` |
| `.g-page-meta` | The RECORD line: a strip, a third line in `.g-page-head-main` under the note (`flex; align-items:center; gap: var(--sp-3)`); a `.g-daydots` inside drops its 1u row height — nothing aligns to a row in a text column. A PICTURE, NOT A SECOND SENTENCE: the head carries one dim sentence and one mark, so the strip takes no count beside it (a `n of 7 days` caption under a note reading `0 of 1 kept.` is two scores of the same shape, one drawn and one not — the number goes in the `aria-label`). Home's week strip was a `This week` **section at the foot of the board**, read last if at all; the head already answers what day it is and how today is going, and the days behind today are that question one step out. | `<div class="g-page-meta"><div class="g-daydots" role="img" aria-label="5 of the last 7 days kept">…</div></div>` |
| `.g-sec` | A section: `margin-top: var(--sp-5)`. | `<section class="g-sec">` |
| `.g-sec-head` | 1u row: a `.g-label` left, optional action right. Bottom hairline. A range control may ride the head as its action (a trend section's 7d/30d/1y) — as a **compact** seg (`.g-seg--compact`, the preferred form: the head lands on `--tap` like any marks cluster), or a full 2u one with the same 2u−1px give-back a `.g-btn` gets. Either way the picker stops floating as its own 2u block between two sections. | `<div class="g-sec-head"><span class="g-label">…</span><button class="g-btn g-btn--quiet g-btn--sm">…</button></div>` |
| `.g-group` | A hairline-bounded run of rows. `border-top: 1px solid var(--hr)`; last child loses its bottom hairline. `data-top="false"` (emitted by `Group top={false}`) drops the top hairline — an attribute, not a class, so the vocabulary stays closed. | `<div class="g-group">` + `.g-u` / `.g-u2` children. |
| `.g-stack` | Vertical flow, `gap: var(--sp-4)`. For blocks, **not** for rows (rows carry their own hairlines and must not be gapped). A `.g-sec` inside a stack pays only the difference (`margin-top: --sp-5 − --sp-4`), so a stack→section seam totals exactly 1u instead of the off-grid 42px it used to measure on every detail sheet. | `<div class="g-stack">` |
| `.g-cols` | 2-column grid, `gap: var(--sp-4)`. **The count is a maximum, not a promise:** `repeat(auto-fit, minmax(min(150px,100%), 1fr))`, so it drops to one column at 320px rather than cutting a label. Children get `min-width: 0`. | `<div class="g-cols">` |
| `.g-cols-3` / `.g-cols-4` | 3- / 4-column grid, same gap, same `auto-fit` rule with a `136px` / `96px` floor. **Any grid whose cells hold a title plus a subtitle must have a real floor** — the onboarding persona grid at 3×120px hard-cut every title. | |
| `.g-spread` | `display:flex; align-items:center; justify-content:space-between; gap:var(--sp-3)`. | |
| `.g-inline` | `display:flex; align-items:center; gap:var(--sp-3); flex-wrap:wrap`. | |
| `.g-grow` | `flex:1; min-width:0`. | |
| `.g-bleed` | `margin-inline: calc(var(--gut) * -1)` — pushes a hairline or strip to the page edge. | |
| `.g-scroll-x` | Horizontal scroller: `overflow-x:auto; touch-action:pan-x; scrollbar-width:none`. | Wrap chip strips and wide tables. |
| `.g-hr` | A standalone 1px `--hr` rule, full width. | `<div class="g-hr" />` |
| `.g-hr--strong` | Same at `--hr2`. | |

### C.2 Rows — the core

| class | renders | markup |
| --- | --- | --- |
| `.g-u` | 1-unit row (28px). `display:flex; align-items:center; position:relative; border-bottom:1px solid var(--hr)`. | `<div class="g-u"><div class="g-row">…</div></div>` |
| `.g-u2` | 2-unit row (56px). Same, `height: calc(var(--u)*2)`. **Every interactive row.** | as above |
| `.g-u4` | 4-unit row (112px). Hero readouts and chart blocks. | |
| `.g-u--top` | Adds `border-top: 1px solid var(--hr)`. | modifier on `.g-u*` |
| `.g-u--bare` | Removes the bottom hairline. | modifier |
| `.g-u--flush` | Removes horizontal padding. | modifier |
| `.g-u--press` | Row responds to touch: `cursor:pointer`, `:active { background: var(--pr) }`, `-webkit-tap-highlight-color: transparent`, `user-select:none`. | on any row that is a button/link |
| `.g-u--on` | Selected/current row: left 2px `--tx` edge (`box-shadow: inset 2px 0 0 var(--tx)` — the ONE permitted `box-shadow`, an inset hairline, not a drop shadow). **The mark needs a lane:** it is painted INSIDE a row that carries no padding of its own, so on a radio run it landed against the first letter of the chosen option (the create flow's goal step read "▌None"). `[role='radio'] > .g-row { padding-left: var(--sp-3) }` reserves it on the WHOLE run — put it on the selected row alone and its text jumps 7px sideways every time the selection moves — and on `.g-row` rather than the row, so a `.g-bleed` radio row keeps its gutter padding. | modifier |
| `.g-row` | The inner content flex: `display:flex; align-items:center; justify-content:space-between; gap:var(--sp-4); width:100%; position:relative; z-index:1; pointer-events:none`. **`pointer-events:none` is load-bearing** — gestures must reach the row element, not its text. | direct child of `.g-u*` |
| `.g-row--pe` | Restores `pointer-events:auto` for rows containing a real nested control (a link inside a row). | modifier on `.g-row` |
| `.g-k` | Left/key side: `font-size:var(--fs-k); color:var(--dim); min-width:0`. `.g-k b` is ink at weight 600 — the thing's name. **As a direct child of `.g-row` it also takes `flex: 1 1 auto` — load-bearing:** it absorbs the row's free space so the label starts at the same x whether or not the row has a leading icon, a trailing value or a chevron, and so the value sits against the right-hand slot instead of floating away from the chevron. Without it, `justify-content: space-between` shares the slack out between the children and two identical rows differing only in a `.g-v` indent their labels ~55px apart. | `<span class="g-k"><b>Water</b> · today</span>` |
| `.g-v` | Right/value side: `font-size:var(--fs-v); font-weight:600; white-space:nowrap; flex:none`. An auto-width right-aligned slot: it collapses without moving the label. | `<span class="g-v">1.25 L</span>` |
| `.g-v--ac` | Value is derived or live → `color: var(--ac)`. | modifier |
| `.g-v--q` | Value is absent/placeholder → `color:var(--dim); font-weight:400`. | modifier |
| `.g-sub` | A second dim line stacked under `.g-k` inside a 2u row. `font-size:var(--fs-micro); color:var(--dim)`. | `<span class="g-k"><b>Name</b><span class="g-sub">3 day streak</span></span>` with the `.g-k` set to `flex-direction:column; align-items:flex-start` via `.g-k--stack`. |
| `.g-k--stack` | Makes `.g-k` a 2-line column. **Carries the truncation for its `<b>`** (`min-width:0; overflow:hidden; text-overflow:ellipsis; white-space:nowrap`): a stack is a flex COLUMN, so `.g-k`'s own ellipsis never reaches the block-level name inside it and long names were sliced mid-glyph on the leaderboard, the challenge rows and every profile list. Never fix this at a call site. | modifier |
| `.g-row-icon` | Leading 20px glyph slot, `color:var(--dim); flex:none`. | first child of `.g-row` |
| `.g-chev` | Trailing chevron slot, `color:var(--dim); flex:none`. | last child of `.g-row` |
| `.g-count` | A tabular number in the caps-label voice. | `<span class="g-count">12</span>` |

### C.3 Mechanics (the six)

**SCRUB**

| class | renders | markup |
| --- | --- | --- |
| `.g-scrubwrap` | `padding-top: 30px` — reserves room for the floating value bubble. Wrap **every** scrub row. | `<div class="g-scrubwrap"><div class="g-u2 g-scrub">…</div></div>` |
| `.g-scrub` | The gesture surface: `touch-action:pan-y; user-select:none; -webkit-user-select:none; -webkit-touch-callout:none; cursor:ew-resize`. `pan-y` is load-bearing — the page must still scroll vertically from on top of the row. | modifier on `.g-u2` |
| `.g-fill` | The value fill: `position:absolute; left:0; top:0; bottom:0; background:var(--acs); pointer-events:none`. Width set inline as a %. | first child of the row |
| `.g-fill--live` | Finger is down: adds `border-right: 2px solid var(--ac)`. | modifier |
| `.g-mark` | A target notch: `position:absolute; top:0; bottom:0; width:2px; background:var(--ac); pointer-events:none`. `left` set inline. | sibling of `.g-fill` |
| `.g-mark--end` | Pins the notch to the right edge (`left:auto; right:0`). | |
| `.g-mark--ghost` | A reference line, not a target: `width:1px; background:var(--hr2)`. | |
| `.g-float` | The value bubble above the finger: `position:absolute; bottom:calc(100% + 6px); transform:translateX(-50%); background:var(--tx); color:var(--pa); font-size:.74rem; font-weight:600; padding:4px 8px; white-space:nowrap; z-index:4; pointer-events:none; opacity:0; transition:opacity var(--dur-2) linear`. `left` set inline, clamped to `[46, width-46]`. | sibling |
| `.g-float--on` | `opacity:1`. | |
| `.g-float i` | The fine-mode multiplier suffix: `font-style:normal; opacity:.6; margin-left:6px; font-weight:400`. | `<i>×¼</i>` |

**COMB**

| class | renders | markup |
| --- | --- | --- |
| `.g-combwrap` | The gesture surface: `touch-action:pan-y; user-select:none; cursor:ew-resize; margin-top:-16px; padding:0 0 var(--sp-4); min-height:var(--tap); border-bottom:1px solid var(--hr)`. Carries `role="slider"` + `tabindex`. **The comb hugs its label and the unit closes on a rule**: the teeth used to float ~40px under their own label with equal air down to the next row, reading as a stray divider — the negative margin tucks them into the label row's lower air, and the wrap's own hairline says where the unit ends. `min-height` keeps the 44px gesture floor. In `.g-form-foot`/`.g-sheet-foot` both the margin and the rule drop (the bar's border is the separation). | `<div class="g-combwrap" role="slider" …><div class="g-comb">…</div></div>` |
| `.g-comb` | `display:flex; align-items:flex-end; height:20px; width:100%; gap:1px; pointer-events:none`. | |
| `.g-comb i` | A tooth: `flex:1; height:5px; background:var(--hr2); display:block; transition:height var(--dur-1) linear, background-color var(--dur-1) linear`. Resting teeth are thin — at 8px in a 30px box the resting comb read as a slab. | one `<i>` per step |
| `.g-comb i.up` | Below the selected value: `height:12px; background:var(--ac)`. | |
| `.g-comb i.on` | The selected tooth: `height:20px; background:var(--ac)`. | |

**TAP TEMPO**

| class | renders | markup |
| --- | --- | --- |
| `.g-tapper` | Tap surface: `cursor:pointer; touch-action:manipulation; user-select:none`. | modifier on `.g-u2` |
| `.g-taps` | The gap-encoding dot strip: `display:flex; align-items:center; height:22px; overflow:hidden`. | its own `.g-u .g-u--bare` below the tap row |
| `.g-taps i` | `width:7px; height:7px; border-radius:50%; background:var(--ac); flex:none`. **One of the two sanctioned circles.** `margin-left` set inline = `clamp(gapMs/45, 4, 46)px`. | |
| `.g-pulse` | The ping ring: `position:absolute; left:50%; top:50%; width:10px; height:10px; border:1px solid var(--ac); border-radius:50%; transform:translate(-50%,-50%); opacity:0; pointer-events:none`. **The other sanctioned circle.** | first child of the tap row |
| `.g-pulse--go` | Runs the `g-ping` keyframe (`.45s ease-out`, `scale(.4)→scale(4.2)`, `opacity .8→0`). Disabled under reduced motion. | |

**RUNNING BAND**

| class | renders | markup |
| --- | --- | --- |
| `.g-band` | A clock row: `.g-u2 .g-tapper` with a `.g-fill` that grows in real time against the nominal session length. Adds `touch-action:manipulation`. | `<div class="g-u2 g-band" role="button" tabindex="0"><span class="g-fill"></span><div class="g-row">…</div></div>` |
| `.g-band--live` | Running: the row's `.g-fill` also carries `.g-fill--live`, and `.g-v` carries `.g-v--ac`. | modifier |

**MARGIN JOT**

| class | renders | markup |
| --- | --- | --- |
| `.g-jot` | `display:flex; align-items:stretch; border-bottom:1px solid var(--hr)`. | `<div class="g-jot">` |
| `.g-jot-gut` | The permanent timestamp column: `width:var(--jot-gut); flex:none; border-right:1px solid var(--hr); display:flex; align-items:center; justify-content:flex-end; padding-right:9px`. Text is `--fs-micro`, `--dim`. | `<div class="g-jot-gut"><span>14:02</span></div>` |
| `.g-jot-in` | The bare input: `flex:1; min-width:0; border:0; background:transparent; color:var(--tx); font:inherit; font-size:var(--fs-v); padding:12px 0 12px 11px; outline:none; min-height:var(--tap)`. Placeholder is `--dim`. | `<input class="g-jot-in" enterkeyhint="done">` |
| `.g-jot-text` | A committed line's text cell: `padding:10px 0 10px 11px; font-size:var(--fs-v)`. | |
| `.g-jot--done` | A committed line: `opacity:.5`. | modifier on `.g-jot` |

**STRATA SCRUB**

| class | renders | markup |
| --- | --- | --- |
| `.g-strata` | `display:flex; gap:3px; padding:9px 0; touch-action:pan-y; user-select:none; cursor:ew-resize`. Carries `role="slider"` + `tabindex`. **Horizontal drag only** — a vertical drag would fight page scroll. | `<div class="g-strata" role="slider" …>` + one `<i>` per period |
| `.g-strata i` | `height:3px; flex:1; min-width:0; background:var(--hr); display:block; transition:height var(--dur-1) linear, background-color var(--dur-1) linear`. | |
| `.g-strata i.on` | Kept/filled: `background:var(--ac)`. | |
| `.g-strata i.sel` | The selected period: `background:var(--tx); height:7px; margin-top:-2px`. | |

### C.4 Charts

| class | renders | markup |
| --- | --- | --- |
| `.g-core` | CORE SAMPLE band: a grid row, `grid-template-columns: minmax(0,1fr) auto`, name left, cells right. **Read-only → `.g-u` (1u). Pressable → `.g-u2 .g-u--press` (2u)** — §B rule 1 admits no exception, and this is the most-tapped row in the app. `CoreSample` picks the pair for you from `to`/`onPress`. | `<a class="g-core g-u2 g-u--press">` |
| `.g-core--band` | The **board form** — §B's 4u "core-sample band with label", stacked: the name line (`--fs-h3`, 600, value hard right) over a **full-width 1u strip** whose cells share the row (`grid-auto-columns: minmax(0,1fr)` overrides `--core-cell`, so 28 days span whatever width the screen has and today lands under the value). The 2u inline row read as one line among many — too subdued for the most-visited rows in the app; stacked, a tracker is an *item*. **A void slot still holds the row**: `--void` cells render as **ghosts** — unfilled hairline boxes (inset hairline) — so the strip is always a full-width track of 28 slots that logged days visibly fill, instead of a young tracker floating two cells at the right edge (a baseline-segment cut read as a stray dashed border). `--today`'s accent ring is re-asserted at band specificity — today's most common state *is* void, and both marks are inset hairlines, so the ghost would otherwise swallow the ring. The inline form keeps true voids. **The value slot is silent unless it has a reading** — the ring already says "nothing yet today", and an em-dash repeated down the board was the same fact printed ten times; a list peeks its latest line in the quiet voice instead of a bare count (`valueTone="quiet"`). **The strip tells the truth about the tracker's shape**: projects draw one segment per milestone and weekly-cadence streak trackers draw one per week (both via `.g-core-cells--seg`, the current unit ringed), because 28 permanently empty day slots on a thing with no daily shape read as neglect. Rides `.g-u4`; still one hairline per band, no box. The inline form stays for secondary sites (Insights, profiles). | `<button class="g-core g-core--band g-u4 g-u--press">` (from `CoreSample band`) |
| `.g-core-label` | Name cell: `--fs-k`, ink, truncating. | |
| `.g-core-cells` | The strip: `display:grid; grid-auto-flow:column; grid-auto-columns:var(--core-cell, 4px); gap:1px; height:calc(var(--u) / 2)`. Today is the **right-most** cell. Set `--core-cell` inline (a geometry prop) to widen the cells. Below 360px the cells drop to 3px: a fixed 139px strip was 43% of the content width and the tracker's NAME truncated instead. | 28 `<i>` children by default |
| `.g-core-cell` | A day cell: `background:var(--hr)` (missed). | |
| `.g-core-cell--on` | Kept: `background:var(--tx)`. | |
| `.g-core-cell--part` | Partial: `background:var(--hr2)`. | |
| `.g-core-cell--void` | No data / before the tracker existed: `background:transparent`. | |
| `.g-core-cell--today` | Today's cell: adds `box-shadow: inset 0 0 0 1px var(--ac)` (inset hairline, the target-notch use of the accent). `CoreSample` also applies it to a day carrying `ring: true` — the "you are here" mark when the strip's units aren't calendar days (the current milestone, the running week). | |
| `.g-core-cells--seg` | `gap: 4px` on the strip — for a strip whose units are **coarse** (one cell per milestone, one per week), so a handful of fat cells read as parts rather than one cracked bar. From `CoreSample segments`. | |
| `.g-bars` | Flat bar chart: `display:flex; align-items:flex-end; gap:1px; height:var(--chart-h, calc(var(--u)*4))`. **No axes, no grid, no ticks.** | `<div class="g-bars">` + `<i class="g-bar">` |
| `.g-bar` | One bar: `flex:1; background:var(--hr2); min-height:1px`. `height` set inline as a %. | |
| `.g-bar--on` | Ink bar (a real value): `background:var(--tx)`. | |
| `.g-bar--ac` | Accent bar — **only** the live/selected bar or a derived series. | |
| `.g-bars--mini` | `height:var(--u)` — the inline sparkline form. | modifier on `.g-bars` |
| `.g-bars-axis` | A 1u strip of dim `--fs-micro` labels under the bars, `justify-content:space-between`. | |
| `.g-goal-line` | A target across a chart: `position:absolute; left:0; right:0; height:0; border-top:1px dashed var(--ac)`. `top` set inline. Chart container needs `position:relative`. | |
| `.g-daydots` | The compact day strip (the `DayDots` primitive). A **1u row** (rule 5) with the squares centred in it and `justify-content: space-between` so they span the width they are given — bare, it was a 6px band whose cells sat flush on the next row's hairline and used 150 of 358px. **Cells are squares** — circles are reserved. | |
| `.g-daydot` | `width:6px; height:6px; background:var(--hr)`. | |
| `.g-daydot--on` | `background:var(--tx)`. | |
| `.g-daydot--today` | `box-shadow: inset 0 0 0 1px var(--ac)`. | |
| `.g-dist` | Distribution list: one 2u row per category. | `<div class="g-dist">` + `.g-dist-row` |
| `.g-dist-row` | `.g-u2` with a label, an inline bar, and a value. | |
| `.g-dist-bar` | The proportion bar: `height:3px; background:var(--hr2)`; width inline %. | |
| `.g-progress` | A 1u progress row: `position:relative; background:transparent; border-bottom:1px solid var(--hr)` with an inner `.g-fill`. **The fill is a 3px accent rule along the BOTTOM of the row, not a wash behind the label** — full-height, a 3% value lit the first letter and read as a text-selection artefact. Used for derived percentages only. | |
| `.g-tl-rule` / `.g-tl-block` / `.g-tl-block--live` / `.g-tl-now` | The DAY TIMELINE (time substrate's 24h session chart): hour rules are `--hr` hairlines, **recorded session blocks are ink** (they are data — painted accent, the live one was invisible), only the **running** block takes the accent, and the now-playhead is a `--hr2` strong hairline. Geometry percentages stay inline at the call site. | `<div class="g-tl-block g-tl-block--live" style="top:…;height:…">` |

### C.5 Chrome

| class | renders | markup |
| --- | --- | --- |
| `.g-dock` | The bottom dock: `position:sticky; bottom:0; z-index:20; background:var(--pa); border-top:1px solid var(--hr); padding-bottom:env(safe-area-inset-bottom)`. **Opaque paper, no blur.** | `<nav class="g-dock">` |
| `.g-dock-inner` | `max-width:var(--page-max); margin:0 auto; padding-inline:var(--gut)`. | |
| `.g-dock-util` | The tool **shelf**, exactly `--tap` (44px) high: the bell / theme / settings cluster and the status strip. Paper, no border of its own — the hairline under it belongs to the nav band below. At 1u its 44px children overhung the dock's top hairline and swallowed the page's taps; at 2u it padded 12px of dead paper into permanent chrome. Its children are §B.6's sanctioned 44px *marks* (`.g-btn--icon`), so the shelf hugs them — deliberately off the 1u/2u grid, the marks' exception rather than a row. | `<div class="g-dock-util">` |
| `.g-dock-main` | 2u row: `display:flex; align-items:stretch`. **The tab row sits on a band**, drawn by `.g-dock-main::before`: `background:var(--band)` (the wash-over-paper chrome shade — not a panel: no radius, no edge but the rule it carries) plus the `--hr2` rule that divides it from the util row (**a rule separating surfaces is strong** — `--hr` lands within a few RGB points of the band and muddies). **The surface bleeds, the cells keep the grid:** the band is `position:absolute; left:0; right:0; bottom:0; top:calc(var(--u)*2); z-index:-1`, and since `.g-dock` is sticky — therefore positioned — those resolve against the DOCK's padding box, so band and hairline span the viewport exactly like `.g-dock`'s own `border-top` while the tabs stay on the `--page-max` grid. `.g-dock-inner`'s cap and gutter had left that hairline 32px short of the screen on a phone against a full-bleed border-top one row above it. `bottom:0` runs the band through the safe-area padding (paper under a banded row is a gap on an iPhone); `top` falls back to `0` when there is no util row. Same full-bleed-surface / grid-inner split as `.g-clock-chip`. | `<div class="g-dock-main">` |
| `.g-dock-tabs` | `display:flex; flex:1; min-width:0`. | |
| `.g-tab` | One tab: `flex:1; display:flex; align-items:center; justify-content:center; height:calc(var(--u)*2); color:var(--dim); background:none; border:0; position:relative`. **A tab is a cell, and hairlines are what say so (rule 2):** `border-bottom:1px solid var(--hr)` closes the run and `.g-tab + .g-tab { border-left: 1px solid var(--hr) }` divides it — a .g-group of rows turned on its side, `border-box` so the cell stays 2u. The run's outer edges stay open: the last cell meets `.g-dock-act`'s own hairline, and the first would otherwise draw a stray edge 16px in from a screen the band bleeds across. The band alone left the five words one undivided strip with nothing marking where one target ended. Its `.g-label` runs at `.04em` tracking (and, under 360px, `.58rem` with 2px side padding) and ellipses rather than clipping — **the dock never abbreviates a tab name.** The words live in `utils/navConfig.js`. | `<a class="g-tab">` or `<button>` |
| `.g-tab--on` | Active tab: `color:var(--tx)` and `background:var(--pa)` — **the one cell that lifts out of the band back to paper.** The tab you are on matches the page it shows, so the two read as one surface while the wash marks the four you could go to. Ink + the 2px mark + paper is three signals for the one question a nav bar answers; a single 2px rule against a strip of identical cells was too easy to miss beside the ink-filled action cell. **Never accent — nav is chrome.** | |
| `.g-tab-mark` | The active marker: `position:absolute; top:0; left:0; right:0; height:2px; background:var(--tx)`. | inside `.g-tab--on` |
| `.g-dock-act` | The quick-log action cell: `width:calc(var(--u)*2); border-left:1px solid var(--hr); background:var(--tx); color:var(--pa); display:flex; align-items:center; justify-content:center`. A bordered rectangle — never a pill, never a circle. | `<button class="g-dock-act">` |
| `.g-status` | Telemetry strip: `--fs-label` caps, `--dim`, tabular. | `<span class="g-status">` |
| `.g-status-dot` | A **6px square** ink mark. Circles are reserved. | |
| `.g-status--warn` | Offline/degraded: `color:var(--neg)`. | |
| `.g-clock-chip` | The running-clock telltale, and **part of the dock band, never an overlay on the page**: a full-width 2u paper strip pinned directly above the dock — `position:fixed; left:0; right:0; bottom:calc(var(--dock-h-base) + 1px + env(safe-area-inset-bottom)); z-index:30; height:calc(var(--u)*2); background:var(--pa); border-top:1px solid var(--hr); color:var(--ac); font-size:var(--fs-tiny); font-weight:600`. While it shows, `RunningClockChip` stamps `data-clock="running"` on `<html>`, which grows `--dock-h` by the same 2u so every page reserves it — a floating chip pinned to a corner swallowed taps meant for the rows underneath it. A live value → accent is correct here. | `<div class="g-clock-chip"><div class="g-clock-chip-inner">…</div></div>` |
| `.g-clock-chip-inner` | The strip's content cell, on the dock's grid: `height:100%; max-width:var(--page-max); margin:0 auto; padding-inline:var(--gut); display:flex; align-items:center; justify-content:space-between; gap:var(--sp-3)`. `[data-hand='left']` reverses it so the stop target lands under the thumb. | tracker name + elapsed left, stop button right |
| `.g-topbar` | An in-page 2u bar for detail screens: back left, title centre, `⋯` right, bottom hairline, `position:sticky; top:0; background:var(--pa); z-index:19`. | `<header class="g-topbar">` |
| `.g-rail` | Desktop-only left rail (≥1000px): fixed, `width:calc(var(--u)*8)`, right hairline. | `<nav class="g-rail">` |
| `.g-rail-link` | A 2u rail row: icon + label, `--dim`; `.g-rail-link--on` → ink + a 2px left ink edge. | |

### C.6 Controls

| class | renders | markup |
| --- | --- | --- |
| `.g-btn` | Bordered rectangle: `display:inline-flex; align-items:center; justify-content:center; gap:var(--sp-2); min-height:calc(var(--u)*2); padding:0 var(--sp-4); border:1px solid var(--hr2); background:transparent; color:var(--tx); font-weight:600; font-size:var(--fs-v); line-height:1; border-radius:0; cursor:pointer`. `:active { background: var(--pr) }`. **Never a pill.** | `<button class="g-btn">` |
| `.g-btn--primary` | Ink fill: `background:var(--tx); color:var(--pa); border-color:var(--tx)`. | |
| `.g-btn--quiet` | `border-color:transparent; color:var(--dim)`. | |
| `.g-btn--danger` | `color:var(--neg); border-color:var(--neg)`; `:active { background: var(--neg-w) }`. | |
| `.g-btn--block` | `width:100%`. | |
| `.g-btn--sm` | `min-height:calc(var(--u)*2); font-size:var(--fs-tiny); padding-inline:var(--sp-3)`. **`--sm` is a quieter button, not a smaller target** — the type and the side padding shrink, the height does not. | |
| `.g-btn--lg` | `min-height:calc(var(--u)*2); font-size:var(--fs-body)`. | |
| `.g-btn--icon` | `width:var(--tap); height:var(--tap); padding:0`. **The one control that stays 44px** — it is a mark, and three of them at 2u wrapped a 320px sheet head. Inside `.g-form-foot` / `.g-sheet-foot` it squares up to 2u so it aligns with the `.g-input` beside it. | |
| `.g-btn[disabled]` | `opacity:.4; cursor:default` — for the quiet / default / icon forms, which carry no fill. **`.g-btn--primary[disabled]` is a different state, not a dimmed one:** `opacity:1; background:var(--hr); color:var(--dim); border-color:var(--hr2)`. `opacity:.4` over an ink fill composites to a solid mid-grey rectangle (≈`#6B6B67` night, `#928F8C` day) that reads as the most filled — therefore the most live — control on the screen. Grain has hairlines and one ink and no grey ramp, so a disabled primary drops the ink and **takes the hairline as a surface**: one step off paper against ink's twelve. It is plainly a button and plainly not the live one — where a fully transparent fill left the create sheet's "Next" as three dim words on bare paper, indistinguishable from the Cancel beside it. `.g-chip--on[disabled]` follows the same rule. | |
| `.g-chip` | Small bordered rectangle: `font-size:var(--fs-tiny); font-weight:600; letter-spacing:.02em; padding:8px 11px; min-height:var(--tap); background:transparent; color:var(--dim); border:1px solid var(--hr2); border-radius:0`. `:active { transform: translateY(1px) }`. | `<button class="g-chip" aria-pressed="false">` |
| `.g-chip--on` | Selected: `background:var(--tx); color:var(--pa); border-color:var(--tx)`. Also set `aria-pressed="true"`. | |
| `.g-chip--ghost` | Advisory / add-new: `border-style:dashed`. | |
| `.g-chip-strip` | A `.g-scroll-x` row of chips, `gap:var(--sp-3); padding-block:var(--sp-3)`. Inside a `.g-group` the strip belongs to the mechanic row above it: that row goes `bare` and the strip closes the unit on its own bottom hairline (dropped again at the group's end) — floating between two rules, the category chips read as the *next* tracker's control. | |
| `.g-seg` | Segmented control: `display:flex; align-items:stretch; min-height:calc(var(--u)*2); border:1px solid var(--hr2)`; children divided by `border-left:1px solid var(--hr2)`. Radius 0. 2u so it lines up with the `.g-input` it shares a row with. | `<div class="g-seg" role="tablist">` |
| `.g-seg-btn` | One cell: `flex:1; min-height:calc(var(--u)*2 - 2px); background:transparent; color:var(--dim); font-size:var(--fs-tiny); font-weight:600; border:0`. | `<button class="g-seg-btn" role="tab">` |
| `.g-seg-btn--on` | `background:var(--tx); color:var(--pa)`. | |
| `.g-seg--block` | Full-width segmented control (`width:100%`). Matches `Segmented block`. | modifier on `.g-seg` |
| `.g-seg--compact` | **The same box, on the touch floor** — for a range picker riding chrome (a section head, a chart's header): keeps the control's whole grammar (border, dividers, ink-filled selection) at `min-height: var(--tap)` — 42px cells + the box's 2 borders = 44px, chip height — instead of the 2u form rank that grew a section head to 57px. Cells tighten to `padding: 0 var(--sp-3)`. Forms keep the 2u default so the seg still lines up with the `.g-input` beside it. Matches `Segmented compact`. | modifier on `.g-seg` |
| `.g-toggle` | **A row, not a switch.** A `.g-u2 .g-u--press` carrying `role="switch"` + `aria-checked`. State reads as text in `.g-v` plus `.g-toggle-mark`. | `<div class="g-u2 g-u--press g-toggle" role="switch" aria-checked="true" tabindex="0">` |
| `.g-toggle-mark` | A 14px square: `border:1px solid var(--hr2)`; when on, `background:var(--tx); border-color:var(--tx)`. | last child of `.g-row` |
| `.g-opt` | One option row in a radio group: `.g-u2 .g-u--press` with `role="radio"`. **It carries NO mark.** A filled square is the multi-select signal, and wearing it here left the user unable to tell whether picking one option would deselect another. Single select ranks itself the way the nav does: the chosen row's `.g-k b` is ink, the rest are `--dim`, plus the 2px ink left edge from `.g-u--on`. | |
| `.g-opt-mark` | A 14px square mark, filled `--tx` when selected. **Multi-select only** (`.g-check`, a grid cell that toggles) — `OptionList` no longer renders one. | |
| `.g-check` | A checkbox row — same shape as `.g-toggle`, `role="checkbox"`. | |
| `.g-scheme-grid` | `display:grid; grid-template-columns:repeat(auto-fit,minmax(min(168px,100%),1fr)); gap:var(--sp-2)`. **The option-cell grid recipe** — two columns at 390/430px, a plain list at 320px. At a 120px floor the persona grid ran three columns at 390px and hard-cut every title. | Settings › Appearance, onboarding persona/preset grids |
| `.g-scheme-swatch` | A bordered-rectangle option cell, `min-height` 2u with `--sp-3` padding so it can grow: square dot / glyph + label. Its `.g-k--stack > b` clamps to **two lines** instead of ellipsing (a cell's name is the payload); the `.g-sub` under it stays one line. `.g-scheme-swatch--on` → `border-color:var(--tx)`. | |
| `.g-scheme-dot` | A **14px square**, `background: hsl(var(--sw-h) var(--sw-s) var(--sw-l))` from inline props. | |

### C.7 Forms

| class | renders | markup |
| --- | --- | --- |
| `.g-field` | `display:flex; flex-direction:column; gap:var(--sp-2)`. **A field's own label is not a section header:** `.g-field > .g-label` drops the caps and the tracking (`font-size:var(--fs-k); letter-spacing:0; text-transform:none; color:var(--dim)`) so the two roles stop sharing one voice — stacked identically they read as noise ("STEP 1 OF 3" over "WHAT ARE YOU TRACKING?") and a section rule between them read as an underline of the field. A `.g-sec-head` followed by a field / stack / grid gets `margin-top: var(--sp-5)`. | `<div class="g-field"><label class="g-label">…</label>…</div>` |
| `.g-field-hint` | `--fs-micro`, `--dim`, under the control. | |
| `.g-field-err` | `--fs-micro`, `--neg`. | |
| `.g-input` | `width:100%; min-width:0; max-width:100%; min-height:calc(var(--u)*2); padding:0 var(--sp-4); border:1px solid var(--hr2); background:transparent; color:var(--tx); font:inherit; font-size:var(--fs-body); border-radius:0`. Focus → `border-color:var(--ac)` only (**no glow ring**). | `<input class="g-input">` |
| `.g-input--err` | `border-color:var(--neg)`. | |
| `.g-textarea` | As `.g-input`, `min-height:calc(var(--u)*4); padding:var(--sp-3) var(--sp-4); resize:vertical; line-height:1.55`. | |
| `.g-select` | As `.g-input`, `appearance:none`, chevron drawn by `.g-select-wrap::after`. | `<div class="g-select-wrap"><select class="g-select">…</select></div>` |
| `.g-select-wrap` | `position:relative`; `::after` is a dim chevron glyph, `pointer-events:none`. | |
| `.g-search` | A 2u row: leading icon + a bare input + optional clear button, bottom hairline. | `<div class="g-search"><svg/><input class="g-search-in"/><button class="g-btn g-btn--icon g-btn--quiet"/></div>` |
| `.g-search-in` | Bare input inside `.g-search`: no border, transparent, `flex:1`. | |
| `.g-search` in a footer | A search that is its surface's primary input belongs in the action bar, at the thumb, like every other primary control (rule 7) — the emoji picker's search rides in `.g-sheet-foot`. There it drops its own bottom hairline (`.g-sheet-foot .g-search { border-bottom: 0 }`): the bar's `border-top` is already the separation, and a second rule 56px below it drew a stray line above the safe area. | `footer={<div class="g-search">…}` |
| `.g-form-foot` | Sticky bottom action bar inside a page or sheet: `border-top:1px solid var(--hr2)` — **a rule that separates surfaces is strong**: against the band the regular `--hr` lands within a few RGB points of the background and the seam muddies — `background:var(--band)` — **the bar sits on the chrome band**, the same shade-off-paper the dock's nav band rests on, so the sticky layer reads with depth against the body instead of as more page — `padding:var(--sp-3) var(--gut) calc(var(--sp-3) + env(safe-area-inset-bottom))`. **Primary save controls live here (thumb-first).** It is a **stack of full-width lines**, not one crowded row: `flex-wrap:wrap; row-gap:0`, every direct child `flex:1 0 100%`, with `.g-btn` / `.g-chip` the sole exception (`flex:0 1 auto`, so `Cancel · Save` still pairs) and `.g-btn--block` `flex:1 1 auto`. **THE ROW IS THE CONTROL, so a scrub / comb / jot row in the bar spans it end to end** — sharing a line with a chip strip left the scrub a 165px fragment with its hairline stopping short. Put the chip strip above the control; the CSS does the rest. | |

On `@media (pointer: coarse)`, `input[type=date].g-input` and
`input[type=time].g-input` set `-webkit-appearance:none; appearance:none` (iOS
otherwise forces an intrinsic width that overflows a sheet). Keep this rule.

### C.8 Sheets

| class | renders | markup |
| --- | --- | --- |
| `.g-sheet-layer` | `position:fixed; inset:0; z-index:41; display:flex; align-items:flex-end; pointer-events:none; padding-bottom:var(--kb, 0px)`. **The keyboard is part of the viewport.** `--kb` is what the on-screen keyboard covers, measured from `visualViewport` by `grain/Sheet.jsx` while a sheet is open and unset everywhere else (a page's sticky dock must not move when a page input is focused). A sheet is pinned to the LAYOUT viewport, which iOS does not shrink for the keyboard, so without this a footer at the bottom of the sheet — the save control, the picker's search — sits behind it, and Safari's scroll-into-view can't help because fixed elements move with the layout viewport. Padding an `align-items:flex-end` layer lifts the panel by exactly the covered amount. On Android, where the layout viewport does shrink, the measurement comes out 0 and `dvh` has already done the work. | |
| `.g-sheet-scrim` | `position:fixed; inset:0; z-index:40; background:var(--scrim)`. **Flat colour, never blurred.** | |
| `.g-sheet` | The panel: `pointer-events:auto; width:100%; min-height:60dvh; max-height:min(88dvh, calc(100dvh - var(--kb, 0px)))` — it gives back the height the layer lifted it by, or an 88dvh sheet pushed up by a 336px keyboard loses its head off the top of the screen; ` background:var(--pa); border-top:1px solid var(--hr2); border-radius:0; display:flex; flex-direction:column`. ≥720px: centred, `max-width:520px`, `border:1px solid var(--hr2)`, `max-height:80dvh`; `data-size="lg"` (from `Sheet size="lg"`) widens that desktop `max-width` — again an attribute, not a class. **A sheet has a floor as well as a ceiling:** sized by content alone, step 1 of the create wizard opened 363px tall and step 2 jumped the footer 380px up the screen. The body takes the slack, so a short sheet reads as a surface and the footer never moves between steps (desktop modal: `min-height:40dvh`). **That floor is ONE declaration and has to stay the only one** — a second `min-height:0` in the same block quietly beat it, so for a while the documented floor never applied at all and every sheet was content-sized; the flex shrink-to-fit it was reaching for belongs to `.g-sheet-body`, which carries its own and is the part that must scroll. **Between the two the height is LATCHED, not content-driven** — `grain/Sheet.jsx` measures the natural clamped height once per screen and writes it back as an inline px `height`, re-measuring only when `scrollResetKey` changes. A bottom-anchored panel grows UPWARDS, so content appearing mid-edit dragged the sheet up behind the status bar: typing four letters into the create wizard's name field popped the "Sounds like" suggestions in and shoved the field being typed into off the top of the screen. The latch answers CONTENT, `--kb` answers the KEYBOARD, and they compose — `max-height` still caps an inline `height`, so the panel gives the keyboard its room back and returns to the latched height afterwards. `data-fixed` sheets sit the latch out entirely (see below). The dvh bounds stay the safety net over a stale latch, and focus mode's `min-height:100dvh` still wins outright. | `<div class="g-sheet" role="dialog" aria-modal="true" aria-labelledby=…>` |
| `.g-sheet[data-fixed]` | **A height, not a range** — from `Sheet fixedHeight`: `height:min(88dvh, calc(100dvh - var(--kb, 0px)))` (80dvh as a centred modal). For a sheet whose body changes size while you use it. The emoji picker stood at the 88dvh ceiling with a category showing and collapsed to ~200px when a search matched two emoji, so the panel resized under the thumb on every keystroke and walked its own search field off the screen — on iOS, with the keyboard up, out of view entirely. Opt in per sheet; a sheet whose content is settled should still be sized by it. It out-ranks the content latch, which stands down for it: an inline px height would out-specify this rule, and the emoji picker re-keys `scrollResetKey` on its own search box, so a re-measure would land mid-typing — exactly what this prevents. Focus mode's 100dvh min/max still wins. | |
| `.g-sheet-grab` | A **1u** drag zone containing a `28px × 2px` `--hr2` bar. Square ends. Not 2u: that centred the bar 28px down and left 27px of blank paper under it before the head, which spends ~16px more centring the title in its own 2u row — 44px of nothing between the handle and the name of the sheet. The grab is chrome for one gesture, not a row (rule 1's 2u floor governs rows you tap; this is a full-width band you drag), and a sheet has two other exits — the close X and the scrim. | |
| `.g-sheet-head` | Title + `.g-sheet-actions`, bottom hairline. **The title outranks the actions.** One 2u line while everything fits; `flex-wrap: wrap-reverse` breaks the actions onto their own line the moment they would squeeze the title below half the head — reversed, so the close X stays top-right and the full title reads underneath it (1u + 2u = 3u, still on the grid). A rigid `flex:none` actions cell left a tracker sheet's title 120 of 390px and rendered "Body weight" as "Body w…". `column-gap:var(--sp-3); row-gap:0`. | |
| `.g-sheet-title` | `.g-h2`, truncating; carries the `id` referenced by `aria-labelledby`. `flex:1 1 0; min-width:40%; min-height:var(--u)` — **basis `0`, not `auto`, is what stops the head wrapping**: with an `auto` basis a header node's metadata sub-line (233px of "Number · Measurement · 46650 / 2000 ml · streak 30") widened the title cell, broke the actions onto their own line and pushed the tracker's NAME to line two — exactly backwards. Its children also get `min-width:0` + ellipsis. It never shrinks past 40% of the head; the actions wrap away instead. | |
| `.g-sheet-actions` | `display:flex; gap:var(--sp-2); flex:0 0 auto; margin-left:auto; min-height:calc(var(--u)*2)` — hard right on its own line too. | |
| `.g-sheet-body` | `flex:1; overflow-y:auto; overscroll-behavior:contain; padding:0 var(--gut) var(--sp-4)`. The trailing pad is u/2, not 1u: the footer is a flex sibling and never overlays the last row, so this is pure trailing air and it stacks with the footer's own `--sp-3`. A `.g-empty` as its first child tightens to `padding-top: var(--sp-4)` — the head's hairline is already the separation. | |
| `.g-sheet-foot` | Sticky footer = `.g-form-foot`'s recipe inside a sheet. | |

### C.9 Feedback

| class | renders | markup |
| --- | --- | --- |
| `.g-empty` | Empty state: `padding:var(--sp-5) 0; text-align:left` (1u — at 2u the only sentence on a short surface floated in the middle of nothing; less again as a sheet body's first child). An **optional** `.g-label`, a `.g-lede`, and **one** `.g-btn`. **No icon tile, no illustration, no centred graphic. The label must not restate the head above it** — see `EmptyState`'s `bare`. | `<div class="g-empty">` |
| `.g-skel` | Skeleton bone: `background:var(--hr)`, radius 0, `animation: g-breathe 1.4s ease-in-out infinite` (opacity `.55 ↔ 1` — **opacity only, no shimmer gradient**). `width`/`height` inline. | `<div class="g-skel" style="height:12px;width:60%">` |
| `.g-skel--soft` | Container: `opacity:.7`, `aria-hidden="true"`. | |
| `.g-toaster` | `position:fixed; z-index:60; left:0; right:0; bottom:calc(var(--dock-h) + env(safe-area-inset-bottom) + var(--sp-3)); display:flex; flex-direction:column; gap:var(--sp-2); align-items:center; pointer-events:none`, `aria-live="polite"`. | |
| `.g-toast` | **The transient layer is ink, not paper:** `pointer-events:auto; min-height:calc(var(--u)*2); background:var(--tx); border:1px solid var(--tx); color:var(--pa); padding:var(--sp-3) var(--sp-4); font-size:var(--fs-v); max-width:calc(var(--page-max) - var(--gut)*2)` — the same treatment `.g-float` uses. Paper + `--hr2` + radius 0 was byte-identical to `.g-input`, so a toast read as an empty text field. Everything inside it renders in `--pa` (an accent value on an ink fill measures under 2:1). | |
| `.g-toast--err` | `background:var(--neg); border-color:var(--neg); color:var(--pa)`. | |
| `.g-toast--ac` | Carries a derived value (a level-up, a goal met): `box-shadow: inset 3px 0 0 var(--ac)` — on an ink fill the accent has to be the edge, not the text. | |
| `.g-banner` | Inline notice: `border:1px solid var(--hr2); padding:var(--sp-3) var(--sp-4); font-size:var(--fs-k); color:var(--dim)`. | |
| `.g-banner--err` | `border-color:var(--neg); color:var(--neg)`. | |
| `.g-badge` | **A status is a word, not a control:** the caps-label voice inline — `--fs-label`, `border:0`, `padding:0`, `color:var(--dim)`. It used to be an 18px bordered uppercase rectangle, visually identical to `.g-chip`, so "JOINED" beside a chevron in a pressable row read as a second tappable thing. Levels, supporter, substrate, status. | |
| `.g-badge--ac` | A derived badge (level, XP): `color:var(--ac)`. | |
| `.g-badge--neg` | An error/blocked badge: `color:var(--neg)`. Matches `Badge tone="neg"`. | |
| `.g-spin` | `animation: g-spin 1s linear infinite`. | |

### C.10 Lists, tables, spec text

| class | renders | markup |
| --- | --- | --- |
| `.g-list` | A hairline-separated run of `.g-u`/`.g-u2` rows. Identical to `.g-group`; use `.g-list` when the content is data, `.g-group` when it is settings. | |
| `.g-table` | `width:100%; border-collapse:collapse; font-variant-numeric:tabular-nums`. Wrap in `.g-scroll-x`. | `<table class="g-table">` |
| `.g-th` | Header cell: 1u, `.g-label` voice, `text-align:left`, bottom `--hr2` hairline. | |
| `.g-td` | Body cell: 1u, `--fs-k`, bottom `--hr` hairline. | |
| `.g-td--num` | `text-align:right; font-weight:600`. Numeric columns are always right-aligned. | |
| `.g-tr--press` | A pressable table row (`:active { background: var(--pr) }`). | |
| `.g-spec` | SPEC TEXT block: the tracker's whole configuration as readable lines. `display:grid; grid-template-columns:minmax(9ch, 14ch) 1fr; user-select:text`. Each pair is a 1u row with a bottom hairline. | `<dl class="g-spec"><dt class="g-spec-k">substrate</dt><dd class="g-spec-v">number</dd>…</dl>` |
| `.g-spec-k` | `--fs-k`, `--dim`. | |
| `.g-spec-v` | `--fs-v`, ink, `overflow-wrap:anywhere`. | |
| `.g-spec-link` | The **Full spec** affordance (rule 5). A `.g-btn--quiet .g-btn--sm` with an underline. Required on every tracker/detail/settings screen. **A link is not a row:** it keeps the 44px touch floor (`min-height:var(--tap)`, the exception `.g-btn--icon` takes for a mark) and `padding-inline:0`, so the underline starts on the gutter and the box stops padding ~19px of blank paper above and below a control that draws no border and no fill. | `<button class="g-btn g-btn--quiet g-btn--sm g-spec-link">Full spec</button>` |

### C.11 Identity

| class | renders | markup |
| --- | --- | --- |
| `.g-avatar` | A **square** image: `border-radius:0; object-fit:cover; border:1px solid var(--hr); background:var(--pr); flex:none`. Size via `--av` (default 32px) set inline. | `<img class="g-avatar" style="--av:40px">` |
| `.g-avatar--fb` | Fallback: initials centred, `--fs-tiny`, `--dim`. | |
| `.g-ident` | `display:flex; align-items:center; gap:var(--sp-3); min-width:0; text-align:left`. **`text-align` is load-bearing** — it renders as a `<button>`, and the UA default `center` centred short names inside their flex cell, leaving a 69px ragged left edge between adjacent rows of the same list. | |
| `.g-ident-name` | `--fs-v`, ink, truncating. | |
| `.g-handle` | `--fs-k`, `--dim`, truncating. | |
| `.g-glyph` | A tracker's emoji in a square hairline box: `width:calc(var(--u)); height:calc(var(--u)); border:1px solid var(--hr); display:grid; place-items:center; font-size:.9rem`. | `<span class="g-glyph">🌱</span>` |
| `.g-emoji-grid` | The picker's grid: `display:grid; grid-template-columns:repeat(auto-fill, minmax(var(--tap), 1fr)); gap:var(--sp-1)`. | `<div class="g-emoji-grid">` |
| `.g-emoji-grid--strip` | One row at every width (`grid-auto-flow:column; grid-auto-columns:var(--tap)`), paired with `.g-scroll-x` — for the Suggested row, where the wrapping grid leaves a different number of orphans on every screen. | `<div class="g-emoji-grid g-emoji-grid--strip g-scroll-x">` |
| `.g-emoji-cell` | One cell: a `.g-btn` that gives up its label padding for a `--tap` square. The chosen one takes `.g-btn--primary`'s ink fill. | `<button class="g-btn g-emoji-cell">` |
| `.g-banner-img` | Profile banner: `width:100%; aspect-ratio:3/1; object-fit:cover; border-bottom:1px solid var(--hr)`. Radius 0. | |

### C.12 Type + utility

| class | renders |
| --- | --- |
| `.g-h1` | `font-size:var(--fs-h1); font-weight:700; letter-spacing:-.035em; line-height:1.15` |
| `.g-h2` | `font-size:var(--fs-h2); font-weight:700; letter-spacing:-.025em` |
| `.g-h3` | `font-size:var(--fs-h3); font-weight:600; letter-spacing:-.01em` |
| `.g-hero-num` | `font-size:var(--fs-hero); font-weight:700; letter-spacing:-.04em; line-height:1` — the one big readout on a detail screen |
| `.g-label` | `font-size:var(--fs-label); font-weight:600; letter-spacing:.16em; text-transform:uppercase; color:var(--dim)` |
| `.g-lede` | `font-size:var(--fs-lede); color:var(--dim); line-height:1.5`; `.g-lede b` is ink 600 |
| `.g-dim` | `color:var(--dim)` |
| `.g-ink` | `color:var(--tx)` |
| `.g-ac` | `color:var(--ac)` — permitted only per rule 3 |
| `.g-neg` | `color:var(--neg)` — destructive/error only |
| `.g-num` | `font-weight:600; white-space:nowrap` (tabular is global) |
| `.g-trunc` | `overflow:hidden; text-overflow:ellipsis; white-space:nowrap` |
| `.g-nowrap` | `white-space:nowrap` |
| `.g-sr` | Visually-hidden text for screen readers |
| `.g-mt-1` `.g-mt-2` `.g-mt-3` `.g-mt-4` `.g-mt-5` | `margin-top: var(--sp-1…5)`. The family is exactly these five — there is no bare `.g-mt`, no `.g-mt-0` and no `.g-mt-6` |
| `.g-mb-1` `.g-mb-2` `.g-mb-3` `.g-mb-4` `.g-mb-5` | `margin-bottom: var(--sp-1…5)`. Same: exactly these five |
| `.g-fade` | `animation: g-fade var(--dur-3) var(--ease-out) both` (opacity only — no blur, no y-slide) |

---

## D. The React primitive library

Everything lives in **`src/components/grain/`**. Each file default-exports the
component named in the table; shared helpers are named exports.

Conventions for every primitive:

- No component sets colour, border or font outside its assigned classes.
- `className` is always appended, never replaced.
- `...rest` spreads onto the root element so `aria-*`, `data-*`, `id` pass through.
- Every gesture component fires `haptic()` from `src/utils/haptics.js` at the
  points listed in §D.2 and no-ops silently where unsupported.
- Every gesture component supports keyboard and a **typed fallback** (§D.3).

### D.1 The primitives

| file | component | props | purpose |
| --- | --- | --- | --- |
| `src/components/grain/Row.jsx` | `Row` | `{ units = 1, top = false, bare = false, flush = false, press = false, on = false, to, href, onPress, label, sub, value, tone = 'ink' \| 'accent' \| 'quiet', icon, chevron = false, disabled = false, as = 'div', className, children, ...rest }` | The unit row. `units` ∈ `1 \| 2 \| 4`. Any of `to`/`href`/`onPress` implies `press` and forces `units: 2` unless explicitly `1`. `children` replaces the default `label`/`value` layout. Renders `.g-u{,2,4}` + `.g-row`. |
| `src/components/grain/Row.jsx` | `Group` *(named)* | `{ top = true, className, children }` | `.g-group` wrapper; strips the last child's hairline. |
| `src/components/grain/Section.jsx` | `Section` | `{ label, action, className, children }` | `.g-sec` + `.g-sec-head` (a `.g-label` and an optional right-hand node). |
| `src/components/grain/PageHead.jsx` | `PageHead` | `{ title, note, meta, count, actions, className }` | ONE `.g-page-head` block: the title with the `note` stacked directly beneath it (`.g-page-head-main`), `count`/`actions` in the `.g-page-actions` cluster right. `meta` adds the record line (`.g-page-meta`) under the note — a strip, not a second sentence. Replaces `PageGreeting`/`SkyKicker`. |
| `src/components/grain/ScrubRow.jsx` | `ScrubRow` | `{ label, sub, value, min, max, step = 1, onChange, onCommit, format = String, parse, unit, target = null, ghosts = [], fine = false, disabled = false, typed = true, placeholder = null, ariaLabel, className, ...rest }` | SCRUB. `value`/`min`/`max`/`step` are **scaled integers** (`utils/scale.js`). `onChange(next)` fires per step crossing while dragging; `onCommit(next)` fires once on release/blur/Enter. `format(v) -> string` for the bubble and `.g-v`. `parse(str) -> number \| null` for typed mode (defaults to the inverse of `format` via `Number`). `target` draws a `.g-mark`; `ghosts: [{ value, label }]` draw `.g-mark--ghost`. `fine` enables the away-drag multipliers. `placeholder` is the row's **verb for an unset value** ("Drag to log"): shown in the quiet voice instead of a number that was never taken (a bare "0 ml" claims a reading; an explicit 0 is a recorded miss elsewhere) — the first touch replaces it with the live number. |
| `src/components/grain/Comb.jsx` | `Comb` | `{ label, teeth = 10, value = 0, onChange, onCommit, words = [], min = 1, disabled = false, typed = true, placeholder = 'Not yet', ariaLabel, className }` | COMB. `value` `0` = unset (renders `placeholder` in `.g-v--q` — pass the row's verb, e.g. "Rate"). `words[i]` is the optional word shown beside the number for value `i`. |
| `src/components/grain/TapCounter.jsx` | `TapCounter` | `{ label, count = 0, onTap, onSettle, settleMs = 2000, showGaps = true, disabled = false, placeholder = null, ariaLabel, className }` | TAP TEMPO. `placeholder` is the verb shown in the quiet voice while `count` is 0 ("Tap to count") — a bare 0 reads as a recorded miss. `onTap(count)` per tap; `onSettle({ count, gapsMs, avgMs, firstMs, lastMs, slowed })` `settleMs` after the last tap. Renders the tap row plus a `.g-taps` strip whose dot spacing encodes the gaps — **the strip's row is rendered only once there are taps** (an empty one reserved 1u of blank between two trackers), and it is 2u when it carries the typed fallback. |
| `src/components/grain/RunningBand.jsx` | `RunningBand` | `{ label, running = false, startedAt = null, nominalMs = 2700000, onStart, onStop, holdMs = 330, format, category, disabled = false, ariaLabel, className }` | RUNNING BAND. Press-and-hold `holdMs` to start; a single tap while running stops. `startedAt` is an ISO string or epoch ms — **the source of truth is the caller** (the `…tracker.timer` PDS singleton), so a cross-device stop reads the right elapsed. Ticks on `requestAnimationFrame`; the `.g-fill` grows against `nominalMs`. |
| `src/components/grain/MarginJot.jsx` | `MarginJot` | `{ placeholder = 'jot…', gutter = 'time', onCommit, maxLength, autoFocus = false, disabled = false, ariaLabel, className }` | MARGIN JOT. `gutter` is `'time'` (live `HH:MM`, refreshed every 20s) or a node. `onCommit(text)` on Enter with non-empty trimmed text, then clears. |
| `src/components/grain/Strata.jsx` | `Strata` | `{ items, selectedIndex, onSelect, onSelectEnd, ariaLabel, className }` | STRATA SCRUB. `items: [{ key, label, filled }]`. Horizontal drag selects; `onSelect(index, item)` fires live, `onSelectEnd(index, item)` on release. Pair with a `ScrubRow` above it to edit the selected day in place. |
| `src/components/grain/CoreSample.jsx` | `CoreSample` | `{ label, days, cells = 28, value, band = false, segments = false, valueTone = 'ink', onPress, to, className }` | CORE SAMPLE. `days: [{ date, state: 'kept' \| 'partial' \| 'missed' \| 'none', ring? }]` oldest→newest; the array is right-aligned into `cells` so **today is the right-most cell**. A day with `ring: true` wears the accent ring regardless of date (current milestone, running week). `band` renders the stacked 4u board form (`.g-core--band`) instead of the 2u inline row; `segments` widens the strip gap for coarse units (`.g-core-cells--seg`); `valueTone="quiet"` sets the value in the dim voice and lets it truncate (a list's latest line). |
| `src/components/grain/Bars.jsx` | `Bars` | `{ data, max, height, tone = 'ink' \| 'accent', goal = null, selectedKey = null, onSelect, axis = [], className }` | Flat bar chart. `data: [{ key, label, value }]` — dense (one datum per day/period of the window, empties included), `value: null` = a gap that draws no mark and is left out of the scale. `max` defaults to the data max. `goal` draws a `.g-goal-line`. No axes decoration beyond the optional `axis` label strip. |
| `src/components/grain/Bars.jsx` | `Spark` *(named)* | `{ data, max, className }` | `.g-bars .g-bars--mini` — the 1u inline form. |
| `src/components/grain/DayDots.jsx` | `DayDots` | `{ days, size = 6, className }` | The compact day strip. `days: [{ date, state }]`. **Renders squares** — the name is historical. |
| `src/components/grain/Distribution.jsx` | `Distribution` | `{ items, total, format, onSelect, className }` | `.g-dist`. `items: [{ key, label, value }]`. |
| `src/components/grain/Progress.jsx` | `Progress` | `{ value, max, label, format, className }` | A 1u derived-percentage row (accent fill). |
| `src/components/grain/SpecList.jsx` | `SpecList` | `{ items, copyable = true, onCopy, className }` | SPEC TEXT. `items: [{ key, label, value }]`. Renders `.g-spec`; when `copyable`, a `.g-btn--quiet .g-btn--sm` copies the whole block as `key: value` lines (pasteable / diffable). |
| `src/components/grain/Btn.jsx` | `Btn` | `{ variant = 'default' \| 'primary' \| 'quiet' \| 'danger', size = 'md' \| 'sm' \| 'lg', block = false, icon, iconOnly = false, loading = false, disabled = false, type = 'button', to, href, onClick, ariaLabel, className, children }` | The bordered-rectangle button. `to` renders a react-router `Link`, `href` an `<a>`. |
| `src/components/grain/Chip.jsx` | `Chip` | `{ selected = false, ghost = false, icon, disabled = false, onClick, ariaLabel, className, children }` | `.g-chip`; sets `aria-pressed` from `selected`. |
| `src/components/grain/Chip.jsx` | `ChipStrip` *(named)* | `{ className, children }` | `.g-scroll-x .g-chip-strip`. |
| `src/components/grain/Segmented.jsx` | `Segmented` | `{ value, onChange, options, block = false, compact = false, ariaLabel, className }` | `options: [{ value, label, short }]`. `role="tablist"`, arrow-key roving focus. `compact` renders `.g-seg--compact` — the same bordered control at the 44px floor — for range pickers riding chrome (section heads, chart headers). Replaces the old `src/components/Segmented.jsx` (deleted) — **same prop shape**, so call sites need only change the import. |
| `src/components/grain/Sheet.jsx` | `Sheet` | `{ open, onClose, title, header, headerActions, footer, scrollResetKey, size = 'md' \| 'lg', fixedHeight, children }` | **Prop-compatible with the current `src/components/Sheet.jsx`** so 25+ call sites in `Layout.jsx` are unchanged. Keeps: the shared scrim, the ref-counted body-scroll lock (lock `body` only, never `documentElement`) and, ref-counted beside it, the `visualViewport` watcher that publishes `--kb`, drag-to-dismiss by the grab zone (`>120px` or `>700px/s`), focus-in on open / restore on close, `aria-labelledby`, `scrollResetKey` → body `scrollTop = 0`. Loses: all glass, blur, radius, shadow. |
| `src/components/grain/Field.jsx` | `Field` | `{ label, hint, error, htmlFor, className, children }` | `.g-field` + `.g-label` + hint/error. |
| `src/components/grain/Field.jsx` | `TextField` | `{ label, value, onChange, placeholder, type = 'text', inputMode, multiline = false, rows = 4, hint, error, maxLength, autoFocus, disabled, name, id, className, ...rest }` | `Field` + `.g-input` / `.g-textarea`. `onChange(nextString)` — **the value, not the event**. |
| `src/components/grain/Select.jsx` | `Select` | `{ label, value, onChange, options, hint, error, disabled, id, className }` | `options: [{ value, label, disabled }]`. `onChange(nextValue)`. |
| `src/components/grain/Toggle.jsx` | `Toggle` | `{ label, sub, checked, onChange, onLabel = 'On', offLabel = 'Off', disabled, id, className }` | **The row IS the switch.** `.g-u2` with `role="switch"`, `aria-checked`, Enter/Space, a `.g-toggle-mark` square. `onChange(nextBool)`. |
| `src/components/grain/OptionList.jsx` | `OptionList` | `{ value, onChange, options, name, ariaLabel, className }` | Radio group: one `.g-opt` row per option (`role="radiogroup"` / `role="radio"`), arrow-key roving. `options: [{ value, label, sub, disabled }]`. **No mark** — the selected row is ink + the `.g-u--on` edge; see `.g-opt`. |
| `src/components/grain/Label.jsx` | `Label` | `{ as = 'span', className, children }` | `.g-label`. |
| `src/components/grain/EmptyState.jsx` | `EmptyState` | `{ label, children, action, bare = false, className }` | `.g-empty`. No icon prop — illustrations are banned. **`bare` (or simply omitting `label`) drops the caps label**: inside a sheet, or under a `.g-sec-head`, a label restates the head — "Notifications" over "NO NOTIFICATIONS YET", "Nothing running yet." beside "NO CHALLENGES YET". `action` is ONE node; if the head already carries a "+ New", pass none. |
| `src/components/grain/Skeleton.jsx` | `Skeleton` | `{ w = '100%', h = 12, className, style }` | One `.g-skel` bone. |
| `src/components/grain/Skeleton.jsx` | `SkeletonRows` *(named)* | `{ rows = 5, units = 2, className }` | `rows` bones sized to `units` — mirrors a `.g-group` so the swap to content never shifts layout. |
| `src/components/grain/Avatar.jsx` | `Avatar` | `{ src, alt, size = 32, name, className }` | Square avatar; falls back to initials from `name`. |
| `src/components/grain/Avatar.jsx` | `Ident` *(named)* | `{ src, name, handle, size = 32, badge, onPress, className }` | `.g-ident` — avatar + name + handle + optional badge node. |
| `src/components/grain/Badge.jsx` | `Badge` | `{ tone = 'dim' \| 'accent' \| 'neg', className, children }` | `.g-badge`. |
| `src/components/grain/Banner.jsx` | `Banner` | `{ tone = 'dim' \| 'err', action, className, children }` | `.g-banner`. |
| `src/components/grain/Table.jsx` | `Table` | `{ columns, rows, onRowPress, empty, className }` | `columns: [{ key, label, numeric = false, width }]`; `rows: [{ id, cells: { [key]: node } }]`. Wraps itself in `.g-scroll-x`. |
| `src/components/grain/Glyph.jsx` | `Glyph` | `{ icon, size = 28, className }` | `.g-glyph` — a tracker's emoji in a square hairline box. Replaces `TrackerGlyph`/`SubstrateIcon` tinting; **no per-substrate colour**. |
| `src/components/grain/Dock.jsx` | `Dock` | `{ util, children, className }` | `.g-dock` + `.g-dock-inner`; `util` renders into `.g-dock-util`, `children` into `.g-dock-main`. |
| `src/components/grain/Dock.jsx` | `Tab` *(named)* | `{ to, label, icon, active, onClick }` | `.g-tab` + `.g-tab-mark` when active. Ink, never accent. |
| `src/components/grain/Dock.jsx` | `DockAction` *(named)* | `{ onClick, ariaLabel, icon }` | `.g-dock-act` — the ink-filled quick-log rectangle. Mirrors with `[data-hand]`. |
| `src/components/grain/useScrub.js` | `useScrub` *(hook)* | `({ min, max, step, value, onChange, onCommit, fine, disabled, onPaint, zones, immediate, reactive, bigStep })` → `{ ref, dragging, live, floatLeft, factor, bind, get, set }` | The shared pointer-capture engine. **Every horizontal-drag mechanic must use it** — do not reimplement pointer handling. `onPaint(value, meta)` runs synchronously on every `pointermove`: write straight to DOM refs there (fill width, float position, value text) — **never `setState` per move**. `zones` maps x onto N equal zones (comb teeth, strata bars); `immediate` acts on `pointerdown` instead of waiting out `INTENT_PX`; `reactive` re-renders on each step crossing when the screen can afford it; `bigStep` (default 10) is the `Shift+←/→` multiplier. |
| `src/components/grain/constants.js` | — | see §D.2 | The mechanic constants. Import; never inline a magic number. |

Beyond §D.2, `constants.js` also exports `FINE_LABEL` (the `×¼` / `×⅟₁₂`
suffixes the scrub bubble prints), `EASE_OUT` (the easing as a cubic-bezier array
for JS animation) and `DUR_SHEET` (the sheet duration in seconds). Same rule:
import them.

**Also shipped (additive — the table above is the guaranteed floor, not the ceiling):**

| file | export | purpose |
| --- | --- | --- |
| `src/components/grain/index.js` | barrel | Re-exports every primitive so a screen can pull several in one line. Importing the specific file is equally correct. |
| `Row.jsx` | `List` *(named)* | `.g-list` wrapper — `Group`'s twin for data rows (§C.10). |
| `MarginJot.jsx` | `JotLine` *(named)* | `{ time, children }` — a committed `.g-jot .g-jot--done` line, the read-only counterpart to the input. |
| `Comb.jsx` | `clampComb` *(named)* | `(v, teeth, min)` — clamps a comb value into range. |
| `src/components/grain/spec.js` | `serializeSpec`, `parseSpec`, `specItems`, `goalLine` | **SPEC TEXT — the grammar and its parser.** Pure: no React, no store, no services. `serializeSpec(tracker, substrateHint)` writes a tracker's whole configuration as `key: value` lines; `specItems(...)` returns the `{ key, label, value }` array `SpecList` renders; `parseSpec(text)` reads the lines back (first colon splits, keys case-insensitive, `#` comments and blanks ignored, order irrelevant, unknown keys collected in `errors`) — **it never throws**, so a pasted spec can rebuild the same tracker in the create flow. `goalLine(goal, scale)` formats a goal as one sentence. |
| `src/utils/grain.js` | `cx`, `clamp`, `snapToStep`, `ratio`, `pct`, `pctStr`, `hhmm`, `formatClockMs`, `toMs`, `dayKey`, `isToday`, `rightAlign`, `tapStats`, `initials`, `specToText`, `prefersReducedMotion` | Pure, DOM-free helpers the primitives share (called inside `pointermove` / rAF ticks). No React, no store, no trackers — presentation only. |

Primitives additionally accept these props beyond the table, all optional and
backwards-compatible: `ariaLabel` on `CoreSample`/`Bars`/`Spark`/`Strata`/`DayDots`;
`top`/`bare`/`flush` row modifiers on `ScrubRow`, and `top` on `Comb`/`TapCounter`/
`RunningBand`; `ScrubRow.wrap` (set `false` to supply your own `.g-scrubwrap`);
`Row.rowClassName` (classes for the inner `.g-row`); `TapCounter.typed`;
`RunningBand.idleLabel`; `Bars.format`; `Strata.disabled`. `Row.units` has **no
default** — omitted means "infer": `2` when the row is interactive, `1` otherwise.
`Btn`, `Chip`, `Select`, `Row` and `TextField` forward refs.

### D.2 `src/components/grain/constants.js` — normative values

```js
export const UNIT = 28
export const TAP_MIN = 44

// SCRUB
export const INTENT_PX = 4        // horizontal movement before a drag is a drag —
                                  // below this a tap must NEVER set a value
export const FINE_1_PX = 44       // vertical distance away from the row → ×1/4
export const FINE_2_PX = 110      // → ×1/12
export const FINE_1 = 0.25
export const FINE_2 = 1 / 12
export const FLOAT_EDGE_PX = 46   // clamp for the bubble's left, both edges

// COMB
export const COMB_TEETH = 10

// TAP TEMPO
export const TAP_SETTLE_MS = 2000
export const TAP_GAP_DIVISOR = 45 // dot marginLeft = clamp(gapMs / 45, 4, 46)
export const TAP_GAP_MIN = 4
export const TAP_GAP_MAX = 46
export const TAP_SLOWED_RATIO = 1.6 // last gap > first * this ⇒ "you slowed down"

// RUNNING BAND
export const HOLD_MS = 330
export const NOMINAL_MS = 45 * 60 * 1000

// STRATA
export const STRATA_DEFAULT_PERIODS = 7

// SHEET
export const DISMISS_OFFSET = 120
export const DISMISS_VELOCITY = 700

// HAPTICS — the intent name passed to utils/haptics.js#haptic()
export const HAPTIC = {
  dragStart: 'light',   //  10ms — the drag was recognised (past INTENT_PX)
  step: 'select',       //   4ms — every step crossing
  commit: 'medium',     //  14ms — release / value written
  tap: 'light',         //   9ms — a tap-tempo rep
  clockStart: 'heavy',  //  20ms — the hold succeeded
  clockStop: 'medium',
  jot: 'medium',        //  a line committed
  pick: 'select',       //  strata day change, chip pick, tab switch
}
```

`utils/haptics.js` is unchanged and stays the only vibration call site.

### D.3 Gesture accessibility — required on every mechanic

Accessibility is a requirement, not a nicety. Each mechanic implements **all** of:

| mechanic | role | aria | keys | typed fallback |
| --- | --- | --- | --- | --- |
| ScrubRow | `slider` | `aria-valuemin/max/now`, `aria-valuetext` (the formatted value), `aria-label` | `←/→` ±1 step · `Shift+←/→` ±10 · `Home/End` min/max · `Enter` type mode | `Enter`, or a click on `.g-v`, swaps the row into an inline `.g-input` (`inputMode="decimal"`, `parse()`); `Enter` commits, `Escape` cancels |
| Comb | `slider` | `aria-valuemin/max/now`, `aria-valuetext` (`"7 — steady"`) | `←/→` ±1 · `Home/End` · `1–9`/`0` set directly | number keys |
| TapCounter | `button` | `aria-label`, `aria-live="polite"` on the count | `Enter`/`Space` = one tap | `Enter` on the count opens an inline `.g-input` for the total |
| RunningBand | `button` | `aria-pressed` = running, `aria-label` toggles Start/Stop | `Enter`/`Space` toggles (**no hold required on keyboard**) | manual session entry via `TimeEntrySheet` |
| MarginJot | native `input` | `aria-label`, `enterkeyhint="done"` | `Enter` commits | it *is* the typed path |
| Strata | `slider` | `aria-valuemin/max/now`, `aria-valuetext` (the day label) | `←/→` ±1 period · `Home/End` | a `Select` of dates in the detail sheet |

Additional invariants:

- `:focus-visible { outline: 2px solid var(--ac); outline-offset: 2px }` — the one
  place chrome may use the accent, because it is a live state.
- All drag surfaces: `touch-action: pan-y` (horizontal mechanics) or
  `manipulation` (tap/hold), `user-select: none`, `-webkit-user-select: none`,
  `-webkit-tap-highlight-color: transparent`.
- `setPointerCapture(ev.pointerId)` on `pointerdown`; handle `pointerup`
  **and** `pointercancel` identically.
- `ev.preventDefault()` inside `pointermove` only **after** the intent threshold
  is passed, so a vertical scroll gesture is never swallowed.
- Under `prefers-reduced-motion: reduce`: no tooth/strata transitions, no
  `.g-pulse--go`, sheets appear without the slide.

---

## E. Stylesheet partials

`scripts/build-main-css.js` concatenates `src/styles/main/*.css` in **filename
order** into `public/main.css`. Do not edit `public/main.css`.

**Delete every existing partial.** All 39 files (`00-base.css`, `05-sky.css`,
`05-sky-elements.css`, `06-instruments.css`, `10-shell.css`, `11-desktop.css`,
`20-cards.css`, `22-folders.css`, `23-discover.css`, `24-supporter.css`,
`30-feed.css`, `32-profile.css`, `33-progress.css`, `34-challenges.css`,
`35-quicklog.css`, `36-notifications.css`, `37-feed-social.css`,
`38-moderation.css`, `39-share.css`, `40-sheet-forms.css`, `41-list.css`,
`42-entry-bars.css`, `43-structured.css`, `44-detail.css`, `45-emoji.css`,
`46-time.css`, `47-focus.css`, `48-cricket.css`, `50-viz.css`,
`52-analytics.css`, `53-distribution.css`, `60-skeleton.css`, `70-toast.css`,
`72-swipe.css`, `73-celebrate.css`, `74-ptr.css`, `80-hand.css`,
`82-nav-order.css`, `90-landing.css`, `92-onboarding.css`) are replaced by the
fifteen below. There are **no feature partials** — features compose the
vocabulary.

| # | file | owns |
| --- | --- | --- |
| 1 | `00-base.css` | Reset, `html`/`body`/`#root`, box-sizing, scrollbar hiding, `overscroll-behavior`, `--scroll-buffer`, the sans stack + `tabular-nums`, `:focus-visible`, base `h1–h4`/`p`/`a`/`button`/`input` normalisation, `@media (prefers-reduced-motion)`, the `g-fade` / `g-breathe` / `g-spin` / `g-ping` keyframes. |
| 2 | `01-unit.css` | `.g-u`, `.g-u2`, `.g-u4`, `.g-u--top/--bare/--flush/--press/--on`, `.g-row`, `.g-row--pe`, `.g-k`, `.g-k--stack`, `.g-v`, `.g-v--ac`, `.g-v--q`, `.g-sub`, `.g-row-icon`, `.g-chev`, `.g-group`, `.g-list`, `.g-hr`, `.g-hr--strong`. |
| 3 | `02-layout.css` | `.g-app`, `.g-page`, `.g-page-head`, `.g-page-note`, `.g-page-meta`, `.g-sec`, `.g-sec-head`, `.g-stack`, `.g-cols`, `.g-cols-3`, `.g-cols-4`, `.g-spread`, `.g-inline`, `.g-grow`, `.g-bleed`, `.g-scroll-x`. |
| 4 | `03-type.css` | `.g-h1`, `.g-h2`, `.g-h3`, `.g-hero-num`, `.g-label`, `.g-lede`, `.g-count`, `.g-num`, `.g-dim`, `.g-ink`, `.g-ac`, `.g-neg`, `.g-trunc`, `.g-nowrap`, `.g-sr`, `.g-mt-1`…`.g-mt-5`, `.g-mb-1`…`.g-mb-5`, `.g-fade`. |
| 5 | `10-controls.css` | `.g-btn` + all modifiers, `.g-chip` + modifiers, `.g-chip-strip`, `.g-seg`, `.g-seg-btn`, `.g-toggle`, `.g-toggle-mark`, `.g-opt`, `.g-opt-mark`, `.g-check`, `.g-scheme-grid`, `.g-scheme-swatch`, `.g-scheme-dot`. |
| 6 | `11-forms.css` | `.g-field`, `.g-field-hint`, `.g-field-err`, `.g-input`, `.g-input--err`, `.g-textarea`, `.g-select`, `.g-select-wrap`, `.g-search`, `.g-search-in`, `.g-form-foot`, the coarse-pointer date/time rule. |
| 7 | `20-mechanics.css` | `.g-scrubwrap`, `.g-scrub`, `.g-fill`, `.g-fill--live`, `.g-mark` + modifiers, `.g-float` + `--on` + `i`, `.g-combwrap`, `.g-comb`, `.g-tapper`, `.g-taps`, `.g-pulse`, `.g-pulse--go`, `.g-band`, `.g-band--live`, `.g-strata`, `.g-jot`, `.g-jot-gut`, `.g-jot-in`, `.g-jot-text`, `.g-jot--done`. |
| 8 | `30-charts.css` | `.g-core*`, `.g-bars`, `.g-bar*`, `.g-bars-axis`, `.g-goal-line`, `.g-daydots`, `.g-daydot*`, `.g-dist*`, `.g-progress`. |
| 9 | `40-sheet.css` | `.g-sheet-layer`, `.g-sheet-scrim`, `.g-sheet`, `.g-sheet-grab`, `.g-sheet-head`, `.g-sheet-title`, `.g-sheet-actions`, `.g-sheet-body`, `.g-sheet-foot` + the ≥720px centred-modal form. |
| 10 | `50-chrome.css` | `.g-dock*`, `.g-tab*`, `.g-status*`, `.g-clock-chip`, `.g-clock-chip-inner`, `.g-topbar`. |
| 11 | `60-feedback.css` | `.g-empty`, `.g-skel`, `.g-skel--soft`, `.g-toaster`, `.g-toast*`, `.g-banner*`, `.g-badge*`, `.g-spin`. |
| 12 | `70-identity.css` | `.g-avatar*`, `.g-ident*`, `.g-handle`, `.g-glyph`, `.g-emoji-grid*`, `.g-emoji-cell`, `.g-banner-img`. |
| 13 | `75-tables.css` | `.g-table`, `.g-th`, `.g-td`, `.g-td--num`, `.g-tr--press`, `.g-spec`, `.g-spec-k`, `.g-spec-v`, `.g-spec-link`. |
| 14 | `80-hand.css` | `[data-hand='left']` mirroring for `.g-dock-main`, `.g-dock-util`, `.g-clock-chip-inner`, `.g-form-foot`, `.g-jot-gut`. |
| 15 | `90-desktop.css` | `@media (min-width: 1000px)`: `.g-rail`, `.g-rail-link`, the shifted `.g-page`, hiding `.g-dock`. |

---

## F. Screen patterns

### F.1 A page

```jsx
<main className="g-page">
  <PageHead title="Friday" note="4 of 6 kept. 2 short." actions={/* search · filter · folders */}
            meta={<DayDots days={week} ariaLabel="5 of the last 7 days kept" />} />

  {foldersOpen && <ChipStrip>{/* folder chips */}</ChipStrip>}

  <Section label="Needs you">
    <Group>
      <ScrubRow label="Water" min={0} max={2000} step={50} target={2000} … />
    </Group>
  </Section>

  <Section label="Everything" action={<Btn size="sm" variant="quiet">Full spec</Btn>}>
    <Group>
      {trackers.map((t) => <CoreSample key={t.uri} band label={…} days={…} to={…} />)}
    </Group>
  </Section>
</main>
```

Rules: title block (the dim sentence stacked under the title, the optional
record line under that, tools beside) →
chip strips (optional, toggled from the head's tools; a strip with an active
selection stays pinned open) → sections of
hairline-bounded row groups. **No hero card, no tile grid, no glass panel.** The
old `HeroInstrument`/`InstrumentTile` two-column board becomes a single column of
`CoreSample` bands — one per tracker, today at the right edge — which reads as a
core. On the home board they take the stacked 4u `band` form (`.g-core--band`,
§C.4) so each tracker reads as an item; the 2u inline form is for secondary
sites (Insights, profiles).

### F.2 A sheet

```jsx
<Sheet open={open} onClose={onClose} title="Log water"
       footer={<Btn variant="primary" block onClick={save}>Save</Btn>}>
  <Section label="Today">
    <div className="g-scrubwrap"><ScrubRow … /></div>
  </Section>
  <Strata items={week} selectedIndex={sel} onSelect={setSel} />
  <Section label="Detail"><SpecList items={spec} /></Section>
</Sheet>
```

Grab zone → head (title + actions) → scrolling body → sticky `.g-sheet-foot`
holding the single primary action. Every save control is in the footer, at the
thumb.

### F.3 A detail view

```
.g-topbar          2u   ← back · name · ⋯
.g-hero-num        4u   ← today's value, and .g-v--ac if derived/live
Group              — the log row (ScrubRow / Comb / RunningBand / MarginJot / form trigger)
Strata             — the last 7/28 periods; drag to rewind the row above
Section "Trend"    — Bars, height 4u, with a .g-goal-line if a goal exists
Section "History"  — 1u rows, day-grouped, newest first
Section "Spec"     — SpecList + every setting inline (nothing behind a threshold)
```

Settings are **not** hidden behind a `⋯` menu the way the Observatory hid them —
rule 5. The `⋯` opens destructive/rare actions only (archive, delete, export,
report). Everything configurable is a row in the Spec section.

### F.4 A settings screen

One `.g-page`. Each group is a `Section` with a `.g-label` head and a `Group` of
rows. Every control is a row: `Toggle` for booleans, `OptionList` for enums,
`Row` + `chevron` to open a sub-sheet, `TextField` inside a `Field` for free text.
`Segmented` only where the options are ≤3 and mutually exclusive at a glance
(theme, hand). No accordions, no "Advanced" gate.

### F.5 The bottom dock

```jsx
<Dock util={<><NotifBell /><ThemeToggle /><SettingsLink /><span className="g-status">…</span></>}>
  <div className="g-dock-tabs">
    {order.map((k) => <Tab key={k} to={TABS[k].to} icon={…} label={…} active={…} />)}
  </div>
  <DockAction onClick={openQuickLog} ariaLabel="Quick log" />
</Dock>
```

- A `--tap`-high util shelf (bell · theme · settings · status strip) above a 2u
  main row (tabs + the ink-filled action cell). The dock's own box is
  `--dock-h-base` = 2u + `--tap` = 100px + safe area; the band pages reserve is
  `--dock-h`, which grows by 2u while `.g-clock-chip` is showing
  (`<html data-clock="running">`).
- **Sticky, not fixed** — the document is the scroll region and `--scroll-buffer`
  keeps iOS from reflowing it. Preserve both mechanics exactly.
- `preferences.navOrder` and `utils/navConfig.js` (`displayOrder`/`toCanonical`)
  are unchanged: the order is stored right-handed and mirrored for left.
  `[data-hand='left']` also flips `.g-dock-main` and `.g-dock-util` to
  `row-reverse` so the action cell and the tool cluster land under the thumb.
- Active tab = ink text + a 2px ink `.g-tab-mark`. **No accent on nav, ever.**
- **Tab words are whole words** (`Home · Feed · Stats · Arena · You`). Five tabs
  share 288px at 320px, so the budget is about five characters each; if a tab
  ever needs more, change what the dock shows rather than shipping a stump.
- No FAB. Desktop uses a `.g-btn--primary .g-btn--block` at the top of `.g-rail`.

---

## G. Banned

None of the following may appear anywhere in `src/`, `public/theme.css` or the
partials. A grep for each must return nothing outside this document.

| banned | includes |
| --- | --- |
| **Glass / translucency** | `backdrop-filter`, `-webkit-backdrop-filter`, translucent "surface" fills, `color-mix(… transparent)` used as a panel background. Panels do not exist. |
| **Blur** | `filter: blur()`, blur in transitions, blur-in entrances, the `RISE`/`PANEL`/`fade-in`/`pop` blur keyframes. |
| **Shadow** | `box-shadow` as a drop shadow, `--shadow-sm/--shadow/--shadow-lg`, `text-shadow`. The only permitted `box-shadow` is an **inset hairline** (`inset 0 0 0 1px`, `inset 2px 0 0`) used by `.g-u--on`, `.g-core-cell--today`, `.g-daydot--today`. |
| **Radius** | any non-zero `border-radius` except `50%` on `.g-taps i` and `.g-pulse`. No pills, no rounded cards, no rounded avatars, no rounded chips. |
| **Monospace** | `--font-mono` references, `ui-monospace`, `.tnum`, `.sec-label`, the "instrument voice". One family only. |
| **Gradients** | `linear-gradient`, `radial-gradient`, `conic-gradient` — including skeleton shimmer and the dock's cloud bank. |
| **Gold / glow** | `--glow-accent`, `--accent-*` seeds, any warm signal colour, `--dock-ink`. |
| **Per-substrate colour** | `--kind-*` in new code, the `--k` custom prop, `SUBSTRATE_META[x].color`, tinted icons. Substrates are told apart by name and shape. |
| **The sky** | `SkyBackdrop.jsx`, `SkyElements.jsx`, `SkyKicker.jsx`, `utils/sky.js`, `utils/skyElements.js`, every `--sky-*` token, `?skyt=`/`?wx=`/`?flyby=` dev overrides, `--sky-pan` parallax, `<meta theme-color>` tinting beyond a flat `--pa`. |
| **Retired components** | `HeroInstrument`, `InstrumentTile`, `PageGreeting`, `OrbitAvatar`, `instruments/TickRuler`, `instruments/WeekSegments`, `instruments/MiniSpark`, `ProgressRing`, `Sparkline`, `Heatmap`. |
| **Retired widgets** | steppers (`+`/`−` buttons on a row), range `<input type="range">`, star ratings, picker wheels, switch toggles, circular progress rings, FAB circles. |
| **Motion** | springs, bounce, `scale()` past 1, y-slide entrances, layout-animated pills (`layoutId` tab indicators), parallax. |
| **Gating** | any "unlock at level N" applied to *configuration*. Premium **colour schemes** stay gated (a lexicon-backed reward) — nothing else. |

### Deleted files

`src/components/SkyBackdrop.jsx`, `SkyElements.jsx`, `SkyKicker.jsx`,
`PageGreeting.jsx`, `HeroInstrument.jsx`, `InstrumentTile.jsx`, `OrbitAvatar.jsx`,
`ProgressRing.jsx`, `Sparkline.jsx`, `Heatmap.jsx`, `Segmented.jsx` (moved to
`grain/`), `Sheet.jsx` (moved to `grain/`), `Skeletons.jsx` (moved to `grain/`),
`src/components/instruments/*`, `src/utils/sky.js`, `src/utils/skyElements.js`.

### Preserved — do not break

- `preferences.scheme` (all 12 ids), `preferences.hand`, `preferences.navOrder`,
  `preferences.theme` (`light`/`dark`/`system`), `preferences.autoShareEnabled`,
  `preferences.defaultEngagement`, `preferences.onboardedAt`.
- `isSchemeUnlocked()` and the leveling/referral premium-scheme rewards.
- `utils/navConfig.js` mirroring, `utils/haptics.js`, `utils/scale.js`,
  `utils/goals.js`, `utils/metrics.js`, `utils/analytics.js`, `utils/leveling.js`
  — Grain is presentation only; **no derivation logic changes**.
- The document-scroll shell: sticky chrome, `--scroll-buffer`, the body-only
  scroll lock. These are iOS-PWA workarounds, not style.
- `data-ui-style` on `<html>` and `constants/uiStyles.js` ids.
