# tracker-mcp

An [MCP](https://modelcontextprotocol.io) server that lets an AI agent log and
read your habit / goal / metric trackers. It writes `app.ethogram.*` records
**directly to your own AT Protocol repo**: the tracker web app isn't in the loop.

It uses the same entry rkeys and scaled-integer values as the app and, for a
tracker that measures a distance, weight and so on (D-24), the same base units.
A number datapoint upserts onto the app's own record for that day (one per
tracker per day, no duplicates); time sessions, list entries and dataset rows
append with fresh TID rkeys, many a day, and nothing is overwritten.

## Tools

| Tool | What it does |
| --- | --- |
| `whoami` | The authenticated identity (DID + handle), the server's "today" and its timezone. |
| `list_trackers` | Your number, time, list and dataset trackers with AT-URIs, input methods, units, goal type, categories, vocabulary, dataset fields and a value hint. A tracker or number field that measures also shows its `dimension` and the `units` it accepts (a tracker also its owner's pinned `ownerUnit`); its `unit` and `scale` are the base it stores. A dataset field kept in your private space shows `visibility: private` and `loggable: false`; one kept off your profile shows `visibility: unlisted` (logged as usual). A workout (a dataset with `entryMode: workout`) shows its `entryMode` and `sport` (`run`, `ride`, `swim`, `walk`, `hike`, `row`), and its `moving` field shows `unit: s`. Game and project trackers aren't listed. `include_archived` adds archived ones. |
| `log` | Upsert a number tracker's datapoint for a day. A yes/no tracker defaults to `1` (done); other number trackers take a real number. A tracker that measures needs `unit` too (any of its units: `5` with `mi`), converted to its base unit; a free-text tracker refuses a unit that isn't its own. Logging the same day again replaces its value and keeps its note, unless a `note` is given. Omit `date` for today. |
| `log_session` | Append a session to a time tracker: `minutes` (ending now, or starting at `startedAt` when given) or `startedAt` + `endedAt`, with an optional `category` (it must be one of the tracker's categories when it has any). Stored as whole seconds, on the day it started. |
| `log_note` | Append a text entry (with an optional `title`) to a list tracker. |
| `log_row` | Append a row to a dataset tracker: one value per field, by the field's `key` (`value` for numbers, ratings, durations and yes/no, `text`, or `choice`). A number field that measures takes `unit` as `log` does. On a workout, `distance` and `elevation` take a `unit` (`10.2` with `km`), and `moving` is the moving time in whole seconds (`3130` for 52:10), never converted: a unit other than `s` is refused. A private field is refused and nothing is written: leave it out and log it in the app. |
| `get_entries` | Recent entries for a tracker (unscaled), newest first: up to `limit` (default 30, at most 365), optionally `since` a date. A measured tracker's or field's values are in its base unit (metres, grams…), named in `unit`. Only what the public entry holds, never the values a private field keeps in your private space; a dataset with private fields names them in `privateFields`. A workout row with a public route carries it as `route`: Google’s encoded polyline (precision 5) with its first and last 500 m already cut off; a route kept in your private space is never returned. |
| `clear_day` | Delete what a number tracker has for a date, whichever app logged it. |

`log`, `log_session`, `log_note` and `log_row` refuse an archived tracker, and
`log` refuses an auto-tracked (connected) one, whose entries the app manages.
`clear_day` checks neither. A new entry takes its tracker's visibility.

`src/units.js` is a copy of the app's `src/utils/units.js` (each dimension's
base unit, stored scale and units, and every unit's conversion): keep the two
equal.

## Auth: use an app password

Both modes authenticate with an **app password**, never your main account
password. Create one in your account settings (Bluesky: **Settings → Privacy and
security → App passwords**). App passwords are revocable and limited.

## Run it locally (stdio), for Claude Desktop or Claude Code

```bash
cd mcp
npm install
cp .env.example .env   # fill in ATPROTO_IDENTIFIER + ATPROTO_APP_PASSWORD
npm start              # or: node src/stdio.js
```

**Claude Code:**

```bash
claude mcp add tracker \
  --env ATPROTO_IDENTIFIER=alice.bsky.social \
  --env ATPROTO_APP_PASSWORD=xxxx-xxxx-xxxx-xxxx \
  --env TRACKER_TIMEZONE=America/New_York \
  -- node /absolute/path/to/mcp/src/stdio.js
```

**Claude Desktop** (`claude_desktop_config.json`):

```json
{
  "mcpServers": {
    "tracker": {
      "command": "node",
      "args": ["/absolute/path/to/mcp/src/stdio.js"],
      "env": {
        "ATPROTO_IDENTIFIER": "alice.bsky.social",
        "ATPROTO_APP_PASSWORD": "xxxx-xxxx-xxxx-xxxx",
        "TRACKER_TIMEZONE": "America/New_York"
      }
    }
  }
}
```

Then just ask: *"log my meditation"*, *"I slept 7.5 hours last night"*,
*"how many times did I run this month?"*

## Host it for others (HTTP)

The HTTP server is **multi-tenant**: each MCP session authenticates with the
connecting user's *own* app-password credentials, sent as headers on the
initialize request, and gets its own repo. Nothing is stored server-side.

```bash
cd mcp && npm install
npm run start:http        # listens on :8787, Streamable HTTP at POST /mcp
# or: docker build -t tracker-mcp . && docker run -p 8787:8787 tracker-mcp
```

Put it behind HTTPS (any reverse proxy / platform) and share the URL. Users
connect and pass their credentials as headers:

| Header | Value |
| --- | --- |
| `x-atproto-identifier` | handle or DID |
| `x-atproto-app-password` | an app password |
| `x-atproto-service` | *(optional)* PDS/entryway URL, default `https://bsky.social` |
| `x-atproto-timezone` | *(optional)* IANA tz for "today", default `TRACKER_TIMEZONE` or UTC |

**Claude Code, connecting to a hosted instance:**

```bash
claude mcp add tracker --transport http https://your-host.example.com/mcp \
  --header "x-atproto-identifier: alice.bsky.social" \
  --header "x-atproto-app-password: xxxx-xxxx-xxxx-xxxx"
```

### ⚠️ Trust model

A hosted server receives the app passwords clients send it. Only host this for
people who trust the operator, or have each person self-host / run stdio mode.
App passwords are revocable and scoped, but treat the URL + credentials as
secrets. A stronger, AT-Protocol-native option (per-user OAuth instead of
app-password headers) is a good future hardening step; the app already runs a
confidential OAuth client in `backend/` that this could build on.

## Notes

- Records are world-readable on the AT Protocol firehose. `unlisted` keeps a
  tracker off this app's social surfaces but is **not** encryption.
- Trackers kept in a space aren't seen: the server reads only your public repo.
  Nor can it read or write your personal space, where the app keeps a private
  dataset field's values apart from the public entry, so it never logs or
  returns them.
- Dates are local civil dates (`YYYY-MM-DD`). Date-less logs use the server's
  configured timezone: set `TRACKER_TIMEZONE` (or pass an explicit `date`) so
  "today" matches your day.
- The data model lives in the repo's `lexicons/app.ethogram.*.json`.
