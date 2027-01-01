# BUILD SPEC — Tracker Framework Recut (substrate × input × goal) — DEFINITIVE

Single source of truth for downstream implementation agents. Supersedes all drafts and the earlier synthesis. Grounded against the tree at `/home/user/habit-tracker` (lexicons 15/15 lint green; old-kind lexicons already deleted). Design authority: `docs/tracker-framework.md`. This edition folds in every blocker/major from adversarial review (offline-first, lexicon, UX/goal-model, and file-ownership lenses).

> **Status (2026-10-20): built; the UI it names is gone.** The data-layer
> parts are still the reference for the rules and names the code follows: the
> lexicons (§1), the service, constants, goal engine and store API (§2; the
> store functions it pins all still exist in `src/state/trackerStore.js`,
> `putProject` and `resync` as internals, `resync` exported as `refresh`),
> and the consumer, SQL, MCP, analytics and onboarding notes (§4a to §4f).
> Details have moved on since:
> `time` and `game` joined the substrates, `lexicons/` holds 26 files where
> this counts 15 (two are the space declarations, one the private part of a
> form row, P8.3), and `SUBSTRATE_META`
> carries no colour or icon (`src/constants/kinds.js`; a tracker's colour is
> its own label, spec §3.3). The linked-step strip the §2e invariant asks of
> `mutateProject` is the store's own `stripLinkedDone`, run by `putProject`
> and `updateTracker`; `trackerService.mutateProject` still exists, but
> nothing outside `trackerService.js` calls it. The MCP server (§4c) also
> has `log_session` for time and knows nothing of game (`mcp/README.md`).
> Every UI file named here (§3, the theme note in §4g, the
> component and CSS waves in §5, the create and detail steps in §6) was the
> legacy UI, deleted at the Concept D swap (plan P2.11) with
> `src/components/`, `src/styles/main/` and `public/theme.css`; those sections
> stay as the record of the recut. The screens now live in `src/screens/`
> (`docs/design/architecture.md`; what each reads and calls:
> `docs/design/data-map.md`). Units (P8.1, D-24, D-25), Metrics (P8.2,
> D-26) and Private fields (P8.3, D-26) came later and are §7 to §9 at the
> end; Workouts (P8.5 and P8.7, D-28) are §10.

## 0. Contradictions resolved (read first)

| # | Conflict | Decision | Why |
|---|---|---|---|
| R1 | Constants file `substrates.js` vs `kinds.js` | **Keep filename `src/constants/kinds.js`; replace all exports.** Old export names deleted, new added. | Renaming export *names* still forces a compile error at every call-site without churning import *paths*. |
| R2 | In-memory field `kind` → `substrate` | **Rename loaded-object field to `tracker.substrate`.** Tolerant accessor `substrateOf(t)=t.substrate ?? t.kind`. | Separates substrate from goal; churn contained to Wave-1 single-owner files. |
| R3 | Entry lexicon field `trackerKind` | **Keep field name `trackerKind`; value becomes the substrate string** (`number\|list\|dataset`). | Avoids a firehose/SQL column rename. |
| R4 | Goal engine filename | **`src/utils/goals.js`**, exporting `deriveGoalStatus`. | Matches `metrics.js`/`analytics.js` naming; one canonical file. |
| R5 | Store entry-writer names | **API-draft names canonical:** `logNumber`,`editDay`,`tapToggle`/`untapToggle`,`stepCounter`,`addListEntry`,`addRow`. No back-compat aliases. | Internally consistent; clean cut forces every call-site update. |
| R6 | `createTracker` arity | **`createTracker(substrate, fields)`** — `fields` carries `inputMethod`/`goal`/`fields[]`/`rollups`. Keep `setGoal`/`clearGoal` wrappers. | Minimal churn; project/dataset don't fit a 4-arg shape. |
| R7 | Challenge/connection eligibility | **Connections stay Number-only** (`isConnectable === 'number'`). **Challenges were later reworked to goal-driven + all-substrate** (see the Challenges §): `isChallengeEligible` allows number/list/dataset/project; ranking is `deriveGoalStatus` + `sql/020`, not day-rkey reconcile. | Connections need day-rkey reconcile (Number-only); challenges only read entries, so every substrate is safe. |
| R8 | §10 id naming | **Locked to `number`/`list`/`dataset`/`project`** — the authored lexicons validate under these ids. | Settled on disk. |
| R9 | Toggle-as-habit | **Toggle stays Number, habit-flavored copy** (streak-first, good/bad polarity, Done/Missed). | Avoids habit UX regression. |
| R10 | SQL migration number | **`sql/019_substrate_recut.sql`** | Two `017_*.sql` exist; 018 next. |
| **R11** | **Multi-per-day habits (floss 2×/day)** | **Route to Counter + Streak** with `cadence.timesPerPeriod`. Toggle stores strictly 1/0 (drop the "multi/day" toggle control). `perDayMax` is retired (accept the loss). | Toggle can't store a count; cadence.timesPerPeriod is the clean home. No habit shape orphaned. |
| **R12** | **`deriveGoalStatus` no-goal result** | **Returns a distinct sentinel** `{type:'none', met:null, progress:null, current:<latest\|null>, target:null}` — **never `met:true`.** | A `met:true` no-goal result makes goalless/linked trackers show "100% / complete" and flips linked milestones to permanent false-complete (the exact thing the design forbids). |
| **R13** | **Limit goal period** | **Reuse `#cadence` for `limit`** (broaden its description from "streak only" to "streak and limit window"). Default window = daily when cadence absent. | Doc §4 defines Limit as (cap, period); `#goal` otherwise can't express "≤10/week". |
| **R14** | **XP for many-per-day substrates (list/dataset)** | **Score per active-day, NOT per-entry**, for value=1/null substrates — both `leveling.js` and the SQL view de-dupe `(tracker,date)` for list/dataset. Number already caps at one/day. | Prevents unbounded XP farming by appending rows; preserves SQL⇄JS parity. |
| **R15** | **`appendEntry` value default** | **Substrate-conditional: List → `value:1`, Dataset → value omitted (null).** The `value=1` default must NOT apply to dataset. | A dataset `value:1` corrupts `SUM(value)` leaderboard/leveling in both AppView and local derivation. |
| **R16** | **inputMethod / rating-range immutability** | **`inputMethod`, rating `min`/`max`, and `scale` are LOCKED after the first entry exists** (they reinterpret stored ints). Editable pre-first-entry. | Changing toggle→value or rating range silently re-reads stored data. |

---

## 1. Lexicons — authored & validated; **required JSON corrections listed below**

**STATUS: authored, 15/15 lint green, old-kind lexicons deleted.** Downstream agents treat the on-disk JSON as authoritative and mirror it into registries/tables/services. **Exception:** the corrections in §1f MUST be applied to the lexicon JSON by the lexicon owner (Wave-1 A0, see §5) and re-linted before Wave-1 foundation code is written against them.

### 1a. Files (authoritative on disk after §1f)
- `lexicons/app.ethogram.number.json` — absorbs habit+target+average. `key:"tid"`; required `[name, inputMethod, visibility, createdAt]`. `inputMethod ∈ toggle|counter|value|rating|timer`. Carries `unit`, `scale`(0–6), `#rating`, `presets[]`(`#preset`), `entry`(`#entry`/`#entryOption`), `reminders[]`, `connection`(`#connection`/`#connectionFilter`, Number-only), `source`, embedded `goal`(`#goal`).
- `lexicons/app.ethogram.list.json` — absorbs logbook. Required `[name, inputMethod, visibility, createdAt]`. `inputMethod ∈ note|composer|choice`; `vocabulary:string[]`(choice); embedded `goal` (only `streak` and `reach` with `basis=count` meaningful). No connection/scale/unit/presets.
- `lexicons/app.ethogram.dataset.json` — Structured. Required `[name, fields, visibility, createdAt]`. `fields[]`(`#field`), `rollups[]`(`#rollup`), `inputMethod:['form']` default `form`, embedded `goal` bound via `basis=field|rollup|count`+`key`.
- `lexicons/app.ethogram.entry.json` — modified (§1c).
- `lexicons/app.ethogram.project.json` — modified (§1d).

### 1b. Shared `#goal` + `#cadence` defs — PARITY CONTRACT (byte-identical in number/list/dataset)
Any edit to either def lands in **all three** tracker lexicons (like the old `#connection` duplication). The `description` strings must also be **byte-identical** across the three (see §1f correction 3). Substrate-specific guidance goes in the record-level `goal` *property* description (which may differ), never in the shared def. Authoritative shape:

```jsonc
"goal": {
  "type": "object",
  "properties": {
    "type":        { "type": "string", "enum": ["streak","reach","range","limit"] },   // absent = open (no goal)
    "basis":       { "type": "string", "enum": ["value","count","field","rollup"], "default": "value" },
    "key":         { "type": "string", "maxLength": 64 },                                // required when basis=field|rollup
    "aggregation": { "type": "string", "enum": ["latest","sum","mean"] },               // reach only
    "direction":   { "type": "string", "enum": ["increase","decrease"] },               // reach/limit
    "targetValue": { "type": "integer" },   // reach/limit target (scaled int). NOT the forgiving rate.
    "min":         { "type": "integer" },   // range lower bound (scaled)
    "max":         { "type": "integer" },   // range upper bound (scaled)
    "deadline":    { "type": "string", "format": "datetime" },   // reach optional (FULL RFC3339, not bare date)
    "startDate":   { "type": "string", "format": "datetime" },   // P9.2: the plan's start (§11)
    "checkpoints": { "type": "array", "maxLength": 12, "items": { "type": "ref", "ref": "#checkpoint" } },   // P9.2 (§11)
    "countFrom":   { "type": "string", "knownValues": ["all","start"] },   // P9.3: a sum in all or a count from startDate's day (§11)
    "cadence":     { "type": "ref", "ref": "#cadence" }          // streak AND limit (limit window)
  }
},
"cadence": {
  "type": "object", "required": ["frequency"],
  "properties": {
    "frequency":     { "type": "string", "enum": ["daily","weekly","monthly","yearly"] },
    "timesPerPeriod":{ "type": "integer", "minimum": 1, "default": 1 },
    "rate":          { "type": "integer", "minimum": 0, "maximum": 100 }   // forgiving streak %
  }
}
```
Old→new goal mapping (lossless): habit good→`{type:streak,cadence}`; habit bad→`{type:limit,targetValue:0,direction:decrease}`; multi-per-day habit→**Counter** `{type:streak,cadence:{frequency:'daily',timesPerPeriod:N}}` (R11); target→`{type:reach,aggregation:latest|sum,direction,deadline?}`; average→`{type:reach,aggregation:mean}`; habit `schedule`→`goal.cadence`. `deadline`/`dueDate` are `format:"datetime"` — writers MUST emit full ISO datetimes.

### 1c. `entry.json` deltas (authoritative on disk)
- `trackerKind` enum → `["number","list","dataset"]`.
- `value` **removed from `required`**; required = `["tracker","date","visibility","createdAt"]`.
- Added optional `choice` (string, choice-list label) and `fields[]` (`#fieldValue`).
- `#fieldValue`: `{ key(req), value?(scaled int), text?, choice? }` — exactly one of value/text/choice per parent `#field.type`.
- `title`/`note`/`images`(`#image`)/`auto`/`backfill` retained. (`note` maxLength corrected in §1f.)

### 1d. `project.json` `#milestone` deltas (authoritative on disk)
- `#milestone` required = `["id","title"]` (**`done` moved out of required**). Design-doc field name is **`title`**, not `label` (§1f correction 6).
- Optional `trackerUri`(at-uri). When set → LINKED milestone: `done`/`doneAt` **not stored**, completion derived at read time. Manual milestone: omit `trackerUri`, persist `done`+`doneAt`.
- Retained `weight`,`dueDate`,`order`. Project record required = `[name, milestones, visibility, createdAt]`. Project carries **no** Axis-2 goal.
- Lexicon cannot enforce `trackerUri` XOR `done`; correctness depends on the client stripping `done` on link (§2e mutateProject chokepoint) and consumer/SQL ignoring `done` when `trackerUri` is set (§4b).

### 1e. Delete list (ALREADY EXECUTED — verified absent)
`app.ethogram.{habit,target,average,logbook}.json` — confirmed gone.

### 1f. **REQUIRED lexicon JSON corrections (apply, then re-lint → "All 15 lexicons OK")** — owner A0
1. **`#cadence` for limit (R13):** in all three tracker lexicons, change `goal.cadence.description` to `"streak and limit only: for streak, how often the tracker must be met; for limit, the window the cap applies to (default daily)."` No shape change.
2. **`targetValue` description:** remove the clause "or streak forgiving-rate reference" — the forgiving rate lives only in `cadence.rate`. Change to `"reach/limit target; scaled integer"`. Apply to all three.
3. **`#goal` description parity:** make the `#goal` def `description` **byte-identical** across number/list/dataset. Move any substrate-specific sentence (list's "only streak and reach(count) apply"; dataset's field/rollup-scale note) out of the def and into the **record-level** `goal` property description. Re-verify `#cadence` descriptions already match.
4. **entry `note` + `#fieldValue.text` maxLength:** raise `maxLength` from `10000` to `30000` (bytes) so the 3000-grapheme cap is the binding limit; update the description to `"maxLength is bytes, sized so any 3000-grapheme text (incl. multibyte) fits."` Apply to `entry.main.note` and `entry.#fieldValue.text`.
5. **`deadline`/`dueDate`/`startDate`/`targetDate`/`connectedAt`/`archivedAt`:** keep `format:"datetime"`. No JSON change; the writer contract (§ note below) enforces full ISO output.
6. **Doc reconciliation (not a lexicon edit):** in `docs/tracker-framework.md` §8, rename milestone `label`→`title` and fix the `"deadline":"2026-12-31"` example to a full datetime `"2026-12-31T00:00:00.000Z"`.

**Datetime writer contract (pin in §2, applies app-wide):** every date/deadline/dueDate/startDate/targetDate/connectedAt writer serializes a full RFC3339 datetime (`new Date(x).toISOString()`), never a bare `YYYY-MM-DD`. Date pickers that yield a plain date must be normalized at write time.

---

## 2. Service + Store final API + migration table

### 2a. `src/services/trackerService.js` — registry
```js
export const TRACKER_COLLECTIONS = {
  number: `${NS}.number`, list: `${NS}.list`, dataset: `${NS}.dataset`, project: `${NS}.project`,
  entry: `${NS}.entry`,
  // unchanged: folder, challenge, challengeParticipant, comment, follow, like,
  // dashboard, dashboardWidget, preferences, progress
}
export const TRACKER_SUBSTRATES = ['number','list','dataset','project']
export const TRACKER_KINDS = TRACKER_SUBSTRATES   // @deprecated alias, remove after sweep
```

### 2b. `src/services/trackerService.js` — signatures + semantics
```js
createTracker(agent, did, substrate, fields = {})   // fields carries inputMethod/goal/fields[]/rollups/…
loadTrackersOfKind(agent, did, substrate)           // returns [{ substrate, uri, cid, rkey, value }]
loadAllTrackers(agent, did)                          // fans out over TRACKER_SUBSTRATES
updateTracker(agent, did, substrate, rkey, fields)   // merge-put (goal add/change/remove)
deleteTracker(agent, did, substrate, rkey)

// NUMBER entries — deterministic day rkey
logNumber(agent, did, { trackerUri, date, value, note, visibility })   // sets trackerKind:'number'
deleteEntryForDate(agent, did, trackerUri, date)

// LIST + DATASET entries — TID rkey, append. value is SUBSTRATE-CONDITIONAL (R15):
appendEntry(agent, did, { trackerUri, substrate, date, note, title, choice, fields, images, visibility })
  // rkey = generateTid(); trackerKind = substrate
  // substrate==='list'    -> record.value = 1 (uniform count/streak math)
  // substrate==='dataset' -> record.value OMITTED (no value key); fields[] carries the data
  // NEVER default value=1 for dataset.

// shared reads (unchanged): loadEntries, loadEntriesByTracker, byEntryTime, deleteEntry
// PROJECT (serialized read-merge-write; linked-aware)
mutateProject(agent, did, rkey, mutator)   // mutator MUST NOT return done/doneAt on any row with trackerUri
toggleMilestone(agent, did, rkey, milestoneId)   // REFUSES rows with trackerUri
projectPercent(project, { resolveDone } = {})    // resolveDone(m)->bool|null for linked; defaults to m.done
```
All loaders return objects keyed `substrate` (not `kind`). The **store writes entry records inline through the outbox** (does not call `logNumber`/`appendEntry`), so the store is the primary place `trackerKind` values are stamped.

### 2c. `src/constants/kinds.js` — recut (filename kept, exports replaced)
```js
export const SUBSTRATES = { NUMBER:'number', LIST:'list', DATASET:'dataset', PROJECT:'project' }
export const SUBSTRATE_ORDER = ['number','list','dataset','project']
export const SUBSTRATE_META = {   // reuse --kind-* tokens (see §4g theme note)
  number:  { label:'Number',      color:'var(--kind-number)',  soft:'var(--kind-number-soft)',  blurb:'A number per day' },
  list:    { label:'List',        color:'var(--kind-list)',    soft:'var(--kind-list-soft)',    blurb:'A running log' },
  dataset: { label:'Multi-field', color:'var(--kind-dataset)', soft:'var(--kind-dataset-soft)', blurb:'A form / table' },
  project: { label:'Project',     color:'var(--kind-project)', soft:'var(--kind-project-soft)', blurb:'Milestones & goals' },
}
export const INPUT_METHODS = {
  number:['toggle','counter','value','rating','timer'], list:['note','composer','choice'], dataset:['form'], project:[],
}
export const INPUT_METHOD_META = { /* per-input {substrate,label,blurb,icon} — drives Step-1 grid */ }
export const GOAL_TYPES = { NONE:'none', STREAK:'streak', REACH:'reach', RANGE:'range', LIMIT:'limit' }

// Per-(substrate,inputMethod) goal matrix — EXPLICIT, not "filter per §5" (UX fix)
export const GOALS_FOR_INPUT = {
  'number:toggle':  ['none','streak','reach','limit'],           // no range; reach aggregation locked to sum
  'number:counter': ['none','streak','reach','range','limit'],
  'number:value':   ['none','streak','reach','range','limit'],
  'number:rating':  ['none','streak','reach','range','limit'],   // reach aggregation: latest|mean only
  'number:timer':   ['none','streak','reach','range','limit'],   // reach aggregation: all three
  'list:note':      ['none','streak','reach'], 'list:composer':['none','streak','reach'], 'list:choice':['none','streak','reach'],  // reach basis forced to count
  'dataset:form':   ['none','streak','reach','range','limit'],   // reach/range/limit require basis=field|rollup|count
  'project':        [],
}
// Reach aggregation allowed per input method (drives GoalParamsForm segmented control)
export const REACH_AGG_FOR_INPUT = {
  'number:toggle':['sum'], 'number:counter':['latest','sum','mean'], 'number:value':['latest','sum','mean'],
  'number:rating':['latest','mean'], 'number:timer':['latest','sum','mean'],
  'list':['count'] /* basis=count, no agg picker */, 'dataset':['latest','sum','mean'],
}
export const PRESET_CATALOG = [ /* 9 Step-1 tiles: {id,label,blurb,icon,substrate,inputMethod,defaults} */ ]

// accessors + predicates
export const substrateOf   = (t) => t?.substrate ?? t?.kind         // tolerant during sweep
export const inputMethodOf = (t) => t?.value?.inputMethod ?? null
export const goalOf        = (t) => t?.value?.goal ?? null
export const hasActiveGoal = (t) => goalOf(t)?.type != null         // truthy goal object w/ absent type = OPEN, NOT active
export const usesDayRkey   = (t) => substrateOf(t) === 'number'     // POSITIVE check
export const usesTidRkey   = (t) => ['list','dataset'].includes(substrateOf(t))
export const isConnectable = (t) => substrateOf(t) === 'number'
export const isChallengeEligible = (t) => substrateOf(t) === 'number'
export const canAttachImages = (t) => usesTidRkey(t)
export function goalsForInput(substrate, inputMethod) {
  return GOALS_FOR_INPUT[substrate === 'project' ? 'project' : `${substrate}:${inputMethod}`] ?? ['none']
}
export function substrateStyle(substrate) {
  const m = SUBSTRATE_META[substrate] || SUBSTRATE_META.number
  return { '--k': m.color, '--k-soft': m.soft }
}
```

### 2d. `src/utils/goals.js` — NEW pure goal engine (contract pinned; C2/C4/C7 code against this)
```js
// Pure, offline-safe, device-independent (mirrors leveling "derive, never store").
// Reused by tracker badges, DashboardWidget goal lines, Project linked-milestone completion.
// No AppView reads. Composes metrics.js internals.
deriveGoalStatus(tracker, entries, { now = new Date() } = {}) => {
  type,                 // 'none'|'streak'|'reach'|'range'|'limit'
  met: bool | null,     // null when type==='none' OR link/goal unresolvable (NEVER true for no-goal)
  progress: 0..1 | null,// null when type==='none'/indeterminate
  current: number|null /*REAL*/, target: number|null /*REAL*/,
  min, max, unit, direction, label,
  indeterminate: bool,  // true when data not yet loaded / goal removed / linked tracker missing
}
```
**Dispatch by `goal.type`:**
- **`none`/absent → SENTINEL (R12):** `{ type:'none', met:null, progress:null, current:<latest or null>, target:null, indeterminate:false }`. **Never `met:true`.** All goal-badge surfaces (TrackerCard peek, DashboardWidget goal line, milestone rows) render **nothing** when `type==='none'`.
- **`streak`** → `metrics.habitStreak(entries, cadence.frequency, cadence.timesPerPeriod)`; forgiving variant uses `successCount/loggedPeriodCount` vs `cadence.rate`.
- **`reach`** → `metrics.targetCurrentScaled`(latest/sum) or `metrics.meanScaled`(mean), direction-aware vs `targetValue`.
- **`range`** → **current = latest reading** (pin this default), within `[min,max]`.
- **`limit`** → current (bucketed to `cadence` window, default daily) ≤ `targetValue`; cap 0 = "days since".
- **Dataset** (`basis=field|rollup|count`) → project entries→scalar-per-day via `analytics.fieldSeries`/`rollupSeries`/`dailyItemCounts` (scaled by the **bound field/rollup's own scale**, passed through GoalFieldBinding) **before** running the above. `basis:'value'` on a dataset is invalid → treat as indeterminate.
- **List** reach → `basis` forced to `count` (list has no per-entry value beyond 1); summing value:1 vs a scaled target is wrong.
- **Indeterminate guards (R12/UX blocker):** if `entries` is not-yet-loaded, OR a dataset goal's bound key is missing, return `{ met:null, indeterminate:true }`. Callers must render indeterminate, **never** a false complete.

### 2e. `src/state/trackerStore.js` — final API
**Tracker mutations**
```js
createTracker(substrate, fields = {})   // record = {...fields}; tracker gains `substrate`; key did::<substrate-coll>::rkey
copyTracker(substrate, record, source)  // resets manual milestone done; strips linked done; re-stamps connectedAt
updateTracker(tracker, fields)          // merge-put
setGoal(tracker, goal)                  // NEW → updateTracker(t, { goal })
clearGoal(tracker)                      // NEW → updateTracker(t, { goal: undefined })  // removes the object entirely, never {type:absent}
toggleArchive / setVisibility / deleteTracker   // unchanged (deleteTracker still cascades entries)
```
**Number entries (deterministic day rkey; guard `usesDayRkey`)**
```js
logNumber(tracker, value, opts = {})    // RENAME of logValue
clearDay(tracker, date)
editDay(tracker, date, value, opts)     // RENAME of editEntry
applyPreset(tracker, preset, note)      // routes through logNumber
tapToggle(tracker, entries, opts)       // RENAME of tapHabit (strict 1/0)
untapToggle(tracker, entries)           // RENAME of untapHabit
stepCounter(tracker, delta = 1, opts)   // NEW — SERIALIZED increment, see below
```
All Number writers stamp `trackerKind:'number'`.
**`stepCounter` serialization (R-offline-major, MANDATORY):** rapid ± taps must NOT read the day value from a post-`await` snapshot (two taps both read 0 → both write 1 → lost increment, made durable by outbox key coalescing on `did::entry::dayRkey`). Implement a **per-`(trackerUri,date)` serialized promise chain (or synchronous in-memory accumulator)**: each tap applies its delta against the *result of the prior op*, then set()s + enqueuePut()s. The single coalesced outbox op must carry the summed value. (Smoke: 10 rapid offline taps → value 10 in both local state and the one coalesced op.)

**List entries (TID append; rkey-addressed merge)**
```js
addListEntry(tracker, { text, title, choice, date, images } = {})   // generalizes addLogbookEntry (+choice); stamps value:1
editListEntry(tracker, entry, { text, title, choice } = {})         // RENAME of editLogbookEntry
deleteListEntry(tracker, entry)                                     // RENAME of deleteLogbookEntry
```
**Dataset entries (TID append; rkey-addressed merge)**
```js
addRow(tracker, { fields, date, note, images } = {})   // NEW; fields=[{key,value?/text?/choice?}]; value OMITTED (R15)
editRow(tracker, entry, { fields, note } = {})         // NEW; rkey-addressed (never date-keyed)
deleteRow(tracker, entry)                              // NEW
```
List + Dataset use the rkey-addressed local list-merge (proven logbook pattern), **never** `upsertEntryByDate`. Stamp `trackerKind:'list'|'dataset'`.

**Project milestones (manual + linked)**
```js
putProject(tracker, milestones)         // whole-record LWW
toggleMilestone(tracker, milestoneId)   // REFUSES rows with trackerUri
addMilestone(tracker, title)            // manual: { id, title, done:false, order }
addLinkedMilestone(tracker, { trackerUri, title })   // NEW; no `done` stored
relinkMilestone(tracker, milestoneId, trackerUri)    // NEW; change/clear a linked target
removeMilestone / renameMilestone / moveMilestone    // unchanged
projectMilestoneStatus(project)   // NEW SELECTOR → [{ ...freshCopyOfM, done, linked, goalStatus, broken }]
projectPercent(project)           // NEW SELECTOR → weighted fraction, see indeterminate rule below
```
**Linked-milestone invariants (offline-major + UX-blocker, MANDATORY):**
- **Global stripping invariant:** the persisted `milestones` array **must never carry `done`/`doneAt` on any row with `trackerUri`.** Enforce inside the **single write chokepoint `mutateProject` mutator** (not just `putProject`), so `renameMilestone`/`moveMilestone`/`removeMilestone`/`relinkMilestone` can't leak a derived flag. `projectMilestoneStatus` builds **fresh objects** — never mutates `m` in place — so a status-augmented array can never round-trip a derived `done` into a write.
- **Derivation source & sentinel (R12):** linked `done = deriveGoalStatus(linkedTracker, entriesFor(trackerUri)).met === true`. Because `deriveGoalStatus` returns `met:null` for no-goal/indeterminate, a **goalless / deleted / archived / broken-link** target yields `met:null → done:false + broken:true`, surfaced as a **broken-link row** (offer relink / convert-to-manual), **never** silently complete.
- **`projectPercent` indeterminate rule (pin):** rows whose linked status is `indeterminate` (entries not yet loaded) are **kept in the denominator, excluded from the numerator**; if ANY linked row is indeterminate on cold paint, the ring renders **indeterminate** rather than a number. Never show a false 100%.
- **`LinkedTrackerPicker` offers only `hasActiveGoal(t) && !archived`** trackers, and **re-validates on open** so a since-orphaned link is visible.

**Connections (Number-only)** — `syncConnectedTracker`/`connectTracker`/`disconnectTracker`/`refreshConnection`/`backfillConnectedTracker`; gate all on `isConnectable(tracker)`. **`syncConnectedTracker` HARDCODES `record.trackerKind = 'number'`** (do NOT read `cur.kind`/`cur.substrate` — it's a constant here and removes any dependence on the renamed field; offline-minor fix, add to §2g).

**Onboarding seed**
```js
seedOnboarding(items = [], groups = [])   // items = [{ id, substrate, fields }]; calls createTracker(it.substrate, it.fields)
```
**Unchanged:** `savePreferences`,`saveProgress`,`equipBadge`,`markLevelClaimed`,`completeOnboarding`, quicklog getters/setters, all folder/challenge/comment/follow/like/dashboard/widget mutations, `flush`/`resync`/`load`/`initTrackers`, outbox helpers, `useTrackers`/`entriesFor`/`isFollowing`/`isLiked`. `joinChallenge` keeps its `trackerKind` param; callers pass the substrate.

### 2f. Cache + outbox cutover (MANDATORY, CONCRETE — offline-major)
- **Bump localStorage cache key** in `trackerStore.js`: `tracker-cache-${d}` → `tracker-cache-v2-${d}`. Old snapshots reference retired NSIDs.
- **Clear the outbox with a concrete mechanism, not aspiration.** The outbox is a separate IndexedDB DB keyed only by `did`; a code deploy alone never clears it, so pre-cutover queued ops (`collection:'…habit'`, `trackerKind:'habit'`) would `putRecord` to retired NSIDs. **Bump `DB_NAME` in `src/state/outbox.js` from `'tracker-outbox'` → `'tracker-outbox-v2'`** (a fresh DB = empty queue; the old DB is abandoned). Equivalent acceptable alternative: bump the IDB `VERSION` with an `onupgradeneeded` that `store.clear()`s. State it as code. Verify (§6): an op queued pre-cutover MUST NOT flush post-cutover.
- Number day-rkeys and List/Dataset TID rkeys share the `entry` collection but occupy **disjoint** rkey spaces — no collision.

### 2g. OLD → NEW migration & call-site table
| Old symbol / call-site | New |
|---|---|
| `TRACKER_COLLECTIONS.{habit,target,average,logbook}` | `.number` (habit/target/average), `.list` (logbook), + new `.dataset` |
| `TRACKER_KINDS` (5) | `TRACKER_SUBSTRATES` (4); `TRACKER_KINDS` deprecated alias |
| `kinds.js`: `KIND_META`/`KIND_ORDER`/`kindStyle` | `SUBSTRATE_META`/`SUBSTRATE_ORDER`/`substrateStyle` (+ `INPUT_METHOD_META`,`GOAL_TYPES`,`GOALS_FOR_INPUT`,`REACH_AGG_FOR_INPUT`,`PRESET_CATALOG`) |
| `NUMERIC_ENTRY_KINDS` | split → `isConnectable` + `isChallengeEligible` + `usesDayRkey`/`usesTidRkey` |
| `tracker.kind` (object field) | `tracker.substrate`; `inputMethodOf(t)`/`goalOf(t)`/`hasActiveGoal(t)`; `substrateOf(t)` tolerant read |
| `isLogbook(t)` | `usesTidRkey(t)` / `substrateOf(t)==='list'` |
| svc `createTracker(agent,did,kind,fields)` | `createTracker(agent,did,substrate,fields)` |
| svc `logEntry(...)` | `logNumber(...)` + new `appendEntry(...)` (value substrate-conditional) |
| svc loaders returning `{kind,...}` | return `{substrate,...}` |
| store `createTracker(kind,fields)` | `createTracker(substrate, fields)` |
| store `copyTracker(kind,…)`/`updateTracker`/`deleteTracker` | substrate vocabulary; + `setGoal`/`clearGoal` |
| store `logValue`/`editEntry` | `logNumber`/`editDay` |
| store `clearDay` | `clearDay` (guard `usesDayRkey`) |
| store `tapHabit`/`untapHabit` | `tapToggle`/`untapToggle` (+ new `stepCounter`, serialized) |
| store `addLogbookEntry` | `addListEntry` (+choice) and new `addRow` |
| store `editLogbookEntry`/`deleteLogbookEntry` | `editListEntry`/`deleteListEntry` + `editRow`/`deleteRow` |
| store `toggleMilestone`/`addMilestone` | same; refuses linked; + `addLinkedMilestone`,`relinkMilestone`,`projectMilestoneStatus`,`projectPercent` |
| `syncConnectedTracker` `record.trackerKind = cur.kind` | **hardcode `'number'`** |
| metrics `habitStreak`/`targetCurrentScaled`/`meanScaled`/`entriesInScope` + svc goal logic | consolidated behind `deriveGoalStatus`; they stay as internals |
| entry `trackerKind` value (`'habit'…'logbook'`) | substrate value (`'number'\|'list'\|'dataset'`); field name unchanged |
| `seedOnboarding` item `{kind,fields}` | `{ substrate, fields }` |
| cache key `tracker-cache-<did>` | `tracker-cache-v2-<did>` (+ outbox DB → `tracker-outbox-v2`) |
| `metrics.habitPeriod`/`habitTarget`/`habitMultiPerDay`/`habitPerDayMax` read `value.schedule` | read `value.goal.cadence` (`perDayMax` retired, R11) |
| `utils/quicklog.js` branches on `tracker.kind` | `substrateOf()`/`inputMethodOf()`; **moved to Wave 1** (§5) |
| `utils/pace.js` reads top-level `targetValue`/`direction` | reads `value.goal.{targetValue,direction}`; **moved to Wave 1** (§5) |
| `LogControls.jsx` (`EntryControl`/`entryMethod`) | **DELETED**, replaced by C2 entry bars; C5 QuickLogSheet stops importing it |
| `savePreferences`/`saveProgress`/quicklog setters/social/dashboard | unchanged |

---

## 3. Component create / edit / delete list
History: every component below was the legacy UI and is gone (see Status at
the top). Of the files listed, only the last three EDIT rows remain
(`src/utils/quicklog.js`, `src/utils/pace.js`, `src/state/uiStore.js`);
today's `screens/shared/TrackerGlyph.jsx` is a new file with the old name.
Store deps use the §2e canonical names.

### CREATE (new files)
| File | Responsibility | Deps |
|---|---|---|
| `CreatePresetGrid.jsx` | Step-1 9-tile preset grid → `draft.{substrate,inputMethod,defaults}` | `PRESET_CATALOG`, `SubstrateIcon` |
| `CreateInputConfig.jsx` | Step-2 dispatcher: per-`(substrate,inputMethod)` fragment + shared fields (name/desc/icon/visibility/folder/`ConnectionForm` when `isConnectable`) | — |
| `NumberInputConfig.jsx` | toggle(polarity only — **no multi/day**, R11)/counter(step)/value(unit+scale+presets)/rating/timer → `draft.config` | `PresetEditor`,`RatingRangeEditor`,`DurationConfig` |
| `RatingRangeEditor.jsx` | rating min/max + per-step labels | draft (reused per dataset field) |
| `DurationConfig.jsx` | timer granularity + presets | draft |
| `VocabularyEditor.jsx` | choice vocabulary chips (add/remove/reorder) | draft (reused per dataset field) |
| `ListInputConfig.jsx` | note/composer help + choice→`VocabularyEditor` | draft |
| `StructuredFieldBuilder.jsx` | add/order/remove `#field` rows | `RatingRangeEditor`,`VocabularyEditor` |
| `RollupEditor.jsx` | build `#rollup {key,label,expr}` from field keys + operator; **uses the whitelisted parser from `analytics.js` (C7), does NOT reimplement** (§4d) | `analytics.parseRollupExpr` |
| `ProjectMilestoneBuilder.jsx` | manual milestone add + link via `LinkedTrackerPicker` | `useTrackers` |
| `LinkedTrackerPicker.jsx` | searchable list of **`hasActiveGoal` non-archived** trackers → `{trackerUri}`; re-validates on open | `useTrackers`, `hasActiveGoal` |
| `GoalPicker.jsx` | substrate+inputMethod-filtered goal-type chooser (shared create + settings) | `goalsForInput`; `setGoal`/`clearGoal` |
| `GoalParamsForm.jsx` | per-type params; receives `inputMethod` + bound `{scale,unit}`; reach agg constrained by `REACH_AGG_FOR_INPUT`; **limit branch exposes period (cadence)** | `setGoal`/`updateTracker` |
| `GoalFieldBinding.jsx` | Structured "which field/rollup/rowCount" step; **skipped when goal.type==='streak' (basis=count implicit) or count-based Reach**; passes bound `{scale,unit}` to GoalParamsForm | draft |
| `NumberEntryBar.jsx` | footer dispatch by inputMethod | `logNumber`/`tapToggle`/`untapToggle`/`stepCounter`/`clearDay` |
| `CounterBar.jsx` | − / count / + stepper | `stepCounter` (serialized) |
| `RatingBar.jsx` | faces/slider 1..max → scaled int | `logNumber` |
| `TimerBar.jsx` | start/stop or manual duration | `logNumber` |
| `ChoiceBar.jsx` | vocabulary chips append | `addListEntry({choice})` |
| `NumberDetail.jsx` | unified body (was Habit/Target/Average) branching on inputMethod + `deriveGoalStatus` | `deriveGoalStatus`, metrics |
| `StructuredDetail.jsx` | row table/timeline + per-field mini-charts + rollup summaries | `editRow`/`deleteRow`, analytics |
| `LinkedMilestoneRow.jsx` | read-only derived milestone row; renders broken-link state | `deriveGoalStatus`, `entriesFor` |
| `FormComposerSheet.jsx` | Structured multi-field entry form + note + ≤4 images | `addRow`, `openFormComposer` |
| `ProjectMilestoneSettings.jsx` | milestone builder in Settings (mounts `ProjectMilestoneBuilder`) | `addMilestone`/`addLinkedMilestone`/`relinkMilestone` |
| `NumberConfigSettings.jsx` | **NEW (UX fix)** post-create edit of unit/presets/rating labels/timer (scale, rating min/max, inputMethod LOCKED once entries exist, R16); reuses C1 editors | `updateTracker` |
| `ListConfigSettings.jsx` | **NEW** post-create Choice vocabulary edit (reuses `VocabularyEditor`) | `updateTracker` |
| `StructuredSchemaSettings.jsx` | **NEW** post-create field/rollup edit (reuses `StructuredFieldBuilder`/`RollupEditor`); adding fields OK, removing/retyping a field with data warns | `updateTracker` |
| `charts/DistributionChart.jsx` | category bars/donut over `distributionByChoice` | `analytics.distributionByChoice` |

### EDIT
| File | Change | Deps |
|---|---|---|
| `CreateTrackerSheet.jsx` | rewrite to 3-step controller (`step`+`draft` reducer); `buildFields(draft)` emits `{...shared, inputMethod, ...config, goal}`; keep connection-stamp + `refreshConnection` post-create; gate `ConnectionForm` on `isConnectable` | `createTracker(substrate, fields)` |
| `GoalSettings.jsx` | rewrite: single editor reusing `GoalPicker`+`GoalParamsForm`(+`GoalFieldBinding` for dataset); add/remove goal anytime (`clearGoal`/`setGoal`); Project renders no goal editor (mounts `ProjectMilestoneSettings`) | `setGoal`/`clearGoal`/`updateTracker` |
| `TrackerDetailSheet.jsx` | replace kind footer+body switch with substrate/inputMethod dispatch; **extract inline `HabitDetail`/`TargetDetail`/`AverageDetail` (lines 365-490) into new `NumberDetail.jsx`; inline `LogbookDetail` (608) → `ListDetail.jsx`; inline `ProjectDetail` (491) → `ProjectDetail.jsx`; add `StructuredDetail`**; hero reads `SUBSTRATE_META`; "View log history" only `usesDayRkey`; mount the new `*ConfigSettings` in Settings | all entry fns |
| `LogComposerSheet.jsx` | `kindStyle('logbook')`→`substrateStyle('list')`; `addLogbookEntry`→`addListEntry` | `addListEntry` |
| `QuickLogSheet.jsx` | inputMethod-driven rows (Toggle/Counter/Value/Rating/Timer/List/Structured/Project); **Structured & Project rows are single buttons that OPEN `FormComposerSheet` / project detail** (no inline multi-field capture, UX-minor); stop importing `LogControls` | entry fns |
| `QuickLogEditor.jsx` | `OnTapControl` re-expressed (number-preset/list-note/project-next/structured-open) | — |
| `HistorySheet.jsx` | `entryInputKind`→inputMethod; `ValueBadge` keys on inputMethod; log a past day still works | `logNumber`/`editDay` |
| `LogDetailSheet.jsx` | `ValueBadge`+`remove()` route on substrate+inputMethod | `toggleMilestone`/`deleteListEntry`/`deleteRow`/`clearDay` |
| `TrackerCard.jsx` | body switch → `NumberBody`/`ListBody`/`StructuredBody`/`ProjectBody`; `deriveGoalStatus` peek **renders nothing when type==='none'**; `SUBSTRATE_META[substrate].label` | `deriveGoalStatus` |
| `KindIcon.jsx` → **rename** `SubstrateIcon.jsx` | MAP keyed by substrate + optional input-method glyph overlay; default export kept | — |
| `TrackerGlyph.jsx` | `kind` prop→`substrate`; fallback `SubstrateIcon` | — |
| `ConnectionForm.jsx` | gate moves to caller via `isConnectable` | — |
| `DashboardWidget.jsx` | `goalFor`→`deriveGoalStatus` (render nothing for type==='none'); logbook branch→`substrate==='list'`+`dailyItemCounts`; `KIND_META`→`SUBSTRATE_META`; dataset projection via `cfg.fieldKey`/`cfg.basis`; add `distribution` path | `deriveGoalStatus`, analytics |
| `WidgetSheet.jsx` | `CHARTABLE`→`CHARTABLE_SUBSTRATES=['number','list','dataset']`; dataset field/rollup selector + `distribution` type; `KIND_META`→`SUBSTRATE_META` | — |
| `FeedActivityCard.jsx` | `ActivityValue`/`subLabel` switch substrate+inputMethod; `EntryImages` for list **and** dataset | — |
| `DiscoverTrackerCard.jsx` | fallback `'habit'`→`'number'`; `KIND_META`→`SUBSTRATE_META`; `copyTracker(substrate)` | `copyTracker` |
| `ChallengeDetailSheet.jsx` | `NUMERIC_ENTRY_KINDS.includes(t.kind)`→`isChallengeEligible`; `metricKind`→substrate/inputMethod | — |
| `CreateChallengeSheet.jsx` | default+Segmented→substrate/inputMethod; defer list/dataset challenge binding | — |
| `ProfileView.jsx` | `useProfileStats`: habit streak→`substrate==='number' && goalOf?.type==='streak'`; project milestones→**manual `done` only** (`m.done && !m.trackerUri`) | `leveling` |
| `UserProfileSheet.jsx` | substrate-aware card rendering (import-only of updated services) | — |
| `TrackersView.jsx` | **(newly owned)** `KIND_ORDER`/`KIND_META`→`SUBSTRATE_ORDER`/`SUBSTRATE_META`; `t.kind` filters→`substrateOf` | — |
| `DiscoverView.jsx` | **(newly owned)** `KIND_ORDER`/`KIND_META`→substrate | — |
| `FolderSheet.jsx` | **(newly owned)** `KIND_META`→`SUBSTRATE_META`; `t.kind`→`substrateOf` | — |
| `Login.jsx` | **(newly owned)** `KIND_ORDER`/`KIND_META`→substrate; `KindIcon`→`SubstrateIcon` | — |
| `TrackerTypesDemo.jsx` | **(newly owned)** substrate vocabulary; `KindIcon`→`SubstrateIcon` | — |
| `FeedTimeline.jsx` | **(newly owned)** `kindStyle`→`substrateStyle`; `item.kind`→substrate | — |
| `ActivityDetailSheet.jsx` | **(newly owned)** `kindStyle`→`substrateStyle`; `item.kind`→substrate | — |
| `onboarding/Onboarding.jsx` | `finish` items → `{ id, substrate, fields: buildPresetFields(p) }` | `seedOnboarding` |
| `onboarding/PersonaTrackerList.jsx` | `KIND_META`/`kindStyle`→`SUBSTRATE_META`/`substrateStyle` | — |
| `src/utils/quicklog.js` | **(Wave 1)** branch on `substrateOf()`/`inputMethodOf()` not `kind`; onTap/statusText per inputMethod | — |
| `src/utils/pace.js` | **(Wave 1)** read `value.goal.{targetValue,direction}` | — |
| `src/state/uiStore.js` | add `openFormComposer(uri)` action (+ `formComposer` state) | — |

### DELETE / absorbed
- `LogControls.jsx` — **DELETE** (replaced by C2 entry bars; owner C2 removes it and updates importers).
- Inline `{kind==='x' && …}` create blocks → absorbed into Step-2 fragments.
- `GoalSettings` sub-forms (Habit/Target/Average/Project) → `GoalPicker`/`GoalParamsForm`.
- Inline `HabitDetail`/`TargetDetail`/`AverageDetail`/`LogbookDetail`/`ProjectDetail` in `TrackerDetailSheet.jsx` → extracted (see EDIT row).
- `KIND_META`/`KIND_ORDER`/`NUMERIC_ENTRY_KINDS`/`kindStyle` exports → removed from `kinds.js`.
- `KindIcon.jsx` → renamed `SubstrateIcon.jsx`.

---

## 4. Consumer + SQL + MCP + analytics + onboarding + cross-cutting

### 4a. Consumer — `jetstream-consumer/src/collections.js`
Replace the 5 tracker defs with 4; `mapper.js`/`db.js` need **no code change** (registry-driven).
- `app.ethogram.number`: base fields + `derive:({record})=>({ kind:'number', input_method:record?.inputMethod??null, goal:record?.goal??null, rating:record?.rating??null, ...sourceCols(record), record })`.
- `app.ethogram.list`: `derive:()=>({ kind:'list', input_method:record?.inputMethod??null, vocabulary:record?.vocabulary??null, goal:record?.goal??null, ...sourceCols, record })`.
- `app.ethogram.dataset`: `derive:()=>({ kind:'dataset', input_method:record?.inputMethod??'form', fields:record?.fields??null, rollups:record?.rollups??null, goal:record?.goal??null, ...sourceCols, record })`.
- `app.ethogram.project`: keep (`kind:'project', milestones`); linked milestones ride inside `milestones` jsonb verbatim.
- **Entry def:** add `choice:'choice'` to fields; in `derive` add `fields: record?.fields ?? null`. `tracker_kind` now carries the substrate. `value` optional → mapper writes null.
- **Sequencing (hard dep):** `db.js` treats a missing column as a real upsert error — promoted columns MUST exist (apply `018`) **before** the consumer redeploys.

### 4b. SQL — NEW `sql/019_substrate_recut.sql` (idempotent, `trackerapp` schema, house header)
1. `trackerapp_tracker_records`: `ADD COLUMN IF NOT EXISTS input_method TEXT, goal JSONB, rating JSONB, vocabulary JSONB, fields JSONB, rollups JSONB`. Leave old promoted columns nullable. Update `kind` comment to `number|list|dataset|project`.
2. `trackerapp_entry_records`: `ADD COLUMN IF NOT EXISTS choice TEXT, fields JSONB`.
3. **Rewrite `trackerapp_levels`** (`CREATE OR REPLACE VIEW`): (a) milestones CTE keeps `(m->>'done')::boolean IS TRUE` **AND adds `(m->>'trackerUri') IS NULL`** so linked completions earn no XP (parity with `leveling.js`); (b) **for entry-based XP, de-dupe `(tracker,date)` per DID for list/dataset (value=1/null) so many-per-day rows score per active-day, not per-entry (R14)** — mirror the exact rule in `leveling.js`. All weights unchanged. Header reasserts the WEIGHT PARITY + per-active-day contract.
4. **Cutover:** `TRUNCATE trackerapp.trackerapp_tracker_records, trackerapp.trackerapp_entry_records;` (stale retired-NSID rows won't self-clear; no real data; re-indexes clean).
5. Commented-out `CREATE INDEX … USING GIN (fields)` on both tables (analytics client-side today).
6. One-line comment on 010 leaderboard `SUM(e.value)`: challenges stay Number-only, so list `value=1` / dataset `value=null` never enter it.

### 4c. MCP — `mcp/src/*`
- `rkey.js`: `COLLECTIONS`→`{number,list,dataset,project,entry}`; replace `NUMERIC_KINDS`/`LOGGABLE_KINDS` with `NUMBER_SUBSTRATE='number'`, `LOGGABLE=['number','list','dataset']`, `usesDayRkey=(k)=>k==='number'`. `deterministicEntryRkey`/`generateTid`/scale helpers unchanged.
- `atproto.js`: `listTrackers` maps `LOGGABLE`; `normalizeTracker` reads `inputMethod`/`goal`/`rating`/`unit`/`scale`/`fields`/`rollups`/`vocabulary`; `log` rejects list/dataset, branches number by inputMethod (toggle→1 rounded; else `toStored`); `logNote` targets substrate `list` (`trackerKind:'list'`, tool name `log_note`); **ADD `logRow`** (dataset only, TID rkey, `trackerKind:'dataset'`, **value omitted (R15)**, scales each field via its `#field.scale`); `getEntries` value semantics by substrate; `clearDay` number-only.
- `server.js`: retitle to "number/list/dataset"; keep tool names; **register `log_row`** (zod `fields: array({key, value?, text?, choice?})`); `list_trackers` `value_hint` switches on substrate+inputMethod.
- `src/utils/agentInstructions.js`: update kind language to substrate/input/goal.

### 4d. Analytics — `src/utils/analytics.js`
- Generalize `dailyCountEntries`→`dailyItemCounts` (keep old name as alias); driven by `substrate==='list'`.
- ADD `distributionByChoice(entries)` → `[{label,count,pct}]` over `entry.value.choice`.
- ADD `fieldSeries(entries, fieldKey, scale)` → project each row's `fields[].key===fieldKey` into `{value:{date,value}}`, reuse `series`/`buckets`/`calendarCells`.
- ADD `rollupSeries(entries, rollupDef, fieldScales)` → evaluate `rollup.expr` per row over real field values → scalar shape.
- **ADD `parseRollupExpr(expr, fieldKeys)` + `evalRollup(ast, values)` — the ONE rollup expression engine (impl-safety major).** **NO new npm dependency.** Grammar restricted to a whitelist: field-key identifiers, numeric literals, `+ - * /`, parentheses. Implement as a tiny hand-rolled shunting-yard/AST evaluator — **no `eval`, no `new Function`** (CSP/PWA-safe). `RollupEditor` (C1) imports this; it does NOT reimplement.
- `series`/`buckets`/`calendarCells`/`reduce`/`maxValue` unchanged.

### 4e. `src/utils/metrics.js`
- `habitPeriod`/`habitTarget`/`habitMultiPerDay`/`habitPerDayMax` repoint from `value.schedule` → `value.goal.cadence` (`frequency`/`timesPerPeriod`). `perDayMax` retired (R11) — `habitPerDayMax` returns `timesPerPeriod` for daily cadence or is removed if unused; cadence enum matches old `PERIOD_LABEL` keys so `periodData`/`habitStreak`/`successCount`/`loggedPeriodCount` unchanged.
- Add forgiving-rate streak variant reading `goal.cadence.rate`.
- `targetCurrentScaled`/`meanScaled`/`entriesInScope` stay as `deriveGoalStatus` internals.

### 4f. Onboarding — `src/constants/onboardingPresets.js`
- `buildPresetFields` branch on `p.substrate`: number→`{name,icon,inputMethod,unit?,scale?,presets?,rating?,goal?}` (goal scaled via `toStored`; datetime deadlines full ISO); list→`{name,icon,inputMethod,vocabulary?,description?,goal?(basis:count)}`; dataset→`{name,icon,inputMethod:'form',fields[],rollups?,goal?}`; project→`{name,icon,milestones:[{id,title,order}],startDate:ISO}`.
- Re-cut `RAW_PRESETS` (drop `kind`, add `substrate`+`inputMethod`+optional `goal`): habits→number/toggle+streak; multi-per-day habits→**number/counter+streak(timesPerPeriod)**; targets→number/value+reach(sum/latest); averages→number/value+reach(mean); rainfall/resting-HR→goal omitted; **mood→number/rating** with coherent `rating:{min,max,labels}` + reach(latest|mean); logbooks→list/composer; **ADD a Structured starter** (`athlete-strength`: dataset/form, fields exercise/sets/reps/weight, rollup `volume` expr `reps * weight`, goal reach basis:rollup key:volume). Dedupe keyed on preset `id`.

### 4g. Cross-cutting
- `exportData.js` `exportTrackerCsv`: substrate switch — number `[date,value,unit,note,auto,backfill]`; list `[date,time,title,text,choice]`; dataset dynamic columns from `value.fields` keys (unscale per field); project `[title,done,linkedTrackerUri]`. JSON paths generic.
- `feedService.js` `enrichEntries`: select tracker `kind` column (substrate); `item.kind` fallback `'habit'`→`'number'`; carry `inputMethod` + dataset field schema.
- `discoveryService.js`: `.eq('kind', substrate)`; pass substrate.
- `leveling.js` `deriveStats`/`bestStreakOf`: habit streak→`substrate==='number' && goalOf?.type==='streak'`; project milestones→manual `done` only (`m.done && !m.trackerUri`); **list/dataset XP counted per active-day (R14), matching the SQL view de-dupe.** XP weight table unchanged (SQL parity).
- **Theme — `public/theme.css` (A2):** currently defines `--kind-habit/target/average/project/logbook`. **Add `--kind-number`, `--kind-list`, `--kind-dataset`** (keep `--kind-project`; remap `--kind-number`←habit hue, `--kind-list`←logbook hue, `--kind-dataset`←average hue) in **both** light and dark blocks.
- **`docs/CLAUDE.md` reconciliation (post-Wave doc task, owner D1):** rewrite the Status/Conventions sections to substrate×input×goal, 4 collections, `goals.js` parity anchor. **`package.json` MUST NOT change (no new deps)** — the rollup engine is hand-rolled (§4d); escalate any dep need.

---

## 5. File-ownership partition (parallel build; **no two agents share a file, including CSS**)

History: the Wave 2 components (`*.jsx`), the Wave 2-CSS stylesheets
(`src/styles/main/`, with `scripts/build-main-css.js`) and Wave 1's
`public/theme.css` were the legacy UI and are gone (see Status at the top).
The services, utils, constants and state files named here remain.

Each file appears under exactly one owner. **Import-only ≠ edit.** Interfaces pinned by §1–§4.

### WAVE 0 — Lexicon corrections (the pre-gate; blocks Wave 1 foundation)
- **A0 lexicons:** apply §1f corrections to `lexicons/app.ethogram.{number,list,dataset,entry}.json`, re-lint → green. (Also updates `docs/tracker-framework.md` §8 wording.)

### WAVE 1 — Foundation (the gate; Wave-2 imports these). Files disjoint → parallel.
- **A1 registry+service:** `src/services/trackerService.js`
- **A2 constants+theme:** `src/constants/kinds.js`, `public/theme.css`
- **A3 goal engine:** `src/utils/goals.js` (new)
- **A4 metrics:** `src/utils/metrics.js`
- **A5 store+shared entry utils:** `src/state/trackerStore.js` (cache-key bump + **outbox DB rename in `src/state/outbox.js`**), `src/state/outbox.js`, `src/state/uiStore.js` (`openFormComposer`), **`src/utils/quicklog.js`**, **`src/utils/pace.js`** — the last two moved into Wave 1 because trackerStore imports quicklog and both encode the old kind/goal shape their consumers depend on.
- **A6 tid docs:** `src/utils/tid.js` (comment-only)

**Wave-1 checkpoint:** each Wave-1 file lints/parses and exports the pinned surface. `npm run build` may still fail on Wave-2 call-sites (expected).

### WAVE 2 — UI + analytics + onboarding + read services. Clusters file-disjoint → parallel. Depend on Wave-1 interfaces.
- **C1 Create flow + shared goal pickers + config-settings editors:** `CreateTrackerSheet.jsx`, `CreatePresetGrid.jsx`, `CreateInputConfig.jsx`, `NumberInputConfig.jsx`, `RatingRangeEditor.jsx`, `DurationConfig.jsx`, `VocabularyEditor.jsx`, `ListInputConfig.jsx`, `StructuredFieldBuilder.jsx`, `RollupEditor.jsx`, `ProjectMilestoneBuilder.jsx`, `LinkedTrackerPicker.jsx`, `GoalPicker.jsx`, `GoalParamsForm.jsx`, `GoalFieldBinding.jsx`, `NumberConfigSettings.jsx`, `ListConfigSettings.jsx`, `StructuredSchemaSettings.jsx`
- **C2 Detail + entry bars + composers:** `TrackerDetailSheet.jsx`, `NumberEntryBar.jsx`, `CounterBar.jsx`, `RatingBar.jsx`, `TimerBar.jsx`, `ChoiceBar.jsx`, `NumberDetail.jsx`, `ListDetail.jsx`, `StructuredDetail.jsx`, `ProjectDetail.jsx`, `LinkedMilestoneRow.jsx`, `FormComposerSheet.jsx`, `LogComposerSheet.jsx`; **DELETE `LogControls.jsx`**
- **C3 Settings + goal editor:** `GoalSettings.jsx`, `ProjectMilestoneSettings.jsx` (imports C1 pickers/editors, import-only)
- **C4 Icons/cards/glyph + landing:** `SubstrateIcon.jsx` (rename from `KindIcon.jsx`), `TrackerGlyph.jsx`, `TrackerCard.jsx`, `ConnectionForm.jsx`, `Login.jsx`, `TrackerTypesDemo.jsx`
- **C5 QuickLog + history:** `QuickLogSheet.jsx`, `QuickLogEditor.jsx`, `HistorySheet.jsx`, `LogDetailSheet.jsx`
- **C6 Feed/discovery/profile + feed leaves:** `FeedActivityCard.jsx`, `FeedTimeline.jsx`, `ActivityDetailSheet.jsx`, `DiscoverTrackerCard.jsx`, `UserProfileSheet.jsx`, `ProfileView.jsx`, `src/services/feedService.js`, `src/services/discoveryService.js`, `src/utils/leveling.js`, `src/utils/exportData.js`
- **C7 Analytics:** `src/utils/analytics.js` (incl. `parseRollupExpr`), `DashboardWidget.jsx`, `WidgetSheet.jsx`, `charts/DistributionChart.jsx`
- **C8 Challenges:** `ChallengeDetailSheet.jsx`, `CreateChallengeSheet.jsx`
- **C9 Onboarding:** `src/constants/onboardingPresets.js`, `onboarding/Onboarding.jsx`, `onboarding/PersonaTrackerList.jsx`
- **C10 Trackers/Discover/Folder vocabulary (newly owned — closes the unowned-call-site blocker):** `TrackersView.jsx`, `DiscoverView.jsx`, `FolderSheet.jsx`

Import-only notes: `SubstrateIcon.jsx` (C4) is imported by C1/C7/cards; `deriveGoalStatus` (A3) by C2/C4/C7; `analytics.parseRollupExpr` (C7) by C1's RollupEditor. Only the listed owner edits.

### WAVE 2-CSS — stylesheet ownership (extends "no shared file" to `src/styles/main/*.css`)
Each existing sheet is assigned to exactly one cluster; each cluster needing new component styles gets a **new numbered sheet** so no file is co-edited. `scripts/build-main-css.js` concatenates in filename order — new files slot by number.
- **C1:** `40-sheet-forms.css` + new `43-structured.css` (field builder / rollup / vocabulary editors)
- **C2:** rename `41-logbook.css`→`41-list.css` (C2 owns the rename + importer refs) + new `42-entry-bars.css` (Number/Counter/Rating/Timer/Choice bars, FormComposer)
- **C4:** `20-cards.css`, `22-folders.css`(shared? no — assign to C10 below), `90-landing.css`
- **C5:** `35-quicklog.css`
- **C6:** `30-feed.css`, `32-profile.css`, `33-progress.css`, `37-feed-social.css` (**rename the `.kind`-keyed token comment/classes to substrate here**)
- **C7:** `50-viz.css`, `52-analytics.css` + new `53-distribution.css` (DistributionChart)
- **C8:** `34-challenges.css`
- **C9:** `92-onboarding.css`
- **C10:** `23-discover.css`, `22-folders.css`
- **Unshared/untouched by the recut** (leave as-is, no owner needed): `00-base.css`,`10-shell.css`,`24-supporter.css`,`36-notifications.css`,`45-emoji.css`,`60-skeleton.css`,`70-toast.css`,`80-hand.css`,`82-nav-order.css`. If a cluster must touch one, it must be assigned first.

### WAVE 3 — Backend (independent of frontend files; can overlap Waves 0–2; depends only on authored+corrected lexicons)
- **B1 consumer:** `jetstream-consumer/src/collections.js`
- **B2 sql:** `sql/019_substrate_recut.sql` (new)
- **B3 mcp:** `mcp/src/rkey.js`, `mcp/src/atproto.js`, `mcp/src/server.js`
- **B4 agent docs:** `src/utils/agentInstructions.js` (+ any `mcp` SKILL doc)

### WAVE 4 — Documentation (post-merge, single owner)
- **D1 docs:** `CLAUDE.md` (rewrite Status/Conventions to substrate×input×goal). **Do not touch `package.json`.**

**Overlap rules:** Wave 0 must complete before Wave 1 writes code against the goal/entry lexicons. Wave 3 shares no files with 0–2 → may run from the start. Wave 2 must not start editing until Wave 1 exports the pinned surface. **Deploy ordering is stricter than build ordering:** apply `sql/018` → redeploy consumer → cut over frontend `TRACKER_COLLECTIONS` + MCP `rkey.js` in lockstep.

---

## 6. Verification checklist

**Build gates (run after each wave; all must pass before merge):**
1. `npm run lint:lexicons` → "All 15 lexicons OK" (re-run after §1f corrections and any registry edit).
2. `npm run build` → clean. After Wave 1 alone: known unresolved refs in Wave-2 files. After Wave 2: **zero**. Grep-verify **no residual** `KIND_META`, `KIND_ORDER`, `NUMERIC_ENTRY_KINDS`, `kindStyle`, `KindIcon`, `\.kind\b`, `tapHabit`, `logValue`, `addLogbookEntry`, `isLogbook`, `value.schedule`, `LogControls` in `src/`. (Grep must return nothing across ALL of: TrackersView, DiscoverView, FolderSheet, Login, TrackerTypesDemo, FeedTimeline, ActivityDetailSheet — the previously-unowned files.)
3. Consumer + MCP: `node -c` / package build in `jetstream-consumer/` and `mcp/`; confirm `rkey.js COLLECTIONS` and `collections.js` NSIDs both = `{number,list,dataset,project,entry}`.

**Smoke flows (manual, offline-first):**
4. **Create each substrate** via 3-step sheet: Number×5 inputs, List×3, Dataset (field builder + rollup expr `reps*weight` via whitelisted parser — confirm no `eval`), Project. Correct collection record written; `inputMethod`/`goal`/`fields`/`rollups` present.
5. **Log entries:** Number toggle/counter/value/rating/timer → deterministic day rkey, re-log upserts; List note/composer/choice → TID rkey, many-per-day survive, `value:1`; **Dataset form row → TID rkey, `value` key ABSENT (assert no `value`), `fields[]` populated**; images attach on list+dataset.
6. **Counter race:** 10 rapid offline counter taps → value 10 in local state AND the single coalesced outbox op (no lost increments).
7. **Goals editable anytime:** add/change/remove a goal in Settings → single `putRecord`; badge updates; a goalless (open) tracker shows **no** goal badge (type==='none' renders nothing).
8. **Goal matrix:** toggle offers no Range and only sum Reach; rating Reach offers latest|mean only; list Reach forces basis=count; dataset Reach/Range/Limit require field/rollup binding; limit exposes a period.
9. **Project linked milestone:** link a goal-carrying tracker; hit its goal → milestone auto-checks (derived, **no `done` written** — inspect record); `toggleMilestone` refuses linked rows; remove the linked tracker's goal / delete the tracker → milestone shows **broken-link**, NOT complete; cold-paint before entries load → ring indeterminate, never false 100%; `projectPercent` blends manual + derived.
10. **Connections Number-only:** connect `app.bsky.feed.post`, forward sync + backfill work, auto-entries carry `trackerKind:'number'`; List/Dataset/Project never show `ConnectionForm`.
11. **Offline cutover:** an op queued under the OLD outbox DB does NOT flush after the `tracker-outbox-v2` rename; go offline, create+log across substrates, reload cold (new `tracker-cache-v2` key paints), reconnect → outbox drains, no stale-NSID ops.
12. **Analytics:** Number series/heatmap; List entries-per-day (`dailyItemCounts`); Choice distribution; Dataset per-field series + rollup; widget field/rollup selector.
13. **Onboarding:** first-run seeds each substrate incl. Structured starter; shared presets dedupe; folders group.
14. **Export:** CSV per substrate; whole-account JSON.
15. **Leveling parity:** local `deriveLeveling` vs `trackerapp_levels` reconcile; **many list/dataset rows in one day grant XP per active-day, not per-entry (no farming)**; linked/derived milestones grant no XP; backfill excluded.
16. **Cross-user (post-consumer-deploy):** feed cards render substrate+inputMethod; challenges accept Number only; leaderboard unaffected by list(value=1)/dataset(value=null).
17. **Datetime writers:** inspect a written goal deadline / milestone dueDate / connectedAt → full RFC3339 datetime, never bare `YYYY-MM-DD`.

---

### Key file references (absolute)
- Lexicons (authoritative post-§1f): `/home/user/habit-tracker/lexicons/app.ethogram.{number,list,dataset,entry,project}.json`
- Wave 1: `/home/user/habit-tracker/src/services/trackerService.js`, `/src/state/{trackerStore.js,outbox.js,uiStore.js}`, `/src/constants/kinds.js`, `/src/utils/{goals.js(new),metrics.js,quicklog.js,pace.js}`, `/public/theme.css`
- Wave 3: `/home/user/habit-tracker/jetstream-consumer/src/collections.js`, `/sql/019_substrate_recut.sql` (new), `/mcp/src/{rkey,atproto,server}.js`
- Parity anchors: `sql/017_leveling.sql` `trackerapp_levels` weights ⇄ `src/utils/leveling.js` `XP` (now incl. per-active-day de-dupe for list/dataset); the `#goal`/`#cadence` defs byte-identical across the three tracker lexicons.

---

## 7. Units (P8.1, D-24, D-25)

Added after the recut; `docs/design/decisions.md` D-24 and D-25 are the
decisions, `src/utils/units.js` the model and `scripts/check-units.mjs` the
asserted contract.

- **Fields.** `dimension`, `unitOverride` and, since 2027-01-01,
  `precision` (`{ unit, places }`, D-54) on `app.ethogram.number`
  and on the dataset `#field`; `dimension` alone on `#rollup` and on the
  challenge `#template` (and its `#field`/`#rollup` copies);
  `preferences.units` (`metric` | `imperial`). All optional: absent, a unit
  is free text (glasses, pages, $) and nothing converts.
- **Dimensions and base units** (`units.js#DIMENSIONS`). The record's own
  `unit` and `scale` are the base ones, so a reader that knows nothing of
  dimensions still reads a true figure ("5230 m"):

  | Dimension | Stored as | Scale | Metric | Imperial |
  |---|---|---|---|---|
  | `distance` | `m` | 3 | km | mi |
  | `elevation` | `m` | 3 | m | ft |
  | `length` | `m` | 4 | cm | in |
  | `mass` | `g` | 1 | kg | lb |
  | `volume` | `ml` | 1 | ml | fl oz |
  | `temperature` | `°C` | 2 | °C | °F |
  | `speed` | `m/s` | 3 | km/h | mph |

- **What measures.** Only an amount (`number` with `inputMethod: 'value'`
  and no `connection`) and a dataset number column. Counters, toggles,
  ratings, durations, time, list, game and project never do, and a
  connected tracker never does (its figures are in the source's own
  units): connecting one drops its `dimension`, `unitOverride` and `precision`
  (`utils/measureRecord.js#cleanMeasure`, the store's backstop on every
  create and update). A rollup's `dimension` is inferred on save, never
  chosen (`utils/dataset.js#inferRollupDimension`): one measured column
  multiplied by unmeasured columns or numbers gives that dimension; a
  division by it, a `+` or `-` with another measured column, or anything
  else gives none.
- **Computation stays on stored numbers.** Goals, sums, streaks, analytics
  series, guardrails, challenge totals and the leaderboard SQL work on the
  base-unit integers exactly as before, so rounding never decides whether a
  goal is met. Conversion happens only at the edges: a typed figure goes in
  through `utils/figures.js#displayToStoredNumber`, a printed one comes out
  through `measuredFigure`, `figureUnit` or `recordToDisplay`
  (`utils/figureHelpers.js` holds the shared shapes). A display number is
  never written to a record. For a free-text tracker the adapter returns
  null and the old path runs unchanged.
- **Whose units** (D-25). Each viewer's own system: `preferences.units`,
  else the device's region (imperial in the US and its territories, Liberia
  and Myanmar). `unitOverride` is the owner's pin and reads only for the
  owner (the record uri's DID); everyone else reads its counterpart in
  their system. Text a person wrote is never rewritten; text composed once
  (a post, an OG card, an invite) is in the composer's units.
- **Locks.** `dimension` locks once entries exist, as `scale` does
  (`utils/trackerForm.js#locksFor`); `unitOverride` and `precision` never
  change a stored figure, so they stay editable. A free-text amount with entries can't
  become measured.
- **How precise** (D-54). `precision` names a unit and its places, for
  whoever reads the tracker in that unit; absent, `units.js#decimalsFor`.
  It decides how a figure prints, a step's size and what a typed figure is
  rounded to, never what is stored or computed on.
- **Challenges.** A template carries `dimension` (never `unitOverride` or
  `precision`) and
  its goal target in base units. `utils/challenge.js#compatibleTrackers`
  matches on the dimension when the template has one, ignoring pins; a
  measured tracker never matches a free-text template, or the reverse.
  `joinChallengeByClone` copies `dimension`. The consumer promotes
  `dimension` and `unit_override` (`sql/025_units.sql`), and the challenge
  leaderboard scores only a participant whose tracker's dimension is the
  challenge's (`IS NOT DISTINCT FROM`). Apply `sql/025` before redeploying
  the consumer.
- **Copies.** Track this too (someone else's tracker,
  `utils/trackerPage.js#foreignCopy`) drops `unitOverride`; Duplicate keeps
  the owner's pin. Both keep `precision`, as they keep a typed unit's scale.
- **Parity copies.** The dimension set in `jetstream-consumer/src/collections.js`
  and the factor table in `mcp/src/units.js` copy `src/utils/units.js`: change
  one, change all three. The MCP server's `log` on a measured tracker (and
  `log_row` on a measured column) takes a `unit`, any unit of its
  dimension, and converts to the base, refusing without one; a free-text
  tracker never converts.

## 8. Metrics (P8.2, D-26)

Added after Units; `docs/design/decisions.md` D-26 is the decision (D-28's
workouts take their figures from these), `src/utils/trackerMetrics.js` the
model, frozen with `units.js` and `figures.js`, and `scripts/check-metrics.mjs`
the asserted contract. A metric is a figure a tracker works out from its own
entries over a period ("This week’s distance", "Longest run", "Pace"), with an
optional target of its own.

- **The def.** `#metric` sits after `#cadence` and is byte-identical on
  `app.ethogram.number`, `.time` and `.dataset`; each record carries
  `metrics` right after `goal`, an array of at most 8 `#metric` refs in the
  owner's order. List, game and project carry neither. `scripts/validate-lexicons.js`
  asserts the `#metric` parity, the `metrics` array and its absence
  elsewhere, and now also that `#goal` and `#cadence` are identical across
  number, time, list, dataset and game (a convention until P8.2). Shape:

  ```jsonc
  "metric": {
    "type": "object", "required": ["key","label","basis","aggregation","period"],
    "properties": {
      "key":         { "type": "string", "maxLength": 64 },                    // unique in the tracker; a rename keeps it
      "label":       { "type": "string", "maxLength": 640, "maxGraphemes": 64 },
      "basis":       { "type": "string", "knownValues": ["value","field","rollup","count","ratio"] },
      "field":       { "type": "string", "maxLength": 64 },                    // field: a #field key; rollup: a #rollup key; ratio: the numerator
      "over":        { "type": "string", "maxLength": 64 },                    // ratio: the denominator's #field key
      "choice":      { "type": "string", "maxLength": 80, "maxGraphemes": 40 }, // only entries filed under it (a time category)
      "aggregation": { "type": "string", "knownValues": ["sum","mean","max","min","latest","count"] },
      "period":      { "type": "string", "knownValues": ["day","week","month","year","all"] },
      "goal":        { "type": "ref", "ref": "#goal" }                         // reach only, below
    }
  }
  ```

- **Who carries them** (`metricsOfferedFor`, `offersMetrics`). A number
  tracker logged as an amount or a count (`value`, `counter`, the retired
  `timer` or none; connected ones too, whose entries are real), a time
  tracker and a dataset. Not a yes or no, a rating, a list, a game or a
  project. `metricsOf(t)` is the one read: the record's list, objects only,
  at most 8, or one frozen `[]`.
- **Bases** (`BASES_FOR`: number and time `value`, `count`; dataset `field`,
  `rollup`, `count`, `ratio`). Each entry gives a record number (stored /
  10^scale: a measured tracker's or column's base unit, seconds for time and
  for a duration column with a time unit):
  `value` the entry's value (a number tracker's day, a time session's
  seconds); `field` a numeric column (number, duration, rating, toggle);
  `rollup` the row's total (`dataset.rowRollup`: a row missing a column the
  total reads gives nothing, never 0); `count` 1 per entry (days logged,
  sessions, rows); `ratio` the total of `field` over the total of `over`
  across the window's rows carrying both, never a mean of per-row ratios.
  `choice` keeps only the entries filed under it (a time category). Time
  entries without a value are not sessions. Backfilled and auto entries
  count, as in every tracker figure. A running clock's seconds count toward
  a time tracker's summed value in its own category (`live`).
- **Windows** (`metricWindow(period, now)`, local day keys, `now` always a
  parameter): `day` today; `week` the current Monday-start week
  (`dates.weekWindow`, the week goals and the head use); `month` and `year`
  the current calendar ones; `all` every entry.
- **Aggregation** folds the window's values: sum, mean, max, min, latest (the
  last by day, then by time), count (entries carrying a value). It is
  ignored for `count` and `ratio`; writers put `count` and `sum`
  (`IMPLIED_AGGREGATION`). An empty window has value `null` and no text; with
  a target, a sum or a count reads as 0 (an at-most is met, an at-least is
  not), while mean, max, min, latest and ratio give `met: null` and
  progress 0.
- **Deriving** (`deriveMetric(t, entries, metric, { now, system, owner, live })`,
  `deriveMetrics`). Derived, never stored. It returns the record `value`
  (null for an empty window), `count`, `text`, `figure` and `unit` in the
  viewer's units, `periodWords` ("this week"), the target as `targetText`
  and `targetWords` ("at least 10 km", "at most 5:30 /km"), `status` in
  `goals.js#deriveGoalStatus`'s shape (`met: null` without a target, never
  true) and `series` (`SERIES_LENGTH`: 7 days, 8 weeks, 6 months, 5 years,
  12 months for all time). Printing follows Units (§7): a measured figure
  through `figures.js` (the owner's pin for the owner), seconds through
  `duration.js`, pace and speed through `units.formatPace` and `formatSpeed`
  in the viewer's system (never a pin), a count as a whole number, anything
  else in the tracker's own unit. It never sets the units viewer.
- **Targets.** A metric's `goal` holds only `{ type: 'reach', targetValue,
  direction }` (`increase` at least, `decrease` at most); the shared
  `#goal`'s enums can't name a year or a max, so the metric says those.
  `targetValue` is a scaled integer at `metricTargetScale(t, metric)`, the one
  rule: the tracker's scale for `value` on a number tracker (its base unit's
  for a measured one), the column's for `field`, 0 for `count`, `rollup` and
  anything in seconds (time, a duration column with a time unit), and 6
  (`RATIO_SCALE`) for a ratio, in record units over record units: a pace is
  s/m × 10^6 and a speed m/s × 10^6, so 5:30 /mi is 205052. A target is
  typed in the viewer's units and stored through `metricTargetToStored` (a
  pace may be typed "5:30", `parsePace`); `metricTargetSpec` says how its
  input reads. Progress is current over target either way, so a faster pace
  fills less: screens draw a bar only toward an at-least target.
- **Duration columns.** A dataset `duration` column is a scaled number in a
  free-text unit, read as seconds only when its unit is a time unit
  (`durationUnitSeconds`, over `workout.js#timeUnitSeconds`, the one word
  table: s, sec, second(s); m, min, minute(s); h, hr, hour(s)). A blank or
  any other unit prints as the plain number it prints everywhere else, and
  Pace and Speed (a time column paired with a column measuring distance)
  aren't offered for it. A workout's moving column is the exception
  (`columnSeconds(field, tracker)` over `workout.js#movingUnitSeconds`):
  whole seconds unless its unit word says otherwise, as its row reads it.
- **Broken metrics** (`metricProblem` → `{ code, name }`, `isBrokenMetric`):
  a column, a total or a category that is gone or isn't a number, a basis
  the substrate doesn't read, an unknown period or aggregation, a tracker
  that takes none. A broken metric computes nothing (value null, status
  indeterminate); screens leave it out and settings say why on its row. A
  save never drops one silently.
- **The Save path.** A settings draft holds `metrics`
  (`trackerForm.js#draftFromTracker`); the editor's model is
  `utils/metricForm.js`; `trackerDraft.js#buildFields` writes
  `cleanMetrics(list, { keepUnknown: true })` (trimmed names, unique keys in
  the lexicon's order, `field` and `over` only where the basis reads them,
  a missing aggregation implied and a missing period `all`, the goal
  reduced to its three keys; another client's unknown basis rides through),
  a blank name filled with `suggestedLabel`, and no `metrics` key when none
  are left (never `[]`); `settingsPatch` sends it only when it changed.
  Whatever moves the main goal's figures moves the targets too: a
  precision, a measure, a column's measure or key, a total
  (`trackerForm.js`), and How it's logged turning to yes or no or a rating
  drops them (`metricForm.js#metricsOnInputSwitch`).
- **Copies.** Duplicate and Track this too (`utils/trackerPage.js#foreignCopy`)
  keep the metrics. A challenge's cloneable template never carries them
  (`utils/challenge.js#TEMPLATE_KEYS` has no `metrics`), so a tracker joined
  by a clone (`joinChallengeByClone`) has none. `cleanMeasure` is untouched.
  Connecting an amount re-writes a target on the amount out of its base
  unit, as it does the main goal's (`hooks/useConnectionEditor.js`; counts
  keep theirs).
- **Nothing server side.** Metrics ride in the tracker record, which anyone
  can already read: the consumer, SQL, the AppView and the MCP server are
  unchanged, and someone else's tracker page works them out from the
  owner's entries read off their PDS (`hooks/useRemoteEntries.js`).
- **The main goal stays the only one** Home, check-ins, challenges, linked
  steps and auto-share read. A metric's target is a target on its own figure.
- **Visibility.** A metric is as visible as its tracker and as private as
  its most private input (§9).

## 9. Private fields (P8.3, D-26)

Added after Metrics; `docs/design/decisions.md` D-26 is the decision,
`src/utils/fieldPrivacy.js` the model (pure, frozen with `units.js`,
`figures.js` and `trackerMetrics.js`) and `scripts/check-private-fields.mjs`
the asserted contract; `docs/SPACES.md` "Private fields" has the spaces side.

- **`#field.visibility`** (dataset only, the last key of `#field`):
  `knownValues` `public`, `unlisted`, `private`, no default, absent = public
  (`ownFieldVisibility`). The challenge's and game's copies of `#field` never
  carry it (`validate-lexicons.js` asserts both); a challenge's template
  strips it (`stripForTemplate`), and so does Track this too
  (`trackerPage.js#foreignCopy`), while Duplicate keeps it. Effective
  visibility is never more visible than the tracker (`fieldVisibility`): an
  unlisted tracker's public column reads `unlisted`, and every column of a
  tracker in a space reads `private` and takes no value of its own. A
  number or time tracker has none. Writers set it only through
  `dataset.js#serializeFields(rows, { withVisibility: true })`, never as
  `public`, and the store's `cleanFieldPrivacy(substrate, record, { inSpace })`
  at every create and update only deletes keys (`public` or unknown, any in a
  space, any on another substrate).
- **The `entryPart` lexicon** (`app.ethogram.entryPart`,
  `TRACKER_COLLECTIONS.entryPart`, `fieldPrivacy.PART_COLLECTION`): a record,
  key `any`, required `entry` (at-uri: the public entry), `tracker` (at-uri:
  the public dataset), `fields` (at most 32 `app.ethogram.entry#fieldValue`
  refs) and `createdAt`; optional `updatedAt`, and (P8.6) optional `route`
  (a ref to `app.ethogram.entry#route`: a workout's private route,
  whole), after `fields`; a part holding only a route writes `fields: []`.
  Written only into the owner's personal space (`app.ethogram.personal`, skey `self`), with the public
  entry's rkey. The personal declaration's `collections` and
  `SPACE_COLLECTIONS[personal]` end with it; the group declaration never
  names it. The entry's own lexicon gained description notes only.
- **The leak rule.** The part names its entry and tracker; the entry never
  names its part. `partFor(entry, partFields, { did, trackerUri, now, prior })`
  builds the record, or null when there is nothing private or it would name a
  space record; `isPartRow(part, { did })` accepts only a part in a personal
  space naming a public entry with its own rkey.
- **The split** (`splitRow(tracker, fields, { partKeys })` → `{ entryFields,
  partFields }`). `addRow`, `editRow` and `deleteRow` write a form row, and
  two more re-put one as it was stored, never re-split: `restoreEntry` (Undo,
  a check-in's revert) puts back the public entry and then its part, and
  `setEntryVisibility` puts the stored public entry with its new visibility,
  its part untouched. An add or an edit splits the row: the entry gets the
  public and unlisted values, the part the private ones, by each column's
  visibility at write time; with no private column `entryFields` is the same
  array and no part is written, so a tracker with no private column writes
  byte-identical records. Both go through the
  outbox: the entry under `did::app.ethogram.entry::rkey`, the part under
  `did::<personal space>::app.ethogram.entryPart::rkey`
  (`enqueuePut(C.entryPart, rkey, part, space)`), where
  `trackerStore.privatePartSpace()` is the personal space URI, or null where
  spaces don't work here or it isn't made (the store never makes it:
  settings' Save and New tracker call `ensurePersonalSpace`). Where it is
  null, a private value is never written to the entry: the inputs are locked
  (`privateInputLocks`), and `addRow` leaves the value out with a toast.
- **Edits** (`resplitRow(tracker, fields, row, { writable })` → `{ entryFields,
  partFields, part: 'put' | 'delete' | 'keep' | 'none' }`) re-split a row by
  the current visibility. `writable` is true only when the personal space is
  known and the row carries its part or `state.partsAt` is set (the parts were
  read whole this session; never from the snapshot, and cleared by a public
  entry write refused for good until the next whole read); otherwise every private
  value and every key the part holds stays where it was. An edit that leaves
  no private value deletes the part. Rows already written keep where their
  values are until edited.
- **Backstops.** `enqueuePut` refuses a part bound anywhere but the personal
  space, and a public entry carrying a private column's value its stored
  entry didn't hold (`prior`); the flush drops a queued part bound elsewhere.
- **The join** (`joinEntryParts(entriesByTracker, parts, { did, trackers })`).
  `load()` reads the parts with the space data (`spaceService.loadSpaceBundle`
  → `parts`, only from a space declaring the collection; `mergeSpaceData` →
  `state.entryParts`, rows `{ uri, cid, rkey, space, value }`, persisted) and
  joins them by tracker and rkey after the outbox overlay. A joined row is `{
  ...entry, value: { ...entry.value, fields: <merged> }, part: { ...partRow,
  entryFields } }`; a row without a part has no `part` key. An orphan (a
  part whose entry isn't here) joins nothing and is never deleted for it
  (there is no sweep: its entry may still come, another device's Undo or
  an entry write on its way, and an orphan is private and read by
  nothing); a part whose tracker is gone is deleted after a whole load (a
  tracker the host still lists counts as present, even while its delete is
  queued here);
  malformed parts and space trackers are ignored; a row whose part is gone
  goes back to its public row. `publicValueOf(row)`, `publicRow(row)` and
  `unjoinRow(row)` give the stored records back: every re-put and every
  broadcast surface starts there.
- **Deletes.** `deleteRow` deletes a part only when the store holds it
  (joined into the row, or in `state.entryParts`) and remembers it with the
  row, so Undo puts both back; it never deletes blind, and neither does
  `importWorkouts`: a part the store doesn't hold (spaces off here, the
  parts not read this session, one made on another device since) is left
  where it is, an orphan kept and ignored, which joins this rkey's entry
  again if one is written. `deleteTracker` deletes every part naming it,
  orphans included, and blind deletes while `partsAt` is null (a tracker's
  delete has no Undo).
- **The drain** (`trackerStore#_drainOutbox`). The rule is never to lose a
  private value; a stale part (an old value left beside the entry the host
  still has) or an orphan is the accepted cost.
  - *Order* (`drainOrder`): a part op (put or delete) goes after every
    queued op on its public entry (same rkey) and, for a put, on the
    tracker it names; an area's part after its folder's; however old the
    part's op. The drain stops at a retried failure, so a part is never
    sent while the write it follows is unsent.
  - *One transaction* (`enqueueBatch`): a row's entry op and its part op
    (`addRow`, `editRow`, `deleteRow`, `restoreEntry`, `importWorkouts`,
    `deleteTracker`), an area's folder op and its part op (`createFolder`,
    `writeArea`, `deleteFolder`, `restoreArea`) are queued together, so a
    pass reads all of one write or none. An enqueue's read of the queue
    and its write, a pass's snapshot, and a refusal's decision each run
    whole under one lock per tab (`underOutboxLock`); a second tab isn't
    covered.
  - *`since`* (entry and folder ops): the stamp of the oldest write the op
    stands for that no pass has sent (its own, strictly later than the
    last stamped, or, when enqueue replaces a queued op under the same key
    that no pass in this tab has taken, `prev.since ?? prev.ts`), stored
    with the op. An op replacing one in a pass's snapshot (`_sent`), one
    whose request has left (`_tried`, kept when a pass stops at a retried
    failure, which may have landed; the ops after it are taken off
    `_sent`), or one this page didn't queue (`_queuedHere`, the ids
    `stampOps` stamped: an op from before a relaunch or a sign-out, or
    another tab's) starts its own. `_sent`, `_tried` and `_ambiguous` know
    this page's passes only: an op this page queued that a second tab's
    pass took, whenever that pass ran, still reads as unsent here.
  - *`versions`* (part ops): oldest first, each `{ tag, type, record? }`,
    the op's own type and record its newest. A version's tag is the
    `since` of the entry or folder op in the same enqueue, never inherited
    from the part op it replaces (its versions are kept); tag 0 for a part
    written alone, and for `host: true`, the part the host had when the op
    was first queued (the writer's `base`: the part the store held, null
    for none). `pruneVersions` keeps only what a refusal can still need:
    from the newest version tagged 0 or riding with a write this tab saw
    land (`_landed`), then the newest per write, none of a write this tab
    saw refused (`_refusedSince`). An op queued before versions reads as
    one version tagged `since ?? ts`.
  - *A refusal* (a 4xx) of a public entry or folder write, under the lock
    (`decideRefused`, `partDecision`), from the LIVE part op
    (`outbox.getOp`, not the pass's snapshot): its versions tagged at or
    after the refused op's `since`, and those of a write seen refused, go,
    and the refused op's write joins those seen refused (`_refusedSince`).
    A refused op that may have landed (`mayHaveLanded`: not in
    `_queuedHere`, or in `_ambiguous`, the ids whose request got no answer,
    a retried failure) is decided from `since + 1`: the versions tagged
    with its own `since` stay, counted as unsure, and its write is never
    added to `_refusedSince`. Of the rest, the newest tagged 0 or riding
    with a write seen landed is what the part should be; each later
    version rode with a write whose answer never came (it may have landed
    or not), so a later put's fields are merged over it (`mergePart`, an
    area's members likewise) and a later delete is skipped. The op is put back as that one version
    (tagged 0, a new id, in the pass's place for it, so it is sent this
    pass), deleted when nothing is left to send or that is the part the
    host had, and left as it is when nothing changed. When a newer write
    of that record is queued (it replaced the refused op in flight), the
    pass neither sends nor changes those part ops; the next pass orders
    them after that write, whose landing or refusal decides them. The
    decision is written before the refused op is deleted, with no early
    return between: a run stopped part-way (a sign-out, a closed tab, an
    outbox read or write that fails) leaves the refused op queued, so it
    is sent again, refused again and decided again, which changes nothing
    already decided. The refusal also clears `partsAt` (`folderPartsAt`
    for a folder) until a whole read, so no part is written blind from
    parts that may no longer be the host's; a decision that rewrites the
    part op to a put holds that record as the store's part (a row's joined
    into the row: `holdSentPart`), and one that drops or rewrites it marks
    the rkey (`_partsDecidedAway`), so an edit that leaves the part as held
    still queues it, until a load reads the parts.
  - *What remains*: a stale part (a value an unanswered write moved public
    or cleared, kept in the part too), a part merged column by column (a
    value from a write that may not have landed beside the host's entry)
    or an orphan, and no hard cap on a part op's `versions` (one more per
    round whose answer never came: a write sent with no answer, then an
    edit over it; and one more per relaunch or sign-in followed by an edit
    while the part op is queued); never a value lost to a refusal of its
    public write, but for a second tab on the same outbox whose pass took
    an op this page queued (whenever that pass ran), the part's own write
    refused for good (dropped, and a put said by the dropped-write toast,
    as any 4xx) and an outbox the browser evicts.
- **Audiences.** The owner reads joined rows. Someone else reads the entry
  less any private column's values (`viewerRows`) and a metric only when it
  reads no private input (`metricShownToOthers`). A broadcast surface reads
  the public value with only the columns whose own visibility is public
  (`broadcastFields`, `broadcastValue`, `broadcastRows`, `fieldOnBroadcast`,
  `metricOnBroadcast`, `goalOnBroadcast`). A total, a metric and a goal are
  as private as their most private input (`rollupVisibility`,
  `metricVisibility`, `goalVisibility`; the editor's
  `metricVisibilityWords`). A challenge can't count a private column or a
  total over one (`challengeCountProblem`; `compatibleTrackers` skips such a
  tracker, and `challengeProgressFor` gives a joined one a stopped status,
  `stopped: { code, key, label }`, indeterminate).
- **MCP** (`mcp/src/privacy.js`). The server reads and writes only the public
  repo: `list_trackers` adds `visibility: 'private', loggable: false` to a
  private column (`visibility: 'unlisted'` to an off-your-profile one, logged
  as usual), `log_row` throws on a value for a private column before writing
  anything, and `get_entries` returns only what the public entry holds and
  names a dataset's private columns in `privateFields`. A workout row's
  public route (P8.6) is returned as `route`, the stored polyline (Google's
  algorithm, precision 5, its ends already cut); a part's route never is.
- **Nothing server side.** The consumer, SQL and the AppView are unchanged:
  a part is in a permissioned repo and never on the firehose, so they only
  ever see the entry.

## 10. Workouts (P8.5 and P8.7, D-28)

Added after Private fields; `docs/design/decisions.md` D-28 is the decision
(a mode of the form kind, as Cricket is a mode of games), `src/utils/workout.js`
the model (pure; it imports only `scale.js`, `format.js`, `duration.js`,
`figures.js` and `units.js`, and is frozen with them, `trackerMetrics.js`,
`fieldPrivacy.js` and `areas.js`) and `scripts/check-workouts.mjs` the
asserted contract. Routes and GPX or FIT import (P8.6) are
under Routes, at the end.

- **The record.** A workout tracker is an `app.ethogram.dataset` with
  two optional properties after `inputMethod`: `entryMode` (`knownValues`
  `generic`, `workout`; default `generic`, absent = generic, as the game
  lexicon's `entryMode` is its own enum, `generic` and `cricket`) and
  `sport` (`knownValues` `run`, `ride`, `swim`, `walk`, `hike`, `row`).
  Both are open sets (no enum), and `validate-lexicons.js` asserts that,
  the dataset's default, the template's matching values and that no other
  tracker lexicon carries a `sport`. No new collection, no SQL, no consumer
  change.
- **`entryMode` is fixed at create** (`trackerForm.js#locksFor`, and the
  store's `updateTracker` keeps the stored value whatever a patch says, so a
  workout stays one and a plain form never becomes one). **The sport is
  editable**: it changes words, whether a row reads a pace or a speed, what
  a pace is per and what a cadence not yet logged counts, never a stored
  figure. `trackerDraft.js#buildFields` writes both, right after
  `inputMethod`, only when `config.entryMode` is `workout`; a sport matching
  `/^[a-z][a-z0-9-]{0,31}$/` rides through a save, so another client's
  value survives. `isWorkout(t)` is the one test (a store record, a value,
  a draft's `config.entryMode`, a feed item's holder; any substrate but
  `dataset` is never one), `sportOf(t)` the sport's words
  (`WORKOUT_FALLBACK` for one this app doesn't know).
- **The columns** are the known workout fields (`WORKOUT_FIELDS`, in
  `WORKOUT_KEYS` order), each optional, with fixed keys, types and units so
  metrics, imports and a companion app can find them: `distance` (number,
  `dimension` distance, `m` at scale 3), `moving` (duration, `s` at scale 0:
  whole seconds), `elevation` (number, `dimension` elevation, `m` at scale
  3), `hr` ("Average heart rate") and `hrMax` ("Maximum heart rate")
  (number, `bpm`, scale 0), `cadence` (number, the sport's `cadenceUnit`:
  `spm` for a run, a walk, a hike and a row, `rpm` for a ride, none offered
  for a swim) and `calories` (number, `kcal`). Each sport has its defaults
  (`defaultColumns`: a run distance, moving, elevation, hr; a ride those
  and cadence; a swim and a walk distance and moving; a hike distance,
  moving, elevation; a row distance, moving, hr). A workout's columns are
  turned on and off, never renamed or retyped, and take no custom columns
  and **no `rollups`** (its figures are P8.2 metrics). P8.3's `visibility`
  applies per column, heart rate included (absent = public); a new workout's
  heart rate is picked by its owner, never by default (D-35).
- **Metrics and the goal.** A new workout carries `defaultMetrics(sport)`:
  this week's distance (`field` `distance`, sum, week), the sport's pace
  this month (or a ride's speed: `ratio` of `distance` and `moving`, month),
  the longest (`distance`, max, all time) and this week's count. The goal
  is none by default; New tracker's Reach starts on
  `weeklyDistanceGoal(sport, system)` (a reach on `distance`, sum, this
  week, stored in metres at scale 3). `metricsForSport` re-words only
  untouched defaults when the sport changes, keeping their keys.
- **Entries are form rows**: `fields[]`, no `value`, a TID rkey, many a day
  (`addRow` unchanged). The entry lexicon's `startedAt` and `endedAt`
  (already there for time sessions and game matches) are carried by
  P8.6's imports; a manual log carries neither. `moving` is typed and read
  as a clock only in `utils/dataset.js`, gated on `isMovingField`.
- **Units.** A workout's distance column reads by its sport: a swim's and a
  row's in m or yd for every viewer by their system, the rest km or mi
  (`units.js#SPORT_DISTANCE_UNITS`, the same table as
  `SPORTS[*].distanceDisplay`); an owner's `unitOverride` still pins only
  the owner's view (D-25). A pace is per `paceDistanceFor` (km or mi; a
  swim's 100 m or 100 yd; a row's 500 m in both systems).
- **The challenge template.** The challenge lexicon's `#template` gains the
  same `entryMode` and `sport` after `inputMethod` (no default; its
  `fields` still never carry a column's `visibility`, as §9 has it). `challenge.js#templateFromTracker` writes them only for a
  workout, so a challenge made from a workout clones a workout:
  `joinChallengeByClone` writes the mode and a known sport, no `rollups`,
  and the sport's `defaultMetrics` (the template never carries metrics).
  Challenges on a workout are on-device self-progress, as on every form;
  XP per active day.
- **Copies.** Duplicate (`copyTracker`) and Track this too
  (`trackerPage.js#foreignCopy`) keep `entryMode` and `sport`. A workout is
  never connected (a form isn't connectable).
- **MCP** (`mcp/src/server.js`, `atproto.js`). `list_trackers` reports a
  workout's `entryMode` and `sport` (and its moving column as `unit: s`); `log_row` takes `distance` and `elevation` with a `unit` and
  `moving` in whole seconds, never converted.
- **Templates (P8.7).** `constants/onboardingPresets.js` gains
  `workout-run`, `workout-ride`, `workout-swim`, `workout-walk`,
  `workout-hike` and `workout-row` (substrate `dataset`, `entryMode`
  workout, the sport, its template name Running to Rowing, its default
  columns in preset shape and its default metrics, no goal; `buildPresetFields`
  makes them) and `cycling-maintenance` (a list composer, Bike maintenance);
  `constants/areaTemplates.js` gains `running` (`workout-run`,
  `athlete-rhr`, `gen-sleep`, `athlete-race`) and `cycling` (`workout-ride`,
  `athlete-rhr`, `gen-sleep`, `cycling-maintenance`) after the persona
  templates, `persona: null`, so first run never makes them.
- **Nothing server side.** The consumer, SQL and the AppView index a
  workout as the dataset it is; nothing reads the mode or the sport there.

### Routes (P8.6, D-28)

D-28 decisions 2 to 4. `src/utils/route.js` (the geometry, the trim, the
keys; pure, its only import `tid.js`) and `src/utils/routeParse.js` (the
GPX and FIT readers, `summarise`, `sourceIdOf`, `previewWorkouts`; pure,
its only import `route.js`) are the model, frozen with `workout.js`,
`fieldPrivacy.js`, `units.js`, `figures.js` and `trackerMetrics.js`;
`scripts/check-routes.mjs` is the asserted contract,
`scripts/check-workout-import.mjs` the import sheet's.
Everything that isn't a workout with routes writes exactly what it did.

- **`#routeSettings`** (the dataset lexicon): the record's optional
  `routes`, right after `sport`, an object requiring `visibility`
  (`knownValues` `public`, `private`; no enum, no default). Absent means
  off: a workout keeps no route until its owner turns routes on.
  `trackerDraft.js#buildFields` writes it last, only for a workout outside
  a space; the store's `workout.js#cleanRoutes(substrate, record, {
  inSpace })` at every create and update keeps it only on a workout
  outside a space, as exactly `{ visibility }`, and only deletes. A change
  applies to workouts written from then on; rows already written keep
  where their routes are. Duplicate keeps it; Track this too and a
  challenge's `#template` drop it (the template never carries it).
- **`#route`** (the entry lexicon): the record's optional `route`, right
  after `fields`, an object requiring `polyline` (Google's encoded
  polyline, precision 5, latitude first; maxLength 7,200, which is 600
  points at 12 characters each) with one other property, `trimmed`
  (integer, minimum 0: the metres cut from each end, present on a public
  route). The entryPart lexicon's `route` is a ref to it. Only the entry
  defines `#route`; no other tracker lexicon carries a route or
  `#routeSettings` (`validate-lexicons.js` asserts it).
- **The stored line** is `route.js#storedRoute(points, visibility)`, the
  only producer: Public is `{ polyline, trimmed: 500 }`. The points are
  read in time order (`inTimeOrder`), a point at exactly 0,0 taken as no
  position, and the bad fixes at either end are dropped (`despike`: a
  stale position, a fix before the GPS locked). The track is then cut 505
  m (the trim and a 5 m margin) along the path from each end, with a 5 m
  wander filter for a watch finding satellites at the door, then cut
  further until what is left is also that far, as the crow flies, from
  every point of the first and last 10 points and 30 s (`clearOfEnds`
  over `endMarks`; about 550 to 750 m in practice, as spec.md §6 says),
  simplified to at most 500 points (Douglas-Peucker, the tolerance raised
  until it fits) and checked again after encoding; null for a track too
  short to keep anything. A private space is `{ polyline }`, the whole
  track simplified. A track with no length keeps no route. The full track
  is never stored.
- **The split.** `fieldPrivacy.js#splitRow(tracker, fields, { route,
  partWritable })` adds exactly one of `entryRoute` (Public and trimmed),
  `partRoute` (private and the part writable) or `routeDropped` (`'off'`,
  `'space'`, `'untrimmed'`, `'invalid'`, `'unavailable'`); with no route
  it is exactly P8.3's. `partFor(…, { route })` puts a private route in
  the part (`fields: []` when it holds nothing else), `resplitRow` never
  deletes a part holding a route, and the join leaves the part's route on
  `row.part` (`routeOf`, the owner's reading). Every broadcast reader
  (`broadcastValue`, `broadcastRows`, `viewerRows`, `broadcastRoute`)
  drops a route unless routes are Public in effect and it is trimmed; the
  enqueue backstop is `refusesEntryRoute`.
- **Imports.** `routeParse.js#parseGpx` and `parseFit` read a file in memory
  (in a Web Worker, `services/routeParse.worker.js`, which hands back only
  previews: `previewWorkouts`), `summarise` gives the row's figures in
  base units and `workout.js#importFields` the columns the tracker has on.
  The rkey is `importRkey(sourceIdOf(parsed, workout), startedAt)`: a TID
  (`tid.js#tidFrom`) from the start's microseconds and a 10-bit clock id
  from the source id's hash, so the same workout always gets the same rkey,
  re-importing upserts and imports sort by start. `trackerStore#importWorkouts`
  writes each as `{ $type, tracker, trackerKind: 'dataset', date,
  startedAt, endedAt?, fields, route?, visibility, auto: true, backfill?,
  createdAt }` (`route.js#importTimes`: `createdAt` = `startedAt`;
  `backfill` when it started more than 48 h before the import, so an
  archive stays off the feeds), keeping a held row's note, title, photos
  and `backfill`, and its stored route where it is (a re-import never
  moves or deletes one); an rkey another tracker holds is skipped. No `value`, so
  challenges, metrics and goals read an import as any form row; a route is
  no figure.
- **XP.** An import is `auto`, so its day is worth half what a hand-logged
  row's is (D-46, `leveling.js#dayXp`), once per (tracker, day). A `backfill`
  import (one that started more than 48 h before it was imported, as a watch
  archive's) scores nothing, not even its active day. `leveling.js` and the
  `trackerapp_levels` view (`sql/035`) apply the same split, so the parity
  contract holds. Whether half is right is open for the owner (spec §10.31).
- **The AppView.** `sql/026_routes.sql` adds a nullable `route` text column
  to `trackerapp_entry_records` (the public route's polyline only), and the
  consumer's entry mapping promotes `route: record?.route?.polyline` (a
  string, else null). Apply 026 before the consumer that maps it
  (`docs/SETUP.md`). A private route is never in an entry, so never in the
  AppView.
- **MCP** (`mcp/src/atproto.js`). `get_entries` returns a workout row's
  public route as `route`, its polyline as stored; nothing else changes
  (`log_row` never writes a route).
- **The companion app** (planned, not built) writes the same records the
  same way: `docs/design/companion-app.md`.

## 11. Pace toward a goal (P9.2 and P9.3, D-30)

The record (additive, byte-identical across the five `#goal` copies;
`validate-lexicons.js` checks the parity, and that the challenge's own
`#goal` carries no checkpoints and no `countFrom`):

```jsonc
"goal": { …, "deadline": datetime, "startDate": datetime,
          "checkpoints": [ "#checkpoint", … ],     // at most 12
          "countFrom": "all" | "start" },          // P9.3; absent = all
"checkpoint": {
  "type": "object", "required": ["value"],
  "properties": {
    "value": { "type": "integer" },                 // the goal's own scale and unit
    "date":  { "type": "string", "format": "datetime" },  // with or without a deadline
    "name":  { "type": "string", "maxLength": 300, "maxGraphemes": 60 }
  }
}
```

- **Days.** `deadline`, `startDate` and a checkpoint's `date` are written
  as the day's noon UTC (`dates.js#dayStamp`, a full RFC3339 datetime per
  the writer contract), so the day is the same in every zone, and read
  back as a day by `dates.js#stampDay` (an older local-midnight stamp
  reads as the day it was written for).
- **Which goals.** A reach goal that builds over time
  (`goalPace.js#buildsOverTime`): a sum in all, a count (of entries, rows
  or matches), or a latest reading. Not a mean, a sum scoped to the
  current period, a per-day reading (a daily cadence or a counter's) unless
  it comes down, or a workout's moving time. The form writes `deadline`,
  `startDate`, `checkpoints` and `countFrom` only on those
  (`goalForm.js#formBuilds`; `countFrom` only on a sum or a count,
  `formCountsFrom`); `goalFromForm` drops them elsewhere, and keeps what
  it doesn't edit (a reach's `cadence`, a latest reading's `period`) while
  the shape it was read with is unchanged (`keptShape`).
- **Counting from the start** (`countFrom: 'start'`). The goal engine
  counts only entries on or after the start day (`goals.js#countFromDay`:
  `startDate`'s day, else the tracker's `createdAt`'s) in `deriveReach`
  and `goalSeriesDays`, so every reader of the goal's status agrees (the
  goal watcher, a linked step, auto-share's goal trigger, the page). Not
  on a latest reading or a sum scoped to the current period.
- **The plan** (`goalPace.js#goalPlan`, pure, derived, never stored): the
  start is the day it counts from, else `startDate`, else the tracker's
  `createdAt`, else its first entry; the baseline is where the goal's
  figure stood that day (0 counting from it; a sum before it, a reading on
  or before it). The pace line runs from the baseline at the start
  through each dated checkpoint (in date order; one whose day went by
  short of it through the figure that day) to the target at the
  deadline, or with no deadline to the last dated checkpoint (`end`); a
  dated point sits at the end of its day. Behind is short of the line
  today: a count against the line's figure rounded toward the start
  (whole numbers), anything else by more than a thousandth of the span.
  At this rate carries the rate since the start to the end once a tenth
  of the plan has gone (at least 3 days, at most 14), a count floored. A
  checkpoint is reached the first day the figure got there
  (`goals.js#goalSeriesDays`), missed when its date went by short of it.
- **Writers.** `startDate` is stamped when a deadline, a checkpoint or
  `countFrom` is first set and kept after. Start again and a copy
  (Duplicate, Track this too) rewrite the plan with
  `goalPace.js#restartedGoal`: the start today, or the day after a
  deadline gone by within 31 days; a deadline or a checkpoint's date a
  whole number of months from the old start stays so from the new one,
  any other moves by as many days, a checkpoint never past the moved
  deadline; Start again sets `countFrom: 'start'`
  on a sum or a count (`startAgainGoal`). A checkpoint's `value` moves
  with the goal's figures everywhere they move
  (`goalPace.js#mapGoalFigures`: a connection's re-scale, a measure's
  change); a checkpoint at or past the target, dated after the deadline
  or before the plan's start, or not past one dated before it, blocks
  Save (`goalPace.js#checkpointIssuesFor`, `checkpointProblem`,
  `trackerForm.js#CHECKPOINT_BLOCKER`).
- **Challenges** carry no checkpoints and no `countFrom` (a challenge
  counting a tracker's own goal drops both, `challenge.js`); their pace
  (`challengeView.js#paceLine`) counts the challenge's own window from
  nothing at its start.
- Nothing server side: the consumer, SQL, AppView and MCP are unchanged.
