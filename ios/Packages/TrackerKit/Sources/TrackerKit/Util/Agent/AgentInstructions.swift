// The instructions an AI agent needs to read and log this account's trackers
// itself (docs/ios/port/05-utils-trackers.md §2.34, vectors §5.16;
// `src/utils/agentInstructions.js`), as Markdown or as a Claude Code
// `SKILL.md`. The agent writes to the person's own repo: this app isn't in
// between.
//
// It names the trackers a hand logs: number, time, list and form, never an
// archived one, one that counts itself, or one in a space. The recipe writes
// public entries, and a public record naming a space record's URI publishes
// that space (the leak rule). A form's private column is named only so that
// the agent leaves it out; the space it is kept in and its part never are.
//
// PARITY. The text is the web's, byte for byte, and 05 §5.16 pins its hash:
// don't reflow it. The units in it come from the tables in `Units.swift`.

import Foundation

/// Whose instructions they are.
public struct AgentContext: Sendable, Hashable {
    public var handle: String?
    public var did: String?
    /// The account's host; nil when it isn't known, and the text then says
    /// how to find it.
    public var pdsEndpoint: String?
    public var trackers: [TrackerRef]
    /// The owner: a measured example is in the unit they read.
    public var viewer: UnitsViewer

    public init(handle: String? = nil, did: String? = nil, pdsEndpoint: String? = nil, trackers: [TrackerRef] = [],
                viewer: UnitsViewer) {
        self.handle = handle
        self.did = did
        self.pdsEndpoint = pdsEndpoint
        self.trackers = trackers
        self.viewer = viewer
    }
}

public enum AgentInstructions {
    // MARK: Which trackers

    /// A tracker whose entries a hand writes. A game's rounds and a project's
    /// steps aren't covered, nor one past the free limit (D-43).
    private static func isLoggable(_ t: TrackerRef) -> Bool {
        switch t.substrate {
        case .number, .time, .list, .dataset: !t.isReadOnly && !jsTruthy(t.value["connection"])
        case .game, .project, nil: false
        }
    }

    private static func isInSpace(_ t: TrackerRef) -> Bool {
        !(t.space ?? "").isEmpty || SpaceURI.isSpace(t.uri)
    }

    /// `loggableTrackers(trackers)`: the ones the instructions name.
    public static func loggableTrackers(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { isLoggable($0) && !isInSpace($0) }
    }

    /// `spaceTrackersLeftOut(trackers)`: the ones left out only because they
    /// are in a space, so Agent access can say so.
    public static func spaceTrackersLeftOut(_ trackers: [TrackerRef]) -> [TrackerRef] {
        trackers.filter { isLoggable($0) && isInSpace($0) }
    }

    /// `privateColumns(tracker)`: a form's private columns, in its order; none
    /// for any other tracker, or one in a space.
    public static func privateColumns(_ t: TrackerRef?) -> [String] { FieldPrivacy.privateFieldKeys(t) }

    // MARK: The document

    /// `buildAgentInstructions(ctx)`.
    public static func build(_ ctx: AgentContext) -> String {
        let handle = said(ctx.handle, or: "your-handle")
        let did = said(ctx.did, or: "did:plc:...")
        let trackers = loggableTrackers(ctx.trackers)
        let pdsLine = (ctx.pdsEndpoint ?? "").isEmpty
            ? "- **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`)."
            : "- **PDS:** `\(ctx.pdsEndpoint ?? "")`"
        let rows = trackers.isEmpty ? "| _(no manual trackers yet — create one in the app first)_ | | | | |"
            : trackers.map { row($0, ctx.viewer) }.joined(separator: "\n")
        let measuredNote = measuredColumnNote(trackers, ctx.viewer)
        let secret = firstPrivateColumn(trackers)
        let privateNote = secret.map(privateColumnNote) ?? ""
        let privateRead = secret.map(privateReadNote) ?? ""
        let ns = trackerNS
        let word = ns.split(separator: ".").last.map(String.init) ?? ns
        let entry = TrackerCollection.entry.nsid
        let number = TrackerCollection.number.nsid
        let time = TrackerCollection.time.nsid
        let list = TrackerCollection.list.nsid
        let dataset = TrackerCollection.dataset.nsid
        let project = TrackerCollection.project.nsid
        return #"""
# Working with my "\#(word)" data (`\#(ns).*`)

I track habits, goals, and metrics as records in **my own AT Protocol repo**,
under the `\#(ns).*` collections. This explains how that data is modeled so you
can help me read it and log to it. It's all standard `com.atproto.repo.*`
records — there's no third-party API.

## My repo

- **Handle:** `\#(handle)`
- **DID:** `\#(did)`
\#(pdsLine)

## Access

My records are **world-readable**, so you can list and fetch them without signing
in. **Writing** (logging, editing, deleting) needs an authenticated session for
my account — any standard AT Protocol sign-in works, and I'll take care of that.
Once you have an authenticated agent for `\#(did)`, every write below is a
`com.atproto.repo.putRecord` / `deleteRecord` call on my repo.

## The data model

The model has three axes: **substrate × input method × goal**.

- **Trackers** — the things I track. Each tracker is one record, and its
  **collection is its substrate**:
  - `\#(number)` (**number**) — one number per day. An
    `inputMethod` field flavors *how* the number is captured: `toggle`
    (1/0 yes-no), `counter` (a tapped count), `value` (a scaled decimal +
    unit), or `rating` (a bounded integer, see the record's `rating` bounds).
    This is one collection — the old habit/target/average kinds are all
    `number` now.
  - `\#(time)` (**time**) — a start/stop clock: many
    appended, timestamped sessions per day, each carrying its duration in
    **whole seconds**. `inputMethod` is `clock`. The record's optional
    `categories` array holds bucket labels a session's `choice` can pick from.
  - `\#(list)` (**list**) — a running log: many appended,
    timestamped entries. `inputMethod` ∈ `note` / `composer` (title + body +
    images) / `choice` (pick from the tracker's `vocabulary`). This absorbs
    the old logbook.
  - `\#(dataset)` (**dataset**) — a structured form/table:
    each entry is a row of multiple named `fields` (defined on the tracker
    record). `inputMethod` is `form`.
  - `\#(project)` (**project**) — milestone-based; has **no**
    daily entries (skip it for logging). Progress lives in `milestones` on the
    record.
- **Entries** — the datapoints. All four loggable substrates write
  `\#(entry)` records; the record's `trackerKind` field carries the
  **substrate** (`number` / `time` / `list` / `dataset`). How they key differs:
  - **number** → **one entry per (tracker, day)**, upserted onto a deterministic
    day rkey.
  - **time**, **list**, and **dataset** → **appended** entries with fresh TID
    rkeys (many per day).
- **Goals** — each tracker may carry an optional embedded `goal` on its own
  record (`streak` / `reach` / `range` / `limit`; absent = open, no goal).
  That's how progress is judged — you **don't** touch it when logging; you just
  write entries.

### My trackers

These are the trackers you can log to right now. **Use the exact `tracker`
AT-URI** — that's what links a datapoint to its tracker.

| Name | Substrate | Input | Tracker AT-URI | What to write |
| --- | --- | --- | --- | --- |
\#(rows)

To refresh this list, `listRecords` each of `\#(number)`,
`\#(time)`, `\#(list)`, and
`\#(dataset)` in repo `\#(did)`.

## The entry record

A datapoint is a `\#(entry)` record. The common shape:

```json
{
  "$type": "\#(entry)",
  "tracker": "<the tracker AT-URI from the table>",
  "trackerKind": "<number | time | list | dataset>",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": <integer — see the per-substrate rule below>,
  "visibility": "<copy from the parent tracker: public | unlisted>",
  "createdAt": "<current ISO-8601 datetime>"
}
```

- **`trackerKind`** is the parent **substrate** (`number` / `time` / `list` /
  `dataset`), denormalized for cheap routing.
- **`value`** is an integer for **number** entries (see the per-input rule
  below) and the duration in **whole seconds** for **time** sessions. **list**
  entries always use `1`; **dataset** rows **omit `value` entirely** (the
  payload is `fields`).
- **`date`** is my **local** civil date (`YYYY-MM-DD`), not UTC.
- **`visibility`** copies the parent tracker's value (defaults to `unlisted`).
- **`note`** is optional for number entries (≤3000 graphemes); for list entries
  it's the **payload** (the text of the page).
- **`choice`** (optional) is the picked label for a `choice`-input list entry.
- **`fields`** (optional) is the array of per-column values for a **dataset**
  row — one `#fieldValue` per column.

### number entries — one per day (deterministic rkey)

For the **number** substrate the norm is **one datapoint per (tracker, date)**.
So that re-logging a day is an **upsert** rather than a duplicate, the record key
is derived from the tracker URI and the date — writing the same day again lands
on the same record:

`rkey = base32(sha256("<trackerUri>|<YYYY-MM-DD>"))` — lowercase RFC-4648 base32
(alphabet `abcdefghijklmnopqrstuvwxyz234567`), no padding, first **13** chars.

```js
async function entryRkey(trackerUri, date) {
  const bytes = new Uint8Array(
    await crypto.subtle.digest('SHA-256', new TextEncoder().encode(`${trackerUri}|${date}`)),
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
```

```python
import hashlib, base64
def entry_rkey(tracker_uri: str, date: str) -> str:
    digest = hashlib.sha256(f"{tracker_uri}|{date}".encode()).digest()
    return base64.b32encode(digest).decode().lower().replace("=", "")[:13]
```

The integer to store in `value` depends on the tracker's **inputMethod**:

- **toggle** → `1` for done, `0` to clear.
- **counter** → the day's count (a non-negative integer, scale 0); `0` clears it.
- **value** → `round(realValue × 10^scale)`, where `scale` (0–6) is a field on
  the tracker record; the table spells out each tracker's factor and unit.
- **rating** → a plain integer within the tracker's `rating.min`..`rating.max`.

Writing a day again replaces its **whole record**: `getRecord` it first, and
keep its `note` unless I give you a new one. Pass the `cid` you read as
`swapRecord`: a write refused with `InvalidSwap` met a change made since, so
read the day again.

To **clear a day**, `deleteRecord` that same deterministic rkey.

### time sessions — appended intervals (TID rkey, never the day rkey)

A **time** entry is one start/stop clock session — an appended record, not a
per-day upsert. Use a fresh **TID rkey** (like list/dataset below) so every
session creates a new record; a day can hold many. `value` is the duration in
**whole seconds** (an integer, scale 0), and the session's instants ride along
as ISO datetimes:

```json
{
  "$type": "\#(entry)",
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
```

- `date` is **`startedAt`'s local civil day** — a session crossing midnight
  belongs wholly to the day it started (no splitting).
- `choice` (optional) files the session under one of the tracker record's
  `categories` labels; omit it for an uncategorized session.
- No `title`, `images`, or `fields` on time entries.

Editing a session = `putRecord` on **its existing rkey**; deleting =
`deleteRecord` on that rkey. Never use the deterministic day rkey.

### list entries — appended pages (TID rkey, never the day rkey)

A **list** entry is an appended page, not a per-day upsert. Use a fresh
**TID rkey** (the standard 13-char AT Protocol timestamp id — most SDKs expose
one, e.g. `TID.nextStr()` in `@atproto/common-web`) so every write creates a
new record, time-sortable in the repo listing. `value` is always `1` (keeps
count/streak math uniform); the content lives in `note`/`title`/`choice`:

```json
{
  "$type": "\#(entry)",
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
```

`images` is optional (up to 4). Each `image` is a blob ref returned by
`com.atproto.repo.uploadBlob` (image/*, ≤1MB each) — upload first, then embed
the ref. Before you upload a picture, here or on a dataset row, take out of the
file where it was taken (its EXIF location): anyone can download it.

For a `choice`-input list, set `choice` to one of the tracker record's
`vocabulary` labels (leave `note` empty unless adding free text).

Editing a page = `putRecord` on **its existing rkey**; deleting = `deleteRecord`
on that rkey. Never write a list page with the deterministic day rkey — it would
collide with (and overwrite) other pages logged that day.

### dataset rows — appended rows (TID rkey; omit `value`)

A **dataset** entry is a structured row: a fresh **TID rkey** append (like list),
but the payload is the `fields` array — one `#fieldValue` per column defined on
the tracker record's `fields`. **Do not set `value`** on a dataset entry
(omit the key entirely — a stray `value` corrupts sum-based rollups/leaderboards):

```json
{
  "$type": "\#(entry)",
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
```

Each `#fieldValue` sets **exactly one** of `value` / `text` / `choice`,
matching that column's `type` on the tracker record (`fields[]`):

- `number` / `duration` / `rating` / `toggle` columns → `value` (a scaled
  integer: `round(real × 10^scale)` using **that field's own `scale`**;
  toggle is 1/0).\#(measuredNote)
- `text` columns → `text`.
- `choice` columns → `choice` (one of the field's `vocabulary`).\#(privateNote)

Read the tracker record's `fields` first to learn each column's `key`, `type`,
`scale`, and `vocabulary`. Editing/deleting a row = `putRecord`/`deleteRecord`
on its existing rkey (never the day rkey).

\#(measuredSection())
## Reading my data

- **List trackers:** `listRecords` the `\#(number)`,
  `\#(time)`, `\#(list)`,
  `\#(dataset)`, and `\#(project)`
  collections in repo `\#(did)`.
- **Entries for a tracker:** `listRecords` the `\#(entry)` collection
  and keep records whose `value.tracker` equals the tracker's AT-URI.
- **A specific number day:** `getRecord` with the deterministic rkey.
- **A dataset row's data** is in `value.fields`; **a list page's text** is in
  `value.note`/`value.title`/`value.choice`; **a time session's** duration is
  `value.value` (whole seconds) with `value.startedAt`/`value.endedAt` and an
  optional `value.choice` category.\#(privateRead)

## Logging a datapoint

**Number** (deterministic rkey → upsert):

```js
// `agent` is any authenticated @atproto/api agent for my account.
await agent.com.atproto.repo.putRecord({
  repo: '\#(did)',
  collection: '\#(entry)',
  rkey: await entryRkey(trackerUri, date),   // deterministic day rkey
  record,                                     // trackerKind: 'number'
})
```

**Time / list / dataset** (fresh TID rkey → append):

```js
await agent.com.atproto.repo.putRecord({
  repo: '\#(did)',
  collection: '\#(entry)',
  rkey: TID.nextStr(),                        // fresh TID — one record per write
  record,                                     // trackerKind: 'time' | 'list' | 'dataset'
})
```

To **clear a number day**, `deleteRecord` its deterministic rkey. To remove a
time session, list page, or dataset row, `deleteRecord` that record's own TID
rkey.

## Good to know

- **number:** one datapoint per tracker per day — always upsert with the
  deterministic rkey; never a random rkey, or you'll create duplicates.
- **time / list / dataset:** the opposite — always a fresh TID rkey, never the
  day rkey. Time sessions store the duration in whole seconds as `value`; list
  entries store `value: 1`; dataset rows **omit `value`** (data in `fields`).
- Dates are my **local** civil date (`YYYY-MM-DD`), not UTC.
- `project` trackers track progress with milestones inside the tracker record,
  not entries — don't write entries for them.
- Goals live embedded on the tracker record (`goal`), not on entries. Just log
  the data; the app derives streak/target/limit progress from it.
- Some number trackers auto-track from another collection (they're left out of
  the table above). The app owns those entries, so don't log to them by hand.
- All records are world-readable on the AT Protocol firehose. `unlisted` only
  keeps a tracker off this app's social surfaces — it is **not** encryption.

The full record schemas live in the app's source under `lexicons/\#(ns).*.json`.

"""#
    }

    /// `buildSkillFile(ctx)`: the same as a Claude Code skill, with its front
    /// matter first.
    public static func skillFile(_ ctx: AgentContext) -> String {
        let handle = said(ctx.handle, or: "your-handle")
        return """
        ---
        name: tracker-log
        description: Read and log numbers, timed sessions, lists, and structured datasets stored in \(handle)'s AT Protocol repo as \(trackerNS).* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.
        ---

        """ + build(ctx)
    }

    // MARK: A tracker's row

    private static func row(_ t: TrackerRef, _ viewer: UnitsViewer) -> String {
        var name = String.UnicodeScalarView()
        for u in (Analytics.truthyString(t.value["name"]) ?? "(unnamed)").unicodeScalars {
            if u == "|" { name.append("\\") }
            name.append(u)
        }
        let input = Analytics.truthyString(t.value["inputMethod"]) ?? "—"
        return "| \(String(name)) | \(t.substrate?.rawValue ?? "") | \(input) | `\(t.uri)` | \(valueGuidance(t, viewer)) |"
    }

    /// `valueGuidance(t)`: what an entry of it holds.
    private static func valueGuidance(_ t: TrackerRef, _ viewer: UnitsViewer) -> String {
        let v = t.value
        let input = v["inputMethod"]?.stringValue
        switch t.substrate {
        case .time:
            let categories = !(v["categories"]?.arrayValue ?? []).isEmpty
            return "append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with "
                + "`startedAt`/`endedAt`\(categories ? " + optional `choice` (a category)" : ""); see the time section"
        case .list:
            let payload = input == "choice" ? " / `choice`" : " (+ optional `title`)"
            return "append a page (TID rkey); `value` is always `1` — the payload is `note`\(payload) (+ up to 4 images); "
                + "see the list section"
        case .dataset:
            let measured = measuredColumns(t, viewer).map { "; \($0)" }.joined()
            return "append a row (TID rkey); **omit `value`** — the data goes in `fields[]`; see the dataset section"
                + measured + privateGuidance(t) + workoutGuidance(t)
        default: break
        }
        switch input {
        case "toggle": return "use `1` to mark done today, `0` to clear it"
        case "counter": return "the day's count — a non-negative integer (e.g. 1, 2, 3…); `0` clears it (scale 0)"
        case "rating":
            let rating = v["rating"]?.objectValue ?? [:]
            func bound(_ key: String, _ fallback: Int) -> String {
                Units.isNullish(rating[key]) ? String(fallback) : jsString(rating[key])
            }
            return "a plain integer from \(bound("min", 1)) to \(bound("max", 5)) (rating)"
        default: break
        }
        if let measure = Figures.measureFor(FigureHolder(t)) { return measuredGuidance(t, measure, viewer) }
        let unit = Analytics.truthyString(v["unit"])
        let words = unit.map { " \($0)" } ?? ""
        let scale = jsNumber(jsTruthy(v["scale"]) ? v["scale"] : .int(0))
        guard scale > 0 else { return "plain integer\(unit.map { " in \($0)" } ?? "") (e.g. 7\(words) → 7)" }
        let factor = pow(10, scale)
        return "scaled integer = round(value × \(jsNumberString(factor))) (scale \(jsNumberString(scale))"
            + "\(unit.map { ", unit \($0)" } ?? ""); e.g. 2.5\(words) → \(jsNumberString(jsRound(2.5 * factor))))"
    }

    // MARK: Units (D-24)

    /// `fig(n)`: a factor with no float noise: 1609.344, 0.277777777778.
    private static func figure(_ n: Double) -> String { jsNumberString(jsPrecision(n, 12)) }

    /// "metres (`m`)"; the id alone where it has no words ("`m/s`").
    private static func baseWords(_ d: MeasureDimension) -> String {
        let words = Units.unitWords(d.base)
        return words == d.base ? "`\(d.base)`" : "\(words) (`\(d.base)`)"
    }

    /// "1 mi = 1609.344 m"; a temperature's "°C = (°F − 32) ÷ 1.8".
    private static func toBaseWords(_ unit: MeasureUnit, _ base: String) -> String {
        guard abs(unit.toBase(0)) > 1e-9 else { return "1 \(unit.rawValue) = \(figure(unit.toBase(1))) \(base)" }
        let zero = unit.fromBase(0)
        return "\(base) = (\(unit.rawValue) − \(figure(zero))) ÷ \(figure(unit.fromBase(1) - zero))"
    }

    /// "2.5 mi → 4023360".
    private static func example(_ m: Measure, _ unit: String, _ viewer: UnitsViewer) -> String {
        let stored = Units.displayToStored(2.5, m, FigureOpts(unit: MeasureUnit.named(unit)), viewer: viewer)
        return "2.5 \(unit) → \(stored.map(String.init) ?? "null")"
    }

    private static func measuredGuidance(_ t: TrackerRef, _ m: Measure, _ viewer: UnitsViewer) -> String {
        let d = m.dimension
        let reading = Figures.figureUnit(FigureHolder(t), FigureOpts(owner: true), viewer: viewer)
        let pin = m.override.map { " `unitOverride` (\($0.rawValue)) is only how I read it, never what is stored." } ?? ""
        let factors = d.units.filter { $0.rawValue != d.base }.map { toBaseWords($0, d.base) }.joined(separator: ", ")
        return "measures \(d.label.lowercased()): `value` = round(\(d.base) × \(jsNumberString(Scale.pow10[d.scale]))), "
            + "\(baseWords(d)) at scale \(d.scale), whatever unit I say it in. "
            + "Convert first: \(factors) (e.g. \(example(m, reading, viewer))).\(pin) "
            + "If a figure comes without a unit, ask which"
    }

    /// "`weight` measures weight: grams (`g`) at scale 1, e.g. 2.5 kg → 25000",
    /// for each column that measures.
    private static func measuredColumns(_ t: TrackerRef, _ viewer: UnitsViewer) -> [String] {
        let holder = FigureHolder(t)
        return (t.value["fields"]?.arrayValue ?? []).compactMap { field in
            guard let key = field.objectValue?["key"]?.stringValue, !key.isEmpty else { return nil }
            let opts = FigureOpts(field: .column(key), owner: true)
            guard let m = Figures.measureFor(holder, opts) else { return nil }
            let d = m.dimension
            return "`\(key)` measures \(d.label.lowercased()): \(baseWords(d)) at scale \(d.scale), "
                + "e.g. \(example(m, Figures.figureUnit(holder, opts, viewer: viewer), viewer))"
        }
    }

    private static func name(_ t: TrackerRef) -> String {
        let own = JSText.trim(Analytics.truthyString(t.value["name"]) ?? "")
        return own.isEmpty ? "(unnamed)" : own
    }

    /// The dataset section's note, naming the account's own first measured
    /// column; "" with none, so that section reads as it always did.
    private static func measuredColumnNote(_ trackers: [TrackerRef], _ viewer: UnitsViewer) -> String {
        for t in trackers where t.substrate == .dataset {
            guard let column = measuredColumns(t, viewer).first else { continue }
            return " A `number` column with a `dimension` stores its\n  base unit instead (the example above has none). "
                + "On \(name(t)), \(column)\n  (see Measured trackers and columns)."
        }
        return ""
    }

    /// Each dimension's base and scale, and every factor.
    private static func measuredSection() -> String {
        struct Base { var base: String; var scale: Int; var ids: [String] }
        var groups: [Base] = []
        var seen: Set<MeasureUnit> = []
        var factors: [String] = []
        for d in MeasureDimension.pickerOrder {
            if let i = groups.firstIndex(where: { $0.base == d.base && $0.scale == d.scale }) {
                groups[i].ids.append("`\(d.rawValue)`")
            } else {
                groups.append(Base(base: d.base, scale: d.scale, ids: ["`\(d.rawValue)`"]))
            }
            for unit in d.units where unit.rawValue != d.base && seen.insert(unit).inserted {
                factors.append(toBaseWords(unit, d.base))
            }
        }
        let bases = groups.map { "\($0.ids.joined(separator: " and ")): `\($0.base)` at scale \($0.scale)" }
        let km = toStored(MeasureUnit.km.toBase(5), scale: MeasureDimension.distance.scale) ?? 0
        return """
        ### Measured trackers and columns

        A number tracker with input `value`, or a dataset `number` column, can name
        a `dimension`. Its figures are then **always stored in that dimension's base
        unit at a fixed scale**, whatever unit I say them in, and the record's own
        `unit` and `scale` already hold that base: \(bases.joined(separator: "; ")). Convert a figure to the
        base first, then scale it (5 km is 5000 m → `\(km)`): \(factors.joined(separator: ", ")).
        `unitOverride` is only the unit I read it in, never what is stored. If I give
        a figure without a unit, ask which.

        """
    }

    // MARK: Private columns (D-26)

    /// "`hr`", "`hr` and `spo2`", "`a`, `b` and `c`".
    private static func keyList(_ keys: [String]) -> String {
        let ticked = keys.map { "`\($0)`" }
        guard ticked.count > 1 else { return ticked.first ?? "" }
        return "\(ticked.dropLast().joined(separator: ", ")) and \(ticked[ticked.count - 1])"
    }

    private static func privateGuidance(_ t: TrackerRef) -> String {
        let keys = privateColumns(t)
        guard !keys.isEmpty else { return "" }
        return keys.count == 1
            ? "; \(keyList(keys)) is private: leave it out (the app keeps its values in my private space)"
            : "; \(keyList(keys)) are private: leave them out (the app keeps their values in my private space)"
    }

    /// The account's first form with a private column, and that column.
    private static func firstPrivateColumn(_ trackers: [TrackerRef]) -> (name: String, key: String)? {
        for t in trackers where t.substrate == .dataset {
            if let key = privateColumns(t).first { return (name(t), key) }
        }
        return nil
    }

    private static func privateColumnNote(_ first: (name: String, key: String)) -> String {
        "\n" + """
        - A column whose `visibility` is `private` keeps its values in my private
          space, apart from the entry: **never write it into an entry** (entries are
          public). Leave it out of `fields`. On \(first.name), `\(first.key)` is private.
          An `unlisted` column is written as usual (its values are still public data).
        """
    }

    private static func privateReadNote(_ first: (name: String, key: String)) -> String {
        "\n" + """
        - **A private column** (one whose `visibility` is `private`, like
          `\(first.key)` on \(first.name)): its values aren't in `value.fields`. The app
          keeps them in my private space, which these reads don't reach.
        """
    }

    // MARK: Workouts (D-28)

    /// "; a run workout (`entryMode` workout, `sport` run): `moving` is moving
    /// time in whole seconds (scale 0)": the last part only for a moving time
    /// it has and that isn't private.
    private static func workoutGuidance(_ t: TrackerRef) -> String {
        guard Workout.isWorkout(t) else { return "" }
        let sport = Workout.storedSportOf(t).flatMap { isSportId($0) ? $0 : nil }
        let what = sport.map { "a \($0) workout (`entryMode` workout, `sport` \($0))" } ?? "a workout (`entryMode` workout)"
        let moving = (t.value["fields"]?.arrayValue ?? []).contains {
            Units.isString($0.objectValue?["key"], "moving") && Units.isString($0.objectValue?["type"], "duration")
        }
        let said = moving && !privateColumns(t).contains("moving")
        return "; \(what)\(said ? ": `moving` is moving time in whole seconds (scale 0)" : "")"
    }

    /// A sport's id as the text may print it, another client's too:
    /// `/^[a-z][a-z0-9-]{0,31}$/`.
    private static func isSportId(_ s: String) -> Bool {
        let bytes = Array(s.utf8)
        guard (1...32).contains(bytes.count), (0x61...0x7A).contains(bytes[0]) else { return false }
        return bytes.allSatisfy { (0x61...0x7A).contains($0) || (0x30...0x39).contains($0) || $0 == 0x2D }
    }

    private static func said(_ s: String?, or fallback: String) -> String {
        guard let s, !s.isEmpty else { return fallback }
        return s
    }
}
