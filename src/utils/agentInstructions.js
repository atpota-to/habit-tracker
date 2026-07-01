// Builds a personalized "agent skill" — a self-contained Markdown document a
// user can hand to an AI agent (Claude, etc.) so it can read and log to their
// tracker data. The agent talks DIRECTLY to the user's AT Protocol repo via an
// app password; this app is not in the loop, so nothing here depends on the BFF.
//
// The doc is personalized with the signed-in user's identity + their actual
// trackers, and it hard-codes the exact record schema, value scaling, and the
// deterministic entry rkey algorithm the app itself uses — so agent writes
// upsert onto the same records the app writes (one datapoint per tracker/day,
// no duplicates).

import { NS, TRACKER_COLLECTIONS } from '../services/trackerService.js'

// Loggable kinds keep a per-day `entry` record. `project` is milestone-based, so
// it isn't part of the "log a value" flow the agent skill covers.
const LOGGABLE_KINDS = ['habit', 'target', 'average']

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
    ? `- **PDS endpoint:** \`${pds}\``
    : `- **PDS endpoint:** resolve it from the DID (fetch the DID doc from the PLC directory / \`.well-known/did.json\` and read the \`#atproto_pds\` service). Or just log in to the entryway (\`https://bsky.social\`) and the client follows the redirect.`

  return `# Skill: Log & read my "${NS.split('.').slice(-1)}" trackers

You help me track habits, goals, and metrics that live in **my own AT Protocol
repo** as \`${NS}.*\` records. You read and write them directly against my PDS —
no third-party API. Follow this exactly.

## My identity

- **Handle:** \`${handle}\`
- **DID:** \`${did}\`
${pdsLine}

## Authentication (do this once per session)

Use an **app password** — never my main account password. I'll create one at my
account's *App passwords* settings (on Bluesky: Settings → Privacy and security →
App passwords).

**Handle this credential carefully:**

- Read it from an environment variable / your secret store (e.g.
  \`TRACKER_APP_PASSWORD\`) — **don't** echo it back, log it, or leave it in plain
  text in a chat transcript that may be retained.
- It's **revocable** any time from my account settings, and it's not my main
  password. But note it currently grants **broad write access to my whole repo**
  (it can't yet be scoped to just these tracker records), so treat it like a
  password and don't reuse it elsewhere.

Authenticate with \`com.atproto.server.createSession\`, then use the returned
\`accessJwt\` as a \`Bearer\` token for repo writes. With the official SDK:

\`\`\`js
import { AtpAgent } from '@atproto/api'
const agent = new AtpAgent({ service: ${pds ? `'${pds}'` : "'https://bsky.social'"} })
await agent.login({ identifier: '${handle}', password: process.env.TRACKER_APP_PASSWORD })
\`\`\`

Or with plain HTTP:

\`\`\`bash
curl -sX POST ${pds || 'https://bsky.social'}/xrpc/com.atproto.server.createSession \\
  -H 'content-type: application/json' \\
  -d '{"identifier":"${handle}","password":"'"$TRACKER_APP_PASSWORD"'"}'
# → { accessJwt, refreshJwt, did, ... }
\`\`\`

## My trackers

Write entries against these AT-URIs. **Use the exact \`tracker\` URI below** — that
is how a datapoint is linked to its tracker.

| Name | Kind | Tracker AT-URI | Value to write |
| --- | --- | --- | --- |
${rows || '| _(no manual trackers yet — create one in the app first)_ | | | |'}

To refresh this list yourself, list my trackers:
\`com.atproto.repo.listRecords\` for each of \`${TRACKER_COLLECTIONS.habit}\`,
\`${TRACKER_COLLECTIONS.target}\`, \`${TRACKER_COLLECTIONS.average}\` in repo \`${did}\`.

## Logging a datapoint (the main thing you do)

Each day of a tracker is one \`${entryCollection}\` record. The norm is **one entry
per (tracker, date)** — re-logging a day overwrites it. To make that upsert work,
the record key (rkey) is **deterministic**: it's derived from the tracker URI and
the date, so writing "the same day again" hits the same record.

### 1. Compute the rkey

\`rkey = base32( sha256("<trackerUri>|<YYYY-MM-DD>") )\`, lowercase RFC-4648
base32 (alphabet \`abcdefghijklmnopqrstuvwxyz234567\`), **no padding**, then take
the **first 13 characters**.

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

### 2. Build the record

\`\`\`json
{
  "$type": "${entryCollection}",
  "tracker": "<the tracker AT-URI from the table>",
  "trackerKind": "<habit | target | average>",
  "date": "<YYYY-MM-DD, my local civil date>",
  "value": <integer — see the table's "Value to write">,
  "visibility": "<copy from the parent tracker: public | unlisted>",
  "createdAt": "<current ISO-8601 datetime>"
}
\`\`\`

- **\`value\` is always an integer.** Habits use a per-day completion count (1 for a
  yes/no habit). Numeric trackers store \`round(realValue × 10^scale)\` where
  \`scale\` lives on the tracker record — the table already spells this out per tracker.
- **\`visibility\`** must match the parent tracker's \`visibility\` (default \`unlisted\`).
- \`note\` (optional, ≤1000 graphemes) can hold a short comment.

### 3. Write it (upsert)

\`\`\`js
await agent.com.atproto.repo.putRecord({
  repo: '${did}',
  collection: '${entryCollection}',
  rkey: await entryRkey(trackerUri, date),
  record,
})
\`\`\`

\`\`\`bash
curl -sX POST ${pds || '$PDS'}/xrpc/com.atproto.repo.putRecord \\
  -H "authorization: Bearer $ACCESS_JWT" -H 'content-type: application/json' \\
  -d '{"repo":"${did}","collection":"${entryCollection}","rkey":"<rkey>","record":<record>}'
\`\`\`

## Reading my data back

- **All entries for a tracker:** \`listRecords\` the \`${entryCollection}\` collection in
  repo \`${did}\` and keep records whose \`value.tracker\` equals the tracker URI.
- **A specific day:** \`getRecord\` with the deterministic rkey above.
- To clear a day, \`deleteRecord\` that same rkey.

## Rules

- Only write \`${entryCollection}\` records for the trackers in the table. Don't invent
  tracker URIs.
- One datapoint per tracker per day — always upsert with the deterministic rkey;
  never generate a random rkey for an entry.
- Dates are the **local** civil date (\`YYYY-MM-DD\`), not UTC.
- Don't touch trackers that auto-track from a connected source (they aren't in the
  table); the app owns those entries.
- These records are world-readable on the AT Protocol firehose. \`unlisted\` keeps a
  tracker out of this app's social surfaces but is **not** encryption.

The full record schemas live in the app's repo under \`lexicons/${NS}.*.json\`.
`
}

// Wraps the instructions as a Claude Code skill file (YAML frontmatter + body),
// so a user can drop it into ~/.claude/skills or a project's .claude/skills.
export function buildSkillFile(ctx = {}) {
  const handle = ctx.handle || 'your-handle'
  const frontmatter = [
    '---',
    'name: tracker-log',
    `description: Read and log habits, goals, and metrics stored in ${handle}'s AT Protocol repo as ${NS}.* records. Use when asked to log a habit, record a value, mark something done, or check tracker progress.`,
    '---',
    '',
  ].join('\n')
  return frontmatter + buildAgentInstructions(ctx)
}
