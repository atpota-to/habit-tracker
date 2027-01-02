# Concept D: design spec

**Status: binding for all UI.** Concept D replaced the Multitrack UI in the swap
(plan P2.11, D-7). Multitrack's docs and the ones before it were removed at
P7.1; nothing in the code follows them.

"Concept D" is a working name (it was the fourth of four concepts, "Check-in").
Rename it freely; the files don't depend on the name.

Read with:

- `docs/design/plan.md`: the build plan, with checkboxes. Tick items as they land.
- `docs/design/decisions.md`: the product decisions behind this spec (D-1 to
  D-36), all decided.
- `docs/design/artboards/*.dc.html`: the reference artboards (sources), and
  `docs/design/artboards/png/*.png` (renders of them, regenerate with
  `node scripts/design/shoot-artboards.mjs --out docs/design/artboards/png`).
  The design canvas they came from is
  https://claude.ai/artifact/KZBVUGbVFvG8xAGVAFszh2 (private to the owner).

**Precedence.** Artboard geometry, type and copy are normative unless this spec
says otherwise. Where they disagree, this spec wins and §10 lists every known
case. Where neither covers a case, follow the principles in §2 and record what
you decided in this file.

---

## 1. The idea

The app asks you once or twice a day. A **check-in** collects the trackers you
want to be asked about (for example a morning one and an evening one) and walks
through them one card at a time: a rating is five answers, an amount is one
number, a workout can repeat last time. About two minutes, then you're done.
Everything else in the app supports that ritual: seeing your trackers, making
new ones, and doing it alongside friends.

You can have as many check-ins as you like. Each runs at set times, at random
moments within a window (for sampling something like mood), a number of times
per day or week, or whenever you start it (decision D-11).

**The check-in is optional** (D-15). Trackers is the other way to use the app:
direct, with more granular control and no guided flow. Every tracker logs in
one tap from the list, and its own page logs any day with an exact value,
edits history and changes every setting. Someone with no check-ins has a
complete app, and Home shows today's trackers instead of the hero. Creating a
tracker offers the four steps or one page with every setting.

Four places, on every size:

| Place | What it's for | Artboards |
|---|---|---|
| **Home** | The next check-in, what's still to come, today and this week | D1, D1b, DD1 |
| **Trackers** | Every tracker as a board (see), where the place opens (D-39), or a list (act), and each tracker's page | D4, D5, D6, DD3 |
| **Friends** | Friends' check-ins, groups and challenges, profiles | D11–D15, DD5 |
| **You** | Your profile as others see it: your trackers, your check-ins, your badges; settings a press away | D15, D16 |

The check-in itself (D2, D2b, D2c, D3, DD2), first run (D0a, D0b), tracker
creation (D7–D10, DD4) and logging outside a check-in (D4b) are flows that sit
on top of these places.

## 2. Principles

1. **One ritual, one dark thing.** The check-in is the only dark (`--night`)
   surface: the hero on Home, the check-in flow, the sidebar's Start button.
   Everything else is light. A screen has at most one ink-filled primary button.
2. **Every card has a way back.** Each check-in card has Back and Later, and a
   real "no" (No run today, No training today) wherever "no" is a meaningful
   answer. After each answer an undo strip offers Undo and Add a note until the
   next answer. Leaving keeps the answers so far. The summary lets you change
   any answer.
3. **Colour names the tracker.** Each tracker wears one of seven labels; its
   colour paints its card, tile, chips, swatch and marks. Status is never a
   colour: done is the tracker's own tint with a check, missed is an empty
   outline, still to come is a dashed outline. No success green, no failure
   red. People are never coloured (avatars are neutral).
4. **Say who can see it, plainly.** Any surface that writes or shows data says
   who sees it in plain words. New trackers start **Public**, except the ones
   about health, which start on nothing and ask (D-35, §6 "Health trackers
   ask"). Never call anything private or encrypted unless it is in a space,
   and then show the not-encrypted sentence (§7).
5. **No scores on people.** Friends' cards list what someone logged, never
   "3 of 4". Challenge copy names ranks, not people ("4.4 km to 2nd").
6. **Plain words over jargon.** "An amount", "How precise · fixed once you log",
   "Off your profile". Substrates and input methods are implementation words and
   never appear in the UI.
7. **Accessible by default.** 44px targets, visible focus, AA contrast, real
   semantics, and keyboard shortcuts that can be turned off (§8).
8. **Phone first; desktop spends the width on context.** Desktop adds a
   sidebar, rails and an inspector. It does not make cards bigger.
9. **Two ways to do everything.** The check-in (guided, one card at a time)
   and Trackers (direct, everything in reach). Neither is required, and a
   feature isn't done until it works from both where it applies.

## 3. Tokens

These are CSS custom properties in one file, `src/ui/tokens.css`, light and
dark. Values come from the artboards. Never hardcode a hex in a component.

### 3.1 Neutrals (light)

| Token | Value | Use | Contrast |
|---|---|---|---|
| `--paper` | `#FFFFFF` | Phone page; cards and panels on desktop | |
| `--canvas` | `#F7F6FA` | Desktop page background | |
| `--sunken` | `#F4F3F8` | Radio cards, reply input, bar tracks | A card of it wears a 1px `--line` hairline (`--sunken-edge`) on the desktop canvas and in dark, where its fill alone is 1.03:1 and 1.05:1 off its ground |
| `--fill` | `#F1F0F5` | Secondary buttons, icon buttons, segmented track (phone) | |
| `--fill-2` | `#ECEBF1` | Segmented track (desktop) | |
| `--fill-on` | `#E9E8EF` | Active tab pill, active sidebar item, done step dot | |
| `--avatar` | `#EDECF2` | Neutral avatar background | |
| `--rule` | `#EDECF2` | Hairlines, row separators, empty ledger cells | 1.17:1 (decorative) |
| `--line` | `#E2E0E8` | Card and control outlines, raised-segment ring | |
| `--line-field` | see §10.1 | Text field and quick-pick outlines | must be ≥ 3:1 |
| `--ink` | `#17161D` | Text, primary buttons, selected rings, focus ring | 18.0:1 |
| `--ink-2` | `#3E3C47` | Avatar initials, body text on tints | 10.8:1 |
| `--ink-3` | `#4A4954` | Strong secondary text, inactive nav | 8.9:1 |
| `--dim` | `#5C5A66` | Secondary text, captions, meta | 6.8:1 on paper, 5.7:1 on `--fill-2` |
| `--faint` | `#6F6D79` | Lowest text colour allowed (future dates) | 5.1:1 |
| `--icon-dim` | `#8C8A96` | Chevrons and inactive icons only, never text | 3.4:1 |

### 3.2 The dark surface (the check-in)

| Token | Value | Use |
|---|---|---|
| `--night` | `#17161D` | Check-in hero, check-in page, sidebar Start |
| `--night-raised` | `#22212A` | Side panels in the desktop check-in |
| `--night-chip` | `#2A2933` | Queue chips on the hero, current queue row |
| `--night-strip` | `#26252E` | Undo strip |
| `--night-key` | `#2E2D36` | `kbd` on dark |
| `--night-track` | `#4A4954` | Progress segments still to come (`#6B6A75` on phone) |
| `--night-dim` | `#C4C2CF` | Secondary text on dark (10.2:1) |
| `--night-faint` | `#B4B2BE` | Tertiary text on dark (8.6:1) |

Focus rings and text on dark are `#FFFFFF`.

### 3.2a The app's mark

The app's mark (D-42; not on the artboards, §10.42) is a picture, so its
colours are the same in both themes. `ui/BrandMark` draws it; its geometry
is `ui/brandMark.js`.

| Token | Value | Use |
|---|---|---|
| `--brand-sheet` | `#FFFFFF` | The front sheet |
| `--brand-paper` | `#D5D3DC` | The sheet of paper behind it |
| `--brand-paper-far` | `#A9A7B3` | The last sheet |
| `--brand-cell` | `#E8E8E8` | A cell that isn't filled |
| `--brand-brick`, `-mustard`, `-moss`, `-slate`, `-plum` | the label solids of §3.3 | The rows, top to bottom |
| `--brand-shadow` | `#000000` | Under each sheet, at 50% |

Its tile is `--night` (`--checkin`), with a corner radius of 22.37% of its
side and, in dark, the ring a solid gets. The app's name sits beside it.

### 3.3 Labels

A tracker's `color` field keeps the label ids it holds today (`brick`, `slate`,
`mustard`, `moss`, `plum`, `kraft`, absent means `grey`), so no data migrates.
`utils/labels.js#labelOf` stays; only the values change. A hex is a colour of
the owner's own (below). Each label has five roles:

| Label | Solid (card, swatch, bar) | On solid | Tint (tile, chip) | Ink (text on tint) | Dot on dark |
|---|---|---|---|---|---|
| brick | `#C8432B` | `#FFFFFF` (4.9:1) | `#F9E1DB` | `#A8361F` (5.2:1); deep `#7A3A2B` | `#E0573D` |
| slate | `#2563C9` | `#FFFFFF` (5.7:1) | `#E0EAFA` | `#1F4C99` (6.8:1) | `#5B8FE8` |
| mustard | `#F2B53A` | `#17161D` (9.8:1) | `#FCEFCF` | `#7A5404` (5.9:1); deep `#5A3E03` | `#F2B53A` |
| moss | `#1F7A50` | `#FFFFFF` (5.3:1) | `#DDEFE5` | `#1C5E3D` (6.5:1) | `#3FA672` |
| plum | `#5B47D6` | `#FFFFFF` (6.3:1); dim `#E2DEF8` | `#E9E5FB` | `#4232A8` (7.6:1) | `#8E80EA` (light `#A99DF0`) |
| kraft | `#8A6F4A` | `#FFFFFF` (4.7:1) | `#EFE7DB` | `#6A5233` (6.0:1) | `#B39770` |
| grey | `#6B6A75` | `#FFFFFF` (5.3:1) | `#EEEEF2` | `#4A4954` (7.7:1) | `#8C8A96` |

Also from the artboards: soft bars for "no entry" days in a label's chart
(`#EDC4BA` for brick), and the mustard swatch needs a `#8A6F1A` outline on paper
(the solid alone is 1.8:1 against white).

Use: a check-in card is the label's solid with on-solid text; a board tile,
logged chip and ledger cell is the tint with ink text; the queue chip on the
dark hero is a dot in the on-dark colour.

**A colour of your own (D-37).** `color` may also hold a hex, `#RRGGBB` (the
lexicons already allow one). It has no row in the table: its roles are worked
out by `utils/customColor.js#customRoles`, to the contrast rules the seven are
held to, and written once per colour as a rule (`utils/labelStyles.js`), so
`data-label` carries the hex and every `--l-*` role reads as it does for a
label, in both themes.

- The solid is the colour as picked wherever ink or white words read on it
  (4.5:1). About one colour in four, the mid-bright ones, takes neither: it
  is drawn a little darker until white reads, or a little lighter until ink
  does, whichever moves it less. The record keeps the colour as picked, and
  the colour sheet says when this happens.
- The tint is the solid let down into the page, and never closer to the page
  than the faintest label's tint (a near-white colour in light and a
  near-black one in dark would otherwise vanish).
- Words and marks on the tint are the solid pulled toward ink (light) or
  white (dark) until they read.
- A solid that doesn't show against the page wears a ring, as mustard does.
- A solid too near the page to be a fill on it at all (near white in light,
  near black in dark) is drawn a shade off the page in that theme, and its
  other roles follow from that shade: otherwise its page's head is the page,
  its button an outline and a logged day paler than an empty one. A solid
  stands off the page, the surface and the canvas by lightness (1.25:1 in
  light, 1.5:1 in dark) or by hue (a channel 48 of 255 away, so a pale
  yellow is left alone). Such a colour has next to no hue, so its words on
  the tint are as strong as the grey label's own (7.6:1): at 4.6:1 they were
  the grey of a button switched off. The other theme draws it as picked.

`scripts/design/check-tokens.mjs` runs every pair it asserts for a label over
a sweep of the whole colour space (7,102 colours), in both themes. A legacy
hex is no longer read as its nearest label: it draws as itself.

### 3.3a Dark theme (required)

Dark mode ships with the new UI (decision D-5). Every token has a dark value;
components never branch on the theme. The theme is System, Light or Dark
(`preferences.theme`), applied as `data-theme="light|dark"` on `<html>` before
first paint. Values below were checked for contrast; the token check script
(plan P2.1) re-checks every pair in both themes.

| Token | Light | Dark | Dark contrast |
|---|---|---|---|
| `--page` (phone background; also `--paper`) | `#FFFFFF` | `#131218` | |
| `--canvas` (desktop background) | `#F7F6FA` | `#0E0D12` | |
| `--surface` (cards, panels, sidebar) | `#FFFFFF` | `#1C1B22` | |
| `--sunken` | `#F4F3F8` | `#18171E` | |
| `--fill` | `#F1F0F5` | `#26252E` | |
| `--fill-2` | `#ECEBF1` | `#2A2933` | |
| `--fill-on` | `#E9E8EF` | `#34333D` | |
| `--avatar` | `#EDECF2` | `#2E2D36` | |
| `--rule` | `#EDECF2` | `#2A2933` | |
| `--line` | `#E2E0E8` | `#3A3944` | |
| `--line-field` | `#8C8A96` | `#77757F` | 3.8:1 on surface |
| `--ink` | `#17161D` | `#F2F1F6` | 15.2:1 on surface |
| `--on-ink` (text on an ink button) | `#FFFFFF` | `#17161D` | 16:1 |
| `--ink-2` | `#3E3C47` | `#D9D7E0` | 12.0:1 |
| `--ink-3` | `#4A4954` | `#C4C2CF` | 9.7:1 |
| `--dim` | `#5C5A66` | `#A9A7B3` | 7.2:1 on surface, 6.1:1 on `--fill-2` |
| `--faint` | `#6F6D79` | `#9896A2` | 5.9:1 on surface; never on `--fill-on` |
| `--icon-dim` | `#8C8A96` | `#77757F` | 3.8:1 |

**The check-in in dark.** In light the check-in is the one dark surface. In
dark it becomes the one *raised* surface: `--checkin` `#26252E` (light
`#17161D`) with chips on `--checkin-chip` `#33323C` (light `#2A2933`), text
`--checkin-dim` `#C4C2CF` (8.6:1), and the same white Start button. The
check-in flow keeps the page background and lets the tracker-coloured card
carry the screen, as in light.

**Labels in dark.** Solids stay the same (white or ink text on them keeps
its contrast), so a check-in card looks the same in both themes. Tints and
inks change:

| Label | Dark tint | Dark ink (on tint) | Contrast |
|---|---|---|---|
| brick | `#3B2320` | `#F4A797` | 7.5:1 |
| slate | `#1C2840` | `#9DBDF5` | 7.7:1 |
| mustard | `#3A2F17` | `#F2C86A` | 8.3:1 |
| moss | `#17332A` | `#8FD3AE` | 7.8:1 |
| plum | `#29244E` | `#BDB2F7` | 7.5:1 |
| kraft | `#352C21` | `#D9C29E` | 7.9:1 |
| grey | `#2A2933` | `#C4C2CF` | 8.2:1 |

Dark solids against the dark background are about 3:1 (plum is 2.7:1 on
`--surface`), so in dark a swatch, chart bar or progress fill that sits on a
surface gets a 1px `rgba(255,255,255,.18)` inner ring, and nothing relies on
the solid alone to be found.

### 3.4 Type

- **Display:** Gabarito, 700 to 800. Headings, big numbers, buttons, segment labels.
- **Text:** Rethink Sans, 400 to 800. Everything else.
- `font-variant-numeric: tabular-nums` everywhere.
- Both are self-hosted for the offline PWA (`src/ui/fonts.css`, from
  `@fontsource`), only the weights above.

| Role | Size / line | Weight | Where |
|---|---|---|---|
| Hero number (desktop) | 60–64 / 60–62 | 800, −0.02 to −0.03em | DD1 "6 to go", D13 "3rd" |
| Hero number (phone), card question (desktop) | 48 / 50–52 | 800, −0.02em | D1, DD2 |
| Card question (phone) | 40 / 44 | 800, −0.02em | D2 |
| Page title (desktop) | 40–44 / 46–50 | 800, −0.02em | DD1, DD3, DD5; a flow's step |
| Page title (phone) | 34 / 40 | 800, −0.02em | D11; a flow's step |
| Sub-page title (desktop) | 34 / 40 | 800 | a page further in: a sub-page, a tracker's and a challenge's head |
| Sub-page title (phone) | 28 / 32 | 800 | D12, D15; the same pages, a profile's name and You's |
| Sheet title | 26 / 30 | 800 | D14 |
| Section heading | 18–20 | 800 (display) | "This week", "Standings" |
| Primary button | 18–20 | 800 (display) | |
| Row title | 15–16 | 700–800 | |
| Body | 15 / 21 | 400–600 | notes, bios |
| Secondary | 14 | 500–700 | |
| Caption, meta | 13 / 18 | 500–700 | |
| Tab label, `kbd`, ledger header | 12 | 700–800 | |

A title's size says how far in the page is, not which screen it is (§10.56).
A place (Home, Trackers, Friends, You's sub-pages' parents) and a flow's step
(New tracker, Start something together, first run: a page with nothing above
it) take the page title. A page further in takes the sub-page title: a
sub-page, a record's page (a tracker's and a challenge's head), a profile's
name and your own on You. Only a sheet takes the sheet title.

### 3.5 Shape, space and depth

- **Radius:** 36 check-in card · 32 sheet top, phone hero · 30 desktop hero ·
  24–26 cards, tiles, feed cards · 22 radio cards · 20 primary buttons (56px) ·
  16–18 fields, segmented tracks · 12–14 segments, nav items, chips · 10 ledger
  cells · 6 `kbd` · full for pills and avatars.
- **Spacing:** 4px base. Phone side gutter 16px (headings sit at 22px). Desktop
  main padding `clamp(16px, 4vw, 48px)`, content max 1120px.
- **Sizes:** controls 44px minimum; primary buttons 56px (52 in a desktop
  panel); list rows 50–64px; chips 32px; tab bar 60px and the home
  indicator inset (`--tabbar-inset`), at least 8px.
- **Depth:** hairlines are `box-shadow: 0 1px 0 var(--rule)`, not borders. The
  selected segment is raised: `0 1px 2px rgba(23,22,29,.14), 0 0 0 1px var(--line)`.
  The only real shadows are the check-in card on dark
  (`0 20px 40px rgba(0,0,0,.35)`) and a sheet (`0 -10px 40px rgba(0,0,0,.2)`).
  The sheet scrim is `rgba(23,22,29,.45)`.
- **Focus:** `outline: 3px solid var(--ink); outline-offset: 2px` on
  `:focus-visible`; white on dark.
- **Motion:** the next card slides in from the right over 220ms ease-out;
  Back reverses it. A sheet rises over 420ms and goes over 280ms on
  `--ease-settle` (fast, then a long soft stop), solid all the way, its scrim
  fading; a sheet opened as another goes takes that one's scrim over, so the
  page behind keeps one dimness. A route change moves by what it is
  (`app/pageTransition.js`, drawn with the View Transitions API where the
  browser has it): on a phone a page further in slides over the last from
  the right (380ms) while that one shifts a quarter left and dims, and Back
  reverses it; a flow rises from the bottom over the dimmed page and falls
  away when it ends; another place (the tab bar, the sidebar) is a 160ms
  crossfade, never a slide. On desktop the page shifts 32px as it
  crossfades and a flow rises 24px. The tab bar, the sidebar, the running
  clock and the toasts hold still while the page moves under them. A flow's
  steps fade through with a 32px slide the way they go (300ms), the bar and
  the foot crossfading where they change. One screen's other view at a
  path of its own (a profile's views, Trackers and Board, a tracker's
  settings sections) crossfades in place as another place does (160ms,
  `swap`), never a slide; a view a segmented control holds in state
  (Friends' Following, All and Discover) fades in and rises 4px (160ms,
  `ui/Swap`); the same path (a query, a search) never moves. In a check-in
  the card that was answered leaves as the next comes in: it slides 48px
  the way the new one comes from and is gone before the two can read as
  one (`ui/CheckinCard`; the way is the two cards' order in the queue,
  `checkinFlow.js#cardEnter`). A figure that changes after a log (a row's
  line, a tile's number, a tracker's head) fades in and rises 4px (220ms,
  `ui/Tick`); what a disclosure opens fades in and drops 4px (120ms); the
  like's heart gives under a press and springs back. A card that leaves a
  feed (a check-in of yours deleted, or taken off your profile) fades as
  its place closes up, the cards under it moving up with it, and one that
  arrives among the cards shown, or comes back (Undo), has its place open
  before it shows (240ms, `--dur-sheet`, as the toast that says so rises;
  `ui/Presence`, §10.59); a page of older cards simply stands, and a card
  that lost one of several entries stays where it is. None of these runs on
  a first draw. A one-tap action turning done (a row's or a tile's check) gives a
  small pop as its check draws in from the left, once, over 300ms; a
  progress bar's fill moves to a new value over 300ms (never on its first
  draw); a toast rises 12px as it comes and fades as it goes (120ms), and
  on a touch screen follows a finger that swipes it away (below); a
  menu drops 4px as it opens and fades back as it closes (120ms); the undo
  strip's words for each new answer fade and rise 4px into place (220ms).
  An emoji that changes while you look at it (New tracker's, as the name is
  typed; D-77) crossfades: the new one grows in from a little small as the
  old fades, 220ms, and its colour eases over the same time on the button,
  the swatches and the preview. It never plays when a page is first drawn.
  The loading screen a new build held (the launch update gate, §10.5) gives
  way to the app in two beats: "Updating the app" fades as the line it took
  closes and what was under it moves up into place (300ms), then the loading
  shapes crossfade into the app as it settles 8px up (480ms), the tab bar and
  the sidebar holding still; the reload that brings the build in doesn't
  show. The splash (§10.5, the loading screen where nobody is known) draws
  the mark in motion (`ui/splash.css`, its timings its own): nothing for
  600ms, then it fades in (240ms) as the tile settles from a little small;
  the three sheets fan out from the foot, back to front, 70ms apart, each
  on a spring (720ms); the E's eleven days are ticked in reading order
  (320ms each, 50ms apart); and from 2.1s a wave runs through the days
  every 3s, each dipping and coming back in turn as the sheets give a
  little, for as long as the wait lasts. When it is showing as the app
  lands, it crossfades into the page as the held loading screen does
  (480ms), its words going with it; a load over before it shows draws the
  page at once. On the build an update reloaded into it is drawn settled
  from its first frame, so the reload doesn't show there either. Under
  `prefers-reduced-motion` the slides become a 120ms fade, the pop is gone,
  the check fades in, a bar's fill jumps, a feed's card only fades as it
  leaves or arrives (the list closing or opening at once), the splash's
  mark is still (it fades in, whole), and
  page and step transitions and the loading screen's hand-off don't run
  (tokens `--dur-card`, `--dur-sheet`, `--dur-rise`, `--dur-sink`,
  `--dur-push`, `--dur-step`, `--dur-tab`, `--dur-reveal`, `--dur-fade`).

**Deviations made in the tokens for contrast** (src/ui/tokens.css is the
source of truth; `scripts/design/check-tokens.mjs` checks 520 pairs):
`--checkin-track` is `#6B6A75` in both themes (the desktop artboard's
`#4A4954` is 2:1 on the check-in page); unselected answers on a card use a
dark wash except on plum, so 14px white text keeps 4.5:1; hint text on the
brick and kraft solids is near-white (`#FFF6F4`, `#FFFAF5`); mustard marks on
the mustard tint use `#A87508`. Dark values the spec didn't give were chosen
in the tokens file (`--checkin-raised`, `--checkin-strip`, `--raised`,
`--line-strong`, `--line-dash`, the label `--l-ink-deep`, `--l-mark`,
`--l-soft`, `--l-mid` roles). The dashed "still to come" outline
(`--line-dash`) is decorative and carries hidden text. Every one of them is
drawn by `ui/DashedOutline`: 1.5px, in short dashes counted to fit the box,
never CSS's `dashed` border, whose dash each browser picks (§10.60).

## 4. Layout

One breakpoint: **1000px** (the same as today's `useIsMobile`).

### 4.1 Phone (< 1000px)

  A chart draws in once as it arrives, and again when what it shows changes
  (another range, another period), over `--dur-chart` (520ms): bars rise
  from the baseline and a month's or a grid's squares fade in, one after
  another (`--chart-stagger`, 14ms apart), and a line wipes in from the
  left. A picked point's figure fades in as it changes (`ui/Tick`). Under
  reduced motion nothing rises, wipes or staggers: the chart is there.
- **Tab bar** at the bottom, 60px and the home indicator inset, or 8px where
  there is none (a browser showing its own toolbar; owner, 2026-12-31: D1's
  84px left a gap over Safari's): Home, Trackers, Friends, You. Icon over a
  12px label. Active: the whole tab, icon and label together, on one
  `--fill-on` shape (50px tall, at most 84px wide, 16px corners), label at
  800 (owner, 2026-12-29: D1 drew a 60×30 pill behind the icon alone, which
  read as half a button). The link's target is still its whole column.
  In the middle, between Trackers and Friends, is **the plus** (D-76, not
  drawn): an action and not a place, a 24px plus on a solid `--ink` shape
  (56×44px, `--r-field`) inside the bar, with no word under it, never the
  current one. It opens the sheet to log or start something (§6 "The plus").
- **Top of a tab:** page title (34px) with up to two 44px round icon buttons on
  the right (search, invite). Home's + Log and Trackers' + New, which D1 and
  D4 draw there, are behind the plus (D-76). Content starts below the status bar (58px top
  padding in the artboards).
- **Sub-page:** a "‹ Parent" back link (44px) at top left, title under it.
- **Flow foot:** a bottom bar (12px 16px 30px padding, rule on top) with the
  primary action at 56px; a secondary sits to its left.
- **Sheets** rise from the bottom over a scrim (D4b, D14): 32px top radius, a
  grabber, a title, the primary in the sheet foot. With the on-screen
  keyboard up, the sheet's surface carries on down behind the keys and their
  bar, and the scrim's dimness beside it: the page never shows under a sheet.

### 4.2 Desktop (≥ 1000px)

- **Sidebar**, 232px, white with a rule on its right edge, sticky:
  brand, with its Beta tag (§7) · **Search** (`⌘K`, `Ctrl K` off Apple's:
  it opens Search and commands, §6) · nav (44px items, active
  `--fill-on`) · **New tracker** (`N`) · on pages other than Home, the next check-in as a dark "6 to go ·
  Start" button · your account at the bottom.
- **Main**, centred, max 1120px. Page title 40–44px with tools on the right.
- **A sub-page of rows** (Settings and its pages, Check-ins and a check-in's
  setup, Notifications, Edit profile) keeps one 680px column at the page's
  left edge (`SubColumn`, `--sub-max`), so its title starts where the
  place's did and never moves sideways on the way in (§10.56).
- **Trackers' header** is the page's measure in both views, so the search
  and the List | Board switch hold still when the switch is pressed; the
  list under it keeps its 760px, and Group by leads the tools row in both.
- **Two columns** where a page has context: main `flex: 999 1 560px`, rail
  `flex: 1 1 300–340px`. The rail wraps below the main column when narrow.
- **Inspector** on Trackers: a 340px white panel for the selected tracker,
  with its primary action at the bottom.
- **Focus mode** for the check-in, creating a tracker and the other flows
  (first run, a new challenge or group): no sidebar. A top
  bar with the way out (Leave or Cancel, `Esc`), progress or the title, and the
  step count. The check-in centres its card between two 240px side columns
  (queue, context).
- Below 1000px the sidebar hides and the tab bar appears, side columns that
  only add context hide, and wide tables scroll sideways inside their card.
  A page with its own foot (a tracker's, a challenge's, Groups) has that
  foot where the tab bar was, and the tab bar doesn't come back on the
  pages further in from it (a tracker's History and Settings, a group's
  page, a tracker or a challenge with no foot): they end at the screen's
  edge, with the running clock's strip and a sticky Save there when there
  is one, and Back is the way out (§10.66).
- Signed out, a public page has neither tab bar nor sidebar: one bar with
  the way in, the foot on a phone and a banner on desktop (§6, "Signed-out
  public pages").

## 5. Components

These are presentational components (no store or service imports) in
`src/ui/`; `src/ui/README.md` documents each one. Each entry names its
artboard.

**Shell**
- `TabBar` (phone) and `Sidebar` (desktop), driven by the same four
  destinations; the TabBar also takes an `action` for its middle, the plus
  (D-76). `aria-current="page"` on the active one's own page,
  `"true"` on its sub-pages. D1, DD1. The sidebar's Search (D-49, not
  drawn) is a button in the shape of the field it opens: `--fill`, 44px,
  the search icon, "Search" in `--dim`, the keys at its right.
- `FocusBar`: Leave/Cancel, progress or title, step count. DD2, DD4.
- **Scroll edges** (not drawn: §10.35). Content never stops at a hard cut
  where it runs on under something. A bar the page runs on under (a flow's
  foot, a sticky Save, a tracker's "5 km · Log Run", the public bar) is a
  `ScrollFoot`: while content is hidden under it, a 32px fade
  (`--fade-foot`) rises from its top edge in its own background, so the
  content dissolves into it. The phone's tab bar does the same over
  `<main>` (24px, `--fade-edge`, above the running clock when one runs),
  unless a page's own bar is fading above itself. A box that scrolls itself
  (a sheet's body, the inspector's, the Friends groups row, the ledger, a
  scorecard) fades at whichever edge hides more (`useScrollEdges`, a mask).
  A flow's foot (New tracker, first run, Start something together) adds the
  arrow, and so does a page's own bar that hides most of the page (a
  tracker's, a challenge's: there the fold can land in the gap between two
  sections, where a fade has nothing to dissolve and the page looks
  finished). The arrow is a tab on the bar's top edge in the bar's own
  background (56 by 26px, inside the band the fade takes, so it never sits
  over a control further up the page; its target reaches 44px through the
  bar's top padding). It grows out of the bar half a second after a step or
  a page opens with more than a sliver hidden and the page still, bobs
  twice, goes at the first scroll (until the next step or page), and
  scrolls the page on when pressed. Nothing is guessed: each is
  measured, and a page at its end shows none. Neither the fades nor the
  arrow show while keyboard focus is on the page (§8).

**Actions**
- `Button`: `primary` (ink), `secondary` (`--fill`), `label` (a tracker's
  solid, e.g. "Log a run"), `on-dark` (white on night, e.g. Start), `text`.
  A tracker's main action reads "Log" and its name as typed ("Log Run",
  "Log Water"), not the artboards' verb phrase: a free-text name doesn't
  make one (owner, 2026-10-20).
  Heights 56 / 52 / 44. A size has one label whatever the variant (display
  20 at 800 at 56px, 18 at 52px, the text face's 15 at 44px): the fill alone
  says which is primary, so Cancel beside Save is the same size on a
  quieter fill (§10.56).
- `IconButton`: 44px round, `--fill` or bare. Always has an `aria-label`.
- `Pick`: a quick-pick button (`5 km`, `5.9 km reaches 20`); on a card it is a
  translucent dark chip. D2b, D8. It takes the height and the radius of the
  control it sits with: a field's 52px and 16px among a sheet's fields, the
  card's button's 60px and 20px on a check-in card, the button's 56px and
  20px in a page's foot.
- **Minus and plus** (`AmountInput`, `CountInput`) are 48px off a check-in
  card, filled (an outline only inside a filled card, where a fill wouldn't
  show), and 56px on the card.

**Choosing**
- `Segmented`: a track with a raised white selected segment. Three roles,
  three semantics: switching views or routes is a `nav` with `aria-current`
  (List | Board); filtering is a group of `aria-pressed` buttons
  (Following | All | Discover); a form value is a `radiogroup` (How precise).
  D4, D11, D8.
- `ChoiceCard`: a radio or checkbox inside a light card. Selected is a 2px ink
  inset ring with a filled dot. Use a native `input` inside a `label`. This is
  the one selection style for cards. A row with a title and no description
  is 50px (`--row-h-min`), the dot and the title centred (§10.50). D7, D9,
  D10, D14.
- `Checkbox`: the native input, 22px, drawn to match the radio (its 2px
  `--faint` ring, a 7px corner; checked, an ink fill and an `--on-ink`
  check that fades in); the system's own box under forced colours. D0b, D10.
- `Swatches`: 44px circles; selected gets a 3px paper gap and a 2px ink ring;
  mustard carries its outline. D8, DD4. With `more` (D-37, not drawn) the
  last circle is ringed with the spectrum and opens the colour sheet: a
  button beside the radiogroup, never a radio (arrowing onto it would open
  it). It shows a plus, or the chosen colour once it is none of the six.
- `ColorField` (D-37, not drawn): any colour. A field of one hue's shades,
  paler to the left and darker to the foot, over a hue slider. The field
  answers a press and a drag; its thumb is a slider for the keyboard (§8);
  the hue is a native range.
- `Emoji` (D-37): an emoji at a size, in the platform's own emoji face
  (`--font-emoji`), `aria-hidden` unless it is the only name a control has.
- `ChipToggle`: multi-select idea chips with `aria-pressed`. D0a. With `sub`
  it has a second line under its name, smaller and dimmer, saying what the
  idea is ("500 km a year", "counts itself"); the chip is then 48px high
  (44px on one line), and one beside it with no second line is as tall
  (D-60, §10.70).

**Fields**
- `Field`: label above (13px, 700, `--dim`), 52px input, 16px radius. Focused
  or active: 2px ink inset ring. Outline: §10.1. D8, DD4.
- **A value checked as it is typed** ends in a mark, 26px: an arc turning while it
  is asked about, a filled ink disc with a check for a yes, a 2px ring with a cross
  for a no. Shape says which, never colour. The words under it are bold ink, with no
  icon of their own since the mark is one: "run-club.ethogram.app is available.",
  "…is taken. Try another." A screen reader hears them as they come. No answer draws
  nothing, and is never a cross (D-83, §10.97; New group's address).

**Lists and data**
- `ListRow`: 50–64px; title, optional subtitle, value right in `--dim`,
  chevron in `--icon-dim`; separators are rules. D12, D16.
- **Cards: filled says what a card is, not whether it opens** (§10.56). A
  reading of your own (the level card, your badges) or a choice (a kind in
  New tracker, a radio card) is filled (`--sunken`, with its hairline where
  the ground is as pale: §3.1). An outlined card row is a way to somewhere
  else (`ListRow`'s `card`). An outline inside a filled card is the nested
  case (a form column's Who can see it). Two cards side by side that are the
  same kind of thing are never one filled and one outlined.
- `TrackerRow`: a tracker with its one-tap action (64×44) on the right, and
  up to three metric lines under it (P8.2). D4. Its tile is the label's tint
  with the tracker's emoji on it (D-37; the artboards drew a solid tile with
  a white line glyph). Every action is the tracker's tint with its ink. A
  yes/no not done is that pill with its check; done, it fills with the
  tracker's solid, as a board tile's pressed action does, so a done toggle
  never looks like an action still to take (§10.56). The button is built
  once for Home and Trackers (`screens/shared/rowAction.jsx` over
  `utils/oneTap.js#sheetWord`): Rate, Note, Log, Open, a counter's plus, or
  "+250" where a press adds more than one.
- `Tile`: a board tile on the label tint, 24px radius, 140–164px tall, drawn to
  fit what it tracks: bars for a weekly amount, a ring for a daily count, day
  boxes for a yes/no streak, a line for a rating, the last session for a
  workout, the last note for a list, a trend line for a measurement, and the
  goal's progress for a total that runs longer than a week (D-58), or a slot for
  each time a yes or no is to be done this week, month or year (D-74). D5, DD3.
  Its owner may pick another picture for it ("Trackers, board" in §6).
  `badge` is a small ink disc over its top right corner (§10.65).
  A tile with no link or action is static: a tracker's metric tiles (P8.2).
  A tracker's own tile leads its name with the tracker's emoji (`mark`; the
  artboards drew none), and its meta gives way before the name wraps. A name
  of two lines is set 17px apart, so it reads as one name (§10.60). A yes or
  no's streak reads "5 day streak", not DD3's "days running"; one to do so many
  times a week or a month reads "1 of 4 this month" (§10.86).
  Someone else's tracker's tile (Discover, a profile's Trackers) is laid out
  the same every time: the tracker's emoji on a 40px surface chip with the
  More menu level with it, its dots on the content's edge; the name as the
  tile's heading (19px display, two lines at most); its figure or words;
  then whose it is and Track this too at the foot, level across a row (§10.46).
- `ProgressBar`: a bar toward a target. The label's solid on its tint (D6's
  head, DD3's inspector), ink (the level), white on a solid hero, and the
  tint tone for a bar on a tile: the label's mark on its soft track, no ring
  (a metric's target, P8.2). D6, DD3, D16. A `partial` is what is under way
  and not yet counted, a lighter stretch after the fill (the books in
  progress toward a goal that counts finished ones, P10.4; not drawn).
- `Ledger`: the week as a real `<table>`, one row per tracker grouped by
  check-in, days across, a "This week" summary column. Cells are 32px: the
  value on the tint, a check, a note icon, an empty outline (nothing), or a
  dashed outline (still to come tonight). Visually empty cells carry hidden
  text ("Nothing", "Done", "Still to come tonight"). DD1. A row leads with
  its tracker's emoji (DD1 drew a colour dot).
- `Standings`: rank, avatar, name, a bar (tint; yours in the solid), value;
  your row on the tint with `aria-current`. A row may carry a `note` under
  its value ("2.8 km behind", D-51). D13, DD1.
- **Charts with an axis** (D-51; not drawn, §10.55), all in the tracker's
  colour through `data-label`, on a surface, with grid lines and axis words
  in the text inks, never the series colour. `SeriesChart`: bars (thin,
  rounded at the data end, square at the baseline) or a 2px line with dots,
  a y axis of round steps, dates under it, one dashed guide named at its
  right end, and a picked column (a band behind it, its bar or dot solid).
  `LinesChart`: several running totals on one axis, one line emphasised
  (the label's solid, 3px), the rest grey at 2px, a dashed guide, an end
  dot each with a surface ring, and a rule at the picked day. `MonthHeat`:
  a month of squares in four or five steps of the label's tint, the day's
  number over its square. `WeekdayBars`: seven bars with their figures over
  them, the leaders solid. `SparkPair`: two small running lines on one
  scale, before in grey and now in the label's colour, 120×36. `WeekGrid`:
  rows of seven squares shaded in four steps, each row its own label. Each
  of the three that take a pick is one control (below, §8).
- `Avatar`: initials on `--avatar` in `--ink-2`. Never coloured.
- `LevelCard`: "Level 9 Committed", an ink progress bar, XP to the next level.
  Level titles come from `utils/leveling.js`. D16.

**The check-in**
- `CheckinHero`: label, streak link, "N to go", the time line, the queue as
  chips in the order it will ask (each leading with its tracker's emoji, as
  the desktop check-in's queue does; D1 and DD2 drew a colour dot), Start.
  Dark. D1, D1b, DD1. Not drawn but
  needed for the other schedule kinds: "2 of 3 today" for `random` and
  `count`, "One is waiting" when a random moment has passed, and the next time
  when nothing is due. With several check-ins, the one due soonest gets the
  hero and the rest are rows under it.
- `CheckinCard`: header (the tracker's emoji on a white tile, D-37; name, an "Off your profile" pill when
  the tracker is off the profile), the question (`h1`), a hint, the input, and
  a foot of Back · Add a note · Later (plus the real no where it applies). The
  next card peeks behind on phone. D2, D2b, D2c, DD2. Inputs by kind:
  - **Rating:** five buttons in a row, 1 to 5 left to right, each with its
    word. Tapping one logs it and moves on. D2.
  - **Amount:** one big value you drag or type, with quick picks, one of which
    reaches the goal ("5.9 km reaches 20"), and a primary "Log 5.9 km". D2b.
    On an empty day the card opens on that pick. A 0 is never logged: the
    real no is the no.
  - **In a check-in, the day's total, never a delta** (data-map §2.2's
    sum-goal rule): the card asks about the day, so its amount is the day's
    figure, with or without a sum goal. An empty day is logged with it; a day
    already logged is rewritten in place with `editDay` (Back, the summary,
    editing history), never added to. Outside a check-in (the log sheet, a
    tracker's page and its quick picks) an amount logs an event, so a sum goal
    adds it to the day: "Amounts outside a check-in" in §6 (owner, 2026-10-20).
    A counter's + stays a step (`stepCounter`).
  - **Workout (dataset):** "Same as Thursday?" with last session's rows,
    "Log the same again" or "Change it first". D2c.
  - **Yes/no, count, note, choice, clock, project, game:** not drawn. Built
    from the same anatomy (§10.3); add an artboard if the result needs review.
- `UndoStrip`: "Mood: Good · Undo · Add a note", `role="status"`, stays until
  the next answer. D2b, DD2.
- `Progress`: one segment per card, done in white, the current one in the
  label's on-dark colour; `role="progressbar"` with
  `aria-valuetext="Question 3 of 6"`. D2, DD2.

**Overlays and feedback**
- `Sheet` (phone) / `Dialog` (desktop, not drawn: §10.4): `role="dialog"`,
  `aria-modal`, labelled by its title, focus moves in on open and back on
  close (to `<main>` when its opener has gone), Esc closes, the page behind
  is `inert`. On a touch device it opens with the keyboard down, whatever
  field it has (§8, §10.96). D4b, D14. A `toolbar` sits between the title and the scrolling
  body and never scrolls (the emoji sheet's search and groups); a `note`
  stays put between the body and the actions (the log sheet's privacy
  sentence, which a long form used to push out of sight under the
  buttons). A form submitted inside a sheet never submits a form on the
  page it was opened from.
- `FeedCard`: neutral avatar, name (link to the profile), "Evening check-in ·
  20:12" (what someone's trackers counted by themselves in a day is a card of
  its own, "Songs · 16:57", when it was last counted; one counted to its end
  after its day was over says the day alone, "Songs · Yesterday", §10.75), the
  logged items as chips on their tints (only what was logged, only
  what is public), each note attached to its tracker ("On Run · Canal loop"),
  like (`aria-pressed`) and reply counts. What no check-in asked for is a card
  per sitting, over after 15 quiet minutes; a tracker logged more than once in
  one has a line for each log, with its time ("On Guitar · 19:40 · 25m"), and
  the same yes or no said twice shows once (D-59, §10.67). On desktop the reply thread opens
  inline with "Replies are public, like the check-in." D11, DD5. On a card
  each chip is a button that opens what was logged (§6 "What a friend
  logged", D-62): the 32px chip drawn in a 44px target, so a row of chips
  sits where it did and a second row 12px under it. A press on a note or on a
  route is a press on its tracker's chip, a bigger place to hit and never the
  only one.
- `Kbd`: a key hint. Always `aria-hidden`; hidden on
  `(hover: none) and (pointer: coarse)`.
- `Toast`, empty, loading, error and offline states: not drawn (§10.5).

## 6. Screens

Every screen below is built. `app/routes.jsx` is the one route table and
`app/nav.js` builds the paths; this table maps them. Routes marked "keep"
have been shared publicly (Bluesky posts, OG cards, referral links) or are
opened from outside the app (a reminder, Stripe's checkout), so they must
keep resolving. A screen no artboard draws is built from the primitives;
the comment at the head of its file names any artboard it borrows from.

| Screen | Artboards | Route | Notes |
|---|---|---|---|
| Home | D1, DD1 | `/` | Hero + still to come; ledger and rails on desktop |
| Home, next morning | D1b | `/` | A check-in not finished last night stays open until noon |
| Home, nothing due or no check-ins | not drawn | `/` | Today's trackers, each logged in one tap; the next check-in if there is one, else a quiet "Set up a check-in" |
| Home, trackers and none to log day by day | not drawn | `/` | Your trackers, each with its own button, over the card "Nothing to log each day yet" with New tracker (§10.57) |
| Check-ins | not drawn | `/check-ins`, `/check-ins/:id` (`new` makes one) | The list, Change the order, Pause check-ins; one check-in's name, trackers with their order and questions, schedule, this device's times, reminders on this device, pause or delete |
| Check-in card | D2, D2b, D2c, DD2 | `/check-in/:id` (keep: a reminder opens it) | `:id` names the check-in (e.g. `evening`) |
| Check-in done | D3 | `/check-in/:id/done` | Every answer changeable; says what's public; Share to Bluesky beside Done |
| Trackers, list | D4 | `/trackers` | The place's other view, one press on the switch from the board. Grouped by area (what you get without asking, D-53, where D4 draws check-ins; someone with no areas gets one plain list), or by check-in (`?group=checkin`); each area's heading opens its page; New area; one-tap actions; search; archived trackers folded at the foot; a tracker's metrics as lines under its row |
| Trackers, board | D5, DD3 | `/trackers/board` | Where the Trackers place opens (D-39): the tab bar, the sidebar and every plain way to Trackers come here. Tiles, grouped as the list is (by area unless you choose by check-in, D-53); inspector on desktop; your boards and their charts in the Board select (`?board=<rkey>`, D-4); Edit, then a tile, to pick how it is displayed (D-58, not drawn: §10.65), or hold one and drag it to another place in its group (D-80: §10.92) |
| Trackers, insights | not drawn (§10.55) | `/trackers/insights` (redirect `/insights`) | The place's third view (D-51): a period and a scope, three figures, What changed, Your week ("Trends and Insights" below). Only you see it |
| A tracker | D6, DD3 inspector | `/profile/:actor/:nsid/:rkey` and its `/space/…` form (keep) | `…/history` the whole history, `…/log` the page with the log sheet open; someone else's is read only, with Track this too, its head saying what its tile on their profile says ("This week", "32.1 km"; §10.56); its metrics as tiles under the head; a goal's pace and checkpoints; its trends (a chart over a range, the month shaded by amount, the days of the week: D-51), on someone else's too |
| Tracker settings | not drawn | the permalink plus `/edit`, `/edit/:section` | Below |
| An area | not drawn | `/profile/:actor/app.ethogram.folder/:rkey` (your own; someone else's opens their profile) | Its name, description and what it holds; its trackers as Trackers draws them, its challenges with their standings; Edit, Edit details, Delete area (below) |
| Log something | D4b | sheet over the current route | Today, yesterday or a picked day; opened without a tracker, it asks which first |
| The plus: log or start something | not drawn (§10.88) | sheet over the current route | From the middle of a phone's tab bar (D-76): your trackers as tiles, a simple one logged by the press itself, then New tracker, New challenge, New group or circle, Invite friends, Send feedback ("The plus" below) |
| New tracker | D7–D10, DD4 | `/trackers/new` (keep) | Four steps; previews where it will show; or "Set everything on one page" (not drawn) |
| First run | D0a, D0b | no route: the gate shows it in focus mode | Three steps (§10.14), and one before them for someone who was invited (D-78); ends by offering the first check-in |
| Friends | D11, DD5 | `/friends` (redirect `/feed`) | Following · All · Discover |
| A check-in and its replies | D11, DD5 (the thread) | `/activity/:did/:rkey` (keep), or the entry's permalink | The feed card with its thread open |
| Groups and challenges | D12 | `/friends/groups` (redirect `/challenges`) | |
| A circle | not drawn | `/friends/groups?group=<space uri>` | The people you add, on your account (D-84; the code's private group): its challenges and standings, the first five members, delete |
| A group | not drawn | `/friends/groups?group=<handle or DID>` | An Atmosphere Group (D-34, `docs/GROUPS.md`): how you stand with it (Join, Ask to join, Withdraw, Confirm, Turn down an invite), its challenges, the first five members with their roles, rules, the newest three people waiting to join (Let in, Turn down), Run the group (Sign in as the group; then a list of rows, each a sheet: Details, Who can join, Who can see it, Who can find it, Roles, Rules, Who takes part in tracking, Invite people, Invites waiting; Delete the group), Leave. Whoever doesn't run it has More with Report the group, about its account. What changes a group, here and on a circle’s page, is a filled button (`secondary`), never bare words; what is done to a member (Change roles, Remove from group) is in the three dots on their row, `More for {name}`, so the list stays a list of people. Groups and challenges lists Find a group under your groups once the AppView has declared groups; Notifications carries a group's invite, being let in, and people waiting |
| A group's members | not drawn | `/friends/groups/members?group=<space uri, handle or DID>` | Everyone in a group or a circle, from See all on its page; Back is named by the group. A search by name, handle or role, the count ("168 members", "3 matches") and the same rows with the same three dots as on the group's page. Whoever can't see the list gets the group's page instead (§10.77) |
| People waiting to join a group | not drawn | `/friends/groups/requests?group=<handle or DID>` | Everyone waiting to join an Atmosphere Group, from See all on its page, newest first, for whoever lets people in and is signed in as the group; anyone else gets the group's page. The members page's search (name or handle), the count ("24 people"), then each person with their whole message, Let in and Turn down; "Nobody is waiting to join" when there is no one (§10.77) |
| A challenge | D13 | `/challenge/:did/:rkey`; shared links open its record permalink (keep) | Also its `/space/…` form. How it’s going, everyone's running total against the pace, above the standings (D-51) |
| Join a challenge | D14 | sheet over the challenge | Decision D-3 |
| Start something together | not drawn | `/friends/groups/new` (redirect `/challenges/new`) | A flow: what it counts, the rules, who it is for |
| New group or circle | not drawn | `/friends/groups/new-group` (`?kind=own`: a group) | A flow on one page; with a group host set, it asks "What are you making?" first, a group or a circle (D-84, §10.99), and for a group says how far along you are in place of the form where you can't start one yet (§10.85), and whether its address can be had as you type it (§10.97) |
| Someone's profile | D15 | `/profile/:actor`, `/profile/:actor/:tab` (keep) | Track this too; tabs `check-ins` and `badges` (none is Trackers), lists `followers` and `following`; your own DID or handle opens You, except its two lists |
| You | D15, D16's level card | `/profile` (keep) | Your profile (D-63, §10.73): tabs `?tab=check-ins` and `?tab=badges` (none is Trackers), Settings and Notifications beside the picture |
| Edit profile | not drawn | `/profile/edit` | |
| Settings | not drawn (D16's rows) | `/settings` (keep: Stripe's checkout returns here) | Every settings row, under headings; from the top of You |
| Delete account | not drawn (§10.36) | `/settings/delete-account` | From Settings' last row in Your account |
| Terms and privacy | not drawn (§10.41) | no address: the gate draws it | Once per version of the terms, before first run and the app (D-40) |
| Email newsletter, Email notifications | not drawn (§10.41) | sheets over Settings | Settings only, and only where an address is kept for the account (D-41) |
| Admin | not drawn (§10.83) | `/settings/admin` | For a moderator or an admin alone (D-71): a row for each part each may open, and for an admin how much the app is used |
| One measure of it | not drawn (§10.83) | `/settings/admin/usage/:measure` | For an admin alone: its figure and its chart, by day, week or month |
| People with full access | not drawn (§10.62) | `/settings/access` | For an admin alone (D-55): who has everything a supporter has without paying, and adding, changing and removing them |
| Blocked accounts | not drawn | `/settings/blocked` | |
| Groups we host | not drawn (§10.82) | `/settings/groups` | For a moderator or an admin (D-70): the groups on our own group host and how many people are in each, never who |
| Moderation | not drawn (§10.78) | `/settings/moderation` | For a moderator alone (D-66): reports, what is hidden, the log |
| Private spaces | not drawn | `/settings/spaces` | |
| Invite friends | not drawn (§10.90) | `/settings/invites` | What an invite is, what bringing friends earns and who they are (D-78) |
| Invite friends, the sheet | not drawn (§10.90) | sheet over the current route | `screens/invite/InviteSheet.jsx`: what the invite is to, its card, share or post (D-78) |
| Notifications | not drawn | `/notifications` | |
| Achievements | not drawn | `/achievements` | |
| Leaderboard | not drawn | `/leaderboard` | |
| Landing | not drawn (a board, P7.5) | `/` signed out | |
| Sign in | not drawn | `/sign-in` (keep) | Welcome back, the handle, Is this you? (below); returns to the address it was opened at; at `/sign-in`, to the page that sent it there (`/` with none) |
| Create an account | not drawn | `/create-account` (keep) | |
| Share to Bluesky | not drawn | sheet over the current route | The composer (`app/Composer.jsx`) |
| Open in, Write it in, Bluesky app | not drawn (§10.84) | sheet over the current route | `screens/bluesky/AppSheet.jsx` (D-72): the Bluesky apps a profile, a post or a post still to be written can go to, and the setting that picks one |
| Report | not drawn | sheet over the current route | `screens/moderation/ReportSheet.jsx` |
| Keep off feeds, Stop showing | not drawn (§10.78) | sheet over the current route | `screens/moderation/ModerateSheet.jsx`: a moderator's confirm (D-66) |
| Accounts | not drawn | sheet over the current route | `screens/accounts/AccountsSheet.jsx`: switch, add, sign out of or forget an account on this device |
| Search and commands | not drawn (§10.53) | sheet over the current route | `screens/palette/Palette.jsx` (D-49): `⌘K` or `Ctrl K`, the sidebar's Search, `/` where the page has no search. Your trackers and logging each, areas, boards, check-ins, challenges, groups, the places, what can be made; people on Bluesky when asked |
| Keyboard shortcuts | not drawn (§10.53) | sheet over the current route | `screens/palette/ShortcutsSheet.jsx`: every key, by where it works; `?`, Search and commands, Settings' Keyboard shortcuts |
| Feedback | not drawn (§10.71) | `/feedback` | `screens/feedback/Feedback.jsx` (D-61): the public board of bugs and suggestions, from Settings' Feedback row and Search and commands. Signed out it is the sign-in |
| A piece of feedback | not drawn (§10.71) | `/feedback/:did/:rkey` | `screens/feedback/FeedbackItem.jsx`: its status, its words, the vote, the replies |
| Send feedback, Edit feedback | not drawn (§10.71) | sheet over the current route | `screens/feedback/FeedbackSheet.jsx`: a kind, a title, details. An app overlay, so Search and commands and a phone's plus open it from anywhere |
| Community challenges | not drawn (§10.93) | `/community` | `screens/community/Community.jsx` (D-81): the challenges the app hosts for everyone, from Groups and challenges and Search and commands. Public signed out |
| Updates | not drawn (§10.80) | `/updates` | `screens/news/News.jsx` (D-68): the news about the app, from Settings' Updates row, the landing's foot and Search and commands. Public signed out |
| An update | not drawn (§10.80) | `/updates/:rkey` | `screens/news/NewsItem.jsx`: who it is from, its picture, its text. Public signed out |
| Write an update, Edit update | not drawn (§10.80) | `/updates/new`, `/updates/:rkey/edit` | `screens/news/NewsEditor.jsx`: for whoever has the app's account signed in on the device; signed out the sign-in |
| Not found | not drawn | any other address | |

Signed out (`app/gate.js#signedOutView`), `/` is the landing and
`/create-account` Create an account, and four kinds of address are public
pages, read only (`app/nav.js#publicPageOf`; D-22, "Signed-out public pages"
below): someone's profile with its tabs and people lists
(`/profile/:actor[/:tab]`, a DID or a handle, yours too), a tracker's
permalink and its `/history`, a challenge (`/challenge/:did/:rkey` or its
permalink) and a check-in (`/activity/:did/:rkey` or the entry's
permalink). Every other address shows the sign-in there and returns to it:
`/profile`, `/profile/edit` (in any case), a tracker's `/log` and
`/edit[/:section]`, an area, the `/space/…` form (a space read needs a
session), an unknown tab, any other route, and an address with an empty
segment inside it or a malformed escape. A trailing slash, the query and the
hash don't change the answer.

Check-ins, Settings and its pages, Notifications, Achievements and the
leaderboard sit under You (`app/nav.js#tabForPath`). One of them that Home's
own page opened (the bell, the paused check-ins row, the level toast pressed
there) stays in Home until you go back: the Home tab stays lit and its way
back reads "Home" (`nav.js#placeOf`; §10.51). Other old addresses go
somewhere near: `/challenges/…` to Groups and challenges, `/folder/…` to
Trackers, and `/log`, `/quick-log` and `/record` to Home (`app/routes.jsx`
REDIRECTS). A folder's permalink is its area's page; someone else's opens
their profile. A folder's permalink with a suffix (`/edit`, `/history`) or
in the `/space/…` form is not found: a group's descriptor is never an area.

Also keep the `/s` share route (`api/share.js`, which never forwards the
OAuth trip's own params; the app makes no such link since 2027-01-01, but
posts carry them) and the `?ref=` capture in `main.jsx`. From the
sign-in pages, OAuth returns to the address they were opened at, or the page
that sent them (router state `from`), query included
(`screens/auth/authWords.js#returnPathFor`), and so does a failure, with
`?error=` (the landing when where it began can't be told:
`backend/api/oauth/callback.js`). Signed in, `/sign-in` and
`/create-account` go to `/`.

Built with no artboard, from the primitives (most in Phase 6): the landing,
sign-in and create account; the running clock and a time tracker's page;
projects; games; journals with photos; boards and their charts;
auto-tracking ("From another app"); areas (P8.4: the page from TrackerRow, Groups'
challenge rows, the screen header, Menu, Empty and PrivacyNote; New area
from ResponsiveSheet, ChoiceGroup and CheckboxList); private spaces and groups;
notifications; moderation; achievements and the leaderboard; the Bluesky
composer; supporters and invites; export; units (the Units row and the
Measures control, P8.1); metrics on a tracker (P8.2); workouts (P8.5:
the sport from ChoiceGroup and ChoiceCard, the columns from
CheckboxList and Checkbox, the page, log body and card from a form's); pace toward a goal (P9.2).
Dark mode is §3.3a. What was decided while building
them is below.

**Amounts outside a check-in** (decided while building P3.8): when a tracker's
goal adds up (a sum goal, such as 20 km a week), logging an amount adds it to
the day; every other number sets the day's value and the sheet says "Saving
changes it". Editing a day from History always sets. The check-in's amount
card (D2b) is the exception: it asks about the day, so it always writes the
day's total (§5; owner, 2026-10-20).

**New tracker and settings addresses:** `/trackers/new`, `/trackers/new/details`,
`/trackers/new/goal`, `/trackers/new/who` and `/trackers/new/all` (every
setting on one page); a tracker's settings at its permalink plus `/edit` and
`/edit/:section` (`details`, `input`, `goal`, `metrics`, `checkins`,
`sharing`, `connection`, `more`). `/trackers/new?kind=auto` opens with From another app
chosen (a tracker's settings link there to count records), and
`?in=personal` starts the who step on your private space (Private spaces'
Just you).

**Decided while building (not drawn).** States are in §10.5.

- **The check-in.** Celebrations (a goal reached, a level up) and an
  auto-share preview that arrive during the cards wait for the summary. The
  summary's Share to Bluesky posts only answers from public trackers outside
  a space, and the streak only when it shows on your profile; a dataset
  answer posts its rows' names, and with nothing public answered it posts the
  check-in alone. It isn't offered when nothing was answered, nor while
  questions are still to ask.
- **Log sheet.** A form's repeat fills the last session's first row: "Same
  as Thursday" for a one-row session, "Same as Thursday's Squat" when it had
  several. An empty picker says why: every tracker is archived (See archived
  trackers), the rest log themselves, are projects or are Books and Films
  ("Your books and films are added on their own pages, so there’s nothing to
  log here."), or there are none (New tracker for both), or the first load
  failed (Try again).
- **Check-ins list.** On a phone, New check-in and Change the order stack
  full width in one column. Pause check-ins pauses them all until a date; a
  check-in's own page pauses or deletes that one.
- **Putting a list in order** (owner, 2026-12-29). Where the rows are fields
  you type in, or open something, their order is changed in a mode of its own:
  Change the order, under the list, turns each into its name and the line
  under it (a rule, its name alone) with Move up and Move down, the round
  filled buttons, and nothing else (on desktop on a surface card, since the fill hardly shows on the
  canvas); Done, the same button, turns them back. The
  check-ins, a project's steps and a time tracker's categories
  (`screens/shared/OrderList.jsx`; a move is written, or goes into the draft,
  at once) and a group's rules (a page of its sheet, saved once). The button
  is there from two on; while it says Done, what adds or edits steps aside.
  A step's name typed but not added yet is kept. Focus stays on the button
  that moved the row, "Demo moved to 2 of 12." is announced (a check-in's in
  its own words, "Evening moved up, 1 of 3."), the page scrolls to keep the
  row clear of its foot and of a running clock's strip, and the row slides to its place while the one it
  passes fades in (220ms; neither under reduced motion). The board's tiles are
  dragged (D-80, §10.92), with the same two moves in a tile's sheet; nothing else
  is. Four keep their
  arrows on the row: an area's Edit and a board's Arrange, whose rows are
  names; a tracker's metrics, whose fields open under the row; and the
  trackers in a check-in, each with its question under it.
- **Trackers' group headings** are one heading in both views: the title,
  then its meta beside it ("20:30 · 4 to go"); a finished check-in reads
  "Done 07:12" in both (the list's fold adds its count, "Done 07:12 · 2").
- **Trackers.** With no trackers the empty card offers New tracker, and
  Show me ideas, which replays first run. With every tracker archived the list says so
  above the Archived group, opened, and the board keeps its Board select
  while boards exist (Group by, Show and New board go). Add a chart with
  nothing to chart offers only Cancel. An empty project page has no foot
  (the Steps add field is the way on), and a tracker with nothing ever
  logged prints no words beside its month.
- **One emoji and colour per tracker** (D-37; the artboards draw line
  glyphs, never the emoji, and this replaces them). A tracker's mark is its
  own emoji (`icon`), drawn as picked. One made before emoji were asked for
  wears a stand-in until its owner picks: the emoji for a word in its name,
  else its sport's, else the one for how it is logged, else its substrate's
  (`utils/trackerGlyph.js#emojiFor`; nothing is written for it). Its colour
  is its label or its own hex, else grey (`#colorIdOf`). Every screen draws
  the same pair (`screens/shared/TrackerGlyph.jsx`): on the colour's tint in
  a list, on a white tile on a solid (the check-in card, a tracker's head),
  on a surface chip on someone else's tile (Discover, a profile).
  The line glyphs stay for what is not a tracker: the kinds in New tracker,
  navigation, actions.
- **Emoji and colour** (D-37; no artboard). In New tracker's Details and a
  tracker's settings, Emoji is a 52px button beside Name, and Colour is six
  swatches and the Any colour circle.
  - **Pick an emoji** (a sheet on a phone, a dialog on desktop): a search
    over every emoji ("Search every emoji"), nine groups (Smileys, People,
    Nature, Food, Travel, Activity, Objects, Symbols, Flags), and "Suggested
    for Guitar" from the tracker's name above the open group. One press uses
    an emoji and closes the sheet (D-77); there is no foot. A search with no
    answer says "No emoji for “zzzz”. Try another word."; one with more than
    300 says "The first 300 of 412. Add a word to narrow it."
  - **In New tracker both follow the name** (D-77): type "Guitar" and the
    button wears 🎸 and the colour turns Plum, in the preview too, a third of
    a second after the last key. "Whose pick wins" below has the order. An
    emoji is never asked for and never holds the step back, and the button
    always wears one.
  - **Whose pick wins**, for each of the two: what you picked by hand, which
    nothing changes after; then a workout's, Books' or Films' own, whatever
    the name, and an idea's own while it keeps the name it came with; then
    what the name's words mean; then the kind's stand-in (a count's 🔢). A
    colour nobody picked is the one that goes with the emoji worn, so another
    emoji brings its own colour along. A tracker that exists never changes
    by its name: in its settings both are changed by hand.
  - **How a name is read** (`utils/trackerMark.js` over our own word list,
    `constants/trackerWords.js`): the longest phrase ("Blood pressure",
    "Walk the dog"), then the first word that says what it is ("Guitar
    practice"), then the first light word ("Morning", "Practice"); plurals
    and -ing and -ed forms too. A name it doesn't know picks nothing.
  - **Pick a colour**: the tracker as two of its screens draw it (a solid
    card, a list row), the colour field and its hue, Hex, "Or one of these"
    (the seven), and the foot Cancel and "Use this colour". Under Hex, when
    the colour is drawn a shade off what was picked: "Drawn a little darker,
    so the words on it stay readable." (or lighter). A hex that isn't one:
    "Use six letters or digits: 0 to 9 and A to F." A colour of your own
    prints its hex beside the Colour label.
  - First run writes an emoji and a colour into every tracker it makes: the
    idea's own, a typed idea's from its words (D-77), else its kind's.
- **The running clock.** One clock runs at a time: starting one stops and
  logs the one running, and says so (a check-in's clock card warns first:
  "Starting it stops Reading at 42m."). Its strip sits at the bottom on a
  phone, on the bottom bar, whichever that is: the tab bar, or a page's own
  foot (a tracker's, a challenge's), which grows by the strip's height so
  the strip lies over that room, or the screen's own edge on a page with
  neither (§4, §10.66), where it fills the home indicator's inset with its
  tint; it is sticky at the top of the content
  column on desktop; it hides on its own tracker's page. (It was at the top
  on a page with its own foot until 2027-01-01, which moved Stop from one
  end of the screen to the other between Trackers and a tracker's page.)
  A clock in a group's space stays on this device ("Only on this device"). Stop
  says what it logged ("Logged 42m of Reading").
- **A time tracker.** Under the head, the clock running here (Discard, with
  Undo) or a double stop to resolve ("Keep this stop"; the toast "A timer was
  stopped on two devices" · Resolve opens the page on that card). After the
  rows, this week by category and today's sessions, each with Edit and
  Delete. The foot is the category, Start or Stop, and Add past; the category
  is one segmented row while its words fit whole, else a select.
- **A project.** Each step is a checkbox, in order. A linked step ticks
  itself and reads "Done · linked to …": read only, still in the tab order. A
  broken link says so, with Relink. Under the steps, the pace against the
  finish-by date, then Add a step. Edit steps gives each a field to rename it
  and three dots to link, unlink or remove it (with Undo), with Change the
  order under them (above). Its check-in card is §10.3.
- **A game.** The foot is Start a match and Log a past one; in a match, End
  as a win, End the match, or a sheet that asks how it ended. Three dots
  beside "Match in play" hold Change who you're playing (against someone
  only) and Discard the match, with Undo. Rounds are a
  table; darts cricket scores a turn at a time on the grid of 20 down to 15
  and the bull. History
  corrects a finished match. Once matches exist, the format and the column
  the score adds up are fixed. Its check-in card is §10.3.
- **Journals** (a list tracker's page). Entries by day, 25 at a time, then
  "Show older entries". A photo opens the viewer (Previous, Next, ← and →).
  Edit is the log sheet; Delete has Undo, but an entry with photos asks first
  and has no Undo, everywhere (`utils/entryActions.js`). Up to four photos;
  in a group's space none, and in your own private space only where the
  tracker is (§10.54).
- **Boards and charts** (D-4). A board's ⋯ holds Rename, Share to Bluesky and
  Delete; the new-board sheet says a board is kept off your profile. A chart
  is a line, bars by day, week, month or year, a calendar, or one figure,
  with an optional goal line; "Days the goal was met" is offered only with a
  per-period goal. Arrange moves charts with Move up and Move down. On a
  phone the Board select and New board get a row above D5's; with no boards
  yet, New board waits at the end of the board.
- **Areas** (D-27, P8.4; it supersedes D-13's "no folder screen", and
  D-13's grouping on Trackers stays). The UI says Area and Areas wherever it
  said folder; the record, the collection, `?group=folder` and the
  `/folder/*` redirect keep the code's word. No artboard draws them: the
  page is built from TrackerRow (the Trackers list's rows), Groups and
  challenges' challenge rows, the screen header, Menu, Empty and
  PrivacyNote; New area from ResponsiveSheet, ChoiceGroup, ChoiceCard, Field
  and CheckboxList.
  - **The page** is your folder's permalink, a page further in from
    Trackers: Back ("Trackers") goes to the list grouped by area. The head
    is the name (the h1), the description if there is one, and one reading
    line counting what it holds ("5 trackers and 1 challenge"; a project
    counts as a tracker). Then its members in the area's order: each
    tracker as Trackers draws it (its figure this week, its one-tap action,
    its metrics' lines, a project's progress, an archived one marked as the
    list marks it), and each challenge as Groups and challenges draws it
    (its standing, which waits for the AppView as it does there; one that
    can't be read is "A challenge you joined" or "A challenge that’s gone",
    opening the challenge), drawn to TrackerRow's measure (its 36px tile,
    its name's weight, 58px: ListRow's `density="tracker"`). On a phone the
    sync words take their own line under the head, since the back row holds
    Back, Edit and More; on desktop
    the head and the list keep Trackers' 760px measure, the list on a
    surface card.
  - **Edit** is the page's own mode, as a project's Edit steps is: Edit
    (Done while editing) sits beside More. Each member is a row with its
    glyph and name, Move up and Move down (no drag; focus stays on the
    button pressed and "Run moved to 2 of 5." is announced) and Remove
    ("Removed Run from Body." with Undo, which puts it back in its slot;
    focus goes to the next row's Remove). Under them, Add trackers and
    challenges (outlined) opens "Add to Body": a checkbox each for your live trackers
    and the challenges you made or joined that aren't in it, searched as
    Trackers' search is ("Search trackers"; "Nothing matches “Swim”."), a
    tracker in your private space marked "Private space" and offered only
    while the area's private part can be written, a challenge marked
    "Challenge", and "Everything you have is in this area." when nothing is
    left; Add counts what it adds ("Add 2"; "Add", not pressable, with
    nothing ticked), and after it the status names what was added ("Added
    Run and Swim to Body."; past three, "Added Run, Swim, Ride and 2 more to
    Body."). Every edit is saved at once.
  - **More** holds Edit details (Name and Description, optional; an empty
    name says "Give the area a name"), See insights (Insights showing this
    area, D-51), Open on Trackers (Trackers grouped by
    area, with this area's heading brought into view and focused; no smooth
    scroll under reduced motion), and Delete area,
    which asks "Delete the Body area?" ("Its 3 trackers stay, with
    everything logged. Only the area goes.", the count including private
    trackers this device can't draw; Keep it and Delete area), goes
    back to the page before it (Trackers when opened cold) and toasts "Deleted the Body area. Its trackers are
    still here." with Undo.
  - **An empty area** says "Add trackers to this area" with Add, and draws
    no count and no Edit.
  - **Private trackers.** A tracker kept in your private space is drawn like
    the rest, and one lock line goes under the members: "Resting pulse is
    kept in your private space. The area’s name is in the public record."
    ("The area’s name and description are…" when it has a description),
    then the not-encrypted sentence. A private tracker this device can't
    draw keeps its place unseen, with one counted line instead, so the
    head's count and the line add up to what the area holds: "1 private
    tracker hasn’t loaded yet." while they may still be read, else "2
    private trackers aren’t available here." (an area holding only those
    draws no count). Adding one before the area's private part can be
    written toasts "Resting pulse wasn’t saved in the area: it’s kept in
    your private space, which hasn’t loaded yet." ("…which isn’t available
    here." where spaces don't work). A tracker in a group's space is never
    in an area ("A tracker in a group’s space can’t be in an area.").
  - **Not here.** An area that is gone, didn't load or isn't on this device
    yet says which ("This area is gone" with All trackers, "This area
    didn’t load" with Try again, "This area isn’t on this device yet"),
    never reading a failed load as gone (architecture rule 9).
  - **Trackers grouped by area** ("Group by: Area | Check-in", "Grouped by
    area"; the grouping the list and the board open in, D-53, §10.58): each
    area's heading is a link to its page (one focus stop, the
    heading's own words), the trackers in none come last under "In no
    area", and New area sits in the tools row (at the list's end on a
    phone). An area with nothing live in it keeps its heading with "Nothing
    in it yet." or "Its trackers are archived."; one holding only challenges
    counts them beside its heading ("1 challenge") with "No trackers in it
    yet.", and one whose only trackers are private ones this device can't
    draw says how many ("1 private tracker isn’t available here."). The
    headings have no ⋯:
    the name, the members and Delete are on the page. The board's headings
    stay plain.
  - **New area** is a sheet in two steps. Start from: Start empty, or a
    template, each its name and blurb (Training, Writing, Art, Engineering,
    Family, Study, Garden, Farm, Kitchen, Music, Reading, Film and TV,
    Listening, Tasting, Games: first run's personas, named for what they
    hold; then Running and Cycling, which first run never makes: Workouts
    below; each template carries its own blurb, which never repeats the
    area's name); a choice only chooses (a tap or the arrow keys) and Next
    goes on, as New tracker's What kind does. Then Name (the template's, to change) and, for a template, Its
    trackers, every one ticked: one you already have reads "You have
    Water: it joins the area." instead of a second being made. Under them,
    Who can see it for each ticked new one that has no default ("Health
    trackers ask", below). Back, and
    Make the area, which makes the ticked new trackers one at a time, then
    the area in the template's order, and opens its page (no toast: the
    page confirms it). Offline it works like everything else.
  - **A tracker's areas.** Its settings' Details and New tracker's When and
    who (and the one page) choose its Areas, a checkbox each, and New area
    makes one with it inside. In place of the choices, a tracker in a
    group's space says "A tracker in a group’s space can’t be in an area.",
    and one headed for your private space where an area's private part
    can't be written "Your private space isn’t available here, so this
    tracker can’t join an area." One headed for or kept in your private
    space that can join an area reads, under the choices, "An area’s name
    is in the public record. Which areas this tracker is in stays in your
    private space."
  - **First run** makes an area for each template two of the picked ideas
    come from, and says so once, on its last step under the times: "They go
    in two areas: Training and Reading." ("Two of them go in one area:
    Training." when some picks go in none). Nothing else in first run names
    an area.
  - **Elsewhere** Achievements' XP line reads Areas and Your data's file
    lists areas. Deleting a challenge, or leaving someone else's, takes it
    out of your areas.
  - **XP.** Every folder record scores `XP.folder`, areas first, up to the
    first five (D-46). The
    breakdown separates the areas ("Areas · 2 areas × 8 XP", group
    descriptors left out, as Trackers leaves them out) from "Groups you
    named" ("1 group named × 8 XP"), the descriptor folders naming the
    groups you made (§10.29).
- **Tracker settings.** More: Duplicate, Archive or Unarchive, Export (CSV,
  JSON), and Delete, which says how many entries go with it. Sharing: who
  sees it, who can like and reply (the five modes, your default marked) and
  posting to Bluesky; off your profile, the opt-in says its posts are public
  on Bluesky anyway, and a tracker in a space prints the hard stop instead.
  From another app: what it counts and since when, Change, Bring in past
  history, and Disconnect (what it counted stays).
- **Health trackers ask** (D-35; no artboard draws it). A new tracker starts
  as the account's "New trackers start as", Public until it is changed. One
  about health has no default: it is made only once who can see it is picked.
  `utils/healthData.js` says which those are: anything linked to Apple Health,
  a name that says weight, sleep, mood, heart rate, blood pressure, cycle,
  symptoms, medication or alcohol, or a unit of bpm or mmHg. A workout's heart
  rate columns ask the same way, each for itself.
  - **New tracker.** Who can see it has nothing chosen and no Default badge,
    and Create says "Pick who can see it to continue". It is read as the name
    is typed, so a tracker renamed to Sleep loses a start it only had by
    default; a choice you made stays. A workout's Average heart rate card has
    nothing chosen either, and Next says "Pick who can see average heart rate
    to continue". Each press moves focus to what is missing. Turned off and on
    again, a column asks again.
  - **First run.** Its last step lists every pick under Who can see each one.
    An ordinary one starts Public (on a replay, as the account's setting says)
    and a health one on "Choose". Done, First check-in and Not now wait: "Pick
    who can see Mood to go on.", "… Sleep and Mood …", or past two "Pick who
    can see each one to go on." Skip still leaves without making anything.
  - **First run, A private space** (the owner, 2027-01-01; no artboard,
    §10.48). Where spaces work on this device, each pick's menu has the
    third word, A private space: the account's own space, Just you. Books
    and Films never have it (their records are public in their app). A
    Select's options can't carry the not-encrypted sentence (§10.28), so
    while any menu offers a space one lock line stands under
    `VISIBILITY_MEANS`, whatever is chosen: "A private space keeps it to
    only you, and it can’t be moved out later." then the not-encrypted
    sentence (`firstRun.js#SPACE_MEANS`). A pick kept there makes the
    check-in it joins private (D-50): the sentence under the times ends "Mood
    is private, so the evening check-in is too." Where a private check-in
    can't be kept yet, or a replay finds that check-in public, the pick joins
    none: "Mood stays on Trackers: a public check-in can’t ask about a private
    tracker." ("Mood and Sleep stay …", "Five of them stay …" past three;
    after "You can move it later.", never after "No check-in for now…", which
    already says where each one is logged), and when no check-in is left the
    button is Done. Finish
    makes the space first, over the network, before anything is written:
    offline it says "You're offline. A private space is made the first time
    you use one, so try again when you're back." and the step stays with
    nothing made, as it does when the space can't be made. A pick whose
    space was chosen and is no longer offered asks again ("Pick who can see
    Mood to go on."): nothing chosen for a space is ever made Public
    instead. Its area keeps it in the area's private part (Areas, above),
    and a suggestion from another app brings its past days into the space
    with it.
  - **First run, who can see a check-in** (the owner's note of 2027-01-01,
    with a phone shot of the step with Books alone; no artboard, §10.48).
    The line about check-ins ("Anyone can see when you check in and what you
    skip. The times you set aren’t public.") is said only while the step
    makes a check-in or adds to one, and in the words of those
    (`firstRun.js#checkinsLine` over `checkinSetup.js#listPrivacyLine`):
    nothing with no check-in (Books alone, a ticked time with nothing to
    ask), nothing when every one is private, the public ones alone when they
    are mixed. Where a private check-in can be kept (D-50), each check-in the
    step makes has a row of its own, first in the list under Who can see
    each one: a calendar glyph, "Evening check-in", and a menu of Public and
    A private space, Public to start. A private pick decides it: the row
    then reads "A private space" with a lock and no menu, and the sentence
    under the times gives the reason. A check-in the account already has has
    no row (its own settings change it). While a check-in's menu and a
    pick's both offer a space, the lock line reads "A private space keeps it
    to only you. A tracker can’t be moved out of one later."
    (`firstRun.js#spaceMeans`), since a check-in can be made public again and
    a tracker can't; with only a check-in's, "A private space keeps it to
    only you." A private check-in said where it can no longer be kept asks
    again ("Pick who can see the evening check-in to go on."), never made
    public instead. Books and Films say why their menu has two words, once,
    under the list and only where spaces work: "Books can’t go in a private
    space: it’s kept in Bookhive, where anyone can see it." ("Books and Films
    … they’re kept in Bookhive and Popfeed, where anyone can see them.",
    `firstRun.js#libraryLockLine`).
  - **New area.** The same menus, under Its trackers, for the ticked new ones
    that ask, a workout's heart rate as one of its own.
  - **Track this too and Duplicate** open a sheet, "Who can see Sleep?", with
    Public and Off your profile, and the button that makes the copy named for
    the press that opened it. A workout asks "Who can see Running’s heart
    rate?" only when the copy would be Public. Cancel makes nothing. In a space
    nobody is asked, since it keeps the copy. An ordinary tracker is still
    copied in one press. A duplicate nobody was asked
    about is never more visible than its original.
  - **The words** beside the menus are `trackerForm.js#VISIBILITY_MEANS`, which
    says that Off your profile is still public data.
  - **A tracker you have** isn't asked about: its settings show what it is, and
    renaming it to a health word changes nothing.
- **What each tap adds** (P7.23; D8 drew it as a stepper beside Unit). A
  count's Unit has the whole row, and under it is a sentence, "Each tap adds 1"
  ("Each tap adds 5 pages"; beside a 1 the unit is left out), with an outline
  **Change** at the end of its row. Change puts the Stepper in the sentence's
  place, labelled "Each tap adds", with the unit beside its figure, and takes
  focus there. It is the same in New tracker's details, its one page and How you
  log it. Never draw it as a figure on its own in the details: it is read as the
  goal, which the next step asks for (§10.95).
- **A count's plus says what it did.** Pressed in a row (Trackers, an area,
  Home), on a board's tile or at the foot of its page, a toast says "Added 1 to
  Water" with Undo, 8 seconds, which takes back what that press added and keeps
  whatever was logged since. The day's figure is beside the button, so the toast
  leaves it out; the plus in the tab bar, whose page may not show it, says it
  ("The plus", below).
- **Units** (D-24, D-25, P8.1). No artboard draws these controls: they are
  built from Select, Field and Button, with the read row and lock line How
  you log it already uses.
  - **Measures.** An amount, in New tracker's details, the one page and How
    you log it, has a Measures select before its unit: Something else, then
    Distance, Weight, Volume, Length, Elevation, Temperature and Speed, in
    that order. It is a field-look select with its label above (FieldLabel),
    like the Unit and How precise beside it. Something else is the
    free-text Unit and How precise, as before. A dimension replaces both
    with a Unit select of that dimension's units (Distance: km, mi, m, yd),
    a field-look select in the free-text Unit's place with your system's
    unit picked, and How precise beside it (D-54), as a typed unit has:
    the unit's own places until you choose (5.2 for fl oz, 5.25 for km, 5
    for ml), offering 5, 5.2 and 5.25, never finer than what is stored (ml,
    g, mm and °F stop at 5.2). It is for reading and typing alone: no
    figure already logged changes, so it carries no "fixed once you log".
    Whole figures are typed on the number pad. Fewer places round the goal,
    its checkpoints, a metric's target and the quick picks there and then,
    in view before Save; a pick that rounds to 0 or to another pick goes.
    It is kept when the unit changes, and is for the unit it was chosen in:
    someone reading your fl oz in ml sees ml's own places.
    While a dimension is chosen and the tracker (or column) is not yet
    logged, the label reads "Measures · fixed once you log", as How precise
    does for a typed unit. A unit typed under Something else that the app
    knows offers one button, "Measure as distance" ("Measure as weight" for
    kg), which switches Measures with that unit picked; taking it moves
    focus to Measures. Nothing is measured silently. Only an amount you log
    by hand measures (and a form's number column, below): an amount from
    another app never does, and connecting one drops what it measured.
  - **Locks.** What an amount measures is fixed once you log: How you log
    it shows "How it's logged" and "Measures · Distance" as two read rows
    over the one lock line ("Fixed once you log: 12 entries already use it.
    Duplicate the tracker to start fresh."), then the open Unit select and
    How precise, since neither changes a stored figure. A free-text
    amount with entries shows no Measures: it can't become measured.
  - **Form columns.** A number column has the same Measures, Unit and How
    precise (a workout's columns don't: they are fixed). Once it holds data,
    Type and Measures are read rows over one lock line, "Type and what it
    measures are fixed once you log", and its Unit and How precise stay
    open. A total's dimension is worked out from its sum, never chosen: one
    measured column times columns or numbers that measure nothing (reps ×
    weight is a weight); anything else measures nothing. A duration column
    has a Unit select of its own beside How precise, min, h or s (a new one
    counts minutes), so a metric reads it as time (Pace and Speed beside a
    distance column, a total in hours and minutes). Once it holds data its
    Unit is a read row and the lock line reads "Type, unit and precision
    are fixed once you log". A stored duration column without a unit keeps
    none (its select shows None first); a game's duration column has no
    Unit.
  - **Start something together.** An amount from scratch has the same
    Measures select and the same offer. A measured challenge has no Unit
    and no precision, its target is typed in your unit, and it carries a
    dimension, never a unit of its own, so everyone reads it in theirs. A
    target counted in entries, or in a number with no decimals, is whole,
    here and in a challenge's edit ("The target is a whole number, 1 or
    more.").
  - **Exports.** A CSV is in your units, the unit named in each column
    head, and a note a spreadsheet would run as a formula starts with an
    apostrophe; the JSON is the records as stored.
- **Metrics** (D-26, P8.2). A metric is a figure a tracker works out from
  its own entries over today, this week, this month, this year or all time
  ("This week’s distance", "Longest run", "Pace"), with an optional target
  of its own. No artboard draws them: they are built from Board, Tile,
  ProgressBar (its tint tone), List and ListRow on a tracker's page,
  TrackerRow's lines in the list, and Disclosure, Field, Select, Segmented,
  Stepper and an area's Move up, Move down and Undo in settings.
  - **The page.** One tile per metric under the head, before the month
    (after a time tracker's running clock): its name, the figure in your
    units, the period ("This week"; left out when the name says it) and its
    target ("at least 10 km"), so a note reads "All time · at least 10 km"
    (its last word never wraps alone: "25 km/h" stays on one line).
    An at-least target draws a bar under the note, decorative since both
    figures are printed; an at-most target draws none (a full bar would
    read as met). Two across on a phone, a grid on desktop; in the board's
    inspector each metric is a row instead, with no bar. A metric with
    nothing in its period reads "Nothing this week" ("Nothing yet" for all
    time, or when its name says the period). A tile is read only (no link,
    no action) and draws no chart in P8.2. The board's tiles and Home are
    unchanged.
  - **Someone else's tracker** and the public page show them read only, in
    your units (an owner's pin is theirs alone), reading the owner's
    entries off their PDS (or through the space) only when the tracker has
    metrics. While that read is out the figures wait, each a block where the
    figure goes; a read that failed or stopped short says "These figures
    didn’t load." with Try again, and offline "These figures load once
    you’re back online.", never "Nothing".
  - **The list.** Up to three lines under a tracker's row in Trackers: the
    name, the figure and the target ("Longest day 12.1 km · at least 10
    km"), then "and 2 more". The lines are static (no focus stop of their
    own), so the row keeps its one link and its one action. An archived
    tracker shows none.
  - **One fact, one place.** A tile that would print the head's figure, and
    a line that would print the row's, are left out. On the page the month
    heading's total, and the week's Total, Best day, Average and Days
    logged, yield to a tile that prints the same figure (only a tracker
    with metrics changes). Breakdowns stay whole: a time tracker's
    categories and a form's Best by name, so "Fiction this week" sits
    beside Reading's category row. A form with no naming column has a Best
    line per column, and a column's line yields to a tile printing that
    column at its most over all time ("Longest ride").
  - **A broken metric**, one naming a column, total or category that is
    gone, computes nothing: the page and the list leave it out, its row in
    settings says why ("Its column is gone", "Its total is gone", "Its
    category is gone", "A temperature doesn’t add up", among others) and a
    save keeps it. Removing a column or a total a
    metric reads adds "<names> stop counting." to the confirm ("Heaviest
    stops counting.").
  - **Settings.** Metrics comes after Goal, for amounts, counts, time and
    forms; not for yes or no, ratings, journals, games or projects (at
    `/edit/metrics` on those: "Metrics are for amounts, counts, time and
    forms."). A tracker of another kind whose record already holds metrics
    (from another app) still shows the section, each row saying "This
    tracker doesn’t take metrics", with Remove and no Add a metric, so they
    can be taken off. Each metric is a row that opens, its name beside its reading
    now ("12.1 km all time"; the period left out when the name says it, as
    on the page, so "This month" reads "47.6 km"), with Move up and Move
    down beside it. Open, it
    sets Name; What it counts (an amount or a count: The amount, Days
    logged; time: Time, Sessions, each with a Category or Any category; a
    form: each number column, each total, Rows, and Pace and Speed when it
    has a duration column and a distance column); How (Total, Average, Most,
    Least, Latest; hidden for counts, pace and speed; no Total for a
    temperature, since readings don't add up); Over (Today, This
    week, This month, This year, All time); and Target (No target, At
    least, At most, then the amount in your units, as the Goal section
    types it: Hours and Minutes for a time, Minutes and Seconds for a pace
    per km or mi). A first target starts from the current reading. Remove
    has Undo. Add a metric stops at 8 ("That’s 8, the most a tracker
    holds."). A name follows the choices until you type one, and a blank
    one saves as the name it offered, so nothing blocks Save. Changing How
    it's logged to yes or no or a rating drops the metrics; between an
    amount and a count, the targets on the amount go. The edits wait for
    the page's one Save. New tracker has no Metrics section; a workout
    starts with its sport's four metrics (Workouts, below).
  - **Who sees them.** A metric is as visible as its tracker and as private
    as its most private input (Private fields, below). Home, check-ins,
    challenges, linked steps and auto-share read only the main goal.
    Duplicate and Track this too keep a tracker's metrics; a challenge's
    template never carries them.
- **Private fields** (D-26, P8.3). No artboard draws these controls: a form
  column's Who can see it is built from ChoiceGroup and ChoiceCard, as the
  tracker's own is (`WhoFields#VisibilityChoice`), and a locked input is the
  field itself, read only and focusable with `aria-disabled`, its reason the
  one line under it. Only a form's columns take it: a number or time
  tracker has one figure, which the tracker's visibility covers.
  - **Who can see it** ends each form column's card (How you log it, New
    tracker's details and the one page), after Required: a ChoiceGroup of
    outlined ChoiceCards (the column card is sunken already) in the
    tracker's three words. Only the chosen card says what it means: Off your
    profile "Kept out of the feed, off your profile and out of posts. Its
    values are still in the public record."; A private space "Kept in your
    private space. Its name and goal stay in the public record." and then
    the not-encrypted sentence. Public, the tracker's own word, says
    nothing. A private space carries the not-encrypted sentence whether
    chosen or not, since it is offered beside it. A card with a title alone
    is centred. No Default badge and no space to pick: a column only goes to
    your own private space. A game's columns never show it.
  - **Never more visible than its tracker.** A public tracker offers all
    three. An unlisted tracker offers only Off your profile and A private
    space (a column stored public reads Off your profile); unlisted where
    spaces don't work draws nothing, since one choice is no choice. A
    tracker in a space draws nothing: every column is private already. A
    column with no choice of its own follows its tracker: one that read Off
    your profile only because the tracker did goes public with it, and the
    tracker's Who can see it says which while Public is chosen ("Calories
    will be public too.", up to three by name, then "Four columns"), a status
    line in the settings note style, in New tracker's When and who and in
    Sharing (option (b) of the review, still to be confirmed by the owner).
    The one page needs none: the columns' cards are on the same page and
    redraw with the choice.
  - **A private space only where spaces work**, as for a tracker, with the
    not-encrypted sentence in its card. Where they don't, it isn't offered;
    a column already private keeps the choice, marked unavailable, with
    "Private spaces aren’t available here, so its values can’t be logged on
    this device." The Save that first makes a column private makes your
    private space (online only: "You're offline. A private space is made
    the first time you use one, so try again when you're back."; where
    spaces can't be reached: "Private spaces aren’t available here, so no
    column can be made private.").
  - **What each says.** Off your profile says its values are still in the
    public record; A private space says its name and goal stay in the public
    record. A column's choice stays open once you log: on a column that
    holds rows, a changed choice adds where the rows' values stay and what
    editing one does, under the cards, by its direction, the row count and
    the column's name. Into A private space: "The 15 rows already logged
    keep their Distance in the public record. Editing a row moves its
    Distance to your private space." Out of it: "The 15 rows already logged
    keep their Heart rate in your private space. Editing a row puts its
    Heart rate in the public record." ("The row already logged keeps its …"
    for one.) Between Public and Off your profile: "Rows already logged keep
    their values where they are."
  - **Logging.** In the log sheet, History's edit and the check-in's workout
    card, a private column whose value can't be written here is read only,
    still focusable, with its reason as the one line under it: "Kept in your
    private space, which isn’t available here." (spaces don't work on this
    device) or "Kept in your private space, which hasn’t loaded yet." (an
    edit before this session has read your private parts). In the log
    sheet and History's edit it is a read-only Field with `aria-disabled`,
    the lock words as its hint, showing the held value on an edit and
    nothing on a new row; on the workout card it is a read-only, empty
    input a full row wide on a quieter on-solid outline, the words under
    it. A new row logs nothing of it, its "required" note goes and the
    required check skips it; an edit keeps its value where it is. The
    workout card answered again reads its stored rows, so an edit before
    the parts are read locks the private input with the loading words, as
    the log sheet's edit does. A value that still can't be kept toasts
    "Heart rate wasn’t saved: it’s kept in your private space, which isn’t
    available here." (or "…, which hasn’t loaded yet." for an edit before
    the parts are read; "… weren’t saved: they’re kept …" for several), said
    once when a whole session is logged again.
  - **The log sheet's privacy line** (and History's edit's) names a form's
    own columns: "Calories is off your profile but can still be looked up,
    and Heart rate is kept in your private space. The rest of this entry and
    its note will be public." then the not-encrypted sentence when a column
    is private. On an unlisted form only the private ones differ: "Heart rate
    is kept in your private space. The rest of this entry is off your
    profile and can still be looked up." More than three are counted ("Four
    columns are …"). A form with no column visibility reads as before.
  - **Metrics.** On a form where a column has a visibility of its own, each
    open metric ends its choices with one reading line saying what makes it
    public or private: "Pace uses Distance and Moving time, and both are
    public."; "Average heart rate uses Heart rate, which is private.";
    "Pace uses Distance and Moving time, and Moving time is private, so it
    is too."; "Rows this week counts rows, which are public." A metric that
    reads a private value ends its line with "Its name and target stay in
    the public record.", and its first target (At least or At most) starts
    from the default, never from its reading. A metric can't be hidden on
    its own while its inputs are public. Every other tracker's editor draws
    what it did.
  - **Your tracker's page** shows every column and metric. A tile that reads
    a private column waits, a block where its figure goes, until this
    session has read your private parts, never "Nothing this week"; where
    they can't be read on this device it draws no figure and says "Kept in
    your private space, which isn’t available here." In Trackers, such a
    metric's line is left out until the parts are read. Under About, Who
    can see it keeps the tracker's word and one line names the columns that
    aren't as visible ("Calories is off your profile but can still be
    looked up, and Heart rate is kept in your private space.", with a lock
    and the not-encrypted sentence when one is private; the eye when they
    are only off your profile). History at …/history says it once under its
    head ("Heart rate is kept in your private space, which isn’t available
    here." / "…which hasn’t loaded yet."); on the page the History section
    says it only when no metric tile reading a private column does. A
    board's chart, and the chart sheet's picture, whose figure reads a
    private column, a total over one or a goal rate over such a goal, waits,
    a block for its figure, while the parts may still be read, and where
    they can't be it draws no figure and no chart and says "Kept in your
    private space, which isn’t available here."
  - **Goals, linked steps and Export wait for the parts.** A goal over a
    private column, and a project step linked to one, is neither met nor
    not met until the parts are read (no celebration when they arrive): the
    step reads "Linked, still loading", or "Linked to Ride, kept in your
    private space, which isn’t available here" where they can't be read. A
    tracker's Export waits ("Export waits for Heart rate: it’s kept in your
    private space, which hasn’t loaded yet.") or exports without them ("A
    file of its 15 entries, saved to this device, without Heart rate: it’s
    kept in your private space, which isn’t available here."); so does Your
    data ("The file waits for Ride’s Heart rate: it’s kept in your private
    space, which hasn’t loaded yet." / "The file won’t have Ride’s Heart
    rate: it’s kept in your private space, which isn’t available here.").
    A workout whose routes are private (P8.6) and that has imported rows
    holds Export JSON until the parts are read ("Export JSON waits for its
    routes: they’re kept in your private space, which hasn’t loaded yet.");
    where they can't be read it exports without them ("A file of its 8
    entries, saved to this device, without its routes: they’re kept in your
    private space, which isn’t available here."). The CSV never waits on a
    route (it carries none). Your data names them by their workout ("The
    file waits for Cycling’s routes: they’re kept…"; more than three names
    count only the columns: "three columns and Cycling’s routes").
  - **Private spaces in Settings.** Just you lists, under its trackers, the
    forms whose private columns it keeps ("Columns only you can open": Ride,
    "Heart rate"), each opening its tracker, also when it holds no tracker;
    its head counts both ("1 tracker and 1 column"). It also lists the
    workouts whose routes it keeps (P8.6), with no private column too
    (Cycling, "Routes"; with one, "Heart rate and routes"; the list then
    reads "Columns and routes only you can open"), and its head counts them,
    so it never reads "Nothing in it yet" while it holds them ("Routes of 1
    workout", "2 columns and routes of 1 workout").
  - **The check-in summary's privacy line** names a form's own columns: "Mood
    and Ride’s Calories are off your profile, and Ride’s Heart rate is kept
    in your private space. The rest is public." then the not-encrypted
    sentence when a column is private, as the log sheet's line does (more
    than three: "four columns"). A check-in with no column visibility reads
    as before.
  - **Others.** Someone else's tracker and the public page show the
    off-your-profile columns (it is the tracker's page), never a private
    column's values, and no tile for a metric that reads a private input.
    The broadcast surfaces (the Friends feeds and their cards, Activity,
    public profiles and their tiles, the check-in summary's post, a board's
    and a chart's post, OG cards) print only the columns whose own
    visibility is public. A form's line in the summary's post names its rows
    by a public naming column, else counts them ("3 rows"); a chart whose
    figure reads anything that isn't public (its column or total, a rate or
    goal line over such a goal, or a column a row keeps in its part) stays
    off a post, and a board's post names its tracker among those left out
    ("Bluesky posts are public, so Strength is left out.").
  - **Challenges.** A tracker whose counted column or total is private
    isn't offered to count for a challenge (Start something together offers a
    form's rows and the columns that aren't private, D-57). One already counting whose column went
    private shows no figure, only "Heart rate is private now, so Ride
    doesn’t count here." on the challenge, Home's challenge card and the
    check-in summary. On the challenge page a stopped tracker is treated as
    one that is gone: no figure, the line followed by "Join again to count
    with another." when it can be joined, the foot offering Join again in
    place of the log action, and the desktop rail's card reading "Joined
    with".
  - **Copies.** Duplicate keeps each column's visibility; Track this too
    and a challenge's template drop it, so the copy's columns start public
    within the copy's own visibility (§10.28), but for a workout's heart rate,
    which is asked for, or off your profile in a challenge's clone (D-35).
- **Workouts** (D-28, P8.5 and P8.7). A
  workout is a form (a dataset with `entryMode: "workout"` and a `sport`), so
  everything a form does it does, in its sport's words, with the known
  workout columns and its figures from P8.2's metrics. No artboard draws
  any of it: the sport is built from ChoiceGroup and ChoiceCard as the
  kinds are, the columns from CheckboxList and Checkbox beside the column
  cards' Who can see it, and the page, the log sheet's body and the
  check-in's card from a form's own (Section, List, ListRow, Field,
  RepeatForm, the metric tiles). Routes and GPX or FIT import are P8.6:
  Routes, below.
  - **The sports**, in this order: Run, Ride, Swim, Walk, Hike, Row
    (`utils/workout.js#SPORTS`). Each sets a workout's words: its noun
    ("run", "runs"), its question ("Did you run today?"), its no ("No run
    today"), its template's name (Running, Cycling, Swimming, Walking,
    Hiking, Rowing) and whether a row reads a pace (a run, a swim, a walk,
    a hike, a row) or a speed (a ride). A sport another app wrote that this
    one doesn't know reads as a workout ("Did you work out today?", "No
    workout today", "2 workouts"), its pace per km or mi.
  - **New tracker.** What kind has a tenth kind after A form: A workout,
    "Runs, rides, swims", wearing the run glyph; A form's line is now
    "Lifts, meals". Choosing it asks the sport under the kinds, inside step
    1, so there are still four steps: Sport, the six as tiles in words, one
    row high, brought into view as they appear without moving focus. Next
    waits for one ("Pick a sport to continue"). A sport starts the
    tracker from its template: the template's name (Running), its default
    columns and its default metrics; choosing another sport swaps them,
    keeping a name that was typed. The done step reads "A workout · Run".
    The one page draws the sports under the kinds in What it tracks, and
    its other sections wait for one. The idea search leaves out the six
    workout templates and Bike maintenance (found through A workout and
    New area's Cycling), so a typed word finds what it found before.
  - **Details** is the form's: Name (the sport's template name as its
    example), the check-in question, the colour, then Columns: a checkbox
    for each known column the sport offers, in one fixed order (Distance,
    Moving time, Elevation gain, Average heart rate, Maximum heart rate,
    Cadence, Calories; a swim has no Cadence), each with the unit its owner
    reads beside it (km or mi, a swim's or a row's m or yd, bpm, spm, or
    rpm for a ride, kcal; none for Moving time, which is typed as a clock).
    The sport's defaults start ticked: a run Distance, Moving time,
    Elevation gain and Average heart rate; a ride those and Cadence; a swim
    and a walk Distance and Moving time; a hike Distance, Moving time and
    Elevation gain; a row Distance, Moving time and Average heart rate.
    The words are fixed: no renaming, no retyping, no columns of its own
    and no totals (a form stays for those). Each column that is on has a
    card of its own under the checklist with P8.3's Who can see it ("Who
    can see each column"). In New tracker, turning a column off takes the
    default metrics it breaks with it, and on again brings them back.
  - **Goal** is none by default. Reach starts on the week's distance in
    the owner's units (20 km or 12 mi for a run, a walk or a hike, 100 km
    or 60 mi for a ride, 5,000 m or yd for a swim, 20,000 m or yd for a
    row), and a count counts the sport's nouns ("10 runs"). A goal on
    Moving time is a time: Reach and Limit typed in hours and minutes (5
    hours a week, an hour a day at most, to start), a range in minutes (30
    to 60 min), stored in whole seconds; moving Goal on to a column read
    another way starts that column's own goal (back on Distance, the
    weekly distance). When and who is a form's.
  - **The made tracker** carries the sport's four metrics: "This week’s
    distance", "Pace this month" (a ride's "Speed this month"), "Longest
    run" and "Runs this week", in the sport's nouns. No goal.
  - **Settings.** Details carries Sport, a select after Name; a sport
    another app wrote stays offered as it is. Changing it changes the
    words, the figure a row reads (a pace or a speed), what a cadence not
    yet logged counts (spm or rpm), and the words of the default metrics
    the owner hasn't touched ("Longest run" becomes "Longest ride", "Pace
    this month" becomes "Speed this month"); a metric renamed, given a
    target or changed by hand stays as it is, and no stored figure
    changes. How you log it reads "How it's logged" "A workout" (the mode
    is fixed at create, whatever has been logged; the lock line follows
    once something has), then the same Columns checklist: a stored column
    turned off goes on Save, which asks first as a form's removal does
    ("Remove Cadence?", "What was logged in them stays in your entries, but
    it won't show anywhere." and the metrics that stop counting), and one
    turned back on before saving is its stored self again. Each column's
    Who can see it stays open, as P8.3 has it. In How you log it,
    Distance's and Elevation gain's cards take the owner's Unit, the
    sport's unit in each system (km or mi, a swim's or a row's m or yd, m
    or ft): a pin that reads only for its owner (D-25) and stays open once
    logged; the unit the sport reads on their system is no pin. New
    tracker starts on the owner's system and keeps its step a checklist.
    The cards' list is "Each column’s unit and who can see it". Metrics is
    the form's section.
  - **The page** is a form's page in the sport's words. The head reads the
    week: "This week", its distance ("27.5 km") and its count under it ("4
    runs."); before the first one "No runs yet.", and in a week with none
    "Last run Thursday." Under a weekly distance reach the head is the goal
    ("17.3" "of 40 km", a bar, "22.7 km to go this week." or "Goal reached
    this week."), and under a weekly streak the count against it ("2" "of
    3 runs", "1 run to go this week."). The tiles are its metrics less what
    the head says (one fact, one place): a new run's head says the week's
    distance and count, so its tiles are "Pace this month" and "Longest
    run". The month heading reads its distance and count ("63.2 km · 9
    runs"; "No runs yet" for a month with none). There is no Last session
    (History's first rows say it); Best reads Fastest, the best pace (a
    ride's best speed) with its day ("4:52 /km"), and Longest only when no
    tile shows it. History counts in the sport's nouns ("11 runs") and
    reads each row as one line: its distance, moving time and pace or
    speed ("10.2 km · 52:10 · 5:07 /km"; a swim "1,500 m · 28:00 · 1:52
    /100 m"; a ride "24.3 km · 1:00:00 · 24.3 km/h"), breaking only between
    its parts. The foot is "Log a run", with Same again ("Same again:
    Thursday’s run", toasting "Logged the same run again"). Someone else's
    workout reads "What it tracks" "Runs", with all its metrics as tiles
    (no head to yield to).
  - **The log sheet** is titled with the foot's words ("Log a run") over
    the head's week ("This week: 27.5 km"): the day, as every log, the
    form's repeat, then Distance (typed in the reader's unit: km or mi, a
    swim's or a row's m or yd), Moving time (one field, "h:mm:ss" as its
    placeholder, taking h:mm:ss, mm:ss or minutes: "1:02:05", "52:10",
    "52"), the other columns that are on, photos and the note, as a
    form's. A time that doesn't read says "Moving time needs
    h:mm:ss, mm:ss or minutes." once the field is left or Log is pressed,
    and pressing Log puts focus on it. The button is "Log the run" ("Save
    the run" on an edit), the toast "Logged a run" ("Saved the run"), and
    the repeat reads "Same as Thursday" ("Same as Thursday’s first run"
    for a session of several). P8.3's locks apply as on a form: a
    locked Moving time is a read-only field with its reason.
  - **The check-in card** asks the sport's question ("Did you run today?",
    "Did you swim on Thursday?" catching up), and its real no is the
    sport's ("No run today"). With a last session it is D2c: "Same as
    Thursday?" over its rows, each named by the sport ("Run", "Run 2") and
    read as one line ("10.2 km · 52:10 · 5:07 /km"), with "Log the same
    again" or "Change it first". The form puts Distance and Moving time
    first (Moving time one text field, taking what the log sheet's takes),
    the other columns under them, then "Add another run" and "Log the run"
    ("Log 2 runs"; Save in place of Log when changing an answer). One row
    draws no name over it: the question is its heading. A time that doesn't
    read stops the log with the log sheet's words ("Run 2: Moving time
    needs h:mm:ss, mm:ss or minutes." when there are several). Under
    several rows a phone says "Each run is saved on its own"; a weekly
    distance goal reads in the header ("This week: 17.3 of 40 km"); the
    answer reads its row's line, or its count ("2 runs").
  - **Elsewhere** a workout reads as a form does, in its sport's words:
    its Trackers row and Home's "27.5 km this week" ("17.3 of 40 km this
    week" under a weekly distance reach, "2 of 3 runs this week" under a
    weekly streak, "No runs yet"); its board tile the week's distance over
    the last day's rows, each as its line; So far today the distance logged
    ("10.2 km", else "Done"); A new week "0 of 40 km · last week 27.5";
    the week ledger "3 runs" and "Done, 2 runs"; the Friends strip's today
    the distance from a public column ("Pool swims 1,500 m"). The Friends
    card and Activity read a row from its public columns only
    ("10.2 km · 52:10 · 5:07 /km", a pace only when both inputs are
    public, else "A run"), and a profile's tile the week's public distance,
    else the count. The check-in summary's post line is "Ran 10.2 km in
    52:10" ("in 52:10" only when the moving time is public too; "Ran 15.2
    km across 2 runs" for several; the count, "2 runs", when the distance
    isn't public), and an auto-share posts no workout figure. A CSV's
    columns are a form's, the moving time in whole seconds under "moving
    (seconds)" and the distance in the exporter's units ("distance (km)", a
    swim's "distance (m)"). Start something together names a workout "A
    workout · km". Discover narrows to A workout, after A form (which no
    longer lists workouts), and a workout's tile reads "A workout" where a
    form's reads "A form".
  - **Units.** A swim's and a row's distance reads in metres or yards for
    every viewer, by their own system ("1,500 m", "1,640 yd"); the other
    sports in km or mi. This is the sport's, not a pin; an owner may pin
    Distance's unit in settings, and the pin reads only for them (D-25). A
    pace is per km or mi, a swim's per 100 m or 100 yd ("1:52 /100 m"), a
    row's per 500 m in both systems ("2:05 /500 m"); a ride reads a speed
    ("24.3 km/h", "15.1 mph"). A workout's distance drops trailing zeros
    ("10 km", "27.5 km") and its moving time prints unpadded ("52:10",
    "1:02:05").
  - **Everywhere else it is a form.** Challenges on it are on-device
    self-progress, joining with yours takes a workout of the challenge's
    sport (a run's challenge never counts a ride or a plain form; a
    workout still counts for a plain form's challenge), and a challenge
    made from one clones a workout (its mode, its sport and the sport's
    default metrics); a count of its rows reads in the sport's nouns
    ("Most runs", "Reach 12 runs", "of 12 runs"), never rows, from the
    rules step of Start something together on; a challenge on a workout's
    moving time reads and is typed as a time, as a time challenge does
    ("Reach 5h", "Most time", "Under 1h a day", standings as durations,
    totals in hours and minutes), its target typed in hours and stored in
    whole seconds; XP per active day.
    Duplicate and Track this too keep the mode and the sport. It is never
    connected (a form isn't). Heart rate has no default (D-35): its
    column's Who can see it starts on nothing, and Next waits for it.
  - **Templates** (P8.7). The six workout templates (`workout-run` to
    `workout-row`) are what the sport step starts from. New area lists two
    more templates after the persona ones: Running ("Distance, recovery and
    race day": Running, Resting heart rate, Sleep and Race training plan)
    and Cycling ("Rides, recovery and bike upkeep": Cycling, Resting heart
    rate, Sleep and Bike maintenance, a journal). First run never makes
    them, and its Athlete persona is unchanged.
- **Routes** (D-28 decisions 2 to 4, P8.6). A workout may
  keep where it went, as a line: off until its owner turns routes on, then
  Public (its ends cut off first) or A private space. The line is drawn with
  no map under it, and workouts come in from GPX and FIT files. No artboard
  draws any of it: the Routes choice is ChoiceGroup and ChoiceCard as Who
  can see it is, the line is `ui/charts/RouteLine` (through
  `screens/shared/RouteFigure`), and the import sheet is a ResponsiveSheet
  of a CheckboxList, as the log sheet is a sheet.
  - **The record.** A route is a simplified line, never the full track: an
    encoded polyline of at most 500 points (`route.js#storedRoute`). A
    public route is in the entry with `trimmed: 500`, the first and last
    500 m cut off before it is written, along the path and as the crow
    flies from the original start and end. No one fix stands for the door:
    the trim first drops bad fixes at either end (a stale position, a fix
    before the GPS locked, a 0,0 placeholder), reads the points in time
    order, then cuts until the line is 500 m as the crow flies from every
    point recorded in the first and last 10 points and 30 s, so in
    practice it cuts about 550 to 750 m, still at least 500 m. A track too
    short to keep anything (about 1 km or less, or a loop that never goes
    500 m from its start) keeps no route. A private route is whole and
    only in the row's part in the personal space (P8.3's `entryPart`),
    never in the entry. Every point, its time and its heart rate stay in
    memory while a file is read: never the outbox, the snapshot, a URL or
    a post. Only an import writes a route; the log sheet, the check-in's
    card and a manual log never carry one. A workout imported from a file
    answers that day's check-in card when the check-in is opened (D-19: an
    `auto` row, never a backfill; one import answers one check-in), so the
    card isn't asked again and the summary draws its route.
  - **Settings.** How you log it ends, after the column cards, with Routes:
    three cards, Off (the start), Public ("Routes are public for good once
    saved. The first and last 500 m are cut off before saving.", "0.3 mi"
    on imperial) and A private space ("Kept in your private space." and
    the not-encrypted sentence), the last only where spaces work. Not
    offered in New tracker, on a tracker that isn't a workout, or on a
    tracker in a space. Saving A private space makes the personal space
    first, as a private column does. A change applies to workouts written
    from then on, so it is never fixed once you log; once some are saved,
    moving off where they are says so in one line under the cards
    ("Routes already saved stay in the public record.", "Routes already
    saved stay in your private space."; nothing from Off). Routes kept in a
    private space on a device where spaces don't work keep A private space,
    marked unavailable, with "Private spaces aren’t available here, so no
    route is saved on this device." under the cards: never read as public.
  - **The page.** A workout with routes on draws its newest route under the
    head, 180px high, no heading of its own (RouteLine's large size),
    in the tracker's colour with a ring at the start and a dot at the end.
    While the private parts load and the tracker has an imported row, a
    block of the same box holds its place ("Loading the route"); where they
    can't be read here, nothing. History draws a small route under each
    row that has one, and an imported row reads "Imported" as a connected
    one reads "Automatic". The inspector draws none. A board tile draws its
    last day's newest row's route, when it has one, in place of the rows,
    on the tile's tint; its words stay the rows'. On a phone a half tile
    keeps its figure and draws no route, as it draws no rows. Someone
    else's workout draws no route, public or not (§10.31).
  - **Elsewhere, a public route only.** The Friends card draws the first
    routed item's public route after its notes, and Activity the same on
    its card; a private route is never drawn there, yours included. The
    check-in summary draws a workout answer's route small under its
    reading (yours, a private one too; an import that answered the card),
    and its post's OG card draws a
    coarse copy of the route when exactly one shared answer has a public
    one: a line in the tracker's colour at the foot of the card's tile,
    which then wears the tracker's tint, no map (`docs/OG.md` "The
    route"). No other post carries one; an entry's own link preview
    draws its public route the same way (Link previews, below).
  - **Import from a file.** A workout of yours that isn't archived has
    Import beside Edit in the head's back row (a workout in a space too:
    its figures, no route); never on someone else's. It opens a sheet,
    "Import runs" ("Import workouts" for a sport the app doesn't know),
    "GPX or FIT files, several at once.": Choose files (then Choose more
    files), "Reading 2 files" while they are read without freezing the
    page, then "2 runs found" ("3 workouts found" when one is another
    sport) over a checkbox per workout found, newest first, its day
    ("Sat 14", "Sat 14, 07:02" when two share it), its row's line ("10.2 km
    · 52:10 · 5:07 /km"; a workout of another sport reads its own pace or
    speed) and, when routes are on, its route small at the row's end. A row needs at most one note, and a row with one starts
    unchecked: "This is a ride." (a file's workout of another sport; "This
    isn’t a run." for one the app has no words for), "Already here." (this
    tracker holds it, by its key or the same start and distance, or a run
    logged by hand on the same day within 2 % of its distance), "Already in
    Cycling." (another tracker holds it: it can't be picked), or "Also in
    pauses.gpx." (the same workout, its start within 60 s and its distance
    within 2 %, listed above it from another file under another key: a GPX
    and its re-export, a GPX and a FIT of one run). A file that can't be
    read says so in a line naming it ("Couldn’t read morning.fit: it’s
    damaged or incomplete.", "…: it isn’t a GPX or FIT file.", "…: it holds
    no workouts.", and "Couldn’t read big-ride.gpx: it’s too big to read in
    this browser." where it can't be read off the page), and a workout that
    can't be imported too ("Couldn’t import a workout in plan.gpx: it has
    no start time."); the status announces these lines with what was
    found. One privacy sentence at most, by where routes go: Public's
    words, "Routes are kept in your private space." with the not-encrypted
    sentence, the unavailable line, or "Waiting for your private space."
    while it hasn't answered (Import waits); routes off say nothing. The
    foot is Cancel and "Import 3 runs", which writes the rows picked and
    closes with "Imported 3 runs" ("Nothing was imported. Try again." when
    nothing could be). Each workout keeps its own key, so importing it
    again rewrites the same row, never a second one, and keeps a note, a
    title or photos added since. A workout that started more than 48 hours
    before the import stays off the feeds, as connected history does.
  - **The companion app** (HealthKit, Health Connect) is planned, not
    built: `docs/design/companion-app.md`.
- **Pace toward a goal** (D-30, P9.2; not drawn). A reach goal that builds
  over time (a total in all, a count of entries, rows or matches, a latest
  reading) may have a date to reach it by and checkpoints on the way. A goal
  that starts again each day, week or month (a counter's reading is the
  day's), a streak, a range, a limit and a workout's moving time take
  neither. Built from Field (a date), Segmented, Stepper, FieldLabel,
  Button and IconButton in settings, and ProgressBar's `mark`, Section,
  List and ListRow on the page.
  - **Settings** (the Goal section, and New tracker's goal step). Under the
    goal's amount, a total in all or a count first asks what it
    **Counts**: Everything (every entry, as a total always has), This
    year, or From a date, with a **From** date (today at first, never
    after today): then only what is logged from that day counts, so "24
    books" can run again next year. **This year** (P9.4, D-30 §14) is a
    yearly goal with no date to pick: it counts from 1 January and is to
    reach by 31 December of the year it is picked in, and while it is
    picked neither From nor By when is shown (the card's own line says
    both, "12 films from 1 Jan to 31 Dec"). Leaving it for Everything or
    From a date puts back what the form held before it, so looking at it
    costs no date already typed and the arrow keys, which pass through
    it, change nothing on the way; a goal saved with exactly this year's
    two ends reads back as This year, and last year's as the dates it
    has. Books and Films start their Reach on it, at 12. Then **By when**
    (a date, optional; "That date has gone by." under one in the past),
    then **Checkpoints**: a card each with
    its figure (a Stepper in the goal's own unit, as the goal is typed),
    a Date and a Name (both optional; the name's placeholder suggests
    "Halfway", "Three quarters" or "The last stretch" by how far along it
    is), with Remove (with Undo); then Add a checkpoint, which starts
    halfway from where the goal stands now (the last checkpoint, the
    figure today or the start, whichever is furthest) to the goal, never
    at or past it, at most 12 ("That’s 12, the most a goal holds."). A
    checkpoint can be dated without By when: the pace then runs to the
    last dated one, so "10 books by March" works before the year's target
    has a date. A checkpoint at or past the goal says "Make it less than
    24 books." ("more than 75 kg" coming down), one dated after By when
    "Make it on or before 31 Dec.", one dated before the plan's start
    "Make it on or after 1 Jan.", and one not past a checkpoint dated
    before it "Make it more than 12 books, the checkpoint dated before
    it."; each stops Save ("Fix the marked checkpoint to save"). A save
    keeps them in order (smallest first, largest first coming down) and
    keeps their dates when By when is cleared. The goal's words end with
    when it runs: "24 books in all by 31 Dec", "12 films from 9 Oct to 7
    Jan" (counting from a date), "12 films since 9 Oct" (the Goal row,
    the spec line). Editing the goal keeps what the form doesn't show (a
    reach's "a day" or "a week" cadence, a reading's period) while its
    amount's shape is unchanged.
  - **The head.** A number tracker's head, which prints its goal's figure,
    keeps it; its label is "Since 9 Oct" for a goal counting from a date
    (else "So far"); with a date, the bar gains a mark where the pace line
    stands today, at the whole figure the words compare for a count
    (decorative: the note says it), and the note says the pace: "17 books
    to go, on pace for 31 Dec.", "17 books to go, 3 books behind the pace
    for 31 Dec." ("4.2 kg to lose, …" coming down), "3 books to go, past
    31 Dec." once the date has gone by short of it, and "Goal reached." as
    before. With checkpoints dated and no By when, the pace runs to the
    last one: "on pace for Halfway by 30 Jun".
  - **The page.** After the metric tiles and before the month, **Pace**
    (while the line runs to a date): At this rate, shown once a tenth of
    the plan has gone (at least 3 days and at most 14) and only where it
    agrees with the pace's words (on pace, the day the rate gets there,
    "24 books by 2 Dec"; behind, where it stands then, "20 books by 31
    Dec"; a count in whole numbers, never rounded up), To get there ("2.1
    books a month", "2.4 km a day": what is left over the days left, per
    day, week or month, whichever first reads 1 or more, else the lot, "2
    notes in 9 days", "4 books in 6 months" past two months, in weeks past
    three; a reading per week, per day in its last week; "3
    books today" on the last day) and, once met, Reached ("12 Oct").
    Once the date has gone by, or a total or a count is met before it,
    Pace's action is **Start again**, with what it would do beside it
    ("Started again, it would run from 1 Jan to 31 Dec 2027."): the same
    plan, its dates moved to start today, or the day after its date when
    that went by within the month (renewed on 3 Jan, "by 31 Dec" runs 1
    Jan to 31 Dec), a date a whole number of months from its start
    staying so, a checkpoint never moved past the date, a total or a
    count counting from the new start; it
    saves at once and toasts "Started again: 24 books from 1 Jan to 31
    Dec." with Undo. Then **Checkpoints**: a row each, its name (or its
    figure and date, "10 books by 30 Apr", with the figure under a name)
    and how it stands: "Reached 2 Apr" (the day the goal's figure first
    got there), the next one "3 books to go", a dated one whose day went
    by short of it "Missed by 2 books", the rest nothing. A missed
    checkpoint bends the line through where the goal stood on its day,
    so the pace from then on is judged from there (its own row says what
    it missed). Once none is still ahead (all reached or gone by) and the
    goal isn't met, Checkpoints' action is **Add** (Pace's is **Add a
    checkpoint** when the goal has none), which opens the Goal section
    with a new checkpoint added and focused. Where the head doesn't print
    the goal's figure (a journal, a form or a game, whose head is the
    week), the first of the two sections carries it as its meta ("7 of 24
    books"), and Pace says the pace as a line under its heading ("On pace
    for 31 Dec.", "3 books behind the pace for 31 Dec.", "3 books to go,
    past 31 Dec."); a metric tile printing the same figure is left out.
    The inspector draws both, compact, with their actions.
  - **Elsewhere, a few words** (the plan's pace in lower case, after the
    figure, never on its first day, when every plan is on pace, nor once
    met): Trackers' row ("15 of 24 books · on pace", "Last note today · 4
    notes behind the pace"), a board tile this week (after its summary,
    or as its note: "3 books to go, on pace"), Home's tracker rows, the
    check-in's card beside the tracker's name ("15 of 24 books, on
    pace", as it stood before the check-in's day) and the summary's row
    for an answer. Past the date: "past 31 Dec" after the goal's figure
    ("15 of 24 books"), "3 books to go, past 31 Dec" where the line prints
    none (a toggle's "Not done yet", a counter's day). Someone else's
    tracker and the public page show neither pace nor checkpoints.
  - **A checkpoint reached** toasts as a goal met does, once, on the
    change that reaches it: "Halfway reached · Books" (its name), else
    "Checkpoint reached · Books"; a log passing two
    says the furthest, one that meets the goal says only "Goal reached",
    and an edit to the goal (a checkpoint added below the figure, a lower
    target, Start again and its Undo) says nothing, nor celebrates the
    goal. Undone (the entry deleted), the toast goes. A goal shared to
    Bluesky as it is reached posts again only for a new start counting
    from it, never for a date or a checkpoint added.
  - **Challenges.** A challenge counting up to a target, while it runs,
    with you in it and counting: under your figure on its page, and after
    the gap on Home's card, "On pace, 462 km at this rate." ("On pace."
    when the rate so far would fall short; nothing until a tenth of its
    days have gone), or "Behind the pace, 13.3 km a day gets you there."
    (Home's card, which doesn't print the target: "… reaches 400 km."),
    in the challenge's own figures ("3 runs a week", "2h 30m a week"); on
    its last day what is left today ("On pace, 10 km today gets you
    there."); nothing before it starts, after it ends, once your figure
    reaches the target, or when it counts days, a streak, an average or
    a limit.
  - **Copies.** Duplicate and Track this too keep the date and the
    checkpoints and start the plan again from the day of the copy, as
    Start again does; a challenge's template never carries them.
- **Trends and Insights** (D-51, P26.1 to P26.5; not drawn: a mock-up of
  seven boards, §10.55). Three places say how it has been going: a
  tracker's own page, Insights for everything, and a challenge's page.
  Every figure is worked out on the device from records it already reads;
  nothing is stored, and nothing about it is sent anywhere. Built from
  `ui/charts`' SeriesChart, MonthHeat, WeekdayBars, SparkPair, WeekGrid and
  LinesChart with Section, Card, Segmented, Select, HBar and Standings; the
  models are `utils/trend.js`, `utils/insights.js` and
  `utils/challengeLines.js` (pure; `check-insights`).
  - **What a trend counts** (`trend.js#trendBasis`). What adds up is bars
    and a total: a counter, an amount whose goal is a total or a limit, a
    yes or no (the days done), time (its seconds), a journal's entries, a
    form's rows, a game's matches. Readings are a line and an average: a
    rating, and an amount with no such goal (a weight). A form reads what
    its goal reads, a workout its distance, else its rows. A project has
    steps, not days: no trend.
  - **Trends**, a section under a tracker's head and its metric tiles,
    once two days hold something. Up to three figures for the range ("The
    last 3 months 163.4 km", "Average week 18.2 km", "Days logged 23"; over
    4 weeks the third is the change, "The 4 weeks before 10.7 km less", and
    a reading says "3.3 average" and "About the same"). The range is a
    Segmented, 4 weeks (a bar a day), 3 months (a week), 1 year and All (a
    month), each offered only once it shows more than the one before;
    totals open on 3 months, readings on 4 weeks. On a phone it is a full
    row under the figures; from 1000px it sits beside the heading. Then the
    chart, 200px tall, with a y axis of round steps and the dates under it,
    and one dashed line named at its right end: "Goal 20 km" where the
    goal's period is the chart's bucket, "Limit 3", or "Average" for
    readings. Never two axes. A bucket from before the tracker's first
    entry draws nothing, never a zero bar, and a day with no reading is a
    gap in the line.
  - **The picked bar.** The chart is one control: the pointer picks the
    column under it, a touch drags across, and the arrow keys move it
    (Home and End to the ends). It rests on the newest bar with something
    in it, so no value is behind a hover. Under the chart a line on the
    tracker's tint says it: the figure, the bucket and how it stood
    ("14.1 km · Week of 12 Oct · 5.9 km to go"; "Goal met", "5.9 km short
    of the goal", "Within the limit", "2 over the limit", else what made
    it, "3 runs"), and on your own tracker a day's note under it.
  - **The way on** (your own tracker): **Keep on a board**, which makes
    the trend a chart on one of your boards (the one step here that
    writes; with several boards a sheet asks which, with none it makes a
    board called Charts; never for a tracker in a space, whose chart would
    name it in a public record).
  - **The month** under it is shaded by how much each day held, where the
    tracker has amounts: four steps from faint to the tracker's colour
    against its own busy day (five for a rating, by its own steps), the
    day's number over its block, never on it. The heading's total gives
    way to the day under the pointer, a tap or the keys ("Sun 11 Oct · 7.8
    km"), and a legend names the ends ("Less" and "More"; "Lower" and
    "Higher" for readings; a rating's own end words). A yes or no keeps its
    ticked month, as does the inspector.
  - **By day of the week**: seven bars, Monday first, each with its figure
    over it, the day or two that lead in the tracker's colour, and one line
    under them ("Most on Sundays · km, the last 3 months"; "Highest on
    Tuesdays and Saturdays · average, the last 4 weeks"). Drawn once four
    days in the range hold something.
  - **Someone else's tracker** has the same three, read from what they made
    public: a column kept in their private space is never read (the trend
    counts rows instead), and a value kept off their profile is left out.
    No notes, no ways on. Signed out too. A read that failed says so with
    Try again, as its metric tiles do, and is never drawn as an empty
    chart.
  - **Private columns on your own device.** A trend that reads a private
    column waits for the private parts (a loading block), and where they
    can't be read on this device it charts what it can.
  - **Insights** is Trackers' third view, List · Board · Insights, at
    `/trackers/insights` (`?scope=`, `?period=`, `?at=`). Its
    tools: **Show**, a Select of Everything, each area and each check-in
    that holds a tracker, and Just you (the trackers in your private
    space, where there are any); the period, **Week | Month | Year**, with
    arrows to the one before and back, never past now. The header's search
    narrows the trackers listed.
  - **Three figures** for the period: **Days you logged** ("18 of 18",
    "Every day so far.", or the days missed by name; a day only an app
    logged isn't one), **Goals on pace** ("4 of 5", "Run is behind."; only
    for the period now, since a goal's standing is today's) and
    **Check-ins done** ("35 of 35", "A 24-day streak, your longest."; each
    check-in counted from its first day). A figure with nothing behind it
    is left out.
  - **What changed**: a row a tracker, the biggest change first. Its name
    (with the lock for one in a private space, the eye-slash for one off
    your profile), its figure for the period, and how that stands against
    the period before up to the same day: "6.8 km less than by 18 Sep",
    "0.4 lower than by 18 Sep", "About the same", "New this month",
    "Nothing so far, 12.4 km by 18 Sep". Between them two running lines on
    one scale, the period before in grey and this one in the tracker's
    colour, ending in a dot; the key over the list names them ("October",
    "September, to the 18th"). A row opens its tracker. A period gone by is
    whole, against the whole one before.
  - **Your week**: trackers down, Monday to Sunday across, each square
    shaded by how often that weekday held something over the last 12 weeks
    (or since the first entry), each row in its own colour, with "Rarely"
    and "Always" under it on a neutral ramp. One sentence once there are
    three weeks to go by: "Fridays are your fullest day. Wednesdays are the
    thinnest.", or "Your days are about even across the week." A day is
    named only where some row shades the two differently, so the sentence
    never says more than the grid shows.
  - **The foot** says who sees it: "Only you see this page. It is worked
    out on this device from what you’ve logged, and none of it is saved or
    sent anywhere." With private trackers in what is shown it adds
    "private trackers included" and the not-encrypted sentence.
  - **Empty and loading.** With no trackers, Trackers' own empty card. With
    trackers and nothing logged: "Nothing to show yet", "Insights fill in
    as you log: what changed since last month, and how your week goes." A
    tracker whose private parts are still
    loading is a row that waits, and is left out of the figures until it
    is read. A failed load says so with Try again (rule 9).
  - **The ways in.** The switch on Trackers; Home's This week card
    ("Insights", on this week); an area's More ("See insights", on that
    area); Search and commands, where a search for it answers "Insights"
    under Go to; the old `/insights` address.
  - **A challenge: How it’s going**, above the standings, once it has
    started. Everyone's running total since its first day across the whole
    window, so a challenge under way stops part of the way across: yours
    in the challenge's colour and thicker, the others in grey (emphasis,
    never a colour a person), and for a target the even pace to it as a
    dashed line ("Pace to 100 km"). A key names them ("You", "Everyone
    else", or the one other by name; "Everyone" signed out) and what the
    axis counts ("km"). The day under the pointer, a drag or the keys is
    read out under the chart, highest first as the dots sit: "Today, 18
    Oct", each name and figure, and "Pace 58.1 by the end of today".
    Drawn for a total and for a streak in days (D-67: each person's longest
    so far, "Longest streak, in days"); an average, a limit, a range and a
    project have no running total and draw none. One won on weeks or months
    is a grid in place of the chart: a row a person, a square a week ("1",
    "2") or a month ("Oct"), full where it counts, lighter for part of one,
    an outline for one still to come, and "A full square is a week that
    counts. This one runs to Sunday." Once it has ended the section reads
    How it went.
  - **Whose lines.** Yours is worked out here from your tracker. A public
    challenge reads the others' days from the index, you and the seven
    leaders ("The lines are yours and the leaders’. 4 more people are in
    the standings."); a circle's come from its members' repos, for
    members only, and only totals. Where the others couldn't be read the
    chart draws yours and says "Couldn’t load everyone else’s lines." with
    Try again ("Everyone else’s lines need a connection." offline), or
    names who is missing ("No line for Rowan: their entries couldn’t be
    read."). Never a flat line for someone whose days weren't read.
  - **Against the pace.** For a target that sums, each standings row says
    where it stands under its figure: "3.5 km ahead", "7.2 km behind", "On
    pace", "Reached", and once it is over "8 km short". While it runs a
    total is held to where the pace stood when today began, the rule the
    head's own line uses, so the two never disagree.
  - **Together**, on a circle's challenge, under the chart: what
    the totals come to ("**103 km** between you, since 20 Sept"), who
    logged on each day this week (a row a member; a day still to come is
    an outline) and one sentence ("Everyone logged on Monday.", "No day
    this week has everyone on it yet."). Days don't add up to anything, so
    one won on them has the week alone, under This week; once it is over
    there is no week. The group's lock line, with the not-encrypted
    sentence, is the standings' own.
- **Books and films** (D-31, P10.1 to P10.3; not drawn). Two kinds that
  keep their records in another app: Books in Bookhive (`buzz.bookhive.book`),
  Films in Popfeed (its diary, `…feed.log` and `…feed.review`, and its
  Watched Movies and Movie Watchlist lists). Each is a connected number
  tracker whose connection is fixed (`utils/library.js#libraryConnection`):
  Books counts a book on the day it was finished, Films a film on the day it
  was watched, so its goal, streaks, metrics, challenges and XP are any
  connected tracker's. No artboard draws them: the page, the sheets and the
  rows are built from the primitives as a workout's are.
  - **New tracker.** What kind lists Books ("Kept in Bookhive") and Films
    ("Kept in Popfeed") after A game, each a ChoiceCard with its glyph (the
    book, the film strip). Details asks the name, the colour and "Count the
    books you’ve already finished" ("From your Bookhive shelf, each on the
    day you finished it."; Films' "Count the films already in your diary"),
    on at the start, then the one privacy sentence, "Books you add are
    saved to your Bookhive shelf, where anyone can see them." (Films' "Films
    you log are saved to your Popfeed diary, …"). No prompt (no check-in
    asks for a book), and Who can see it offers Public and Off your
    profile, never A private space: the records are public in their app
    whatever this tracker says.
  - **The page.** The head with no goal reads the year: "This year", "5",
    "books", "1 this month." ("Nothing finished yet.", "None finished this
    month."; Films' "watched"); a goal's head is a number tracker's. On
    your own Books page, once the shelf is read, the head also shows the
    books in progress (P10.4): the figure stays the books finished ("0",
    "of 24 books"), the bar carries what is read of the others as a
    lighter stretch after its fill (ProgressBar's `partial`; a book 35%
    read is 0.35 of a book, one with no place adds nothing, never past
    the goal), and the note adds "1 in progress, 35% read." for one book
    with a place, else "1 in progress." or "3 in progress.", with no goal
    too ("Nothing finished yet. 1 in progress, 35% read."). The
    foot is "Add a book" or "Log a film". Under it, read from the app's
    records each time the page opens (never the outbox or the snapshot):
    Books' shelf, Reading now (each row with "Page 120 of 272" or "35%
    read" and a bar, or "Started 15 Oct"), Want to read, Finished ("Finished 7 Oct · 3½ stars"),
    Didn’t finish, then any other shelf as On your shelf, each heading with
    its count but Reading now; Films' Want to watch, then the diary by month
    ("16 Oct · Reviewed", "Seen before", the year and the director), its
    stars at the row's end, three months and "Show earlier months". A list
    shows six rows, then "Show all 12". Every row is a cover (a book's,
    from Bookhive's record; a film draws its glyph on the tint: Wikidata has
    no posters) and opens its sheet. While it reads, skeleton rows; when it
    can't, "Your Bookhive shelf didn’t load" with Try again (rule 9), and
    offline "You’re offline" over "Your shelf loads once you’re back
    online.", which it does by itself. Empty: "Nothing on
    your shelf yet" ("Nothing in your diary yet"). On desktop the shelf
    takes the history's place in the rail, and About reads "Kept in ·
    Bookhive". Month and week sections, History and Last session are left
    out: the shelf is the history.
  - **Challenges.** A Books or Films tracker starts a challenge as well as
    joining one (so does any tracker that fills itself in): Start something
    together lists it under One of my trackers, where it is kept as its line
    ("Kept in Bookhive"), and the challenge's own button keeps its words
    ("Add a book", never "Add a book: Books"). Whoever joins with a new
    tracker gets one that fills itself in the same way (D-57, §10.64).
  - **Adding a book.** "Add a book" opens a sheet, a SearchField ("Find a
    book", "Title, author or ISBN") over Bookhive's own catalogue, results
    as rows (the cover, "Susanna Clarke · 2020 · 272 pages", and "On your
    shelf · Reading" for one you have). A book is the sheet's head (its
    cover, title and authors) over: Shelf (chip radios Reading, Want to
    read, Finished, Didn’t finish), Started and Finished (date fields,
    today at most, each shown by the shelf; moving a book to Finished fills
    Finished with today), while reading "Keep your place by" (chip radios
    Percent and Page, P10.4: Percent is a Stepper, "Percent read", 0 to
    100 in steps of 5, a typed figure kept as typed; Page is On page and
    Pages; a new book and one with no page open by Percent, one with a
    page by Page, and going to Percent with none fills it from the page),
    Your stars
    (StarRating, with Clear), Review, "I own a copy", "Open in Bookhive",
    and the privacy sentence. The foot is Back and "Add to your shelf"; an
    open book's is Remove (asking "Remove Piranesi from your shelf?", "It
    goes from Bookhive too, with its stars and review.", Keep it, Remove)
    and Save. A book already on your shelf opens as yours, never a second
    record. Toasts: "Piranesi is on your shelf.", "Saved.", "Removed from
    your shelf." What stops a save is one line above the foot ("Choose a
    shelf for it.", "The page is past the last one, 272.", "The percent is
    a whole number from 0 to 100.", "It finishes before it starts."). A
    percent is saved as Bookhive's own `percent`; the book's pages stay,
    and its page number goes only when its place moves from Page to
    Percent.
  - **Logging a film.** "Log a film" opens the search ("Find a film", "A
    film’s title") over Wikidata's films with a TMDB id, rows "2016 · Denis
    Villeneuve" with "In your diary" or "On your watchlist". A film's form:
    Watched or Want to watch (a new one only), the day (Today, Yesterday,
    Pick a day: "The day you watched it"), Your stars, Review, "It has
    spoilers" once a review is typed, "I’d seen it before", and "Take it
    off your watchlist" (on) for one you had queued. The foot: Back and
    "Log it" or "Add to your watchlist"; a diary entry's Delete ("Delete
    Arrival from your diary?") and Save. A film already queued, opened from
    Want to watch, reads "It’s on your watchlist." with "Take it off your
    watchlist". A review needs stars ("Give it stars to keep a review:
    Popfeed keeps a review with its stars."). Toasts: "Arrival is in your
    diary.", "… is on your watchlist.", "… is off your watchlist.", "Deleted
    from your diary."
  - **Access.** The first write to Bookhive or Popfeed needs the account's
    say-so: the line "Saving to Bookhive needs your account’s say-so once."
    and the primary button "Let Ethogram save to Bookhive" (only a session from before D-33; the step-up,
    `useWriteAccess`). Offline, the foot is disabled with "You’re offline.
    Saving to Bookhive needs a connection." A save is one network write
    (or a few, in order, the records it made undone if a later one
    fails), never queued, and the count follows from the records just read.
  - **Elsewhere.** Trackers' row reads "5 books this year" with Add (Films'
    Log), opening the sheet; Home's row the same; the board's tile "5",
    "books this year", "1 this month", no chart, whatever week it shows.
    Settings has no Check-ins section and From another app's place holds
    "Kept in · Bookhive", "Counts · Books you finish", and Count the books
    you’ve already finished while it hasn't been done. The kind, the app
    and what it counts never change.
- **Coffee** (D-82, P56; not drawn, §10.94). A third kind that keeps its
  records in another app, by everything above: brews, beans and gear in Arabica
  (`social.arabica.alpha.*`). What differs:
  - **New tracker.** "Coffee", "Kept in Arabica", after Films, its glyph the
    cup. Details asks the name, the colour and "Count the brews you’ve already
    logged", over "Brews, beans and gear you add are saved to Arabica, where
    anyone can see them."
  - **The page** is a count's that fills itself in: the head by the day ("Today",
    "1", "brew", "8 brews this week."), Trends, the month and the weekdays. Its
    foot is "Log a brew". **Your brews** takes the history's place (the rail from
    1000px): newest first, each row the beans as its title, "V60 · 15 g to 250 g
    · 3:30", "Today, 7:40 AM" and its stars, six and then "Show all 38".
    **Beans**, with "Add a bag": the open bags, last brewed first, each "Onyx ·
    Ethiopia · Light" and "Roasted 12 days ago · 8 brews", then a folded
    "Finished bags". **Gear**, at the foot once there is some: the brewers, then
    the grinders, most used first, "Pour-over · 31 brews". Empty: "No brews yet",
    "Log one with its beans, and the next starts from it."
  - **Logging a brew.** One sheet: Beans (a select of the open bags, and "Add a
    bag…", which opens its name and roaster under it), Brewer (the same, with its
    kind), Recipe where there are any, Coffee and Water (or Yield for an
    espresso) with the ratio under them ("Ratio 1:16.7"), Brew time and Water
    temperature, Grinder and Grind setting, More details (Bloom water and time,
    Filter and the pours; or Pressure and Pre-infusion; its meta "50 g bloom · 3
    pours" while it is folded), Your stars, Tasting notes, the day and the Time of
    day. It opens on the last brew's setup. Bare digits in a time are seconds, and
    from a minute up the hint says what they read as ("That’s 3:30"). The foot is
    "Log it", or Delete and Save on one of yours.
  - **A bag** (from Beans, or "Add a bag"): Name, Roaster, Roast, Roasted on,
    Origin, Process, Variety, Your stars, Your notes and Link, over them "This bag
    is finished" on one you have. **A brewer or a grinder**: Name, a brewer's Kind,
    Notes. One that
    brews use says so in place of Delete: "11 brews use it, so it can’t be
    deleted. Mark the bag finished instead."
  - **Access.** Every account is asked once (D-82.7), at the first save and before
    the form: "Saving to Arabica needs your account’s say-so once. You’ll go to
    your account’s own page, then come back here.", Not now and "Let Ethogram save
    to Arabica".
  - **Elsewhere.** A row, a tile and Home read as any count's ("1 brew", the
    week's bars), never "automatic", with Log. In the sheet behind the plus it
    keeps its place once one is logged, as a count does.
- **Ideas** (D-60, P34; first run's chips are D0a, the rest not drawn). The
  catalogue is `constants/onboardingPresets.js`: 169 ideas in 24 groups, each
  a whole tracker (its kind, unit, question, emoji and goal).
  - **A goal for the year.** An idea whose goal is "so much a year" is made
    as a total to reach by 31 December, planned from today (§6 "Pace toward
    a goal"): the year's figure times the share of the year left, as a round
    figure in the maker's own unit; the whole figure on 1 January; in
    December, the whole figure by the end of next year. Nothing on screen
    says "a year" once it is made: the tracker says its own target and date.
  - **First run's chips.** Fifteen, each one of the catalogue's. A chip is
    its emoji, its name and, under the name, what it is in a few words: the
    year's rate ("500 km a year", "24 a year"), a daily or weekly rate ("8 a
    day", "3 a week", "every day"), a scale ("1 to 5"), a range ("7 to 9
    hrs"), a unit ("kg"), or "counts itself" for one that reads another
    app's records. A journal has no second line. One the account already
    tracks says "tracking" there and can't be pressed.
  - **More ideas.** A heading, then the groups as a row of chips (a radio
    group: one open, none to begin with), each with its emoji and, once any
    of its ideas are picked, how many ("Fitness 2", spoken "Fitness, 2
    picked"). On a phone the row scrolls sideways under the scroll edges
    (§5); from 1000px it wraps. The open group's ideas are chips under it,
    whole, in the catalogue's order. A chip that is also one of the fifteen
    is the same chip: picked in either, it is picked in both.
  - **First run's last step.** Under each pick's name, what will be made
    today: its kind and its goal, "A workout · 250 km in all by 31 Dec",
    "Kept in Bookhive · 12 books from 1 Jul to 31 Dec", "Notes".
  - **New tracker's first step.** Once a kind is picked, its ideas are
    listed under the kinds, headed "Ideas for a count" ("Ideas that log
    themselves" for From another app): five rows, each the idea's emoji,
    name and goal, then the text button "Show 6 more". Pressing one fills
    the draft and goes on to Details, as a searched idea does. A workout,
    Books, Films and Coffee list none. The search's rows say the kind too ("A
    count · 8 times a day").
  - **New area.** A template's checklist opens with its first few ticked
    (the group's `starter`), and any you already have; the rest are there to
    tick.
- **From your other apps** (D-45, P20.1 to P20.3; not drawn). An account's
  repo holds every app's records, so first run and New tracker look at what
  is already there and offer trackers that count it. The rules are
  `utils/appSuggestions.js` (pure, `check-app-suggestions`); the read is
  `trackerStore#readOtherApps` behind `hooks/useAppSuggestions.js`.
  - **What is offered** (`APP_SUGGESTIONS`, in this order): Songs played
    (teal.fm's plays, `fm.teal.feed.play` or the older
    `fm.teal.alpha.feed.play`, or Rocksky's scrobbles; one row for the
    three), Books and Films (D-31's trackers), Coffee (D-82's, over Arabica's
    brews), Episodes watched (Popfeed's
    logs of a TV episode), Links saved (Semble's cards that are a link),
    Articles published (`site.standard.document`), then New artists and New
    albums (D-45 §11, web only: the same plays as Songs played, counting
    the artists' names, `artists.artistName` in a teal.fm play and `artist`
    in a Rocksky scrobble, and the album's, `releaseName` and `album`). Each
    is a number tracker with a name, an emoji, a colour and a unit of its
    own: the others count records, those two "How many new ones", a
    name on the first day it shows up. Their row's figure is the different
    names played in the window, "12 played in the last 7 days · teal.fm".
  - **By the dates inside the records**, a play's `playedTime`, a book's
    `finishedAt`, never by a collection being there or by when a record was
    written. The figure reads over the first window holding anything (plays
    7 days then 30; brews, episodes and links 30 then 90; articles 90 then a year;
    books and films a year), and one with nothing in its last window isn't
    offered. One a live tracker already counts isn't offered either: the
    same collections counted the same way, so Songs played and New artists
    don't stand for each other.
  - **First run's first step.** A section headed "From your other apps" (an
    h2), one line under it, "Each counts itself, from records already in
    your account.", then a checkbox group of wide choice cards: the emoji on
    its colour's tint, the name, and what was found, "154 in the last 7
    days · teal.fm", "4 finished in the last year · Bookhive" ("300+ in the
    last 7 days · teal.fm" when the read stopped inside the window). None
    is ticked for you. Three rows, then the text button "Show 2 more"; a
    ticked row is never folded away. It sits above the ideas when it arrives
    before anything is picked or typed, and under the typed field when
    picking has begun, and never moves after that. While the read is out,
    when it fails and offline the step is as it was: no placeholder and no
    line about it. More ideas leaves out an idea a suggestion names ("Songs
    played").
  - **First run's last step.** A suggestion is listed under Who can see each
    one like any pick (A private space too, but for Books and Films), and no
    check-in asks about it. Under that list one
    line says how far back the picked ones start: "Books starts with
    everything already there, Songs played and Links saved with your last 30
    days." ("Songs played starts with your last 30 days."). When nothing
    picked can be asked about, the step's sentence is "Songs played stays on
    Trackers, with nothing for a check-in to ask." ("Songs played and Books
    stay on Trackers, …", "All four stay on Trackers, …" past three), and
    the button is Done.
  - **How far back.** Finish makes the tracker, then brings in its past
    quietly: Books and Films everything (D-31), the others the last 30 days
    (`trackerStore#importPastFrom`). Each past day is an entry marked
    `backfill`. The tracker's From another app then reads "The days before ·
    From 1 Dec", where it reads "Not brought in" or "Brought in 31 Dec" for
    the others, and Bring in past history is still offered. Made offline, it
    is counted from today once the device is back.
  - **New tracker.** From another app's details open with the same rows as a
    radio group named "From your other apps", above Where it counts from,
    with "Show 2 more". A press fills in the source, its condition, and the
    name, unit and emoji where nothing was typed or picked (or where the
    last row pressed filled them in); Books and Films turn the draft into
    that kind. Its past is the form's own choice, Bring in past history, off
    as for any source. Nothing is drawn when there is nothing to suggest.
- **Records that name you** (D-69, P43; not drawn). Where it counts from, in
  From another app, is two groups, each under a small heading.
  - **From other people**: Bluesky followers ("Each person who follows you"),
    Bluesky mentions ("Each post that mentions you"), then the text button See
    what else names you, which lists the other kinds of record that do, the
    most first, each by its collection with how many there are. Under the
    group: "Each time you open the app it asks Microcosm, a public index, which
    records name you." and, once one is picked, what taking such a record back
    does: "Someone who unfollows you comes off the day they followed."
  - **From your own account**: the sources as before, and the other
    collections in your account.
  - **What it counts.** Followers have no choice to make: each is a person. The
    others are each record, or each new person. None has conditions, a field or
    a date to pick.
  - Picking one names an untouched tracker ("New followers") and fills its unit
    ("followers"). In its settings the source reads Bluesky followers, never
    with As or Reads. A page, a check-in's setup and a challenge say "your
    Bluesky followers", and "records that name you" for one we can't name.
  - **The ideas** New followers (a goal for the year, 100) and Mentions are in
    Online, and under From another app in New tracker.
- **Which publications** (D-79, P53; not drawn, §10.91). For standard.site's and
  Leaflet's articles, From another app has one more question between What it
  counts and Conditions and dates: two choice cards, **Every publication** ("One
  you start later counts too.") and **Only the ones I pick**.
  - The second opens, in its own card, a list of checkboxes: each publication's
    name, and under it how many articles are in it and its web address ("9
    records · notes.example.com", "No records yet · …"). The most written in is
    first. An article with no publication is under its web address. One nobody can
    name reads "Unnamed publication" with its key.
  - On a phone the list is on the page's white inside the grey card; from 1000px
    it is the grey one in the white card.
  - Two rows of skeleton while it is read, "Couldn’t read your publications." with
    Try again, "Your publications can’t be listed while you’re offline.", or
    "There are no publications in your account yet." Saving with none ticked says
    "Pick a publication" under the list, and as what stops Next or Save.
  - Going back to Every publication and then to the other brings the ticks back.
  - With a pick, the conditions' empty line is "No conditions: every record in the
    publications you picked counts.", and a preview that finds none says "None are
    in the publications you picked."
  - A connected tracker's settings have a row, **Only in**, with the names ("Field
    notes, The allotment"), or how many until every name is known ("2
    publications"). Every publication has no row.
- **Friends.** It opens on the view you last pressed, and on All where that is
  Following and nobody you follow has logged anything for three days, or you
  follow nobody (D-65, §10.76). One line over the feed then says why:
  "Nothing new in Following, so this is everyone." or "You don’t follow
  anyone yet, so this is everyone." (on a page with no one else's check-ins it
  isn't said). The button at the top right is Invite, in
  words, and opens Invite friends (D-78, "Invites" below). The Invite card is
  in the rail on desktop and under the groups strip on a phone.
  Pull down on a phone to read the feed again. A check-in of
  your own that you delete, or take off your profile, from its card's More
  leaves the feed at once, whatever the index still answers, and its card
  closes up where that was its only entry (§3.5, §10.59); each says so in a
  toast with Undo, which brings it back. Discover lists
  other people's public trackers, searchable and narrowed by kind, each a
  Track this too away. A tile leads with the tracker's emoji and name, then
  what kind of tracker it is in D7's words ("An amount", "A form", "Notes")
  and nothing more: no goal, no description, no figure of its owner's, no
  note quoted (§10.46). Whose it is and Track this too are at the foot. A
  press on the tile opens its sheet (a dialog on desktop): the tracker's
  description, its kind, its goal and how it is set up, the way to its
  owner's profile, and Track this too (§10.46). A tile on a profile's
  Trackers opens the same sheet, without the way to the profile it is on.
  **What a friend logged** (D-62, §10.72; no artboard): a press on a chip of a
  friend's card, on its note or on its route opens that log as a sheet (a
  dialog on desktop) over the feed it was pressed in. Its title is the
  tracker's name beside its emoji; the line under it says who and when ("Mira
  Okafor · Evening check-in · 20:12"). First what was logged: the figure,
  large ("8.4 km", "Done" for a yes), then what was written, a line for each
  log where there are several ("19:40 · 25m · Songs"), and the route. Then
  About this tracker: its description, This week where the week adds up, its
  kind, its goal and how it is set up in the words of Discover's sheet, Open
  the tracker, and the line that says what a copy takes. Then Replies, with
  the like beside the heading and the field at its foot; they are the card's
  own, so where the card holds more than this tracker the heading reads
  Replies to this check-in. Track this too stays in the sheet's foot, and reads
  Tracking it once you have a copy. Your own has no About and nothing to copy:
  its foot is the way to your tracker ("Open Water"). On a check-in's own page
  the sheet leaves the replies to the page. Signed out it only reads.
  **Sharing a link** (D-44, P19.7, §10.98; no artboard). A menu behind three
  dots begins with Share wherever the tracker or the log has a page of its own
  that shows a card: a friend's card and yours, a tracker's page, a history row,
  a journal entry, today's sessions, and a tile on a profile or in Discover.
  "Share this tracker", "Share this check-in", and Share alone in a row's menu
  beside Edit and Delete; where the device has no share sheet it copies, and
  reads "Copy link". A card of several logs reads "Share a link" and opens a
  sheet of them to pick from. The sheet of what a friend logged has the same as
  a round button before Track this too. What is off a profile or in a space has
  no Share. Signed out there is none: the address is the link.
  DD5's "You follow them on Bluesky" (D-56, §10.63) lists the people you
  follow on Bluesky who are here and whom you don't follow here yet, out of
  your whole list: on desktop the rail card, three of them with what they
  track and Follow, See all once there are more, and Follow all at its
  foot; on a phone one row over the Following feed, the card's title over
  the first two by name and how many more ("Priya Nair, Tomas Kral and 2
  more"), which opens the sheet. The sheet lists them all (100 at most, then
  "And 23 more."), says what Follow all does that its label can't ("Follow
  all follows everyone you follow on Bluesky who is here, and the rest as
  they join. A change there shows here too.") and ends with Follow all.
  Follow all is the setting of §10.38 as a button: pressed it reads
  Following all, and a toast says what it did. In a Following feed with
  nobody in it, and under the line that says All stands in for it, when none
  of them is here, one line says so ("None of the 42
  accounts you follow on Bluesky are here yet.") beside Follow them as they
  join. All of it hides while there is nothing to say (the AppView dark or
  unable to say who is here, your lists unread, nobody left to follow).
- **Someone who isn't here yet** (D-56, §10.63; not drawn). A profile of an
  account whose own host lists nothing of this app's in its repo, and of
  whom nothing was found anywhere else, keeps its head (the face, name,
  handle and bio, Follow, Share, More) without the level, the streak or the
  counts, and in place of the tabs says it once: "Greta isn’t on Ethogram
  yet", "Follow them now, and their check-ins show in Following once they
  start.", and Invite them, which opens Invite friends. Signed out it
  says "What they track in public shows here once they start." and has no
  button. A host that didn't answer says nothing, and the page is as it is
  for anyone.
- **Groups and challenges.** On desktop (D12 draws the phone) the rail puts
  Start something together above Starting soon, so Starting soon arriving
  never moves the primary; Starting soon hides while the AppView has none.
  A challenge paints with its own colour, else its template's, else the
  tracker you count it with (`utils/groups.js#challengeColor`). Gaps name
  ranks ("4.4 km to 2nd", "6.3 km ahead of 2nd", "Level with 1st"); one
  won on days counts days, weeks or months ("3 weeks", "1 week to 1st",
  §10.79). Once it has ended the board is Final standings and says who won
  ("Won", "Won, tied", "Reached it" for a target), your own line says it too
  ("You won."), a gap reads "4 days behind 1st", and Do it again is the
  foot's main button for whoever was in it or made it and can start one
  there. Home's rail
  card for a public board the AppView answered empty says "Standings come
  online soon." until a read this session proves the AppView live, then the
  challenge page's "Nobody else has logged anything for it yet." A
  challenge's More holds edit (each field locked with its reason once it
  starts or someone else joins) and delete for its owner, leave (one joined
  with a copy offers "Also delete my copy (12 entries)", off by default),
  and Report on someone else's. On desktop its head is a rounded card and
  the board sits beside a rail card for the tracker you count it with.
  Start something together is three steps, and its kinds, what it is raced
  on and Count it with are §10.64; New group or circle is one page, and a
  circle left half made offers Finish it. A new circle made from Start
  something together says what is missing under its name, and Create goes on
  with that circle before it makes the challenge. The page lists Groups and
  then Circles, a section each (D-84, §10.99).
- **You** is your profile, as others see it (D-63, §10.73), drawn with
  D15's head, tabs, tiles and cards. There is no back row: a Settings button
  and the bell (Notifications, with its dot) sit at the right, level with the
  top of your picture. Under the head, where a follow would be, Edit profile
  and Share. The badge you wear ends the name's line of text: it follows the
  name's last word and wraps with it, so it never has a line to itself
  (§10.49), and a supporter's mark (§6 "Free limits and Support the app")
  follows it in the same run, held to it. The level is yours whole, private
  spaces included; the streak is there only when you show it (D-10), since
  this is what others see. Three tabs:
  - **Trackers**: your public trackers as a profile's tiles (this week's
    figure), newest first, each opening its page. Under them one line says
    what isn't there: "Not shown here: 2 off your profile and 1 in a private
    space."
  - **Check-ins**: your public check-ins as Friends draws them, newest first,
    with their likes and replies, and delete or Take it off your profile in
    More. They are there at once and offline; Show older brings 40 more.
  - **Badges**: D16's level card and the badges you have earned, both opening
    Achievements, then The badge you wear.
  The Support card (D-47) ends the page, under every tab.
- **Settings** is every settings row under headings: When you’re asked,
  Sharing, Appearance and keys, Your account, Support, About. Every row is
  one line: its title and its value, nothing under them (§10.49). The rows
  beyond D16's are §10.15, Post to Bluesky as you log, Bluesky app (D-72), Vibrate on a tap (on a
  touch device that can), Bluesky follows and blocks (§10.38), Agent access,
  Replay first run, that the app is in beta (§7) and the version.
- **Edit profile** uses first run's words: Picture, Choose a picture (and
  Banner, Choose a banner), About you, and offline "You're offline. A picture
  needs a connection to save. The rest saves now and syncs later." (first
  run's line leaves out "You're offline.").
- **Notifications.** Newest first, grouped by day; each line names the person
  ("Sam Lee replied") and opens what it is about. One not seen yet says
  "New" before its time and wears an ink dot on its picture's corner, the
  bell's dot, so the new ones are found without reading each line (§10.66).
  A moment after the page opens everything is marked seen; read state is
  per device. Its way back
  goes to the page it was opened from and names it: "Home" from Home's bell,
  "You" or "Settings" from their rows (§10.51).
- **Achievements** puts its one privacy sentence before the badge choice:
  "The badge you wear is public. It shows beside your name wherever your
  level does." Your level counts everything you log, at once; where some of it
  is kept in a private space a line under the XP says so ("What you keep in
  private spaces counts here, but not in the level other people see."), and
  one over the leaderboard ("What you keep in private spaces doesn't count
  here."). Under the XP rows one line says what a day earns ("The first
  tracker you log in a day earns 20 XP, and the next three 10, 6 and 4."),
  and a row past its cap says so ("The first 5 of 10 trackers × 20 XP",
  "2 of 5 checkpoints × 25 XP"). Where a month held more goals, checkpoints
  and finished projects than earn, a line gives that rule too ("Goals,
  checkpoints and finished projects earn for one a month on each tracker, and
  3 a month in all."); otherwise it isn't there. A
  streak badge is for the longest streak there has been, on a
  tracker or a check-in, so one that ends takes nothing back. **Badges come in
  families** (7, 30, 100 and 365 days straight): the choice offers the furthest
  earned of each and the one worn, "11 of 38 earned" counts them all, and Still
  to earn lists only the next of each, the nearest first, with how far along it
  is where that is a count ("24 of 30"; a streak's is the one going now) and a
  bar under each of those (under the first alone until 2027-01-01, §10.66). A level-up is a toast, never a modal ("Level 7 · Committed",
  with See it opening Achievements). The leaderboard sits under You, reached
  from Achievements.
- **What a check-in earned** is one line on its summary, under the streak: "36
  XP" and "140 to level 8". It is the difference its answers made, so a later
  check-in that day can earn less, and one that earned nothing has no line. No
  other log says what it earned.
- **The composer.** The budget reads "275 left" ("167 left, mentions
  included"); mentions are removable; then the link card, Copy link with Open
  in another app beside it (Which Bluesky app, below), and
  Post. Posted, it toasts "Shared to Bluesky" with View. A tracker's first
  auto-share opens it as a preview, and only posting it is consent: Not now,
  Esc, the scrim and the close button skip that one post. A later one that
  finds no connection goes once there is one, the same day; one Bluesky
  refuses toasts "Couldn’t share Run to Bluesky." Every shared link
  is public, a permalink or your profile, never the Board, and a post about a
  tracker off your profile says it is public on Bluesky anyway.
- **Which Bluesky app** (D-72, §10.84; not drawn; every word is
  `utils/bskyApps.js`'s). What opens on Bluesky opens in the app picked in
  Settings, or asks.
  - **With none picked** ("Ask each time", until one is), a profile's More says
    Open on Bluesky, the composer Open in another app, and each, with View on a
    post just made, opens the list: a sheet titled Open in, with whose profile it
    is ("@mira.test") or "The post you just made" under it, or Write it in ("Your
    words go too, and you post it there."). A row is an app, its mark on a tile
    and its name, a link that opens in a new tab and closes the sheet. At its
    right, for a profile or a post, a button that copies that app's link ("Deer
    link copied"), and the sheet stays. Under the rows, signed in, a checkbox:
    Always use the one I pick, "You can change it in Settings."
  - **With one picked** the same controls name it ("Open in Anisota") and go
    there at once; no list shows.
  - **The setting** is a row in Settings' Sharing, after Post to Bluesky as you
    log: "Bluesky app · Ask each time". Its sheet is Ask each time and the apps
    with their marks, and a choice applies at once.
  - **From the composer** the words go along, then the people mentioned, then
    the link unless the words have it; the composer closes, since they are over
    there now. Offline, with nothing written, and in the preview of a tracker's
    first post as you log, it isn't offered.
  - **Signed out** the list always opens, with no checkbox.
- **Report and block.** The report sheet's privacy sentence sits in its
  head, which never scrolls. A lapsed sign-in turns Send into Sign in and
  keeps the draft. Beside every Block: "You won't see each other's check-ins,
  likes or replies here. They aren't told, but blocks are public records, as
  on Bluesky." Block has Undo.
- **Moderators** (D-66, §10.78; `docs/MODERATION.md` §4). For an account
  the server lists as a moderator, and nobody else:
  - **The menus.** Every More menu that carries Report gains the
    moderator's items under it: on a check-in, a reply, a note, a tracker or
    a challenge, "Hide for everyone" (on a card of several, one per entry:
    "Hide Run 8.4 km for everyone"), then "Keep Mira Okafor off feeds"; on a
    person, "Keep off feeds" and "Stop showing this account" (named on a
    menu that isn't their page). What stands offers its undo in the same
    place: "Show again", "Put back in feeds", "Show this account again". The
    menu's name says so: "More: report, block or moderate Mira Okafor".
  - **A hide happens at once**, with a toast, "Hidden for everyone." and
    Undo, and the item leaves the list it was in. **The two account actions
    ask first**, in a sheet: "Keep Mira Okafor off feeds?", "Their
    check-ins, trackers and challenges leave All, Following, Discover,
    Starting soon and the leaderboard. Their profile and links to it still
    open. They aren’t told."; "Stop showing Mira Okafor?", "Nothing of theirs
    is shown to anyone else here, and their pages say they aren’t available.
    They can still use the app. They aren’t told." Each then toasts with Undo.
    A press the server says was done already (another moderator, another
    tab) toasts what stands with no Undo; a limit asked for where a stop
    stands says "Mira Okafor is already not shown to anyone."
  - **The Moderation page**, from a Moderation row on
    Admin (D-71; its value "4 reports" or "No reports"). A
    segmented control: **Reports** (with how many wait, the row's own
    figure: "Reports 4"), **Hidden**, **Log**.
    Reports lists the open ones grouped by what they are about, newest
    first: "Check-in by Tomas Kral", a line of the record and the reasons
    ("Run: Deal of the week · Spam"), "2 reports". A row opens a sheet: each
    report's reason and day, who sent it and what they wrote, then Open it
    (or Open their profile), the actions a menu would offer, and Dismiss. A
    report about a record that can't be hidden (one in a space) offers the
    account's two actions, Open their profile and Dismiss.
    Hidden lists what stands, accounts then records, each with its undo.
    Log lists every moderator's actions: "Hidden: tracker by Mira Okafor",
    who did it and the day, "undone" when it was. One note under each view:
    "Only moderators see this page. Nobody is told they were reported,
    hidden or kept off feeds." Empty: "No open reports", "Nothing is hidden",
    "Nothing yet". A failed read says "The reports didn’t load" with Try
    again, never "No open reports" (rule 9).
  - **A page that was taken down** says so to everyone else, in the page's
    own place: "This tracker isn’t available", "It was hidden by a
    moderator." (a check-in, a challenge the same; a profile: "This profile
    isn’t available", "This account was hidden by a moderator.", under "An
    account" with no name, face or handle). A moderator sees the same page
    with the button that undoes it. A profile only kept off feeds is whole,
    with one line for moderators, "Kept off feeds".
  - **A challenge you joined that was taken down** keeps a row in Groups and
    challenges, with nothing of the challenge in it: "A challenge that isn’t
    shown", "It was hidden by a moderator. Open it to take it off your
    list." Its page adds "Remove it from your list" ("It’s off your list."
    with Undo). Home's card, the check-in summary and Friends' strip leave
    it out.
  - **The person isn't told**: no notification, and nothing on their own
    pages, which read their own records from their own host.
- **Admin** (D-71, §10.83; every word is `utils/usage.js`'s). One row in
  Settings, after Updates, for a moderator or an admin and nobody else, its value
  the reports waiting where they are a moderator. It opens a page in the 680px
  column: first a row for each part this account may open (Moderation with its
  reports, Groups we host, People with full access), then, for an admin:
  - **Usage**, with Day | Week | Month beside the heading (a full row under it
    on a phone; `?by=` on the address). A board of eight tiles, two across on a
    phone and four on desktop, each a board tile as a tracker's is: its emoji and
    name, this period's figure, the one before under it ("1,110 last week"), its
    bars. The colours are the six labels, and no two alike touch. The whole tile
    opens the measure's page.
  - **Most logs this week**: five people, "9 trackers" under the name and "41
    logs" at the end, each opening their profile; Show n more.
  - Two quiet lines: everything there is so far ("In all, 412 people · 2,086
    trackers · 31,240 logs"), and what isn't counted with whose midnight a day
    starts at.
  - **A measure's page** is a tracker's page: the head in its colour with what it
    counts, this period's figure and the one before, then Trends, whose range is
    Day, Week or Month. Three figures (the total since counting began or over the
    range, the average of the periods that are over, the highest); people are
    never added up, since the same person is in two days of one week. Back says
    Admin.
  - A period from before something was counted has no bar and says "Not counted
    then", never 0. While it loads, blocks the tiles' size; a read that failed
    says so with Try again; a server whose database is behind says what it needs;
    anyone else is told the page is for the app's admins.
- **Invites.** Share your link (Copy your link where there is no share
  sheet) and Post the invite on Bluesky. The count comes from the AppView,
  never a made-up figure; the ladder shows only rewards that exist (D-23).
  One privacy sentence: who joined through your link is public.
- **Invites** (D-78, §10.90; not drawn).
  - **Invite friends, the sheet**, is every invite, wherever it is asked for.
    Under what bringing friends earns (the places on the way to the next step,
    and the line beside them) it asks What to: **Just the app**, then your
    challenges that haven't ended, then your Atmosphere Groups, four of them and
    then the rest, a line each ("Challenge · 12 days left", "Group · Anyone can
    join"). Under it the card that link shows, the picture itself, "The card
    your link shows". The foot is Post on Bluesky and Share link (Copy link
    where there is no share sheet; with one, Copy the link is under the
    card). Opened from a challenge or a group, that one is picked. Nothing in a
    private space is ever listed, and a challenge that counts only the people
    its maker names is there only when it was opened from it, and says so.
  - **What it earns**, only where the server offers it: "Bring 3 friends and
    you’re a supporter for 3 months. Bring 10 and it’s a year.", then "2 more
    and you’re a supporter for 3 months.", with a place for each friend on the
    way: a ticked face for one who counts, a plain face for one who has joined
    and doesn't yet, a dashed place for one still to come. To someone who is a
    supporter another way it says the time is "kept for when your support
    ends".
  - **The Invite card**, on Friends and You: "Invite friends" and that line, the
    places under it (on You, "Only you see this.", since the rest of the page is
    what others see). One button, which opens the sheet. It goes once there is
    nothing more to earn; the buttons stay.
  - **Also**: the sidebar's Invite friends, a quiet 44px link over Support the
    app, and on a phone the one behind the plus (D-76); a public challenge's Share and "Send a
    link instead" in its Invite people; a group's page, Invite with a link,
    where it lets anyone in or takes requests; the step after making a public
    challenge; and "Bring a friend along", a row under a check-in's summary on
    the days its streak reaches 3, 7, 14, 30, 60, 100, 200 or 365.
  - **As it moves**, a toast: "A friend you invited counts now. 2 more and
    you’re a supporter for 3 months.", and "You’ve brought 3 friends. You’re a
    supporter for 3 months."
  - **The page**, `/settings/invites`: Your link (Invite friends, Copy your
    link), Free months as a supporter (what you have, "You’re a supporter until
    2 April 2027, for bringing 3 friends.", the way to the next step, and who
    counts, in one sentence), who joined (the count from the AppView, never a
    made-up figure, and each of them by name: "Counts", "Not yet: 3 days of
    logging", "Was already here"), then Badges and XP, which has only rewards
    that exist (D-23). One privacy sentence: who joined through your link is
    public. Settings' row says "1 of 3 friends" once one counts.
  - **Being invited.** An invite opens what it is to: the landing, the challenge
    or the group. Until you answer it, one line says who asked, with their face:
    "Mira Okafor invited you to a challenge", on the landing, over the way in on
    a public page and on the sign-in. Somebody is named only once their account
    was found; until then, "You’re invited to Ethogram".
  - **First run's first question**, before the ideas, for a new account that came
    by one: "Did Mira Okafor invite you?", their face and handle, "They’ll get
    the credit for bringing you here.", Also follow them (ticked), and that
    the answer is public. No thanks goes on, and so does Yes, they did. It waits
    five seconds at most to learn who it is from, and then can be passed. Someone
    who skipped first run is asked once more, as a sheet, in their first two
    weeks.
- **Landing** (a board since P7.5, the owner's pick of five directions:
  more shown, less said). The page is one board of the sample week's real
  tiles, the headline its first cell: a tile on the check-in ink
  (`--checkin`, `data-surface="dark"`) holding the h1, a second line under
  it in the display face on `--checkin-dim` ("You own the data. Other apps
  can use it too.", `utils/landingFeatures.js#HERO_SUB_LINES`, 2026-12-31,
  the owner's pick of three: two sentences, each one piece, so the line is
  one on desktop and breaks between them on a phone, never inside one), the
  way in on desktop
  (Create an account on the queue chip's fill, Sign in white) and "Sign in
  with Bluesky, or any Atmosphere account." On desktop the board is
  four across at DD3's 14px, rows at least a large tile tall (164px): the
  headline two by two at the top left with Run, Water, Stretch and Mood
  beside it, Reading and Kitchen reno under it, the challenge's standings two
  by two beside those (its gap line at the card's foot), then Weight and
  Garden log; it fits a 1280 by 800 window. On a phone it is two across: the
  headline the whole width, six tiles (Run and Mood wide, as on the
  board), then the challenge. Each tile is a different way of keeping
  track, so "Track anything" is shown, not explained; nothing on it opens.
  Six of the tiles take a press (2026-12-31; `utils/landingPlay.js`,
  `hooks/useLandingPlay.js`). The sample is its Sunday evening with
  tonight's check-in still to come, so a press answers tonight, and each is
  an entry run through the board's own tile model again, so what moves is
  what the app would draw: Run logs the run its dashed bar waits for (the
  5.9 km that reach the week's goal) and the challenge's standings rank it
  ("Now 2nd. 4.8 km to 1st."); Water adds a glass, up to the day's goal;
  Stretch ticks today's box; Mood rates today Good, then Great, then not
  at all; Kitchen reno ticks its next step; and Reading's clock is running
  when the page opens ("Running · 12:00" in place of its note, counting
  each second, the week's time with it), a press stopping it and logging
  the session ("1h 25m today"), another starting it again. Every press
  comes back to where it began, so there is no reset: Run and Stretch are
  on or off, Water, Mood and Kitchen reno go round. Weight and Garden log
  take none (this morning's weight is in, and a note is words). The whole
  tile is the control (Tile's `onSelect`; Water's "+" is a drawing, not a
  second control), named from the tile's own words and what the press does
  ("Water. Add 1", "Water. Back to 5 glasses", "Mood. Rate today Good",
  "Kitchen reno. Tick Splashback", "Reading. Stop the clock"); Run and
  Stretch keep one name and say on or off (`aria-pressed`: "Run, 5.9 km
  logged today", "Stretch done today"). A polite status line says what a
  press changed ("Water, 6 of 8 glasses today.", "Logged 19m of Reading.
  Reading, 4h 50m this week."), and the running clock is a `timer` read as
  "Running for 12 minutes", silent as it counts. A pressed tile dips by 2%
  (`--dur-quick`; not under reduced motion) and a changed figure is a
  Tick, as on the board. Nothing is written anywhere, signed out there is
  nowhere to write it, and a reload forgets it.
  A "Sample" line under the board says whose week it is and that a press
  saves nothing ("Someone’s week, on a Sunday evening. Press a tile to try
  it: nothing is saved."; a visually hidden "A sample week" heads the
  tiles). Three sections follow the board (recut 2026-12-31, the owner's
  ask: what sits under the board quieter, and more of what the app does
  shown).
  The first is **What else it does** (`screens/landing/Features.jsx`; its
  words and samples are `utils/landingFeatures.js`, held by
  `check-welcome`): three cards, each a title, one sentence and a sample of
  three rows drawn as the app draws a row (a tracker's emoji on its
  colour's tint, a name, a reading; a person or a group an Avatar), then
  four shorter items with no card. **Trackers that log themselves**
  ("Connect a tracker to another Atmosphere app and it counts what you do
  there, from Bluesky posts to any other app’s records in your account."):
  Posts, New artists and Writing, each with a chip saying where it counts
  from in From another app's own words ("Bluesky posts", "teal.fm plays",
  and for an app the form has no name for, its collection,
  `site.standard.document`, as the form shows one). **Challenges** ("Set a
  goal, invite friends, and everyone counts toward it with a tracker of
  their own."): three challenges, each a figure and a rank ("7 of 12 books
  · 2nd of 5"). **Groups**, tagged Beta ("A group keeps its name, members
  and roles in every app that supports Atmosphere Groups."): a group ("24
  members · Open to join", `GROUP_COPY`'s words) and two of its members
  with their roles. The shorter items are Check-ins, Books, films and
  coffee, Workouts and routes, and Agent access, a sentence or two each; reminders
  are not among them while production has no scheduler to send one. Every
  sample is made up, each is a list named "Sample: …", and nothing in the
  section is a link or a control. On a phone the cards stack and a row's
  chip sits under its words; from 1000px the first card takes the whole
  row above the other two and the items sit two across; from 1160px the
  three cards share a row, the first two columns wide, with the four items
  across under them.
  The second is How your data works and the third (the owner's ask,
  2026-12-31) is Coming soon to iPhone and iPad, both in one shape
  (`screens/landing/WordRows.jsx`): from 1000px the h2 and its lede on the
  left and, beside them, one panel of three rows parted by hairlines (an
  icon on a sunken tile, the word, its sentence); on a phone the h2, the
  lede, then the rows on the page itself, no card around them. Their words
  did not change in the recut.
  **Coming soon to iPhone and iPad** reads: "An app for iPhone and iPad is
  on its way to the App Store. It uses the same account and the same
  trackers, and adds a few things a website can't do.", then **Apple
  Health** ("Fill a tracker in
  from Apple Health, or save what you log to it. It's off until you turn it
  on, and figures from Health stay on your device unless you copy them into
  your account."), **Shortcuts and Siri** ("Log a value, mark a habit done
  or start a timer from Shortcuts, Siri or Spotlight.") and **Widgets**
  ("Your next check-in and today's progress on the Home Screen, controls in
  Control Center, and a Live Activity while a timer runs."). Nothing in it
  is a link while the app isn't on the App Store, and a row says only what
  the app does. The landing's header keeps its quieter
  pair; on a phone Create an account and Sign in share the foot in equal
  halves from 360px and stack below it. The private space adds "Spaces are
  new, so you may not be able to make one yet.", since a signed-out page
  can't know whether the visitor's host serves them. A shared link, its
  query included, survives the landing, sign-in and first run, and first run
  ends on it.
- **Sign in and accounts** (P9.1, anisota's pattern; not drawn). The sign-in
  is steps in one frame (`screens/auth/SignIn.jsx`, each step's h1 takes the
  focus, the steps slide as first run's do), with Back to the step before:
  - **Welcome back**, when this device has signed in before: "On this
    device", each saved account as a row (its face, name, "@handle · here
    yesterday"), a press signing back in (at its host; straight in when it is
    still signed in here), Edit to forget one (Forget, a filled button beside
    its handle alone, after signing it out;
    a clock running only on this device asks a second press), and "Use
    another account".
  - **Sign in**: the handle (Bluesky's suggestions under it), then Continue,
    which looks the account up before going anywhere: its public profile,
    its PDS and the authorization server the PDS names
    (`services/identityService.js`, `utils/signInIdentity.js`). A handle no
    account has is said under the field ("No account has the handle @…");
    a lookup that failed says "Couldn’t look up @… just now." with Continue
    anyway, straight to the host. A host's address (`https://…`) skips the
    lookup.
  - **Is this you?**: the account's face, name and handle on a card,
    "Continue at bsky.social" (the host's name on the button, an arrow after
    it; "Opening bsky.social" while it goes), "You sign in on bsky.social’s
    own page, then come straight back.", and "Not you?" back to the field.
    An account already signed in here reads Continue and switches without
    leaving. It signs in by the DID, since a saved handle can be stale.
  Create an account stays under every step but Is this you?, and the privacy
  note only under the field. The **Accounts** sheet (`screens/accounts/`,
  `app/overlays.js#openAccounts`), from the Accounts row in Settings
  ("2 signed in" once there is more than one), lists the account you're in
  (a tick), the others signed in on this device, each a press away (the page
  reloads as it, on Home), and under "Signed out" the rest, each signing back
  in at its host. Add an account is the same lookup and Is this you?
  ("Switch to @…" for one signed in here, "You’re signed in as @… now." for
  the one you're in). Edit signs another one out ("Sign out", its snapshot
  and check-in times going as a sign-out's do) or forgets a signed-out one;
  the account you're in signs out from Settings' Sign out, whose question
  adds "You’ll carry on as @…" when another is signed in here. Leaving an
  account with changes it couldn't send asks first ("Switch to @…?", "One
  change hasn’t synced yet. It stays on this device and syncs when you’re
  back as @…", Stay or Switch); they stay in this device's outbox, keyed to
  that account. One the browser wouldn't store can't stay, and the question
  says so, here, at Sign out and where a page has to be reloaded ("One change
  hasn’t synced yet. This device can’t keep it, and signing back in won’t
  bring it back."; "coming back as @…", "reloading"). So does a trip to
  another site and back (signing in again, access to another app's records,
  Stripe): "Leave the app?", the same words with "coming back", Stay or Leave.
  Closing or reloading the tab with one is asked by the browser itself.
  Offline, signing in says "You’re offline. Signing in needs a connection."
  The list (`tracker-accounts`) keeps only public fields: the
  DID, handle, name and avatar, and when the account was last used here.

- **Delete account** (D-32; the binding contract, with every word, is
  `docs/design/account-deletion.md`). The last row of Your account in
  Settings, never on You. The page has two parts: *Delete my [App name] data*
  (what goes, with counts; what stays; Download your data; Delete my data) and
  *Delete my whole account* (what that is, and Open bsky.social, the host's own
  page in a new tab). One confirmation says the count and names the groups that
  go for everyone in them. Then the app is held: no places, no other screen,
  `FocusLayout` with a bar that fills, a line for what it is doing or what
  stopped it, Stop and Accounts. It ends on "Your data is deleted", or "Most of
  your data is deleted" with each thing that is left. Closed half way, it asks
  "Go on deleting?" at the next launch. In Accounts such an account reads
  "Deleting isn’t finished", and forgetting an account now says what would be
  lost and takes a second press. No colour marks any of it as a danger: the
  words do.

- **Terms and privacy** (D-40; not drawn; every word is `utils/terms.js`'s).
  The step every account passes once for each version of the terms, drawn by
  the gate (`data-app="terms"`) at every address but the legal pages. The
  sign-in pages' column: the mark, the h1 "Terms and privacy" ("Updated terms
  and privacy" for someone who accepted an earlier version, with the date),
  the handle, one sentence linking Terms of use and Privacy policy, the
  public-records sentence as a privacy note, then a small line saying what
  the press means ("By choosing Agree and continue, you agree to both, and
  confirm you’re 18 or older.") over the one primary button, Agree and
  continue. Sign out is the way out, last and apart. No box has to be ticked
  to agree. Where the backend keeps addresses (D-41) one sentence says so and
  what the address is for; where it holds one for this account there is also
  one checkbox, off to begin with: "Also email me the newsletter: tips and
  news about Ethogram". A link opens the page in the public layout with no
  way in, and Back returns to the step with the choice as it was. An acceptance that isn't kept says so in the alert box (ink, never
  red) and stays. Offline, or with a backend that keeps no acceptances, the
  step never comes up.

- **Email** (D-41; not drawn; the sheets' words are `utils/youSettings.js`'s).
  Two rows in Settings' Your account, after Notifications, only where the
  server holds an address for the account: "Email newsletter" and "Email
  notifications", each reading On or Off, each off until chosen. Each opens a
  choice sheet whose description names the address and where to change it
  ("Sent to alex@example.com, the address your account host shares with us.
  Change it with your account host."), then On and Off with one line each
  (the newsletter: "tips and what’s new in the app, now and then"; off still
  says we may write about the account). A choice applies at once and goes
  back with a toast when it isn’t saved. The address is read each time
  Settings opens and held in memory. With no address kept there are no rows.
  There is no field to type an address in: it is the account's, from its
  host.

- **The plus** (D-76, P50; not drawn; every word is `utils/addSheet.js`'s).
  The button in the middle of a phone's tab bar is named "Log or start
  something" and opens one sheet, over whatever page has the bar.
  - **Log something** is the sheet's title, over your trackers as tiles, four
    to a row: a 60px square in the tracker's tint (20px corners) with its
    emoji at 28px, and its name under it in two lines at most. The whole
    column is the target. Projects, archived trackers, ones another app fills
    in and ones past the free limit aren't there.
  - **A press does what the tracker's button does in a row**, and the tile's
    corner says so where it happens at once, on a 24px mark: "+1" for a count
    (its own step), a ring for a yes or no, play for a clock. Filled, in ink,
    it says the thing is going or done: stop for the running clock, a check
    for one logged today that a press only opens. No mark: it opens the log
    sheet, a book's or a film's, or a game's page.
  - **Logged by the press**: the sheet closes, and a toast says what was
    logged with Undo, 8 seconds: "Stretch done", "Added 1 to Water, 6 glasses
    today". Only the last one can be undone from a toast: a glass after a
    glass takes the first toast's place.
  - **The order** is your check-ins', then the order you made them; what is
    done for today goes last, except a count or a clock. It holds while the
    sheet is up. Seven tiles, then **More** (three dots on `--fill`, named
    "More trackers, or another day"), which opens the log sheet on its list.
  - **Start something** is a section under them, a word to a button: **Tracker**
    across the whole row, its plus beside it, then one row of Challenge, Group
    (Circle where no group can be started; only where spaces work for the
    account), Invite and Feedback, each at 13px under its mark. All are 60px high
    on `--fill`. A screen reader hears the whole name ("New tracker", "New group or
    circle", "Invite friends", "Send feedback").
    Invite opens the Invite sheet (D-78), Feedback the feedback
    board's form (D-61, §10.101). With no tracker to log, it is the sheet's title and all it has.
  - **Closing comes first**: what a press opens comes over the page, never
    over this sheet.
  - **While the app loads** the plus is there and quiet (`--fill-on`, its plus
    in `--dim`), so nothing moves when it wakes.

- **Free limits and Support the app** (D-43, D-47; not drawn; a limit's words
  are `utils/limits.js`'s, the card's and the sheet's
  `utils/supportPitch.js`'s, with the numbers and the prices the server
  sends). Away from You and Settings nothing is said while there is room. The
  sentence comes where the limit is met, always with Support the app beside
  it (secondary, never the page's primary), and no colour, lock or badge
  marks it.
  - **Little room left** (3 or fewer): New tracker's first step says "You can
    add 2 more trackers without supporting the app."
  - **No room:** New tracker is its title, "You can keep 10 active trackers
    without supporting the app. Archive one to make room." and the button, in
    place of the kinds. Duplicate, Unarchive and Track this too say the
    same in a toast, and your own challenge's sheet beside its choice of a
    new tracker. First run and New area say how many were picked and
    how many there is room for, and don't go on.
  - **A tracker past the limit** is read only, as an archived one: its row and
    tile say "read only", its foot has Support the app in place of the log
    button, with why over it ("Read only. You can keep 10 active trackers
    without supporting the app, the oldest first. Archive older ones to use
    this one."). Its figures, history, settings and More stay. No check-in
    asks about it, and a connected one stops counting. Every tile says it: a
    phone's half tile, which draws no meta, says "Read only" under its
    figure (it said nothing until 2027-01-01).
  - **Trackers says why once**, over the trackers of either view, while any
    are past the limit: "3 trackers are read only. You can keep 10 active
    trackers without supporting the app, the oldest first. Archive older
    ones to use them." with Support the app (`limits.js#pastLimitWords`;
    beside the words from 1000px). Not while searching, and not on a custom
    board, which says its own.
  - **A custom board past the limit** reads "View only." with the same button,
    and has no Add, Arrange or Edit. New board's sheet says there is no room in
    place of the form.
  - **The Support card** (D-47) is how someone who isn't a supporter gets to
    the sheet: a card in the level card's shape, at the foot of You and
    first on Settings. Its top row
    is the heart on an ink disc, "Support the app" in the display face, the
    lower price ("$5 a month", "From $5 a month" when a year costs less a
    month) and a chevron; under it, where trackers are limited, a slot for
    each free tracker, the ones in use filled with that tracker's emoji on
    its colour's tint and the rest dashed (a bar past 24), then one line:
    "10 of 12 active trackers · 0 of 2 custom boards", past a limit "13
    active trackers, 3 read only", with no limits "Paid for by the people who
    use it, not by ads.", and in the 30 days after support ends "From
    20 January the limits apply again." The whole card is one button. It is
    drawn once the account's status is known (from the server, or from what
    this device kept), so it never flashes for a supporter.
  - **The sidebar's link** (desktop): "Support the app" with the heart, a
    quiet 44px link over the account, on every page, for the same people as
    the card. A phone has no such link: the tab bar keeps its four places.
  - **A supporter** has neither. Their way in is the Support the app row in
    Settings' Support group ("Supporter"), which opens the sheet's thanks and
    Manage.
  - **The supporter badge** (D-47) is a mark, not a word: a seal with a
    heart cut out of it, in ink, after a supporter's name wherever it is
    printed (feed cards, replies, the leaderboard, You's head, a profile's
    head), 16px in a line of text and 22px beside a head's name. It is a
    button named "Supporter" (a pointer resting on it reads the word), and a
    press opens a sheet titled Supporter: the mark, large, beside "Priya
    Nair supports Ethogram." and the Support sheet's first words, then
    Support the app for someone signed in who isn't a supporter, where
    support is set up. To a supporter it reads "…, as you do." with Done; on
    your own badge "You support Ethogram. Thank you." with Your support,
    which opens the Support sheet; signed out, Done alone. Where the name
    sits inside a link (a leaderboard row) the mark is not a button.
  - **The Support sheet** (D-47) opens on how the app is paid for, for
    everyone: "Ethogram is paid for by the people who use it, not by ads or
    by selling your data." Never "No ads" up front or among what support
    gives, which reads as something support buys. Then one sunken card in
    two parts. **Free**: the same slots and line as the card. **With
    support**: what support gives as ticked lines ("As many active trackers
    and custom boards as you like", only where something is limited; "Start up
    to 5 groups, with no wait", only where this app starts groups, §10.85; "A
    supporter badge beside your name"), and under them a row across the
    card with your own picture, your name with the badge after it and your
    handle, as a feed card prints you (decoration: the line over it says it).
    **The plans are the sheet's foot**, in view however short the screen is
    while the card over them scrolls: a button for each plan, naming what
    pressing it costs. "Support for $5 a month" is the ink primary; under
    it, in the secondary fill, "Support for $50 a year" with what a year
    saves as its second line ("2 months free" where it is whole months, else
    "Save 14%"); then one centred line ("Stop any time in Settings.", with
    "Tax may be added at checkout." unless every price holds its tax). A
    press goes straight to Stripe's Checkout: that button is busy and the
    other waits. The plans are never a list to pick from over one button: on
    a phone the second plan sat under the fold, over a button naming the
    first, and wasn't seen (the owner, 2027-01-01). There is no Not now: the
    X closes it. An amount wears its currency's plain symbol ("$5", never
    "US$5"), in the reader's own digits and order, with cents only where
    there are some. Where a price couldn't be read its button names the plan
    ("Support monthly", "Support yearly") and the line reads "Checkout shows
    the price before you pay, and you can stop any time." Patreon, where it
    is set up beside Stripe, is a text link under the card ("Or support on
    Patreon"); alone, it is the button. Where friends can earn it (D-78) a text
    link under the card says "Or bring 3 friends for 3 months free", and opens
    Invite friends. For 30 days after support ends the
    sheet gives the day the limits apply from, over the card. Offline the
    buttons are off and a line says why.
  - **Someone who doesn't pay** (D-55) has what a supporter has, and nothing
    thanks them for paying. The sheet says how they came by it ("Everything a
    supporter has comes with your Anisota membership. Thank you.", "You’ve been
    given everything a supporter has.", and for bringing friends "You’re a
    supporter until 2 April 2027, for bringing 3 friends.") and offers nothing
    to manage; Settings' row reads "Anisota member", "Full access" or, for
    friends, "Supporter"; the
    sheet behind their own badge doesn't say they support the app. Anyone else
    who presses that badge reads what every supporter's says.
  - **People with full access** (D-55; `/settings/access`), a row on Admin
    (D-71) for an admin and nobody else. The list:
    a row a person, admins first and then by name, with "Admin" the only value a
    row carries, since the page says the rest. Under it Add people (the primary)
    and how many Anisota members have it too. A press on a person opens their
    sheet: two choice cards (Full access; Admin), Remove with what it does, and
    Save; a change or a removal toasts with Undo. The only admin is locked, with
    the reason in place of the buttons. Add people is the people search every
    invite uses, the same two cards, and one line: a badge shows beside their
    name, and they aren't told. A list that didn't load says so with Try again;
    someone who isn't an admin, or has just taken themselves off, is told so and
    shown none of it.
- **Groups we host** (D-70, §10.82; `/settings/groups`), a row on Admin
  (D-71) after Moderation, for a moderator or an admin and nobody else,
  and only where the groups started in this app are on a host we run.
  - **The figures**, drawn as Insights draws its three: Groups, People in them
    ("Each counted once") and New in the last 30 days.
  - **The list**, Newest or Largest: the group's own name where it lets anyone
    read it, else its address; under it the address and "Here since 1 Jan"
    (the day it came to this host, with the year once it is another);
    "12 members" at the right. One that isn't running says so first
    ("Switched off", "Taken down", "Moving here") and doesn't open; any
    other opens the group's page, which shows what it shows a stranger.
  - **Under it, always:** "This never says who is in a group or what they
    share there.", then when it was counted: "Counted at 8:16 PM.", or, past an
    hour, "Counted 5 hours ago. The host counts every 15 minutes, so something
    there has stopped."
  - **With no count**, the groups are still listed, with the one figure there is
    and why there are no others. A list that didn't load says so with Try
    again, and is never "No groups yet".

- **Signed-out public pages** (D-22, P6.19). A shared link to a profile, a
  tracker, a challenge or a check-in opens read only for someone who isn't
  signed in: what the owner's PDS and the public AppView hold, all of it
  already public on the network, its figures as honest as signed in (a dark,
  failed or offline AppView says so; no 0 it can't prove). The page sits in
  the public layout (`app/PublicLayout.jsx`) with one bar holding the way in
  (`app/PublicBar.jsx`): Create an account (secondary) and Sign in
  (primary), both links that carry the page, so OAuth returns to it. On a
  phone the bar is the landing's foot, where the tab bar would be (equal
  halves at 56px from 360px, stacked below that). On desktop it is a banner across
  the canvas at the 1120px measure, a hairline under it: the brand, a link
  to the landing, at the left, and the pair at 52px at the right (the
  landing's own header keeps its quieter pair: decided in the P6.19
  review). No
  sidebar, tab bar, running clock, sync words, shortcuts or sentence.
  Nothing writes, and nothing links to a page that isn't public: names,
  standings and invited rows and the people lists lead to profiles, the
  follower and following counts to the people lists, and Replies on a phone
  to the check-in's page.
  - **A profile** has no Follow (in the head or on the people lists), no
    Track this too and no tile menus (a tile's sheet opens, and only reads:
    no Track this too and no line about a copy); More holds only Open on
    Bluesky, and Share moves up beside it. Its tabs replace the address
    rather than push it, so Back never steps through them. Your own DID or
    handle is just a profile. On desktop it keeps its centred 800px column, Share and More at
    the right of the back row (decided in the P6.19 review).
  - **A tracker** is someone else's tracker's page for every tracker, the
    owner's own included, and `/history` draws the same page. The eyebrow is
    "Mira Okafor’s tracker" (the handle when there is no name, "Tracker"
    until the profile answers); no Track this too or its note, no More. Its
    head says the figure its link's card says (§10.56).
  - **A challenge** shows its hero, Standings, the people it invites (and
    "This challenge is invite only…", the one line a visitor's choice turns
    on) and its notes, with no Share (it posts), More, foot, Invite, note
    field or "Join it to add a note.", and no note's More. On desktop a rail
    holding only Invited is named by that card. One that can't be shown says
    so in a visitor's words ("It may have been deleted, or the link is
    wrong."; offline "This challenge needs a connection"), never offering to
    take it off a list.
  - **A check-in** is its card and replies, with no Like, reply field,
    privacy sentence or More on the card or a reply. A thread nobody answered
    says "No replies yet." only once the AppView has proven live this
    session, else nothing.
  - **Likes and replies are figures,** not buttons: the outline heart or the
    bubble and the count, read "4 likes", "2 replies"; nothing while a count
    is unknown or 0. On a profile's Check-ins, Replies stays a button (the
    check-in's page on a phone, its thread inline and read only on desktop);
    the heart beside it looks the same at rest (decided in the P6.19 review).
  - **Back.** Pushed from another public page, Back pops. Opened cold, a
    tracker and a check-in go back to the owner's profile ("Profile"), which
    then counts as the visit's first page; a profile and a challenge are the
    root of a shared link: on a phone the back slot holds "What is
    Ethogram?" to the landing, drawn as the sign-in page's own top link (no
    chevron) and carrying the page so the landing's Sign in still returns
    here, and on desktop nothing (the brand goes there). Never Friends,
    Groups and challenges or Trackers. A challenge that can't be shown, and
    a link whose handle no account has (no profile to go back to), offer the
    same "What is Ethogram?" in the card, unless the back slot already is
    that link.
  - **The tab** names the page as its h1 does: "Mira Okafor · Ethogram",
    "Followers · Mira Okafor · Ethogram", "Run · Ethogram", "100 km in
    November · Ethogram", "Mira Okafor’s check-in · Ethogram" ("Tracker",
    "Challenge" or "Check-in" while it loads or can't be shown). Signed in
    the tab follows the page's h1, as on every page (§8).
  - **Off your profile** (unlisted) records reached by a direct link show as
    they do signed in (§7: the record can still be looked up).
  - A page whose code didn't load leaves out "Your changes are kept" (§10.5).
    What the pages leave open is §10.24.
- **Link previews** (D-44, P19.1; `docs/OG.md`; no artboard). A link pasted
  into another app shows a card (1200×630) and a title. One look, the
  Board: the light canvas (`--canvas`), an ink panel on the left with the
  mark and the name at its head and who or what the link is at its foot,
  and on the right the record as board tiles in the tracker's colour (its
  tint, its emoji on a white tile, the figure in Gabarito, the week drawn
  in its mark). The light theme always: an image can't follow its reader's.
  - **A profile**: the face (initials on the plum tint with none), the
    name, `@handle`, a chip "Level 9 · Committed" when the index says it;
    up to four public trackers as tiles, those with something this week
    first; with none, the bio in one tile. Title "Mira Okafor
    (@mira.example.com)", description the bio.
  - **A tracker**: its owner in the panel; one large tile with its emoji
    and name, "This week", the figure, "Goal: 20 km a week" and the week.
    Title "Run · Alex Rivera".
  - **A challenge**: "Challenge", its name, its rule ("Most km") and "6
    people · 1 to 31 Oct"; a tile headed Standings with the first four
    rows, each a bar against the leader's. With no board to show, the rule
    as the tile's words. Title "Autumn kilometres · a challenge on
    Ethogram". Dates are said as dates, never as time left: a card is kept
    long after it is drawn.
  - **A check-in's entry**: who logged it and the day ("Sunday 18 October");
    the tile says it in the Friends card's words (an amount with its unit,
    a form's row, a note as a quote), with a public route as a line.
  - **A group**: "Group", `@handle`, and one tile, "Sign in to see this
    group." Nothing else about a group is public.
  - **The feedback board** (D-61): "Feedback" and what it is for in the
    panel; one white tile with its top four, each the votes under an arrow
    beside its title and "Suggestion · Planned · 1 reply". Nobody is named.
    With nothing to show, or when it can't be read, "Found a bug, or want
    something the app doesn’t do? Say so here.", never that there is none.
  - **A piece of feedback**: who sent it and the day; the tile has its kind's
    emoji, "Bug · Under review", its title, the start of its text, and "3
    votes · 2 replies". Title "… · Feedback". One a moderator hid gets the
    app's own card.
  - **The privacy policy, the terms, Contact and Create an account**: the
    tagline in the panel, and a white tile with the page's heading and a line.
  - **A post the app composes** (and a `/s` link from before 2027-01-01):
    the kind's label, the title and the handle in the panel; the figure and its line in a white tile.
  - **Everything else**, and everything that isn't public: the app's own
    card, the tagline in the panel beside the landing's sample tiles, and
    the app's name and description. That covers a tracker that is Off
    your profile, an entry moved off it, anything in a space and a group
    that didn't ask to be found. An Off your profile tracker's page still
    opens from its link (above); its link just has no preview of its own.
  - No status colour, no gradient, no "time left", and no figure the page
    itself wouldn't show a visitor. What it leaves open is §10.44.
- **Search and commands** (D-49, P24; not drawn; every word is
  `utils/palette.js` and `utils/shortcuts.js`). One field over one list,
  from anywhere in the signed-in app: `⌘K` on Apple's keyboards, `Ctrl K`
  elsewhere, the sidebar's Search, and `/` on a page with no search of its
  own. A dialog from 1000px, 640px wide and pinned near the top of the
  window so the field never moves as the list changes; a bottom sheet
  under it. The field is a combobox that keeps the focus ("Search, or type
  what to do"); `↑` and `↓` move through the list and wrap, Enter runs the
  row, `Esc`, the scrim and the same keys close it. A row is a 32px mark
  (a tracker's emoji on its tint, a place's icon, a line icon on `--fill`,
  a face), its words, and at the right the keys that do the same without
  the palette. The active row is `--fill-on` with the ink ring.
  - **Before anything is typed**, four groups, an empty one left out: **On
    this page** (on your own tracker's page: "Log Run" `L`, its clock,
    "History of Run" `H`, "Edit Run" `E`), **Suggested** ("Start the
    Evening check-in" with "6 to go" under it, the running clock's Stop,
    "Log something" `L`), **Make something** (New tracker `N`, New
    check-in, Start something together, New group or circle where either
    can be made, New area, New board) and **Go to** (the places with a key, less
    the one you are on).
  - **A search** answers in groups, the group with the best match first:
    Trackers, Log, Check-ins, Areas, Boards, Challenges, Groups, Make
    something, Go to, Actions, People. A tracker is two rows, itself
    (which opens it) and "Log Run" under Log (its log sheet; Books and
    Films "Add a book to Books", a time tracker also "Start the clock on
    Reading"); a tracker that takes no log by hand has no Log row.
    "Edit Run" and "History of Run" are found only when the search names
    the verb ("edit run"). An archived tracker is found, marked
    "Archived". Make something also answers with each kind ("New tracker:
    A count", straight to its details), Go to with the pages that have no
    key (Trackers as a list, Areas, Insights, which "trends", "charts",
    "stats" and "analytics" also find, Achievements, Leaderboard, Edit
    profile, Invite friends, Private spaces, Blocked accounts, the legal
    pages, Delete account, as a page to go to), Actions with the theme
    ("Use the dark theme"), Keyboard shortcuts and Switch account. Words
    match at the start of a word, accents folded ("cafe" finds "Café"); a
    match in a name outranks one in a description; six trackers at most,
    four of most groups.
  - **Nothing it lists deletes, archives or signs out.** A command that
    can't be undone stays on the page that explains it.
  - **People** are looked for only when asked: a search that begins with
    `@` is a search for people on Bluesky and shows nothing else, and any
    other search of two letters or more ends with one row, "Find “mira” on
    Bluesky", which makes it one. What is typed to find a tracker never
    leaves the device. A people search says "Searching…", "No one on
    Bluesky matches “mira”.", that it needs a connection, or that it
    couldn't search, with Try again: a failed search is never read as no
    one (rule 9).
  - A search that finds nothing of yours says "Nothing of yours matches
    “x”." above that one row.
  - It reads only what the device already holds, so it opens at once and
    works offline (but for people). Signed out, in a flow (a check-in, New
    tracker, first run) and while the terms are asked, there is none.
  - **Keyboard shortcuts** is its companion sheet (`?`): every key in the
    groups of §8's list, a label and its keys, two columns from 1000px.
    While single-key shortcuts are off on this device it says so, with
    "Turn them on", and the keys that are off read as secondary text.
  - What it leaves open is §10.53.
- **Community challenges** (D-81, P55; not drawn; every word is
  `utils/communityView.js`'s `COMMUNITY_COPY`). The challenges the app itself
  hosts, for everyone on it: public ones in the app's own account, which is the
  one thing that makes them so. Each opens as any challenge does.
  - **The page** (`/community`). In `ui/SubColumn`, going back to Groups and
    challenges. One line under the title, "Run by Ethogram, open to everyone.",
    then On now (the one to end first at the top) and Coming up as cards, and
    Ended as rows, six then Show more. With nothing on it says "No community
    challenges yet", or "Nothing on right now" over the ended ones, and where
    the next one will show. A visitor reads it on `PublicLayout`.
  - **A card**: its mark and, on the same line, "25 days left" or "Starts
    Saturday 24 October"; its name, which opens it and whose press covers the
    whole card; how it is won; what it's about; the people ("214 people in,
    including Jonas", nothing at all while the index can't say); and Join, which
    opens the sheet a challenge's own page does. Once you are in, your own
    figure is there instead of the button.
  - **On Groups and challenges**, a Community section under your challenges:
    cards of the newest two you aren't in, side by side from 1000px, and See
    all. With none left to join it is one row that leads to the page; with none
    there has ever been it isn't there.
  - **On Friends**, the featured card offers the newest one you aren't in
    ("Community challenge · 25 days left"), after a challenge of yours about to
    start and before anyone else's; on a phone it is the strip's first tile, its
    day where a figure would be.
  - **On a challenge's page** its line reads "Community challenge · 214 people",
    and Back says "Community challenges" when it was opened there. What a
    challenge is about, ours or anyone's, is shown under its head.
  - **In Notifications**: the app's mark, "**Ethogram** started a community
    challenge", its name; a press opens it. It goes once the challenge is over.
  - **For whoever has the app's account signed in on the device**, "Start a
    community challenge" under the page's line, which opens New challenge; from
    another account it switches first and says so. In that account New
    challenge's who step calls it "A community challenge", and Take part starts
    off.
  - **One everyone reaches together** (D-81 §14), ours or anyone's. Its rule
    reads "Reach 1,000 km together". Its page opens on the total in place of
    your figure: "Together", "340 of 1,000 km", a bar with a mark where an even
    pace would be as today began, and "On pace." or "Behind the pace." with what
    it takes a day; then your part ("You added 12.4 km"). The standings are who
    added what, with no gap to the next and nobody the winner; over, it says
    "Reached together." or "It ended 660 km short." A card on the community
    page, on Friends and on Home has the same bar with the total in words ("340
    km so far") and your part after it. While the index can't say, one line
    says the total shows once it's online, and there is no bar. In New
    challenge it is the fifth way to win, "Reach a target together", with the
    target asked for under it.
  - What it leaves open is §10.93.
- **Updates** (D-68, P42; not drawn; every word is `utils/newsEdit.js`'s
  `NEWS_COPY`). The news about the app: a page of what is new, written in the
  app and kept as public records in the app's own account. Reached from the
  Updates row in Settings, Search and commands, the landing's foot and a row
  in Notifications. A page under You, in `ui/SubColumn`, that goes back to
  where it was opened; signed out it is a public page.
  - **The page** (`/updates`). One line under the title, "New features, changes
    and news about Ethogram.", then the updates, newest first, each a link: the
    day ("2 January 2027 · Edited"), its title, and its summary, else how it
    begins. No pictures and no names. "Show older updates" reads further back. For someone who can write, "Write an update" is the primary button
    over them.
  - **One update** (`/updates/:rkey`). The title is the page's `h1`; under it
    who it is from (the app's mark and name, or a person's face and name, which
    opens their profile) and the day; the picture, if it has one; the text. Its
    headings start at `h2` whatever the text says. A link to a page of the app
    opens in the app; any other opens in a new tab. Share is at the right of the
    back row, and More beside it, for someone who can write, has Edit update,
    Share to Bluesky and Delete, which asks first.
  - **Writing one** (`/updates/new`, `/updates/:rkey/edit`). One page with its
    own foot: From (chips, only where there is more than one to pick), Title,
    Summary, Text with Write | Preview, Picture, then what publishing does:
    "Everyone on Ethogram gets it in their notifications. It’s a public record
    in @ethogram.app’s account." The button says what is missing ("Add a title",
    "Add the text"), then "Publish". A new one is kept on the device as it is
    typed, with Discard draft (and Undo); an edit asks before it is left.
  - **Who can write** sees the button and the menu; nobody else is told there
    is one. At the address itself they read "You can’t write updates here".
  - **Set up updates** stands where the list would be, for the app's own
    account, until the publication is made. Any other account that may write is
    told to switch to it.
  - **Allow** is a sheet: in the app's account it goes to the account's server
    and comes back; from another it offers the switch.
  - **In Notifications**: the app's mark, "**Ethogram** posted an update", the
    title, and a press opens it.
  - What it leaves open is §10.80.
- **Feedback** (D-61, P35; not drawn; every word is `utils/feedback.js`'s
  `FEEDBACK_COPY`). A public board where people send bugs, suggestions and
  questions, vote for them and reply, kept in userinput.app's records: each
  piece of feedback, vote and reply in the repo of whoever made it, the
  board itself in the repo of the app's own account. Reached from the
  Feedback row in Settings (beside Support the app) and from Search and
  commands ("Feedback" under Go to, "Send feedback" under Actions), and on a
  phone through Send feedback behind the plus. A page
  under You, in `ui/SubColumn`, that goes back to where it was opened.
  - **The board** (`/feedback`). "Send feedback" first, the primary
    button. Then one row of controls: Top | New | Yours, and two bare
    selects, Kind (Every kind, Bug, Suggestion, Question) and Show (Active,
    each status that has feedback, then Everything). All three are words
    on the address (`?tab=`, `?kind=`, `?show=`), so Back returns to the
    same list. Each row is the vote button, then a link: the title, and
    under it one line of parts that never break inside a part, "Pinned ·
    Bug · **Planned** · Tove Lind · 3d · 2 replies" (a part is left out
    when there is nothing to say; the status only once a moderator set
    one). Top is by votes, New by date, pinned ones first in both; Active
    leaves out what is Done, Declined, Duplicate or Closed; Yours is
    everything you sent, whatever the filters say. "Show more" reads the
    next fifty. Under the list, once, the public-record sentence:
    "Feedback is public. It is saved in your account, and anyone can read
    it, here and in other apps."
  - **The vote button** is an up arrow over the count, 48 by 52px on
    `--fill`, a toggle (`aria-pressed`) named for what a press does. Voted
    is `--fill-on` with the ink ring and the heavy weight, never a colour.
    It moves at once and goes back, with a toast, when the vote didn't
    save.
  - **A piece of feedback** (`/feedback/:did/:rkey`). The title is the
    page's `h1`; under it "Bug · Kofi Mensah · 3d"; then, once a moderator
    set one, the status in a box: "**Planned** · Ethogram · 2d" and the
    moderator's note; the details; the vote button with its words
    ("4 votes"); then Replies, oldest first, each with its author's face,
    name, a **Team** badge on a moderator's, and when. The field under them
    is "Add a reply" with a Reply button, or "Replies are closed." More
    holds Edit and Delete on your own, Report on anyone else's. The
    public-record sentence ends this page too.
  - **Send feedback** is a sheet: Kind as three choice cards, Title,
    Details (optional; for a bug the hint is "What happened, and what you
    expected."), and one button whose words say what is missing ("Pick a
    kind", "Add a title", then "Send"). It says the public-record sentence
    above the button. Sending toasts "Sent. Thank you." with See it, and
    the sender's own vote is cast with it. Over the fields, "See what others
    sent" leads to the board, from anywhere but the board itself and only
    where there is something on it; what was typed is there again when the
    form is next opened. Edit feedback is the same sheet
    over your own. A draft holds an app update back, as every editor does.
  - **The first time** someone sends, votes or replies, a sheet says why
    the account's server will ask ("Allow feedback": "Feedback is saved in
    your account as public records, so your account’s server asks you
    first. You come back here afterwards."), and Continue goes there
    (D-33's step-up). Sign-in never asks for it.
  - **Deleting**: a reply goes at once with Undo. Feedback asks first
    ("Delete this feedback?", "Replies and votes stay in the accounts of
    the people who left them, and stop showing here.").
  - **Moderators** (the board's owner and whom the owner named) get, on
    each row of the board, a bare select with the item's status: picking
    one sets it at once, with Undo in the toast ("Marked planned."). On a
    piece of feedback, More also has Set status (a sheet: the nine as
    radios, a note shown under the status), Pin to the top, Hide and Close
    replies, each of which reads as its undo once it is on (Unpin, Show
    again, Open replies), or as "Pinned by another moderator", disabled,
    when the mark is someone else's. A hidden item or reply is shown only
    to its author and the moderators, marked so with the eye-off icon and
    a sentence; a reply's own More has Hide. The owner's board has More →
    Moderators: a handle to add, looked up before anything is written, and
    Remove beside each ("A moderator can set a status, pin, hide and close
    replies. Who moderates is public.").
  - **States** (rule 9: a failed read is never an empty board). Loading is
    a skeleton in the list's shape. "Feedback didn’t load" with Try again
    when nothing could be read; "Some feedback didn’t load." with Try
    again over a list that is short; "No feedback yet"; "Nothing matches"
    under a filter; "You haven’t sent any" on Yours; "Feedback isn’t open
    yet" with Contact while the board hasn't been made, which its owner
    sees as "Set up the feedback board" with the button that makes it;
    "This feedback isn’t here" for an address that names none.
  - What it leaves open is §10.71.

## 7. Copy

- Plain sentences in sentence case. Friendly, never cute. No exclamation marks.
  No em dashes in UI copy.
- **The network is the Atmosphere** (only the A capitalised, never
  "ATmosphere"), and an account on it an **Atmosphere account**: "Use your
  Bluesky account, or any Atmosphere account.", "New to the Atmosphere?",
  "other Atmosphere apps", "readable by any app in the Atmosphere". The
  interface never says atproto or AT Protocol. Two places keep the
  protocol's name: the legal pages name it once, where they say what the
  Atmosphere runs on, and Agent access's instructions, which are written
  for an agent that has to find the repo, not for a person.
- **Visibility words.** Use exactly these three:
  - **Public**: on your profile and in friends' feeds.
  - **Off your profile** (`visibility: unlisted`): kept off feeds and your
    public profile. Say honestly that the record can still be looked up.
  - **A private space**: only members can ask for it; always followed by the
    not-encrypted sentence (wording: decision D-8). Where a space is chosen,
    made or written to, the sentence follows the words in view. Where a
    screen only shows something from a space and offers none (Friends'
    groups strip, Home's challenge card, the list of circles), the
    note is one line with the lock, and a press on it opens the sentence
    under it (`PrivacyNote`'s `fold`, §10.56): five lines above Friends'
    first card said nothing the page could act on.
- **A group or a circle** (D-84). A **group** is an Atmosphere Group: its own
  name, members and roles, shown by other apps too. A **circle** is the people
  someone added on their own account, which other group apps don't show. Never
  call a circle a private group, a friends group or a group, and never say
  "your own account" or "a group of its own" to tell them apart: the two words
  do. Where a screen takes either, it says both ("A group or circle", "Groups,
  circles and their standings are in a private space."), and where no group can
  be started the way in says New circle. `utils/groupKind.js` has the words.
- One privacy sentence per screen at most, where the decision is made or the
  data is shown ("Mood is off your profile. The rest is public.").
- Ranks, not people: "4.4 km to 2nd", not "4.4 km behind Mira".
- Units after values ("5.9 km"); durations as "1h 06m"; figures, times and
  dates follow the user's locale: "5,9 km" in German. A time of day goes by
  the Time format setting instead (D-64, §10.74): "4:47 PM" until the account
  picks 24-hour, in the device's time zone (the artboards show 24-hour en-GB).
  The figures of a post (a log's, a check-in's, a shared
  chart's), written once for others, are in American English; a pace and a
  moving time are in 0 to 9, as every clock is.
- Two days inside one month say the month once, on the side the reader's
  locale writes it: a challenge's rule is "Reach 100 km between 1 and 30
  November", and "between November 1 and 30" where the month comes first
  (`groups.js#dayRange`). A bare day number is never joined to a date
  written whole.
- **Whose units** (D-25). A figure that measures something reads in the
  viewer's own units (the Units row, §10.15): a friend's 5 km run reads
  "3.11 mi" on imperial, and a challenge's target and standings read in
  each viewer's units. A unit an owner pins on a tracker (a swimmer's yards)
  is theirs alone; everyone else reads its counterpart in their own system
  (metres on metric). Only figures convert: what someone wrote (a name, a
  note, a quick pick's name, a challenge's title) stays as written. A quick
  pick on a measured tracker reads its figure ("3.11 mi"), as its chip in
  How you log it does; a stored label that is only a figure ("5 km") is the
  figure's old text and converts with it (`figures.js#pickName`). Text
  composed once for everyone (a Bluesky post and its OG card, an invite,
  the check-in summary's share) is in the units of whoever composed it. A
  free-text unit (glasses, pages, $) never converts.
- **Workout words** (D-28, §6 "Workouts"). A workout speaks its sport's
  nouns where a form says row: "Did you run today?", "No run today", "Log
  a run" (the page's foot), "Log the run" (the sheet's and the card's
  button), "Logged a run", "Add another run", "Log 2 runs", "3 runs",
  "Longest run", "Ran 10.2 km in 52:10", a challenge's "Most runs"; a
  sport the app doesn't know says workout ("No workout today"). A row is
  one line, distance, then moving time, then the pace or speed, joined by
  " · " ("10.2 km · 52:10 · 5:07 /km"). A row's moving time is a clock
  ("52:10", "1:02:05"), the one duration not written "1h 06m", so it
  reads as a pace does; a total of it (a metric tile, a board chart) is a
  duration ("6h 11m").
- **Route words** (D-28, P8.6; §6 "Routes"). Where a route goes is said
  where it is chosen and where a workout is imported, once, in the
  tracker's three words and no more: Public says it is for good and what is
  cut ("Routes are public for good once saved. The first and last 500 m
  are cut off before saving.", the trim in the reader's units, rounded
  down: "0.3 mi"), A private space says where ("Kept in your private
  space.", the sheet's "Routes are kept in your private space.") with the
  not-encrypted sentence, and a device that can't write the space says
  that no route is saved ("Private spaces aren’t available here, so no
  route is saved on this device."). A route is never called a map, a GPS
  track or a location, and never encrypted. A drawing is named for its
  workout: "Route of the run on Saturday, 10.2 km" ("Route of the ride
  today"; "Route of the workout" for a sport the app doesn't know), its
  day "today", "yesterday", a weekday within the week, else "2 Oct"; the
  summary's names no distance ("Route of the run today"), since its
  reading prints it. The
  import's words count in the sport's nouns ("Import runs", "2 runs
  found", "Import 3 runs", "Imported 3 runs"), and a file is named in the
  line that says it can't be read.
- **Pace words** (D-30, §6 "Pace toward a goal"). On pace is at or past
  where the line stands today; behind says by how much, in the goal's
  unit ("3 books behind the pace for 31 Dec."), never a percentage. At this
  rate is a projection, To get there what is left to do; neither is a
  promise, a goal is never called late before its date, and At this rate
  never contradicts the pace beside it. Past the date the figure leads:
  "3 books to go, past 31 Dec." A goal counting from a date says so where
  "So far" would ("Since 9 Oct") and in its words ("from 9 Oct to 7
  Jan"). Start again says what it would do before it is pressed and what
  it did after, with Undo. A count is whole: "23 books", never 23.8
  rounded to 24. A checkpoint is a checkpoint, never a milestone (a
  project's steps are its milestones).
- A setting that can't change says why ("fixed once you log").
- **Beta** (the owner's ask, 2027-01-01; not drawn). While the app is one, a
  tag says so beside its name wherever a screen draws the name: the
  landing's header, a public page's bar, the sign-in pages, the terms step,
  first run's top row on a phone, and the sidebar. It is the 22px badge chip
  (`Chip tone="badge"`), not a control, and a reader hears "Ethogram Beta"
  on the landing, in the public bar and in the sidebar. A phone signed in
  never draws the name, so Settings' About says it in a line over the
  version, at every size: "Ethogram is in beta, and parts of it may change."
  Both are `constants/app.js#APP_STAGE` (`APP_STAGE_LINE`): empty it and both
  go. It is never part of the name: not in the tab's title, the manifest, the
  splash, a link's card or a post. The web only (`docs/ios/app-review.md`).
- Keep copy that changes what you do; cut copy that explains the design.

## 8. Accessibility

- Targets at least 44×44px.
- `:focus-visible` ring on everything interactive (§3.5), white on the
  check-in's dark page (the skip link's too), never cut off by an overflow
  ancestor (a ring an ellipsis would clip is drawn round the row instead)
  and never drawn over the words next to it (a feed card's name is ringed
  round its hit area: round the name alone it would cut into the meta line).
- Text colours no lighter than `--faint` (5.1:1). `--icon-dim` is for icons only.
  Control boundaries at least 3:1 (§10.1).
- A field's text is 16px or more on a phone. iOS Safari zooms the page in
  when a field under 16px takes focus and leaves it zoomed, cut off at both
  sides; the viewport tag is left alone, so pinch zoom stays. Fields are
  `--fs-row` (16px) or larger as drawn. The three that aren't are 16px where
  the main pointer is a finger (`@media (pointer: coarse)`), and as drawn
  with a mouse: a feed card's reply field (15px), the small SearchField
  (15px), and the amount a long figure shrinks to fit, which stops at 16px
  everywhere. `scripts/design/check-field-zoom.mjs` reads every field's
  size; not yet seen on an iPhone.
- One `h1` per screen; a `main` landmark; labelled `nav`s; lists are lists;
  tabular data is a `table`; `aria-current` for the current page, step and row
  (in the tab bar and the sidebar `"page"` on a place's own page, `"true"` on
  its sub-pages). Landmarks are a page's few parts: the headed groups that
  make up a page's rows (Settings' sections, a journal's days,
  Notifications' days) are headings over lists, not a region each.
- A control's name starts with the words it shows and says them in the order
  they are drawn (WCAG 2.5.3); anything more follows them: "Add past session
  for Reading", "Cancel the new tracker" (FocusBar's exit on desktop, its Esc
  hint `aria-hidden` and given as `aria-keyshortcuts`), "Level 9, Committed.
  340 XP to 10." Words drawn in boxes side by side are read apart (a real
  space between the boxes: "Water 8 of 8", not "Water8 of 8"), and words
  added after a drawn word are one run of hidden text over that word, which
  is `aria-hidden`, so no space comes before the comma ("History, Run", "See
  all, Groups and challenges", "5, so far"). What is left is §10.25.
- Every page's tab reads "<the screen's h1> · Ethogram" and follows the h1
  as it changes ("Settings · Ethogram", "History, Run · Ethogram"): the
  three layouts run `hooks/useDocumentTitle.js#useHeadingTitle`, which reads
  the h1 in `<main>` as a reader hears it. A screen whose h1 doesn't say
  where you are names itself instead (`useDocumentTitle`, which wins while
  the screen is up): Home ("Home"), the check-in and its summary ("Evening
  check-in", "Evening check-in summary"), first run ("Welcome"), the landing,
  the sign-in pages and, signed out, the public pages (§6).
- A focused control never sits under something drawn over the page (WCAG
  2.4.11): the tab bar, the running clock strip, a page's own foot or sticky
  Save, a toast that stays.
  - Under 1000px the shell sets the document's scroll padding
    (`app/Shell.module.css`): it clears the tab bar (60px and the home
    indicator inset), the strip while a clock runs (`--clock-h`) and a 16px
    gap, or a toast that stays when that is more (`--toast-room`); on a
    sub-page with its own foot (`data-tabbar="off"`), that foot
    (`--tabbar-h`) and the gap, or the toast; on a page with no bar
    (`data-tabbar="none"`, `app/usePageFoot.js#useNoTabBar`), the home
    indicator's inset, the strip and the gap, or the toast. Both rules sit in `:where()`,
    so a page's own rule for a taller foot wins.
  - On a phone `--tabbar-h` is the height of the bar at the page's foot, so
    toasts sit above it: the shell sets it for a sub-page's one-row foot,
    and a page with another bar sets its own (a tracker's page measures its
    foot; a flow's foot, the check-in summary's Done, a sticky Save over the
    tab bar, the public bar). A flow's foot, a sub-page's and the summary's
    Done grow under a toast that stays by just its room over them
    (`--toast-foot-room`); a sticky Save keeps its height. A flow and a
    sticky Save write their own scroll padding from the bar's height, the
    gap and a toast that stays.
  - On desktop, while a toast that stays reaches over the main column, the
    page's end padding grows by its room, and so does the scroll padding of
    a page that sets none of its own.
  - Whatever a page set, `app/useFocusClear.js` scrolls a control that takes
    keyboard focus behind the strip or a toast that stays clear of it, 24px
    apart: a grown foot ends 16px above the toast, and the ring draws 5px
    outside the control.
  - The scroll edges' fades (§5) would sit over a ring the scroll padding
    keeps 16px above a bar, so they lift while keyboard focus is on the
    page (a bar's own controls and a heading focused on arrival don't
    count), and a box's mask lifts while focus is in it; the flow's arrow
    goes with them.
- At 320px a reading wraps rather than losing its end (WCAG 1.4.10): a
  tracker row's name and subtitle take two lines each before an ellipsis,
  and a challenge row's line wraps with its time words ("13 days left")
  kept whole.
- Native inputs wherever possible (radio, checkbox, text). Custom radios use
  `role="radio"` inside a `radiogroup` with arrow-key support.
- A workout's sport (§6 "Workouts") is a radio group named Sport (a
  ChoiceGroup of native radios, as the kinds are), arriving under the kinds
  without taking focus. While Next or Create is held for want of one, the
  why line ("Pick a sport to continue") describes the group and focus goes
  to the first sport, as "Pick a kind to continue" does for the kinds. Its
  columns are a fieldset of native checkboxes named Columns, each column's
  Who can see it a group named by the column. A moving time that doesn't
  read is the field's own error, tied to it with `aria-describedby` and
  `aria-invalid` (the card's says it in an alert, naming the row when there
  are several), and the press that found it puts focus on the field.
- A workout's Routes (§6 "Routes") is a radio group named Routes (a
  ChoiceGroup of native radios), its one note under it (where the routes
  already saved stay, or that none is saved here) tied to the group with
  `aria-describedby`. A route's drawing is `role="img"` named for its
  workout ("Route of the run on Saturday, 10.2 km"), its SVG `aria-hidden`;
  the start and end marks differ by shape (a ring and a dot), never colour.
  Import's name starts with its word: "Import runs from a file". In the
  sheet the file input is hidden from the tree and reached through Choose
  files; the body is `aria-busy` while files are read, and a polite status
  says "Reading 2 files", then "2 runs found", which also names the
  checkboxes' group. A row's note is part of its checkbox's description;
  one already in another tracker is a disabled checkbox. The privacy
  sentence describes Choose files, and a failed import is an alert.
- Sheets and dialogs: §5. With a mouse a sheet may open on its field (New
  board's name, a note's words). On a touch device focus goes to the sheet,
  and the keyboard comes up when the field is tapped: as it opens, and as one
  of its steps is drawn (New area's name, Add an account's handle, Back to a
  book's search). Search and commands alone opens on its field: from 1000px it
  is pinned to the top, clear of the keyboard, and under that only a key opens
  it. A press on a sheet's own button that finds something missing still puts
  focus on the field that is (`utils/mobileAutofocus.js#sheetFocus`).
- A route change moves focus to the new screen's `<main>`, unless the screen
  put it on a field itself; the first page of a visit starts at the skip
  link. Back to a page (the back link, the browser's Back, Esc out of a
  flow) returns focus to the control that opened the page you left, else
  `<main>` (`app/useRouteFocus.js`).
- A step in a flow moves focus on: New tracker's Next, Back and the one-page
  switch let go of it, so it lands on `<main>`, named by the new step's h1;
  first run puts it on the new step's heading, the check-in on the next
  question (described "Question 3 of 6").
- Focus never drops to `<body>` when what holds it goes. A sheet whose
  opener has gone when it closes gives it to `<main>`, and the page may move
  it on to what took the opener's place (a challenge's Join becomes Log
  Run). A toast that goes with focus in it gives it to `<main>` (an open
  sheet keeps it). A profile's Unblock moves it to Follow (Undo, back to
  Unblock); Show older's last page, to the first card it brought; a Try
  again whose card goes, to `<main>`.
- Toasts (WCAG 2.2.1): one waits while focus or the pointer is in it and runs
  on with the time it had left; one with an action (Undo, See it) is up at
  least 8s; none stays unless it stands for a state (§10.5). One that can be
  closed has an 18px close button and, on a touch screen, goes with a swipe
  (sideways, or toward the edge it came from; 48px or a flick, else it
  settles back). A touch is a swipe once it has travelled 8px, or 16px
  where it went down on the toast's action or its close button: a finger
  shifts as it presses, and a press on Open or Undo must stay one
  (`utils/toastSwipe.js`). One confirmation at a time: a new toast takes the place of
  an earlier one that only confirmed ("Logged 2 glasses"), while an Undo, an
  error and one that stands for a state stay. On a phone a toast is as wide
  as its words. A goal, a streak or a checkpoint is celebrated only for
  what was done on this device since it was opened: what a load brings in
  (logged on another device, in another app) is never said
  (`completions.js#rebaseOnLoad`).
- What changes out of sight is said in a polite status (WCAG 4.1.3), always
  in the page so its next words are announced, and keyed where the same
  words can come twice: a reply sent ("Reply sent.", offline "Reply saved.
  It goes when you're back online."), the people picker ("6 people found",
  "Mira Okafor added, 1 invited", "Mira Okafor removed"), Show older ("18
  older check-ins"), a step or a category moved ("Fiction moved to 2 of
  2."), a Next or Create held back ("Pick a kind to continue", which then
  describes the kinds it focuses), and the check-in's undo strip. A join and
  an unblock say so in their toast ("You joined Autumn kilometres. Run
  counts for it.", "Unblocked Mira Okafor.", with Undo).
- **The emoji and colour sheets** (D-37). Pick an emoji: the search takes
  focus on desktop (on touch nothing does, so the keyboard doesn't cover the
  grid); the groups are a radiogroup, and every emoji is a button in one
  group (pressed, for the one the tracker wears), a single Tab stop from which
  the arrows walk the grid by its rows and columns without choosing. Each is
  named by the emoji itself. When New tracker changes the two by itself it
  says so, politely: "Emoji 🎸, colour Plum". Enter in the
  search uses its first answer. Pick a colour: the
  field's thumb is a slider (arrows a step, Shift ten, Home and End the
  palest and the fullest, Page Up and Page Down the lightest and the
  darkest; it says "Saturation 80%, brightness 76%"), the hue a native
  range, and Hex the way in that needs neither. Any colour is a button, not
  a radio, named "Any colour" or "Any colour, #C2267A chosen".
- **Keys** (D-17, D-49; the list is `utils/shortcuts.js#shortcutGroups`,
  which the Keyboard shortcuts sheet draws, so the two can't drift):
  - Anywhere in the signed-in app: `⌘K` (Apple's keyboards) or `Ctrl K`
    opens Search and commands; `/` focuses the page's search, or opens it
    where the page has none; `N` New tracker; `L` Log something; `?` the
    list of keys.
  - `G` then a letter goes to a place, within a second and a half: `H`
    Home, `T` Trackers, `F` Friends, `Y` You, `C` Check-ins, `G` Groups
    and challenges, `N` Notifications, `S` Settings. Anything else after
    `G` is that key as if `G` hadn't been pressed.
  - On your own tracker's page: `L` logs it, `E` opens its settings, `H`
    its history.
  - On Home: Space starts the next check-in.
  - In the check-in: 1 to 5 answer a rating; ← goes back; N adds a note; L
    saves it for later; Esc leaves (answers are kept).
  - Every key but `⌘K`/`Ctrl K`, the arrows and Esc is a single character,
    and single-key shortcuts must be switchable off (WCAG 2.1.4): the
    "Keyboard shortcuts" row in You, and "Turn them on" on the sheet. Off,
    Search and commands still opens and reaches everything the keys do.
  - A single key never fires while focus is in a text field or a sheet is
    open. The chord does fire from a text field (it opens the palette from
    a page's search), but never over an open sheet, and only with the
    platform's own modifier, so `Ctrl K` on a Mac stays the text field's.
  - A key is always a second way, never the only one: every command has a
    control on a page, and the palette lists them all. A key hint (`Kbd`)
    is hidden from a reader; a control with a chord says it in
    `aria-keyshortcuts`, and the sheet says each row's keys in words ("G
    then H").
- **Search and commands** is a combobox over a listbox: focus stays in the
  field, `aria-activedescendant` names the active row, the groups are
  `role="group"` named by their headings, and a `role="status"` says "6
  results", "Nothing of yours matches “x”." or what a people search is
  doing. A sheet body that scrolls with nothing in it to Tab to (this
  list, the keys) is a Tab stop itself, so the arrow keys scroll it.
- `prefers-reduced-motion` respected (§3.5).
- Visual-only marks (ledger cells, streak boxes, charts) carry text alternatives.
- **A chart that takes a pick** (D-51: `SeriesChart`, `LinesChart`) is one
  tab stop, `role="slider"`: its name says what it charts and its summary
  ("Run, the last 3 months, by week: 163.4 km in all."), its value text is
  the picked bar or day in words, ← and → move the pick, Home and End go to
  the ends, and the same words are drawn under it, so nothing is behind a
  hover. `MonthHeat` is a grid of days with one tab stop and the arrow
  keys, each day named with its figure ("Sunday 11 October: 7.8 km"). A
  chart that takes none is `role="img"` with its figures in its name
  (`WeekdayBars`), hidden beside words that say the same (`SparkPair` in a
  row), or a real table whose squares carry hidden text (`WeekGrid`: "9 of
  12 weeks"). A row that is a link keeps one name: its drawn parts are
  hidden and one run of hidden text says the row.
- Pitfall: visually-hidden text inside a horizontal scroller needs a positioned
  ancestor (`position: relative` on the scroller), or its absolutely positioned
  spans escape the scroller and widen the page on phones.

## 9. What the reviews changed

Five independent reviews of the first version (visual design, UX flows,
accessibility, product and privacy, a first-time user) led to:

- Back and Undo in the check-in; any answer changeable from the summary.
- Skip split into a real no ("No run today") and Later.
- The streak rule printed: days you checked in, with one rest day a week.
- New trackers off your profile by default, as the app does today, and each
  privacy option worded plainly.
- No "3 of 4" scores on friends' cards; ranks named, not people.
- Black kept for the check-in and one primary button per screen.
- Focus rings, contrast fixes, switchable keyboard shortcuts.
- First run, the next morning, a workout card and a log sheet added.
- Sample data made consistent between screens.

## 10. Known gaps and overrides (this spec wins)

1. **Field outlines.** The artboards draw text fields and quick picks with
   `#CFCDD8` (1.6:1 on white), below the 3:1 WCAG 1.4.11 asks for when the
   outline is what identifies the control. Use a `--line-field` of at least
   3:1 (`#8C8A96` is 3.4:1), or give fields a sunken fill that is itself 3:1
   against the page. Check the result against the artboard's weight. Built
   as `--line-field` (`#8C8A96` light, `#77757F` dark, §3.3a).
2. **Check-in data.** The check-ins record, each tracker's question, the
   per-occurrence record (answers and "No X today") and the streak are new
   data, decided in D-1, D-2 and D-11 and built in plan Phase 1.
3. **Cards not drawn.** Yes/no, count, note, choice, clock, project and game
   cards follow the `CheckinCard` anatomy. Yes/no is two large buttons (Yes ·
   No, not today) and logs on tap. A count is the number with − and +, quick
   picks and Log. A note is a text area with "Log the note" ("Save the note"
   when changing it). A choice is its words as picks, logged on tap. A clock
   shows the category, Start the clock or Stop with the elapsed time, and
   "Log a time instead" (minutes, with 15m, 30m and 1h picks); last night's
   catch-up card logs a time. A project offers "Mark <next step> done". A
   game points to its page, where a game logged that day counts. They need
   an artboard or an owner review (`src/ui/README.md`, Known gaps).
4. **Desktop dialog not drawn.** A centred dialog, max 520px wide
   (`--dialog-max`), same anatomy as the phone sheet.
5. **States not drawn.** Empty, loading (skeletons), error, offline and
   syncing, as built in P6.18. Errors use ink text with an icon, never red
   text; offline takes the offline icon.
   - **Sync status** (nothing when all is synced): under the account in the
     desktop sidebar. On a phone, a tab page gives it a line of its own under
     the title (the top right holds the page's icon buttons), a sub-page puts
     it at the right of the back row (a tracker's hero too), and first run
     puts it on a line of its own under its top row (beside the step count
     while it fitted, until 2027-01-01, §10.66). A flow centres it under the
     FocusBar at both sizes. In the page, Offline and "Can't reach the server" show at
     once, but Syncing and "3 changes to sync" only once changes have waited
     3s, so a write that lands at once never moves the page; the sidebar's
     show at once. The offline loading screen shows it only for changes
     still to sync, since its title already says offline. While a new build
     of the app installs behind the loading screen (the launch update gate)
     and has taken 1.5s, it reads "Updating the app" with the dot, in the
     same places (the loading shapes draw it where their pages do: You over
     its head, a profile in its back row, a tracker's hero beside the back),
     signed out too, on the splash (below) under the app's name, with no
     dot; the loading screen's
     status label says the same for a screen reader. When the build has
     installed the page reloads into it, and when the old one had said
     "Updating the app" the new one's loading screen says it from its first
     frame (until the app is drawn, 4s at most; on the splash the page
     carries the words itself, before the app's code is there), so the
     reload doesn't show;
     then the loading screen gives way to the app as §3.5 says (the words go,
     then the shapes dissolve into the page). A hold that gives up draws the
     old build the same way, its words gone at once.
   - **Loading** is a skeleton of the page's first shape, in its own layout
     at both sizes (`app/BootPlaces.jsx` for the boot screen): Home's date,
     greeting and head buttons over the ink hero (its blocks in the chip
     tone) and today's rows, on desktop the wide hero, the week's ledger card
     and the rail's card; Trackers its switch, count and rows with their
     buttons (the board its selects and tiles); Friends its switch, groups
     and feed cards; You its head, Settings and the bell, tabs and tiles;
     someone's profile its head, Follow, tabs and tiles; an area its back
     row, title, count and Trackers' rows; any other page its back row, title
     and a panel of rows in the 680px column. A title that needs no data is
     drawn as itself. The boot screen sits in the app's
     chrome once the account is known to be set up (its preferences say
     first run is done; they are read first). Before that, signed in or
     just back from signing in, the tab bar waits, so no tabs show before
     first run; from 1000px the sidebar is drawn all the same (owner,
     2026-12-31: the page was bare there too, so its shapes spanned the
     window and jumped aside when the app landed). With nobody known to be
     signed in it is the **splash** at both sizes, whatever the address (the
     landing or the sign-in may well be next, so there is no page shape to
     draw): the mark on its ink tile (96px, 112px from 1000px) in motion
     (§3.5), the app's name under it in the display face, and under that a
     line kept for "Updating the app", all centred on the page; no artboard
     (owner, 2027-01-01: the page was empty but for the update's words).
     The landing, the sign-in, Create an account, the terms step and a
     deletion's page use it too while their code comes. The page itself
     carries the splash (`index.html`), so on a device where nobody was
     signed in, and not on the way back from a sign-in, a slow first load
     draws it before the app's code has arrived, and the app takes that
     same one over without its motion starting again. Nothing is drawn for
     the first 600ms, so a load over by then shows no splash; one that
     shows dissolves into the page rather than cutting to it. It is
     decorative: the page under it carries the loading label a screen
     reader hears. Signed in, loading keeps the page's own shape, above.
     A tracker's or a challenge's page is its
     hero band in the skeleton's neutrals (back row, glyph, name, figure)
     over the panel's rows; someone else's has an eyebrow line and no
     figure. A linked board loads as tiles. A thread and a
     challenge's notes show a reply-shaped row while their first read loads.
     Signed in and offline with nothing on the device, the loading screen
     says "You're offline" ("Your trackers load as soon as you're back
     online.") and the app opens on its own once back.
   - **A flow's address** (a check-in, its summary, New tracker, a new
     challenge or group) boots as the flow, never inside the tabs, with a way
     out that works (Esc too): a check-in or a form shows the FocusBar with
     Leave or Cancel and no title or progress until the screen lands, the
     summary its column with Done at the foot, going home. On a phone the
     check-in's boot card has the card's own size and place. It does so only
     once someone may be signed in (the session resolved, or this device had
     one); before that it is the splash, since the sign-in may come next.
     First run's loading has first run's shape. Known gap: the hint is this
     device's, so a device whose saved session is refused still boots as the
     flow before the sign-in, or opens it under the lapsed sign-in's toast
     (below).
   - **A failed first load** with nothing on the device is a toast that
     stays, with Try again; a screen that draws its own "didn't load" card
     holds the toast back, and the card is announced instead. Offline there
     is no Try again: it says they load when you're back online. Try again
     stays up and busy while the account loads again, whoever started it;
     when it lands focus goes to `<main>`, and when it fails again focus stays
     on Try again and the card is announced again. Home on desktop then draws
     no rail (the main card spans the page) until the account has loaded.
     When trackers were made since, Trackers and its board show them under
     the line "Your other trackers didn't load." (offline "Your other
     trackers load once you're back online.").
   - **A lapsed sign-in** is a toast that stays, with Sign in: "You've been
     signed out. Your changes are kept on this device until you sign in
     again." (when the server asks for it again, "Sign in again so your
     changes can sync. They are kept on this device until then."). Offline
     there is no Sign in: "You've been signed out. Sign in again once you're
     back online. Your changes are kept on this device." Sign in comes back to
     the page it was pressed on. A launch draws the app from this device
     before the server has answered, so it may hear this a moment after the
     page is up; the launch after that shows the sign-in. Trackers and its
     board then say "These may be out of date." and no more, since the server
     did answer.
   - **An absence needs a whole load.** One of your own records the store
     doesn't hold is gone ("This tracker is gone", "This check-in isn't
     here") only after a load this session came back whole. After a failed
     or partial load it didn't load, with Try again ("Your check-ins haven't
     loaded yet" on the check-in and its summary); offline it waits for the
     connection. A link whose handle no account has says "No account has
     that handle" ("The link may be mistyped, or the handle may have
     changed."). Your challenges, follows, likes and blocks follow the same
     rule: until they are known, Join, Follow, Track this too, "No challenges
     yet" and Starting soon wait or say the load failed. Someone else's
     tracker or check-in read off its owner's PDS tells the two answers
     apart: gone ("This check-in is gone", "It may have been deleted, or the
     link is wrong."), or no answer ("This check-in didn't load", "Its
     owner's server didn't answer. Try again in a moment.", with Try again;
     offline "This check-in needs a connection", read again once back).
     A like or reply gate
     that needs your follow then reads "Likes and replies wait for who you
     follow, which couldn't be loaded." (offline, "…, which loads when
     you're back online."), and a pressed Follow says "Who you follow
     couldn't be loaded." (offline, "Who you follow loads when you're back
     online.").
   - **The AppView before it answers.** With no AppView configured, a social
     surface says it is coming online ("Notifications are coming online").
     Configured but not yet seen answering this session, an empty answer is
     hedged ("… may still be coming online.") and no count prints a 0. Once
     any read has come back with rows, an empty answer is a fact
     (`hooks/useFriendsAppView`, data-map §3.1).
   - **A read that fails where content shows, or would,** is one ink line
     with the alert icon and a text Try again; offline it is the offline
     icon and the offline words, never a Try again. "Needs a connection" is
     said only offline. Home's rail uses it (the phone strip shows the words
     and leads to Friends), and so does a challenge's people count that failed
     on its own: a line in Standings while the board has one row or none,
     which the standings' Try again reads again.
   - **A control that needs a connection** (architecture rule 8) says
     offline why it can't act, beside it or when pressed; it never fails
     silently. Where pressing it is the way to hear why (Post, Send), it
     stays focusable with `aria-disabled`.
   - **Blocks fail closed** (owner, 2026-10-20). A feed, thread or
     notifications read whose block read failed fails too: it can't say whom
     to leave out. Someone else's profile (its followers and following
     lists too), tracker or check-in shows nothing of theirs until the block
     read answers, and says it didn't load, with Try again, when it fails
     ("This tracker didn't load", "This check-in didn't load"). An AppView outage hides them
     until it answers; a dark (unconfigured) AppView changes nothing.
   - **A blocked pair.** Someone you blocked shows only "You blocked Mira
     Okafor", with Unblock. Someone who blocked you shows only "This profile
     isn't available" ("This tracker isn't available", "This check-in isn't
     available").
   - **Out of date.** After a refresh that failed, a line over what still
     shows says so, with Try again: "These may be out of date. The server
     didn't answer." on Trackers and its board, "These figures may be out of
     date." on a tracker's page, "This history may be out of date." on its
     History, "These settings may be out of date." over its settings. With
     nothing to say it takes no room. Home and Friends show cached figures
     without it (a known gap).
   - **Changes the server refuses** get one toast: "A change couldn't be
     saved and was reverted.", or "3 changes couldn't be saved and were
     reverted.", the count running on while it is up. A new tracker the
     server refused says so on its page and its settings instead ("This
     tracker wasn't saved", "The server refused it, so it isn't in your
     account. Make it again.", New tracker), and the toasts that said it was
     made and reverted go.
   - **Toasts** sit above the tab bar on a phone (above a page's own foot or
     a sticky Save; at the top while a sheet is open, and on the landing,
     whose legal links end the page right above its foot) and bottom right on
     desktop, in the band right of the page's main column where one is
     marked (at least 280px wide, so under about 1240px one can reach over
     the column's end: item 25), as beside a dialog. Their region is named
     "Messages". A toast waits while focus or the pointer is in it and runs
     on with the time it had left; one with an action lives at least 8s;
     none stays for ever unless it stands for a state. A toast that stays
     makes room for itself: the page's end and scroll padding grow by it,
     a page's own foot grows under it on a phone, and a control focused
     under it is scrolled clear. On the check-in's page they sit at the
     top: on a phone under the FocusBar, over the card's head; on desktop top
     right, beside the card's column, at least 280px wide (between 1000 and
     about 1240px one can cover the end of the progress and the step count,
     never the card). On a phone a toast that stays (no close button: signed
     out, the first load failed) comes first, and what is under the bar (the
     sync words, then the card or the state) moves down under it; a brief
     toast lays over the card's head for its 3.5s (owner, 2026-10-20). A
     toast that goes with focus in it (pressed, or taken down by what pushed
     it) moves focus to `<main>`; with a sheet open, the sheet keeps it.
   - **A page that didn't load** (its code): "Something went wrong" over
     "This page didn't load. Your changes are kept. Reload to try again.",
     with Reload; in a flow, Leave is the way out. Signed out (a public page)
     it is "Reload to try again." alone: a visitor has no changes here. Offline: "This page didn't
     load. It opens when you're back online.", with no Reload; it reloads
     once when the connection returns. An app-wide sheet that can't open
     closes with a toast: "Couldn't open that. Try again." (offline, "That
     needs a connection the first time. Try again when you're back
     online."). A file that only failed once is asked for again first, so
     the page is shown for one the server really lacks, and no screen is
     drawn without its stylesheet (§10.69).
   - **The check-in's own states** are drawn on its page in its colours (a
     primary is the white button, a secondary a chip): your trackers didn't
     load, your check-ins haven't loaded yet, couldn't be saved, isn't here,
     nothing to ask in it, paused, nothing to ask right now. On a phone its
     loading card fills the page at the card's insets, as the boot's does.
6. **Dark mode not drawn.** It is required (D-5); §3.3a defines it. Shoot
   every screen in both themes. The installed app's splash is the check-in
   ink `#17161D` in both themes: a manifest takes one colour, and a white
   splash on a dark device is the worse jump (`vite.config.js`). Once the
   page loads, the browser's theme colour follows the theme and the
   check-in's page (`index.html`'s two metas, `app/theme.js#setChromeColor`).
7. **App name.** Settled: Ethogram (D-14). The frontend says it
   everywhere it names the app: the sidebar, the sign-in pages, the landing,
   first run, tab titles, posts and link cards, the OG card and share page,
   `index.html` and the manifest. It is one constant,
   `src/constants/app.js#APP_NAME` (with `APP_SHORT_NAME`, `APP_TAGLINE` and
   `APP_DESCRIPTION`), read by all of them, plus
   `ui/shell/Sidebar.jsx`'s `appName` default (`ui/` imports nothing outside
   itself). The backend is its own project and names the app apart: the
   OAuth client metadata's `client_name` (`backend/lib/config.js`), which an
   account's host may show when you sign in, is a copy of it.
8. **Keyboard shortcuts setting.** D16 doesn't draw a "Keyboard shortcuts"
   row; Settings carries one ("Keyboard shortcuts · On"), kept per
   device (D-17).
9. **Check-ins row.** D16's "Check-in times · 07:00 · 20:30" becomes
   "Check-ins · 3", opening the check-in list (§6). Times are per device, so
   the row never shows them as if they were account settings. D16's "Show my
   check-in streak · Only me" becomes "Show my streak on my profile · Off"
   with one line saying check-in records are public (D-10).
10. **Reminders.** A `times` or `random` check-in reminds a device by web
    push once its "Remind me on this device" switch is on there (P6.3,
    `docs/design/reminders.md`); `anytime` and `count` check-ins have no
    moment to remind at. Copy promises a reminder only when one can reach
    this device: the browser supports push, this app's server says reminders
    are set up, and notifications are allowed (`hooks/useRemindersLive.js`).
    Otherwise a due check-in shows when you open the app, and the switch says
    why ("Reminders aren't set up on this app's server yet, so a check-in
    shows up when you open the app."). The server needs the deploy steps in
    `docs/SETUP.md` §8.
11. **Streak wording.** D3 and D1 say "23-day streak" for a daily check-in.
    For a weekly `count` check-in say weeks ("6-week streak"). With several
    check-ins, Home's streak is the one for the check-in in the hero. You's
    level card shows the longest current streak across your check-ins ("24
    days checked in") and leaves out D16's "only you see this": the Show my
    streak row says who sees it (`utils/youSettings.js#yourStreak`,
    `#streakNote`).
12. **Ledger row names stay 37px** (owner, 2026-10-20). A row name in the
    week ledger links to its tracker with a hit area that fills DD1's row
    pitch (32px cells, 5px apart), under §8's 44px: the ledger is a desktop
    list read with a pointer, and 44px would put 12px between rows.
    `src/ui/README.md` (Known gaps) and check-controls' `SMALL_OK` list it.
13. **You's followers and following** use D15's counts style (D16 doesn't
    draw them): since D-63 they are a profile's own, beside the level.
14. **First run's three steps.** D0a and D0b draw two ("1 of 2"). First run
    has three: D0a's ideas, how friends see you (not drawn: Use Bluesky,
    Import and edit or Start fresh when there is a Bluesky profile; a
    picture, Name and About you; your Bluesky follows and blocks, §10.38),
    and D0b's when
    and who,
    so the count reads "1 of 3". Someone who came by an invite is asked about it
    first (D-78), "1 of 4"; before 2027-01-02 that was part of the middle step.
    A replay with a profile and no invite skips the middle step. It opens when a whole online load finds no trackers, no
    folders (an area, or the name of a group you made) and no `onboardedAt` (`utils/onboarding.js#needsOnboarding`), or
    when replayed (Settings' Replay first run, Trackers' Show me ideas).
15. **Settings' rows beyond D16.** They were on You too until D-63 and are on
    Settings alone since. Settings adds rows D16 doesn't draw: Private spaces,
    Theme, Units, Time format (§10.74), Keyboard shortcuts (§10.8),
    Notifications, Support the app (a supporter's row; for everyone else it
    is the Support card over the rows, §10.52),
    You were invited (while an invite waits), Invite friends and Sign out.
    Pause check-ins and Show my streak come with
    the first check-in. **Units** (D-24, P8.1; not drawn) sits under Theme
    and works as Theme does: "Units · Metric" (or
    "Imperial") opens a sheet titled Units with Metric ("km, kg, °C") and
    Imperial ("mi, lb, °F"), and a choice applies at once. Until the account
    chooses, the device's region shows selected (imperial in the US and its
    territories, Liberia and Myanmar, metric elsewhere) and nothing is
    written; a choice writes the preferences record, so every device follows
    it. Pressing the option already shown, by click or Space, is a choice
    too, so the region's default can become the account's; opening and
    closing the sheet write nothing. The row has no note, and like the other account rows it prints no
    value before the first load lands.
16. **Who can like and reply.** D16's "Who can like and reply · People you
    follow" is the row, one line, as drawn. The default only reaches
    trackers made after it changes (`docs/MODERATION.md` §2), which its
    sheet says before the choices ("New trackers start with this. Each
    tracker can change it in its own settings."). From 2026-10-20 to
    2027-01-01 the row also said "For new trackers" under its title; the
    owner took the line off (§10.49). While any tracker in your public repo
    uses something else, its sheet offers "Use it for all 10 trackers"
    (those in your public repo).
17. **Hide my rank.** D13's More names "hide my rank". It isn't offered: no
    record can hold it.
18. **"Start any day".** D12's "Start any day · 1.2k joined" needs a rolling
    window. The challenge lexicon requires `startDate` and `endDate`, so a
    challenge says when it starts or how long is left instead ("Starts in 2
    days", "13 days left").
19. **Area order.** Areas keep the store's order among themselves and
    can't be reordered (that needs a lexicon field); the trackers and
    challenges inside one can be, on its page.
20. **Selected and current states** rest on fills under 3:1 (WCAG 1.4.11):
    Segmented's raised segment, and the current TabBar and Sidebar shape. The
    other cues are weight and a text colour change. Open for the owner (the
    P7.3 pass left it to them): add an ink ring, or accept it and record
    that here (`src/ui/README.md`, Known gaps).
21. **Boards and spaces.** A board can't hold a chart of a tracker in a
    private space (the leak rule); boards inside a space are deferred.
22. **Your data.** The download leaves out your replies, and its sheet says
    so.
23. **Leaving a group** you don't own isn't offered for a circle, which is on
    someone's account: its member list is the owner's to change, and Spaces
    has no leave call. An Atmosphere Group has one, and
    its page offers Leave.
24. **Signed-out public pages** (P6.19, §6). What they leave open:
    - Settled on 2027-01-01: a sign-in started from a public page that fails or
      is cancelled at the host comes back to that page, where a toast says what
      happened (the landing and the sign-in say it themselves). One whose link
      had expired or was used already still lands on the landing, since what
      said where it began is gone (`backend/api/oauth/callback.js`).
    - The page the bar carries to `/sign-in` and `/create-account` is router
      state (`from`). A reload keeps it (the browser keeps history state),
      but the sign-in opened in a new tab or from a copied address has none
      and returns to `/`.
    - A device whose saved session the backend then refuses boots with the
      app's chrome around a loading screen (`hadSession()`) before the
      public page draws, as a flow's address does, or draws the page as
      signed in, under the lapsed sign-in's toast (item 5).
    - The preview harness signs in from a public page (the round trip) but
      can't end a session, so no run goes from signed in back to signed out.
    - Opened from someone else's card on a phone, a check-in's meta reads
      "20:12", not "Evening check-in · 20:12" (signed in too): the card
      hands the page its items but not its check-in.
    - Cosmetic: on a link whose handle no account has, the check-in's card
      sits 8px higher than the tracker's (and is 720px wide on desktop to the
      tracker's 840); the desktop Invited rail card insets its heading 20px
      to the Standings card's 24px; a single handle part too long for the
      300px rail breaks mid-word (ListRow's wrap is the fallback).
25. **Accessibility** (P7.3, §8). The pass (axe-core's WCAG 2.0 to 2.2 A
    and AA rules, the accessibility tree and a Tab walk on every screen at
    both sizes in both themes: `scripts/preview/README.md`,
    "Accessibility") ends with no violation and no focus problem. What it
    leaves open:
    - **axe's "needs review" items are false positives,** left as they
      are: `th-has-data-cells` on the week ledger (the check-in's group
      heading, a `th scope="rowgroup"` across the row, which axe can't tie
      to cells; the table reads right row by row), and `color-contrast` on
      the "5/8" ring (its words are `aria-hidden`, the ring is an image
      named with the figures, and it measures 6.8 to 14.8:1), on the
      check-in's "←" key hint (one arrow, `aria-hidden`, 10.4:1) and where
      a background overlaps (a sheet's head, a toast that stays, a hover
      layer the pointer left after a click).
    - **Names that hold their words without starting with them:** a people
      picker's match ("Invite Mira Okafor @mira…", the verb hidden first)
      and the presets and +1 on a tracker's page ("Add 5 km to Run today",
      "Add 1 to Water"). axe passes them: the words are in the name.
    - **The tab bar's and the sidebar's badge** reads "You , 5 new
      notifications": the hidden words follow the word's own box, so a
      reader hears a space before the comma. One run of hidden text, as
      Section and the Ledger use, would fix it.
    - **The desktop toast band** is at least 280px wide, so between 1000
      and about 1240px a brief toast reaches over the end of the main
      column (the ledger's Today, a row's figure) for its moment, and it
      does so at every width on a page with no column marked (Settings,
      You, Trackers, a tracker's page). A toast that stays makes room there
      (item 5), but while the page is scrolled part way it can sit over the
      right end of a sticky Save, which is clear at the page's end, where
      focus reaches it. For the owner: a narrower toast, a marked column on
      every page, or accept it.
    - **The check-in summary** writes no scroll padding for its sticky
      Done. No walk found a stop under it (the summary rarely scrolls), but
      a long one could put a focused row there.
    - **Selected and current fills** (item 20) wait on the owner.
26. **Units** (P8.1; §6 "Units", §7 "Whose units", §10.15). What they leave
    open:
    - **No artboard** draws the Units sheet or the Measures control; both
      are built from the primitives and wait on an owner review.
    - **Below zero.** An amount floors at 0 (the log sheet, the check-in's
      card and a goal's range), so a temperature below zero can't be typed.
      Open for the owner.
    - **The landing's sample week** is free text, so a visitor on imperial
      reads km there.
    - **Two systems don't fit everyone** (D-24's known limit): a UK runner
      pins miles on their own run, but friends' runs still read in km.
    - **A tracker already in a challenge** can still be given a measure
      before its first entry (the lock waits on an entry), and then no longer
      matches a free-text challenge it joined: the public board leaves it out
      (`sql/025`) while your own reading on Home prints its stored metres
      ("47,600 m") rather than the challenge's km. Joining
      refuses the pairing (`utils/challenge.js#compatibleTrackers`); locking
      Measures on a tracker in a challenge is open for the owner.
    - **Goal on.** A form's goal binding select reads "Goal on · Weight"
      (it was "Measures", with the accessible name "What it measures"),
      because Measures now names what a column measures (D-24) and both
      could read "Weight" on one page. Open for the owner.
    - **A total divided by a column** (`weight / reps`) measures nothing
      (`utils/dataset.js#inferRollupDimension`); `weight / 2` still measures.
      Open for the owner if a per-rep weight should read in kg.
27. **Metrics** (P8.2; §6 "Metrics"). What they leave open:
    - **No artboard** draws the tiles, the lines or the editor; they wait
      on an owner review.
    - **Pace and Speed** need a duration column whose unit is a time unit
      (min, h, s); the form editor's duration Unit gives a new one min, so
      a form made in the app offers them. A blank unit is still not read
      as time. Unit words as labels (min, h, s, not Minutes) so they fit
      beside How precise on a phone: open for the owner.
    - **A metric repeating the head** (or the row) shows only in settings.
      Add a metric never starts as one (it takes the next period, then the
      next option, and skips what the list already reads:
      `utils/metricForm.js#addMetric`), so only a metric the owner sets up
      that way hides.
    - **The per-period series** the model works out for each metric (7
      days, 8 weeks, 6 months, 5 years, or 12 months for all time) is drawn
      nowhere yet; an area's page (P8.4) draws its trackers' rows and their
      metrics' lines, not the series.
    - **Someone else's figures** read every one of the owner's entries, and
      past about 100 pages of them say "These figures didn’t load." rather
      than work a figure out of part of the history.
28. **Private fields** (P8.3; §6 "Private fields"). What they leave open:
    - **No artboard** draws a column's Who can see it, the locked input or
      the metric's reading line; they are built from the primitives
      (ChoiceGroup and ChoiceCard, as the tracker's Who can see it) and wait
      on an owner review. The ChoiceCards repeat in every column's card, so
      a form of eight columns carries up to 24. A Select per column is the
      compact alternative, but the not-encrypted sentence must stay visible
      beside A private space, which a Select's options can't carry. Open
      for the owner.
    - **The not-encrypted sentence repeats** beside every column's A
      private space (five times on Strength's How you log it), because it
      must follow every offer of a space (CLAUDE.md, Privacy). The other
      descriptions now show only on the chosen card, which keeps the rest
      of §7's one-sentence rule. A Select per column, or one note for the
      screen, is open for the owner.
    - **The exact words** (the three descriptions, the directional notes
      under a moved column, "The 15 rows already logged keep their Distance
      in the public record. Editing a row moves its Distance to your private
      space." and "… keep their Heart rate in your private space. Editing a
      row puts its Heart rate in the public record.", the unavailable note,
      the two lock lines, the reading lines and "Its name and target stay in
      the public record.", the log sheet's and the page's column lines, the
      columns-follow line, the export and Your data notes, the linked step's
      note, and the stopped line with "Join again to count with another."
      and the rail's "Joined with") await the owner.
    - **Columns follow their tracker to Public** (option (b) of the
      review): a column with no choice of its own goes public with its
      tracker, and the tracker's Who can see it names it. Giving every
      column its own stored choice at create (option (a)) would keep it off
      your profile instead. Open for the owner.
    - **Track this too drops a column's visibility**, as D-20 has a copy
      follow the copier's default for the tracker's, so a copier without
      spaces never gets a column locked to a space they can't write; but
      Duplicate keeps it, since it is your own column copied. Open for the
      owner.
    - **An off-your-profile column in a public challenge.** Built as
      private only: a challenge can't count a private column, and an
      off-your-profile one counts. Whether an off-your-profile column may
      count in a public challenge, whose standings others read, is open for
      the owner.
    - **Names and goals stay public** (D-26): a column's definition, its
      metrics and their targets are in the tracker record. Private
      definitions could come later.
    - **A held-back chart names its tracker.** When one chart of a tracker
      is held back from a board's post and another chart of the same
      tracker is posted, the composer still says the tracker "is left
      out". Built as the brief says (tracker names); naming the chart's
      heading would be more exact. Open for the owner.
    - **Agent access adds no line about private columns.** The sheet's
      count still names every tracker you log by hand; the copied
      instructions themselves tell the agent to leave a private column out.
      Whether the sheet should say so too is open for the owner.
29. **Areas** (P8.4; §6 "Areas"). What they leave open:
    - **No artboard** draws the area page, New area or a tracker's Areas
      choice; they are built from the primitives (TrackerRow, Groups and
      challenges' challenge rows, the screen header, Menu, Empty and
      PrivacyNote) and wait on an owner review, the words with them ("5
      trackers and 1 challenge", "Add trackers to this area", the lock line,
      the counted "1 private tracker hasn’t loaded yet." and "2 private
      trackers aren’t available here.", "You have Water: it joins the
      area.", first run's "They go in two areas: Training and Reading.").
    - **Someone else's areas.** Signed in, someone else's folder permalink
      opens their profile, and signed out an area's address is the
      sign-in (D-22): whether another person's public area becomes a page
      is a later question (D-27).
    - **A template's matching rule.** A template's tracker is one you
      already have when it is live, the same kind and the same name (case
      and spacing aside), and not in a space; "Run" never matches
      "Running", and a private tracker is never put in by name. Open for
      the owner.
    - **A reorder made where the private part can't be read** changes only
      the public folder, so where the part is read its own order wins and
      that reorder is lost (`docs/SPACES.md` "Areas").
    - **First run on a replay** puts its picks in the area that already has
      the template's name rather than making a second; an area left with
      fewer than two of the picks is not made.
    - **An area's heading on Trackers** is a link whose words are the
      heading's own, underlined only on hover (`Trackers.module.css`
      `.groupLink`); whether it needs a mark at rest is open for the owner.
    - **The group descriptors' XP.** Each descriptor folder (a group's name,
      in its space) still scores `XP.folder` on this device, now as its own
      "Circles you named" line, though the levels view never counts a space
      record and space activity otherwise earns none. Open for the owner.
      The part's record key and the folder lexicon's added sentences are in
      `docs/SPACES.md` "Areas".
30. **Workouts** (P8.5 and P8.7; §6 "Workouts", §7 "Workout
    words"). What they leave open:
    - **No artboard** draws New tracker's sport, a workout's columns, its
      page, its log body or its check-in card; they are built from the
      primitives (ChoiceGroup and ChoiceCard, CheckboxList and Checkbox, a
      form's page, sheet and card) and wait on an owner review, with their
      words ("Runs, rides, swims", "Lifts, meals", "This week" over "27.5
      km" and "4 runs.", "Log a run", "Log the run", "No run today",
      "Moving time needs h:mm:ss, mm:ss or minutes.", "Ran 10.2 km in
      52:10").
    - **Heart rate's start** was Public, as every column's is (P8.3). Settled
      by D-35: it has none, and is picked where the workout is made.
    - **Changing the sport** re-words only the default metrics the owner
      hasn't touched (renamed or given a target) and a cadence not yet
      logged; a metric renamed or changed by hand keeps its words
      ("Longest run" on a ride), and a logged cadence keeps its unit (a
      run's spm on what is now a ride). Whether either should follow the
      sport is open.
    - **A pace follows the viewer's system, not the owner's pin**: an
      imperial swimmer who pins metres reads 2,200 m beside 1:44 /100 yd,
      as a form's P8.2 pace already does. Whether a pace should follow a
      pin is open.
    - **Row is a sport and a form's word.** A rowing workout's noun is
      "row" ("3 rows", "Rows this week"), the word a form uses for an
      entry. Open for the owner.
    - **One glyph for every sport** was open here; it is closed by D-37: a
      workout starts with its sport's emoji (`trackerGlyph.js#SPORT_EMOJI`:
      a runner, a cyclist, a swimmer, a walker, a boot, a rower).
    - **Small things the build left as they are.** On desktop at 1280x800
      the tenth kind adds a row to What kind, so From another app sits
      under the Next bar until you scroll. The check-in's Same again row
      names a run "Run", beside any tracker of that name the check-in
      also asks. A plain form's "Row 2" legend on the check-in card sits
      on its dividing line (fixed for a workout's "Run 2" only, since
      fixing it for every form would change their pixels). How you log
      it's lock reads "12 entries already use it", not "12 runs". Each is
      open for the owner.
    - **Routes and imports are P8.6** (§10.31). A manual log asks no
      start time, so a workout row carries no `startedAt` or `endedAt`;
      only imports carry them, keyed by the source's own id and marked
      `auto` (D-28).
31. **Routes** (P8.6; §6 "Routes", §7 "Route words"). What
    they leave open, and what the build decided for the owner to confirm:
    - **No artboard** draws the Routes choice, a route's drawing, the page's
      route under the head, History's small routes, the board tile's, the
      Friends card's, the summary's or the import sheet; they are built from
      the primitives and wait on an owner review, with their words.
    - **A loop that passes its start again mid-way.** The trim first drops
      bad fixes at either end (a stale position, a fix before the GPS
      locked, a 0,0 placeholder) and reads the points in time order, cuts
      500 m along the path from each end, then keeps cutting from each end
      until what is left is also 500 m as the crow flies from every point
      recorded in the first and last 10 points and 30 s, so the stored
      line's ends never sit near the door (in practice it cuts about 550
      to 750 m, still at least 500 m). A loop
      that comes back past the door in its middle (a figure of eight, a
      second lap) keeps that middle: the line still passes the start, drawn.
      Whether a public route should also cut every stretch within 500 m of
      the start is open.
    - **A workout in a space keeps no route in P8.6.** Routes aren't offered
      on a tracker in a space (`workout.js#cleanRoutes` drops them there),
      though a space entry is off the firehose already. Its import writes
      the figures only.
    - **The same workout in two trackers.** Entry rkeys are repo-wide, so a
      workout imported into one tracker reads "Already in Running." in
      another's sheet and can't be picked there. Whether it should move, or
      be copied under another key, is open.
    - **A hand edit keeps `auto`.** Editing an imported row by hand keeps it
      marked as imported (History's "Imported"), where a connected entry
      edited by hand drops `auto`. A re-import over a hand edit rewrites the
      figures from the file but keeps the note, the title and the photos
      added since, the row's own `backfill` and its route where it is
      (routes already saved stay, whatever the setting says now).
    - **An import scores as an automatic entry.** An imported workout is
      `auto`, so its day earns half what a run logged by hand does (D-46).
      One that started more than 48 hours before it was imported
      (`backfill`, a watch archive) earns nothing, not even its active day,
      as a connected tracker's history doesn't (`leveling.js#deriveStats`,
      the `trackerapp_levels` view). Whether an imported workout should
      score as a hand-logged row is open for the owner. Changing it would
      change both `leveling.js` and the levels view, which must match (the
      XP parity contract).
    - **The OG card's line is the tracker's colour** (D-28 decision 3 draws
      the route in its colour). Since D-44 the tile it sits in wears that
      colour's tint too; the card's text stays ink.
    - **Someone else's tracker page draws no route**, public or not; their
      public route is drawn on the Friends card and Activity only. Whether
      their page should draw it is open. Your own tracker kept off your
      profile with routes Public still draws its public route on your own
      Activity page (`fieldPrivacy.js#broadcastRoute` refuses only a space):
      the route is in the public record either way.
    - **The post's card draws one route at most**: two routed answers, or
      two routed rows in one answer, draw none.
    - **The snapshot's size.** A public route in the entry and a private one
      in the part are both in the owner's snapshot on this device (a few KB
      each, at most 7,200 characters), so hundreds of imported workouts add
      a few hundred KB to it. It is kept in IndexedDB, a row per tracker,
      so they slow only the writes of their own tracker. Whether old routes
      should be left out of the snapshot and read on demand is open.
    - **Import is an app overlay** (`import`), so a sheet holding workouts
      read from files holds a waiting app update, as the log sheet does.
      The page's route waits with a skeleton only while the private parts
      load and the tracker has an imported row; any other wait draws
      nothing in its place.
32. **Sign in and accounts** (P9.1; §6 "Sign in and accounts"). What it
    leaves open:
    - **Reminders reach one account per browser.** The backend keeps one
      owner per push endpoint (`sql/024`), so with two accounts signed in
      here only the one that last turned a reminder on gets them; turning
      one on as the other moves the subscription. A reminder opens its
      check-in in whichever account the app is in. Per-account endpoints
      would need the backend to key a subscription by endpoint and DID.
    - **Signing out of another account keeps its queued writes.** Its
      snapshot, check-in times and spaces cache go, but a change it couldn't
      send stays in this device's outbox, keyed to it, and drains when it
      signs in here again. Forgetting it does drop them, after saying how
      many there are (D-32).
    - **A switch reloads.** Every per-account cache is keyed by DID, so the
      page reloads into the other account rather than swapping stores in
      place; a switch lands on Home (the sign-in page's Welcome back lands
      on the page it was opened from).
    - **No account limit is said.** The device keeps twelve; past that the
      oldest signed-out one is dropped without a word.
    - **The host's name is a lookup.** "Continue at …" names the
      authorization server the account's PDS points to
      (`/.well-known/oauth-protected-resource`), Bluesky's PDSes as
      bsky.social; when that read fails it names the PDS's own host, and
      with neither it reads "Continue to your host".
33. **Pace toward a goal** (P9.2; §6 "Pace toward a goal", §7 "Pace
    words"). Settled since P9.2 shipped: a total or a count can count from
    a date (`countFrom`) and Start again renews a plan, so "24 books by 31
    Dec" runs again next year; a checkpoint reached toasts; the pace shows
    on Trackers' rows, the board's tiles, Home's rows and the check-in;
    checkpoints can be dated without By when and added from the page as
    they come. What it leaves open:
    - **Someone else's tracker** and the public page show neither pace nor
      checkpoints (their entries are read only for metrics).
    - **No artboard.** The bar's mark (a tick across the bar, past its
      edges), Start again's line and every word wait on an owner review.
    - **"How the goal changes"** was read as checkpoints shaping the plan.
      A history of a goal's own edits (its target raised in March) is not
      kept: an edit rewrites the goal, and the plan keeps its start; Start
      again's Undo is the one way back.
    - **At this rate** is the rate since the start carried to the date,
      not a recent average, so a slow start weighs on it for long; where
      it would contradict the pace it is left out rather than explained.
    - **A missed checkpoint re-anchors the line** at where the goal stood
      on its day, so being on pace after one means keeping up from there;
      its row keeps saying what it missed. The other reading (still
      behind by what it missed) is one line to change in
      `goalPace.js#goalPlan`.
    - **Counting from a date is the owner's choice**, not a default: a
      preset's dated goal counts everything, so days logged before a
      tracker existed (back-dated) still count; Start again and a copy
      turn it on.
    - **A challenge's pace** counts from nothing at its start (it counts
      its window) and takes no checkpoints.
    - **This year** (P9.4; the owner asked for yearly goals with no date
      to pick, the rest are defaults). It is a choice of Counts, not "a
      year" beside a day, a week and a month: five don't fit that row on
      a phone, and a year here does not start again by itself. So a total
      that starts on "a week" is two presses from it (in all, then This
      year), and one press for a count, and none for Books and Films.
      Open: whether a year should renew by itself (now Start again on
      its page, one press, with Undo); the 12 Books and Films start on;
      whether a reading should have "by the end of the year" as a pick;
      "this year" picked in December is the few days left of it. Not in
      the iOS app (iOS spec 00's I-151).
34. **Books and films** (P10.1 to P10.3; §6 "Books and films"). What they
    leave open:
    - **TMDB.** A film is found through Wikidata (its TMDB and IMDb ids, no
      key, no fee), so it draws without a poster. TMDB's API is free for
      non-commercial use with its attribution; commercial use needs an
      agreement with TMDB, so posters wait on the owner's call.
    - **TV and books in Popfeed.** Popfeed keeps shows, episodes, books,
      games and more in the same diary; Films counts only films and the
      sheet only finds them. Books goes to Bookhive alone.
    - **A book is not a card.** A finished book or a logged film reaches
      Friends only as the count's entry, as any connected tracker's does:
      no title, cover or review is drawn there (the feeds read
      this app's records, not Bookhive's or Popfeed's), and posting one to
      Bluesky is left to those apps. Counted history (`backfill`) stays
      off the feeds.
    - **Bookhive's catalogue only.** A book Bookhive can't find can't be
      added here (an invented `hiveId` is dropped by Bookhive); add it
      there and it shows here.
    - **Read each time.** The shelf and the diary are read from the
      network when the page opens (at most 4,000 records, "Only your
      latest 4,000 show here."), not kept for offline; the count is kept
      as any connected tracker's.
    - **Another device's edits** land on the next read; a write made from
      a stale sheet is refused by `swapRecord` and says to try again.
35. **Scroll edges** (§5 "Scroll edges"; not drawn). The artboards draw
    every screen at its top with nothing cut, so where a page runs on
    under a bar, or a box scrolls, the fades and the arrow are this
    spec's. The arrow was a 44px round button floating above the bar until
    2027-01-01; it sat on whatever was there (a colour swatch, a field), so
    it is a tab on the bar's edge now. The arrow is a pointer's shortcut: it is `aria-hidden` and out
    of the tab order, since a keyboard scrolls with focus and a screen
    reader reads on, and it never takes focus when pressed. The sidebar
    and the popups that drop over the page (a search's results, the
    handle's accounts) don't fade: a mask would cut the shadow or the
    rule they draw outside themselves.
36. **Delete account** (§6 "Delete account"; D-32). No artboard draws the
    row, the page, its confirmation, what is drawn while it goes on, or Done:
    they are made of the Settings pages', a sheet's and a flow's own parts.
    What is left open is in `docs/design/account-deletion.md`: §18 (what it
    can't do), §19 (the owner's) and §21 (what nobody has seen).
37. **Health trackers ask** (§6; D-35). No artboard draws an unanswered Who can
    see it, first run's and New area's "Choose", or the sheet before a copy.
    D0b draws Weight and Mood starting Off your profile ("Suggested for
    mood"), and D10 draws Off your profile as the default; §6 wins. What it
    leaves open: the words are English only, so a tracker named in another
    language isn't recognised; a form's own columns aren't read (a "Pulse"
    column on a plain form starts public, as any column); and nobody qualified
    has looked at the Public default against data protection law (D-35).
38. **Bluesky follows and blocks** (P13, D-36). Not drawn. First run's profile
    step ends with "Your Bluesky follows and blocks": two choices in one
    card, "Follow who you follow there" and "Block who you block there",
    each with its count ("3 accounts, 2 here so far"), both on at first; one
    with nobody behind it is left out. The hint under them says what a
    change does from then on, and, while follows are on, that people here
    are told. While the lists are read one line says so; when they can't be,
    or nobody is on them, or the server can't count them yet, the step says
    nothing. Settings (not You) has the same two in a sheet, Bluesky follows
    and blocks, after Blocked accounts ("On", "Follows", "Blocks" or "Off"),
    each applying at once, with the line that the settings are public and
    list who you unfollow or unblock only here. Undoing one Bluesky still has
    says so in its toast ("Unfollowed Priya Nair here. You still follow them
    on Bluesky."). Blocked accounts lists those who are here and counts the
    rest in one line. Friends' "You follow them on Bluesky" card has nobody
    left to offer while follows are on: they are in Following (its Follow
    all is this setting's follows, D-56, §10.63). Left open: whether both
    should start on.

39. **Emoji and any colour** (D-37; §3.3, §6 "Emoji and colour"). No artboard
    draws the emoji tiles, the two sheets, the colour field or the Any colour
    circle; they are built from the sheet's, the swatches' and the fields'
    own parts. What it leaves open:
    - **An emoji looks different on each platform.** It is drawn in the
      device's own emoji face (Apple's, Google's, Microsoft's), so the same
      tracker is not pixel for pixel the same everywhere, and an emoji newer
      than a device's font draws as an empty box there. The list is Unicode's
      as `src/constants/emojis.js` was built (`npm run build:emojis`).
    - **No skin tones.** The sheet offers each emoji once, in its default
      form. A record holding a toned one draws it as it is.
    - **A colour may be drawn a shade off.** About a quarter of all colours
      are darkened or lightened a little so words read on them (§3.3). The
      sheet says so; the record keeps the colour as picked.
    - **Other apps and the iOS app.** A hex in `color` is within the lexicon,
      but a reader that knows only the six names draws it as it can. The iOS
      app draws it as itself since plan P14.4; a build from before that draws
      the nearest of the six (grey for a near-grey, very dark or very pale
      one) and line glyphs, so a tracker can be one colour on the web and
      another there. Its colour sheet is the system's picker, not
      this one's field (iOS spec 00, C-287).
    - **Trackers made before** keep no emoji in their record until their
      owner picks one, and are never asked.
    - **Someone else's colour is theirs.** A profile, a feed card and a
      challenge draw another person's tracker in the colour they picked.
    - **A link preview** (D-44) draws a tracker's tile in a custom colour's
      derived light roles. A composed post's card carries no emoji: its
      params don't say its tracker's (`docs/OG.md`).
    - **axe's "needs review"** on the emoji sheet's nine group buttons
      (`label-content-name-mismatch`): each shows an emoji and is named by
      its group ("Smileys"), as an icon button is.

40. **Trackers opens on the board** (D-39). The artboards draw the list as
    the Trackers tab's page (D4) and the switch as List | Board. What it
    leaves open:
    - **The switch's order** is as drawn, so the view you arrive on is its
      second word.
    - **The addresses** didn't move: the place's own page is
      `/trackers/board`, and `/trackers` is its other view, the list.
    - **Archived trackers and New area** are on the list only, one press
      from the board ("See them in the list" when every tracker is
      archived).
    - **The iOS app** opens the board the first time too, and the view its
      scene last showed after that: there the switch is state, not an
      address (iOS spec 00, C-307).
41. **Terms and privacy, and Email** (§6; D-40, D-41). No artboard draws the
    step or the sheets; they are made of the sign-in pages' column, a privacy
    note, a checkbox and two choice sheets. What they leave open:
    - **The step is not a lock.** It asks only on what this launch's session
      check said, so offline, or when the read fails, the app opens without
      it, and asks at a later launch.
    - **"Updated terms and privacy" has never been drawn**: it needs a second
      version of the terms, and there is one. Its words are checked
      (`check-terms`), its page isn't shot.
    - **The two choices have nothing behind them until Resend is connected**
      (`docs/SETUP.md` §9a): a yes is kept for when something sends.
    - **No way in the app to have the address not kept.** That is by D-41;
      the policy says to ask through Contact (`docs/EMAIL.md`).
    - **People signed in before** see no email rows until they sign in
      again, and nothing tells them so.
    - **A failed read looks like no address.** When the address can't be
      read (offline, the server down) Settings draws no email rows rather
      than saying they didn't load.
    - **What the host's page says** about the email permission, and whether
      a person can decline that one line there, has not been seen on a real
      host.
    - **iOS** has both since 2027-01-01 (plan P17.3), not in a build yet.
    - **The words** on both, and the policy's lines, have had no legal
      review.
42. **The app's mark** (§3.2a; D-42). The artboards draw the earlier mark, the
    ink tile with a white dot and its halo (D0a's brand, the sidebars of
    DD1, DD3 and DD5), at a corner radius of a third. The mark is D-42's
    sheet on its paper, at 22.37%; its place, its size (34px, 30px in
    first run's top row) and the name beside it are the artboards'.
43. **Free limits** (§6; D-43). No artboard draws them. What they leave open:
    - **Which trackers stay usable** is by age alone, so using a newer one
      means archiving older ones. Nothing lets you pick, which would take a
      record of its own.
    - **No notice when a limit starts to apply** to an account already past
      it: its trackers say so where they are, and the Support card on You
      and Settings counts them (§10.52); nothing else does.
    - **The end of support** is said on the Support sheet and the Support
      card in those 30 days, nowhere else.
    - **Group size** (D-43, "Open").
44. **Link previews** (§6; D-44). No artboard: the owner picked the Board
    from three drawn options, and the cards are made of the board's tiles.
    What they leave open:
    - **Unseen in a real service.** Deployed, the routing of link readers
      and the cards for real records work when asked from outside
      (`docs/OG.md`, "What the first deploy showed"). What Bluesky, Slack,
      Discord and iMessage make of a page is unseen until a link is pasted
      into each ("What only a deployment can show"; plan P19.2).
    - **A text's cut can come a word early.** A bio or a name with a word
      led by `@`, `#` or `-` is laid out word by word and cut by the
      faces' own widths; past ASCII a width is a guess on the wide side,
      so such a text can lose a word it had room for.
    - **A group's card says only its handle.** The option the owner was
      shown said "24 members"; a group's name, about and members are not
      public, so it can't.
    - **A preview can't be recalled.** Setting a tracker to Off your
      profile stops new previews within the hour; a service that already
      drew one keeps it. Nothing in the app says so beyond the public
      record sentence.
    - **"This week" is UTC's**, and figures are in the owner's saved units,
      else metric: a server has neither a zone nor a region to go by.
    - **Emoji are Twemoji**, fetched when a card is drawn, not the reader's
      own; a card draws without any when they can't be fetched.
    - **A composed post's card is plain**: white, no emoji. Its params don't
      carry its tracker's colour or emoji (plan P19.3).
    - **Share on a profile** gives the profile's own address, with no
      referral code (the owner, 2027-01-01): short, and its card has the
      trackers.
    - **Every other link the app gives** is a page's own address too, with
      `?ref=` and nothing else (the owner, the same day; `docs/OG.md`, "The
      links the app gives"). A pasted invite has an address and a card of its
      own since D-78 (§10.90).
    - **Sharing a tracker or a log** is behind the three dots since P19.7 (§10.98).
    - **Feedback's cards** (plan P19.6) are drawn over the harness's board
      only: the real one has no feedback yet. What is finished is left off
      the board's card, as off the page's Active, and a piece's card keeps
      the kind's emoji for the three kinds the app offers, else a speech
      bubble. All defaults.
    - **The leaderboard keeps the app's card**: it names people, and only
      someone signed in sees it.
    - **The index is nearly empty**, so most real cards will be the kind
      with no figure until it fills.
    - **iOS** gives the same links (iOS spec 06, 13).
45. **From your other apps** (§6; D-45). No artboard draws the section in
    first run or the rows in New tracker. What it leaves open:
    - **First listens only.** New artists and New albums (D-45 §11) count
      a name the first time it shows up, by name and among the last 4,000
      or so plays. Nothing counts how many different artists a week held,
      and nothing suggests genres.
    - **A capped first import.** The 30 days are read at most 40 pages deep
      (about 4,000 records), so a very heavy listener starts with fewer
      whole days. The settings' row names the first day reached; nothing
      else says it.
    - **No word on a failed read.** Offline, or when the account's host
      doesn't answer, the suggestions are simply absent, in first run and
      in New tracker alike.
    - **iOS** has them since 2027-01-01 (iOS spec 00, C-314), not in a build yet.
46. **Someone else's tracker's tile** (Discover, a profile's Trackers; the
    owner's review of 2026-12-31). D15 draws the name at 15px over the
    figure, with no emoji and no menu; the More menu was then put in the
    title row's text slot, where a 44px button on a baseline pushed the name
    down and left the dots short of the edge. Built instead (§5 `Tile`): the
    tracker's emoji on a surface chip (D-37), More level with it, the name
    at 19px display, and whose it is with Track this too held at the foot.
    A tile with its action is 30px taller for it (212px on a phone, 216px
    on desktop). Signed out, where a tile had no menu to make room for, it
    is 54px taller (160px and 164px), so a phone shows four tiles above the
    bar where it showed six. The boot screen's profile draws the chip too.
    The iOS app draws the same tile (iOS spec 10 §9.9, 13 §5.6).

    **On Discover a tile says only what kind of tracker it is** (the owner,
    2026-12-31): "An amount", "A count", "Yes or no", "A rating", "Time
    spent", "Notes", "A form", "A workout", "A project", "A game"
    (`friendsProfile.js#discoverTile`, over `kindWords`). It printed the
    goal after the kind ("An amount · 20 km a week", "A project · 9 steps")
    and the tracker's description under it; both are gone from the tile,
    since they are how one person set theirs up, not what you would be
    copying into a list of strangers' trackers (the goal phrase's code,
    `goalPhrase`, stays: a link preview's tracker card says it, §10.44).
    Track this too
    still copies the goal and the description with the rest; they show on
    your copy. A Discover tile is 202px on a phone and 206px on desktop,
    each one the same height. A profile's tiles are unchanged: they read
    their owner's public figures, and a tracker with none says its
    description.

    **A press on a Discover tile opens its sheet** (the owner, 2026-12-31;
    `screens/friends/DiscoverSheet.jsx` over
    `friendsProfile.js#discoverDetails`; a dialog on desktop): what Track
    this too would copy, said before you copy it. Its head is the
    tracker's emoji and name. Then its description as written, and rows:
    Kind ("An amount", as the tile says it), Goal as someone else's tracker
    page says it ("20 km a week", "No goal"; a project has none), and how
    it is set up, each a list of names under its label: a form's or a
    workout's Columns, a clock's Categories, a notes tracker's Choices; a
    project says how many Steps it has. The last row is Whose it is, the
    handle, which opens its owner's profile. Under the rows is the one
    line on what a copy takes ("Track this too makes your own copy: the
    same setup, none of their entries."), and at the foot Track this too,
    which closes the sheet, makes the copy and says so in the toast, as
    the tile's does; once you have your copy it is Tracking it, the way to
    it. While your trackers haven't loaded the action holds as the tile's
    does, the line says why, and the sheet stays. Everything in it is the
    tracker's public record: nothing of its owner's entries, and a column
    kept in their private space is named, since its name is in the record
    and comes with the copy (the owner is told so where they choose it,
    `FIELD_PRIVACY_NOTES.private`). The whole tile is the press (its name
    is the button: "Run by @jonasberg.bsky.social, An amount. See what it
    tracks"); the dots and Track this too keep their own.

    **A profile's tile opens it too** (the owner, 2027-01-01; it opened
    nothing, since its figures are already on it). The same sheet, without
    Whose it is: the page is that person's profile, and the row would lead
    back to it. The tile keeps its figure, or its quoted note or
    description, and its button is named with the figure ("Run, 32.1 km this
    week. See what it tracks"; "Garden log. See what it tracks" where the
    tile says words, which are too long to be a name). Signed out it opens
    as well and only reads: no Track this too, and no line about a copy.

    What the sheet leaves open:
    - **axe's "needs review" on a signed-out profile on a phone**
      (`color-contrast`, ten nodes) is §10.25's false positive, where a
      background overlaps: the third row now runs under the bar, so axe
      can't read the colour behind those tiles' words or, through the
      bar's fade, behind the bar's two buttons. The same tiles pass on
      desktop, where nothing covers them.
    - **The Trackers board's own tiles** (D5, DD3) still lead with their
      figure and chart and draw no emoji.
    - **The sheet doesn't reach the tracker's own page** (its metric tiles,
      read from its owner's entries), on Discover or on a profile. It
      doesn't say a tracker's unit where no goal does, a rating's range, a
      game's scorecard or a project's steps by name, and it has no Report
      (the tile's dots have it).
47. **A profile's Follow row on a phone** (the owner's note of 2027-01-01).
    D15 draws the whole head, Follow and Share with it, 22px in from both
    sides, over tabs and tiles that sit 16px in; the build had the head
    22px from the left and 16px from the right, so the row matched neither
    the artboard nor the boxes under it. Built instead: the head's words
    (the picture, name, handle, bio, chips and counts) stay on the title's
    line, 22px in, as every page's heading does (§3.5), and the
    Follow row is a row of boxes, so it keeps the 16px gutter on both sides
    with the tabs and the tiles. Desktop, where the head has no inset, is as
    it was. The page's loading shape follows, and its tabs and tiles no
    longer run 6px past the right gutter.
48. **A private space in first run** (§6 "Health trackers ask"; the owner,
    2027-01-01: first run's last step offered only Public and Off your
    profile). D0b draws two words in each menu; where spaces work there are
    now three. Nothing draws the lock line under the step's words. What it
    leaves open:
    - **The words** (`firstRun.js#SPACE_MEANS`, and the sentence about
      check-ins) have had no owner review. The not-encrypted sentence is
      D-8's.
    - **One line for every menu**, shown whether or not a space is chosen,
      because it must stand beside every offer of a space and a Select's
      options can't carry it (§10.28). With it the step is a lock line
      taller.
    - **Only your own space.** A group's space isn't offered: first run
      makes trackers for one person.
    - **No pick starts in a space**, whatever the account's setting, and a
      health pick still starts on "Choose": a space can't be left later, so
      it is always a press.
    - **Not on a real host.** Checked against the harness's fake host only.
    - **iOS** has it since 2027-01-01 (iOS spec 00, C-315), not in a build yet.
    - **Who can see a check-in** (the same day, later: the owner's phone
      shot of the step with Books alone, which said check-ins are public
      with no check-in made and gave Books two words with no reason). D0b
      draws the line about check-ins under the times whenever a time is
      ticked; it now follows the check-ins the step really makes. The
      check-in's own row is new, and not the owner's ask in so many words:
      D-50 says a check-in can be private "when it is made", and first run
      made one without asking. Left open: the row's words ("Evening
      check-in"), its place (first in the list, so it sits by the sentence
      it answers; after three picks it was under the fold on a phone), and
      the lock line's two forms have had no owner review; the row shows only
      where this sign-in can keep a private check-in, so an account whose
      sign-in can't yet sees the step as it was; Books' reason shows only
      where spaces work, since elsewhere no menu has a third word to miss.
      In the iOS app the line follows the check-ins and Books says its
      reason; the check-in's row is not there, as it has no private
      check-ins (iOS spec 00, I-148, I-153).
49. **The badge beside your name, and one-line settings rows** (the owner's
    notes of 2027-01-01, with a phone shot of You). D16 draws no worn badge
    and no line under any row.
    - **The badge you wear** came after the name as a box of its own, so
      beside a name that takes two lines (a phone's name column is about
      200px) it went onto a line to itself, between the name and the handle.
      It is now part of the name's line of text: a no-break space and the
      badge follow the name's last word and are held together, so the last
      word and the badge wrap as one. The head with a badge is the head
      without one, but for the badge. What it leaves open: a name with room
      for itself but not for the badge too puts its last word on a second
      line; a last word too long for a line breaks where it must, and the
      badge follows its last piece. Not in the iOS app, whose badge still
      takes a line to itself under a name of two lines (iOS spec 00, I-144).
    - **One-line rows.** Two rows had a line under their title: "For new
      trackers" under Who can like and reply (§10.16) and "Check-in records
      stay public." under Show my streak on my profile (D-10's sentence).
      Both lines are gone, so every settings row on You and on Settings is a
      title and its value. What each said is in the sheet the row opens: the
      first before the choices, the second under them ("Check-in records are
      public, so anyone can still work out your streak."). The iOS app
      follows.
50. **A choice card with a title alone** (the owner's note of 2027-01-01,
    with a phone shot of New group's Who can join). D9's rows are 62px or
    more: a title over a description. The build kept 62px for a row with no
    description too and stood its title at the top, so the description's
    room was left empty under it. A row with a title alone is now 50px
    (`--row-h-min`), the dot and the title centred; a row with a description
    is as it was. It reaches every such row: Who can join (New group, and a
    group's own sheet), a match's result, and a settings sheet whose choices
    say nothing more (Vibrate on a tap). The iOS app follows.
51. **A page under You goes back to where it was opened** (the owner,
    2027-01-01, with a recording: Home's bell opened Notifications, the You
    tab lit up, and "‹ You" then went to You, not back to Home). Not drawn.
    Notifications, Check-ins, Achievements and Settings' pages (Blocked
    accounts, Private spaces, Invite friends, Delete account) are reached
    from more than one page, and their way back used to return only to You
    or Settings; from anywhere else it was a link up to You. Built instead
    (`hooks/useYouBack.js`, `app/nav.js#YOU_PARENTS`, `openerOf`, `placeOf`).
    Since D-63 You opens Notifications (its bell) and Achievements (its
    Badges), and Settings the rest, so Check-ins opened cold goes up to
    Settings:
    - **Back goes back.** Whenever the app pushed the page, the way back
      pops to the page it was opened from. It names that page where the link
      that opened it said which: "Home", "You" or "Settings". From anywhere
      else (the level toast on a tracker's page, a tracker's Asked in) it
      reads "Back" alone, with no "Back to" for a screen reader.
    - **Opened cold** (a shared link, a visit's first page) it reads its
      parent, "You" or "Settings", which takes its place, as every other
      sub-page's does.
    - **It stays in the place that opened it.** Opened from Home's own page
      it is shown in Home: the Home tab (the sidebar's row) stays lit, the
      lit tab pressed goes back up to Home, and the You tab is another
      place. From You or Settings, cold, or from a page that didn't say, it
      is You's, as before. A page opened from it is where its address says
      (a notification's profile is in Friends), and Back from that returns
      to Notifications still in Home.
    - **What says Home**: the bell, Home's "Check-ins are paused" row, and
      code that opens one of these pages while Home shows (the level toast's
      See it: `nav.js#fromHere`).
    What it leaves open:
    - **Notifications is still a page, and the bell is only on Home and You.**
      A sheet over the page you are on was weighed and not built: its lines
      lead to other pages, and Back from one should return to the list. A
      bell on Friends, or on every place, is the owner's to ask for.
    - **The tab changes when you go further in** from a page kept in Home
      (Check-ins, then one check-in's setup, is You's), as it does from Home
      to a tracker.
    - **The other sub-pages keep one parent's word** whatever opened them
      (a tracker opened from Home reads "Trackers" and goes back to Home):
      `nav.js#useBack`, as before.
    - **Not in the iOS app** (iOS spec 00, I-145): its bell still opens
      Notifications on the You tab, and Back there still shows You.
52. **Support the app: the card, the link and the sheet** (§6 "Free limits
    and Support the app"; D-47; the owner, 2027-01-01, from a phone shot of
    the old sheet: the link was buried under Settings, and the sheet had no
    price and little to look at). No artboard draws any of it. D16 has no
    card under the badges and DD1, DD3 and DD5 no link over the sidebar's
    account; both are additions. What it leaves open:
    - **The words** (`utils/supportPitch.js`) are a first draft. The owner
      read the first words once and had them changed (they opened on "No
      ads", which read as a perk); "not by ads or by selling your data"
      stands on the privacy policy ("We don’t sell your data, show ads"), and
      `check-support` fails if that line leaves the policy. "Paid for by the
      people who use it" says how the app means to pay its way, before
      anyone has paid.
    - **The price is Stripe's own**, the amount and currency of the two
      prices the backend is set to, read at most every ten minutes. Where
      Stripe's Checkout shows a local currency (Adaptive Pricing) or adds
      tax, the amount paid can differ from the one on the button; the line
      under the buttons says tax may be added, and nothing says a currency
      may change. A price the sheet can't say in a few words (tiered, metered,
      pay what you want, archived) is left to Checkout, as before.
    - **A button for each plan, Monthly the primary**, the smaller ask, with
      Yearly under it. The build first had the plans as a radio group over
      one button; on the owner's phone (Safari, its bar at the foot) the
      yearly plan sat under the fold and the button named the monthly one,
      so the second price was never seen (2027-01-01). The foot holds two
      buttons and a line, about 170px, so on a short phone the badge's
      preview is what scrolls. A year's saving is the small line of its
      button.
    - **No link on a phone outside You and Settings.** The tab bar has four
      places and Home says nothing about support (D-43: nothing while there
      is room), so on a phone the card on You is the way in.
    - **The card shows to everyone who isn't a supporter**, with room or
      without, every time You opens. Nothing dismisses it.
    - **With no free limits** (the server sends none) the card has no slots
      and the sheet's card only the badge: there is less to show.
    - **The badge is a mark** where the build had D15-sized chip with the
      heart and the word (the owner, 2027-01-01: "more like a badge", with a
      sheet behind it). No artboard draws a supporter badge at all. On a
      profile it moved from the chip row to after the name.
    - **Hovering says the word, a press opens the sheet.** The owner asked
      for the sheet on a hover or a tap; a dialog that opens on hover would
      open each time the pointer crosses a feed, so on hover it is the
      browser's own tooltip, which waits a moment and doesn't show on touch.
    - **A leaderboard row's mark isn't pressable**, since the row is a link:
      the sheet is a press away on the profile.
    - **Seen deployed once**, by the owner on a phone (2027-01-01): the
      monthly price read from Stripe ("$2.99 a month") and the free limits in
      use. The two buttons, the yearly price and Checkout itself have been
      seen only in the harness, with sample prices (`--prices`).
    - **Not in the iOS app** (iOS spec 00, I-146), whose sheet has StoreKit's
      prices, whose row stays where it was and whose badge is still the chip.
53. **Search and commands, and the keys** (§6, §8; D-49). No artboard draws
    either sheet, the sidebar's Search or a key hint in a list row. What it
    leaves open:
    - **No way in on a phone.** Under 1000px nothing on screen opens it:
      the tab bar has no fifth place and no page header has room for a
      search everywhere. The chord works there with a keyboard (a tablet),
      and the sheet is drawn. Where a phone's button would go is the
      owner's to say.
    - **D-49's details are defaults**: the name, the keys (`G` then a
      letter, `L`, `?`, `E` and `H` on a tracker's page), what is listed
      before a search and in which order, the caps, and that nothing
      destructive is listed. None has had the owner's review.
    - **No entries, notes or people you follow in the search.** It finds
      what has a name: trackers, areas, boards, check-ins, challenges,
      groups, places. A journal's text isn't searched.
    - **No recents and no ranking by use.** The same search gives the same
      list on every device.
    - **No keys for moving through a list** (`J` and `K` on Trackers or
      Friends), and none in a flow but the check-in's.
    - **`G` then `T` opens the board** (D-39), not the list; the list is
      "Trackers as a list" in the palette.
    - **The platform is read from the browser** (`⌘` where it says Mac,
      iPhone or iPad, else `Ctrl`); an iPad with a keyboard that reports
      itself as a Mac is right by the same answer.
    - **People search asks `typeahead.waow.tech`, then Bluesky**, as Find
      people, invites and the sign-in do (since later the same day; it was
      Bluesky's alone). The first knows every Atmosphere account, so one that
      isn't on Bluesky can be found by name; the second is asked where the
      first fails or finds nobody. The words still say Bluesky ("Find “x” on
      Bluesky", "No one on Bluesky matches “x”."): whether they should say the
      Atmosphere is the owner's.
    - **The sidebar is 52px taller.** With Search, the next check-in,
      Support the app (D-47), the account and the sync words all drawn, the
      column needs about 670px; a shorter window scrolls it, with room kept
      for a focus ring at either edge (`scroll-padding-block`). Whether
      Search should give way on a short window is open.
    - **Not in the iOS app** (iOS spec 00, I-147), which has the system's
      own search and shortcuts (Spotlight, App Intents).
54. **What the private space keeps** (D-50, the owner, 2027-01-01). Not drawn.
    What each surface says and does:
    - **A check-in's setup** (D12) has Who can see it after the name, only
      where this sign-in can keep one: Public ("Anyone can see when you check
      in and what you skip. The times you set aren’t public.") and A private
      space ("Only you." then the not-encrypted sentence). Where it isn't
      offered, Public's sentence stands at the foot of When it asks, as before.
      Changing it on one that exists says what follows, in one line: "Mood
      leaves this check-in." and "Past check-ins stay public."
    - **Ask about** lists your private space's trackers; in a public check-in
      one is off, "Private, so only a private check-in can ask about it".
    - **A private check-in** reads "· private space" on Check-ins. A private
      tracker's card wears the lock and "Private space", and the summary says
      whose answers are kept there, with the not-encrypted sentence. It offers
      no share, and counts in your streak and badges.
    - **Your times and settings sync without a word.** Nothing on screen says
      where a setting is kept: Settings is as it was.
    - **Boards.** New board says where it goes: "Kept in your private space."
      with the not-encrypted sentence, or the off-your-profile line as before.
      Add a chart lists private trackers; picking one for a public
      board says "This moves the board to your private space." Share on a board
      there leaves the private trackers out, as it always left out what isn't
      public.
    - **The running clock** on a private tracker no longer says "Only on this
      device", except a group's.
    - **Photos** are offered on an entry of a tracker in your private space as on
      any other. Shown, they need a connection.
    - **Private spaces** lists the check-ins and boards kept there after the
      trackers.
    What it leaves open: the words have had no owner review; the check-in's
    times still have no line saying they sync; nothing tells an account when
    the private choice becomes available; nothing here has met a real host; and
    the iOS app has none of it (iOS spec 00, I-148).
55. **Trends and Insights** (§6; D-51). No artboard: the owner picked from a
    mock-up of seven boards (a tracker's page on a phone and on desktop,
    Insights on both, a challenge, a group, and a sheet on who sees what),
    and the build follows it but for these, each a default of D-51's:
    - **The scope is a Select on both sizes.** The mock-up drew chips on
      desktop; an account's areas and check-ins don't fit a row of them.
    - **The range switch sits beside the Trends heading on desktop**, under
      the figures on a phone, so the third figure never wraps under it.
    - **Other people's lines are grey**, told apart by the readout's order
      and never by a colour each: eight colours on one chart can't be told
      apart by everyone, and status is never a colour (§3.3).
    - **Together is part of a group challenge's How it’s going**, not a
      page of the group's own.
    What it leaves open:
    - **No real index rows.** A public challenge's lines and Insights were
      seen only over the harness's fakes (`--social`), never over what the
      consumer has indexed.
    - **A challenge's lines cost one more read**, at most 4,000 entry rows
      for eight people; past that nothing is drawn but yours.
    - **Seen together is out for now** (the owner, 2027-01-01, before
      this went in). It set one tracker's days against the days with and
      without another, two Selects and two bars, always saying that they
      move together, not that one causes the other, and nothing before 5
      days a side; a tracker's Compare in Insights opened it. It was built
      and checked, then taken out in one commit (plan P26.8 names it), so
      Insights is three figures, What changed and Your week, and a
      tracker's Trends has one way on.
    - **A unit typed as a word** reads as typed ("1 films"), as the rest of
      the app prints it; only a change of exactly one drops it ("1 more").
    - **Nothing for a project**, whose steps aren't days, and no lines for
      an average, a limit or a range.
    - **A circle's lines are totals only**, and a member whose host
      didn't answer is named as missing rather than drawn.
    - **No export of a chart** as a picture, and Share to Bluesky is the
      boards' (D-4), reached through Keep on a board.
    - **The words** have had no owner review beyond the mock-up's.
    - **Not in the iOS app** (iOS spec 00, I-149).
56. **The consistency pass of 2027-01-01** (an audit of every screen in both
    themes and sizes with the harness's sample accounts; its 3 High and 16
    Medium findings, mended in one branch). None of it is drawn. Where it
    departs from an artboard the build wins until the owner says otherwise.
    - **Scroll hints** (§5 "Scroll edges"): a page's own bar that hides most
      of the page shows the arrow too (a tracker's, a challenge's); the
      arrow is a tab on the bar's edge, no longer a round button floating
      over the page; the log sheet's privacy sentence stays over its
      buttons.
    - **Contrast** (§3.1, §3.3): a `--sunken` card wears a hairline where
      its fill is within a hair of its ground (the desktop canvas, dark); a
      custom colour too near the page is drawn a shade off it in that theme.
      The Support card and the Support sheet's panel (§10.52), built the
      same day on another branch, take the hairline too.
    - **Layout** (§4.2, §3.4): Trackers' header is one measure in both
      views; desktop sub-pages of rows share one column at the page's left
      edge (they were centred, 136px to the right of the place they were
      opened from); titles go by how far in a page is. Against the
      artboards: D7 and DD4 drew a flow's step at 32 and 36 (it is the page
      title, 34 and 42), D13 a challenge's title at a place's 34 on a phone
      (it is a tracker's 28), D16 your name at the sheet's 26 (28).
    - **A tracker's row** (§5 `TrackerRow`): the undone yes/no is the tint
      pill with its check and done fills with the solid (D4 drew undone as
      a white outlined pill and done as the tint, so done looked like an
      action still to take); Home and Trackers word the button alike; the
      tracker's emoji leads Home's hero chips, the week's ledger rows, the
      check-in's queue, first run's picks and a board tile's name (dots,
      squares or nothing before); one group heading in both Trackers views.
    - **Primitives** (§5 "Actions", "Cards"): one label per button size
      (the artboards drew a secondary's at 18/700 beside a primary's
      20/800); the minus and plus at 48px off a card and 56px on it (they
      were 48 outlined, 52 filled and 56); a pick's height and radius from
      the control beside it; the filled and outlined card rule, under which
      You's badges row and New tracker's From another app are filled.
    - **The running clock's strip** (§5) is at the bottom on a phone on a
      page with its own foot too.
    - **Someone else's tracker's head** says what its tile on their profile
      and its link preview's card say, from the same place: their public
      entries this week in the index (`friendsProfile.js#trackerHead`,
      `hooks/usePeopleWeek.js`): "This week" over "32.1 km", "Average this
      week" over "7h 20m", a project's "5 of 9 steps" from its record; a
      notes tracker quotes its latest note at the head of the panel. Only a
      Public tracker reads them, so one off their profile or in a space
      says how it is set up and nothing else, as before. The figure's place
      is held while they load, four seconds at most; an index that is dark
      or has nothing leaves the head as it was. No pace (§10.33), no
      history, no route (§10.31). What it leaves open: the figure is this
      week's alone, so a tracker logged last month has none (its tile says
      "last logged" only inside the week the index answers with); a month
      or a chart of someone else's entries would mean reading their whole
      repo, which the page does only for a tracker with metrics.
    - **The folded space note** (§7): on a screen that only shows something
      from a space the not-encrypted sentence is a press away, under the
      words that say it is a space. This is the one place the pass loosens
      a rule the owner set ("always followed by"), so it is the first to
      take back if the owner reads it otherwise: drop `fold` at its three
      callers (`friends/GroupsStrip.jsx`, `home/HomeChallenge.jsx`,
      `groups/Groups.jsx`). Nothing that offers, makes or writes to a space
      folds it.
    - **Read only past the limit** (§6 "Free limits"): every tile says it,
      and Trackers says why once. The audit asked for a lock or a quieter
      fill on the tile; the limits' own rule ("no colour, lock or badge
      marks it") stands, so it is words.
    - **In the iOS app**: the near-page custom colour, "Done 07:12" and
      Home's button word are carried, and the new sentence over Trackers is
      in its core with nothing drawing it yet; the rest is web only (iOS
      spec 00, I-150).
57. **Home with trackers and none to log day by day** (the owner, 2027-01-01,
    with two phone shots: one tracker, Books, on Trackers' board, and Home
    blank but for the friends strip; "should we have an empty state that
    directs people to create a tracker or track stuff"). Not drawn.
    - **What was wrong.** Home lists a tracker as "Still to log today" only
      when it is logged from a row by hand. One that counts itself from
      another app, Books and Films (added through their own sheet), a
      project and one past the free limit are left out until they hold
      something today, and a check-in never asks about them. An account
      whose trackers are all of those kinds fell through every state Home
      had: no hero, no rows, and with check-ins set up not even "Set up a
      check-in". Only projects had a row of their own ("Your projects",
      which pointed to Trackers).
    - **Now** (`utils/homeModel.js#nothingByHand`, `NOTHING_BY_HAND`;
      `check-home`). Where no live tracker is logged by hand, Home lists
      every live one under **Your trackers**, in check-in order then the
      store's, each the row Trackers draws with its own button: Books' Add
      and Films' Log (their sheet), a project's Open, none for one that
      counts itself ("2 posts today · automatic"). On desktop the list is
      today's card, over the week's ledger. Under it, at the foot of the
      day, one card: **Nothing to log each day yet**, "Make a tracker for
      something you do most days. Then log it here in one tap, or let a
      check-in ask you about it.", and New tracker, the screen's one primary
      button (its words follow Nothing to track yet's).
    - **What it replaces.** "Your projects" is gone: an account with only
      projects is this state, its rows saying "5 of 9 steps" and opening the
      project where the old row opened Trackers. "Set up a check-in" isn't
      shown beside the card: a check-in has none of these to ask.
    - **The list holds still.** It is every live tracker, not the ones with
      nothing today, so a post counted at noon moves no row, and it ends
      only when a tracker logged by hand is made, which today's two lists
      then hold.
    - **What it leaves open.** With one tracker logged by hand, Books and
      the ones that count themselves are still off Home until they hold
      something today: Home is the day's list, and Trackers has them. The
      card stays for as long as the account is only these kinds, for
      someone who wants nothing else too; it can't be put away. Web only:
      the iOS app still draws "Your projects" and a blank day here (iOS
      spec 00, I-152). Preview: `--variant library,only:Books`,
      `"connected,only:Posts+Kitchen reno"`, `"only:Kitchen reno"`.
58. **Trackers is grouped by area until you choose** (D-53, the owner,
    2027-01-01). D4, D5 and DD3 draw the list and the board grouped by
    check-in ("Grouped by check-in", "Group by Check-in"), and that was what
    both opened in. This spec wins: both open grouped by area, each area
    with its trackers, then "In no area", and for someone with no areas one
    plain list with no heading. By check-in, as drawn, is the select's other
    choice ("Group by: Area | Check-in", the default first) and
    `?group=checkin` on the address, which the List | Board | Insights
    switch carries; a finished check-in's fold (D4's "Morning check-in ·
    Done 07:12 · 2") is seen only there. What it leaves open:
    - **The choice isn't kept.** It is a word on the address, so each
      arrival from the tab bar or the sidebar is by area again. The iOS app
      keeps the grouping its scene last showed (iOS spec 00, C-320).
    - **Older addresses.** `/trackers?group=folder` still means by area
      (`AREAS_PATH` says it, and an area's Back goes there). A plain
      `/trackers` or `/trackers/board` saved before this opens by area
      where it opened by check-in.
    - **New area is in view** on the list without choosing a grouping
      first (the tools row on desktop, the list's end on a phone).
    - **Home is as drawn**: its week is still by check-in, since check-ins
      are what Home is about.
    - **Two rows of Search and commands open one page.** "Trackers as a
      list" and "Areas" both land on the list grouped by area now; each is
      still found by its own words, so both are kept.
59. **A card that leaves the feed** (the owner, 2027-01-01, with two
    screenshots of Friends' All: "When I delete an item in a feed like
    this, the item doesn't optimistically go away. It should animate away,
    and the feed should reorder nicely"). Not drawn. The toast said "Entry
    deleted" and the card stayed: All lays the index's rows beside the
    store's, the store let go of the entry at once, and the index went on
    answering with its own row of it until the delete had been sent, heard
    and indexed, and the feed read again. The card it left had no More, so
    there was nothing more to do to it. Built instead:
    - **Your own rows ask the store** (D-38's rule for your own items,
      taken to the index's rows of them: `utils/feedItem.js#ownRowGone`).
      An entry this page deleted this session (`state/deletedHere.js`, told
      by the store's one enqueue: a delete adds its record, a put of the
      same record takes it away, so Undo and logging the day again both
      bring it back), one the store holds off your profile, and one whose
      tracker is deleted here or off your profile, are left out of the feed
      whatever the index says. An entry the store doesn't hold and this
      page didn't delete stays: it may have been logged on another device
      since the last load. A check-in's own page opened from a card leaves
      the card's deleted entries out the same way.
    - **Taking one off your profile does the same**, so its toast now has
      Undo ("Reading 29m is off your profile. It can still be looked up."):
      where the entry was the card's only one, the card and its "Make it
      public" go with it, and the toast is the way back from the feed.
    - **The card closes up** (§3.5; `ui/Presence`, `utils/listPresence.js`):
      it fades as its place closes, the cards under it moving up, and Undo
      opens the place again before the card shows. While it closes it is
      inert, and focus that was in it goes to the first link of the card
      after it (else the one before), without scrolling. The list stays
      until its last card has closed, then the empty state takes its place.
    - **A card that only changes stays.** One of several entries deleted
      takes its chip and the card stands. A card with no check-in is keyed
      by its first entry, so deleting that one gives the card a new key: it
      is still the card on the page, neither closed nor opened, and focus
      stays on its More.
    - **What doesn't move**: a feed's first draw, a page of older cards
      under the last one shown, and other people's cards regrouping as
      their check-ins are read. A card arriving above the ones shown (a
      refresh that brings a newer check-in) opens its place.
    What it leaves open:
    - **Only what this page deleted.** Another tab's or another device's
      delete still waits for the index, as everything of other people's
      does.
    - **An entry leaving a card that stays isn't animated**: its chip is
      gone at the next draw.
    - **After the toast has gone**, an entry off your profile is brought
      back from its own page (a notification opens it) or by nothing: no
      list of your off-profile check-ins exists.
    - **Other lists that lose a row** (a tracker's history, an area's Edit,
      the journal) keep their own behaviour; `ui/Presence` is there for
      them.
    - **Not in the iOS app** (iOS spec 00, I-154): its feed drops the rows
      of a tracker that is gone or off your profile, not a deleted entry's,
      and a check-in taken off by itself keeps its card there.
60. **Today on a board tile, its words and a name of two lines** (the owner,
    2027-01-01, with a phone shot of the board holding two yes or no
    trackers, "Leave home without phone" and "Walk", both at "0 days
    running"). Three things, each against DD3 or what was built from it:
    - **"Day streak", not "days running".** DD3's words read as a tracker
      for running, beside Walk most of all. The tile now says what the
      list's row, Home and the summary already said: "5 day streak", big
      figure first, and "0 day streak" with none. It goes by the goal's
      cadence (`boardTiles.js#streakPeriod`): a weekly goal's tile said
      "days" over a count of weeks, and its row said "day" for a monthly
      one (a yes or no's weekly or monthly goal says its count since,
      §10.86). New tracker's preview and the app's own link card say it too. A
      challenge's figure keeps "2 days in a row".
    - **A name's two lines are 17px apart**, from 20 (15px type). The head's
      padding gives back what one line loses, so a tile whose name fits on
      one line didn't move.
    - **Today, still to come, is drawn in fine dashes.** It was `2px dashed`,
      which leaves the dash to the browser: about 6px each, so a day box 18
      by 13 came out as four brackets. `ui/DashedOutline` draws the line
      itself, 1.5px, a dash of about 2.7px and a gap of 1.9, and counts them
      to the box (`ui/dashes.js`) so the last meets the first. Every mark of
      a day still to come has it: the day box, tonight's bar, a rating not
      given yet, the week ledger's cells. A supporter's open tracker slots
      and a dart score's marks are other things and keep theirs.
    What it leaves open:
    - **Not seen in Safari**, where the old dashes were worst: only Chromium
      was here to look with. The line is an SVG's, with its dashes as
      numbers, which every browser draws the same way.
    - **The brand kit's banners** (`scripts/brand/banners.mjs`) still say
      "days running": pictures already in use elsewhere, left for the owner.
61. **How precise a measured tracker is** (D-54, the owner, 2027-01-01).
    Water in fl oz read "0.0" and took a tenth, with no way to say whole
    ones, since the unit set the places (§6 "Units"). How precise now sits
    beside Unit wherever a unit of a dimension is picked. What it leaves
    open:
    - **A total and a workout's columns have none.** A form's total keeps
      its unit's own places ("82.5 kg" under a column in whole kg), and a
      workout reads as its sport does (§6 "Workouts").
    - **Worked-out figures follow it**, as they follow a typed unit's: an
      average of whole kg reads "72 kg". A rate keeps a tenth ("0.4 kg a
      week", To get there), since it is never logged, and so does what is
      left where whole figures would print it as 0.
    - **A chart's axis is its own**: its ticks may fall between whole
      figures ("71.5").
    - **Only 5, 5.2 and 5.25.** Steps of 5 or of 8 oz aren't offered; the
      quick picks are for that.
    - **Logged figures keep what they were**, so a day's 12.4 and 12.4 read
      "12" each and "25" together.
    - **Not in the iOS app** (iOS spec 00, I-155).
62. **Full access without paying** (D-55; the owner, 2027-01-01). Not drawn:
    the page, its two sheets, and the words of the Support sheet, its row and
    the badge for someone who doesn't pay (§6 "Free limits and Support the
    app"). What it leaves open:
    - **The public badge is the only sign of it.** Nothing tells someone they
      were added. The Support sheet says it when they open it.
    - **Who added whom isn't shown**, nor kept: the row has when, and the role.
    - **An Anisota member isn't on the list**, only counted under it, so an
      admin who looks for one there finds a number. They can be added as well,
      and then keep access when the membership ends.
    - **A membership and its badge.** An Anisota member who has used Ethogram
      shows as a supporter here whether or not they would choose to. The badge
      says nothing of Anisota, and Anisota's own lists of its members are public.
    - **Moderators are another list** where a branch has them (the backend's
      own setting), not a role here.
63. **The people you follow on Bluesky, from Friends, and a profile that
    isn't here yet** (§6 "Friends", "Someone who isn't here yet"; D-56, the
    owner's ask of 2027-01-01). No artboard draws the phone's row, the
    sheet, Follow all, the line in an empty Following feed or the profile's
    state; DD5 draws only the rail card, and D15 a profile of someone who is
    here. They are built from the primitives: `Card` and `ListRow` with
    `FollowButton`, a `ListRow` card with an `AvatarStack` of faces (which
    takes their pictures since, `srcs`), `ResponsiveSheet` with a note and a
    footer, `Button`, and `Empty` with one action.
    - **Follow all is a switch drawn as a button**, as Follow is: its label
      is its state (Follow all, Following all), its name begins with its
      label and says the rest ("Following all the people you follow on
      Bluesky. Stop"), and it is primary only in the sheet's foot while off.
      Its toast says the part a label can't ("…and the rest as they join.").
    - **Nothing moves under a press**: whoever was offered this visit stays
      listed, their button turned to Following, through a Follow, a Follow
      all and its undoing, and the card and the row stay with them.
    - **A profile is "not here" only on its own host's word** (the list of
      collections in its repo, asked with no sign-in), never on the index
      having nothing: an index that is dark, behind or empty proves nothing
      (§10.56's rule for counts). The tabs hold their loading shapes up to
      2.5 s for that word, so "No public trackers yet" is not said and then
      taken back.
    - What it leaves open: the row and the card can't be dismissed; the
      sheet has no search; Find people and the followers lists don't mark
      who is here; nothing tells you when someone you follow on Bluesky
      joins; whether an account not here should show followers it has here
      (it shows no counts); the iOS app has none of it (iOS spec 00, I-157).
64. **A challenge of nearly any kind, counted with the trackers you have**
    (D-57, the owner, 2027-01-01, with two phone shots: New tracker's kinds
    beside the five of Something new). Not drawn; built from New tracker's
    tiles and editors and the Join sheet's cards (D14).
    - **What will it count?** Something new lists twelve tiles in New
      tracker's words: An amount, A count, Yes or no, Time spent, Entries, A
      rating, A workout, A form, A project ("Same steps for all"), Books
      ("Kept in Bookhive"), Films ("Kept in Popfeed") and From another app.
      The first five keep their one field. Picking one of the others opens
      its setup under the tiles, scrolled into view: a rating's range, a
      workout's sport and columns, a form's columns, a project's steps, what
      another app's records count. It is New tracker's editor less what is a
      tracker's own: no name, emoji, colour, goal, privacy or question, and
      nothing about bringing in past history, nor a measured column's Unit
      and How precise, since everyone reads it in their own units.
    - **How does it work?** A form or a workout has a Counts select first:
      its rows ("Runs"), then each number column that isn't private
      ("Distance"), a workout starting on its distance. The ways to win read
      in that measure: "Most runs", "Most km", "Highest average" for a
      rating, "Most films".
    - **Who it's for** ends with Take part. Where you have a tracker that
      can count, Count it with lists it as the Join sheet does ("Your Books
      tracker", "What’s in Books from 1 January counts."), then "A new
      tracker for this". The one it is built from is picked where it can
      count as it is. With nothing that fits there is no list, only what a
      new one is.
    - **In a group** your public trackers are listed after the group's own,
      each saying "It stays public, not only the group’s."
    - **Count it with another tracker** is in a challenge's More while it
      runs and another tracker of yours fits. It opens the Join sheet's
      cards with the one counting now picked, Save, and no new tracker.
      Saving the same one closes the sheet and writes nothing; another says
      "Run counts for Crew 400 km now."
    - **What it leaves open.** No game (D-57.1). A member's public tracker that can't be
      read shows no figure on a group's board. Hosts keep a lexicon for up
      to a day, so a template's connection may be refused by a strict one
      until then. An amount of one reads "1 books", as free-text units do
      everywhere. Web only (iOS spec 00, I-158). Seen in the preview
      harness, never with real accounts. Preview: `/friends/groups/new`
      with `--variant library`, `workouts` or `metrics`, and `--spaces`.
65. **How a tile is drawn is yours to pick** (D-58, the owner, 2027-01-01,
    with a phone shot of the board holding Films and Books, "0 of 24 films",
    each over seven empty bars). No artboard: built from D5's and DD3's
    tiles.
    - **A goal longer than a week starts as its progress.** Where a tile
      would draw the week's days and its goal is a total for the month, a
      total in all, one by a date or a monthly limit, it draws the figure
      against the target, what is left and a bar, with the pace's mark where
      the goal has a date (`boardTiles.js#outlastsWeek`, `goalTile`). On a
      phone that is a half tile. Goals for a day or a week keep their days,
      and a journal, a form, a workout, a rating, a ring, a split by
      category and a measurement start as they did. New tracker's preview
      follows.
    - **Edit** ("Edit tiles" from 1000px) is a bare text button at the end
      of the board's tools. While it is on, the tools give way to "Press a
      tile to change how it’s displayed. Hold and drag to move it." (§10.92) and
      Done; every tile wears a pencil on
      its corner and is one button, "Films. Change how it’s displayed", and its
      own action is put away, so a press never logs. Done or `Esc` ends it.
      Starting it goes back to This week and closes the inspector.
    - **The sheet** ("How Films is displayed"; the owner, 2027-01-02: not
      "drawn") is a radio group of tiles, two
      across, each the tracker's own tile with its own figures: the one it
      starts with first, marked Default, then Progress, This week, Last 12
      weeks, This year and Just the figure, each only where the tracker can
      be drawn so. A pick applies at once, and shows on the board behind.
    - **The figure never changes with the picture**, but where Progress
      brings the goal's. Words that only made sense over the week's bars
      gain their scope over another ("5.9 km to go this week").
    - **A year's bars keep their month letters** at every size; a week's
      have them on a phone only.
    What it leaves open:
    - **Last week is always days**, whatever was picked: it asks about one
      week.
    - **Only on the board.** The list has no pictures, a custom board's
      charts are changed in their own sheet, and a tracker's settings show
      the pick in the preview without offering it.
    - **Nothing for a tile's size.** Edit picks a picture, and a place
      (§10.92).
    - **At 320px a half tile's twelve letters nearly touch.**
    - **Not in the iOS app** (iOS spec 00, I-159).
66. **The consistency pass’s Low findings** (2027-01-01; the 22 Low findings
    of §10.56's audit, which the owner asked for in full). None of it is
    drawn. Where it departs from an artboard the build wins until the owner
    says otherwise; web only (iOS spec 00, I-160).
    - **Contrast.** In dark the check-in hero is a raised grey among dark
      cards, so it wears an edge there (`--checkin-ring`, 1.5px of
      `--line-field`; none in light, where it is the one dark thing). A
      notification not seen yet wears the bell's ink dot on its picture as
      well as the word "New". An empty state's secondary button on the
      sunken card is drawn as an outline button is (surface, 1.5px of
      `--line-field`): grey on grey had an edge too faint to find.
    - **One left edge in a form** (D8 drew a field's label 4px in): labels,
      legends, hints, notes and errors start 6px in, where a section's
      heading and a row's text do.
    - **A tracker's page on desktop, 1000 to 1150px:** the Log row spans the
      column as the head and the month do (it was capped at 560px beside a
      wider head; from a panel of 852px the cap returns). A time session's
      range ("07:50 to 08:20") keeps together in History's rail.
    - **Wraps.** A row's title on two lines breaks into even ones ("New
      trackers / start as", not "New trackers start / as"). A line of parts
      joined by a middle dot wraps between its parts with no dot left
      hanging at a line's end (`ui/DotLine`: a row's subtitle, a challenge's
      line, a Starting soon card).
    - **The Board fills its holes** (Trackers' board only): a lone half tile
      followed by a wide one left a gap beside it; a later half tile is now
      drawn there. That tile is then drawn before the wide one it follows in
      the list, so the board's order is the list's except where a gap is
      filled. A custom board, arranged by hand, keeps its order and its
      gaps.
    - **At 320px** (§8): a tile's ring shrinks with its
      half tile so it never meets the plus beside it; the seven swatches
      shrink together (about 39px each, under the 44px target, which WCAG
      2.5.8's 24px still clears) so Any colour isn't drawn on the sixth;
      Home's greeting has a row to itself under 360px, the two actions up
      beside the date. From 360px nothing changes.
    - **The landing's foot** on a phone: the two buttons' words step down
      (20 to 16) before Create an account loses its side padding; the legal
      links under the page are 44px targets (they were 22).
    - **A tab page's title never breaks inside a word** (found on the way:
      with the inspector open between 1000 and 1250px, Trackers' title was
      squeezed by the search field and the three-way switch until it broke
      a letter a line). The title keeps its longest word; where that and the
      actions can't share a line the actions go under the title. Trackers'
      search field is at least 204px, which holds "Search trackers" whole.
    - **New group's form starts where the other flows' do** on desktop (it
      was centred with no step list, 128px to the left of New tracker's and
      Start something together's): the step list's column stays, empty.
    - **A session's category** is chosen from the same choices in the log
      sheet as on the page's foot and the clock's strip: the tracker's
      categories, then No category (the sheet listed only the categories,
      and a second press on the chosen one took it off).
    - **First run on a phone** (D0a drew no bar, the count and Skip at the
      top right with the sync words beside them, and "4 picked" beside a
      narrow Next): its top row is a flow's, the segmented progress with "1
      of 3" as New tracker's, then Skip; the sync words are on their own
      line under it; the foot is one full-width button on every step, with
      what is picked on the line over it. Under 380px the name beside the
      mark gives way (the mark and the Beta tag stay), so the bar keeps its
      room. New group, one step, keeps its
      title alone: a bar with one segment says nothing.
    - **A profile's Share** (D15 drew a 48px round button beside a 52px
      Following with an 18px radius) is 52px with the same radius.
    - **Headings.** The legal pages' section headings are the section
      heading (19/800 display; they were 700). A sheet's title is
      `--fs-sheet` with or without a mark beside it (D4b drew 24 beside
      one).
    - **Every empty state has its icon.** Which button it offers is left as
      it was: Home's "Nothing to track yet" offers New tracker in ink, and
      Trackers' "No trackers yet" New tracker in ink and a secondary Show me
      ideas (on a phone too since D-76 took New out of its header; §2.1: one
      ink button a screen).
    - **Outlines.** Everything outlined that you press wears the Button's
      outline, 1.5px of `--line-field` (an IconButton's and a Select's were
      a 1px hairline). Why Home's actions are filled on a phone and outlined
      on desktop is the system's own rule, now written down: a control is
      filled on a phone's white page and outlined on the desktop's canvas,
      where a `--fill` is within a hair of the ground.
    - **Checkboxes and legends**, a rule rather than a change: a lone yes or
      no is a bare checkbox; several under one legend are a carded list. The
      legend over a group of cards is ink 14/800; the label over one control
      is dim 13/700.
    - **Achievements.** Every badge still to earn that counts toward a
      number has its bar (only the first had). Earned badges stay cards and
      the ones to earn rows: the first is a choice (which to wear), the
      second a list to read.
    - **A tracker's foot.** The action beside the primary is always a pick
      in the tracker's colour (+1, Mark done, Same again, and now Add past
      and Log a past one, which were neutral grey).
    - **Track this too** on someone else's tracker is where your own
      tracker's Log is: on a phone the page's sticky foot, full width in the
      tracker's colour, under the one line that says what it makes; on
      desktop a row under the head, as your own Log row. (It was a small
      button at the end of the page.) Once copied the foot says Tracking it
      and opens your copy.
    - **No tab bar further in** (§4): the tab bar left on a page with its
      own foot and came back on that page's children, so it reappeared half
      way down. A tracker's History and Settings, a group's page and a
      tracker or challenge with no foot now have no bar. What it costs: from
      those pages another place is a Back away, where it was one tap. Pages
      under You (Settings, Notifications, Check-ins, Achievements) and an
      area's page keep the tab bar: the page they are opened from has it.
67. **A card per sitting, and a line for each log** (D-59, the owner,
    2027-01-01, with a phone shot of a friend's profile). "Reading · 14:01"
    said "On Reading Light Bringer" twice, where it had said it once. The
    friend's repo held two records of the one yes: this app's, made at 13:43,
    and one made at 14:01 by something else of theirs under an rkey of its
    own. Nothing was drawn wrong, and nothing on the card said what the
    second line was. Four things changed:
    - **A card is a sitting.** It was an hour from a card's newest entry. Now
      each entry joins the card whose earliest is at most 15 minutes after
      it, on the same day, so a later log has a card, a like and replies of
      its own, and something newer never takes an older card apart. A
      check-in's answers are one card however long it took, as before.
    - **A line for each log** once a tracker has more than one on a card: its
      time, its reading, its note. Times are left out where every one of them
      would say the same minute (rows answered together in a check-in). The
      chip keeps the total where logs add up, else the name.
    - **The same yes shows once**: same person, tracker, day and note. The one
      a check-in asked for stands, then one already on the page, then the
      first. A count, a reading or a session is never folded.
    - **Clearing a day clears it.** Un-ticking took this app's record and left
      the other app's, so the day came back at the next load. Every record of
      the day goes now, "2 entries deleted", and Undo puts each back. A
      check-in's Undo takes back only what its answer wrote.
    What it leaves open:
    - **Two records of one day still count twice** in a public challenge's
      total, which the index adds up; XP counts a day once.
    - **Logging over a day** another app wrote too leaves that app's record
      on the host: only clearing removes it.
    - **A folded yes's likes** aren't counted on the card.
    - **A session's category** isn't on its line, as it wasn't on its chip.
    - **In the iOS app's core too**, written on Linux: its screens haven't
      been built with it.
68. **“Not in a check-in” alone has no heading** (the owner, 2027-01-01, a
    phone's board grouped by check-in holding Walk, Films and Books under
    that one heading: “I don’t even know if we need a header for not in a
    check-in”). D4 and DD3 draw it under the check-ins' groups, where it
    says which trackers no check-in asks. Where it is the only group (there
    are check-ins and none of them asks a live tracker) it is a heading over
    everything and is left out, on the list and the board, as by area with
    no areas and on Home's list. Under another group it stays. The iOS app
    has the same (iOS spec 00, C-323). The heading's gap in that shot was
    not the design: the screen had been drawn without its stylesheet
    (§10.69).
69. **A screen whose stylesheet didn’t come** (the owner, 2027-01-01, the
    same shots and one of "Something went wrong": “when I click refresh, it
    still isn’t loading. But then if I go to home and then back to trackers,
    it appears, but then if I refresh, it sometimes goes away again”). No
    artboard draws either state, and neither was meant. A file of a screen
    that fails once is asked for again past what the browser kept, so the
    error page (§10's "A page that didn't load") is for a file the server
    really lacks, and no screen is drawn without its styles (data-map §5.5).
    What it leaves open:
    - **Why the phone's stylesheet failed is not known.** Both states were
      made again here from one cause, that file failing, against the build
      that was live; four deployments went out in the 45 minutes before,
      and a 404 under `/assets/` is kept ten minutes. Nothing on the phone
      was read.
    - **Safari.** The repair was run in Chromium, where a kept 404 and its
      replacement by a fetch past the cache were both seen; Safari's cache
      wasn't.
    - **A module with no name.** Safari's words for a module that didn't
      come name no file, so there the error page's reload is all there is.
    - **One missing stylesheet holds every screen not yet loaded**, each
      costing a reload, since the page can't tell whose it is.
    - **An older page under newer code** (the owner, 2027-01-02, a shot of You
      with its tiles one a row and no space between them, two minutes after the
      deploy that changed the grid's file) was the same look from another
      cause, no file having failed: the page was the build before's, its code
      the new one's. The code now puts its own stylesheet in before anything is
      drawn (data-map §5.5). Made again in Chromium with the real worker; not
      seen in Safari.
70. **The ideas** (§6 "Ideas"; D-60, every detail a default the owner hasn't
    reviewed). D0a draws first run's chips on one line and More ideas as one
    fold holding every group; New tracker's first step is not drawn with
    ideas at all.
    - **A chip is two lines** where it has something to say, 48px high in
      place of 44px, its second line at 12px.
      It is the loose idea the owner raised ("a sub chip element", "it could
      preview them"); the preview proper is the line under each pick on the
      last step.
    - **More ideas is a row of group chips**, since 24 groups of up to ten
      ideas in one fold was a page of its own. Only one group is open, so a
      pick in a closed group shows as the count on its chip.
    - **New tracker lists a kind's ideas** under the kinds, so the step is
      longer once a kind is picked.
    - **The words are in the viewer's units and locale**, so a chip reads
      "310 mi a year" to someone on miles. The chip says the year's rate
      all year; only the last step says today's real target.
    - What it leaves open is D-60's own list: which ideas and figures, a
      goal of "1 outings", and whether a chip should say the rate or the
      target.
    - **Personal care** (2027-01-02, asked for by someone on the feedback board,
      "nail clipping, showering, brushing teeth, brushing hair, etc."), after
      Health and body: Brush teeth twice a day, Shower with no goal, Floss (Health
      and body's too), Brush hair every day, Wash hair twice a week, Skincare from a
      list, Cut nails twice a month, and Haircuts, a note of each. It is an area's
      template as the other groups are. The ideas and figures are defaults. They
      aren't health by D-35's list, so each starts as new trackers do, Public
      until that is changed.
    - **In the iOS app** the same (iOS spec 00, C-324): written on Linux,
      its core tested there, its screens only parsed. Personal care isn't there
      (I-190).
71. **Feedback** (§6; D-61, the owner, 2027-01-01). No artboard: built from
    §6's patterns for a page under You (a sub-column of rows, a sheet for
    the form, the thread as Friends draws replies). Every numbered detail
    of D-61 is a default the owner hasn't reviewed. What it leaves open:
    - **The board is one record the app knows by its key.** The owner made
      it at userinput.app (2027-01-01). Were that record gone, everyone
      would see "Feedback isn’t open yet" until the app's own account
      pressed "Set up feedback". Moderators are named there or from the
      owner's board (`docs/FEEDBACK.md`).
    - **It depends on a public index that isn't ours.** The list, the
      counts and the replies are found through Microcosm's Constellation
      and Slingshot. While they can't be reached the board says it didn't
      load; your own feedback, read from your own host, still shows.
    - **Counts lag.** A vote or a reply shows at once on the device that
      made it, and for others once the index has seen it, which is
      usually seconds.
    - **Top is the top of what was read.** The board reads fifty pieces of
      feedback at a time, newest first, and sorts those; "Show more" reads
      further back. No search.
    - **No notification** when your feedback gets a status or a reply:
      nothing of ours indexes these records. Yours shows what became of
      each.
    - **Hidden is hidden here only.** The record stays public in its
      author's repo, and another app may show it.
    - **The same board in userinput.app** shows whatever that app chooses
      to: its own statuses, bans and pictures aren't read here, and a
      duplicate doesn't name what it duplicates.
    - **Not on Home**: Settings' row, Search and commands and, on a phone,
      the plus (§10.101) are the ways in.
    - **Signed out it is the sign-in**, though every record is public.
    - **Not in the iOS app** (iOS spec 00, I-161).
    - **Only its reads have met the real services.** The app's own read
      code was run against the real index and cache over Anisota's public
      board (a page of feedback, its counts, a thread, the next page), and
      both allow a browser at the app's address. Everything else was
      checked over fakes (`check-feedback`, the harness's `--feedback`): no
      real record has been written, and no real host has been asked for
      permission to write these yet.
72. **What a friend logged opens as a sheet** (D-62, the owner, 2027-01-01).
    A chip on a friend's card said what was logged and a press on it did
    nothing; the way to the tracker was through the person's profile, and
    Track this too was on Discover and the tracker's page alone. §6 "What a
    friend logged" has the sheet. It is the same wherever a friend's card is
    drawn: Friends, a profile's Check-ins and your own on You, a check-in's
    page. What to know:
    - **A card still has one like and one thread.** They belong to its first
      entry, so a like in Run's sheet is the card's, and Water's shows it too.
      The heading says so ("Replies to this check-in").
    - **This week** is read from the index as the sheet opens, as a profile's
      tiles are, and only where it says more than the log: a total, an
      average, days or a count. An amount with no goal and a journal have no
      such row, nor has a log from an earlier week or a tracker that is off
      its owner's profile. A read that fails leaves the row out.
    - **Pull to refresh** no longer hears a drag inside a sheet.
    What it leaves open:
    - **Photos** on an entry aren't in the sheet, as they aren't on the card.
    - **Replies on a phone** still opens the check-in's page; only the sheet
      has the replies over the feed.
    - **Report** is in the card's More, not in the sheet.
    - **Web only** (iOS spec 00's I-162).
73. **You is your profile** (D-63, the owner, 2027-01-01: "currently when you
    click the you tab, you don't get to see what your profile and feed looks
    like, it's mostly settings"). D16 draws You as a head, a level card, the
    badges and a list of settings. The list had grown to some twenty rows, and
    nothing on the page showed your trackers or what you had logged, or that
    there was a profile others see at all. Your own address sent you to this
    page too, so there was nowhere to look at it. Built instead:
    - **D15, pointed at yourself**, with its own pieces
      (`screens/profile/ProfileHead.jsx`, `CheckinList.jsx`,
      `PublicTiles.jsx`), so what you see is what a friend sees, drawn the
      same. Track this too, Follow, Report and Block have no place on it.
    - **Your name is D15's size** on desktop too (34/40, §3.4); it was 42px.
    - **The tabs are a query** (`/profile?tab=badges`): `/profile/<word>` is
      the profile of whoever that names. Your own DID or handle goes to the
      same tab here.
    - **It is made of what the device holds.** The tiles and the cards are the
      store's, so they are there at once and offline, what you just logged
      among them. The index adds the likes and replies, and a check-in logged
      on another device; where it can't be reached the cards have no figures,
      and one line says so with Try again.
    - **Check-ins go by how many, not how long ago** (40, then 40 more), since
      someone who logs once a month would otherwise find an empty page. A day
      is never cut in two.
    - **Settings is the button beside your picture**, with its word, because it
      is the one thing on this page people will look for that isn't about
      them. Every row it had here was on `/settings` already, in groups.
    What it leaves open:
    - **Settings is a press further away** than it was: two for the theme's
      sheet, where it was one and a scroll.
    - **Trackers is the first tab**, as on everyone's profile. The owner asked
      for "profile and feed": opening on Check-ins instead is one word.
    - **There is no "see it as a visitor" switch.** Three things on it are
      yours alone: your level with its private part, the line of what isn't
      shown, and the More menus.
    - **A tracker opened from here** reads "Trackers" over it and goes back to
      You, as one opened from Home does (§10.51).
    - **The loading shapes are the Trackers tab's** whichever tab the address
      names, as a profile's are.
    - **Not in the iOS app** (iOS spec 00, I-166), which still draws D16.
74. **Times of day, 12-hour or 24-hour** (D-64, the owner, 2027-01-01, with a
    phone shot of Notifications). Every artboard draws 24-hour times, and
    every screen did. Now:
    - **"4:47 PM" until the account picks**, and "16:47" after. AM and PM are
      capitals, held to the figure by a space that doesn't break, and the
      minutes are always written. Times said together say the half of the day
      once: "5:30 to 6:07 PM".
    - **Time format** is a row under Units in Settings, and works
      as Theme does: "Time format · 12-hour" opens a sheet with 12-hour
      ("8:30 PM") and 24-hour ("20:30"), and a choice applies at once.
      Opening and closing it writes nothing.
    - **The time zone is the device's**, as before; there is no row for it.
    - **Where a time is short of room** it takes the line it had. On desktop
      Home a friend's line gives up a few more letters to the longer time.
    What it leaves open:
    - **The fields that take a time** (a check-in's times, a past session's
      start and stop) are the browser's own and follow the device, so they can
      read differently from the words beside them.
    - **The chosen format isn't known before the account is**: signed out, the
      public pages read 12-hour for everyone.
    - **The iOS app** prints 24-hour still (iOS spec 00, I-163).
75. **When an automatic figure was** (the owner, 2027-01-01, with two phone
    shots of Friends: "some peoples' activity is coming in without a
    timestamp? and the order of items in the feed is off maybe?"). A tracker
    that counts itself keeps one entry a day, stamped with its day alone
    (noon UTC). Its card said "Today" with no clock, and was still put in the
    feed at that noon: 07:00 in New York, so every one of them sat at the foot
    of the day, under what had been logged hours before it.
    - **It is when it was counted.** The index notes when it last heard of an
      entry, and one like this is written again whenever its count changes, so
      that is the time it says and its place in the feed (`dates.js#countedAt`).
      Home's Friends today goes by it too.
    - **A day counted to its end later has no time.** The last of yesterday's
      songs are often counted this morning. That card says "Yesterday" and is
      at the top of yesterday, never among this morning's.
    - **A card of its own, one a day.** Its time moves with every count, so it
      never joins what was logged by hand, whose card it would move or split.
      Its like and replies hang off the same entry whichever tracker was
      counted last.
    - **One is singular** (the owner, the same day: "yes"): someone else's
      "Bluesky posts 1 posts" reads "1 post", as your own already did, on a
      card, in the sheet its chip opens, on Home, on their profile and their
      tracker, and on a link's card. Only what the app counts for a tracker and
      knows the word of (`connection.js#unitFor`, every tracker the app suggests
      or has an idea for: articles, links, episodes and replies had no singular
      anywhere until then): a unit its owner typed stays as they typed it.
    What it leaves open:
    - **Counted isn't happened.** A count is made when the person's app is
      opened, so songs played at noon can say 4:57 PM. Nothing in the record
      says when they were played.
    - **Where the index has no word of it** (your own count not yet indexed,
      or an entry read straight from its host) a card says its day alone, and
      is placed at noon UTC, as before.
    - **In the iOS app's core too**, written on Linux: its screens haven't
      been built with it.

76. **Friends opens on All, and Invite in words** (D-65, the owner, 2027-01-02,
    with a phone shot of Friends: "this button in the top right corner of the
    friend page doesn't make any sense", "also if the following tab is empty or
    nothing new maybe it defaults to showing All?").
    - **The button** was D11's round glyph of a person and a plus, which reads
      as finding someone to follow. It opened a menu of Copy invite link and
      Share invite link. It says **Invite** now, a labelled pill at both sizes,
      and there is no menu: a press opens the share sheet, which has Copy in
      it, or copies the link and says so. The share mark is on it only where a
      sheet will open, as in Settings' Invite friends. Find people keeps the
      magnifier beside it. Since the same day a press opens Invite friends
      instead (D-78, §10.90), which has both.
    - **All stands in for Following** where nobody you follow has logged
      anything for three days, or you follow nobody. The switch reads All and
      the line over the feed says why. A press on Following goes there and is
      kept to until the app is closed.
    - **Nothing moves under you.** From Home it is known before the page is
      drawn (Home has just read the same feed); opened cold, the cards' loading
      shapes stay until it is. Offline, or after a failed read, it stays on
      Following and says what happened.
    What it leaves open:
    - **Nothing new is a guess at three days**, and goes by when things were
      logged, not by what you have seen.
    - **Opened cold, All is read after Following**, so that first feed takes
      two reads, one after the other.
    - **Where All has no one else either**, nothing is gained: it shows your own
      check-ins, or says nothing is here.
    - **The iOS app** opens on Following and keeps the menu (iOS spec 00,
      I-167).
77. **A group's members** (the owner, 2027-01-02, with a phone shot of a group
    of 168: "group members should only show a certain number and a way to dive
    in to the full roster, currently it shows so many the settings are way
    down"). No artboard.
    - **A group's page shows five**, in both kinds of group, and Members ends
      in **See all** when there are more; a group of five or fewer is as it
      was. The count is the line over the title's and isn't said again.
    - **Whoever runs the group is first**: admins, then a role that lets its
      holder do something, then a role that is only a name, then everyone
      else, each by who joined first. A circle has its owner first and
      the rest as its list has them.
    - **Members** is a page further in, in `SubColumn`, drawn in steps as any
      long list is: a search, the count, then everyone in the same order.
      Names that begin with the search come first. `@` asks the handle alone,
      and a handle is asked by its first part until a dot is typed, so "so"
      isn't everyone at `.bsky.social`. A circle has no roles to search.
    - **The three dots are the same in both places**, sheets and all, so a
      member is removed or given a role from wherever they were found.
    - **Going in and back asks no member's host again**: the page reads what
      the group's page holds, and Back to one read whole in the last two
      minutes keeps it. Try again always asks.
    - **Waiting to join is the same** (the owner, later that day: "yes"). The
      group's page shows the newest three, fewer than members since each has
      two buttons under it, and **See all 24** opens everyone waiting, on the
      members page's own plan. It says how many, as nothing else there does.
      A message is cut at about 120 characters on the group's page (it may be
      2,000 long), and See all is there for the rest of it even where
      everyone is shown.
    - **Several can be answered at once**, each row busy until its own answer
      is in. An answered row goes and focus moves to the next person's Let in,
      else the last one's, else the page.
    What it leaves open:
    - **Five, and the order**, are defaults.
    - **Three waiting, their order and where a message is cut** are defaults
      too. Notifications' line about them opens the group's page, not the list.
    - **Not in the iOS app** (iOS spec 00, I-169), which lists everyone.

78. **Moderators' controls** (D-66; the owner, 2027-01-01: build the queue in
    the app on our own server, don't tell the person yet, controls on the
    web and in the iOS app). No artboard draws any of it; §6 "Moderators"
    has what was built, from the report sheet's and the settings pages'
    parts (`ui/Menu`, `ui/ResponsiveSheet`, `ui/Segmented`, `ui/ListRow`,
    `ui/Empty`).
    What it leaves open:
    - **The person isn't told, and that can be found out.** Signed out or
      from another account they would see their own page say it isn't
      available; while stopped, the follower count the index gives them
      reads 0; and the likes and replies other people left under something
      hidden stop showing for them too. Telling them, with a way to answer,
      is a later pass.
    - **It reaches other people's records.** What points at something taken
      down isn't shown either: a reply under a hidden check-in, everyone's
      place in a stopped account's challenge. And a like or a follow that
      points there isn't counted toward its author's level as others see it
      while the action stands (`docs/MODERATION.md`, Honest limits).
    - **Kept off feeds can be worked out** from the index by someone who
      reads it directly; no screen says it.
    - **A visitor is told why**: "It was hidden by a moderator." Saying only
      that a page isn't available, as a blocked one does, would say less;
      the owner's to change.
    - **A moderator's menu on a card of several check-ins is long** on a
      phone: a Report and a Hide for each entry, then Block and the account's
      two. The menu opens in the page and can be scrolled to, as every long
      menu can; it has no height of its own to scroll within.
    - **No note field.** The server takes a moderator's note with an action;
      no screen writes one, so the log says who and when, not why.
    - **No count on the You tab** and no push for a new report: the row in
      Settings says how many wait once it has been read.
    - **A report about feedback** (§10.71, which reached `main` while this
      was built) is in the queue as "Feedback by …". Its sheet has the
      account's two choices and Dismiss, no Hide for everyone (the record is
      another app's, which the index never holds), one line under the
      choices, "To hide it, use the feedback board’s own Hide.", and Open
      it, which opens the feedback.
    - **Kept off feeds doesn't reach a challenge's board** or the person's
      profile, and an older build shows such an account's profile tabs empty
      until it is replaced (`docs/MODERATION.md` §4).
79. **Won by the longest streak, or by the weeks that count** (D-67, a
    person's reply on Bluesky the owner passed on, 2027-01-01). Not drawn;
    built from the challenge screens there are.
    - **How does it work?** For a yes or no: Longest streak ("The longest run
      without a miss wins."), Most weeks or months ("The most with enough
      days done wins."), Most days. Every other kind but a project has the
      first two after its own ways to win. Picking the first opens In a row:
      Days, Weeks or Months; the second The most: Weeks or Months. Weeks and
      months have a stepper, "A week counts with 3 days" (1 to 7; a month 10
      to start, 1 to 28). "Every day" is gone from the list: Longest streak
      in days is what it always said it was.
    - **The dates** move to whole weeks or months with that pick, until
      someone changes them: four weeks from the next Monday, three months
      from the next 1st. Under them, "4 weeks can count. Weeks start on
      Monday.". Dates that hold none block Next: "No week in these dates has
      3 days."
    - **The words.** "Longest streak", "Longest run of 3-day weeks", "Most
      3-day weeks", "Most full weeks" (seven days), "Most 10-day months". The
      Join sheet adds "A week counts with 3 days done."
    - **Your figure.** "12 days in a row", "2 weeks", with one line under it
      while it runs: "2 days in a row so far. Today is still to do.", "Still
      going.", "2 of 3 days this week.", "This week counts.", "1 of 3 days
      this week, with too few left for it to count."
    - **Count it with** ends, for a yes or no won on days, with Another of
      your trackers ("A day counts when anything is logged in it."), a card
      that holds a Select of every other tracker of yours that may count
      here: Run for "Move three days a week". Never picked for you.
    - **Do it again** opens a sheet: the name, the dates (as long as before,
      from today, or from the next whole week or month), Take part with the
      tracker that counted it last time, who can join, and Start it, which
      opens the new one. It is a new challenge of your own; the old one keeps
      its standings.
    What it leaves open:
    - **No rest days.** One missed day ends a run of days. Runs of weeks are
      the gentler choice, so a rule for a day off wasn't added.
    - ~~No shared target for a group~~ ("Reach 500 km together", D-9's later
      step): built since, for every challenge (D-81 §14; §10.93).
    - **Nobody is told** that a challenge ended or who won: the result is
      there when they look.
    - **No real public board seen.** `sql/039` is applied (2027-01-02), and no
      public challenge was indexed then. Over an index without it, a public
      challenge won on days says everyone's standings come online soon
      (or, where nobody's tracker is a yes or no, that nobody has logged).
    - **Hosts keep a lexicon for up to a day**, so a strict one may refuse a
      challenge that says how it is won (`winBy`) until then.
    - **Web only** (iOS spec 00, I-170). Seen in the preview harness, never
      with real accounts. Preview: `--social --variant streaks`
      (`"challenge:Move three days a week"`, `"challenge:Three weeks of
      stretching"`), and with `--spaces` Morning run crew's two.
80. **Updates** (§6; D-68, the owner, 2027-01-02). No artboard: built from §6's
    patterns for a page under You. Every numbered detail of D-68 is a default
    the owner hasn't reviewed. What it leaves open:
    - **Nothing has been published.** The records, the permission and the page
      have only met a fake host. `docs/UPDATES.md`, "Not seen yet", has the
      list.
    - **Only people who open the app hear of one.** No push, no email.
    - **Who can write goes by the device.** Whoever has the app's account signed
      in can, and a sign-in of that account does more than this.
    - **A device's clock and hour.** An update reaches a device that was just
      open within the hour, not at once, unless Notifications or Updates is
      opened, which ask by themselves.
    - **Read state is per device**, as for every notification.
    - **The Markdown is a part of it**: no tables, no HTML, no footnotes,
      which show as they were typed, and a picture in the text is a link to it.
    - **A picture can't be described**: the lexicon's cover has no place for
      words, so the app draws it as decoration and asks for them in the text.
    - **Another app's document** in the same publication shows here by its plain
      words, and its own form is kept when it is edited only where this app
      doesn't write the same field: the text becomes Markdown.
    - **Not in the iOS app** (iOS spec 00, I-171).
81. **Records that name you** (§6; D-69). No artboard draws them. What they
    leave open:
    - **The app's own code has not asked the real index from a signed-in
      account.** What it answers was read for a real account by other means
      (D-69, "What was and wasn't checked").
    - **A day can go down.** Whoever unfollows comes off the day they followed,
      so a goal reached on Monday can be one short on Tuesday. What a tracker
      reached stays written down (D-46).
    - **Somebody with very many followers.** At most 4,000 records are read at a
      time, so past that the oldest days keep what they had, and Bring in past
      history says it brought in the latest only, as for any source.
    - **Who** isn't shown: the count is a figure, and nothing lists the people
      behind a day.
    - **A browser that blocks microcosm.blue** never counts. The form says it
      couldn't be read; afterwards the days just stop.
    - **Web only** (iOS spec 00, I-172). Preview: `--variant followers`
      (`"detail:New followers"`), `/trackers/new/details?kind=auto`, and
      `--links error` or `--links none`.
82. **Groups we host** (D-70; the owner, 2027-01-02). Not drawn; built from
    Moderation's page, Insights' figures and the rows Groups has. §6 "Groups we
    host" says what is on it. What it leaves open:
    - **The host counts since 2027-01-02, and nobody has opened the page signed
      in** (plan P44.4), so its figures have been seen in the preview harness
      alone.
    - **It only looks.** Taking a group down is a command on the droplet. A
      button here would need our server to act on the host as an operator,
      which nothing does today.
    - **No history**, since nothing is kept: New in the last 30 days comes from
      the day each group arrived, and there is no such thing for people.
    - **Groups elsewhere aren't in it**: those started at `canopy.site` before
      2026-12-31, and any on another host. A group that moved to our host is,
      from the day it came.
    - **A name is read a row at a time** as the list is drawn, sixty rows at
      first, each from the group itself. With many hundreds of groups the
      names would arrive slowly as it is scrolled.
    - **Not in Search and commands**, like Moderation (plan P40.5).
    - **Web only** (iOS spec 00, I-173). Preview: `--hosted-groups list`, and
      `crowd`, `stale`, `unset`, `nocount`, `none`, `denied`, `fail`.
83. **Admin and Usage** (§6; D-71, the owner, 2027-01-02). No artboard: the
    board's tiles and a tracker's page, over the app's own figures. Every numbered
    detail of D-71 is a default the owner hasn't reviewed. What it leaves open:
    - **Opens are counted from 1 January 2027**, when `sql/040` went in. Until there are two
      periods, Active people says since when it has been counted in place of the
      one before.
    - **An iPhone that Apple Health wakes** may ask the server about its session
      without anyone opening the app, and counts as an open that day.
    - **What a person deletes leaves the count.** Logs, trackers and new people are
      counted from what is there now, so a past week's figure can fall.
    - **No breakdown yet**: by kind of tracker, by app (web or iPhone), how many
      came back after their first week, who joined. Each is a tile or a list to
      ask for (plan P45.5).
    - **Not seen with real figures**: in the preview harness alone, and the SQL in
      PGlite.
    - **Not in the iOS app** (iOS spec 00, I-174), which keeps Moderation and Full
      access as two rows of Settings.
84. **Which Bluesky app** (§6; D-72, the owner, 2027-01-02). No artboard: the
    list is `ui/`'s rows, and the setting works as Theme does. What it leaves
    open:
    - **None of the seven was opened for real.** Their addresses come from
      Aturi's catalogue, and the container this was built in can reach few of
      them. An app that has closed or moved is taken off in
      `constants/bskyApps.js`, or mended by raising the package.
    - **An installed app** opens instead of the browser only where the phone
      hands it the address, as it does for any link.
    - **A picked app whose addresses didn't load** (offline at the time, say)
      opens the list instead, since a browser lets a press open a window only at
      once.
    - **A long post** isn't cut to what another app allows: it says so itself.
    - **The list is only Bluesky's apps.** The catalogue also knows places for a
      record of any kind (a repo browser, Aturi itself), which nothing offers.
    - **Words that are about Bluesky itself** keep its name: Post to Bluesky, the
      people search, Your Bluesky follows.
    - **Web only** (iOS spec 00, I-175). Preview: `person:Mira --social --click
      "More for" --click "Open on Bluesky"`; `/settings --click "Bluesky app"`;
      `/settings/invites --click "Post the invite on Bluesky" --click "Open in
      another app"`.
85. **Who may start a group** (D-73, a default; `docs/GROUPS.md` "Who may start
    a group"). New group, with A group picked, asks the server as it
    opens, and where you can't start one the form gives way to why, under the
    same two kinds:
    - **On the way:** "You can start a group once you’ve logged on 7 different
      days.", a bar in ink with "4 of 7 days" under it, "Logs in a private
      space don’t count toward it." only for someone who keeps a tracker in
      one, and "Supporters don’t wait, and can have 5 groups at a time."
    - **At the most you can have:** "You’ve started a group, and one is the
      most you can have at a time. Deleting it makes room." and "Supporters can
      have 5."; for a supporter "You’ve started 5 groups, and 5 is the most you
      can have at a time. Deleting one makes room."
    - **Support the app** is the foot's button where it would help and can be
      paid for; otherwise there is no foot. A circle is the other kind,
      a press above.
    - Until the answer is in, a skeleton. **No answer is never a no**: the form
      shows, and pressing Make says what the server says ("Couldn’t check
      whether you can start a group. Try again in a minute.").
    - **The Support sheet** gains a point, "Start up to 5 groups, with no
      wait", where this app starts groups and your account can have one.
    What it leaves open:
    - **Nothing says it before you get there.** Groups and challenges offers New
      group to everyone, and nothing tells you when the seventh day is done.
    - **Going from one kind to the other loses the keyboard's place**, as it did
      before: the two are separate forms.
    - **Web only** (iOS spec 00, I-176): the iOS app shows its form, and says
      the server's words when a start is refused.
    - The gate is on the real host since 2027-01-02; the page has been seen in
      the preview harness, never with a real account. Preview:
      `"/friends/groups/new-group?kind=own" --group-room 4`.
86. **So many times a month** (D-74, the owner, 2027-01-02, with three phone
    shots). No artboard: D5's and DD3's yes or no are kept every day. For a yes or
    no with a goal of so many times a week, a month or a year
    (`utils/timesGoal.js`, every rule and word):
    - **The tile**: "0" "of 4 this month" over a slot for each time, soft until
      it is done and the label's mark after, drawn with DayBoxes' `todo` and
      `done`. One row to ten, two to twenty, a ProgressBar past that. Under the
      figure, "3-month streak" once there is a whole period behind this one.
      Once a period: "Done" or "Not yet" "this week", the word small enough to
      keep its unit beside it on a phone's half tile.
    - **The page's head**: "This month", "0" "of 4 times", the slots on the solid
      (as faint as a bar's track there), and "4 to go, 14 days left." or "Done for
      this month. 3-month streak." No week's Days done and missed.
    - **Rows**: "0 of 4 this month" in the list, on Home and on the check-in's
      card, where it is before the card's day; "0 of 4 in Oct" in Home's table of
      the week, whose last column is 118px.
    - **The slots are decoration** (`aria-hidden`): the words beside them say
      both figures.
    - What it leaves open: a count or an amount with a streak by the week or
      month still says its streak, and a counter's ring reads a weekly amount as
      today's; a journal, a form and a clock likewise. Your profile's tiles and
      link cards still say the week's days to others. Whether a slot should say
      which day filled it. Not in the iOS app (iOS spec 00, I-177). Preview:
      `--variant times`, `"detail:Out without my phone"`, `"detail:Long walk"`.
88. **A plus in the middle of the tab bar** (D-76; the owner, 2027-01-02, from
    drawings of it: "on the web it should sit inside in the middle, and then
    on the iPhone I think it should be in the middle as well. And yeah,
    tapping a simple tracker could log it right away."). On a phone, in both
    apps. No artboard: D1 draws four places and Home's + Log. §4.1 has the
    button, §6 "The plus" the sheet. Built:
    - **Ink, not a colour.** The bar's one filled shape is the place you are
      in (`--fill-on`), so the plus is the page's strongest mark and says by
      itself that it isn't a fifth place. It has no word: its name is said to
      whoever can't see it ("Log or start something").
    - **The places keep their size.** Five columns where there were four; the
      place's shape is at most 84px wide and fits at 320px.
    - **Home's + Log and Trackers' + New are gone from a phone's header**,
      which leaves the bell there and the search here. What they opened is in
      the sheet: More is the log sheet's own list, New tracker the flow. From
      1000px both pages keep their button, since there is no bar. Trackers'
      empty card, which left making one to that New on a phone, has New
      tracker at every width.
    - **A tile says what it will do before it is pressed.** A press that
      writes at once is a surprise unless the tile looks it, so the three
      kinds that do wear a mark, and what opens something wears none.
    - **A press never unticks.** A row's round button takes a yes back; here
      a yes already given opens its sheet, where the day can be changed.
    - **Undo is exact.** It writes back what the day held before the press,
      through the same calls a row uses, and only what this app wrote.
    What it leaves open:
    - **Nothing on the pages without a bar.** A tracker's page has its own
      Log button in the bar's place; Groups, a challenge, History and
      Settings have no plus.
    - **No key and no desktop version**: `L` and `N`, the sidebar's New
      tracker and Search and commands do the same there.
    - **The order can't be picked.** It is the check-ins', then age, which may
      put the tracker someone logs most behind More.
    - **Private trackers are among the tiles** with nothing marking them, as
      on Home.
    - **iOS** (iOS spec 00, C-335) is written and its core tested, and its
      screens have never been built or seen: how the disc sits in the
      system's glass bar above all.
    - Seen in the preview harness, never on a phone or with a real account.
      Preview: `/ --size phone --click "Log or start something"`.
89. **The emoji and colour follow the name** (D-77; the owner, 2027-01-02). Not
    drawn. §6 "Emoji and colour" says what it does. What it leaves open:
    - **English only.** The word list is ours, about 1,500 words and phrases
      for what people track. A name in another language picks nothing and
      wears its kind's stand-in until an emoji is picked by hand, as an
      unknown English one does.
    - **A wrong guess is still possible** where a word has two meanings
      ("Spring", "Bass"). The list is one line an emoji in
      `constants/trackerWords.js`: a fix is moving a word.
    - **The colour is worked out from Google's emoji pictures**, then set by
      hand for the common ones (`PICKED_COLOURS`), since a picture's main
      colour isn't always what it stands for. Apple draws a few in other
      colours. Only the six named colours are ever picked.
    - **Two trackers can come out alike.** Nothing looks at the emoji and
      colours your other trackers wear.
    - **Trackers made before keep what they have.** One with no emoji wears
      D-37's stand-in, and its settings don't offer to change it by its name.
    - **The iOS app** has the word list in its core, where first run's typed
      ideas use it. Its New tracker still asks for an emoji (iOS spec 00,
      I-179).
90. **Inviting friends** (§6 "Invites"; D-78, the owner, 2027-01-02). No
    artboard: the sheet is built from New tracker's choice cards and the Support
    sheet, the card from the Support card. Every numbered detail of D-78 is a
    default. What it leaves open:
    - **Nobody has earned anything yet.** `sql/042` is applied since 2027-01-02.
      Where the server says nothing about earning (a failed read) neither does
      any screen: the sheet, the cards, the links and the questions are all
      there without it.
    - **Seen over fakes alone.** The counting was run over the SQL itself, in
      PGlite; nobody real has come by one of these links, and no card of one has
      been pasted into a real app.
    - **It asks once.** Someone who says No thanks can still say so later from
      Settings' You were invited, while the device keeps the invite. On another
      device the question is never asked, since only the one that opened the
      link knows of it.
    - **An app's own browser.** A link opened inside another app keeps its invite
      there; someone who then signs in from their own browser isn't asked.
    - **The index has to hear of the friend.** While it is behind, a friend
      counts late, and a count never goes back. One who tracks only in a private
      space is never counted, which the page says.
    - **Three days is three days.** A friend who logs every day counts on the
      third, and what they brought is given when the inviter next opens the app.
    - **Coming back can count twice**: someone who deleted their data, returned
      and was invited again is new to us, since we kept nothing that says who
      they were.
    - **A challenge's card is as fresh as its copy**: an hour, as any card
      (`docs/OG.md`).
    - **The Invite card is the same on Friends and You**, and both can be seen
      in one visit. It can't be put away; it goes when everything is earned.
    - **Not on Home**, where nothing asks for anything (D-47).
    - **Web only** (iOS spec 00, I-180). Preview: `--invites 1/2`, `--referral
      mira:challenge`.
91. **Which publications** (§6; D-79, the owner, 2027-01-02). No artboard: choice
    cards with a checkbox list in the second, as the workout's columns are listed.
    What it leaves open:
    - **No real account has used it.** The harness's has five publications, one of
      them in someone else's account.
    - **Only where the article names its publication**: standard.site's and
      Leaflet's. Other blogging apps' own records can't be split (D-79).
    - **The tracker's page doesn't say which.** Its head reads "articles" whichever
      are counted, so two trackers over two publications are told apart by their
      names.
    - **Somebody with more than 4,000 articles** sees no figures beside the names,
      since not every one was read, and one named only by older articles may be
      missing from the list unless it is theirs.
    - **A publication that moves** to another address keeps its record, so an
      article that names the record still counts. One that names the old web
      address stays under that.
    - **At most 101 picked**, which is the lexicon's limit on one condition.
    - **Picking is web only** (iOS spec 00, I-182). Preview: `--social --variant
      publications "settings:Articles published/connection" --click "Change it"`,
      and `/trackers/new/details?kind=auto --click "Articles published"`.
92. **Trackers dragged into your own order** (D-80; the owner, 2027-01-02, with a
    phone shot of §10.65's sheet). Not drawn. With Edit on, on Trackers' board:
    - **Lifting.** A mouse lifts a tile once it has gone 6px with the button
      down; a finger or a pen holds it for 200ms first. Before that a swipe
      scrolls and a press opens the sheet. Held, the tile is over the others with
      the dialog's shadow, 3% larger, and the phone ticks where it can.
    - **Moving.** It follows the finger inside its own group's grid, and the
      others slide to where they will be (`--dur-card`). Where it goes is the
      place whose tile would be drawn nearest the held one, worked out as the
      grid itself fills (`utils/tileDrag.js`), so wide and half tiles mix without
      swapping back and forth. Within 72px of the bars the page scrolls by
      itself, the faster the nearer.
    - **Letting go** slides it into its place and writes the order at once,
      offline too. `Esc`, or the system taking the finger, puts it back and
      writes nothing. "Run moved to 2 of 7." is announced.
    - **Without dragging** (WCAG 2.5.7): the tile's sheet ends with its place, "2
      of 3 in Home", and two round buttons, Move earlier and Move later. Alone in
      its group, it has neither.
    - **The line over the board** is "Press a tile to change how it’s displayed.
      Hold and drag to move it.", and by check-in "… to move it, and its check-in
      asks in that order." While a search is on, nothing moves and the line has
      its first sentence alone.
    - Under reduced motion the held tile isn't enlarged and nothing slides.
    What it leaves open:
    - **Not from one group to another** (D-80.1).
    - **A tracker in two areas** has a place in each, and moving one leaves the
      other.
    - **A custom board** keeps Arrange's arrows, and the list, an area's Edit and
      a check-in's setup theirs.
    - **Two devices at once**: of two orders made for one area, the later write
      stands whole; for the trackers in none, each tracker's own.
    - **Not in the iOS app** (iOS spec 00, I-181), which draws the trackers in no
      area with the last edited first.
    - Tried in Chromium with a mouse and with touch events, not on a real phone.
      Preview: `/trackers/board --click Edit --drag "li:has-text('Run')=0,260"`.
93. **Community challenges** (§6; D-81, the owner, 2027-01-02). No artboard:
    the card is built from Friends' featured challenge, the page from Updates'.
    Every numbered detail of D-81 is a default. What it leaves open:
    - **There is none yet**, and it was built over fakes: a pretend host with six
      challenges. The first real one is the owner's to start (plan P55.3).
    - **The shared total has met no real challenge.** Its sum (`sql/043`) is held
      to the app's own figures in a check, over made-up people. A link's card
      says the rule ("Reach 10,000 km together") and who leads, not the total so
      far; Ended rows, Friends' strip and the rows on Groups and challenges
      show your own figure. Nobody is told that a target was reached.
    - **The line in Notifications comes when one is made**, which may be days
      before it starts. Nothing says that one begins today or is nearly over,
      and nothing is pushed.
    - **Only the app's own.** One that somebody else made can't be featured.
    - **Not on Home before you join**, nor in first run, nor on the landing.
    - **A very large board** shows its leaders and you, as any public one does.
    - **Web only** (iOS spec 00, I-183). Preview: `--community [mode]`.
94. **Coffee** (§6; D-82, the owner, 2027-01-02). No artboard: the page is a count's with Books' lists in it, the
    sheets Books' and a form's. What it leaves open:
    - **No real account has used it.** Nothing has been written to a real host,
      and nobody has looked at a brew logged here inside Arabica.
    - **The names say `alpha`.** If Arabica moves its records to other
      collections, brews logged after that are in neither app's count until the
      names here are changed too.
    - **The permission is a second trip.** It reloads the page, which comes back
      to the tracker with the sheet closed.
    - **Its records are read whole** each time the page opens: six collections,
      at most `MAX_PAGES` pages each. Someone with thousands of brews waits for
      them, as on Books' shelf.
    - **Recipes are only picked.** One can't be made, changed or saved from a
      brew here (P56.5).
    - **Arabica's likes, comments and its feed** aren't shown. A brew's own page
      is a press away, "Open in Arabica".
    - **A brew never answers a check-in.** Coffee counts itself, so no check-in
      asks about it, as with Books.
    - **Someone else's Coffee tracker** shows its days and not its brews.
    - **Web only** (iOS spec 00, I-184). Preview: `--variant coffee
      "detail:Coffee"`, and `--variant coffee-new` for its first day.
95. **A goal typed as what each tap adds** (P7.23; a person's feedback, passed on
    by the owner, 2027-01-02, with a phone shot). They wanted to do two things 26
    times each, and both trackers came out with a "+26" button; they pressed one
    to see, it added 26, and nothing offered to take it back. Two causes:
    - **The details asked for one figure, and it wasn't the goal.** "Each tap
      adds" was a stepper as large as a goal's, beside the unit, and the step
      that does ask for the goal comes after it and is marked optional. It is a
      sentence now, with Change (§6 "What each tap adds"). No idea in the
      catalogue sets one, and most counts go up by 1.
    - **A count's plus logged in silence.** A yes or no's button takes its press
      back; a count's had no way to. It has the toast and Undo the tab bar's plus
      had already (§6 "A count's plus says what it did").
    What it leaves open:
    - **Trackers made this way before** keep their step: a step of 26 may be
      meant, so nothing is changed or asked. Their owner sets it back in How you
      log it, and deletes the log from its row in History.
    - **A toast for every press of a count.** Each takes the last one's place, and
      only the last press can be undone. Said for every count rather than only for
      steps over 1, since a press by mistake is as likely on either. A default.
    - **"This year" in a goal's Counts** shows only once the goal is "in all",
      which is where someone wanting 26 in a year has to find it.
    - **Not in the iOS app** (iOS spec 00, I-185), whose details have the stepper
      and whose count buttons log in silence.
    - Seen in Chromium with the harness, not on a phone or with the person who
      wrote. Preview: `/trackers/new --click "A count" --click Next`,
      `/trackers --click "Add 1 to Water"`.
96. **The keyboard over a sheet that just opened** (P7.24; the owner, 2027-01-02,
    with a phone shot of New board: "The inputs shouldn't get automatically
    focused on mobile because it causes the keyboard on mobile to come up and it
    covers the sheet initially"). The rule was there and a few sheets were let off
    it, on the thought that the tap which opened them was a tap to type: New board
    and Rename, a check-in's note, a journal's words, New area's second step. A
    sheet sits at the foot of the screen, which is where the keyboard goes, so the
    shot shows its title and nothing else. None is let off now (§8). What it
    leaves open:
    - **One more tap to write a note.** It opens on the whole sheet, and the words
      wait for a tap.
    - **An iPad is a touch device too**, so a dialog there opens with the keyboard
      down, and with a keyboard of its own attached its field isn't focused either
      (Tab reaches it).
    - **Found beside it**: Add an account opened saying "Type your handle" before
      anything was typed, since the press that opened the step also sent its empty
      form. Mended.
    - **Not in the iOS app** (iOS spec 00, I-186), whose sheets the system moves
      above the keyboard.
    - Seen in Chromium as a touch phone, where no keyboard is drawn, and not on an
      iPhone.
97. **A check or a cross by a group's address** (D-83; the owner, 2027-01-02, with a
    phone shot; §5 "Fields"). No artboard. New group's address is asked about 0.4
    seconds after the last key, once it is three letters long, and the line under it
    says what came back:
    - "Its handle: run-club.ethogram.app", in the quiet hint's look, until something
      is known, and where nobody answered.
    - "run-club.ethogram.app is available." · "longrun.ethogram.app is taken. Try
      another." · "That address can’t be used here. Try another."
    - To an admin (D-55), of one kept for us: "support.ethogram.app is reserved. You
      can use it as an admin."
    - An address that can't be one, left for that long: "Lowercase letters, numbers
      and hyphens only, not at either end."
    A start refused over the name says so under Name, one over the address in the
    address's own line, and focus goes there. The foot says what is about neither.
    What it leaves open:
    - **The name is checked only when Make is pressed.** Nothing about it is asked as
      it is typed.
    - **An admin the host doesn't count as an operator** sees a check and is then
      refused: the app can't ask the host who its operators are. The words then say
      where the two lists are. Never seen: whether the host's own list of words
      (`GROUP_HOST_RESERVED_ADDRESSES`) holds its operators too.
    - **An official name can't be saved again** later until the group's DID is in
      `OWN_GROUPS` (D-83.5).
    - **Web only** (iOS spec 00, I-187). Seen in the preview harness, never with a
      real account. Preview: `"/friends/groups/new-group?kind=own" --groups --click
      'sel:input[maxlength="64"]' --type "Run Club"`, and with `--access list` as an
      admin.
98. **Sharing one tracker or one log** (§6 "Sharing a link"; P19.7, D-44; the owner,
    2027-01-02, with two phone shots of the menus). No artboard. Share comes first,
    over a hairline where Report or Block follows. What it leaves open:
    - **A card of several logs has no link of its own.** A check-in has no page of
      its own, so the sheet asks which of its logs.
    - **Your own tracker's page has three dots for Share alone**, after Edit, and
      none where the tracker isn't public: nothing there says that making it public
      would bring them.
    - **A menu opens downward whatever is under it**, as before, so one near the foot
      of a phone's screen can run under the tab bar until the page is scrolled. It
      is a row longer now.
    - **No Share** on You's own tiles, a project's steps, a book, a film or a coffee,
      a reply or a note: each is a press from a page that has it, or has no page.
    - **Web only** (iOS spec 00, I-188). Seen in the preview harness, where the
      browser copies; never with a phone's own share sheet. Preview: `--social
      /friends --click "More: report or block" --click "Copy a link"`, `detail:Run
      --click "More: share"`.
99. **A group or a circle** (D-84; the owner, 2027-01-02, with a phone shot of New
    group: "I think it's confusing that both of these things are called groups.").
    No artboard. Atmosphere Groups keep the word; what the app called a private
    group is a circle, everywhere it is read (§7):
    - **New group or circle** asks "What are you making?": **A group** ("Has its own
      name, members and roles. Other apps that support Atmosphere Groups show it
      too.") or **A circle** ("Just the people you add. Other group apps don’t show
      it."). Where no group can be started it is New circle, and asks nothing.
    - **Groups and challenges** keeps its name and address, with Groups and Circles
      as its two sections.
    - **A challenge in one** says which: "Group challenge" or "Circle challenge" on
      Home and Friends' rows, "Group · 3 people" or "Circle · 3 people" over its
      name on its page.
    - **Who it's for** reads "A group or circle" ("Only its members can open it.")
      for someone in an Atmosphere Group that takes part in tracking, else "A
      circle" ("Only the people you add can open it.").
    - **Found beside it, and mended:** Friends and Search listed the space an
      Atmosphere Group keeps its trackers in as a private group named after a
      challenge in it, and its page then said it wasn't one of your groups. They
      list the group itself, and lead to its page. The Private spaces row counted
      it too; it counts circles. Delete account told someone in an Atmosphere Group
      that only its owners could take them off; it now says what of a group stays,
      as the iOS app did.
    What it leaves open:
    - **The address of both is /friends/groups**, and the code, the records
      (`app.ethogram.group`) and the older notes here say "group" or "private group"
      for a circle. Nothing was moved: a link already sent still opens.
    - **A circle is not a Bluesky or atproto word.** Another app that reads this
      app's records would call it what it likes.
    - **The iOS app has the same words** (iOS spec 00, C-336), its screens only
      parsed.
    Seen in the preview harness, both kinds, sizes and themes. Preview:
    `/friends/groups/new-group --groups` and with `--spaces` alone,
    `/friends/groups --groups`.
100. **Names and pictures where they were missing** (the owner, 2027-01-02, twice on
    the feedback board: "Avatars and usernames aren't appearing", "in some areas like
    replies, on the home page where it shows who else has checked in, etc"; "when
    opening someone else's tracker page it doesn't show their name and avatar"). They
    were read and not drawn:
    - **Home's phone strip** (D1) has each one's picture, and under "3 people checked
      in today" who they are, on one line: as many as it has faces, then how many more
      ("Mira Okafor, Jonas Berg, Sam Lee and 2 more"). It is a 64px row for it, where
      the artboard's is 56.
    - **Replies and a challenge's notes** have the picture at their head, yours with
      your own. Your reply goes by the name your page has.
    - **Standings** (D13) have a picture each; yours still says You. A circle's name
      someone who joined without a name by their profile's, where they read "A member".
    - **Someone else's tracker** has its owner's picture (32px) and "Mira Okafor’s
      tracker" over its name, signed in as signed out, and Whose it is says the name,
      the handle under it, where it said "See their profile".
    - **Who to invite**, in New challenge, shows the pictures Search does.
    What it leaves open:
    - **The name and picture are Bluesky's**, as on a feed card: someone who changed
      either here only is seen with them on their profile alone.
    - **Web only** (iOS spec 00, I-189). Written without a browser at hand: not yet
      looked at in the preview harness. Preview: `--social --pictures / /friends
      detail:Mira/Run`.
101. **Feedback behind the plus** (the owner, 2027-01-02, on the feedback board: "add
    feedback submission to action button", "surface feedback board so more people will
    use it"). The board was two presses into Settings, or a search. Now:
    - **Feedback is the last thing the plus can start**, and opens the form over the
      page.
    - **What can be started is two rows, a word each** (the owner, the same day, of five
      buttons with Send feedback the widest: "too many start something buttons", "too
      much text inside those buttons", and the one that is bigger "should definitely be
      new tracker"). Tracker has the first row to itself; Challenge, Group, Invite and
      Feedback share the second. "Start something" over them says the "New". It is as
      tall as the four were before Feedback came. At 320px each of the four is 66px wide
      and "Challenge", the longest, about 59px.
    - **The form leads to the board.** "See what others sent" is the first thing in it,
      so the plus brings people to the board and someone may find their bug there and
      vote for it. One entry and not two: the sheet is for starting things, and a second
      tile for a page would be the sixth.
    - **Going to look costs nothing.** What was typed is kept in memory, for that account,
      and is in the form when it is next opened; Send feedback is the board's first
      button. A reload loses it, as it does any draft of this form.
    What it leaves open:
    - **No new way in from 1000px**, where there is no plus: Settings' row and Search and
      commands, as before.
    - **Web only** (iOS spec 00, I-191): the app has no feedback board.
    - Written without a browser at hand: not yet looked at in the preview harness.
      Preview: `/ --size phone --feedback --click "Log or start something" --click "Send
      feedback"`.
