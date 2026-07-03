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

// A tracker's value semantics, keyed by substrate + inputMethod.
function valueHint(t) {
  if (t.kind === 'dataset') {
    return 'append a structured row with log_row (one value per field in the dataset schema)'
  }
  if (t.kind === 'list') {
    return 'append free-text entries with log_note (not log); many per day, nothing is overwritten'
  }
  // number substrate
  if (t.inputMethod === 'toggle') {
    return 'log 1 to mark done (or a count); 0 to clear'
  }
  return `real number${t.unit ? ` in ${t.unit}` : ''}${t.scale ? ` (stored at scale ${t.scale})` : ''}`
}

export function buildServer(getRepo) {
  const server = new McpServer(
    { name: 'tracker-mcp', version: '0.1.0' },
    {
      instructions:
        `Log and read the user's habit / goal / metric trackers, stored as ${NS}.* ` +
        `records in their own AT Protocol repo. Trackers come in substrates: NUMBER ` +
        `(a scaled number per day — toggle/counter/value/rating/timer input), LIST (a ` +
        `running log of timestamped text entries), and DATASET (structured multi-field ` +
        `rows). Use list_trackers to discover what exists, then: log a NUMBER datapoint ` +
        `(toggles default to 1 = done; other inputs take a real number — one per day, ` +
        `re-logging overwrites); log_note to APPEND a text entry to a LIST (many per ` +
        `day, nothing overwritten); log_row to APPEND a structured row to a DATASET ` +
        `(per-field values, many per day). Dates are the user's local YYYY-MM-DD.`,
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
        'List the user\'s loggable trackers (number, list, and dataset substrates) with their AT-URIs, input methods, units, and value semantics. Call this first to find the tracker to log to.',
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
          ...(t.inputMethod ? { inputMethod: t.inputMethod } : {}),
          unit: t.unit,
          scale: t.scale,
          visibility: t.visibility,
          ...(t.goal?.type ? { goal: t.goal.type } : {}),
          ...(t.vocabulary ? { vocabulary: t.vocabulary } : {}),
          ...(t.fields ? { fields: t.fields.map((f) => ({ key: f.key, label: f.label, type: f.type })) } : {}),
          ...(t.connected ? { autoTracked: true, loggable: false } : {}),
          ...(t.archived ? { archived: true } : {}),
          value_hint: valueHint(t),
        })),
      }
    }),
  )

  server.registerTool(
    'log',
    {
      title: 'Log a datapoint',
      description:
        'Record (upsert) one datapoint for a NUMBER tracker on a date. Toggle trackers default to value 1 ("done"); counter/value/rating/timer trackers require a real number (e.g. 2.5). Omit date to use today. Re-logging the same day overwrites it. Use log_note for list trackers and log_row for dataset trackers.',
      inputSchema: {
        tracker: z.string().describe('The number tracker name or AT-URI (from list_trackers).'),
        value: z.number().optional().describe('The value. Toggle: 1 = done (default), 0 = clear. Other inputs: the real value, e.g. 2.5.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
        note: z.string().max(3000).optional().describe('Optional short note attached to the datapoint.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.log(a)),
  )

  server.registerTool(
    'log_note',
    {
      title: 'Append a list entry',
      description:
        'Append one timestamped free-text entry (a "page") to a LIST tracker. Unlike log, nothing is overwritten — every call adds a new entry, and a day can hold many. Omit date to use today.',
      inputSchema: {
        tracker: z.string().describe('The list tracker name or AT-URI (from list_trackers).'),
        text: z.string().min(1).max(3000).describe('The entry text (the body of the page).'),
        title: z.string().max(200).optional().describe('Optional short heading for the entry.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.logNote(a)),
  )

  server.registerTool(
    'log_row',
    {
      title: 'Append a dataset row',
      description:
        'Append one structured multi-field row to a DATASET tracker. Provide a value per field using the field\'s key (see the tracker\'s `fields` from list_trackers): numeric/rating/duration/toggle fields use `value` (a real number), text fields use `text`, choice fields use `choice`. Like log_note, nothing is overwritten — many rows per day. Omit date to use today.',
      inputSchema: {
        tracker: z.string().describe('The dataset tracker name or AT-URI (from list_trackers).'),
        fields: z
          .array(
            z.object({
              key: z.string().describe('The #field key from the dataset schema.'),
              value: z.number().optional().describe('Real numeric value for number/rating/duration/toggle fields (toggle: 1/0).'),
              text: z.string().optional().describe('Text value for a text field.'),
              choice: z.string().optional().describe('Chosen label for a choice field.'),
            }),
          )
          .min(1)
          .describe('One entry per field; supply exactly one of value/text/choice per field, matching its type.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
        note: z.string().max(3000).optional().describe('Optional note attached to the row.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.logRow(a)),
  )

  server.registerTool(
    'get_entries',
    {
      title: 'Get recent datapoints',
      description: 'Read recent datapoints for a tracker (unscaled values), newest first. Number trackers return a numeric value per day; list trackers return text entries; dataset trackers return per-field row values.',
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
      description: 'Delete a NUMBER tracker\'s datapoint for a date (defaults to today). List/dataset entries are TID-keyed, not per-day, so this only applies to number trackers.',
      inputSchema: {
        tracker: z.string().describe('The number tracker name or AT-URI.'),
        date: z.string().regex(/^\d{4}-\d{2}-\d{2}$/).optional().describe('Local civil date YYYY-MM-DD; defaults to today.'),
      },
    },
    tool(getRepo, async (repo, a) => repo.clearDay(a)),
  )

  return server
}
