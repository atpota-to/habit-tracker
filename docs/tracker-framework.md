# Tracker framework: types, input methods & goals

Status: **proposal / not yet built.** This document redesigns how trackers are
modeled and created. It supersedes the current five-"kind" model
(`habit` · `target` · `average` · `project` · `logbook`). No real user data
exists yet (test accounts only), so the plan assumes a clean cut-over rather
than a migration.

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

- **Substrate** — what a single entry fundamentally *is*. Three of them.
- **Input method** — how you enter that value (a toggle, a counter, a keypad, a
  slider, a timer, a text composer…). Purely a UX affordance over the substrate.
- **Goal** — an *optional* objective layered on top. "None" is a first-class,
  default choice, so open trackers exist on every substrate for free.

This is the whole reframe. Everything below is detail.

## 3. Axis 1 — Substrates

Three substrates cover everything the app tracks.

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
| **Composer** | title + body + up to 4 images (existing `LogComposerSheet`) |
| **Choice** | pick from a fixed vocabulary (see below) |

**Choice as a List mode, not a fourth substrate.** Logging *which* category
(workout = run/bike/swim/rest) is "List with a fixed vocabulary": the entry stores
the chosen label instead of free text. It earns special treatment only in
*analytics* — its native view is a **distribution** ("42% run, 30% rest"), which no
other substrate produces — not in storage. Ordered scales (mood faces) are **not**
Choice; they're the **Rating** input on Number, because they map to numbers you can
average. Only unordered/nominal categories are Choice, and they ride List.

### Project
A bounded checklist of milestones with completion state. Genuinely different — it's
not a time series, so it takes **no Axis-2 goal** (its objective is intrinsic:
finish the milestones, optional target date). Unchanged from today.

### Why not more substrates
Everything else people ask for reduces to one of these three plus an input method:

- **Duration / time** → Number + Timer input.
- **Rating / scale** (mood, energy, pain) → Number + Rating input.
- **Photos** (plant growth, progress pics) → List + Composer (text optional).
- **Category / pick-one** → List + Choice mode.
- **Structured multi-field** (a workout of sets×reps×weight) → deferred; a
  genuine future substrate, out of scope for v1.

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
| **Project**        |  —   |   —    |       —        |   —   |   —   |

The create flow only ever offers the goals valid for the chosen substrate + input.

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
| `project` | Project (unchanged) |

Five overlapping kinds → **3 substrates × several input methods × 5 optional
goals**, which is far more expressive with fewer top-level concepts.

## 7. UX flow — creating a tracker

Preset-forward so nobody has to think in axes, with the axes available underneath
for power users. Three steps; steps 2–3 are skippable.

### Step 1 — "What do you want to track?"
A grid of **recognizable presets** (each pre-fills substrate + input method):

```
  Yes / No        Counter         Measurement
  did I do it     tap to count    a number + unit

  Rating          Timer           Choice
  1–5 / mood      time spent      pick from a list

  Text log        Checklist
  a journal       milestones
```

Each preset maps to `(substrate, inputMethod)`:
- Yes/No → Number/Toggle · Counter → Number/Counter · Measurement → Number/Value
- Rating → Number/Rating · Timer → Number/Timer
- Choice → List/Choice · Text log → List/Composer · Checklist → Project

### Step 2 — "How do you record it?" *(skippable; pre-filled from step 1)*
Fine-tune the input method and its config: unit, scale, presets (quick-log
buttons), counter step size, rating range + labels, the Choice vocabulary, etc.
This is where **Counter ↔ Measurement** is a toggle, not a different tracker.

### Step 3 — "Any goal?" *(optional — skip = open tracker)*
Shows only the goals valid for this substrate (§5). Picking one reveals its
parameters (target value, deadline, cadence, min/max, cap). Skipping leaves the
tracker open; a goal can be added later from the tracker's Settings.

Then the usual shared fields (name, description, emoji glyph, folder, visibility,
optional `connection` for auto-tracking) — unchanged from today.

## 8. Data model / lexicon plan

Because there's no data to preserve, collapse to the clean shape directly.

**Collections: 4 → replaces 5.**

- **`to.atpota.tracker.number`** — absorbs `habit` + `target` + `average`.
  - `inputMethod`: `toggle | counter | value | rating | timer`
  - `unit`, `scale`, `presets`, `entry` (existing input config), `connection`
  - `rating`: `{ min, max, labels[] }` (when `inputMethod = rating`)
  - `goal?`: embedded `#goal` object (see below)
- **`to.atpota.tracker.list`** — renames/absorbs `logbook`.
  - `inputMethod`: `note | composer | choice`
  - `vocabulary?`: `string[]` (when `inputMethod = choice`)
  - `goal?`: embedded `#goal` (only `none | streak | reach(count)`)
- **`to.atpota.tracker.project`** — unchanged.
- **`to.atpota.tracker.entry`** — near-unchanged; already carries `value`
  (Number), `note` / `title` / images (List). Add optional **`choice`** (string)
  for Choice entries. `auto` / `backfill` stay. Number → deterministic day rkey;
  List → TID rkey (both already supported).

**Embedded `#goal` object** (one shape, shared across Number & List):

```jsonc
{
  "type": "streak | reach | range | limit",   // omitted / absent = open (none)
  "aggregation": "latest | sum | mean",        // reach
  "direction": "increase | decrease",          // reach / limit
  "targetValue": 0,                             // scaled int — reach / limit / streak-rate
  "min": 0, "max": 0,                           // range (scaled ints)
  "deadline": "2026-12-31",                     // reach (optional)
  "cadence": { "frequency": "daily | weekly", "timesPerPeriod": 1, "rate": 0 }  // streak
}
```

**Touch points** (per the centralized-namespace convention in `CLAUDE.md`):
`TRACKER_COLLECTIONS` (`src/services/trackerService.js`), the consumer registry
(`jetstream-consumer/src/collections.js`), the MCP server (`mcp/src/rkey.js`), and
the SQL `collection` filters all shrink from 5 entries to 4. `TRACKER_KINDS`,
`buildFields` (`CreateTrackerSheet`), `GoalSettings.jsx`, the onboarding preset
catalog (`constants/onboardingPresets.js`), the detail sheets, and the analytics
(`utils/analytics.js` — a Number renders by input method; List by count/distribution)
all move to the substrate + input + goal model.

## 9. Migration

No real users → **drop and recreate.** Delete existing test `habit` / `target` /
`average` / `logbook` records and their entries; ship the new lexicons; reseed via
onboarding. No compatibility shim, no read-time translation. (The consumer's
AppView tables key off `collection`, so they refresh from the firehose once the new
collections flow.)

## 10. Open decisions

1. **Naming.** `number` as a collection id vs. something friendlier
   (`metric`, `quantity`). User-facing, the preset labels never say "number."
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

## 11. Suggested phasing

1. **Lexicons + registry** — author `number` / `list`, retire the old three,
   add `entry.choice` and the `#goal` def; update the four namespace touch points.
2. **Create flow** — the three-step, preset-forward sheet (§7).
3. **Detail + Settings** — per-input-method entry bars; goal as an editable
   embedded object (add/remove/change anytime).
4. **Analytics** — Number-by-input-method; List count; Choice distribution chart.
5. **Onboarding presets** — re-express the catalog in the new model.
6. **Consumer + SQL** — 4-collection registry; AppView refreshes from firehose.
