> # ⚠ RETIRED — 2026-07-28
>
> **The Observatory was superseded by GRAIN on 2026-07-28. Nothing in this file
> describes the current app.** The live sky, the glass panels, the monospace
> instrument voice, the gold signal, the blur budget, the instruments
> (`TickRuler`/`WeekSegments`/`MiniSpark`), `HeroInstrument`, `InstrumentTile`,
> `PageGreeting`/`SkyKicker`, `OrbitAvatar` and the FAB are all gone. The
> `--sky-*`, `--glow-*`, `--shadow-*` and `--kind-*` tokens no longer exist.
>
> **The binding design contract is now [`grain.md`](./grain.md)**, with
> [`grain-rig.html`](./grain-rig.html) as the interaction reference. Build
> against those; do not follow anything below.
>
> This file is kept as the record of a real design era — it is the only place
> the reasoning behind the sky, the time-of-day palette and the instrument
> vocabulary is written down. Read it as history, never as instruction. (The
> time-of-day maths itself also survives in `src/utils/sky.js`, unused for
> rendering.)

---

# The Observatory — design system contract *(historical)*

The app's visual identity: **personal telemetry under a living sky**. The
background is a real-time sky gradient that tracks the user's local clock
(sunrise, day, golden hour, sunset, dusk, night); content sits on translucent
glass panels; data speaks in a monospace voice; one warm signal color (starlight
gold by default) carries every action and every "your progress" mark.

This file *was* the contract for anyone (human or agent) touching styles. The
mockups it encodes were approved on 2026-07-06 and retired on 2026-07-28.

## The five rules

1. **The sky holds state, never data.** Time of day, greetings, sync status and
   page identity may sit directly on the sky. Records, charts, entries, forms
   and lists always sit on glass.
2. **Glass replaces cards.** One border weight (1px), one fill, `--radius`
   corners. No decorative box-shadows and no per-card backdrop blur — depth
   comes from the sky behind. Blur is reserved for CHROME: header, bottom nav,
   sheets, popovers, FAB.
3. **The accent is the only signal.** Progress, streaks, active states, primary
   buttons, "you" markers. Semantic red/green/amber keep their fixed meanings.
   Charts' neutral data lines use `--color-data`. Nothing else gets color.
4. **Two voices, never mixed in one string.** The mono voice
   (`--font-mono`) speaks every label, value, date, unit and count. The humanist
   voice (`--font-sans`) speaks names, notes, titles, buttons and body text.
5. **Light mode is daytime.** The same structure under a morning sky: frosted
   white glass, dark ink text, the gold deepens to amber. Users can pin
   always-night or always-day; "auto" follows their local clock.

## Token reference (defined in `public/theme.css`)

Sky (set live by `src/utils/sky.js` via inline custom properties on `:root`;
static per-mode fallbacks exist in theme.css so first paint is correct):

| Token | Meaning |
| --- | --- |
| `--sky-0`..`--sky-3` | Gradient stops, zenith → horizon-ish → ground |
| `--sky-horizon` / `--sky-horizon-a` | Horizon glow color / alpha |
| `--sky-stars` | Star-field opacity 0–1 |
| `--sky-sun` | Sun/moon halo opacity 0–1 |
| `--sky-sun-color` | Sun/moon halo tint (static fallback in theme.css; the engine may override) |

Surfaces & text (mode-dependent, as today — components keep using the same
names; only the values changed):

- `--color-bg` — opaque deep fallback (splash, chrome color-mix base). The page
  background itself is the `.sky-backdrop` element, NOT this token.
- `--color-surface` — panel glass (dark mode: darkening navy glass; day mode:
  frosted white). `--color-surface-2/3` step up for nesting/hover.
- `--color-bg-elevated` — sheet/popover glass, much more opaque for legibility.
- `--color-border` / `--color-border-strong` — hairlines on glass.
- `--color-text` / `-secondary` / `-muted` — as before.
- `--color-accent` / `-strong` / `-soft` / `--color-on-accent` — the signal.
  Every scheme is an **Observatory atmosphere** (theme.css): a full kit of
  night/day accent pair + glass tint + kind family + a `--sky-filter` sky
  condition (Mist = overcast, Nebula = violet-rotated, …). Scheme IDs are
  stable for the preferences lexicon; the designs are Observatory-native.
  Night accents are luminous (L 72–84%); day accents pick a warmer/deeper
  HUE at L 28–40% — never just a darkened night tint (the mustard-brown
  trap).
- `--glow-accent` — the one sanctioned glow (`box-shadow` value). Use on
  primary buttons, the active dot, "met goal" marks. Sparingly.
- `--color-data` — neutral chart-line blue (dark `#9fb8ff`-ish, day
  `#2f5fbf`-ish). Series beyond the first use `--kind-*`.
- `--kind-number/list/dataset/project` (+ `-soft`) — unchanged derivation.
- `--color-input-bg` / `--color-input-border` — glass inputs.
- `--color-overlay` — sheet scrim (deep night-navy, not pure black).
- `--shadow-sm/--shadow/--shadow-lg` — retained but soft-to-none; only sheets,
  popovers and the FAB should reference shadows at all.
- **Radius scale is 0** — the Observatory is square-edged: panels, chips,
  buttons, sheets, the dock and every gauge bar/segment are hard rectangles
  (all `--radius-*` tokens resolve to 0; never hardcode a px radius).
  **Circles are reserved for points and dials** — day-dots, orbs, avatars,
  rings, the status dot, steppers and the FAB set `border-radius: 50%`
  directly and deliberately stay round.
- **Day accent is SUN AMBER, not darkened gold** — gold dimmed to text-legible
  lightness reads mustard-brown on daylight glass, so light mode shifts the
  accent hue warmer via the `--accent-h-light/--accent-s-light` seeds (default
  scheme: hue 27 at 37% lightness). Night keeps starlight gold.
- `--font-mono` — the instrument voice (system mono stack).
- `--font-sans` — unchanged system sans.

## Recipes (copy these exactly)

**Glass panel** (any card/tile/row container):

```css
background: var(--color-surface);
border: 1px solid var(--color-border);
border-radius: var(--radius);
/* no box-shadow, no backdrop-filter */
```

**Mono label** (section headers, meta rows, chips, units, axis text):

```css
font-family: var(--font-mono);
font-size: 0.62rem;
font-weight: 500;
letter-spacing: 0.14em;
text-transform: uppercase;
color: var(--color-text-muted);
```

**Reading** (a number the user cares about):

```css
font-family: var(--font-mono);
font-variant-numeric: tabular-nums;
font-weight: 500;
color: var(--color-text);
```

**Primary button**: solid `--color-accent` pill (`--radius-pill`), text
`--color-on-accent`, `box-shadow: var(--glow-accent)`, sans 650 weight.
**Ghost button**: transparent, `1px solid var(--color-border-strong)`,
`--color-text`. **Active pill** (tabs, segmented): `--color-accent-soft` fill +
accent text (the existing `.tab-indicator` pattern is already correct).
**"Needs you" hairline** (Quick Log open rows, the challenge YOU panel / your
leaderboard row): `border-color: var(--color-border-accent)` — one token, never
a bespoke color-mix. Tracker CARDS do NOT use it — a card is quiet glass with a
muted hairline and no left-edge spine; the home hero earns its emphasis from
size, not a colored border.

**Instrument-label exception to rule 4**: on GAUGES — the home hero's label
row and instrument tiles — the tracker name is part of a composed mono reading
("WATER — NEEDS 750 MORE") and deliberately wears the instrument voice. On
rows, cards, sheets and anywhere the name stands alone as a human word (list
rows, feed cards, profile, detail headers) it stays sans. Don't "fix" either
direction.

## Color discipline (the competing-colors rules)

One screen, one signal. Concretely:

- **Semantic colors are for stakes, not states.** `--color-negative` =
  errors/destructive only. `--color-warning` = offline/risky only.
  `--color-positive` = success TOASTS only. A completed thing — done
  milestone, kept day, met goal, "DONE" chip, a ✓ anywhere — is the ACCENT,
  never green. Green next to gold is exactly the competition this rule kills.
- **Kind tint is identity, not decoration.** `--kind-*`/`--k` may appear in
  exactly two places: the glyph tile (soft fill + icon) and chart series
  (day-dots, sparklines). Never on chips, buttons, progress fills, focus
  rings or text. Cards carry NO left-edge spine at all (neither kind nor
  accent) — just a muted hairline; a per-type or accent edge read as a stray
  colored bar. Every glyph tile ALWAYS carries its own 1px `--color-border`
  hairline — a borderless fill floats as a white blob on near-white day sheets.
- **Day-group / section labels sit NAKED on the sky** — the mono-label recipe,
  no band, no pill, no full-width translucent strip behind them. Bands read as
  the old design and die in day-mode contrast.
- **No halo rings.** Never fake a gap with `box-shadow: 0 0 0 Npx
  var(--color-bg)` around tiles/avatars (it renders as a white blob over the
  day sky). Timeline rails are a 1px `--color-border` line that simply stops
  at the tile; tiles get at most their own 1px border.
- **Muted text never sits on translucent mid-tones.** `--color-text-muted` is
  legal on the sky and on `--color-surface`; anything lighter/busier needs
  `-secondary` or the naked-label treatment above.

## Hard constraints

- **Never hardcode a hue.** Every color comes from a token. The only literal
  colors permitted in partials are white/black **alpha neutrals**
  (`rgba(255,255,255,.x)` / `rgba(0,0,0,.x)`) where a token genuinely doesn't
  fit — prefer tokens first. Sky colors live ONLY in `src/utils/sky.js`.
- **Never rename or remove a selector** — JSX references them. Restyle in
  place. Do not edit JSX from a CSS task.
- **Preserve the iOS PWA chrome mechanics byte-for-byte in spirit**: sticky
  (not fixed) header/nav, `--header-h`, `--scroll-buffer`, all
  `env(safe-area-inset-*)` paddings, z-index layering, the `.app` min-height
  trick, `transform: translateZ(0)` compositor hints. See the comments in
  `10-shell.css` — they are load-bearing.
- **Thumb-first**: primary actions live at the bottom (entry bars, sheet
  footers, FAB). Never migrate a primary control upward. Tap targets ≥
  `--tap`. The `[data-hand]` mirroring rules must keep working.
- **Blur budget**: `backdrop-filter` on header, bottom nav, sheets, FAB,
  popovers ONLY. Cards, list rows, chips, widgets: plain translucency.
- **Remove** decorative accent gradients (`linear-gradient(...accent...)`),
  large colored glows, and colored soft shadows wherever found. The sky is the
  atmosphere now.
- **Motion**: follow the Motion section below — the camera moves, elements
  don't perform. Respect `prefers-reduced-motion`. Star twinkle and sky
  transitions are the SkyBackdrop's job, nobody else's.

## Surface notes

- **There is NO top chrome on mobile** — the sky owns the top of the screen;
  every control lives at the thumb. The dock (sticky bottom, existing iOS
  mechanics) is two rows: (1) the floating glass tab dock with one lucide
  icon per tab (`navConfig` `Icon`; active = accent icon over the sliding
  `--color-accent-soft` pill) + a separated accent SQUARE quick-log button (a
  deliberate gap apart, dock height, `--glow-accent`); (2) the former top
  chrome — the telemetry status strip (`● SYNCED hh:mm` / `OFFLINE·n`) and the
  bell/theme/settings icons — naked on the sky beneath. Handedness mirrors both
  rows. The dock stands in a **cloud bank**: a `::before` on `.bottom-nav`,
  solid `--sky-cloud` (a per-mode, live-sky-derived, `--sky-filter`-weathered
  token) behind the rows, masked to taper fully transparent at its top — NO
  horizontal bleed (a negative inset there scrolls the whole page sideways).
  The dock's at-rest chrome (inactive tab icons, the bell/theme/settings
  cluster, the sync strip) reads through **`--dock-ink`**, NOT `--color-text-muted`:
  at dawn/sunrise/golden hour/sunset the near-ground cloud bank turns bright
  while the UI is still in dark mode, so the light whisper-muted ink would wash
  out — `--dock-ink` blends the muted color toward a deep scheme-tinted ink in
  proportion to `--sky-horizon-a` (high only during those glowing transitions,
  ~0 at night/midday). The chrome darkens to read dark-on-bright when the
  horizon glows and stays the light whisper on the dark night sky; the living
  sky itself is never dimmed for legibility.
- **FAB**: desktop-only (accent circle + `--glow-accent`); mobile's quick-log
  affordance is the dock square.
- **Sheets**: `--color-bg-elevated` glass, `--radius-lg` top corners, grab
  handle `--color-border-strong`, scrim `--color-overlay`, footer buttons
  full-width primary.
- **Charts/viz**: line/area = `--color-accent` for "your metric vs goal",
  `--color-data` for neutral series; grid lines `--color-border`; goal targets
  = dashed `--color-border-strong` line with a mono label. Heatmap/calendar
  cells become glowing dots: `border-radius: 50%`, intensity = muted→data→
  accent, top intensity may carry a faint accent glow.
- **Empty states**: quiet mono label + sans sentence; no illustration boxes.
- **Landing page**: the sky IS the hero (SkyBackdrop renders there too). Kill
  `.lp-glow` and the gradient logo mark; the wordmark sits directly on the sky
  with a gold accent dot; sign-in card is sheet-grade glass.

## Motion (the camera)

One metaphor governs every animation: **you are looking through an instrument
at a fixed sky. The CAMERA moves; elements never perform.** Nothing pops,
bounces, springs past 1, or slides up to introduce itself — those were the
old app's moves. The shared vocabulary lives in `src/utils/motion.js`
(framer values) and mirrors `--ease-out` in CSS.

- **Navigation is a pan.** Switching tabs swings the view: the outgoing page
  slips aside and softens, the incoming one glides in from the side it lives
  on and resolves into focus (`RoutedPages` — `PAN_DISTANCE`, blur ≤7px,
  ~0.38s glide). The star field, horizon glow and sun drift a smaller step the
  OPPOSITE way (`--sky-pan`, cumulative, clamped ±64px; layers are widened in
  05-sky.css so no edge ever shows). The gradient itself never pans — the
  void has no features to move.
- **Loading is defocus.** Skeletons are cloud-mist (`.skel`: blurred patches
  that drift sideways and breathe slowly — never a shimmer sweep), and the
  WHOLE placeholder subtree — panels, borders, bones — wears `.sk-soft`
  (a slight blur on the skeleton root), so the loading state is one
  defocused surface, never crisp empty panels. The swap to content is a
  RACK FOCUS: `Crossfade` overlaps the two (`mode="popLayout"`) and the
  `FOCUS` exit stays blurred all the way out, so the real content takes the
  mist's place while still out of focus and then sharpens (blur 9→0, ~0.5s).
  There is never a crisp empty frame between states. Empty states use
  `.fade-in`; images blur-up (`.img-fade`). Loading should feel like waiting
  for the sky to clear.
- **Sheets are ground objects.** They rise from the bottom edge and drop back
  (unchanged physics); their scrim fades its own dim+blur in from frame zero
  (`sheet-scrim-in` — never animate a parent's opacity over a backdrop-filter,
  Safari defers the blur).
- **Confirmations materialize.** A kept check, a like fill, a ticking counter
  reading: sharpen + settle (`MATERIALIZE`, scale from ≤0.9, tiny blur, no
  overshoot). Press feedback (`:active` scale ~0.94–0.96, `whileTap`) is
  physical touch and stays.
- **Celebrations are the one indulgence** — the particle burst may fly, but
  the pill still focuses in rather than bouncing.
- **Reduced motion**: pans/parallax/mist all collapse to instant or opacity-
  only states (`useReducedMotion` in JSX, the global kill in 00-base.css,
  per-rule guards in 60-skeleton.css).

## Sky engine (`src/utils/sky.js`)

Pure module. `skyAt(date)` → `{ stops: [c0,c1,c2,c3], horizon, horizonA,
stars, sun, mode, phase }` where `mode` is `'light'|'dark'` (flips ~07:10 /
~19:20 local) and `phase` is a label (`night|dawn|sunrise|morning|day|
golden|sunset|dusk`) usable for greetings. Keyframes are hand-tuned RGB stops
interpolated linearly by clock time; pinned modes use the fixed frames
`PINNED_DARK` (a deep clear night) and `PINNED_LIGHT` (mid-morning).
`SkyBackdrop` (mounted once at the app root) applies the values as inline
custom properties on `<html>` and re-renders every minute + on
visibility/focus. The theme choice `'system'` (storage value kept for
compatibility) now means **auto / live sky**; `'light'`/`'dark'` pin it.

**Celestial bodies.** `celestialAt(date)` adds a real **sun** and **moon** to
the frame: each is an arc `{ up, x (0→1 across the sky), alt (0 horizon → 1
peak) }` on a fixed local almanac (sun up ~07:05–19:38, the moon on the
complementary night arc), so the sun literally rises in the east, climbs and
sets in the west, and the moon takes the night. `moonPhase(date)` is a PURE
synodic calculation (no API/network — identical on every device, works
offline) giving the illuminated fraction; `.sky-moon` renders it with a
same-size shadow disc that slides across to carve the crescent/gibbous, its
brightness scaling with illumination (a new moon fades out). One ambient
**`--sky-lum`** (sun altitude by day, moonlight by night) lets the sky's light
touch the UI — currently the accent glow breathes with it. `?moonp=0..1`
forces the phase for dev/screenshots (the date, unlike `?skyt`, isn't otherwise
reachable).

**Atmospheric elements** (`src/utils/skyElements.js` + `components/SkyElements.jsx`,
`styles/main/05-sky-elements.css`). Over the deterministic gradient drifts a
layer of organic WEATHER and TRAFFIC, rendered as the top child of
`.sky-backdrop` (in front of the sun/moon/stars, behind all content). Two
families: slow **weather fronts** — cloud cover, rain, fog — that roll through
as `WEATHER_REGIMES` (a weighted regime is picked every few minutes; the sampled
intensities land on `--wx-cloud/-rain/-fog` and long CSS opacity transitions ease
them in and out); and transient **flybys** scheduled at jittered gaps and gated
to the sky — daytime airplanes with contrails + bird flocks of random size,
nighttime airplanes with red/green nav lights + a white strobe, shooting stars,
and satellites. `skyElements.js` is the PURE model (day/night eligibility, weighted
picks, per-element geometry from an injected random source); the component owns
the timers/DOM. None of it is persisted or synced — it is deliberately ephemeral
(no two skies alike), which is why it uses `Math.random` (unlike the
cross-device-deterministic moon phase). Clouds/fog tint from `--sky-cloud`/
`--sky-cloud-soft` so weather matches the hour and the scheme's `--sky-filter`;
the only literal hues (aviation nav lights, the white glint of a
satellite/shooting star) are representational depictions, not UI signal colors.
Motion honors `prefers-reduced-motion`: flybys and rain drop, clouds/fog hold
still (a calm weathered sky). Dev/screenshot overrides mirror `?skyt`:
`?wx=clear|fair|cloudy|overcast|rain|fog` pins a front, `?flyby=<type>` forces a
crossing.

## What the anisota ui-style means now

`data-ui-style="anisota"` still collapses radii and swaps to serif — it rides
on top of the Observatory tokens like any scheme. Nothing to do in partials.
