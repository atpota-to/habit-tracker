// Sharing a board or one chart to Bluesky (plan P6.14, data-map §6.5): the
// payloads the Board's ⋯ menu and a chart's sheet hand the composer.
//
// PURE. The text, card and link come from utils/shareText.js; a chart's
// figure is the one its tile shows (utils/dashboard.js#widgetTile), so the
// post says what you were looking at (pass the `now` the tile drew with).
// The links are public: a chart lands on
// its tracker's permalink, a board on your profile (the Board itself is
// yours alone, so a link to it would open the reader's own board or the
// sign-in page).

import { boardCharts, boardName, widgetTile } from './dashboard.js'
import { APP_NAME, fitPostLines, inSpace, profileSharePath, shareableTracker, widgetSharePayload } from './shareText.js'
import { externalEmbed } from './richtext.js'
import { ogImageUrl, shareUrl } from './og.js'

const TAGLINE = 'Track your habits and goals on the AT Protocol.'
const clip = (s, n) => {
  const pts = Array.from(String(s || '').replace(/\s+/g, ' ').trim())
  return pts.length > n ? `${pts.slice(0, n - 1).join('').trimEnd()}…` : pts.join('')
}

/**
 * May this chart be posted? Its tracker is still there and shareable (public,
 * not in a space: shareText.js#shareableTracker), and its tile has a figure.
 */
export function chartShareable(widget, tracker, entries = [], now = new Date()) {
  if (!widget || !tracker || !shareableTracker(tracker)) return false
  const m = widgetTile(widget, tracker, entries, now)
  return !m.missing && !!String(m.value || '').trim()
}

/** A chart's figure as one post line: "Run: 14.1 km (total, this week)". */
export function chartLine(widget, tracker, entries = [], now = new Date()) {
  const m = widgetTile(widget, tracker, entries, now)
  const value = `${m.value}${m.unit ? ` ${m.unit}` : ''}`.trim()
  return `${clip(m.heading, 40)}: ${clip(value, 30)}${m.note ? ` (${clip(m.note, 40)})` : ''}`
}

/**
 * One chart's post: the tile's heading and lead figure with its words
 * ("Run: 14.1 km (total, this week)"), linking to its tracker's public
 * permalink. Null when the chart may not be posted.
 */
export function chartSharePayload({ widget, tracker, entries = [], session = null, now = new Date() } = {}) {
  if (!chartShareable(widget, tracker, entries, now)) return null
  const m = widgetTile(widget, tracker, entries, now)
  return widgetSharePayload({
    heading: m.heading,
    headline: { value: m.value, unit: m.unit || undefined, sublabel: m.note || undefined },
    session,
    tracker,
  })
}

/**
 * A whole board's post: its name, then each public chart's figure as its
 * tile shows it, as many as fit ("And 2 more."); charts of trackers off your
 * profile or in a space never go in and are named in `omitted`. The link
 * lands on your profile. Null without a board, for a board in a space, and
 * when no chart on it may be posted (there would be nothing to show anyone).
 *
 *   boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })
 */
export function boardSharePayload({ dashboard, widgets = [], trackers = [], entriesByTracker = {}, session = null, now = new Date() } = {}) {
  if (!dashboard || inSpace(dashboard)) return null
  const name = boardName(dashboard)
  const trackerOf = (w) => (trackers || []).find((t) => t.uri === w?.value?.tracker) || null
  const charts = boardCharts(dashboard, widgets).map((w) => {
    const tracker = trackerOf(w)
    return { w, tracker, entries: (tracker && entriesByTracker?.[tracker.uri]) || [] }
  })
  const shown = charts.filter((c) => chartShareable(c.w, c.tracker, c.entries, now))
  if (!shown.length) return null
  const omitted = [
    ...new Set(
      charts
        .filter((c) => c.tracker && !shareableTracker(c.tracker))
        .map((c) => String(c.tracker.value?.name || '').trim() || 'A tracker'),
    ),
  ]
  const message = fitPostLines({ head: `${name}:`, lines: shown.map((c) => chartLine(c.w, c.tracker, c.entries, now)) })
  const headings = [...new Set(shown.map((c) => widgetTile(c.w, c.tracker, c.entries, now).heading))]
  const og = { kind: 'log', title: name, subtitle: clip(headings.join(' · '), 120), handle: session?.handle }
  const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: profileSharePath(session) })
  return {
    kind: 'log',
    message,
    embed: externalEmbed({ uri: link, title: `${name} · ${APP_NAME}`, description: `${clip(headings.join(', '), 200)}. ${TAGLINE}` }),
    link,
    ogImageUrl: ogImageUrl(og),
    subject: dashboard.uri || undefined,
    omitted: omitted.length ? omitted : undefined,
  }
}
