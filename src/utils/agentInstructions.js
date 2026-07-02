// Builds a personalized "agent skill" — a self-contained Markdown document a
// user can hand to an AI agent (Claude, etc.) that explains how their tracker
// data is modeled and how to read and write it. It describes the user's own AT
// Protocol repo directly, so this app is not in the loop.
//
// The doc is personalized with the signed-in user's identity + their actual
// trackers, and it hard-codes the exact record schema, value scaling, and the
// deterministic entry rkey algorithm the app itself uses — so agent writes
// upsert onto the same records the app writes (one datapoint per tracker/day,
// no duplicates). Auth is kept to a brief, neutral note: any standard AT
// Protocol sign-in works, and reads are public.

import { NS, TRACKER_COLLECTIONS } from '../services/trackerService.js'

// Loggable kinds keep `entry` records: numeric kinds one-per-day, logbooks many
// timestamped pages per day. `project` is milestone-based, so it isn't part of
// the logging flow the agent skill covers.
const LOGGABLE_KINDS = ['habit', 'target', 'average', 'logbook']

// Trackers an agent should be pointed at: loggable, not archived, and not
// auto-tracked from a connected lexicon (those entries are owned by the app's
// sync — a hand-written entry would just get reconciled away).
export function loggableTrackers(trackers = []) {
  return (trackers || []).filter(
    (t) =>
      LOGGABLE_KINDS.includes(t.kind) &&
      !t.value?.archivedAt &&
      !t.value?.connection,
  )
}

// One-line description of what a tracker's entry `value` means, so the agent
// knows what integer to write.
function valueGuidance(t) {
  const v = t.value || {}
  if (t.kind === 'logbook') {
    return 'always 1 — the payload is the free-text `note` (+ optional `title`); see the logbook section'
  }
  if (t.kind === 'habit') {
    const multi = v.schedule?.multiPerDay
    return multi
      ? 'completion count for the day (e.g. 1, 2, 3…); 0 clears it'
      : 'use 1 to mark done today, 0 to clear it'
  }
  const scale = v.scale || 0
  const unit = v.unit ? ` ${v.unit}` : ''
  const factor = 10 ** scale
  const example = scale > 0 ? `e.g. 2.5${unit} → ${Math.round(2.5 * factor)}` : `e.g. 7${unit} → 7`
  return scale > 0
    ? `scaled integer = round(value × ${factor}) (scale ${scale}${unit ? `, unit ${v.unit}` : ''}; ${example})`
    : `plain integer${unit ? ` in ${v.unit}` : ''} (${example})`
}

function trackerRows(trackers) {
  return loggableTrackers(trackers)
    .map((t) => {
      const name = (t.value?.name || '(unnamed)').replace(/\|/g, '\\|')
      return `| ${name} | ${t.kind} | \`${t.uri}\` | ${valueGuidance(t)} |`
    })
    .join('\n')
}

// The core instruction body (Markdown). `ctx` = { handle, did, pdsEndpoint, trackers }.
export function buildAgentInstructions(ctx = {}) {
  const handle = ctx.handle || 'your-handle'
  const did = ctx.did || 'did:plc:...'
  const pds = ctx.pdsEndpoint || null
  const rows = trackerRows(ctx.trackers || [])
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

There are two layers:

- **Trackers** — the things I track. Each tracker is one record:
  - \`${TRACKER_COLLECTIONS.habit}\` — a good/bad habit; each day's value is a completion count (\`1\` = did it once).
  - \`${TRACKER_COLLECTIONS.target}\` — reach a goal value over time (numeric).
  - \`${TRACKER_COLLECTIONS.average}\` — track an average over time (numeric).
  - \`${TRACKER_COLLECTIONS.project}\` — milestone-based; has **no** daily entries (skip it for logging).
  - \`${TRACKER_COLLECTIONS.logbook}\` — a linear, timestamped journal about one subject; its entries are free-text pages.
- **Entries** — the datapoints. For habits/targets/averages one \`${entryCollection}\`
  record holds a single (tracker, day) value. Logbooks also use \`${entryCollection}\`
  records, but as **appended pages** — many per day, each with its own timestamp.
  Projects don't use entries.

### My trackers

These are the trackers you can log to right now. **Use the exact \`tracker\`
AT-URI** — that's what links a datapoint to its tracker.

| Name | Kind | Tracker AT-URI | Value to write |
| --- | --- | --- | --- |
${rows || '| _(no manual trackers yet — create one in the app first)_ | | | |'}

To refresh this list, \`listRecords\` each of \`${TRACKER_COLLECTIONS.habit}\`,
\`${TRACKER_COLLECTIONS.target}\`, \`${TRACKER_COLLECTIONS.average}\`,
\`${TRACKER_COLLECTIONS.logbook}\` in repo \`${did}\`.

## The entry record

A datapoint is a \`${entryCollection}\` record shaped like:

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the tracker AT-URI from the table>",
  "trackerKind": "<habit | target | average>",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": <integer — see below>,
  "visibility": "<copy from the parent tracker: public | unlisted>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

- **\`value\` is always an integer.** Habits use a per-day completion count (\`1\` for
  a yes/no habit). Numeric trackers store \`round(realValue × 10^scale)\`, where
  \`scale\` is a field on the tracker record — the table spells out each tracker's rule.
  Logbook entries always use \`1\`.
- **\`date\`** is my **local** civil date (\`YYYY-MM-DD\`), not UTC.
- **\`visibility\`** copies the parent tracker's value (defaults to \`unlisted\`).
- **\`note\`** is optional for numeric kinds (≤3000 graphemes); for logbook entries
  it's the **payload** — the text of the page.

### One entry per day (deterministic rkey) — habit / target / average

For numeric kinds the norm is **one datapoint per (tracker, date)**. So that
re-logging a day is an **upsert** rather than a duplicate, the record key is
derived from the tracker URI and the date — writing the same day again lands on
the same record:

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

### Logbook pages (TID rkey — never the deterministic rkey)

A **logbook** entry is an appended page, not a per-day upsert. Use a fresh
**TID rkey** (the standard 13-char AT Protocol timestamp id — most SDKs expose
one, e.g. \`TID.nextStr()\` in \`@atproto/common-web\`) so every write creates a
new record, time-sortable in the repo listing. The record adds two fields:

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the logbook tracker AT-URI>",
  "trackerKind": "logbook",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": 1,
  "title": "<optional heading, ≤200 graphemes>",
  "note": "<the entry text, ≤3000 graphemes>",
  "images": [{ "image": "<blob ref from com.atproto.repo.uploadBlob>", "alt": "<optional>" }],
  "visibility": "<copy from the parent tracker>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

\`images\` is optional (up to 4). Each \`image\` is a blob ref returned by
\`com.atproto.repo.uploadBlob\` (image/*, ≤1MB each) — upload first, then embed
the ref in the record.

Editing a page = \`putRecord\` on **its existing rkey**; deleting = \`deleteRecord\`
on that rkey. Never write a logbook page with the deterministic day rkey — it
would collide with (and overwrite) other pages logged that day.

## Reading my data

- **List trackers:** \`listRecords\` the habit / target / average / logbook collections in repo \`${did}\`.
- **Entries for a tracker:** \`listRecords\` the \`${entryCollection}\` collection and
  keep records whose \`value.tracker\` equals the tracker's AT-URI.
- **A specific day:** \`getRecord\` with the deterministic rkey.

## Logging a datapoint

Compute the rkey, build the entry record, and \`putRecord\` it (this upserts):

\`\`\`js
// \`agent\` is any authenticated @atproto/api agent for my account.
await agent.com.atproto.repo.putRecord({
  repo: '${did}',
  collection: '${entryCollection}',
  rkey: await entryRkey(trackerUri, date),
  record,
})
\`\`\`

To **clear a day**, \`deleteRecord\` that same rkey.

## Good to know

- Numeric kinds: one datapoint per tracker per day — always upsert with the
  deterministic rkey; never use a random rkey, or you'll create duplicates.
  Logbooks are the opposite: always a fresh TID rkey, never the day rkey.
- Dates are my **local** civil date (\`YYYY-MM-DD\`), not UTC.
- \`project\` trackers track progress with milestones inside the tracker record, not entries.
- Some trackers auto-track from another collection (they're left out of the table
  above). The app owns those entries, so don't log to them by hand.
- All records are world-readable on the AT Protocol firehose. \`unlisted\` only keeps
  a tracker off this app's social surfaces — it is **not** encryption.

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
    `description: Read and log habits, goals, metrics, and logbooks stored in ${handle}'s AT Protocol repo as ${NS}.* records. Use when asked to log a habit, record a value, mark something done, write a logbook entry, or check tracker progress.`,
    '---',
    '',
  ].join('\n')
  return frontmatter + buildAgentInstructions(ctx)
}
