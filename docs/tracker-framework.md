# Tracker framework: types, input methods & goals

Status (2026-10-20): **built**. This document is the design rationale for the
recut of how trackers are modeled and created; the implementation contract is
`docs/tracker-framework-build-spec.md`. It superseded the old five-"kind" model
(`habit` · `target` · `average` · `project` · `logbook`). There was no real
user data (test accounts only), so the recut was a clean cut-over rather than
a migration. Since it was written:

- the substrate it calls Structured is `dataset` (`to.atpota.tracker.dataset`);
- Time (the addendum in §3) and a sixth substrate, Game
  (`to.atpota.tracker.game`, input method scorecard), joined
  (`src/constants/kinds.js#SUBSTRATE_ORDER`);
- Number has no Timer input any more (its input methods are toggle, counter,
  value and rating), so Time is the app's only timer, and the Number Timer in
  §3, §5, §7 and §8 is history;
- the running clock is not device-local: it is a PDS singleton,
  `to.atpota.tracker.timer` (rkey `self`), so a clock started on one device
  can be stopped on another.
- a form may be a workout (D-28, P8.5; being built): a `dataset` with
  `entryMode: "workout"` and a `sport` (run, ride, swim, walk, hike, row),
  its columns the known workout fields with fixed keys (distance, moving,
  elevation, hr, hrMax, cadence, calories), a mode of Structured as Cricket
  is a mode of Game, never a substrate of its own. The "workout" examples
  below predate it (a Choice of run, bike, swim or rest; a form of
  exercise, sets, reps and weight): both are still made that way
  (`docs/tracker-framework-build-spec.md` §10).

---

## 1. The problem

Today a tracker's "kind" answers two unrelated questions at once, and that's the
source of the confusion:

- **What does an entry look like?** (the data shape)
- **What are you trying to achieve?** (the goal)

`target` and `average` are the proof. Their lexicons are ~90% identical — same
`unit`, `scale`, `presets`, `entry` config, `connection` — and both just capture
**a number per period**. The only real difference is the *objective*: `target`
says "reach X by a date," `average` says "hold the mean near X." Those aren't two
data shapes; they're two goals over the same data shape.

Meanwhile `habit` is also just a number per period (a count of completions,
1/0 for yes/no), and `logbook` is text. So the five kinds are really **two or
three data shapes wearing five hats**, and there's no way to make an "open"
tracker (capture without any goal) because every kind bakes a goal in.

## 2. The core idea: two independent axes

Split the two questions into two axes. A tracker is **a substrate + an optional
goal**, and the substrate is recorded through an **input method**.

```
            ┌─────────────────────────────────────────────┐
            │  TRACKER = substrate  ·  input method  ·  goal │
            └─────────────────────────────────────────────┘
                     what it       how you        what you're
                     stores        record it      aiming for
                                                   (optional)
```

- **Substrate** — what a single entry fundamentally *is*. Four of them.
- **Input method** — how you enter that value (a toggle, a counter, a keypad, a
  slider, a timer, a text composer…). Purely a UX affordance over the substrate.
- **Goal** — an *optional* objective layered on top. "None" is a first-class,
  default choice, so open trackers exist on every substrate for free.

This is the whole reframe. Everything below is detail.

## 3. Axis 1 — Substrates

Four substrates cover everything the app tracks. (A fifth, **Time**, was added
after the recut shipped — see the addendum below Structured.)

### Number
A scaled number per period (`utils/scale.js` — ATProto has no float). This one
substrate absorbs **habit + target + average**, because yes/no, tally, and
measurement are all just numbers entered differently. The difference lives in the
**input method**:

| Input method | Stores | Example | Was |
|---|---|---|---|
| **Toggle** | 1 / 0 | did I floss? | good `habit` |
| **Counter** | non-negative integer, tap ± | cups of coffee | (new "clicker") |
| **Value** | scaled decimal + unit | weight, km | `target` / `average` |
| **Rating** | bounded int, slider / emoji faces | mood 1–5, pain | (new) |
| **Timer** | duration, live start–stop or picker | meditation minutes | (new) |

> **Count vs Measure are not separate types.** A counter is just Number with
> `scale: 0`, sum aggregation, and a stepper input. Presenting them as one
> substrate with two input methods is the single biggest simplification here.

### List
Timestamped text entries about one subject — a journal, a maintenance log, or a
growing collection. Reuses the existing `entry` lexicon with a **TID rkey** (many
per day, time-sortable). Absorbs **logbook**, and also covers the "list of things"
case (words learned, books read, birds spotted): a collection is just a List whose
headline metric is *count of items*.

Input methods:

| Input method | Example |
|---|---|
| **Quick note** | one-line inline write box |
| **Composer** | title + body + up to 4 images (today the log sheet's journal form, `src/screens/log/JournalBody.jsx`) |
| **Choice** | pick from a fixed vocabulary (see below) |

**Choice as a List mode, not a fourth substrate.** Logging *which* category
(workout = run/bike/swim/rest) is "List with a fixed vocabulary": the entry stores
the chosen label instead of free text. It earns special treatment only in
*analytics* — its native view is a **distribution** ("42% run, 30% rest"), which no
other substrate produces — not in storage. Ordered scales (mood faces) are **not**
Choice; they're the **Rating** input on Number, because they map to numbers you can
average. Only unordered/nominal categories are Choice, and they ride List.

### Structured
A **typed, multi-field entry** — each entry is a row with several defined columns
rather than a single value. A workout (`exercise` · `sets` · `reps` · `weight`), a
meal (`item` · `calories`), a mood log (`feeling` · `energy` · `note`). The tracker
record defines the **schema** (an ordered list of fields, each with its own type —
number/text/choice/rating/duration/toggle — plus unit/scale/vocabulary); each entry
stores a value per field.

Structured shares **List's plumbing** — many entries per day, **TID rkey**, a
sheet-based composer — but the composer is a **form** (one control per field) and
the analytics are per-field. It differs from List only in that an entry is
structured data instead of a text note; it differs from Number in that it's *many*
numbers with labels. Native views: a table/timeline of rows + a chart per numeric
field, and **computed rollups** (e.g. `volume = reps × weight`) that a goal can
target.

Input methods: **Form** (the multi-field sheet). Individual fields reuse the Number
and List input methods internally (a field can be a counter, a value, a rating, a
choice, a toggle, or text).

### Project
A bounded checklist of milestones with completion state. Genuinely different — it's
not a time series, so **the project itself takes no Axis-2 goal** (its objective is
intrinsic: finish the milestones, optional target date). What's new: a milestone can
be **linked to another tracker** (see below), so Project becomes a *composition
layer* over the other substrates.

**Linked-tracker milestones.** A milestone is normally a manual checklist item you
tick off. Optionally, a milestone can instead **backlink another tracker's AT-URI**
(a Number/List/Structured tracker that carries a goal). That milestone's done-state
is then **derived live from whether the linked tracker's goal is currently met** —
it auto-completes when you hit the goal, with no manual tick. A single project can
freely mix manual milestones and linked ones:

```
  ▢  Book the venue                     (manual)
  ▣  Run 100 miles          ← linked → Number goal met, auto-checked
  ▢  Read 12 books          ← linked → List/count goal, 7/12 in progress
  ▢  Sign the contract                  (manual)
```

So you can build a project that is part task list, part goal dashboard, and it
completes itself as the underlying trackers hit their targets. Linking requires the
target tracker to **have a goal** (that goal *is* the completion signal); linking an
open tracker isn't offered. Completion is **derived, never stored** for linked
milestones (mirroring the leveling "derive, never store" principle) — only manual
milestones persist a `done` flag — so it can't drift and recomputes identically
on any device / offline.

### Time (addendum — added after the recut)
`to.atpota.tracker.time`: **start/stop-clock sessions** bucketed into per-tracker
preset **categories** — Toggl-style time tracking. This is genuinely a fifth data
shape, not an input method: a session is a *timestamped interval* (many per day,
TID rkey) whose entry carries `value` = duration in whole seconds (scale 0, a real
value that sums cleanly), the category in `choice`, and `startedAt`/`endedAt` for
timeline rendering. Number + Timer still exists and still fits "one duration per
day" (meditation minutes); Time is for *sessions* — several intervals a day, each
categorized, visualized on a 24h timeline and a per-category distribution. One
input method (**clock**); the running clock is device-local state (never a PDS
record until stopped); goals evaluate on summed seconds per local day
(streak / reach sum|mean / limit — no range).

### Why not more substrates
Everything else people ask for reduces to one of these plus an input method:

- **One duration per day** → Number + Timer input. **Sessions with categories +
  a timeline** → the Time substrate (see addendum — the one case that outgrew
  this table).
- **Rating / scale** (mood, energy, pain) → Number + Rating input.
- **Photos** (plant growth, progress pics) → List + Composer (text optional).
- **Category / pick-one** → List + Choice mode.
- **Workout / meal / any multi-column log** → Structured.
- **Location / GPS, maps** → deferred (needs device APIs; out of scope for v1).

## 4. Axis 2 — Goals

A goal is an **optional embedded object on the tracker record**, editable at any
time (so you can add a goal to a tracker you've been keeping open, without
recreating it — impossible today). "None" is the default.

| Goal | Means | Parameters |
|---|---|---|
| **None** | just capture (open tracker) | — |
| **Streak / cadence** | do it on schedule | frequency (daily, N×/week), optional target **rate** (e.g. "hit 80% of days" — forgiving streaks) |
| **Reach a number** | hit a value | aggregation (`latest` / `sum` / `mean`), direction (up/down), optional **deadline** |
| **Range** | keep a value between two bounds | min, max |
| **Limit** | stay at or under a cap | cap, period ("≤2 coffees/day") |

> **Target, Total, and Average are one goal.** "Reach a number" with
> `aggregation: latest` = today's target; `sum` = a cumulative total (the "100
> artists" pattern); `mean` = today's average. They're presented as three friendly
> presets in the picker but are one goal object with a knob — the same collapse
> trick as Number's input methods.

Nice-to-haves folded into the above rather than added as new goals:

- **"Days since" / quit** — a *display treatment* of `Limit(cap 0)` on a Number:
  maximize the streak of zeros. Powers quit-smoking-style trackers.
- **Milestone ladder** (bronze/silver/gold) — a later add-on to "Reach a number."
- **Trend / moving target** ("lower my average each month") — deferred.

## 5. Compatibility: which goals fit which substrate

|                    | None | Streak | Reach a number | Range | Limit |
|--------------------|:----:|:------:|:--------------:|:-----:|:-----:|
| **Number** (toggle)|  ✓   |   ✓    |   △ (N total)  |       |   ✓   |
| **Number** (counter/value/rating/timer) | ✓ | ✓ | ✓ | ✓ | ✓ |
| **List**           |  ✓   |   ✓    | ✓ (count of items) |   |       |
| **Structured**     |  ✓   |   ✓    | ✓ (on a field / rollup) | ✓ (on a field) | ✓ (on a field) |
| **Project**        |  —   |   —    |       —        |   —   |   —   |

The create flow only ever offers the goals valid for the chosen substrate + input.
A **Structured** goal attaches to a chosen numeric **field or computed rollup**
(e.g. "total `volume` reaches 10,000/week", "keep `calories` under 2,200/day"), or
to the count of rows; Streak = "logged a row on schedule." Project has no goal of
its own — it *aggregates* the goals of the trackers its milestones link to.

## 6. How today's kinds re-cut (nothing is lost)

| Today | Becomes |
|---|---|
| `habit` (good) | Number · Toggle · **Streak** goal |
| `habit` (bad) | Number · Toggle · **Limit(0)** goal |
| `target` | Number · Value · **Reach a number** (latest/sum, +deadline) |
| `average` | Number · Value · **Reach a number** (mean) |
| `logbook` | List · Composer · **None** |
| "words learned" (new) | List · Quick note · **Reach a number** (count) |
| "tally / clicker" (new) | Number · Counter · **None** (or any goal) |
| "open numeric" (new) | Number · Value · **None** |
| "workout / meal" (new) | Structured · Form · **Reach a number** on a field/rollup |
| `project` | Project + optional **linked-tracker milestones** |

Five overlapping kinds → **4 substrates × several input methods × 5 optional
goals**, plus Project as a composition layer over all of them — far more
expressive with fewer top-level concepts.

## 7. UX flow — creating a tracker

> This is the create flow the recut shipped with, in the legacy UI (deleted at
> the Concept D swap, plan P2.11). Today's New tracker is four steps at
> `/trackers/new` (what kind, details, goal, when and who) or everything on one
> page at `/trackers/new/all` (`src/screens/create/`, spec §6, artboards D7 to
> D10). Its kinds are `utils/trackerForm.js#KINDS` (Yes or no, A count, An
> amount, A rating, Time spent, Notes, A form, A project, A game) and
> `AUTO_KIND` (From another app), each applying a preset through
> `utils/trackerDraft.js#presetFor`.
> They map to `(substrate, inputMethod)` as below, except that Timer is now
> Time spent (Time/Clock), Choice and Text log are two of Notes' three styles
> (A line, A page, Pick a word), and A game (Game/Scorecard) and From another
> app (Number/Value with a `connection`) are new.

Preset-forward so nobody has to think in axes, with the axes available underneath
for power users. Three steps; steps 2–3 are skippable.

### Step 1 — "What do you want to track?"
A grid of **recognizable presets** (each pre-fills substrate + input method):

```
  Yes / No        Counter         Measurement
  did I do it     tap to count    a number + unit

  Rating          Timer           Choice
  1–5 / mood      time spent      pick from a list

  Text log        Multi-field     Project
  a journal       a form / table  tasks & goals
```

Each preset maps to `(substrate, inputMethod)`:
- Yes/No → Number/Toggle · Counter → Number/Counter · Measurement → Number/Value
- Rating → Number/Rating · Timer → Number/Timer
- Choice → List/Choice · Text log → List/Composer
- Multi-field → Structured/Form · Project → Project

### Step 2 — "How do you record it?" *(skippable; pre-filled from step 1)*
Fine-tune the input method and its config: unit, scale, presets (quick-log
buttons), counter step size, rating range + labels, the Choice vocabulary, etc.
This is where **Counter ↔ Measurement** is a toggle, not a different tracker.

- **Structured** shows a **field builder** here: add/order fields, each with a name
  + type (number/text/choice/rating/duration/toggle) + unit/scale, and optionally
  define a **computed rollup** (e.g. `volume = reps × weight`) for charts and goals.
- **Project** shows a **milestone builder**: add manual checklist items *and* **link
  existing trackers** (a searchable picker of your goal-carrying trackers) as
  auto-completing milestones. This can also live in the project's Settings so a
  project grows over time.

### Step 3 — "Any goal?" *(optional — skip = open tracker)*
Shows only the goals valid for this substrate (§5). Picking one reveals its
parameters (target value, deadline, cadence, min/max, cap). Skipping leaves the
tracker open; a goal can be added later from the tracker's Settings.

Then the usual shared fields (name, description, emoji glyph, folder, visibility,
optional `connection` for auto-tracking) — unchanged from today.

## 8. Data model / lexicon plan

Because there's no data to preserve, collapse to the clean shape directly.

**Tracker substrate collections: 4 (+ `entry`) → replaces 5.**

- **`to.atpota.tracker.number`** — absorbs `habit` + `target` + `average`.
  - `inputMethod`: `toggle | counter | value | rating | timer`
  - `unit`, `scale`, `presets`, `entry` (existing input config), `connection`
  - `rating`: `{ min, max, labels[] }` (when `inputMethod = rating`)
  - `goal?`: embedded `#goal` object (see below)
- **`to.atpota.tracker.list`** — renames/absorbs `logbook`.
  - `inputMethod`: `note | composer | choice`
  - `vocabulary?`: `string[]` (when `inputMethod = choice`)
  - `goal?`: embedded `#goal` (only `none | streak | reach(count)`)
- **`to.atpota.tracker.dataset`** — Structured. *(id is an open decision, §10)*
  - `fields`: ordered array of `#field` — `{ key, label, type, unit?, scale?,
    vocabulary?, required? }` where `type` ∈ `number|text|choice|rating|duration|toggle`
  - `rollups?`: array of `#rollup` — `{ key, label, expr }` (e.g. `reps * weight`)
  - `goal?`: embedded `#goal` bound to a `field`/`rollup` key or row count
- **`to.atpota.tracker.project`** — milestones gain optional linking.
  - each milestone: `{ id, title, order, done?, trackerUri? }`. When `trackerUri`
    is set the milestone is **linked** — `done` is *not* stored; completion is
    derived from the linked tracker's goal status at read time.
- **`to.atpota.tracker.entry`** — near-unchanged; already carries `value`
  (Number), `note` / `title` / images (List). Add optional **`choice`** (string,
  Choice) and **`fields`** (array of `{ key, value?/text?/choice? }`, Structured).
  `auto` / `backfill` stay. Number → deterministic day rkey; List & Structured →
  TID rkey (all already supported).

**Embedded `#goal` object** (one shape, shared across Number & List):

```jsonc
{
  "type": "streak | reach | range | limit",   // omitted / absent = open (none)
  "aggregation": "latest | sum | mean",        // reach
  "direction": "increase | decrease",          // reach / limit
  "targetValue": 0,                             // scaled int — reach / limit / streak-rate
  "min": 0, "max": 0,                           // range (scaled ints)
  "deadline": "2026-12-31T00:00:00.000Z",       // reach (optional; full RFC3339 datetime)
  "cadence": { "frequency": "daily | weekly", "timesPerPeriod": 1, "rate": 0 }  // streak
}
```

**Touch points** (per the centralized-namespace convention in `CLAUDE.md`):
`TRACKER_COLLECTIONS` (`src/services/trackerService.js`), the consumer registry
(`jetstream-consumer/src/collections.js`), the MCP server (`mcp/src/rkey.js`), and
the SQL `collection` filters all move from the old 5 kinds to the 4 substrate
collections (`number` / `list` / `dataset` / `project`). `TRACKER_KINDS`,
`buildFields` (then in `CreateTrackerSheet`, now `utils/trackerDraft.js`), the
goal editor (then `GoalSettings.jsx`, now `screens/tracker/settings/GoalFields.jsx`),
the onboarding preset catalog (`constants/onboardingPresets.js`), the detail
sheets (now a tracker's page, `screens/tracker/`), and the analytics
(`utils/analytics.js` — Number by input method; List by count/distribution;
Structured per-field + rollups) all move to the substrate + input + goal model.
Project's `mutateProject` read-merge-write chain gains linked milestones, and goal
progress is evaluated by a shared pure `deriveGoalStatus(tracker, entries)` helper
(reused for tracker goal badges **and** linked-milestone completion).

## 9. Migration

No real users → **drop and recreate.** Delete existing test `habit` / `target` /
`average` / `logbook` records and their entries; ship the new lexicons; reseed via
onboarding. No compatibility shim, no read-time translation. (The consumer's
AppView tables key off `collection`, so they refresh from the firehose once the new
collections flow.)

## 10. Open decisions

1. **Naming.** `number` as a collection id vs. something friendlier
   (`metric`, `quantity`); likewise `dataset` for Structured vs. `record` (collides
   with the ATProto term), `form`, `table`, or `entryset`. User-facing, the preset
   labels never say "number" or "dataset."
2. **Toggle as Number vs. its own type.** Storage says it's Number; some users'
   mental model says "a habit isn't a number." Recommendation: keep it Number
   (one lexicon) but let the "Yes/No" preset and the Toggle input carry
   habit-flavored copy (streak-first, good/bad polarity) so it still *feels* like
   a habit.
3. **Choice depth.** Ship as List-with-vocabulary + a distribution chart (this
   plan), or invest in a real categorical substrate later if distribution
   analytics become first-class.
4. **Goal presets in the picker.** Show "Reach a number" as one entry, or keep the
   familiar **Target / Total / Average** as three presets that all write the one
   `reach` goal object. Recommendation: three presets, one object.
5. **Linked-milestone threshold override.** v1: a linked milestone completes when
   the linked tracker's *own* goal is met (simplest). Future: let the milestone
   define its own threshold ("this project needs tracker X at 50, even though X's
   own goal is 100"), and allow linking open (goal-less) trackers with a
   milestone-supplied condition. Recommendation: ship the simple version first.
6. **Structured goal binding UX.** Attaching a goal to a *field or rollup* is more
   complex than the single-value case — the goal picker needs a "which field?" step
   for Structured. Keep it to one numeric field / rollup per goal in v1
   (no multi-field composite goals).
7. **Cross-substrate composition scope.** Linked milestones make Project a
   composition layer; decide whether folders/challenges should eventually compose
   the same way, or whether that stays Project-only. v1: Project-only.

## 11. Suggested phasing

1. **Lexicons + registry** — author `number` / `list` / `dataset`, retire the old
   kinds, add `entry.choice` + `entry.fields`, the `#goal` def, and project's
   `trackerUri` milestones; update the four namespace touch points.
2. **Create flow** — the three-step, preset-forward sheet (§7), incl. the
   Structured field builder and Project milestone/link builder.
3. **Detail + Settings** — per-input-method entry bars; the Structured form entry;
   goal as an editable embedded object (add/remove/change anytime); linked
   milestones auto-completing via `deriveGoalStatus`.
4. **Analytics** — Number-by-input-method; List count; Choice distribution chart;
   Structured per-field series + rollups.
5. **Onboarding presets** — re-express the catalog in the new model (incl. a
   starter workout/Structured preset).
6. **Consumer + SQL** — 4-collection registry; index `dataset` + `entry.fields`;
   AppView refreshes from firehose.

> Structured and linked-milestone Projects are the two heaviest items — if v1 needs
> to slim down, they're the natural first cut, but both are designed here so the
> lexicons can be authored right the first time and not re-migrated later.
