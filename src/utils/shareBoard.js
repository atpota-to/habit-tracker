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
//
// Private fields (P8.3, D-26): a post is a broadcast surface, and the
// owner's rows are joined with their private parts. A chart of a public form
// is held back (`chartHeldBack`) when its figure would read anything that
// isn't public: its column, or a total over one, off your profile or in a
// private space; a rate or a goal line while the goal reads such a column;
// or a row that keeps the column in its part (a column made public after
// rows were written). A board's post names such a tracker as left out. What
// is posted is worked out from the rows' public values
// (fieldPrivacy.js#broadcastRows), the same figure the tile shows once none
// of that holds. The OG card is built from the payload downstream, so it
// never carries such a figure either. A tracker with no column visibility
// posts exactly as before.

import { APP_TAGLINE as TAGLINE } from '../constants/app.js'
import { boardCharts, boardName, leadStat, widgetTile } from './dashboard.js'
import { APP_NAME, fitPostLines, inSpace, profileSharePath, shareableTracker, widgetSharePayload } from './shareText.js'
import { broadcastRows, fieldOnBroadcast, goalInputs, goalOnBroadcast, partKeysOf, rollupInputs, rollupVisibility } from './fieldPrivacy.js'
import { forOthers } from './format.js'
import { externalEmbed } from './richtext.js'
import { ogImageUrl } from './og.js'
import { buildAppLink } from './appLink.js'

const clip = (s, n) => {
  const pts = Array.from(String(s || '').replace(/\s+/g, ' ').trim())
  return pts.length > n ? `${pts.slice(0, n - 1).join('').trimEnd()}…` : pts.join('')
}

// Chart types that draw the goal as a line when `showGoal` is set
// (utils/charts.js#widgetModel: bars and the day lines).
const NO_GOAL_LINE = new Set(['stat', 'distribution', 'heatmap'])

// A chart's tile as a post shows it: from the rows' public values, its figures written once for others.
const tileOf = (widget, tracker, entries, now) => forOthers(() => widgetTile(widget, tracker, broadcastRows(tracker, entries), now))

/**
 * Is a chart of a PUBLIC tracker held back from a post because its figure
 * would read something that isn't public (P8.3, D-26)? True when:
 *   - its source (a form's `config.basis` and `fieldKey`) is a column whose
 *     own visibility isn't public (fieldPrivacy.js#fieldOnBroadcast), or a
 *     total that reads one (#rollupVisibility);
 *   - it leads with the rate the goal was met, or draws the goal's line,
 *     while the goal reads such a column (#goalOnBroadcast);
 *   - any of its rows keeps one of the columns it reads in its private part
 *     (#partKeysOf: a column made public after rows were written), because
 *     the figure would be worked out from a part.
 * False for every chart of a tracker with no column visibility and no part
 * (anything but a form reads no column).
 */
export function chartHeldBack(widget, tracker, entries = []) {
  if (!widget || !tracker) return false
  const type = widget.value?.type || 'line'
  const cfg = widget.value?.config || {}
  const reads = []
  // A form's source (utils/charts.js#projectSeries; the tile's lead figure
  // reads it whatever the type). Anything but a form has no columns.
  const basis = cfg.basis || 'count'
  if (basis === 'field' && cfg.fieldKey) {
    if (!fieldOnBroadcast(tracker, cfg.fieldKey)) return true
    reads.push(cfg.fieldKey)
  } else if (basis === 'rollup' && cfg.fieldKey) {
    const inputs = rollupInputs(tracker, cfg.fieldKey)
    if (rollupVisibility(tracker, cfg.fieldKey).visibility !== 'public' || !inputs.every((f) => fieldOnBroadcast(tracker, f))) return true
    reads.push(...inputs.map((f) => f.key))
  }
  const readsGoal = leadStat(tracker, type, cfg) === 'rate' || (!!cfg.showGoal && !NO_GOAL_LINE.has(type))
  if (readsGoal) {
    if (!goalOnBroadcast(tracker)) return true
    reads.push(...goalInputs(tracker).map((f) => f.key))
  }
  if (!reads.length) return false
  const read = new Set(reads)
  return (entries || []).some((e) => partKeysOf(e).some((k) => read.has(k)))
}

/**
 * May this chart be posted? Its tracker is still there and shareable (public,
 * not in a space: shareText.js#shareableTracker), its figure reads nothing
 * that isn't public (`chartHeldBack`), and its tile has a figure.
 */
export function chartShareable(widget, tracker, entries = [], now = new Date()) {
  if (!widget || !tracker || !shareableTracker(tracker)) return false
  if (chartHeldBack(widget, tracker, entries)) return false
  const m = tileOf(widget, tracker, entries, now)
  return !m.missing && !!String(m.value || '').trim()
}

/** A chart's figure as one post line: "Run: 14.1 km (total, this week)", from the rows' public values. */
export function chartLine(widget, tracker, entries = [], now = new Date()) {
  const m = tileOf(widget, tracker, entries, now)
  const value = `${m.value}${m.unit ? ` ${m.unit}` : ''}`.trim()
  return `${clip(m.heading, 40)}: ${clip(value, 30)}${m.note ? ` (${clip(m.note, 40)})` : ''}`
}

/**
 * One chart's post: the tile's heading and lead figure with its words
 * ("Run: 14.1 km (total, this week)"), linking to its tracker's public
 * permalink. Null when the chart may not be posted (`chartShareable`).
 */
export function chartSharePayload({ widget, tracker, entries = [], session = null, now = new Date() } = {}) {
  if (!chartShareable(widget, tracker, entries, now)) return null
  const m = tileOf(widget, tracker, entries, now)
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
 * profile or in a space, and charts held back because their figure reads
 * something that isn't public (`chartHeldBack`), never go in, and their
 * trackers are named in `omitted`, which only the composer shows. The link
 * lands on your profile, and the payload never names a board kept in your
 * private space (D-50). Null without a board, and when no chart on it may be
 * posted (there would be nothing to show anyone).
 *
 *   boardSharePayload({ dashboard, widgets, trackers, entriesByTracker, session, now })
 */
export function boardSharePayload({ dashboard, widgets = [], trackers = [], entriesByTracker = {}, session = null, now = new Date() } = {}) {
  if (!dashboard) return null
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
        .filter((c) => c.tracker && (!shareableTracker(c.tracker) || chartHeldBack(c.w, c.tracker, c.entries)))
        .map((c) => String(c.tracker.value?.name || '').trim() || 'A tracker'),
    ),
  ]
  const message = fitPostLines({ head: `${name}:`, lines: shown.map((c) => chartLine(c.w, c.tracker, c.entries, now)) })
  const headings = [...new Set(shown.map((c) => tileOf(c.w, c.tracker, c.entries, now).heading))]
  const og = { kind: 'log', title: name, subtitle: clip(headings.join(' · '), 120), handle: session?.handle }
  const link = buildAppLink({ ref: session?.handle || session?.did, path: profileSharePath(session) })
  return {
    kind: 'log',
    message,
    embed: externalEmbed({ uri: link, title: `${name} · ${APP_NAME}`, description: `${clip(headings.join(', '), 200)}. ${TAGLINE}` }),
    link,
    ogImageUrl: ogImageUrl(og),
    subject: inSpace(dashboard) ? undefined : dashboard.uri || undefined,
    omitted: omitted.length ? omitted : undefined,
  }
}

/**
 * Is there a chart on this board that may be posted? True exactly when
 * `boardSharePayload` has a post (asserted by check-sharing), without
 * composing one: it stops at the first.
 */
export function canShareBoard({ dashboard, widgets = [], trackers = [], entriesByTracker = {}, now = new Date() } = {}) {
  if (!dashboard) return false
  return boardCharts(dashboard, widgets).some((w) => {
    const tracker = (trackers || []).find((t) => t.uri === w?.value?.tracker) || null
    return chartShareable(w, tracker, (tracker && entriesByTracker?.[tracker.uri]) || [], now)
  })
}
