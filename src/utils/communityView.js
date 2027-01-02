// Community challenges (D-81) as the screens draw them: the page's sections,
// what a card says, and every word. Which challenges are one is community.js.
//
// PURE. Not for the shell (`check-community` holds that).
import { APP_NAME } from '../constants/app.js'
import { COMMUNITY_OWNER_HANDLE } from '../constants/community.js'
import { dayOf, longDay, phaseOf, rowLine, saidDay, whenWords } from './groups.js'
import { featuredLine } from './friendsGroups.js'

/** How many of the ones that are over the page lists before Show more. */
export const ENDED_SHOWN = 6
/** How many cards Groups and challenges shows, the rest a press away. */
export const SECTION_SHOWN = 2

const FAR = '9999-12-31'

/**
 * The page's three sections, from the community challenges held: `now`, the
 * ones running, ending soonest first; `soon`, the ones still to start, soonest
 * first; `ended`, the last to end first. By local days, as every screen reads
 * a challenge's window.
 */
export function communitySections(challenges, now = new Date()) {
  const out = { now: [], soon: [], ended: [] }
  for (const c of challenges || []) out[{ active: 'now', upcoming: 'soon', ended: 'ended' }[phaseOf(c.value, now)]].push(c)
  const by = (day, way) => (a, b) => way * day(a).localeCompare(day(b)) || String(a.value.name).localeCompare(String(b.value.name))
  out.now.sort(by((c) => dayOf(c.value.endDate) || FAR, 1))
  out.soon.sort(by((c) => dayOf(c.value.startDate) || FAR, 1))
  out.ended.sort(by((c) => dayOf(c.value.endDate), -1))
  return out
}

/** When, over a card's name: "13 days left", "Starts Sunday 1 November". */
export function cardWhen(v, now = new Date()) {
  const start = saidDay(v?.startDate)
  return phaseOf(v, now) === 'upcoming' && start ? `Starts ${longDay(start)}` : whenWords(v, now)
}

/** A card's words: `{ when, name, rule, about }`. What it is about is its maker's own text. */
export function cardWords(v, now = new Date()) {
  return {
    when: cardWhen(v, now),
    name: String(v?.name || '').trim() || 'A challenge',
    rule: rowLine(v, now).rule,
    about: String(v?.description || '').trim(),
  }
}

/** "214 people in, including Jonas", or '' where nobody is or it isn't known. */
export const cardPeople = (people, including = '') => (Number(people) > 0 ? featuredLine({ people, including }) : '')

/** What is said where there is none to show. `ended`: there have been some. */
export function emptyWords({ ended = false, host = false, signedOut = false } = {}) {
  const e = COMMUNITY_COPY.empty
  if (host) return { title: ended ? e.nothingOn : e.title, line: e.host }
  return { title: ended ? e.nothingOn : e.title, line: signedOut ? e.visitor : e.line }
}

export const COMMUNITY_COPY = Object.freeze({
  title: 'Community challenges',
  /** The section on Groups and challenges, and the word a tile on Friends has. */
  short: 'Community',
  about: `Run by ${APP_NAME}, open to everyone.`,
  now: 'On now',
  soon: 'Coming up',
  ended: 'Ended',
  more: 'Show more',
  join: 'Join',
  empty: Object.freeze({
    title: 'No community challenges yet',
    nothingOn: 'Nothing on right now',
    line: `When ${APP_NAME} starts one, it shows here and in your notifications.`,
    visitor: `When ${APP_NAME} starts one, it shows here.`,
    host: 'The next one you start shows here, and in everyone’s notifications.',
  }),
  /** You blocked the account that hosts them. */
  shut: Object.freeze({ title: `You blocked @${COMMUNITY_OWNER_HANDLE}`, line: 'It hosts the community challenges, so none are shown.', action: 'Blocked accounts' }),
  failed: Object.freeze({ title: 'The community challenges didn’t load', line: 'Check the connection and try again.', offline: 'They load when you’re back online.' }),
  stale: Object.freeze({ line: 'Couldn’t check for new ones. These are from earlier.', offline: 'You’re offline. These are from earlier.' }),
  /** For whoever has the app's account signed in here. */
  host: Object.freeze({
    start: 'Start a community challenge',
    elsewhere: `It opens in @${COMMUNITY_OWNER_HANDLE}, which hosts them.`,
  }),
  /** Making one, in the app's account (screens/groups/NewChallenge.jsx). */
  make: Object.freeze({
    kind: 'A community challenge',
    kindLine: `Everyone on ${APP_NAME} can find it and join, and it’s in their notifications.`,
    about: 'What it’s about',
    aboutNote: 'Optional',
    aboutHint: 'Shown on the challenge, and where it’s offered.',
    people: 'Leave it empty for a community challenge. Once anyone is invited, only they can join, and it isn’t listed.',
    made: 'It’s on the community page, and in everyone’s notifications when they next open the app.',
  }),
})
