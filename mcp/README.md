# tracker-mcp

An [MCP](https://modelcontextprotocol.io) server that lets an AI agent log and
read your habit / goal / metric trackers. It writes `to.atpota.tracker.*` records
**directly to your own AT Protocol repo**: the tracker web app isn't in the loop.

It uses the same entry rkeys and scaled-integer values as the app. A number
datapoint upserts onto the app's own record for that day (one per tracker per
day, no duplicates); time sessions, list entries and dataset rows append with
fresh TID rkeys, many a day, and nothing is overwritten.

## Tools

| Tool | What it does |
| --- | --- |
| `whoami` | The authenticated identity (DID + handle), the server's "today" and its timezone. |
| `list_trackers` | Your number, time, list and dataset trackers with AT-URIs, input methods, units, goal type, categories, vocabulary, dataset fields and a value hint. Game and project trackers aren't listed. `include_archived` adds archived ones. |
| `log` | Upsert a number tracker's datapoint for a day. A yes/no tracker defaults to `1` (done); other number trackers take a real number. Re-logging the same day overwrites it. Omit `date` for today. |
| `log_session` | Append a session to a time tracker: `minutes` (ending now, or starting at `startedAt` when given) or `startedAt` + `endedAt`, with an optional `category` (it must be one of the tracker's categories when it has any). Stored as whole seconds, on the day it started. |
| `log_note` | Append a text entry (with an optional `title`) to a list tracker. |
| `log_row` | Append a row to a dataset tracker: one value per field, by the field's `key` (`value` for numbers, ratings, durations and yes/no, `text`, or `choice`). A choice must be one of the field's vocabulary, a required field must be given, and a yes/no left out is saved as 0 (no), as in the app's form. |
| `get_entries` | Recent entries for a tracker (unscaled), newest first: up to `limit` (default 30, at most 365), optionally `since` a date. |
| `clear_day` | Delete a number tracker's datapoint for a date. |

`log`, `log_session`, `log_note` and `log_row` refuse an archived tracker, and
`log` refuses an auto-tracked (connected) one, whose entries the app manages.
`clear_day` checks neither. A new entry takes its tracker's visibility.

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
| `x-atproto-service` | *(optional)* PDS/entryway URL, default `https://bsky.social`. It must be `https` on the default port, on a host name that resolves only to public addresses; anything else is refused with a 400. The PDS the session then names is held to the same rule, and redirects are refused. |
| `x-atproto-timezone` | *(optional)* IANA tz for "today", default `TRACKER_TIMEZONE` or UTC |

A session with no request open for `MCP_SESSION_IDLE_MINUTES` (default 30) is
closed. Its id then answers 404, and the client starts a new session (MCP
clients do this on their own). A session holding an open event stream is never
closed for being idle.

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
- Dates are local civil dates (`YYYY-MM-DD`). Date-less logs use the server's
  configured timezone: set `TRACKER_TIMEZONE` (or pass an explicit `date`) so
  "today" matches your day.
- The data model lives in the repo's `lexicons/to.atpota.tracker.*.json`.
