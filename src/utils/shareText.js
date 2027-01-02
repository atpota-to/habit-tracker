// Default copy for the Bluesky posts the app composes: accountability logs,
// challenge invites, a check-in's summary, boards and charts, and plain
// referral invites. Pure: returns strings + an
// external-embed object. The compose sheet uses these as the *initial* editable
// message; mentions and the link card are attached at send time (see
// services/postService.js), so what the user types here stays plain text and the
// facet byte-offsets can't drift.
//
// Voice: plain and factual, a person noting their progress, not marketing. No
// emojis, no "follow along" cheerleading; the attached link card is the call to
// action on its own.
//
// Private fields (P8.3, D-26): a post is a broadcast surface. A form's
// column off your profile or in a private space never reaches one, and the
// owner's store rows are joined with their private parts, so `row.value`
// holds private values. Today a form posts no figure (shareLog.js), its
// auto-share triggers are cadence only, and a check-in summary names its
// rows only from a public naming column (`datasetShareLine`).
// Workouts (P8.5, D-28) meet the TRAP this way: the summary's workout line
// ("Ran 10.2 km in 52:10", `datasetShareLine`) reads a distance only from a
// public distance column (#fieldOnBroadcast) and every figure from each
// row's public value (#broadcastValue, never the joined row), so a moving
// time off your profile or private drops "in 52:10" and a distance that
// isn't public posts the count ("2 runs"); nothing of it goes into the OG
// card's params (the summary's carry the trackers' names only, and a route,
// below), and an auto-share still posts no workout figure
// (shareLog.js). Any later figure in a post must read the same way: only
// public inputs (fieldPrivacy.js#metricOnBroadcast, #goalOnBroadcast,
// #fieldOnBroadcast) from public values (#broadcastRows), nothing private in
// api/og.js's or utils/og.js's params (they carry whatever they are given).
// A link carries a page's address and a referral code, never a word or a
// figure.
// Routes (P8.6, D-28 decision 3) meet the TRAP the same way: the summary's
// OG card carries `route` and `color` only when exactly one shown
// answer (a public tracker, outside any space, no entry moved off your
// profile: #shareableAnswer) carries a route, and that route is the answer's
// PUBLIC entry's own (the caller passes fieldPrivacy.js#broadcastRoute's
// polyline: routes Public in effect, trimmed before it was written, never a
// part's), made coarse by og.js#ogRouteParam. No answer with a route, or
// more than one, and the summary's params are exactly as before. The post's
// words never carry a route, and neither does any other payload here
// (accountabilityPost and auto-share, boards, charts, invites).

import { externalEmbed, POST_MAX_GRAPHEMES } from './richtext.js'
import { ogImageUrl, ogRouteParam } from './og.js'
import { appOrigin, buildAppLink } from './appLink.js'
import { invitePath } from './inviteLink.js'
import { rankDescriptor } from './challenge.js'
import { figureUnit, measuredFigure } from './figures.js'
import { pluralize } from './format.js'
import { isSpaceUri } from './spaceUri.js'
import { namingField } from './dataset.js'
import { broadcastValue, fieldOnBroadcast, routeVisibility } from './fieldPrivacy.js'
import { countWords, isWorkout, rowReading, sportOf } from './workout.js'
import { colorIdOf } from './trackerGlyph.js'
import { APP_NAME, APP_TAGLINE as TAGLINE } from '../constants/app.js'

// The app's name and its one-line description come from constants/app.js,
// the one place that names the app.
export { APP_NAME }

// Accountability post body. `event` selects the framing — a routine log, a goal
// reached, a new personal record, or a streak milestone. `valueText` is the
// already-formatted datapoint (e.g. "5 km"), `streak` an optional day count.
// `period` names the window a total covers ("this week": "Run this week: 14.1
// of 20 km"); `total` marks a running total with no window ("Run so far: …"),
// so a sum is never worded as if it were one log. `includeStreak: false` is
// the settings' "Include the figure" off: the post names the tracker and
// carries no figure at all (no value, no streak, no count).
export function logPostText({ trackerName, kind, valueText, streak, note, custom, includeStreak = true, event = 'log', period = '', total = false } = {}) {
  const lines = []
  if (custom && String(custom).trim()) lines.push(String(custom).trim())
  const name = trackerName || 'my tracker'
  const figure = includeStreak !== false
  const val = figure && valueText ? `${valueText}` : ''
  const when = val && period ? ` ${period}` : ''
  if (event === 'goal') {
    lines.push(`Hit my goal on ${name}${when}${val ? `: ${val}` : ''}.`)
  } else if (event === 'record') {
    lines.push(`New best on ${name}${val ? `: ${val}` : ''}.`)
  } else if (event === 'streak') {
    lines.push(figure && streak ? `${streak}-day streak on ${name}.` : `Kept my streak going on ${name}.`)
  } else if (kind === 'time') {
    // `valueText` is an already-formatted duration (formatDuration) when the
    // caller supplies one; without it the post still reads honestly.
    let head = val ? `${val} of ${name} today` : `Logged time on ${name} today`
    if (figure && streak >= 2) head += ` · ${streak}-day streak`
    lines.push(head)
  } else if (kind === 'list') {
    const snippet = note ? `: “${String(note).replace(/\s+/g, ' ').trim().slice(0, 140)}”` : ''
    lines.push(`New entry in ${name}${snippet}`)
  } else if (kind === 'project') {
    lines.push(`Milestone done on ${name}${val ? ` (${val})` : ''}.`)
  } else {
    let head = !val ? `Logged ${name}` : when ? `${name}${when}: ${val}` : total ? `${name} so far: ${val}` : `Logged ${name}: ${val}`
    if (figure && streak >= 2) head += ` · ${streak}-day streak`
    lines.push(head)
  }
  return lines.join('\n')
}

// External link card for an accountability post. `event`/`valueText`/`streak`
// tune the card copy; `image` (optional) is a pre-uploaded thumb blob ref.
// `period` follows the figure ("14.1 of 20 km this week"); `nameOnly` (the
// figure turned off) keeps every figure off the card too.
export function logCardEmbed({ link, trackerName, event = 'log', valueText, streak, image, period = '', nameOnly = false }) {
  const name = trackerName || 'My tracker'
  const val = nameOnly ? '' : valueText
  let title = `${name} · ${APP_NAME}`
  if (event === 'goal') title = `Goal reached: ${name}`
  else if (event === 'record') title = `Personal record: ${name}`
  else if (event === 'streak') title = nameOnly || !streak ? `Streak: ${name}` : `${streak}-day streak: ${name}`
  return externalEmbed({
    uri: link,
    title,
    description: val ? `${val}${period ? ` ${period}` : ''} · ${TAGLINE}` : `${TAGLINE} Your records stay in your own account.`,
    image,
  })
}

/**
 * A tracker's accountability post (auto-share and its previews), whole:
 * `{ message, embed, link, ogImageUrl }`. The figure comes from
 * utils/shareLog.js#logShareFigure (`{ valueText, period, total, streak }`);
 * `share` is the tracker's share config (or a draft of it, for Preview):
 * its `message` heads the post and `includeStreak: false` leaves every
 * figure out, from the text, the card and the OG image alike. The link opens
 * `to` (Home) and carries the referral code (`ref`).
 */
export function accountabilityPost({ name, substrate, event = 'log', figure = {}, note, share = null, handle, ref, to = '/' } = {}) {
  const nameOnly = share?.includeStreak === false
  const title = String(name || '').trim() || 'My tracker'
  const { valueText = '', period = '', total = false, streak = 0 } = figure || {}
  const og = { kind: event, title, handle: handle || undefined, subtitle: 'Public accountability in the Atmosphere' }
  if (!nameOnly) {
    if (event === 'streak' && streak) {
      og.value = String(streak)
      og.unit = 'days'
    } else if (valueText) {
      og.value = period ? `${valueText} ${period}` : valueText
    }
  }
  const link = buildAppLink({ ref, path: to })
  const message = logPostText({
    trackerName: name,
    kind: substrate,
    valueText,
    period,
    total,
    streak,
    note,
    event,
    custom: share?.message,
    includeStreak: !nameOnly,
  })
  const embed = logCardEmbed({ link, trackerName: name, event, valueText, period, streak, nameOnly })
  return { message, embed, link, ogImageUrl: ogImageUrl(og) }
}

// Default editable body for a league invite. The record is still a
// `…challenge` (the lexicon does not move), but every screen calls it a
// LEAGUE, and this copy was the one place the old noun reached other people.
// Mentions of the invitees are appended by the composer, not baked in here.
export function challengeInviteText({ challengeName, unit, goalType } = {}) {
  const name = challengeName || 'a league'
  const how = goalType === 'streak' ? 'the longest streak' : goalType === 'limit' ? 'staying under the cap' : unit ? `the most ${unit}` : 'the top spot'
  return `I started a league on ${APP_NAME}: “${name}”. Come compete for ${how}.`
}

export function challengeCardEmbed({ link, challengeName, description }) {
  return externalEmbed({
    uri: link,
    title: `${challengeName || 'League'} · ${APP_NAME}`,
    description: description || `Join this league and track together in the Atmosphere.`,
  })
}

// Default editable body for a plain "join the app" referral invite.
export function referralInviteText() {
  return `I’m tracking my habits and goals on ${APP_NAME}, an open app in the Atmosphere where your data stays yours.`
}

export function inviteCardEmbed({ link, handle }) {
  const who = handle ? `@${String(handle).replace(/^@/, '')}` : ''
  return externalEmbed({
    uri: link,
    title: `Join ${who} on ${APP_NAME}`.replace(/\s+/g, ' ').trim(),
    description: `${TAGLINE} Your records stay in your own account.`,
  })
}

// Sharing an Insights widget / report stat.
export function widgetPostText({ title, valueText, sublabel } = {}) {
  return `${title || 'My progress'}${valueText ? `: ${valueText}` : ''}${sublabel ? ` (${sublabel})` : ''}`
}
export function widgetCardEmbed({ link, title, valueText, image }) {
  return externalEmbed({
    uri: link,
    title: `${title || 'My progress'} · ${APP_NAME}`,
    description: valueText ? `${valueText} · ${TAGLINE}` : TAGLINE,
    image,
  })
}

// ---- whole compose payloads (salvaged from the legacy share buttons) ----
//
// Each returns the `openBskyCompose` payload (data-map §2.19): `{ kind,
// message, mentions?, embed, link, ogImageUrl, subject?, omitted?,
// omittedAll? }`. The link is a page's own address with the sharer's referral
// code (`session.handle`, else their DID), so it unfurls as that page does
// (D-44) and attributes a sign-up. `subject` is the at-uri of what is
// shared (a challenge, a board, a tracker), so the composer can refuse
// anything in a private space a second time and name a tracker that is off
// your profile; `omitted` names the trackers a summary or a board left out,
// `omittedAll` says none of its answers went in (the composer's one privacy
// sentence says why). A builder returns null when there is nothing it may
// share.

const refOf = (session) => session?.handle || session?.did
const handleOf = (session) => (session?.handle ? String(session.handle).replace(/^@/, '') : undefined)

// Where a shared link lands in the new UI (spec §6, data-map §5.6). These
// links are public and permanent, and whoever taps one is usually someone
// else, so they name public routes that keep resolving: a challenge's page, a
// tracker's own permalink (either renders for anyone), else Groups and
// challenges, else your profile. Never a route of your own (the
// Board is yours: a stranger would get the sign-in page, a signed-in reader
// their own board). A caller may pass its own `to`.
export const GROUPS_PATH = '/friends/groups'
export const BOARD_PATH = '/trackers/board'
const PUBLIC_RECORD = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/** A public record's permalink, `/profile/:did/:nsid/:rkey`, or null (not a repo at-uri). */
export function recordSharePath(uri) {
  const m = PUBLIC_RECORD.exec(String(uri || ''))
  return m ? `/profile/${m[1]}/${m[2]}/${m[3]}` : null
}

/** The page a challenge's share link opens: `/challenge/:did/:rkey`, as the app shows it, else Groups. */
export function challengeSharePath(challenge) {
  const m = PUBLIC_RECORD.exec(String(challenge?.uri || ''))
  return m ? `/challenge/${m[1]}/${m[3]}` : GROUPS_PATH
}

/** Your public profile, where a check-in's summary link lands: `/profile/<handle>` (else your DID, else Home). */
export function profileSharePath(session) {
  const who = handleOf(session) || session?.did
  return who ? `/profile/${who}` : '/'
}

/** Is this record in a private space (its `space`, or a space-form at-uri)? */
export function inSpace(record) {
  return !!(record?.space || isSpaceUri(record?.uri))
}

/**
 * May this tracker's figures go into a Bluesky post the app writes for you?
 * Only a public tracker in your public repo: never one off your profile
 * (`visibility: 'unlisted'`, kept off this app's feeds), never one in a space
 * (a public post would name what the space keeps off the network).
 */
export function shareableTracker(tracker) {
  if (!tracker || inSpace(tracker)) return false
  return tracker.value?.visibility === 'public'
}

const lowerFirst = (t) => `${String(t || '').charAt(0).toLowerCase()}${String(t || '').slice(1)}`

// The invite body in the new UI's words. `challengeInviteText` above keeps
// the legacy screens' "league" until they are deleted. `mine`: the one
// inviting made it.
function challengeInviteMessage({ challengeName, unit, goalType, wins, mine = true } = {}) {
  const name = challengeName || 'a challenge'
  const how = goalType === 'streak' ? `the ${lowerFirst(wins)}` : goalType === 'limit' ? 'staying under the cap' : unit ? `the most ${unit}` : 'the top spot'
  return `${mine ? 'I started' : 'I’m in'} a challenge on ${APP_NAME}: “${name}”. Come compete for ${how}.`
}

function challengeInviteEmbed({ link, challengeName, description }) {
  return externalEmbed({
    uri: link,
    title: `${challengeName || 'Challenge'} · ${APP_NAME}`,
    description: description || 'Join this challenge and track together in the Atmosphere.',
  })
}

/**
 * The people a post mentions, as the post needs them: `[{ did, handle }]`,
 * one per DID, the handle without its "@". A row without a handle is dropped,
 * since a mention facet is drawn over "@handle" in the text.
 */
export function cleanMentions(mentions = []) {
  const seen = new Set()
  const out = []
  for (const m of mentions || []) {
    const handle = String(m?.handle || '').replace(/^@/, '').trim()
    if (!m?.did || !handle || seen.has(m.did)) continue
    seen.add(m.did)
    out.push({ did: m.did, handle })
  }
  return out
}

/**
 * The Bluesky invite to a challenge: the invitees @-mentioned (`mentions`:
 * `[{ did, handle }]`; rows without a handle are dropped, since a mention
 * facet needs one), the challenge link card, and its OG image. `challenge` is
 * the record (`{ uri, value }`) or its value. The link is an invite's own
 * address (D-71, utils/inviteLink.js) and the picture is that address's card,
 * so the post and a pasted link look the same. Null for a challenge in a
 * space: a public post would name a door nobody outside the space can open,
 * so nothing is ever posted for one.
 */
export function challengeInvitePayload({ challenge, mentions = [], session = null } = {}) {
  if (inSpace(challenge)) return null
  const v = challenge?.value ?? challenge ?? {}
  const at = PUBLIC_RECORD.exec(String(challenge?.uri || ''))
  const path = (at && invitePath({ ref: refOf(session), to: { kind: 'challenge', actor: at[1], rkey: at[3] } })) || challengeSharePath(challenge)
  const link = `${appOrigin()}${path}`
  return {
    kind: 'challenge',
    // Composed once for everyone, in the inviter's units (D-25): "the most mi".
    message: challengeInviteMessage({
      challengeName: v.name,
      unit: figureUnit(v.template || {}),
      goalType: v.goal?.type,
      wins: rankDescriptor(v),
      mine: !at || !session?.did || at[1] === session.did,
    }),
    mentions: cleanMentions(mentions),
    embed: challengeInviteEmbed({ link, challengeName: v.name, description: v.description }),
    link,
    ogImageUrl: ogImageUrl({ path }),
    subject: challenge?.uri || undefined,
  }
}

/**
 * Share a whole board by its title and how many charts it holds (the legacy
 * report share; utils/shareBoard.js#boardSharePayload is the Board's, with
 * the public charts' figures). The link lands on your profile (`to`
 * overrides): the board itself is yours alone. `dashboard` (optional) names
 * the record shared.
 */
export function reportSharePayload({ title, widgetCount = 0, session = null, to = null, dashboard = null } = {}) {
  if (dashboard && inSpace(dashboard)) return null
  const name = title || 'Untitled board'
  const sub = pluralize(widgetCount, 'chart')
  const og = { kind: 'log', title: name, subtitle: sub, handle: session?.handle }
  const link = buildAppLink({ ref: refOf(session), path: to || profileSharePath(session) })
  return {
    kind: 'log',
    message: widgetPostText({ title: name, sublabel: sub }),
    embed: widgetCardEmbed({ link, title: name, valueText: sub }),
    link,
    ogImageUrl: ogImageUrl(og),
    subject: dashboard?.uri || undefined,
  }
}

/**
 * Share one chart's headline figure: `heading` (the chart's title) and
 * `headline` (`{ value, unit?, sublabel? }`). Null without a headline, and
 * null when `tracker` (the chart's tracker, when the caller has it) may not be
 * shared: off your profile or in a space (`shareableTracker`). The link lands
 * on the tracker's public permalink, else your profile (`to` overrides).
 */
export function widgetSharePayload({ heading, headline, session = null, to = null, tracker = null } = {}) {
  if (!headline) return null
  if (tracker && !shareableTracker(tracker)) return null
  const valueText = `${headline.value}${headline.unit ? ` ${headline.unit}` : ''}`.trim()
  const og = {
    kind: 'log',
    title: heading,
    value: valueText,
    subtitle: headline.sublabel || undefined,
    handle: session?.handle,
  }
  const link = buildAppLink({ ref: refOf(session), path: to || recordSharePath(tracker?.uri) || profileSharePath(session) })
  return {
    kind: 'log',
    message: widgetPostText({ title: heading, valueText, sublabel: headline.sublabel }),
    embed: widgetCardEmbed({ link, title: heading, valueText }),
    link,
    ogImageUrl: ogImageUrl(og),
    subject: tracker?.uri || undefined,
  }
}

// ---- a check-in's summary (D3 "Share to Bluesky") ----

const codePoints = (s) => Array.from(String(s || '')).length
const clip = (s, n) => {
  const pts = Array.from(String(s || '').replace(/\s+/g, ' ').trim())
  return pts.length > n ? `${pts.slice(0, n - 1).join('').trimEnd()}…` : pts.join('')
}
const nameOfTracker = (t) => String(t?.value?.name || '').trim() || 'A tracker'

/** One answer's line, as long as a post line may be. */
export const SUMMARY_ANSWER_MAX = 60

/**
 * A form's answer as one line of the summary's post (D3): what its rows are,
 * named by the form's naming column ("Squat, Bench press", each name once;
 * a row with no name reads "Row 2", as the card's rows do), from each row's
 * PUBLIC value (fieldPrivacy.js#broadcastValue, never the joined row). When
 * the naming column isn't public (off your profile, in a private space) the
 * line is how many rows there were ("3 rows"), so no unlisted or private
 * value is ever posted (P8.3, D-26). '' with no rows. A form with no column
 * visibility reads exactly as before. A workout (P8.5) says how far, in its
 * sport's words (`workoutShareLine`).
 */
export function datasetShareLine(tracker, rows = []) {
  const list = Array.isArray(rows) ? rows : []
  if (!list.length) return ''
  if (isWorkout(tracker)) return workoutShareLine(tracker, list)
  const namer = namingField(tracker?.value?.fields || [])
  if (inSpace(tracker) || (namer && !fieldOnBroadcast(tracker, namer))) return pluralize(list.length, 'row')
  const names = list.map((e, i) => {
    const fv = (broadcastValue(tracker, e)?.fields || []).find((x) => x?.key === namer?.key)
    return String(fv?.text || fv?.choice || '').trim() || `Row ${i + 1}`
  })
  return [...new Set(names)].join(', ')
}

/**
 * A workout's answer as one line of the summary's post: one row "Ran 10.2
 * km", with " in 52:10" when its moving time is public too; several rows
 * their summed distance, "Ran 15.2 km across 2 runs" (SPORTS' past: "Rode",
 * "Swam"…; a sport this app doesn't know reads its row, or "15.2 km across 2
 * workouts"). The distance in the composer's units (D-25: "Ran 6.34 mi"; a
 * swim's metres or yards). Read only from a public distance column, from
 * each row's PUBLIC value (fieldPrivacy.js#broadcastValue, never the joined
 * row): a distance off your profile, private or in a space, or no row
 * saying how far, posts the count ("2 runs", "1 run").
 */
function workoutShareLine(tracker, list) {
  const sport = sportOf(tracker)
  const count = countWords(list.length, sport)
  const col = (tracker?.value?.fields || []).find((f) => f?.key === 'distance')
  if (inSpace(tracker) || !col || !fieldOnBroadcast(tracker, col)) return count
  const read = list.map((e) => rowReading(tracker, { value: broadcastValue(tracker, e) || {} })).filter(Boolean)
  const far = read.filter((r) => r.distance > 0 && r.distanceText)
  if (!far.length) return count
  if (list.length === 1) {
    const r = far[0]
    if (!sport.past) return r.text
    return `${sport.past} ${r.distanceText}${r.movingText ? ` in ${r.movingText}` : ''}`
  }
  const total = far.reduce((n, r) => n + r.distance, 0)
  const text = measuredFigure(tracker, total, { field: 'distance' })
  if (!text) return count
  return `${sport.past ? `${sport.past} ` : ''}${text} across ${count}`
}

/**
 * May this answer go into the summary's post? Its tracker is shareable
 * (public, not in a space) and no entry it wrote was moved off your profile
 * on its own (`setEntryVisibility`).
 */
export function shareableAnswer(answer) {
  if (!answer || !shareableTracker(answer.tracker)) return false
  if (!String(answer.text || '').trim()) return false
  return !(answer.entries || []).some((e) => e?.value?.visibility === 'unlisted')
}

/**
 * A post of lines that fits (300, counted as the composer counts): the head,
 * as many `lines` as fit with the rest counted ("And 2 more."), then the
 * tail, which always stays. Lines are clipped by the caller.
 */
export function fitPostLines({ head = '', lines = [], tail = '' } = {}) {
  const compose = (n) => {
    const rest = lines.length - n
    return [head, ...lines.slice(0, n), rest > 0 ? `And ${rest} more.` : '', tail].filter(Boolean).join('\n')
  }
  let n = lines.length
  let message = compose(n)
  while (n > 1 && codePoints(message) > POST_MAX_GRAPHEMES) message = compose(--n)
  return message
}

/**
 * The post for a check-in's summary (D3): the check-in's name, then one line
 * per answer from a PUBLIC tracker ("Run: 5.9 km"), then the streak when the
 * caller passes it (only when you show it on your profile, D-10). Answers
 * from trackers off your profile or in a space never go in, and are named in
 * `omitted` so the composer can say so. When nothing answered may be shared,
 * the post is the check-in alone ("Evening check-in done.", and the streak)
 * with `omittedAll`, so the composer says your answers are left out. Null
 * when nothing was answered.
 *
 *   checkinSummaryPayload({ name: 'Evening check-in', answers: [{ tracker, text: '5.9 km', entries, route? }],
 *     dateLabel?: 'Saturday 17 October' (an earlier day), streak?: '24 days', session, to? })
 *
 * The message fits a post (fitPostLines): answers that don't fit become
 * "And 2 more." The link lands on your public profile.
 *
 * An answer's `route` is a workout's PUBLIC route polyline (its public
 * entry's, fieldPrivacy.js#broadcastRoute: never a part's). When exactly one
 * shown answer carries one, the OG card carries it, coarse
 * (og.js#ogRouteParam), with the tracker's colour (`color`, a label id), and
 * the card draws the line (D-28 decision 3); otherwise neither key is there.
 */
export function checkinSummaryPayload({ name = 'Check-in', dateLabel = '', answers = [], streak = '', session = null, to = null } = {}) {
  const given = (answers || []).filter((a) => a?.tracker && String(a.text || '').trim())
  if (!given.length) return null
  const shown = given.filter(shareableAnswer)
  const omitted = [...new Set(given.filter((a) => !shareableAnswer(a)).map((a) => nameOfTracker(a.tracker)))]
  const title = String(name || '').trim() || 'Check-in'
  const head = dateLabel ? `${title}, ${dateLabel}.` : `${title} done.`
  const lines = shown.map((a) => `${clip(nameOfTracker(a.tracker), 40)}: ${clip(a.text, SUMMARY_ANSWER_MAX)}`)
  const tail = streak ? `Check-in streak: ${clip(streak, 20)}.` : ''
  const message = fitPostLines({ head, lines, tail })

  const names = shown.map((a) => nameOfTracker(a.tracker))
  const og = { kind: 'log', title, subtitle: names.length ? clip(names.join(' · '), 120) : undefined, handle: session?.handle, ...summaryRoute(shown) }
  const link = buildAppLink({ ref: refOf(session), path: to || profileSharePath(session) })
  return {
    kind: 'log',
    message,
    embed: externalEmbed({ uri: link, title: `${title} · ${APP_NAME}`, description: names.length ? `${clip(names.join(', '), 200)}. ${TAGLINE}` : TAGLINE }),
    link,
    ogImageUrl: ogImageUrl(og),
    omitted: omitted.length ? omitted : undefined,
    omittedAll: shown.length ? undefined : true,
  }
}

// The summary card's route: `{ route, color }` when exactly one shown answer
// carries a public route (its tracker's routes still Public in effect), else
// {}. The polyline is the stored public route's; ogRouteParam makes it coarse.
function summaryRoute(shown) {
  const routed = shown.filter((a) => typeof a.route === 'string' && a.route && routeVisibility(a.tracker) === 'public')
  if (routed.length !== 1) return {}
  const route = ogRouteParam(routed[0].route)
  return route ? { route, color: colorIdOf(routed[0].tracker) } : {}
}

// ---- the plain invite to the app (the invites page, P6.15) ----

/**
 * "Come and track with me": `referralInviteText`, the invite card and your
 * invite link (D-71: an address of its own that names you, by handle, else by
 * DID), its picture that address's card. Null without a session (there is
 * nobody to credit).
 */
export function referralInvitePayload({ session = null } = {}) {
  const path = invitePath({ ref: refOf(session) })
  if (!path) return null
  const link = `${appOrigin()}${path}`
  return {
    kind: 'invite',
    message: referralInviteText(),
    embed: inviteCardEmbed({ link, handle: handleOf(session) }),
    link,
    ogImageUrl: ogImageUrl({ path }),
  }
}

/**
 * The same to an Atmosphere Group (D-34): `group` is `{ did, handle, name }`.
 * Writing this post says in public that you are in the group, which nothing
 * else here does, so the Invite sheet says so beside it. Null with nobody to
 * credit or a group with no address.
 */
export function groupInvitePayload({ session = null, group = null } = {}) {
  const to = { kind: 'group', actor: group?.handle || group?.did }
  const path = group ? invitePath({ ref: refOf(session), to }) : null
  if (!path || path === invitePath({ ref: refOf(session) })) return null
  const link = `${appOrigin()}${path}`
  const name = String(group.name || '').trim() || 'my group'
  return {
    kind: 'invite',
    message: `I’m in ${name} on ${APP_NAME}, a group that tracks together. Come and join us.`,
    embed: externalEmbed({ uri: link, title: `Join ${name} on ${APP_NAME}`, description: TAGLINE }),
    link,
    ogImageUrl: ogImageUrl({ path }),
  }
}
