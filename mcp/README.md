# tracker-mcp

An [MCP](https://modelcontextprotocol.io) server that lets an AI agent log and
read your habit / goal / metric trackers. It writes `to.atpota.tracker.*` records
**directly to your own AT Protocol repo** — the tracker web app isn't in the loop.

It uses the same deterministic entry rkeys and scaled-integer values as the app,
so agent-written datapoints upsert onto the exact same records the app uses
(one datapoint per tracker per day — no duplicates).

## Tools

| Tool | What it does |
| --- | --- |
| `whoami` | The authenticated identity (DID + handle) and the server's "today". |
| `list_trackers` | Your loggable trackers with AT-URIs, units, and value semantics. |
| `log` | Upsert a datapoint. Habits default to `1` (done); numeric trackers take a real number. Omit `date` for today. |
| `get_entries` | Recent datapoints for a tracker (unscaled), newest first. |
| `clear_day` | Delete a tracker's datapoint for a date. |

Auto-tracked (connected) and archived trackers are read-only and refuse writes.

## Auth: use an app password

Both modes authenticate with an **app password**, never your main account
password. Create one in your account settings (Bluesky: **Settings → Privacy and
security → App passwords**). App passwords are revocable and limited.

## Run it locally (stdio) — for Claude Desktop / Claude Code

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
app-password headers) is a good future hardening step — the app already runs a
confidential OAuth client in `backend/` that this could build on.

## Notes

- Records are world-readable on the AT Protocol firehose. `unlisted` keeps a
  tracker off this app's social surfaces but is **not** encryption.
- Dates are local civil dates (`YYYY-MM-DD`). Date-less logs use the server's
  configured timezone — set `TRACKER_TIMEZONE` (or pass an explicit `date`) so
  "today" matches your day.
- The data model lives in the repo's `lexicons/to.atpota.tracker.*.json`.
