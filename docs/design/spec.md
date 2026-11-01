# Concept D: design spec

**Status: binding for all UI.** Concept D replaced the Multitrack UI in the swap
(plan P2.11, D-7). Multitrack's docs and the ones before it were removed at
P7.1; nothing in the code follows them.

"Concept D" is a working name (it was the fourth of four concepts, "Check-in").
Rename it freely; the files don't depend on the name.

Read with:

- `docs/design/plan.md`: the build plan, with checkboxes. Tick items as they land.
- `docs/design/decisions.md`: the product decisions behind this spec (D-1 to
  D-30). D-14, the app name, is deferred, and D-26 to D-30 are defaults the
  code ships with until the owner decides them (a group closed to you, the
  ask before a group link, records kept when a space can't be read, logging
  into a group opened to anyone, the group host lookup off by default).
  D-24 puts the app's own groups and Open Social groups side by side.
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
| **Trackers** | Every tracker as a list (act) or a board (see), and each tracker's page | D4, D5, D6, DD3 |
| **Friends** | Friends' check-ins, groups and challenges, profiles | D11–D15, DD5 |
| **You** | Your profile, level, badges and settings | D16 |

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
   who sees it in plain words. New trackers start **Off your profile**. Call
   something private only when it is in a space (your own, or a group's), never
   call anything encrypted, and show the not-encrypted sentence beside it
   (§7). A group is called a group, never a space, and one whose admins
   opened it to anyone isn't called private.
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
| `--sunken` | `#F4F3F8` | Radio cards, reply input, bar tracks | |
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

### 3.3 Labels

A tracker's `color` field keeps the label ids it holds today (`brick`, `slate`,
`mustard`, `moss`, `plum`, `kraft`, absent means `grey`), so no data migrates.
`utils/labels.js#labelOf` stays (it also maps legacy hexes); only the values
change. Each label has five roles:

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
| Page title (desktop) | 40–44 / 46–50 | 800, −0.02em | DD1, DD3, DD5 |
| Page title (phone) | 34 / 40 | 800, −0.02em | D11 |
| Sub-page title | 28–30 / 32–36 | 800 | D12, D15 |
| Sheet title | 26 / 30 | 800 | D14 |
| Section heading | 18–20 | 800 (display) | "This week", "Standings" |
| Primary button | 18–20 | 800 (display) | |
| Row title | 15–16 | 700–800 | |
| Body | 15 / 21 | 400–600 | notes, bios |
| Secondary | 14 | 500–700 | |
| Caption, meta | 13 / 18 | 500–700 | |
| Tab label, `kbd`, ledger header | 12 | 700–800 | |

### 3.5 Shape, space and depth

- **Radius:** 36 check-in card · 32 sheet top, phone hero · 30 desktop hero ·
  24–26 cards, tiles, feed cards · 22 radio cards · 20 primary buttons (56px) ·
  16–18 fields, segmented tracks · 12–14 segments, nav items, chips · 10 ledger
  cells · 6 `kbd` · full for pills and avatars.
- **Spacing:** 4px base. Phone side gutter 16px (headings sit at 22px). Desktop
  main padding `clamp(16px, 4vw, 48px)`, content max 1120px.
- **Sizes:** controls 44px minimum; primary buttons 56px (52 in a desktop
  panel); list rows 50–64px; chips 32px; tab bar 84px including the home
  indicator inset.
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
  the foot crossfading where they change. The same screen (a profile's
  views, Trackers and Board, a tracker's settings sections, a query) never
  moves. Under `prefers-reduced-motion` the slides become a 120ms fade and
  page and step transitions don't run (tokens `--dur-card`, `--dur-rise`,
  `--dur-sink`, `--dur-push`, `--dur-step`, `--dur-tab`, `--dur-fade`).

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
(`--line-dash`) is decorative and carries hidden text.

## 4. Layout

One breakpoint: **1000px** (the same as today's `useIsMobile`).

### 4.1 Phone (< 1000px)

- **Tab bar** at the bottom, 84px: Home, Trackers, Friends, You. Icon over a
  12px label. Active: a 60×30 `--fill-on` pill behind the icon, label at 800.
- **Top of a tab:** page title (34px) with up to two 44px round icon buttons on
  the right (search, invite). Content starts below the status bar (58px top
  padding in the artboards).
- **Sub-page:** a "‹ Parent" back link (44px) at top left, title under it.
- **Flow foot:** a bottom bar (12px 16px 30px padding, rule on top) with the
  primary action at 56px; a secondary sits to its left.
- **Sheets** rise from the bottom over a scrim (D4b, D14): 32px top radius, a
  grabber, a title, the primary in the sheet foot.

### 4.2 Desktop (≥ 1000px)

- **Sidebar**, 232px, white with a rule on its right edge, sticky:
  brand · nav (44px items, active `--fill-on`) · **New tracker** (`N`) · on
  pages other than Home, the next check-in as a dark "6 to go · Start" button ·
  your account at the bottom.
- **Main**, centred, max 1120px. Page title 40–44px with tools on the right.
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
- Signed out, a public page has neither tab bar nor sidebar: one bar with
  the way in, the foot on a phone and a banner on desktop (§6, "Signed-out
  public pages").

## 5. Components

These are presentational components (no store or service imports) in
`src/ui/`; `src/ui/README.md` documents each one. Each entry names its
artboard.

**Shell**
- `TabBar` (phone) and `Sidebar` (desktop), driven by the same four
  destinations. `aria-current="page"` on the active one's own page,
  `"true"` on its sub-pages. D1, DD1.
- `FocusBar`: Leave/Cancel, progress or title, step count. DD2, DD4.

**Actions**
- `Button`: `primary` (ink), `secondary` (`--fill`), `label` (a tracker's
  solid, e.g. "Log a run"), `on-dark` (white on night, e.g. Start), `text`.
  A tracker's main action reads "Log" and its name as typed ("Log Run",
  "Log Water"), not the artboards' verb phrase: a free-text name doesn't
  make one (owner, 2026-10-20).
  Heights 56 / 52 / 44.
- `IconButton`: 44px round, `--fill` or bare. Always has an `aria-label`.
- `Pick`: a quick-pick button (`5 km`, `5.9 km reaches 20`); on a card it is a
  translucent dark chip. D2b, D8.

**Choosing**
- `Segmented`: a track with a raised white selected segment. Three roles,
  three semantics: switching views or routes is a `nav` with `aria-current`
  (List | Board); filtering is a group of `aria-pressed` buttons
  (Following | All | Discover); a form value is a `radiogroup` (How precise).
  D4, D11, D8.
- `ChoiceCard`: a radio or checkbox inside a light card. Selected is a 2px ink
  inset ring with a filled dot. Use a native `input` inside a `label`. This is
  the one selection style for cards. D7, D9, D10, D14.
- `Checkbox`: native, `accent-color: var(--ink)`, 22px. D0b, D10.
- `Swatches`: 44px circles; selected gets a 3px paper gap and a 2px ink ring;
  mustard carries its outline. D8, DD4.
- `ChipToggle`: multi-select idea chips with `aria-pressed`. D0a.

**Fields**
- `Field`: label above (13px, 700, `--dim`), 52px input, 16px radius. Focused
  or active: 2px ink inset ring. Outline: §10.1. D8, DD4.

**Lists and data**
- `ListRow`: 50–64px; title, optional subtitle, value right in `--dim`,
  chevron in `--icon-dim`; separators are rules. D12, D16.
- `TrackerRow`: a tracker with its one-tap action (64×44) on the right. D4.
- `Tile`: a board tile on the label tint, 24px radius, 140–164px tall, drawn to
  fit what it tracks: bars for a weekly amount, a ring for a daily count, day
  boxes for a yes/no streak, a line for a rating, the last session for a
  workout, the last note for a list, a trend line for a measurement. D5, DD3.
- `Ledger`: the week as a real `<table>`, one row per tracker grouped by
  check-in, days across, a "This week" summary column. Cells are 32px: the
  value on the tint, a check, a note icon, an empty outline (nothing), or a
  dashed outline (still to come tonight). Visually empty cells carry hidden
  text ("Nothing", "Done", "Still to come tonight"). DD1.
- `Standings`: rank, avatar, name, a bar (tint; yours in the solid), value;
  your row on the tint with `aria-current`. D13, DD1.
- `Avatar`: initials on `--avatar` in `--ink-2`. Never coloured.
- `LevelCard`: "Level 9 Committed", an ink progress bar, XP to the next level.
  Level titles come from `utils/leveling.js`. D16.

**The check-in**
- `CheckinHero`: label, streak link, "N to go", the time line, the queue as
  chips in the order it will ask, Start. Dark. D1, D1b, DD1. Not drawn but
  needed for the other schedule kinds: "2 of 3 today" for `random` and
  `count`, "One is waiting" when a random moment has passed, and the next time
  when nothing is due. With several check-ins, the one due soonest gets the
  hero and the rest are rows under it.
- `CheckinCard`: header (tracker icon, name, an "Off your profile" pill when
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
  is `inert`. D4b, D14.
- `FeedCard`: neutral avatar, name (link to the profile), "Evening check-in ·
  20:12", the logged items as chips on their tints (only what was logged, only
  what is public), each note attached to its tracker ("On Run · Canal loop"),
  like (`aria-pressed`) and reply counts. On desktop the reply thread opens
  inline with "Replies are public, like the check-in." D11, DD5.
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
| Check-ins | not drawn | `/check-ins`, `/check-ins/:id` (`new` makes one) | The list, Change the order, Pause check-ins; one check-in's name, trackers with their order and questions, schedule, this device's times, reminders on this device, pause or delete |
| Check-in card | D2, D2b, D2c, DD2 | `/check-in/:id` (keep: a reminder opens it) | `:id` names the check-in (e.g. `evening`) |
| Check-in done | D3 | `/check-in/:id/done` | Every answer changeable; says what's public; Share to Bluesky beside Done |
| Trackers, list | D4 | `/trackers` | Grouped by check-in, or by folder (`?group=folder`, where folders are made and edited); one-tap actions; search; archived trackers folded at the foot |
| Trackers, board | D5, DD3 | `/trackers/board` (redirect `/insights`) | Tiles; inspector on desktop; your boards and their charts in the Board select (`?board=<rkey>`, D-4) |
| A tracker | D6, DD3 inspector | `/profile/:actor/:nsid/:rkey` and its `/space/…` form (keep) | `…/history` the whole history, `…/log` the page with the log sheet open; someone else's is read only, with Track this too; one in a group that isn't yours asks first ("Open this group?") |
| Tracker settings | not drawn | the permalink plus `/edit`, `/edit/:section` | Below |
| Log something | D4b | sheet over the current route | Today, yesterday or a picked day; opened without a tracker, it asks which first |
| New tracker | D7–D10, DD4 | `/trackers/new` (keep) | Four steps; previews where it will show; or "Set everything on one page" (not drawn) |
| First run | D0a, D0b | no route: the gate shows it in focus mode | Three steps (§10.14); ends by offering the first check-in |
| Friends | D11, DD5 | `/friends` (redirect `/feed`) | Following · All · Discover |
| A check-in and its replies | D11, DD5 (the thread) | `/activity/:did/:rkey` (keep), or the entry's permalink | The feed card with its thread open |
| Groups and challenges | D12 | `/friends/groups` (redirect `/challenges`) | Your challenges, Private groups (both kinds, D-24), Starting soon |
| A group | not drawn | `/friends/groups?group=<space uri>` | The ask for a group that isn't yours; its challenges and standings, members; for its owner Add people, Remove, Copy invite link and Delete; in an Open Social group, Add [App name] to this group |
| A challenge | D13 | `/challenge/:did/:rkey`; shared links open its record permalink (keep) | Also its `/space/…` form |
| Join a challenge | D14 | sheet over the challenge | Decision D-3 |
| Start something together | not drawn | `/friends/groups/new` (redirect `/challenges/new`) | A flow: what it counts, the rules, who it is for |
| New group | not drawn | `/friends/groups/new-group` | A flow on one page |
| Someone's profile | D15 | `/profile/:actor`, `/profile/:actor/:tab` (keep) | Track this too; tabs `check-ins` and `badges` (none is Trackers), lists `followers` and `following`; your own DID or handle opens You, except its two lists |
| You | D16 | `/profile` (keep) | Level, badges, followers and following, settings rows (§10.15), All settings |
| Edit profile | not drawn | `/profile/edit` | |
| Settings | not drawn (D16's rows) | `/settings` (keep: Stripe's checkout returns here) | You's rows under headings, plus the few that live only here |
| Blocked accounts | not drawn | `/settings/blocked` | |
| Private spaces | not drawn | `/settings/spaces` | Whether spaces work here and why not, Just you, Groups of both kinds, the group host lookup |
| Invite friends | not drawn | `/settings/invites` | |
| Notifications | not drawn | `/notifications` | |
| Achievements | not drawn | `/achievements` | |
| Leaderboard | not drawn | `/leaderboard` | |
| Landing | not drawn (a board, P7.5) | `/` signed out | |
| Sign in | not drawn | `/sign-in` (keep) | Returns to the address it was opened at; at `/sign-in`, to the page that sent it there (`/` with none) |
| Create an account | not drawn | `/create-account` (keep) | |
| Share to Bluesky | not drawn | sheet over the current route | The composer (`app/Composer.jsx`) |
| Report | not drawn | sheet over the current route | `screens/moderation/ReportSheet.jsx` |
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
`/edit[/:section]`, a folder, the `/space/…` form (a space read needs a
session), an unknown tab, any other route, and an address with an empty
segment inside it or a malformed escape. A trailing slash, the query and the
hash don't change the answer.

Check-ins, Settings and its pages, Notifications, Achievements and the
leaderboard sit under You (`app/nav.js#tabForPath`). Other old addresses go
somewhere near: `/challenges/…` to Groups and challenges, `/folder/…` to
Trackers, and `/log`, `/quick-log` and `/record` to Home (`app/routes.jsx`
REDIRECTS). A folder's permalink opens Trackers grouped by folder.

Also keep the `/s` share route (`api/share.js`, which never forwards the
OAuth trip's own params) and the `?ref=` capture in `main.jsx`. From the
sign-in pages, OAuth returns to the address they were opened at, or the page
that sent them (router state `from`), query included
(`screens/auth/authWords.js#returnPathFor`), and a failure lands on
`/?error=` (`backend/api/oauth/callback.js`). Signed in, `/sign-in` and
`/create-account` go to `/`.

Built with no artboard, from the primitives (most in Phase 6): the landing,
sign-in and create account; the running clock and a time tracker's page;
projects; games; journals with photos; boards and their charts;
auto-tracking ("From another app"); folders; private spaces and both kinds
of group, the app's own and Open Social's (D-24); notifications;
moderation; achievements and the leaderboard; the Bluesky composer;
supporters and invites; export. Dark mode is §3.3a. What was
decided while building them is below.

**Amounts outside a check-in** (decided while building P3.8): when a tracker's
goal adds up (a sum goal, such as 20 km a week), logging an amount adds it to
the day; every other number sets the day's value and the sheet says "Saving
changes it". Editing a day from History always sets. The check-in's amount
card (D2b) is the exception: it asks about the day, so it always writes the
day's total (§5; owner, 2026-10-20).

**New tracker and settings addresses:** `/trackers/new`, `/trackers/new/details`,
`/trackers/new/goal`, `/trackers/new/who` and `/trackers/new/all` (every
setting on one page); a tracker's settings at its permalink plus `/edit` and
`/edit/:section` (`details`, `input`, `goal`, `checkins`, `sharing`,
`connection`, `more`). `/trackers/new?kind=auto` opens with From another app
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
  trackers), the rest log themselves or are projects, or there are none (New
  tracker for both), or the first load failed (Try again). Its one privacy
  sentence names where the entry goes, by where the tracker is (§7;
  `screens/shared/useEntryPrivacy.js`), and a match's sheets use the same
  words.
- **Check-ins list.** On a phone, New check-in and Change the order stack
  full width in one column. Pause check-ins pauses them all until a date; a
  check-in's own page pauses or deletes that one.
- **Trackers.** With no trackers the empty card offers Show me ideas on a
  phone, which replays first run (the header's New makes one), and New
  tracker beside it on desktop. With every tracker archived the list says so
  above the Archived group, opened, and the board keeps its Board select
  while boards exist (Group by, Show and New board go). Add a chart with
  nothing to chart offers only Cancel. An empty project page has no foot
  (the Steps add field is the way on), and a tracker with nothing ever
  logged prints no words beside its month.
- **One glyph and colour per tracker.** The artboards draw line glyphs, never
  the emoji. The glyph comes from a tracker's emoji, else a word in its name,
  else how it is logged, else its substrate
  (`utils/trackerGlyph.js#glyphNameFor`), and its colour is its label, else
  grey (`#colorIdOf`); every screen draws the same pair.
- **The running clock.** One clock runs at a time: starting one stops and
  logs the one running, and says so (a check-in's clock card warns first:
  "Starting it stops Reading at 42m."). Its strip sits above the tab bar on
  a phone, at the top on a page with its own bottom bar, and sticky at the
  top of the content column on desktop; it hides on its own tracker's page.
  A space tracker's clock stays on this device ("Only on this device"). Stop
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
  finish-by date, then Add a step. Edit steps renames, moves, links, unlinks
  and removes (with Undo). Its check-in card is §10.3.
- **A game.** The foot is Start a match and Log a past one; in a match, End
  as a win, End the match, or a sheet that asks how it ended. Rounds are a
  table; darts cricket scores a turn at a time on the grid of 20 down to 15
  and the bull. History
  corrects a finished match. Once matches exist, the format and the column
  the score adds up are fixed. Its check-in card is §10.3.
- **Journals** (a list tracker's page). Entries by day, 25 at a time, then
  "Show older entries". A photo opens the viewer (Previous, Next, ← and →).
  Edit is the log sheet; Delete has Undo, but an entry with photos asks first
  and has no Undo, everywhere (`utils/entryActions.js`). Up to four photos,
  none in a space: in place of Add photos the composer says "Photos can’t
  go in your private space yet.", "Photos can’t go in a private group
  yet." or, in an Open Social group, "Photos can’t go in a group yet."
  (`utils/journal.js#spacePhotosWords`).
- **Boards and charts** (D-4). A board's ⋯ holds Rename, Share to Bluesky and
  Delete; the new-board sheet says a board is kept off your profile. A chart
  is a line, bars by day, week, month or year, a calendar, or one figure,
  with an optional goal line; "Days the goal was met" is offered only with a
  per-period goal. Arrange moves charts with Move up and Move down. On a
  phone the Board select and New board get a row above D5's; with no boards
  yet, New board waits at the end of the board.
- **Folders** (D-13). Grouped by folder, the list has New folder, and each
  folder's ⋯ has Edit folder and Delete folder (its trackers stay). The sheet
  sets the name, the trackers (only those in the public repo) and their
  order.
- **Tracker settings.** More: Duplicate, Archive or Unarchive, Export (CSV,
  JSON), and Delete, which says how many entries go with it. A copy stays
  where its tracker is, so in a group host's group the store wouldn't make
  a new tracker in (§10.27) Duplicate stays in reach, makes nothing and says
  why under the buttons and on a press, in the store's words for a copy
  ("Its group is open to anyone, so a copy can’t go in it.", "Its group
  hasn’t added [App name] yet, so a copy can’t go in it.";
  `settings/MoreSection.jsx#duplicateLockOf` over
  `utils/spacesView.js#copyLockOf`), and How you log it's lock note leaves
  out "Duplicate the tracker to start fresh." ("Fixed once you log: 2
  entries already use it."; "1 entry already uses it"). Sharing: who
  sees it, who can like and reply (the five modes, your default marked) and
  posting to Bluesky; off your profile, the opt-in says its posts are public
  on Bluesky anyway, and a tracker in a space prints the hard stop instead:
  Who can see it fixed where it was made ("A private space: just you", "A
  private group: Crew", "Open to anyone: …" once an Open Social group's
  admins open it), the note led by its group's kind, then "It can’t be
  moved out."; Details has no "What the check-in asks" for it, since no
  check-in can ask about a tracker in a space. From another app: what it counts and since when,
  Change, Bring in past history, and Disconnect (what it counted stays).
  Save writes only what changed and says "Saved, but some changes didn’t go
  through." when a check-in or folder change was refused; when the
  tracker's own write is refused the store's toast says why, the edit stays
  in the form, and nothing says "Saved".
- **A connection that isn't counting** (`trackerStore#useConnectionNote`:
  `uncounted`, a count of new values over more records than one read takes,
  or `undated`, a day taken from another field over the same). Nothing it
  shows may read as a figure (architecture rule 9): the head says "New ones
  aren’t being counted." in the figure's place and This week is left out;
  its Trackers row, board tile, the board's inspector and the settings
  preview say "New ones aren’t being counted"; Home's desktop ledger leaves
  its days unmarked and its week column reads "Not counted". Its settings
  say why and what would work (`settings/connectionNote.js`): "There are
  too many plays to tell which values are new, so nothing new is counted.
  Counting how many plays there are would work, but it counts every play,
  not just new values." for `uncounted`; "There are too many posts to read
  them all, and each one’s day comes from another field, so nothing new is
  counted. Leaving “The date it counts on” blank would work." for
  `undated`. Bring in past history then says "There are too many records
  to tell which ones are new, so nothing was brought in." ("…to read them
  all…" for `undated`).
- **Friends.** Pull down on a phone to read the feed again. Discover lists
  other people's public trackers, searchable and narrowed by kind, each a
  Track this too away. DD5's "You follow them on Bluesky" card hides while
  there is nobody to show (the AppView dark, or none of them here yet).
  Following says "You don’t follow anyone yet" only once your follows are
  known: the store has read them, or the AppView answered this session
  (`utils/friendsFeed.js#followsNobody`). A read of whom you follow, or of
  your blocks, that failed is "Couldn’t load check-ins" ("The social feed
  didn’t answer just now.", Try again), never nobody. Show older follows
  the Following feed's own reads (`feedService#loadFollowingFeed`'s
  `hasMore`). The groups strip's note is "Only members can open a group and
  see its standings." (or "Only members can open a group, unless its admins
  open it to anyone." with an Open Social group in it).
- **Groups and challenges.** On desktop (D12 draws the phone) the rail puts
  Start something together above Starting soon, so Starting soon arriving
  never moves the primary; Starting soon hides while the AppView has none.
  A challenge paints with its own colour, else its template's, else the
  tracker you count it with (`utils/groups.js#challengeColor`). Gaps name
  ranks ("4.4 km to 2nd", "6.3 km ahead of 2nd", "Level with 1st"); a
  streak challenge counts days ("You 5 days", "2 days to 1st."). Home's rail
  card for a public board the AppView answered empty says "Standings come
  online soon." until a read this session proves the AppView live, then the
  challenge page's "Nobody else has logged anything for it yet." A
  challenge's More holds edit (each field locked with its reason once it
  starts or someone else joins) and delete for its owner, leave (one joined
  with a copy offers "Also delete my copy (12 entries)", off by default),
  and Report on someone else's. On desktop its head is a rounded card and
  the board sits beside a rail card for the tracker you count it with,
  under its Who can see it word as its own page has it ("Public", "Off your
  profile", "A private space", "A private group", or "Open to anyone" once a
  group host's admins open its group: `spacesView#trackerVisibility`).
  In a group closed to you it offers no Join, no Invite and no "Join it to
  add a note.", and it says why once, with no Try again
  (`utils/spacesView.js#closedGroupWords`, "This group was deleted."): in
  Standings when their read was refused, else beside the foot, else in
  Notes. If you count it with a tracker in that group, the foot offers
  nothing but Stop on a clock already running and says the tracker's lock
  line (below, "A tracker in a group closed to you"). Join leaves out "A
  new tracker for this" where the store would refuse one in the group (a
  group host's group opened to anyone, without [App name], where groups
  don't work here or the sign-in doesn't cover them, or not yet known to be
  private: `spacesView#joinCopyLockOf`) and says why under the choices in
  the store's words ("This group is open to anyone, so a new tracker can’t
  go in it.", "This group hasn’t added [App name] yet, so …", "Your sign-in
  doesn’t cover groups yet, so a new tracker can’t go in this one. Sign out
  and back in to use them.", "This group hasn’t loaded, so …"; the rest in
  §10.27; with none of yours to count either, "None of your trackers in the
  group can count for it." and only Close). Your challenges waits while the
  spaces are checked and your groups are first listed
  (`spacesView#challengesGroupsWait`), and while the store folds in a set
  of spaces its last whole load didn't merge (`useOwnRecords({ spaces:
  true })`, the store's `spacesBehind`); when that listing didn't come back,
  "A challenge in one of your groups may be missing." sits under the list,
  or in place of "No challenges yet" (`#challengesGroupsShort`).
  Start something together is three steps; New group is one page, and a
  group left half made offers Finish it.
- **Private groups** (Groups and challenges, where spaces work or while you
  have any) list both kinds of group in one order: yours, the ones you
  joined, an Open Social group that has added [App name], one that hasn't,
  and one closed to you last (`utils/groups.js#sortGroupRows`). A group this
  app made reads who is in it and what it is doing ("3 members · 361 km
  together", or "Nothing running yet" once its challenges were read). An
  Open Social group reads its handle first ("rainshadow-riders.opensocial.fyi
  · 12 members"), or "Not added yet", "Didn’t finish adding", "Its host
  didn’t answer" or "Can’t be opened here". A closed one reads "Not open to
  you", "Deleted", "Switched off" or, for a group on a server [App name]
  doesn't know, one that doesn't let it in or one it can't read yet, "Can’t
  be opened here" (`spacesView#groupListLine`, `#groupClosedLine`). With the
  group host lookup off on this device, one row, "Your groups on
  opensocial.fyi", offers Look them up, described by "This asks
  opensocial.fyi which groups you’re in." (off until you turn it on, D-30,
  a default); once on, the host's part says
  while it reads, says "Couldn’t look up your groups on opensocial.fyi."
  with Try again, and says "You’re in more groups on opensocial.fyi than
  this shows." when the host listed more than were read. "No private groups
  yet. Start something together and keep it to a group." waits until your
  own groups were listed whole this session (`spaceStore`'s `ownListing`):
  until then a "Loading your groups" row, and a listing that didn't come
  back says "Couldn’t load your groups." with Try again (offline, "Your
  groups need a connection."), or, under rows it could show (a group host's,
  or the last ones read), "Couldn’t load all your groups, so some may be
  missing." (`spacesView#groupsListShort`). Try again keeps the line on
  screen, busy, until the read answers (`#listingShown`). The one privacy note leads with "Only
  members can open a group." ("…, unless its admins open it to anyone."
  once an Open Social group is listed), then the not-encrypted sentence.
- **A group's page** (`screens/groups/GroupPage.jsx`) draws one state at a
  time (`hooks/useGroups.js#useGroup`). While the spaces are checked it is
  the group's name, or "A private group" ("A group" for an Open Social
  one), over a loading row. A group that isn't in your list asks first ("A
  link into a group that isn't yours", below). "This group didn’t open"
  ("Couldn’t open the group.", Try again) is a read that failed. A refusal
  is its code's title and line (`spacesView#groupRefusedPage`: "This group
  isn’t open to you" with "It may have been deleted, or you’re not in it.",
  "This group was deleted", "This group is switched off", "This group
  can’t be opened here" with why, and, where the spaces check had no
  answer, "Couldn’t check whether groups work here" with Check again).
  In a group that was deleted, switched off or isn't open to you, where the
  store still holds what you wrote there, Delete what I wrote says how much
  goes and asks first ("Your 2 trackers and 41 entries in it go for good.
  What others have already read can’t be recalled."). Someone added to a
  group who hasn't joined reads "You were added to Crew." with Join. A group you can read
  has Challenges, Members, Open the group’s site for an Open Social group,
  the one privacy note (its kind's lead, then the not-encrypted sentence)
  and, for its owner, Delete the group; on desktop the site, the note and
  Delete sit in a rail card ("About this group").
  - **Challenges.** Each is its row (your place on the right, "2nd of 3")
    over its standings and the line under them: the combined total where
    the figures add up (D-9; never an average or the latest figures), then
    what they are ("103 km together. Totals in km, from each person’s
    tracker for this challenge."; "Averages in km, …", "Latest figures in
    kg, …": `utils/groups.js#boardNote`). Short of a board it says "Nobody
    in the group has joined it yet.", "Only you so far. The standings show
    once someone else joins.", "One member has joined so far." or "Nobody
    has logged anything for it yet."
    An ended one reads its standings only on See how it ended. Start a
    challenge here is offered in a group you can put data in
    (`spaceStore#writableGroups`), so not in an Open Social group its
    admins opened to anyone.
  - **Members.** Who is in it, its owner first ("Owner"; "Admin" on an Open
    Social roster). Its owner also sees "Added, hasn’t joined yet" under
    them, with Copy invite link and "Adding someone doesn’t tell them. Send
    them the link privately.", and has Add people and Remove (each confirm
    names what goes). Anyone else in a group this app made reads "Only the
    group’s owner can add or remove people."; an Open Social group offers
    neither, since its admins run it on its own site.
  - **An Open Social group [App name] isn't in yet.** "Add [App name] to
    this group" for a member who may ("With [App name] in it, its members
    can start challenges here and log to them."), else "An admin of the
    group can add [App name]." and Open the group’s site. One whose add
    didn't finish says "Adding [App name] didn’t finish, or the group
    removed it. Its admins can sort it out on the group’s site.", with Add
    [App name] again for whoever may and how it went beside it ("It still
    didn’t finish."). One whose host hasn't answered waits, then says
    "Couldn’t reach the group’s host." with Try again, busy while it asks.

  Everything that changes a group needs a connection: offline its buttons
  stay in reach and a line beside them says why.
- **A group read in part** (architecture rule 9). Standings that came back
  without every member never rank: the members heard from, yours first and
  the rest by name, each with a figure and no place, bar or total
  (`screens/groups/HeardFrom.jsx`, `spacesView#heardFromRows`), under "Not
  every member could be read, so someone may be missing. Places show once
  they can be." with Try again. With nobody heard from it is that line
  alone, never "Nobody in the group has joined it yet." Everywhere else a
  place would show (the challenge's hero, its row on Groups and challenges,
  the Friends strip, Home's card, the check-in summary's "Now 2nd in …") gives
  your own figure instead (`utils/groups.js#rankedBoard`). The other reads
  across a group's members share the opening: a members list ("…, so
  someone may be missing.", and no member count in the head or the row), a
  group's challenges ("…, so a challenge may be missing.", never "Nothing
  running yet"), and a page whose list and a board both came back short,
  which gets one line ("…, so a challenge or someone’s figures may be
  missing. Places show once they can be.") whose Try again reads them all.
  The opening holds however the read fell short: a member's server didn't
  answer, the read ran out of room for someone, or the group lists more
  writers than one read takes.
- **Start something together's who step** ("Who’s it for?", Where it runs)
  offers "A public challenge" ("Anyone with the link can join. Names and
  totals show on the board.") and, where spaces work, "A private group"
  ("Only the group’s members can open it." until it is chosen); where they
  don't, it is the line "A public challenge". Chosen, a private group holds
  Which group (the groups you can put data in, of both kinds, named so no
  two read the same: "Crew, made 3 October", `utils/groups.js#groupChoices`)
  or A new group with its Group name. The one privacy note leads with the
  picked group's kind (`spacesView#pickedGroupLead`; a new group is one this
  app makes), adds "Its members see how Reading is set up." when your
  tracker's setup goes with it, then the not-encrypted sentence; a public
  one says "The challenge, its board and who joined are public." People are
  added only to a group you made or a new one ("They become members of the
  group."); otherwise a hint says who decides ("Only the person who made
  the group can add people.", or "The group’s admins decide who’s in it."
  for an Open Social group). Take part says when your tracker can't count
  as it is ("Reading is in a private group, so a new one set up the same
  way counts for you.", or "… in another group, … in the group."). Create
  needs a connection only to make a group or to add people to yours
  (`utils/groups.js#createNeedsNet`): offline, the reason shows above Create
  before it is pressed ("You’re offline. Making a group needs a
  connection.", "You’re offline. Adding people to the group needs a
  connection."), and in an existing group the challenge and your joining it
  queue, so the done screen says "The group’s members can open it once it
  syncs." Done offers Open it, and Copy invite link in a group you made.
- **Private spaces** (`/settings/spaces`). While the check runs it says
  "Checking whether private spaces work on this account". Where spaces
  don't work it names the gate that failed (`spacesView#spaceGate`): "Not
  switched on for this app yet", "Sign in again to use them", "Not allowed
  by your account yet", "Your account’s server doesn’t offer them yet" or
  "Couldn’t check just now", each with its line; only the last two offer
  Check again, which says only what changed ("Checked. Nothing has
  changed."). Off offers no space, so it carries no privacy sentence. Where
  they work: Just you (your personal space: "It’s made the first time you
  keep a tracker in it, or now." with Make it now, else its first five
  trackers, or New tracker opening on it with `?in=personal`); Groups
  (both kinds, in Groups and challenges' order, a closed one saying so, no
  count beside the title, and the same loading, failed and "No groups yet."
  rule, with "Couldn’t load all your groups, so some may be missing." under
  rows it shows while your own listing is out); Look up my groups on opensocial.fyi (on or off on this device,
  described by what it asks); New group; then On this account: "Private
  spaces work here." with the alpha sentence, how many of your trackers
  show as this device last had them (below), and, with the wide
  development grant, "This sign-in lets [App name] open every private space
  you can, and change or delete the ones you own, whichever app made
  them." The one privacy note is the not-encrypted sentence, led by
  Groups and challenges' line when there are groups.
- **A tracker in a group closed to you** (D-26, a default; the store's
  `held` with a closed code: the group was deleted, switched off or isn't
  open to you; `spacesView#closedLockOf`). Its page keeps every control in reach and
  writes nothing. The foot is one line, "The group it was in was deleted,
  so you can’t log to it or edit it." ("The group it’s in isn’t open to you
  any more, …", "The group it’s in is switched off, …", "[App name] isn’t
  open to its group’s members right now, …", "The group it’s in can’t be
  opened here, …"), beside its actions, which are `aria-disabled` and
  described by it; a press says it again. Settings' Save, More's Duplicate
  and Archive and every action in From another app are held the same way;
  its steps, history, the match in play and today's sessions only read.
  Two things still work: More's Delete, which tidies your own copy, and
  Stop on a clock that was running when the group closed ("Stop still
  works, and keeps the session on this device." follows the line; on
  other pages the running clock shows its category as words, not a
  select). The log sheet refuses it and its picker leaves it out. Its row
  on Trackers and Home has no one-tap action and says "Its group was
  deleted" ("Its group isn’t open to you", "Its group is switched off",
  "Its group can’t be opened here") in place of its reading, and its board
  tile has no +. Only a group is ever closed: your private space never is.
- **Records this device can't read now** (D-28, a default; the store's
  `held` with any other code: a space read that failed for now, a listing cut short, a
  sign-in or host that doesn't cover spaces at the moment;
  `spacesView#heldKind` `'stale'`) show as this device last had them, and
  what you change waits in the outbox. Such a tracker's row on Trackers
  adds "· may be out of date" to its reading, and Private spaces says once
  how many: "Your 3
  trackers in your private space show as this device last had them." ("…
  in groups", "… in your private space and in groups"). The sync words say
  why such changes wait (§10.5).
- **A link into a group that isn't yours** (D-27, a default; a group's
  page, or a member's tracker, a check-in or a challenge in a group you
  didn't make, aren't listed in and haven't opened this session:
  `spaceStore#spaceLinkState` `'confirm'`) reads nothing until you say so, because reading tells whoever
  runs the group who you are. The page is "Open this group?", the group's
  address as one row ("A private group", "Made by @mira.bsky.social"; or "A
  group" over the Open Social group's handle), "Opening it tells whoever
  runs the group who you are.", then Back and Open it
  (`screens/shared/SpaceLinkConfirm.jsx`; offline, Open it stays in reach
  and says "Opening it needs a connection."). Open it confirms the group for
  the session and the page reads. On an account where spaces don't work, or
  where the spaces check had no answer, nothing asks: the record says it
  can't be opened here (next).
- **A record in a space this session can't read.** One of your own
  trackers (or its settings) at a space link the store's whole load didn't
  read is never gone (`tracker/OwnSpaceRecord.jsx`,
  `spacesView#ownSpaceRecordState`): it says "This tracker can’t be opened
  here" with why ("It’s kept in your private space, and private spaces
  aren’t available on this account.", or "It’s kept in your private space.
  Sign out and back in to open it." when this sign-in doesn't cover it; "a
  private group" for a group this app made, "a group" for an Open Social
  one), "Couldn’t check whether private spaces work
  here" with Check again when the check had no answer, or "This tracker
  didn’t load" with Try again (offline, "This tracker needs a connection")
  while the listing of your spaces didn't come back whole. A challenge and a
  check-in in a group say the same on such an account ("This challenge
  can’t be opened here", "This check-in can’t be opened here", with no Try
  again; "Couldn’t check whether groups work here" when the check had no
  answer). Someone else's tracker in a group that refused the read says why
  by its code (`spacesView#remoteSpaceWhy`: "It’s kept in a private group,
  and only its members can open it. This account isn’t one of them."), one
  read only in part says "It’s kept in a private group, and not all of it
  could be read. Try again later." (whether a server didn't answer or the
  read was cut; "It’s kept in a group, …" in an Open Social group, whose
  admins decide who reads it), and a check-in whose owner keeps more there than one read brings back says
  "Its owner has more in this group than [App name] can read at once."
- **You.** On desktop the head runs across the top, Settings fills the main
  column and the level and badges sit in a 340px rail; from 1000 to about
  1260px the level card and badges sit side by side above Settings. Its rows
  beyond D16's are §10.15. The Settings page adds Post to Bluesky as you
  log, Vibrate on a tap (on a touch device that can), Agent access, Replay
  first run and the version.
- **Edit profile** uses first run's words: Picture, Choose a picture (and
  Banner, Choose a banner), About you, and offline "You're offline. A picture
  needs a connection to save. The rest saves now and syncs later." (first
  run's line leaves out "You're offline.").
- **Notifications.** Newest first, grouped by day; each line names the person
  ("Sam Lee replied") and opens what it is about. A moment after the page
  opens everything is marked seen; read state is per device.
- **Achievements** puts its one privacy sentence before the badge choice:
  "The badge you wear is public. It shows beside your name wherever your
  level does." A level-up is a toast, never a modal ("Level 7 · Committed",
  with See it opening Achievements). The leaderboard sits under You, reached
  from Achievements.
- **The composer.** The budget reads "275 left" ("167 left, mentions
  included"); mentions are removable; then the link card, Copy link and
  Post. Posted, it toasts "Shared to Bluesky" with View. A tracker's first
  auto-share opens it as a preview, and only posting it is consent: Not now,
  Esc, the scrim and the close button skip that one post. Every shared link
  is public, a permalink or your profile, never the Board, and a post about a
  tracker off your profile says it is public on Bluesky anyway.
- **Report and block.** The report sheet's privacy sentence sits in its
  head, which never scrolls. A lapsed sign-in turns Send into Sign in and
  keeps the draft. Beside every Block: "You won't see each other's check-ins,
  likes or replies here. They aren't told, but blocks are public records, as
  on Bluesky." Block has Undo.
- **Invites.** Share your link (Copy your link where there is no share
  sheet) and Post the invite on Bluesky. The count comes from the AppView,
  never a made-up figure; the ladder shows only rewards that exist (D-23).
  One privacy sentence: who joined through your link is public.
- **Supporting** (the Support the app row's sheet). Monthly and Yearly wait
  until this account's supporter status is known, since checkout would
  only refuse otherwise (`utils/youSettings.js#supportOfferState`). Opening
  the sheet reads it again ("Checking your supporter status", a loading
  row); with no answer the sheet says "Your supporter status didn’t load."
  with Try again (offline, no Try again), and when Try again brings it
  back, Monthly takes the focus. On Patreon, where it is set up, never
  waits. Stripe's way back to `/settings?support=…` is a toast for each
  answer (`hooks/useSupportReturn.js`: "You’re already a supporter, so
  nothing was charged.", "Couldn’t start checkout. Nothing was charged."
  with Try again, "Sign in again to start checkout. Nothing was charged.").
- **Landing** (a board since P7.5, the owner's pick of five directions:
  more shown, less said). The page is one board of the sample week's real
  tiles, the headline its first cell: a tile on the check-in ink
  (`--checkin`, `data-surface="dark"`) holding the h1, the way in on desktop
  (Create an account on the queue chip's fill, Sign in white) and "Sign in
  with Bluesky, or any account on the AT Protocol." On desktop the board is
  four across at DD3's 14px, rows at least a large tile tall (164px): the
  headline two by two at the top left with Run, Water, Stretch and Mood
  beside it, Reading and Kitchen reno under it, the challenge's standings two
  by two beside those (its gap line at the card's foot), then Weight and
  Garden log; it fits a 1280 by 800 window. On a phone it is two across: the
  headline the whole width, six tiles (Run and Mood wide, as on the
  board), then the challenge. Each tile is a different way of keeping
  track, so "Track anything" is shown, not explained; nothing on it opens.
  A "Sample" line under the board says whose week it is (a visually hidden
  "A sample week" heads the tiles). The one section of words left is How
  your data works, under the board. The landing's header keeps its quieter
  pair; on a phone Create an account and Sign in share the foot in equal
  halves from 360px and stack below it. The private space adds "Spaces are
  new, so you may not be able to make one yet.", since a signed-out page
  can't know whether the visitor's host serves them. A shared link, its
  query included, survives the landing, sign-in and first run, and first run
  ends on it.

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
    Track this too and no tile menus; More holds only Open on Bluesky, and
    Share moves up beside it. Its tabs replace the address rather than push
    it, so Back never steps through them. Your own DID or handle is just a
    profile. On desktop it keeps its centred 800px column, Share and More at
    the right of the back row (decided in the P6.19 review).
  - **A tracker** is someone else's tracker's page for every tracker, the
    owner's own included, and `/history` draws the same page. The eyebrow is
    "Mira Okafor’s tracker" (the handle when there is no name, "Tracker"
    until the profile answers); no Track this too or its note, no More.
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
    root of a shared link: on a phone the back slot holds "What is [App
    name]?" to the landing, drawn as the sign-in page's own top link (no
    chevron) and carrying the page so the landing's Sign in still returns
    here, and on desktop nothing (the brand goes there). Never Friends,
    Groups and challenges or Trackers. A challenge that can't be shown, and
    a link whose handle no account has (no profile to go back to), offer the
    same "What is [App name]?" in the card, unless the back slot already is
    that link.
  - **The tab** names the page as its h1 does: "Mira Okafor · [App name]",
    "Followers · Mira Okafor · [App name]", "Run · [App name]", "100 km in
    November · [App name]", "Mira Okafor’s check-in · [App name]" ("Tracker",
    "Challenge" or "Check-in" while it loads or can't be shown). Signed in
    the tab follows the page's h1, as on every page (§8).
  - **Off your profile** (unlisted) records reached by a direct link show as
    they do signed in (§7: the record can still be looked up).
  - A page whose code didn't load leaves out "Your changes are kept" (§10.5).
    What the pages leave open is §10.24.

## 7. Copy

- Plain sentences in sentence case. Friendly, never cute. No exclamation marks.
  No em dashes in UI copy.
- **Visibility words.** A tracker's three choices are exactly these
  (`utils/trackerForm.js#VISIBILITY`):
  - **Public**: on your profile and in friends' feeds.
  - **Off your profile** (`visibility: unlisted`): kept off feeds and your
    public profile. Say honestly that the record can still be looked up.
  - **A private space**: only you, or a group you pick, can ask for it;
    always with the not-encrypted sentence (D-8), word for word: "A space
    limits who can ask for the data. It isn’t encrypted: the server that
    hosts your account, and any app you sign in to, can still read it."
    (`constants/spaces.js#SPACE_COPY.notEncrypted`).
- **A group is a group, never a space.** Once a tracker is in one it reads
  by where it is (`utils/spacesView.js#trackerVisibility`, `#spaceRowWord`):
  Who can see it says "A private space" for your own, "A private group"
  for a group of either kind, and "Open to anyone" (the public icon) once an
  Open Social group's admins open it; a list row adds "· your private
  space", "· private group" or "· open to anyone" to its reading. Sentences
  split the same way (`utils/groups.js#spacePlace`): your own is "your
  private space" ("Photos can’t go in your private space yet."), a group
  this app made "a private group" ("Likes and replies aren’t available in
  a private group yet."), and an Open Social group, whose admins decide
  who reads it, "a group" ("Photos can’t go in a group yet."). Several at
  once join their places ("your private space or a private group",
  `#placesWords`); someone else's private space is "a private space"; and
  a line said before the place is known uses words true of each ("a
  private space or a private group", `#SPACE_OR_GROUP`). The UI never says
  credential, scope, PDS or repo.
- **One privacy note where a group is shown or picked as a place for
  data:** the lead for its kind, then the not-encrypted sentence. A group
  this app made: "Whoever made this group decides who’s in it, and anyone
  in it can read everything here, through any app they use." An Open
  Social group: "The group’s host keeps a copy, and the group’s admins
  decide who can read it. They can open it to anyone.", or once they have,
  "Anyone can read this group’s [App name] data." A list of groups: "Only
  members can open a group." Your own space, on a tracker's page: "Only you
  can ask for Mood." Where an entry is written the sentence says where it
  goes (`utils/trackerPageLog.js#privacyFor`): "Mood is in your private
  space, so only you can ask for this entry.", "Crew km is in a private
  group, so only its members can ask for this entry.", "Hill climbs is in a
  group, so only the people its admins let in can ask for this entry.",
  "Garden swap’s group is open to anyone, so anyone can read this entry and
  its note."
- **Before a group is read**, a link into one that isn't yours says
  "Opening it tells whoever runs the group who you are."
  (`SPACE_COPY.openUnknown`). After people are added: "Adding someone
  doesn’t tell them. Send them the link privately." (`SPACE_COPY.inviteSend`).
- **A read across a group's members that fell short** opens "Not every
  member could be read" and never says a server failed when none did (§6,
  "A group read in part").
- **A group closed to you** is said by its code in the same words
  everywhere (`spacesView#groupRefusedWords` and its page, row and lock
  forms, `#closedGroupWords` for the last two): it was deleted, it is
  switched off, it isn't open to you, [App name] isn't open to its members
  right now, it is on a server [App name] doesn't know, it doesn't let [App
  name] open it, or it is on a server [App name] can't read yet.
- One privacy sentence per screen at most, where the decision is made or the
  data is shown ("Mood is off your profile. The rest is public.").
- Ranks, not people: "4.4 km to 2nd", not "4.4 km behind Mira".
- Units after values ("5.9 km"); durations as "1h 06m"; times and dates follow
  the user's locale (the artboards show 24-hour en-GB).
- A setting that can't change says why ("fixed once you log").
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
- Every page's tab reads "<the screen's h1> · [App name]" and follows the h1
  as it changes ("Settings · [App name]", "History, Run · [App name]"): the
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
    (`--tabbar-h`) and the gap, or the toast. Both rules sit in `:where()`,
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
- At 320px a reading wraps rather than losing its end (WCAG 1.4.10): a
  tracker row's name and subtitle take two lines each before an ellipsis,
  and a challenge row's line wraps with its time words ("13 days left")
  kept whole.
- Native inputs wherever possible (radio, checkbox, text). Custom radios use
  `role="radio"` inside a `radiogroup` with arrow-key support.
- Sheets and dialogs: §5.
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
  again whose card goes, to `<main>`. Open it on a link into a group
  replaces its page once or twice (the record's loading page, then the
  record), so for 8s, until a key or a press, focus left on nothing goes to
  `<main>` (`screens/shared/SpaceLinkConfirm.jsx#keepFocusOnMain`). Join on
  a group's page, and Add [App name] to this group once it answers (added,
  stuck or refused, its button goes), give it to `<main>`; Add [App name]
  again that came back stuck keeps it; the support sheet's Try again that
  brings the status back gives it to Monthly.
- A control a lock holds (a tracker in a group closed to you, §6) stays in
  reach and in the tab order, `aria-disabled` and described by the lock's
  one line, and a press says the line again. Look them up is described by
  what it asks ("This asks opensocial.fyi which groups you’re in."), and
  offline by why it can't.
- Toasts (WCAG 2.2.1): one waits while focus or the pointer is in it and runs
  on with the time it had left; one with an action (Undo, See it) is up at
  least 8s; none stays unless it stands for a state (§10.5).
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
  - A status that mounts with its words in it isn't reliably read out, so
    one that arrives with a state fills just after it mounts (60ms): a read
    that failed where its content would be (`screens/friends/ReadFailed.jsx`,
    "Couldn’t load your groups."), and a page that turns into another
    one-state page, which says its title and line (`StatePage` in
    `screens/shared/SpaceLinkConfirm.jsx`: a group's loading page becoming
    "This group was deleted", the ask "Open this group?").
  - The support sheet's "Your supporter status didn’t load." is said once
    per read that comes back without the status, from a region already in
    the sheet; its line on screen is `aria-hidden`.
  - Private spaces' Check again says only what changed ("Checked. Nothing
    has changed."; "Checked. Private spaces work here now." is read out but
    not shown, since the page itself changes), from one region at the
    page's root that stays mounted while the page swaps between Off and
    Ready.
  - A line that only says why a button can't act offline sits in a status
    beside it ("Adding it needs a connection.", "Opening it needs a
    connection."), empty while online.
- **Keyboard model in the check-in:** 1 to 5 answer a rating; ← goes back;
  N adds a note; L saves it for later; Esc leaves (answers are kept); Space
  starts a check-in from Home; N opens New tracker elsewhere; / focuses search.
  Single-key shortcuts must be switchable off (WCAG 2.1.4): a "Keyboard
  shortcuts" row in You. They never fire while focus is in a text field.
- `prefers-reduced-motion` respected (§3.5).
- Visual-only marks (ledger cells, streak boxes, charts) carry text alternatives.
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
     the title (the top right holds the page's icon buttons), a sub-page's
     back row (a tracker's or a challenge's hero too) puts it at the right
     while it fits whole beside the back link, else on a line of its own
     under it (`app/Screen.jsx#BackWithSync`), so no back row lays the page
     out wider than the screen, and first run keeps it in its top row beside
     the step count by the same rule. A flow centres it under the FocusBar
     at both sizes. In the page, Offline and "Can't reach the server" show
     at once, but Syncing and "3 changes to sync" only once changes have
     waited 3s, so a write that lands at once never moves the page; the
     sidebar's show at once. The offline loading screen shows it only for
     changes still to sync, since its title already says offline.
     Private changes held for a space say why, by reason
     (`state/syncStore.js#heldWords`): "1 private change is waiting. Sign in
     again to save it." only where a new sign-in releases it; "1 change
     can’t be saved: its group isn’t open to you." for a closed group; else
     that they wait and on what ("2 private changes are waiting: their
     server isn’t answering.", "… this app’s server hasn’t turned private
     spaces on."). They are a lasting state, shown at once, and are never
     cut: they wrap, and the pill grows round them.
   - **Loading** is a skeleton of the page's first shape, in its own layout
     at both sizes (`app/BootPlaces.jsx` for the boot screen): Home's date,
     greeting and head buttons over the ink hero (its blocks in the chip
     tone) and today's rows, on desktop the wide hero, the week's ledger card
     and the rail's card; Trackers its switch, count and rows with their
     buttons (the board its selects and tiles); Friends its switch, groups
     and feed cards; You its head, level card, badges and settings rows;
     someone's profile its head, Follow, tabs and tiles; any other page its
     back row, title and a panel of rows in the 680px column. A title that
     needs no data is drawn as itself. The boot screen sits in the app's
     chrome once the account is known to be set up (its preferences say
     first run is done; they are read first), and bare before that, so no
     tabs show before first run. A tracker's or a challenge's page is its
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
     one); before that the page is plain, since the sign-in may come next.
     First run's loading has first run's shape. Known gap: the hint is this
     device's, so a device whose saved session is refused still boots as the
     flow before the sign-in.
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
     back online. Your changes are kept on this device."
   - **An absence needs a whole load.** One of your own records the store
     doesn't hold is gone ("This tracker is gone", "This check-in isn't
     here") only after a load this session came back whole. After a failed
     or partial load it didn't load, with Try again ("Your check-ins haven't
     loaded yet" on the check-in and its summary); offline it waits for the
     connection. A link whose handle no account has says "No account has
     that handle" ("The link may be mistyped, or the handle may have
     changed."). Your challenges, follows, likes and blocks follow the same
     rule: until they are known, Join, Follow, Track this too, "No challenges
     yet", "You don’t follow anyone yet" and Starting soon wait or say the
     load failed, and so does a list of your groups ("No private groups
     yet", "No groups yet.") until your groups were listed whole. A read
     that came back in part is never read as everyone (§6, "A group read in
     part"), and a record in a space this session doesn't read says it
     can't be opened here, never that it is gone (§6). A write that builds
     on a day the store hasn't read (a day before the device copy's cut, or
     an empty day in a space whose entries were listed only in part) is
     refused with "That day hasn’t loaded yet. Try again in a moment." until
     a load reads it. Someone else's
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
   - **Out of date.** After a refresh that didn't read everything, a line
     over what still shows says so, with Try again: "These may be out of
     date: [App name] couldn’t read them all." on Trackers and its board (a
     server that didn't answer and a space listing cut at its cap are both
     that; `screens/shared/LoadNotice.jsx#STALE_LINE`), "These figures may
     be out of date." on a tracker's page, "This history may be out of
     date." on its History, "These settings may be out of date." over its
     settings. With nothing to say it takes no room. Home and Friends show
     cached figures without it (a known gap). A record kept from a space
     this device can't read now carries its own "· may be out of date" (§6,
     "Records this device can't read now").
   - **Changes the server refuses** get one toast: "A change couldn't be
     saved and was reverted.", or "3 changes couldn't be saved and were
     reverted.", the count running on while it is up. A new tracker the
     server refused says so on its page and its settings instead ("This
     tracker wasn't saved", "The server refused it, so it isn't in your
     account. Make it again.", New tracker), and the toasts that said it was
     made and reverted go.
   - **Toasts** sit above the tab bar on a phone (above a page's own foot or
     a sticky Save, at the top while a sheet is open) and bottom right on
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
     online.").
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
7. **App name.** D-14 is open, so the frontend calls the app "[App name]"
   everywhere it names it: the sidebar, the sign-in pages, the landing,
   first run, tab titles, posts and link cards, the OG card and share page,
   `index.html` and the manifest. It is one constant,
   `src/constants/app.js#APP_NAME` (with `APP_SHORT_NAME`, `APP_TAGLINE` and
   `APP_DESCRIPTION`), so naming the app is an edit there, plus
   `ui/shell/Sidebar.jsx`'s `appName` default (`ui/` imports nothing outside
   itself). The backend is its own project and names the app apart: the
   OAuth client metadata's `client_name` (`backend/lib/config.js`), which an
   account's host may show when you sign in, still says "tracker".
8. **Keyboard shortcuts setting.** D16 doesn't draw a "Keyboard shortcuts"
   row; You and Settings carry one ("Keyboard shortcuts · On"), kept per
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
    draw them), on a row of their own under the avatar's, so their 44px
    targets and focus rings stay clear of the handle: about 17px under it on
    a phone, against D15's 10px.
14. **First run's three steps.** D0a and D0b draw two ("1 of 2"). First run
    has three: D0a's ideas, how friends see you (not drawn: Use Bluesky,
    Import and edit or Start fresh when there is a Bluesky profile; a
    picture, Name and About you; an invite still to answer), and D0b's when
    and who,
    so the count reads "1 of 3". A replay with a profile and no invite skips
    the middle step. It opens when a whole online load finds no trackers, no
    folders and no `onboardedAt` (`utils/onboarding.js#needsOnboarding`), or
    when replayed (Settings' Replay first run, Trackers' Show me ideas).
15. **You's rows beyond D16.** You adds rows D16 doesn't draw: Private spaces
    (where spaces work), Theme, Keyboard shortcuts (§10.8), Notifications,
    Support the app (where it is set up, or you support it), You were
    invited (while an invite waits), Invite friends and Sign out, then an
    All settings link. Pause check-ins and Show my streak come with the
    first check-in.
16. **Who can like and reply.** D16's "Who can like and reply · People you
    follow" keeps its words, with "For new trackers" under it: the default
    only reaches trackers made after it changes (owner, 2026-10-20;
    `docs/MODERATION.md` §2). While any tracker in your public repo uses
    something else, its sheet offers "Use it for all 10 trackers" (those in
    your public repo).
17. **Hide my rank.** D13's More names "hide my rank". It isn't offered: no
    record can hold it.
18. **"Start any day".** D12's "Start any day · 1.2k joined" needs a rolling
    window. The challenge lexicon requires `startDate` and `endDate`, so a
    challenge says when it starts or how long is left instead ("Starts in 2
    days", "13 days left").
19. **Folder order.** Folders keep the store's order among themselves and
    can't be reordered (that needs a lexicon field); the trackers inside one
    can be.
20. **Selected and current states** rest on fills under 3:1 (WCAG 1.4.11):
    Segmented's raised segment, and the current TabBar and Sidebar pill. The
    other cues are weight and a text colour change. Open for the owner (the
    P7.3 pass left it to them): add an ink ring, or accept it and record
    that here (`src/ui/README.md`, Known gaps).
21. **Boards and spaces.** A board can't hold a chart of a tracker in a
    space (the leak rule); boards inside a space are deferred. Add a chart
    lists such a tracker with where it is ("Crew km (private group)") and
    says "Crew km is in a private group. Charts of private trackers can’t
    go on a board yet." ("… is in your private space. …", "… is in a
    group. …" for an Open Social group; `utils/dashboard.js#chartRefusal`).
22. **Your data.** The download leaves out your replies, and its sheet says
    so.
23. **Leaving a group** you don't own isn't offered: the spaces alpha has
    no leave call. Join in a group this app made writes a membership record
    (`to.atpota.tracker.membership`), which the app never deletes; an Open
    Social group is joined and left on its own site.
24. **Signed-out public pages** (P6.19, §6). What they leave open:
    - A sign-in started from a public page that fails or is cancelled at the
      host comes back to the landing (`/?error=`), not to the page: the
      backend sends every error to its configured frontend URL, the bare
      origin, since on those paths it can't read the address the sign-in
      gave it (`backend/api/oauth/callback.js`). The visitor opens the link
      again.
    - The page the bar carries to `/sign-in` and `/create-account` is router
      state (`from`). A reload keeps it (the browser keeps history state),
      but the sign-in opened in a new tab or from a copied address has none
      and returns to `/`.
    - A device whose saved session the backend then refuses boots with the
      app's chrome around a loading screen (`hadSession()`) before the
      public page draws, as a flow's address does (item 5).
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
26. **Words by where a tracker is.** §7 has a group called a group. The
    lines that said "a space" for a tracker that may be in a group now say
    where it is (`utils/groups.js#spacePlace`, `#placesWords`), and New
    tracker names the place picked in its who step's lines and in the
    step's summary ("A private group"):
    - Sharing's hard stop: "It never posts to Bluesky, and it can’t be
      liked or replied to, so nothing here leaves the group." ("…your
      private space.", `screens/tracker/settings/SharingSection.jsx`);
    - who can like and reply and folders: "A tracker in a private group
      can’t be liked or replied to." (`settings/WhoFields.jsx#engagementSpaceReason`),
      "Folders are public records, so a tracker in your private space
      isn’t filed in one." (`#FolderChoice`);
    - check-ins: "Check-ins are public records, so a tracker in a group
      can’t be in one. Log it yourself from Trackers."
      (`utils/checkinSetup.js#spaceCheckinsWords`), and a check-in's setup
      row, "In your private space, so it can’t be added: anyone can look up
      a check-in" (`#notAskedWhy`);
    - Agent access, by where the trackers it leaves out are: "Your tracker
      in your private space isn’t in them, because what an agent logs is
      public." ("…in a private group…", "…in a group…"; several, "Your 3
      trackers in your private space and groups aren’t …",
      `utils/youSettings.js#agentSpaceWords` over
      `utils/agentInstructions.js#spaceTrackersLeftOut`);
    - Home's desktop ledger, read aloud: "Your trackers outside your private
      space, Monday to Sunday" ("… outside groups", "… outside your private
      space and groups", `utils/homeModel.js`);
    - Home's line over today's rows: "Crew km is in a private group." for a
      group this app made, "Cycling is in a group." for an Open Social group,
      "… are in groups." for several with an Open Social group among them,
      and "… are in your private space or a group." with your own space too
      ("… are in private groups." and "… or a private group." when every
      group is one this app made; `utils/homeModel.js#spaceSentence`);
    - why a record in a group can't be read: "It’s kept in a private group,
      and only its members can open it. This account isn’t one of them." for
      a group this app made, "It’s kept in a group, …" for an Open Social
      group (`utils/spacesView.js#remoteSpaceWhy`, given the group's kind by
      `RemoteTracker`, `OwnSpaceRecord`, a challenge's page and an entry's
      page, through `#unreadSpaceWords`, `#ownSpaceRecordState` and
      `#activityFailWords`);
    - the leak refusals, the composer's refusals, the photo line, the chart
      refusal and the like and reply gate, which name an Open Social group
      "a group" and your own space "your private space"
      (`state/trackerStore.js#privatePlace`, `utils/shareCompose.js`,
      `utils/journal.js#spacePhotosWords`, `utils/dashboard.js#chartRefusal`,
      `utils/friendsFeed.js#spaceEngageWords`, which a card and a thread
      both give the viewer, so your own entry's thread says "your private
      space" as its card does).
    "A private space" stays the name of Who can see it's third choice (§7),
    and the words for someone else's private space.
27. **An Open Social group opened to anyone** (D-29, a default waiting for
    the owner). The alpha lets a member write into a space opened to
    anyone, and Open Social's `writableBy`, not `readableBy`, decides who
    writes, so a tracker of yours already in such a group keeps taking
    your logs: it reads "Open to anyone" on its page, its row and a
    challenge's Counted with (`utils/spacesView.js#trackerVisibility`), and
    the log sheet says "{name}’s group is open to anyone, so anyone can read
    this entry and its note." with the not-encrypted sentence. The group is
    never a place for anything new: Who can see it and Start something
    together don't offer it (`spaceStore#writableGroups` keeps a group
    host's group only while it is private). Behind every screen the store
    refuses a new tracker in a group host's group `writableGroups` doesn't
    offer (`trackerStore#createTracker`, so also `copyTracker` and
    `joinChallengeByClone`), with a toast naming the first reason that
    holds (`utils/groups.js#newTrackerGroupCode` and `#newTrackerGroupWords`,
    over `spaceStore#groupOfferWhy`):
    - open to anyone: "This group is open to anyone, so a new tracker
      can’t go in it.";
    - without [App name]: "This group hasn’t added [App name] yet, so a new
      tracker can’t go in it.";
    - groups don't work here: "Your sign-in doesn’t cover groups yet, so a
      new tracker can’t go in this one. Sign out and back in to use them."
      (a sign-in that doesn't cover spaces yet), "Couldn’t check whether
      groups work here, so a new tracker can’t go in this one." (the check
      had no answer) or "Groups aren’t available here yet, so a new tracker
      can’t go in this one.";
    - a sign-in that doesn't cover Open Social groups: "Your sign-in doesn’t
      cover groups on other servers, so a new tracker can’t go in this
      one." (no "Sign out and back in": a new sign-in helps only once the
      server asks for that grant);
    - not known yet to be private: "This group hasn’t loaded, so a new
      tracker can’t go in it."

    Join leaves out "A new tracker for this" there and prints the same line
    (§6, Groups and challenges, `spacesView#joinCopyLockOf`). More's
    Duplicate stays in reach but makes no copy, since a copy stays in the
    repo it came from, and says the same reason in a copy's words: "Its
    group is open to anyone, so a copy can’t go in it.", "Its group hasn’t
    added [App name] yet, so a copy can’t go in it.", "Its group hasn’t
    loaded, so a copy can’t go in it.", or "… so a copy can’t go in its
    group." for the other reasons (`settings/MoreSection.jsx#duplicateLockOf`
    over `utils/spacesView.js#copyLockOf`). The preview harness fails a run
    that makes a new tracker or challenge in such a group, not one that
    logs to a tracker already there (`scripts/preview/spaces.mjs#checkSpaceWrite`).
