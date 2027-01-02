// The groups on the group host we run (D-70): what the page that lists them
// says, and what the server's answer reads as. Pure: the service
// (services/hostedGroupsService.js), the page (screens/settings/HostedGroups.jsx),
// its row in Settings and scripts/check-group-census.mjs all go by it.
//
// It counts people and nothing else. Who is in a group, who runs it and what
// is in it never reach this app's server (group-host/census.sql), so there is
// nothing here to show or to leave out. A group's name is read apart, and only
// where the group lets anyone read it.
import { parseDayKey } from './dates.js'
import { dateInWords, formatNum } from './format.js'
import { clockTime } from './timeOfDay.js'

export const HOSTED_ROW = 'Groups we host'

/** Who has the row on Admin (D-71): a moderator (D-66) or an admin (D-55), where the host is ours. */
export const hostedRowShown = ({ moderator = false, admin = false, hosts = false } = {}) => hosts === true && (moderator === true || admin === true)

const DAY = 24 * 60 * 60 * 1000
const STATES = ['on', 'off', 'down', 'arriving']
const COUNTS = ['ready', 'unset', 'failed']
const many = (n, one) => `${formatNum(n)} ${n === 1 ? one : `${one}s`}`
const whole = (v) => (Number.isSafeInteger(v) && v >= 0 ? v : null)

/** The server's answer as `{ counts, at, people, groups }`, or null for one that isn't a list. */
export function readHosted(data) {
  if (!data || typeof data !== 'object' || data.success !== true || !Array.isArray(data.groups)) return null
  const counts = COUNTS.includes(data.counts) ? data.counts : 'failed'
  const ready = counts === 'ready'
  const groups = data.groups
    .filter((g) => typeof g?.did === 'string' && g.did.startsWith('did:'))
    .map((g) => ({
      did: g.did,
      address: typeof g.address === 'string' && g.address ? g.address : null,
      since: /^\d{4}-\d{2}-\d{2}$/.test(g.since) ? g.since : null,
      members: ready ? whole(g.members) : null,
      state: STATES.includes(g.state) ? g.state : 'on',
      // Unknown where the host only said which groups there are: asked of the host then.
      named: g.public !== false,
    }))
  return { counts, at: ready && Number.isFinite(data.at) ? data.at : null, people: ready ? whole(data.people) : null, groups }
}

/** How they can be put in order, once there are figures to go by. */
export const HOSTED_ORDERS = [
  { value: 'newest', label: 'Newest' },
  { value: 'largest', label: 'Largest' },
]

// The ones whose address couldn't be read, last.
const byAddress = (a, b) => !a.address - !b.address || (a.address || a.did).localeCompare(b.address || b.did, 'en')
const byNewest = (a, b) => (b.since || '').localeCompare(a.since || '') || byAddress(a, b)

export function sortHosted(groups, order = 'newest') {
  const list = [...(groups || [])]
  return order === 'largest' ? list.sort((a, b) => (b.members ?? -1) - (a.members ?? -1) || byNewest(a, b)) : list.sort(byNewest)
}

/** How many came in the last `days` days. The host says the day, in UTC, and no time. */
export function startedLately(groups, now = new Date(), days = 30) {
  const from = new Date(now.getTime() - days * DAY).toISOString().slice(0, 10)
  return (groups || []).filter((g) => g.since && g.since > from).length
}

/** The figures over the list: what there is, and only what was counted. */
export function hostedFigures(view, now = new Date()) {
  const figures = [{ key: 'groups', label: 'Groups', value: formatNum(view.groups.length) }]
  if (view.counts !== 'ready') return figures
  // The rows add up to more: someone in three groups is in three of them.
  if (view.people != null) figures.push({ key: 'people', label: 'People in them', value: formatNum(view.people), note: 'Each counted once' })
  figures.push({ key: 'new', label: 'New in the last 30 days', value: formatNum(startedLately(view.groups, now)) })
  return figures
}

const STATE_WORDS = { off: 'Switched off', down: 'Taken down', arriving: 'Moving here' }

/** "Here since 1 Jan", with the year once it isn't this one. A group can have come here from another host, so never "Started". */
function sinceWords(since, now) {
  if (!since) return ''
  const d = parseDayKey(since)
  const year = d.getFullYear() === now.getFullYear() ? undefined : 'numeric'
  return `Here since ${dateInWords(d, { year, month: 'short', day: 'numeric' })}`
}

/**
 * One group's row: `{ title, subtitle, value, opens }`. `name` is its own, read
 * from a profile anyone may read, or '' where there is none to read: then its
 * address, which is public, is what it is called here. A group that isn't on
 * has no page to open, and the host may not say its address either: its DID,
 * as public, then tells it from the next.
 */
export function hostedRow(group, name = '', now = new Date()) {
  const address = group.address ? `@${group.address}` : ''
  return {
    title: name || address || 'Address not given',
    // One still on its way isn't here since any day.
    subtitle: [STATE_WORDS[group.state], name ? address : '', address ? '' : group.did, group.state === 'arriving' ? '' : sinceWords(group.since, now)].filter(Boolean).join(' · '),
    value: group.members == null ? '' : many(group.members, 'member'),
    opens: group.state === 'on',
  }
}

/** Under the list, always: what this page doesn't know. */
export const HOSTED_NOTE = 'This never says who is in a group or what they share there.'

// Counted every 15 minutes (group-host/group-host-census.timer), so an hour means it has stopped.
const STALE = 60 * 60 * 1000

/** When the figures are from: the time, or that they are old. '' where nothing was counted. */
export function countedWords(view, now = new Date()) {
  if (view?.counts !== 'ready' || !view.at) return ''
  const age = now.getTime() - view.at
  if (age < STALE) return `Counted at ${clockTime(view.at)}.`
  const hours = Math.floor(age / STALE)
  const ago = hours < 24 ? many(hours, 'hour') : many(Math.floor(hours / 24), 'day')
  return `Counted ${ago} ago. The host counts every 15 minutes, so something there has stopped.`
}

/** Why there is no figure beside each group, over the list. '' where there is. */
export function uncountedWords(counts) {
  if (counts === 'unset') return 'Counting the people in each isn’t set up on the group host yet, so this is only which groups there are.'
  if (counts === 'failed') return 'The group host didn’t send its count, so this is only which groups there are.'
  return ''
}

/** The page where there is no list, by the hook's `status`. */
export const HOSTED_EMPTY = {
  denied: { title: 'This page is for moderators and admins', body: 'This account isn’t one.' },
  elsewhere: { title: 'We don’t host any groups', body: 'Groups started in this app are kept by another host.' },
  none: { title: 'No groups yet', body: 'A group started in this app shows here.' },
  failed: { title: 'The groups didn’t load', body: 'Check the connection and try again.', offline: 'They load when you’re back online.' },
}
