// Builds a personalized "agent skill" — a self-contained Markdown document a
// user can hand to an AI agent (Claude, etc.) that explains how their tracker
// data is modeled and how to read and write it. It describes the user's own AT
// Protocol repo directly, so this app is not in the loop.
//
// The doc is personalized with the signed-in user's identity + their actual
// trackers, and it hard-codes the exact record schema, value scaling, and the
// deterministic entry rkey algorithm the app itself uses — so agent writes
// upsert onto the same records the app writes (one datapoint per number
// tracker/day, no duplicates; list/dataset entries append). Auth is kept to a
// brief, neutral note: any standard AT Protocol sign-in works, reads are public.
//
// The data model is substrate × input method × goal:
//   - substrate = the record collection (number | time | list | dataset | project),
//   - inputMethod = how a value is captured (a presentational flavor),
//   - goal = an optional embedded objective on the tracker record.
// This mirrors the app's own MCP server, whose tools are `log` (number, by
// inputMethod), `log_session` (time session append), `log_note` (list append),
// and `log_row` (dataset row append).
//
// Units (D-24): a measured tracker or column stores its dimension's base unit
// at a fixed scale, whatever unit its owner reads it in, which is what the MCP
// server enforces (mcp/src/units.js). Every unit, factor and scale printed
// here comes from utils/units.js, the source of truth; nothing is a hand table.
//
// Private columns (D-26, P8.3): a form column whose `visibility` is `private`
// keeps its values in my personal space, a record apart from the public
// entry, which the recipe here never writes (what an agent logs is public).
// So the doc tells the agent to leave such a column out, as the MCP server
// refuses one (mcp/src/privacy.js). It never prints the personal space's URI,
// a part's URI or the part's collection. An `unlisted` column is written as
// usual: its values are in the public entry. Every line about it is gated, so
// an account with no private column gets the document it always did.
//
// Workouts (D-28, P8.5): a workout is a dataset with `entryMode` workout and
// a `sport`, its columns the known workout fields. Its row in the table names
// both and says `moving` is whole seconds; nothing else in the document
// changes, so an account without a workout gets the document it always did.

import { NS, TRACKER_COLLECTIONS } from '../services/trackerService.js'
import { substrateOf, inputMethodOf } from '../constants/kinds.js'
import { isSpaceUri } from './spaceUri.js'
import { DIMENSIONS, DIMENSION_ORDER, UNITS, displayToStored, measureOfSpec, unitWords } from './units.js'
import { figureUnit, measureFor } from './figures.js'
import { typedPlaces } from './figureHelpers.js'
import { privateFieldKeys } from './fieldPrivacy.js'
import { isWorkout, storedSportOf } from './workout.js'
import { isReadOnly } from './limits.js'

// Substrates that keep `entry` records: `number` (one per day, deterministic
// rkey upsert), `time` (many clock sessions per day, TID rkey), `list` (many
// timestamped pages per day, TID rkey), and `dataset` (many structured rows
// per day, TID rkey). `project` is milestone-based, so it isn't part of the
// logging flow the agent skill covers.
const LOGGABLE_SUBSTRATES = ['number', 'time', 'list', 'dataset']

// Trackers an agent should be pointed at: loggable, not archived nor past the
// free limit (D-43), and not
// auto-tracked from a connected lexicon (those entries are owned by the app's
// sync — a hand-written entry would just get reconciled away). Connections are
// Number-only, so only `number` trackers can carry one. Never a tracker in a
// space: the recipe below writes public entries to the public repo, and a
// public record naming a space record's URI publishes the space (CLAUDE.md,
// the leak rule); the doc also calls every record world-readable.
const loggable = (t) => LOGGABLE_SUBSTRATES.includes(substrateOf(t)) && !isReadOnly(t) && !t.value?.connection
const inSpace = (t) => !!t.space || isSpaceUri(t.uri)

export function loggableTrackers(trackers = []) {
  return (trackers || []).filter((t) => loggable(t) && !inSpace(t))
}

// The trackers loggableTrackers leaves out only because they are in a space,
// so Agent access can say they aren't named rather than drop them silently.
export function spaceTrackersLeftOut(trackers = []) {
  return (trackers || []).filter((t) => loggable(t) && inSpace(t))
}

// ---- units (D-24) ----------------------------------------------------------
// A figure with no float noise: 1609.344, 0.277777777778.
const fig = (n) => String(Number(Number(n).toPrecision(12)))
// "metres (`m`)", or the id alone where it has no words ("`m/s`").
function baseWords(dim) {
  const w = unitWords(dim.base)
  return w && w !== dim.base ? `${w} (\`${dim.base}\`)` : `\`${dim.base}\``
}
// One unit to its base: "1 mi = 1609.344 m", or temperature's affine
// "°C = (°F − 32) ÷ 1.8".
function toBaseWords(unitId, base) {
  const u = UNITS[unitId]
  const zero = u.fromBase(0)
  if (Math.abs(u.toBase(0)) > 1e-9) return `${base} = (${unitId} − ${fig(zero)}) ÷ ${fig(u.fromBase(1) - zero)}`
  return `1 ${unitId} = ${fig(u.toBase(1))} ${base}`
}
// Every unit a dimension accepts, other than its base, to the base.
const conversions = (dim) => dim.units.filter((u) => u !== dim.base).map((u) => toBaseWords(u, dim.base))
// "2.5 mi → 4023360": an example in the unit the owner reads it in.
function example(measure, unit) {
  return `2.5 ${unit} → ${displayToStored(2.5, measure, { unit })}`
}

// How precisely its owner logs it (D-54), where they chose: an agent rounds
// what it is told as the app's own fields do.
function keptTo(t, opts = {}) {
  const places = typedPlaces(t, opts)
  if (places == null) return ''
  return `Round what I say to ${places === 0 ? 'a whole' : places === 1 ? 'one decimal of a' : 'two decimals of a'} ${figureUnit(t, { ...opts, owner: true })} first`
}

// What a measured number tracker stores, in one table cell.
function measuredGuidance(t, m) {
  const dim = DIMENSIONS[m.dimension]
  const reading = figureUnit(t, { owner: true })
  const kept = keptTo(t, { owner: true })
  const pin = m.override ? ` \`unitOverride\` (${m.override}) is only how I read it, never what is stored.` : ''
  return (
    `measures ${dim.label.toLowerCase()}: \`value\` = round(${dim.base} × ${10 ** dim.scale}), ${baseWords(dim)} at scale ${dim.scale}, whatever unit I say it in. ` +
    `Convert first: ${conversions(dim).join(', ')} (e.g. ${example(m, reading)}).${pin} ${kept ? `${kept}. ` : ''}` +
    'If a figure comes without a unit, ask which'
  )
}

// A dataset's measured columns, named: "`weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 kg → 25000".
function measuredColumns(t) {
  return (t.value?.fields || [])
    .filter((f) => f && f.key && measureFor(t, { field: f.key }))
    .map((f) => {
      const m = measureFor(t, { field: f.key })
      const dim = DIMENSIONS[m.dimension]
      const kept = keptTo(t, { field: f.key, owner: true })
      return `\`${f.key}\` measures ${dim.label.toLowerCase()}: ${baseWords(dim)} at scale ${dim.scale}, e.g. ${example(m, figureUnit(t, { field: f.key, owner: true }))}${kept ? `. ${kept}` : ''}`
    })
}

// The dataset section's note on measured columns, naming the account's own
// first one ("On Strength, `weight` measures weight: …"). The section's
// example row stays a free-text one, so an account with no measured column
// reads exactly as before and nothing there claims a column measures.
function measuredColumnNote(trackers) {
  for (const t of loggableTrackers(trackers)) {
    if (substrateOf(t) !== 'dataset') continue
    const [col] = measuredColumns(t)
    if (!col) continue
    const name = String(t.value?.name || '').trim() || '(unnamed)'
    return ` A \`number\` column with a \`dimension\` stores its
  base unit instead (the example above has none). On ${name}, ${col}
  (see Measured trackers and columns).`
  }
  return ''
}

// ---- private columns (D-26, P8.3) -----------------------------------------
/** The keys of a form's private columns, in schema order ([] for any other tracker, or one in a space). */
export function privateColumns(t) {
  return [...privateFieldKeys(t)]
}

// "`hr`", "`hr` and `spo2`", "`a`, `b` and `c`".
function keyList(keys) {
  const k = keys.map((x) => `\`${x}\``)
  return k.length <= 1 ? k.join('') : `${k.slice(0, -1).join(', ')} and ${k[k.length - 1]}`
}

// The table cell's clause for a form's private columns, or ''.
function privateGuidance(t) {
  const keys = privateColumns(t)
  if (!keys.length) return ''
  const one = keys.length === 1
  return `; ${keyList(keys)} ${one ? 'is' : 'are'} private: leave ${one ? 'it' : 'them'} out (the app keeps ${one ? 'its' : 'their'} values in my private space)`
}

// The account's first form with a private column, and that column's key (or null).
function firstPrivateColumn(trackers) {
  for (const t of loggableTrackers(trackers)) {
    if (substrateOf(t) !== 'dataset') continue
    const [key] = privateColumns(t)
    if (key) return { name: String(t.value?.name || '').trim() || '(unnamed)', key }
  }
  return null
}

// The dataset section's bullet on private columns, naming the account's
// first one ("On Ride, `hr` is private."), or '' when it has none.
function privateColumnNote(trackers) {
  const first = firstPrivateColumn(trackers)
  if (!first) return ''
  return `
- A column whose \`visibility\` is \`private\` keeps its values in my private
  space, apart from the entry: **never write it into an entry** (entries are
  public). Leave it out of \`fields\`. On ${first.name}, \`${first.key}\` is private.
  An \`unlisted\` column is written as usual (its values are still public data).`
}

// Reading my data's bullet on private columns, or ''.
function privateReadNote(trackers) {
  const first = firstPrivateColumn(trackers)
  if (!first) return ''
  return `
- **A private column** (one whose \`visibility\` is \`private\`, like
  \`${first.key}\` on ${first.name}): its values aren't in \`value.fields\`. The app
  keeps them in my private space, which these reads don't reach.`
}

// ---- workouts (D-28, P8.5) -------------------------------------------------
// A sport id as the document may print it (another client's too), else null.
const SPORT_ID_RE = /^[a-z][a-z0-9-]{0,31}$/

// The table cell's clause for a workout, or '' for any other tracker: "; a
// run workout (`entryMode` workout, `sport` run): `moving` is moving time in
// whole seconds (scale 0)". The `moving` half only when it has that column
// and it isn't private (privateGuidance names it then).
function workoutGuidance(t) {
  if (!isWorkout(t)) return ''
  const stored = storedSportOf(t)
  const sport = stored && SPORT_ID_RE.test(stored) ? stored : null
  const what = sport ? `a ${sport} workout (\`entryMode\` workout, \`sport\` ${sport})` : 'a workout (`entryMode` workout)'
  const moving = (t.value?.fields || []).find((f) => f && f.key === 'moving' && f.type === 'duration')
  const said = moving && !privateColumns(t).includes('moving')
  return `; ${what}${said ? ': `moving` is moving time in whole seconds (scale 0)' : ''}`
}

// The general paragraph: each dimension's base and scale, and every factor.
function measuredSection() {
  const groups = []
  for (const id of DIMENSION_ORDER) {
    const d = DIMENSIONS[id]
    const g = groups.find((x) => x.base === d.base && x.scale === d.scale)
    if (g) g.ids.push(id)
    else groups.push({ base: d.base, scale: d.scale, ids: [id] })
  }
  const bases = groups.map((g) => `${g.ids.map((id) => `\`${id}\``).join(' and ')}: \`${g.base}\` at scale ${g.scale}`).join('; ')
  const seen = new Set()
  const factors = []
  for (const id of DIMENSION_ORDER) {
    const d = DIMENSIONS[id]
    for (const u of d.units) {
      if (u === d.base || seen.has(u)) continue
      seen.add(u)
      factors.push(toBaseWords(u, d.base))
    }
  }
  const km = measureOfSpec({ dimension: 'distance' })
  return `### Measured trackers and columns

A number tracker with input \`value\`, or a dataset \`number\` column, can name
a \`dimension\`. Its figures are then **always stored in that dimension's base
unit at a fixed scale**, whatever unit I say them in, and the record's own
\`unit\` and \`scale\` already hold that base: ${bases}. Convert a figure to the
base first, then scale it (5 km is 5000 m → \`${displayToStored(5, km, { unit: 'km' })}\`): ${factors.join(', ')}.
\`unitOverride\` is only the unit I read it in, never what is stored. If I give
a figure without a unit, ask which.
`
}

// One-line description of what to write for a tracker's entry, so the agent
// knows what integer (or payload) to send. Branches on substrate, then — for
// the `number` substrate — on the input method that flavors it.
function valueGuidance(t) {
  const substrate = substrateOf(t)
  const v = t.value || {}

  if (substrate === 'time') {
    const cats = Array.isArray(v.categories) && v.categories.length > 0
    return `append a session (TID rkey); \`value\` = the duration in **whole seconds** (scale 0), with \`startedAt\`/\`endedAt\`${cats ? ' + optional `choice` (a category)' : ''}; see the time section`
  }
  if (substrate === 'list') {
    const choice = inputMethodOf(t) === 'choice'
    return `append a page (TID rkey); \`value\` is always \`1\` — the payload is \`note\`${choice ? ' / `choice`' : ' (+ optional `title`)'} (+ up to 4 images); see the list section`
  }
  if (substrate === 'dataset') {
    const measured = measuredColumns(t)
    return `append a row (TID rkey); **omit \`value\`** — the data goes in \`fields[]\`; see the dataset section${measured.length ? `; ${measured.join('; ')}` : ''}${privateGuidance(t)}${workoutGuidance(t)}`
  }

  // number substrate — flavored by inputMethod
  const input = inputMethodOf(t)
  if (input === 'toggle') {
    return 'use `1` to mark done today, `0` to clear it'
  }
  if (input === 'counter') {
    return "the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0)"
  }
  if (input === 'rating') {
    const r = v.rating || {}
    const lo = r.min ?? 1
    const hi = r.max ?? 5
    return `a plain integer from ${lo} to ${hi} (rating)`
  }
  // value → scaled integer; a measured one in its dimension's base unit (D-24)
  const m = measureFor(t)
  if (m) return measuredGuidance(t, m)
  const scale = v.scale || 0
  const unit = v.unit ? ` ${v.unit}` : ''
  const factor = 10 ** scale
  const example = scale > 0 ? `e.g. 2.5${unit} → ${Math.round(2.5 * factor)}` : `e.g. 7${unit} → 7`
  return scale > 0
    ? `scaled integer = round(value × ${factor}) (scale ${scale}${v.unit ? `, unit ${v.unit}` : ''}; ${example})`
    : `plain integer${unit ? ` in ${v.unit}` : ''} (${example})`
}

function trackerRows(trackers) {
  return loggableTrackers(trackers)
    .map((t) => {
      const name = (t.value?.name || '(unnamed)').replace(/\|/g, '\\|')
      const input = inputMethodOf(t) || '—'
      return `| ${name} | ${substrateOf(t)} | ${input} | \`${t.uri}\` | ${valueGuidance(t)} |`
    })
    .join('\n')
}

// The core instruction body (Markdown). `ctx` = { handle, did, pdsEndpoint, trackers }.
export function buildAgentInstructions(ctx = {}) {
  const handle = ctx.handle || 'your-handle'
  const did = ctx.did || 'did:plc:...'
  const pds = ctx.pdsEndpoint || null
  const rows = trackerRows(ctx.trackers || [])
  const measuredNote = measuredColumnNote(ctx.trackers || [])
  const privateNote = privateColumnNote(ctx.trackers || [])
  const privateRead = privateReadNote(ctx.trackers || [])
  const entryCollection = TRACKER_COLLECTIONS.entry

  const pdsLine = pds
    ? `- **PDS:** \`${pds}\``
    : `- **PDS:** resolve it from the DID (the DID doc's \`#atproto_pds\` service, via the PLC directory or \`.well-known/did.json\`).`

  return `# Working with my "${NS.split('.').slice(-1)}" data (\`${NS}.*\`)

I track habits, goals, and metrics as records in **my own AT Protocol repo**,
under the \`${NS}.*\` collections. This explains how that data is modeled so you
can help me read it and log to it. It's all standard \`com.atproto.repo.*\`
records — there's no third-party API.

## My repo

- **Handle:** \`${handle}\`
- **DID:** \`${did}\`
${pdsLine}

## Access

My records are **world-readable**, so you can list and fetch them without signing
in. **Writing** (logging, editing, deleting) needs an authenticated session for
my account — any standard AT Protocol sign-in works, and I'll take care of that.
Once you have an authenticated agent for \`${did}\`, every write below is a
\`com.atproto.repo.putRecord\` / \`deleteRecord\` call on my repo.

## The data model

The model has three axes: **substrate × input method × goal**.

- **Trackers** — the things I track. Each tracker is one record, and its
  **collection is its substrate**:
  - \`${TRACKER_COLLECTIONS.number}\` (**number**) — one number per day. An
    \`inputMethod\` field flavors *how* the number is captured: \`toggle\`
    (1/0 yes-no), \`counter\` (a tapped count), \`value\` (a scaled decimal +
    unit), or \`rating\` (a bounded integer, see the record's \`rating\` bounds).
    This is one collection — the old habit/target/average kinds are all
    \`number\` now.
  - \`${TRACKER_COLLECTIONS.time}\` (**time**) — a start/stop clock: many
    appended, timestamped sessions per day, each carrying its duration in
    **whole seconds**. \`inputMethod\` is \`clock\`. The record's optional
    \`categories\` array holds bucket labels a session's \`choice\` can pick from.
  - \`${TRACKER_COLLECTIONS.list}\` (**list**) — a running log: many appended,
    timestamped entries. \`inputMethod\` ∈ \`note\` / \`composer\` (title + body +
    images) / \`choice\` (pick from the tracker's \`vocabulary\`). This absorbs
    the old logbook.
  - \`${TRACKER_COLLECTIONS.dataset}\` (**dataset**) — a structured form/table:
    each entry is a row of multiple named \`fields\` (defined on the tracker
    record). \`inputMethod\` is \`form\`.
  - \`${TRACKER_COLLECTIONS.project}\` (**project**) — milestone-based; has **no**
    daily entries (skip it for logging). Progress lives in \`milestones\` on the
    record.
- **Entries** — the datapoints. All four loggable substrates write
  \`${entryCollection}\` records; the record's \`trackerKind\` field carries the
  **substrate** (\`number\` / \`time\` / \`list\` / \`dataset\`). How they key differs:
  - **number** → **one entry per (tracker, day)**, upserted onto a deterministic
    day rkey.
  - **time**, **list**, and **dataset** → **appended** entries with fresh TID
    rkeys (many per day).
- **Goals** — each tracker may carry an optional embedded \`goal\` on its own
  record (\`streak\` / \`reach\` / \`range\` / \`limit\`; absent = open, no goal).
  That's how progress is judged — you **don't** touch it when logging; you just
  write entries.

### My trackers

These are the trackers you can log to right now. **Use the exact \`tracker\`
AT-URI** — that's what links a datapoint to its tracker.

| Name | Substrate | Input | Tracker AT-URI | What to write |
| --- | --- | --- | --- | --- |
${rows || '| _(no manual trackers yet — create one in the app first)_ | | | | |'}

To refresh this list, \`listRecords\` each of \`${TRACKER_COLLECTIONS.number}\`,
\`${TRACKER_COLLECTIONS.time}\`, \`${TRACKER_COLLECTIONS.list}\`, and
\`${TRACKER_COLLECTIONS.dataset}\` in repo \`${did}\`.

## The entry record

A datapoint is a \`${entryCollection}\` record. The common shape:

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the tracker AT-URI from the table>",
  "trackerKind": "<number | time | list | dataset>",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": <integer — see the per-substrate rule below>,
  "visibility": "<copy from the parent tracker: public | unlisted>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

- **\`trackerKind\`** is the parent **substrate** (\`number\` / \`time\` / \`list\` /
  \`dataset\`), denormalized for cheap routing.
- **\`value\`** is an integer for **number** entries (see the per-input rule
  below) and the duration in **whole seconds** for **time** sessions. **list**
  entries always use \`1\`; **dataset** rows **omit \`value\` entirely** (the
  payload is \`fields\`).
- **\`date\`** is my **local** civil date (\`YYYY-MM-DD\`), not UTC.
- **\`visibility\`** copies the parent tracker's value (defaults to \`unlisted\`).
- **\`note\`** is optional for number entries (≤3000 graphemes); for list entries
  it's the **payload** (the text of the page).
- **\`choice\`** (optional) is the picked label for a \`choice\`-input list entry.
- **\`fields\`** (optional) is the array of per-column values for a **dataset**
  row — one \`#fieldValue\` per column.

### number entries — one per day (deterministic rkey)

For the **number** substrate the norm is **one datapoint per (tracker, date)**.
So that re-logging a day is an **upsert** rather than a duplicate, the record key
is derived from the tracker URI and the date — writing the same day again lands
on the same record:

\`rkey = base32(sha256("<trackerUri>|<YYYY-MM-DD>"))\` — lowercase RFC-4648 base32
(alphabet \`abcdefghijklmnopqrstuvwxyz234567\`), no padding, first **13** chars.

\`\`\`js
async function entryRkey(trackerUri, date) {
  const bytes = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(\`\${trackerUri}|\${date}\`)),
  )
  const A = 'abcdefghijklmnopqrstuvwxyz234567'
  let bits = 0, val = 0, out = ''
  for (const b of bytes) {
    val = (val << 8) | b; bits += 8
    while (bits >= 5) { out += A[(val >>> (bits - 5)) & 31]; bits -= 5 }
  }
  if (bits > 0) out += A[(val << (5 - bits)) & 31]
  return out.slice(0, 13)
}
\`\`\`

\`\`\`python
import hashlib, base64
def entry_rkey(tracker_uri: str, date: str) -> str:
    digest = hashlib.sha256(f"{tracker_uri}|{date}".encode()).digest()
    return base64.b32encode(digest).decode().lower().replace("=", "")[:13]
\`\`\`

The integer to store in \`value\` depends on the tracker's **inputMethod**:

- **toggle** → \`1\` for done, \`0\` to clear.
- **counter** → the day's count (a non-negative integer, scale 0); \`0\` clears it.
- **value** → \`round(realValue × 10^scale)\`, where \`scale\` (0–6) is a field on
  the tracker record; the table spells out each tracker's factor and unit.
- **rating** → a plain integer within the tracker's \`rating.min\`..\`rating.max\`.

Writing a day again replaces its **whole record**: \`getRecord\` it first, and
keep its \`note\` unless I give you a new one. Pass the \`cid\` you read as
\`swapRecord\`: a write refused with \`InvalidSwap\` met a change made since, so
read the day again.

To **clear a day**, \`deleteRecord\` that same deterministic rkey.

### time sessions — appended intervals (TID rkey, never the day rkey)

A **time** entry is one start/stop clock session — an appended record, not a
per-day upsert. Use a fresh **TID rkey** (like list/dataset below) so every
session creates a new record; a day can hold many. \`value\` is the duration in
**whole seconds** (an integer, scale 0), and the session's instants ride along
as ISO datetimes:

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the time tracker AT-URI>",
  "trackerKind": "time",
  "date": "<YYYY-MM-DD — the LOCAL day of startedAt>",
  "value": <duration in whole seconds, e.g. 1500 for 25 minutes>,
  "startedAt": "<ISO-8601 datetime the session started>",
  "endedAt": "<ISO-8601 datetime the session ended>",
  "choice": "<a label from the tracker's categories — optional>",
  "note": "<optional, ≤3000 graphemes>",
  "visibility": "<copy from the parent tracker>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

- \`date\` is **\`startedAt\`'s local civil day** — a session crossing midnight
  belongs wholly to the day it started (no splitting).
- \`choice\` (optional) files the session under one of the tracker record's
  \`categories\` labels; omit it for an uncategorized session.
- No \`title\`, \`images\`, or \`fields\` on time entries.

Editing a session = \`putRecord\` on **its existing rkey**; deleting =
\`deleteRecord\` on that rkey. Never use the deterministic day rkey.

### list entries — appended pages (TID rkey, never the day rkey)

A **list** entry is an appended page, not a per-day upsert. Use a fresh
**TID rkey** (the standard 13-char AT Protocol timestamp id — most SDKs expose
one, e.g. \`TID.nextStr()\` in \`@atproto/common-web\`) so every write creates a
new record, time-sortable in the repo listing. \`value\` is always \`1\` (keeps
count/streak math uniform); the content lives in \`note\`/\`title\`/\`choice\`:

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the list tracker AT-URI>",
  "trackerKind": "list",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": 1,
  "title": "<optional heading, ≤200 graphemes>",
  "note": "<the entry text, ≤3000 graphemes>",
  "choice": "<a label from the tracker's vocabulary — choice input only>",
  "images": [{ "image": "<blob ref from com.atproto.repo.uploadBlob>", "alt": "<optional>" }],
  "visibility": "<copy from the parent tracker>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

\`images\` is optional (up to 4). Each \`image\` is a blob ref returned by
\`com.atproto.repo.uploadBlob\` (image/*, ≤1MB each) — upload first, then embed
the ref. Before you upload a picture, here or on a dataset row, take out of the
file where it was taken (its EXIF location): anyone can download it.

For a \`choice\`-input list, set \`choice\` to one of the tracker record's
\`vocabulary\` labels (leave \`note\` empty unless adding free text).

Editing a page = \`putRecord\` on **its existing rkey**; deleting = \`deleteRecord\`
on that rkey. Never write a list page with the deterministic day rkey — it would
collide with (and overwrite) other pages logged that day.

### dataset rows — appended rows (TID rkey; omit \`value\`)

A **dataset** entry is a structured row: a fresh **TID rkey** append (like list),
but the payload is the \`fields\` array — one \`#fieldValue\` per column defined on
the tracker record's \`fields\`. **Do not set \`value\`** on a dataset entry
(omit the key entirely — a stray \`value\` corrupts sum-based rollups/leaderboards):

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the dataset tracker AT-URI>",
  "trackerKind": "dataset",
  "date": "<YYYY-MM-DD, my local civil date>",
  "fields": [
    { "key": "exercise", "choice": "Squat" },
    { "key": "reps",     "value": 5 },
    { "key": "weight",   "value": 1005 }
  ],
  "note": "<optional, ≤3000 graphemes>",
  "images": [{ "image": "<blob ref>", "alt": "<optional>" }],
  "visibility": "<copy from the parent tracker>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

Each \`#fieldValue\` sets **exactly one** of \`value\` / \`text\` / \`choice\`,
matching that column's \`type\` on the tracker record (\`fields[]\`):

- \`number\` / \`duration\` / \`rating\` / \`toggle\` columns → \`value\` (a scaled
  integer: \`round(real × 10^scale)\` using **that field's own \`scale\`**;
  toggle is 1/0).${measuredNote}
- \`text\` columns → \`text\`.
- \`choice\` columns → \`choice\` (one of the field's \`vocabulary\`).${privateNote}

Read the tracker record's \`fields\` first to learn each column's \`key\`, \`type\`,
\`scale\`, and \`vocabulary\`. Editing/deleting a row = \`putRecord\`/\`deleteRecord\`
on its existing rkey (never the day rkey).

${measuredSection()}
## Reading my data

- **List trackers:** \`listRecords\` the \`${TRACKER_COLLECTIONS.number}\`,
  \`${TRACKER_COLLECTIONS.time}\`, \`${TRACKER_COLLECTIONS.list}\`,
  \`${TRACKER_COLLECTIONS.dataset}\`, and \`${TRACKER_COLLECTIONS.project}\`
  collections in repo \`${did}\`.
- **Entries for a tracker:** \`listRecords\` the \`${entryCollection}\` collection
  and keep records whose \`value.tracker\` equals the tracker's AT-URI.
- **A specific number day:** \`getRecord\` with the deterministic rkey.
- **A dataset row's data** is in \`value.fields\`; **a list page's text** is in
  \`value.note\`/\`value.title\`/\`value.choice\`; **a time session's** duration is
  \`value.value\` (whole seconds) with \`value.startedAt\`/\`value.endedAt\` and an
  optional \`value.choice\` category.${privateRead}

## Logging a datapoint

**Number** (deterministic rkey → upsert):

\`\`\`js
// \`agent\` is any authenticated @atproto/api agent for my account.
await agent.com.atproto.repo.putRecord({
  repo: '${did}',
  collection: '${entryCollection}',
  rkey: await entryRkey(trackerUri, date),   // deterministic day rkey
  record,                                     // trackerKind: 'number'
})
\`\`\`

**Time / list / dataset** (fresh TID rkey → append):

\`\`\`js
await agent.com.atproto.repo.putRecord({
  repo: '${did}',
  collection: '${entryCollection}',
  rkey: TID.nextStr(),                        // fresh TID — one record per write
  record,                                     // trackerKind: 'time' | 'list' | 'dataset'
})
\`\`\`

To **clear a number day**, \`deleteRecord\` its deterministic rkey. To remove a
time session, list page, or dataset row, \`deleteRecord\` that record's own TID
rkey.

## Good to know

- **number:** one datapoint per tracker per day — always upsert with the
  deterministic rkey; never a random rkey, or you'll create duplicates.
- **time / list / dataset:** the opposite — always a fresh TID rkey, never the
  day rkey. Time sessions store the duration in whole seconds as \`value\`; list
  entries store \`value: 1\`; dataset rows **omit \`value\`** (data in \`fields\`).
- Dates are my **local** civil date (\`YYYY-MM-DD\`), not UTC.
- \`project\` trackers track progress with milestones inside the tracker record,
  not entries — don't write entries for them.
- Goals live embedded on the tracker record (\`goal\`), not on entries. Just log
  the data; the app derives streak/target/limit progress from it.
- Some number trackers auto-track from another collection (they're left out of
  the table above). The app owns those entries, so don't log to them by hand.
- All records are world-readable on the AT Protocol firehose. \`unlisted\` only
  keeps a tracker off this app's social surfaces — it is **not** encryption.

The full record schemas live in the app's source under \`lexicons/${NS}.*.json\`.
`
}

// Wraps the instructions as a Claude Code skill file (YAML frontmatter + body),
// so a user can drop it into ~/.claude/skills or a project's .claude/skills.
export function buildSkillFile(ctx = {}) {
  const handle = ctx.handle || 'your-handle'
  const frontmatter = [
    '---',
    'name: tracker-log',
    `description: Read and log numbers, timed sessions, lists, and structured datasets stored in ${handle}'s AT Protocol repo as ${NS}.* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.`,
    '---',
    '',
  ].join('\n')
  return frontmatter + buildAgentInstructions(ctx)
}
