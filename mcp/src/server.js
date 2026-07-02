// Builds an McpServer whose tools operate on a TrackerRepo. `getRepo` is an
// async provider so the same server works for stdio (one env-authed repo) and
// hosted HTTP (a per-session repo authed from request headers).

import { McpServer } from '@modelcontextprotocol/sdk/server/mcp.js'
import { z } from 'zod'
import { NS } from './rkey.js'

const ok = (data) => ({ content: [{ type: 'text', text: JSON.stringify(data, null, 2) }] })
const fail = (err) => ({
  content: [{ type: 'text', text: `Error: ${err?.message || String(err)}` }],
  isError: true,
})

// Wrap a tool handler so auth/repo errors surface as tool errors, not crashes.
function tool(getRepo, fn) {
  return async (args) => {
    let repo
    try {
      repo = await getRepo()
    } catch (e) {
      return fail(new Error(`Not authenticated: ${e?.message || e}`))
    }
    try {
      return ok(await fn(repo, args || {}))
    } catch (e) {
      return fail(e)
    }
  }
}

export function buildServer(getRepo) {
  const server = new McpServer(
    { name: 'tracker-mcp', version: '0.1.0' },
    {
      instructions:
        `Log and read the user's habit / goal / metric trackers, stored as ${NS}.* ` +
        `records in their own AT Protocol repo. Use list_trackers to discover what ` +
        `exists, then log to record a datapoint (habits default to 1 = done; numeric ` +
        `trackers take a real number). One datapoint per tracker per day — logging the ` +
        `same day again overwrites it. Logbook trackers are different: use log_note to ` +
        `APPEND a timestamped free-text entry (many per day; nothing is overwritten). ` +
        `Dates are the user's local YYYY-MM-DD.`,
    },
  )

  server.registerTool(
    'whoami',
    {
      title: 'Who am I',
      description: 'Return the authenticated AT Protocol identity (DID + handle) and the local date the server will use for "today".',
      inputSchema: {},
    },
    tool(getRepo, async (repo) => ({ ...repo.whoami(), today: repo.today(), timezone: repo.timezone })),
  )

  server.registerTool(
    'list_trackers',
    {
      title: 'List trackers',
      description:
        'List the user\'s loggable trackers (habits, targets, averages, logbooks) with their AT-URIs, units, and value semantics. Call this first to find the tracker to log to.',
      inputSchema: {
        include_archived: z.boolean().optional().describe('Include archived trackers (default false).'),
      },
    },
    tool(getRepo, async (repo, a) => {
      const trackers = await repo.listTrackers({ includeArchived: a.include_archived })
      return {
        count: trackers.length,
        trackers: trackers.map((t) => ({
          name: t.name,
          kind: t.kind,
          uri: t.uri,
          unit: t.unit,
          scale: t.scale,
          visibility: t.visibility,
          ...(t.polarity ? { polarity: t.polarity } : {}),
          ...(t.direction ? { direction: t.direction } : {}),
          ...(t.aggregation ? { aggregation: t.aggregation } : {}),
          ...(t.connected ? { autoTracked: true, loggable: false } : {}),
          ...(t.archived ? { archived: true } : {}),
          value_hint:
            t.kind === 'logbook'
              ? 'append free-text entries with log_note (not log)'
              : t.kind === 'habit'
                ? 'log 1 to mark done (or a completion count); 0 to clear'
                : `real number${t.unit ? ` in ${t.unit}` : ''}${t.scale ? ` (stored at scale ${t.scale})` : ''}`,
        })),
      }
    }),
  )

  server.registerTool(
    'log',
    {
      title: 'Log a datapoint',
      description:
        'Record (upsert) one datapoint for a tracker on a date. Habits default to value 1 ("done"); numeric trackers require a real number (e.g. 2.5). Omit date to use today. Re-logging the same day overwrites it.',
      inputSchema: {
        tracker: z.string().describe('The tracker name or AT-URI (from list_trackers).'),
        value: z.number().optional().describe('The value. Habits: completion count (default 1). Numeric: the real value, e.g. 2.5.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
        note: z.string().max(6000).optional().describe('Optional short note attached to the datapoint.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.log(a)),
  )

  server.registerTool(
    'log_note',
    {
      title: 'Append a logbook entry',
      description:
        'Append one timestamped free-text entry (a "page") to a logbook tracker. Unlike log, nothing is overwritten — every call adds a new entry, and a day can hold many. Omit date to use today.',
      inputSchema: {
        tracker: z.string().describe('The logbook tracker name or AT-URI (from list_trackers).'),
        text: z.string().min(1).max(6000).describe('The entry text (the body of the page).'),
        title: z.string().max(400).optional().describe('Optional short heading for the entry.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.logNote(a)),
  )

  server.registerTool(
    'get_entries',
    {
      title: 'Get recent datapoints',
      description: 'Read recent datapoints for a tracker (unscaled values), newest first.',
      inputSchema: {
        tracker: z.string().describe('The tracker name or AT-URI.'),
        limit: z.number().int().min(1).max(365).optional().describe('Max datapoints to return (default 30).'),
        since: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Only datapoints on/after this YYYY-MM-DD.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.getEntries(a)),
  )

  server.registerTool(
    'clear_day',
    {
      title: 'Clear a logged day',
      description: 'Delete a tracker\'s datapoint for a date (defaults to today).',
      inputSchema: {
        tracker: z.string().describe('The tracker name or AT-URI.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.clearDay(a)),
  )

  return server
}
