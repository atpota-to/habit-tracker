# UX audit and a proposed way forward (September 2026)

**Status: proposal.** Nothing in this document is built. It records what the
app looks like on a phone today, why it feels overwhelming, and a concrete
plan to fix that. Companion files: `docs/ux-mockups.html`, low-fidelity mockups
of the proposed screens drawn with the current Grain tokens, and
`docs/ux-directions.html`, five design directions that each change what the
home screen is and how you log (a conversation, a month grid, a card deck, a
companion creature, a fridge door you arrange), all emoji-first, with an
earlier round of five skins kept as an appendix.

How this was done: the real app was run through the screenshot harness
(`dev/`) at 390×844 with the seeded ten-tracker account, in day and night
paper, with the browser clock pinned to the seed's anchor day (that pin is
now part of `dev/shoot.mjs`; without it every strip renders empty because the
seed data is dated). Page heights, scroll depths and control counts were
measured in the DOM. What this is not: a real-device test (no iOS keyboard,
safe areas, haptics or gesture conflicts were observed) and not user research.
Where a finding is an inference rather than a measurement, it says so.

---

## 1. The short version

- **The overwhelm is structural, not cosmetic.** Every screen presents the
  whole feature surface at equal weight, and the create flow asks every
  question up front. A third visual rebrand on the same structure would not
  fix it; the last two passes (Observatory to Grain in July, then ninety
  "audited refinements" in August) polished a structure that is the problem.
- **Grain rule 5 has been read as "show everything, everywhere".** The rule
  ("density is a record, not a permission level") was written against gating
  features by level. It says nothing against asking fewer questions per screen.
  Reinterpret it: everything stays reachable from the first second, but
  creation asks only what it needs and the rest lives on the tracker's own
  page.
- **The create flow is already a three-step wizard; it is in the wrong
  container and organised around the wrong axis.** Step 2 asks people to pick
  a *gesture* ("Drag along", "Comb across", "Hold to run") and buries "Yes /
  No", the most common habit shape, under "More ways to log". Step 3 is
  everything else, flat: for a yes/no habit it is 3.1 screens of scrolling
  inside a sheet, fifteen labelled fields including auto-tracking and social
  engagement permissions. Making it full-screen is right, and not enough on
  its own.
- **Almost everything is a bottom sheet** (27 sheet types are mounted in the
  shell). Create, tracker detail, tracker settings and quick log all live in
  a 60 to 88 dvh panel with the board visible behind it. On a phone those are
  screens, not sheets.
- **Chrome is two rows and five tabs**, three of which lead to "not switched
  on yet" copy until the AppView consumer is deployed. The theme toggle and a
  sync clock sit on the primary chrome of every screen.
- **Home does two jobs, twice**: every tracker is rendered once as a control
  ("Needs you") and again as a 28-cell band, and the Quick Log sheet repeats
  the first list a third time.
- **Recommendation:** keep the data model, the store, the tokens and the
  primitive library. Change the information architecture (Today · Trackers ·
  Insights · You), make create, detail and settings full-screen routes, rebuild
  create as a four-step intent-first wizard reusing the onboarding shell, cut
  the dock to one row, and amend the visual contract in five specific places
  (glyphs on the board, sentence-case labels at a legible size, 7-day strips
  on lists, one tinted surface, a small radius). Ship it as seven small PRs,
  each verified with before/after harness shots.

---

## 2. What was measured

Viewport 390×844, day paper, seeded account (10 active trackers, 1 archived,
2 folders). "Screens" = height ÷ 844.

| Surface | Measured | Reading |
| --- | --- | --- |
| Home, 10 trackers | 1,989 px tall (2.4 screens); 19 controls; every tracker rendered twice; a 28-cell strip per tracker | Two lists for one job; the board is a wall of 280 cells |
| Create step 3, "Yes / No" | 1,810 px of scroll inside a 586 px sheet body (3.1 screens); 15 labelled sections; 6 inputs; 14 buttons | The simplest tracker asks twelve questions |
| Create step 3, "Drag along" (measurement) | 1,740 px (3.0 screens); 14 sections | |
| Create step 3, "Game" | 2,467 px (4.2 screens); 26 buttons | |
| Create step 2 | 11 radio rows; six live mechanic demos, then "More ways to log" holding Yes / No, Choice, Text log, Game, Project | The common case is below the fold |
| Settings | 3,838 px (4.5 screens); 13 sections; 39 controls | Support, referrals, agent access, moderation, tab order, sharing and appearance on one page |
| Profile | 3,218 px (3.8 screens); 40 controls | Counts, level, "your year" and the entire activity timeline inline |
| Dock | Two rows, 100 px plus safe area (about 12% of the viewport) | Bell, theme toggle, settings and a sync clock on every screen |
| Tabs | Stats · Arena · Feed · You · Home, plus Settings and Leaderboard by link; Feed, Arena and Leaderboard are dark until the consumer deploys | Three of five tabs open an empty room |
| Tab words | `--fs-tiny` (0.72 rem, about 11.5 px), 0.58 rem under 360 px; section labels `--fs-label` 0.61 rem (about 9.8 px) uppercase | Below the 11 pt floor Apple recommends; "Arena" is an invented word |
| Sheets mounted in `Layout` | 27 types | Create, detail, history, quick log, composers, moderation, all as panels over the page |
| Feature surface | 171 components, 21 lexicons, 6 substrates, 10 input methods, 5 goal types × aggregation × cadence × basis | The surface of a mature product, in a prototype |

Regenerate the shots: `npx vite --config dev/vite.harness.mjs` then
`node dev/shoot.mjs /tmp/shots --mode=light`.

---

## 3. Findings

### 3.1 The overwhelm is structural

`CreateInputConfig.jsx` says it in its own header: "Every remaining option,
flat, on one screen: columns, rollups, goal, cadence, folder, icon,
visibility, engagement, auto-tracking. All optional, all skippable, nothing
nested and nothing behind an 'Advanced' gate (grain rule 5)". That is the
design intent, faithfully executed, and it is what makes a person who wants
"did I floss" scroll past PDS collection auto-tracking and "Who can like &
comment".

Rule 5 was a reaction to the leveling system: nothing should unlock with
usage. That is still right. But "reachable from the first second" and
"visible on every screen" are different promises, and the app has been
keeping the second. Progressive disclosure by *task* (ask at creation only
what creation needs; put the rest on the tracker's page, unhidden) keeps the
first promise and drops the second.

### 3.2 The creation flow

What exists is close to what you asked for: a three-step wizard (Name it ·
How you'll log it · Anything else) with a step counter, back/next in a sticky
footer, live name-based suggestions ("Reading time" suggests Timer), and a
paste-a-spec power feature. The problems:

1. **Container.** It is a bottom sheet at 60 to 88 dvh with the board behind
   it, a latched height, and the keyboard eating the footer. Step 3 is a
   scroll region inside a scroll region.
2. **Axis.** Step 2 asks people to choose how their thumb will move before
   they have said what they want. The six live demos are charming, and they
   are the app's vocabulary, not the user's. "Yes / No" is the first thing
   most people want from a habit app and it is the seventh row, under a
   second heading.
3. **Depth.** Step 3 is three to four screens of everything. Visibility and
   engagement are account-level decisions asked per tracker; folder, icon,
   description, presets, auto-track and rollups are all fine to set later.
4. **Entry points.** The dock's "+" opens Quick Log, not "new"; "New tracker"
   is a dashed chip at the bottom of that sheet and a small "+ New" beside the
   "All trackers" label. Universal convention says "+" means add.

### 3.3 Everything is a sheet

`Layout.jsx` mounts 27 sheet types. Tracker detail is a sheet with two
screens inside it (data, then settings behind the gear), a "focus mode"
expand button to make it full-screen, and its own internal scroller. The
router already knows how to render records as pages (`/profile/:did/:nsid/
:rkey` is a page on cold load and desktop; `classifyLocation` decides). The
mobile default is simply set the other way.

A sheet is right for a quick action that returns you to where you were:
logging a value, picking a folder, confirming a delete, previewing a share.
Create, detail, settings, profile and notifications are destinations.

### 3.4 Chrome

The dock is a 44 px util shelf (bell · theme · settings · sync status with a
clock) over a 56 px tab row (five words plus the action cell). One hundred
pixels of every screen, and the two most-used things on it (theme, sync
clock) are the least-needed. The tab words are uppercase at 11.5 px, 9.3 px
on a small phone, and "Stats · Arena · Feed · You · Home" asks the reader to
learn a private vocabulary ("Arena" for challenges).

Three tabs (Feed, Arena, the Leaderboard link) show "not switched on yet"
copy today because the AppView consumer is not deployed. Shipping tabs to
empty rooms is a bigger overwhelm than any single screen: it tells a new user
the app is mostly not for them yet.

### 3.5 Home does two jobs, twice

The home page is the Today surface (the "Needs you" mechanic rows) *and* the
library (the 28-cell bands), and the Quick Log sheet is the Today surface
again ("mirrors Quick Log's partition exactly", per the code). Ten trackers
produce 2.4 screens. The bands are name-only: the emoji glyph that gives a
tracker its identity appears in the detail header and the feed, but not on
the board where it would do the most work.

### 3.6 Visual identity

Grain is a coherent, disciplined system, and that is an asset: tokens in one
file, a 28 px unit, one accent, a closed class vocabulary, a shared pointer
engine. A re-skin is cheap because of it. What reads as cold and dense on a
phone, from the shots:

- Day paper is low contrast: `#DEDCD6` paper with `#C5C3BC` hairlines and
  `#5D5F5B` labels, so structure and secondary text sit close to the ground.
- The dominant texture is uppercase micro caps (0.61 rem, 0.16 em tracking)
  used for every section title, tab word and meta line.
- 28 cells per tracker, ten trackers, is 280 little boxes on the home screen.
- Radius 0 and hairlines everywhere, with no glyph or colour on the board,
  reads as a spreadsheet or an instrument panel rather than a personal thing.
- The "one dim sentence" grammar ("7 of 10 kept.") is good copy but the head
  is small next to the 44 px tool cluster beside it.

Taste is yours to call. What the measurements support is that the density
problems above would remain under any skin, so fix them first, and then
decide between amending Grain (recommended, section 4.8) and a third identity.

### 3.7 Settings and Profile are dumping grounds

Settings is one 4.5-screen page holding appearance, reach, haptics, tab
order, Bluesky sharing, moderation defaults, blocked accounts, agent access
(a copy/download of `SKILL.md`), supporter subscriptions, referrals, version,
export. Profile is 3.8 screens because the whole activity timeline is inline
under the level card. Both are fine as *destinations* with sub-pages; as
single pages they are the settings-screen equivalent of create step 3.

### 3.8 The gesture mechanics

Scrub, comb, tap-tempo, hold-to-run and margin-jot are the app's signature
and they are well built (one engine, a 4 px intent threshold, `pan-y`, typed
fallbacks per grain §D.3). Two cautions, both inferences rather than
measurements: five different gestures on one Today list, each announced only
by a verb ("Drag to log", "Rate", "Tap to count", "Hold to start"), is a lot
of novel mechanics to discover at once; and the code comments record real
conflicts between a drag on a row and a page scroll or a pull-to-refresh.
Keep them, but make the tap-to-type fallback visibly a button on every row so
a person who does not want to drag never has to.

### 3.9 What is working (keep all of it)

- The two-axis data model (substrate · input method · optional goal). The
  wizard should say it in plain words, not replace it.
- The offline-first store, outbox, PWA shell and singleton sync. Invisible and
  right.
- `public/theme.css`, the unit system, `components/grain/*` and `useScrub`.
- The onboarding wizard shell (`Step 2 of 4 · Skip`, title, lede, body,
  sticky footer with Back and Continue). It is the full-screen step pattern
  the create flow should reuse.
- "Sounds like" (name-driven suggestions) and paste-a-spec. Both belong in
  the new wizard; the second not on step 1.
- The 70 onboarding presets across 15 personas. They are a template gallery
  waiting for a front door.
- The screenshot harness. It should be the review loop for every PR below.

---

## 4. The proposal

### 4.1 Amend rule 5

Replace the current wording of the fifth rule in `docs/grain.md` with:

> **Density is a record, not a permission level.** Nothing is gated or
> unlocked by usage. Every configuration option is reachable from the first
> second, on the tracker's own page. Creation asks only what it needs to make
> a usable tracker; a screen never asks a question that has a good default.

### 4.2 Information architecture

Four tabs now, a fifth when the consumer is live:

| Tab | Job | Today's equivalent |
| --- | --- | --- |
| **Today** | Log. Only trackers wanting something today, each row its control; kept items sink below a divider with their reading and time. Head: weekday, the one sentence, the 7-day strip. | Home "Needs you" + the Quick Log sheet, merged. Quick Log's layout editor becomes "Arrange Today". |
| **Trackers** | Browse and manage. One 56 px row per tracker: glyph · name · today's reading · 7-day mini strip. Search, folders and substrate filter from the head. "New tracker" is the head action and the empty state. | Home "All trackers" bands. The 28-day core sample moves to the tracker page. |
| **Insights** | Reports and charts, as now. | Insights |
| **You** | Profile, level, notifications, Settings entry. | Profile + the dock's bell and gear. |
| Community (later) | Feed · Challenges · Leaderboard, behind a build flag until `sql` through 022 is applied and the consumer runs. | Feed, Arena, Leaderboard |

Leaner variant if you prefer three tabs: fold Insights into Trackers as a
"Charts" segment. Four is the recommendation; Insights works offline today and
is the one social-independent feature beyond logging.

### 4.3 Chrome: one row

- One bottom bar, 56 px plus safe area: four tabs with icon and whole word at
  12 px or larger, and the ink "+" cell.
- **"+" means New tracker.** Logging lives on Today's rows and on the tracker
  page; a separate Quick Log sheet is retired.
- Bell moves to the You tab (badge on the tab, list at the top of the page).
  Theme toggle lives in Settings only. Sync status shows as a thin strip at
  the top of the page only while offline or syncing; there is no permanent
  clock.
- `preferences.navOrder`, handedness mirroring and `[data-hand]` are kept;
  they simply order four tabs instead of five.

### 4.4 The create wizard

A full-screen route (`/trackers/new` already exists) rendered with the
onboarding shell: `Step n of 4 · Cancel` line, a title that is the question,
one dim lede, the body, and a sticky footer holding Back and one primary
action that always says what it does ("Continue", "Create") and, when
disabled, why ("Add two choices to continue"). The footer lifts with the
keyboard using the `--kb` inset the sheet already computes (extract it into a
hook). Each step starts scrolled to the top and fits one screen for the
common case.

**Step 1 · What do you want to track?**
A name field with focus, placeholder "Water, Workouts, Reading time…". Under
it, "Sounds like" (the existing keyword rules) phrased as intents. Under that,
**Start from a template**: a searchable gallery of the onboarding presets
grouped by persona (Health, Athlete, Writer, Gardener…). Choosing a template
fills every step and jumps to step 4. Pasting spec text into the name field
is detected (`substrate:` present) and handled by `parseSpec`, so paste-a-spec
survives without a control of its own.

**Step 2 · How will you record it?**
Eight rows first, phrased as questions, each with a one-line example and a
small static preview of the row it will become. Picking one may reveal one
follow-up on the same screen, only where the record needs it before the first
entry:

| Row | Substrate · input | Follow-up on this screen | Defaults |
| --- | --- | --- | --- |
| Did I do it? (yes or no each day) | number · toggle | none | scale 0, goal "Every day" preselected in step 3 |
| How many? (tap to count) | number · counter | none | step 1, scale 0 |
| How much? (a number with a unit) | number · value | unit (text, optional) | scale 2; `formatReading` already trims trailing zeros, `formatStored` needs the same |
| How did it go? (a rating) | number · rating | 1 to 5 / 1 to 10 chips | 1 to 5, no labels |
| How long? (a start/stop timer) | time · clock | none | categories empty (add on the page) |
| What happened? (a note or journal entry) | list · note | none | composer with title and photos is a setting on the page |
| Which one? (pick from a list you define) | list · choice | the choices (at least two) | |
| Several things at once (a form with fields) | dataset · form | the fields (at least one; the existing builder, mini) | rollups on the page |
| More: A score (games and matches) | game · scorecard | template chips (darts, golf, 2-player…) | |
| More: A project (milestones to tick off) | project | first milestones (optional) | no goal step |

The rating range, `scale` and `inputMethod` lock once entries exist, which is
exactly why they are the only configuration asked here.

**Step 3 · Do you have a target?**
"Just keep a record" is the default and the first row. Then three or four
sentence-shaped goals that fit the choice from step 2, each a row whose number
is editable in place: "Every day", "3 days a week", "Reach 2,000 ml a day",
"Stay under 5 a day", "Reach 100 in total", "Average at least 7". A quiet
"More goal options" row opens the full `GoalPicker` (range, mean, weekly
cadences, dataset field/rollup basis). Nothing is removed; the matrix is no
longer the first thing shown.

**Step 4 · Ready**
One card: glyph (suggested from the name, tap to change), name, "Logged as:
a number with a unit (ml)", "Target: reach 2,000 ml a day". Under it, one dim
line: "Unlisted, like all your trackers. Change this and everything else on
the tracker's page." Primary action: **Create**. On success, open the new
tracker's page with a "Log your first entry" hint.

Deferred to the tracker's settings page, with defaults: description, folder,
visibility (account default), engagement (account default), auto-track,
Bluesky sharing, quick-log presets, rating labels, counter step, categories,
choice vocabulary edits, rollups, milestones editing, target date.

Implementation: a new `CreateTrackerWizard.jsx` that owns `step` and `draft`
and reuses `buildFields`, `parseSpec`, `withDefaultGoal`, the config editors
and `GoalPicker` unchanged. `CreateTrackerSheet.jsx` is deleted once the
wizard has parity (the challenge wizard imports `buildFields`; keep the
export). `openCreate()` navigates instead of opening a sheet.

### 4.5 The tracker page

A route, not a sheet. Top bar: back · glyph and name · gear. Then, in order:
today's control (the substrate's mechanic, full width, with the typed
fallback visibly a button), the 28-day core sample, the goal reading, the
trend with the dashed goal line and the 7d/30d/1y picker, stat rows, history.
Composers (list, dataset, time entry, scorecard) stay as sheets opened from
the page's footer, exactly as now.

The gear opens **Tracker settings**, its own route: the full spec at the top
(copyable), then rows grouped as About (name, description, icon), Logging
(unit, presets, step, rating labels, categories, choices, fields, rollups,
with the locked ones marked), Target (the goal editor), Auto-track, Sharing,
Visibility and engagement, Folder, and finally Archive · Export · Delete.
This is today's settings screen from `TrackerDetailSheet`, moved, not
rewritten.

### 4.6 Today and Trackers

Today keeps the mechanic rows and the day head. Kept rows show the reading
and the time in the quiet voice below a divider, as Quick Log does now.
Connected trackers appear only when they have something to say (a running
import). The "recording now" banner for a running clock stays.

Trackers is a plain list. Row: 40 px glyph box (emoji, or the substrate
icon), name in bold, today's reading right, and a 7-cell strip under the name
at 8 px cells. Long-press or swipe for archive; tap for the page. Folders and
search as today, from the head.

### 4.7 You and Settings

You: header (avatar, name, handle, Edit), level row, then rows to
Notifications, Achievements, Settings, and the user's public activity as a
link ("See your activity"), not inline.

Settings becomes an index of sub-pages: Appearance (paper, accent, reach,
haptics, tab order), Sharing (Bluesky auto-post, referral link), Safety
(engagement default, blocked accounts), Support the app, Data (export,
download my data, agent access), About. Each sub-page is one screen.

### 4.8 Aesthetic: keep the bones, amend five things

Recommended over a third identity, because the tokens make it a small change
and because the density fixes above do most of the work:

1. **Glyphs on lists.** The tracker's emoji (or substrate icon) in a hairline
   box on every Today and Trackers row. It is the one piece of colour the user
   chose.
2. **Labels people can read.** Section titles in sentence case at 13 to 14 px,
   600 weight, ink. Uppercase micro caps stay for tiny meta only (timestamps,
   units in a chart), never for a heading or a tab.
3. **Seven cells on lists, twenty-eight on the page.** The board stops being a
   wall.
4. **One tinted surface.** A `--pa2` token (day: paper with 4% ink; night:
   paper with 6% ink) allowed at rest for the today control and for grouped
   rows on settings pages. Still no shadows, gradients or blur.
5. **A small radius.** 6 px on controls, chips, inputs and the glyph box; rows
   and hairlines stay square. This is the one change that moves Grain away
   from "instrument" toward "personal", and it is reversible in one token.

Keep: one accent on derived and live values only, hairlines for structure,
one type family, tabular numerals, the day and night paper values.

If after seeing the mockups you still want a new identity, do it after phases
1 to 5 below, as a token and partial re-skin; the JSX will not need to change
again.

### 4.9 Social surfaces

Put Feed, Challenges, Leaderboard, Discover, the challenge create wizard and
the notification kinds they produce behind one build flag until the consumer
is deployed. The writes (follow, like, comment, challenge records) can stay
in code; the tabs and entry points should not ship to empty rooms. When the
flag flips, Community becomes the fifth tab.

---

## 5. Sequencing

Seven PRs, each small enough to review in one sitting, each with harness
shots before and after in the PR description. Order matters: chrome and IA
first so every later screen lands in its final frame.

| # | PR | Touches | Removes |
| --- | --- | --- | --- |
| 0 | Harness clock pin (this branch) and the social build flag | `dev/`, `Layout.jsx`, `AppRoutes.jsx`, `navConfig.js` | Three tabs from the default build |
| 1 | One-row dock; bell to You; theme to Settings; status strip only when degraded | `Dock.jsx`, `Layout.jsx`, `50-chrome.css`, `theme.css` (`--dock-h`) | The util shelf |
| 2 | Split Home into Today and Trackers; "+" opens create; Quick Log folded into Today | `TrackersView.jsx` → `TodayView.jsx` + `TrackersView.jsx`, `TrackerCard.jsx`, `uiStore.js`, `sheetRoutes.js` | `QuickLogSheet.jsx`, `QuickLogEditor.jsx` (its layout logic moves to Today) |
| 3 | The create wizard as a full-screen route | new `CreateTrackerWizard.jsx` + `create/` step components; reuse `buildFields`, `parseSpec`, `GoalPicker`, config editors; extract `useKeyboardInset` from `grain/Sheet.jsx` | `CreateTrackerSheet.jsx`, `CreatePresetGrid.jsx` |
| 4 | Tracker page and tracker settings page as routes | `TrackerDetailSheet.jsx` split into `TrackerPage.jsx` and `TrackerSettingsPage.jsx`; `classifyLocation` default to page on mobile for tracker records | The two-screens-in-one-sheet and focus mode |
| 5 | You tab and Settings sub-pages | `ProfileView.jsx`, `SettingsView.jsx` → index + six pages | Nothing; everything moves |
| 6 | Grain amendments | `docs/grain.md` (rule 5, §A.1 `--pa2`, §A.3 label sizes, §G radius line), `theme.css`, `03-type.css`, `10-controls.css`, `30-charts.css` | The 0.61 rem heading use |

Each PR should also delete what it replaces in the same change. The codebase
has kept old paths alive through two redesigns (`Sheet.jsx` wrapping
`grain/Sheet.jsx`, `clockStore.js` as a shim, `data-ui-style` with no CSS);
this is the moment to stop.

---

## 6. Success criteria

Measurable with the harness before merge:

- A yes/no habit is created in four screens and at most six taps after typing
  its name. A template tracker is created in two screens.
- No create step scrolls more than 1.5 viewports at 390×844; the footer is
  visible with the keyboard open.
- Today fits in 1.5 screens for ten trackers; Trackers rows are 56 px.
- Chrome is 56 px plus safe area; every tab label is at least 12 px; no
  uppercase text below 11 px anywhere.
- Zero tabs or head actions that lead to "coming online" copy in the default
  build.
- Settings index and each sub-page fit in two screens.
- Every setting that exists today is still reachable, and the harness's
  `sheet-spec` shot still shows the full spec.

---

## 7. Decisions needed

1. **Quick Log:** fold into Today (recommended) or keep as a sheet reachable
   from every tab? The tap count is the same either way; the difference is one
   fewer surface to maintain.
2. **Aesthetic:** amend Grain as in 4.8 (recommended), or commission a third
   identity after the IA work? The mockups show the amended direction so you
   can react to something concrete.
3. **Social before the consumer:** ship the flag (recommended) or keep the
   tabs with "coming online" copy?
4. **Games and projects:** on the wizard's main list or under "More"? The
   proposal puts them under "More"; if games are a headline feature for you,
   promote them.
5. **Three or four tabs.**

---

## 8. Method and limits

- Harness only: stubbed auth, `navigator.onLine` forced false, one seeded
  account. Real-device behaviour (iOS keyboard, safe areas, PWA standalone
  mode, haptics, drag versus scroll) was not observed and could change the
  ranking of 3.8.
- Measurements are from one viewport (390×844). The 320 px and desktop rail
  paths were not measured.
- No usage data or user interviews exist in the repo; the findings are
  heuristic and should be checked against five real people once phase 3 is
  built.
- Costs in section 5 are relative sizes, not estimates.

---

## Appendix A · Step 2 catalogue

For implementation, the wizard's step-2 rows map onto `PRESET_CATALOG` ids so
`applyPreset` and `buildFields` are unchanged:

| Row label | preset id | Note |
| --- | --- | --- |
| Did I do it? | `yesno` | polarity chip (build / break) can stay on this row |
| How many? | `counter` | |
| How much? | `measurement` | default `scale: 2` |
| How did it go? | `rating` | range chips write `config.rating` |
| How long? | `stopwatch` | |
| What happened? | new `note` (as `CreatePresetGrid.NOTE_PRESET`) | `textlog` (composer) becomes a page setting: "Long entries with title and photos" |
| Which one? | `choice` | vocabulary editor inline |
| Several things at once | `multifield` | field builder inline |
| A score | `game` | template chips from `GameInputConfig` |
| A project | `project` | skips step 3 |

## Appendix B · Harness

```sh
npm install
npm install --no-save playwright            # 1.45 or later for page.clock
npx vite --config dev/vite.harness.mjs      # http://127.0.0.1:5310
node dev/shoot.mjs /tmp/shots --mode=light  # every screen, clock pinned to the seed
```
