import Foundation

// utils/agentInstructions.js (05 §2.34, §5.16): the Markdown a person hands
// an AI agent so it can read their tracker data and log to it, written
// straight against their own AT Protocol repo (this app is not in between),
// and the same text as a Claude Code skill file (`SKILL.md`). Settings'
// Agent access sheet copies one and offers the other (13).
//
// The document is byte-exact: §5.16 pins its length and SHA-256. The body
// is the JS template literal as one raw string, so its backticks and the
// JS sample's literal `${trackerUri}` need no escaping; `\#(…)` are the
// template's own interpolations. Do not reflow it.
//
// It names only trackers an agent may log to by hand, and never one in a
// space (the leak rule: the recipe writes public records naming the
// tracker's URI). 22's LogCatalog keeps space trackers and does not call
// this (00 C-104).

/// `ctx` of `buildAgentInstructions`: who the document is for and what they
/// track. A nil or empty `handle` reads `your-handle`, a nil or empty `did`
/// `did:plc:...`, and with no `pdsEndpoint` the document says how to find
/// the PDS from the DID (the sheet resolves it when it opens, best effort).
public struct AgentContext: Sendable, Hashable {
    public var handle: String?
    public var did: String?
    public var pdsEndpoint: String?
    public var trackers: [TrackerRef]

    public init(handle: String? = nil, did: String? = nil, pdsEndpoint: String? = nil, trackers: [TrackerRef] = []) {
        self.handle = handle
        self.did = did
        self.pdsEndpoint = pdsEndpoint
        self.trackers = trackers
    }
}

public enum AgentInstructions {
    /// LOGGABLE_SUBSTRATES: the substrates that keep `entry` records. A game
    /// and a project are not part of the logging the document covers.
    public static let loggableSubstrates: [Substrate] = [.number, .time, .list, .dataset]

    /// loggableTrackers: the trackers the document names, in the order
    /// given: loggable (see `loggable`) and not in a space.
    ///
    /// `healthDevice` is this device's Apple Health state (00 C-8): a
    /// tracker Apple Health fills in is left out as a connected one is,
    /// and a sensitive type's link is only in the device's file. Pass nil
    /// where there is none.
    public static func loggableTrackers(_ trackers: [TrackerRef], healthDevice: HealthDeviceState?) -> [TrackerRef] {
        trackers.filter { loggable($0, healthDevice) && !inSpace($0) }
    }

    /// spaceTrackersLeftOut: the trackers `loggableTrackers` leaves out only
    /// because they are in a space, so the sheet can say they aren't named.
    /// An archived or connected space tracker is left out anyway and is not
    /// here.
    public static func spaceTrackersLeftOut(_ trackers: [TrackerRef], healthDevice: HealthDeviceState?) -> [TrackerRef] {
        trackers.filter { loggable($0, healthDevice) && inSpace($0) }
    }

    /// buildAgentInstructions: the document, ending in a newline.
    public static func build(_ ctx: AgentContext, healthDevice: HealthDeviceState?) -> String {
        let handle = truthy(ctx.handle) ?? "your-handle"
        let did = truthy(ctx.did) ?? "did:plc:..."
        let pdsLine = truthy(ctx.pdsEndpoint).map { "- **PDS:** `\($0)`" }
            ?? "- **PDS:** resolve it from the DID (the DID doc's `#atproto_pds` service, via the PLC directory or `.well-known/did.json`)."
        let rows = trackerRows(ctx.trackers, healthDevice)
        return document(
            handle: handle, did: did, pdsLine: pdsLine,
            table: rows.isEmpty ? "| _(no manual trackers yet \u{2014} create one in the app first)_ | | | | |" : rows)
    }

    /// buildSkillFile: the document under a Claude Code skill's front matter
    /// (`name`, `description`), for `~/.claude/skills` or a project's
    /// `.claude/skills`. The body's title is its fifth line.
    public static func skillFile(_ ctx: AgentContext, healthDevice: HealthDeviceState?) -> String {
        let handle = truthy(ctx.handle) ?? "your-handle"
        let frontMatter = [
            "---",
            "name: tracker-log",
            "description: Read and log numbers, timed sessions, lists, and structured datasets stored in \(handle)'s AT Protocol repo as \(trackerNS).* records. Use when asked to log a habit, record a value, mark something done, log time spent, add a log entry, fill in a form/row, or check tracker progress.",
            "---",
            "",
        ].joined(separator: "\n")
        return frontMatter + build(ctx, healthDevice: healthDevice)
    }

    // MARK: Which trackers

    /// `loggable(t)`: a loggable substrate, not archived, and not filling
    /// itself in. The JS's `!t.value?.connection` reads any connection
    /// object, one without a collection too; `logsItself` adds a tracker
    /// whose Apple Health link reads (00 C-8): an agent's hand entry would
    /// be reconciled away, or count as a hand-logged day over Health's.
    static func loggable(_ t: TrackerRef, _ healthDevice: HealthDeviceState?) -> Bool {
        guard let substrate = t.substrate, loggableSubstrates.contains(substrate) else { return false }
        return !jsTruthy(t.value["archivedAt"]) && !jsTruthy(t.value["connection"])
            && !Connections.logsItself(t, device: healthDevice?.trackers[t.uri])
    }

    /// `inSpace(t)`: `!!t.space || isSpaceUri(t.uri)`.
    static func inSpace(_ t: TrackerRef) -> Bool {
        truthy(t.space) != nil || SpaceURI.isSpace(t.uri)
    }

    // MARK: The table

    /// trackerRows: one table row a tracker, joined with newlines; `""`
    /// for none. A `|` in a name is escaped as `\|` so it cannot end a cell;
    /// a tracker with no input method reads `—`.
    static func trackerRows(_ trackers: [TrackerRef], _ healthDevice: HealthDeviceState?) -> String {
        loggableTrackers(trackers, healthDevice: healthDevice).map { t in
            let name = escapePipes(jsTruthyText(t.value["name"]) ?? "(unnamed)")
            let input = jsTruthyText(t.value["inputMethod"]) ?? "\u{2014}"
            let substrate = t.substrate?.rawValue ?? ""
            return "| \(name) | \(substrate) | \(input) | `\(t.uri)` | \(valueGuidance(t)) |"
        }.joined(separator: "\n")
    }

    /// valueGuidance: what one entry of the tracker holds, in a line. These
    /// strings are for an agent, not the UI: they keep the JS's em dashes,
    /// `→`, `×` and `…`.
    static func valueGuidance(_ t: TrackerRef) -> String {
        let v = t.value
        let input = v["inputMethod"]?.stringValue
        func inputIs(_ word: String) -> Bool { input.map { JSText.utf8Equal($0, word) } ?? false }
        switch t.substrate {
        case .time?:
            let cats = (v["categories"]?.arrayValue?.isEmpty == false) ? " + optional `choice` (a category)" : ""
            return "append a session (TID rkey); `value` = the duration in **whole seconds** (scale 0), with `startedAt`/`endedAt`\(cats); see the time section"
        case .list?:
            let payload = inputIs("choice") ? " / `choice`" : " (+ optional `title`)"
            return "append a page (TID rkey); `value` is always `1` \u{2014} the payload is `note`\(payload) (+ up to 4 images); see the list section"
        case .dataset?:
            return "append a row (TID rkey); **omit `value`** \u{2014} the data goes in `fields[]`; see the dataset section"
        default:
            break
        }
        // A number tracker, by its input method.
        if inputIs("toggle") { return "use `1` to mark done today, `0` to clear it" }
        if inputIs("counter") {
            return "the day's count \u{2014} a non-negative integer (e.g. 1, 2, 3\u{2026}); `0` clears it (scale 0)"
        }
        if inputIs("rating") {
            let r = v["rating"]?.objectValue ?? [:]
            return "a plain integer from \(nullish(r["min"]) ?? "1") to \(nullish(r["max"]) ?? "5") (rating)"
        }
        // `v.scale || 0`, raw: the JS reads `10 ** scale` and `scale > 0`
        // off whatever the record holds, unclamped.
        let scaleRaw: JSONValue = jsTruthy(v["scale"]) ? v["scale"] ?? .int(0) : .int(0)
        let scale = jsNumber(scaleRaw)
        let unitText = jsTruthyText(v["unit"])
        let unit = unitText.map { " " + $0 } ?? ""
        let factor = v8Pow10(scale)
        if scale > 0 {
            let example = "e.g. 2.5\(unit) \u{2192} \(jsNumberString(jsRound(2.5 * factor)))"
            let unitPart = unitText.map { ", unit \($0)" } ?? ""
            return "scaled integer = round(value \u{D7} \(jsNumberString(factor))) (scale \(jsString(scaleRaw))\(unitPart); \(example))"
        }
        let inUnit = unitText.map { " in \($0)" } ?? ""
        return "plain integer\(inUnit) (e.g. 7\(unit) \u{2192} 7)"
    }

    // MARK: Helpers

    /// `10 ** x` as V8 answers it. A whole x from 0 to 308 is the nearest
    /// double (`Double("1e…")`, which every platform's parser rounds
    /// correctly), except at the 36 powers where V8's own pow lands one ulp
    /// below or above it (`10 ** 26` is 9.999999999999999e+25); past 308 it
    /// is Infinity. No platform's `pow` is a reader of it: glibc's is off
    /// the nearest at 10^23 and 10^210 and agrees with none of V8's 36. A
    /// fractional x, which no writer stores, is still the platform's `pow`
    /// (`10 ** 2.5` can differ in the last place; 05 Build corrections).
    static func v8Pow10(_ x: Double) -> Double {
        guard x.isFinite, x >= 0, x == x.rounded(.towardZero) else { return pow(10, x) }
        if x > 308 { return .infinity }
        let n = Int(x)
        guard let nearest = Double("1e\(n)") else { return pow(10, x) }
        if v8Pow10Below.contains(n) { return nearest.nextDown }
        if v8Pow10Above.contains(n) { return nearest.nextUp }
        return nearest
    }

    /// The whole powers where V8's `10 ** n` is one ulp below the nearest
    /// double, and those where it is one above (Node 22, V8 12.4; held to
    /// V8 by `js-readers-agent.json`'s `pow10`).
    static let v8Pow10Below: Set<Int> = [
        26, 36, 42, 70, 95, 96, 136, 142, 191, 218, 232, 242, 244, 260, 279, 284, 290, 294,
    ]
    static let v8Pow10Above: Set<Int> = [
        29, 34, 39, 49, 58, 61, 111, 126, 165, 166, 169, 187, 210, 215, 225, 273, 274, 275,
    ]

    /// `.replace(/\|/g, '\\|')`: a backslash before every `|`, scalar by
    /// scalar (Foundation's search would not see a `|` that a combining
    /// mark follows).
    static func escapePipes(_ s: String) -> String {
        var out = String.UnicodeScalarView()
        for scalar in s.unicodeScalars {
            if scalar == "|" { out.append("\\") }
            out.append(scalar)
        }
        return String(out)
    }

    /// JS `x || fallback` for an optional string: nil for nil and `""`.
    private static func truthy(_ s: String?) -> String? {
        guard let s, !s.isEmpty else { return nil }
        return s
    }

    /// `${x ?? fallback}`: the text of a value that is there and not null.
    private static func nullish(_ value: JSONValue?) -> String? {
        guard let value, !value.isNull else { return nil }
        return jsString(value)
    }

    // MARK: The document

    private static let nsLeaf = trackerNS.split(separator: ".").last.map(String.init) ?? trackerNS
    private static let ns = trackerNS
    private static let entryCollection = TrackerCollection.entry.nsid
    private static let number = TrackerCollection.number.nsid
    private static let time = TrackerCollection.time.nsid
    private static let list = TrackerCollection.list.nsid
    private static let dataset = TrackerCollection.dataset.nsid
    private static let project = TrackerCollection.project.nsid

    /// The template of `buildAgentInstructions`, line for line.
    private static func document(handle: String, did: String, pdsLine: String, table: String) -> String {
        #"""
        # Working with my "\#(nsLeaf)" data (`\#(ns).*`)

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
          `\#(entryCollection)` records; the record's `trackerKind` field carries the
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
        \#(table)

        To refresh this list, `listRecords` each of `\#(number)`,
        `\#(time)`, `\#(list)`, and
        `\#(dataset)` in repo `\#(did)`.

        ## The entry record

        A datapoint is a `\#(entryCollection)` record. The common shape:

        ```json
        {
          "$type": "\#(entryCollection)",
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

        To **clear a day**, `deleteRecord` that same deterministic rkey.

        ### time sessions — appended intervals (TID rkey, never the day rkey)

        A **time** entry is one start/stop clock session — an appended record, not a
        per-day upsert. Use a fresh **TID rkey** (like list/dataset below) so every
        session creates a new record; a day can hold many. `value` is the duration in
        **whole seconds** (an integer, scale 0), and the session's instants ride along
        as ISO datetimes:

        ```json
        {
          "$type": "\#(entryCollection)",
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
          "$type": "\#(entryCollection)",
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
        the ref. For a `choice`-input list, set `choice` to one of the tracker
        record's `vocabulary` labels (leave `note` empty unless adding free text).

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
          "$type": "\#(entryCollection)",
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
          toggle is 1/0).
        - `text` columns → `text`.
        - `choice` columns → `choice` (one of the field's `vocabulary`).

        Read the tracker record's `fields` first to learn each column's `key`, `type`,
        `scale`, and `vocabulary`. Editing/deleting a row = `putRecord`/`deleteRecord`
        on its existing rkey (never the day rkey).

        ## Reading my data

        - **List trackers:** `listRecords` the `\#(number)`,
          `\#(time)`, `\#(list)`,
          `\#(dataset)`, and `\#(project)`
          collections in repo `\#(did)`.
        - **Entries for a tracker:** `listRecords` the `\#(entryCollection)` collection
          and keep records whose `value.tracker` equals the tracker's AT-URI.
        - **A specific number day:** `getRecord` with the deterministic rkey.
        - **A dataset row's data** is in `value.fields`; **a list page's text** is in
          `value.note`/`value.title`/`value.choice`; **a time session's** duration is
          `value.value` (whole seconds) with `value.startedAt`/`value.endedAt` and an
          optional `value.choice` category.

        ## Logging a datapoint

        **Number** (deterministic rkey → upsert):

        ```js
        // `agent` is any authenticated @atproto/api agent for my account.
        await agent.com.atproto.repo.putRecord({
          repo: '\#(did)',
          collection: '\#(entryCollection)',
          rkey: await entryRkey(trackerUri, date),   // deterministic day rkey
          record,                                     // trackerKind: 'number'
        })
        ```

        **Time / list / dataset** (fresh TID rkey → append):

        ```js
        await agent.com.atproto.repo.putRecord({
          repo: '\#(did)',
          collection: '\#(entryCollection)',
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
}
