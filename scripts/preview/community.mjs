// The community challenges' fakes (shoot.mjs --community [mode]; D-81): the
// ones the app hosts, each an ordinary challenge in its own account's repo,
// and the device they are started from.
//
// Every run has that account with none of them, since the app asks about them
// a few seconds after a launch. What --community adds:
//
//   open    four running or coming up and two that have ended; the account in
//           use only joins them (so may a visitor read them, --logged-out).
//           With --social, people are in them (communityPeople)
//   switch  the same, with @ethogram.app signed in on this device too, so the
//           page offers the switch to it
//   host    the account in use is the one that hosts them (the dev server is
//           started with VITE_COMMUNITY_OWNER_DID)
//   empty   `switch`, before there has been one
//   error   the account's host doesn't answer about them
//
// The account, its host and its session beside the sample's are the updates'
// (news.mjs): it is one account.

import { COMMUNITY_OWNER_DID } from '../../src/constants/community.js'
import { TRACKER_COLLECTIONS as C } from '../../src/services/trackerService.js'
import { tidFrom } from '../../src/utils/tid.js'
import { challengeDay } from './fixture.mjs'

/** 09:30 on the day `off` days back, where the device is. */
const morning = (now, off) => new Date(now.getFullYear(), now.getMonth(), now.getDate() - off, 9, 30)

export const COMMUNITY_MODES = ['open', 'switch', 'host', 'empty', 'error']
/** The modes in which the app's account is signed in on this device beside the sample's. */
export const COMMUNITY_BESIDE_MODES = ['switch', 'empty']

/** `--community [mode]`: the mode, `open` for the bare flag. */
export function parseCommunity(spec) {
  const mode = spec == null || spec === true || spec === '' ? 'open' : String(spec)
  if (!COMMUNITY_MODES.includes(mode)) throw new Error(`--community ${spec}: want one of ${COMMUNITY_MODES.join(', ')}`)
  return mode
}

// Made up, as every fixture's words are. `made`, `from` and `to` are days back.
const CHALLENGES = [
  {
    id: 'outside',
    made: 9,
    from: 4,
    to: -25,
    value: {
      name: 'Outside every day',
      description: 'Ten minutes is enough, whatever the weather.\n\nA walk, a run, a coffee on the step: if the sky was over you, it counts.',
      icon: '🌤️',
      substrate: 'number',
      goal: { type: 'streak', cadence: { frequency: 'daily' } },
      winBy: 'periods',
      template: { inputMethod: 'toggle', scale: 0, color: 'slate' },
    },
  },
  {
    id: 'pages',
    made: 16,
    from: 10,
    to: -44,
    value: {
      name: '500 pages before December',
      description: 'Any book, any language.',
      icon: '📚',
      substrate: 'number',
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase', targetValue: 500 },
      template: { inputMethod: 'value', unit: 'pages', scale: 0, color: 'plum' },
    },
  },
  {
    // One target for everyone together (`sharedTarget`, D-81 §14).
    id: 'together',
    made: 12,
    from: 9,
    to: -20,
    value: {
      name: 'Walk the Loire together',
      description: 'From the spring to the sea is a thousand kilometres. Every walk counts toward it.',
      icon: '🥾',
      substrate: 'number',
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
      sharedTarget: 1000000000,
      template: { inputMethod: 'value', unit: 'm', scale: 3, dimension: 'distance', color: 'kraft' },
    },
  },
  {
    id: 'stretch',
    made: 2,
    from: -6,
    to: -33,
    value: {
      name: 'Four weeks of stretching',
      description: 'Three days a week, four weeks.',
      icon: '🧘',
      substrate: 'number',
      goal: { type: 'streak', cadence: { frequency: 'weekly', timesPerPeriod: 3 } },
      winBy: 'periods',
      template: { inputMethod: 'toggle', scale: 0, color: 'moss' },
    },
  },
  {
    id: 'pushups',
    made: 60,
    from: 54,
    to: 25,
    value: {
      name: 'September push-ups',
      icon: '💪',
      substrate: 'number',
      goal: { type: 'reach', basis: 'value', aggregation: 'sum', direction: 'increase' },
      template: { inputMethod: 'value', unit: 'reps', scale: 0, color: 'brick' },
    },
  },
  {
    id: 'notes',
    made: 95,
    from: 90,
    to: 60,
    value: {
      name: 'A line a day',
      description: 'One sentence about the day, in August.',
      icon: '✍️',
      substrate: 'list',
      goal: { type: 'reach', basis: 'count', aggregation: 'sum', direction: 'increase' },
      template: { inputMethod: 'note', color: 'mustard' },
    },
  },
]

/** The challenges for `mode` in `owner`'s repo, as `{ mode, owner, rows: [{ id, uri, rkey, collection, value }] }`. */
export function buildCommunityFixture({ now, mode = null, owner = COMMUNITY_OWNER_DID }) {
  const out = { mode, owner, rows: [] }
  if (!mode || mode === 'empty' || mode === 'error') return out
  CHALLENGES.forEach((c, i) => {
    const when = morning(now, c.made)
    const rkey = tidFrom(when.getTime() * 1000, 40 + i)
    const made = when.toISOString()
    out.rows.push({
      id: c.id,
      uri: `at://${owner}/${C.challenge}/${rkey}`,
      rkey,
      collection: C.challenge,
      value: { $type: C.challenge, ...c.value, startDate: challengeDay(now, c.from), endDate: challengeDay(now, c.to), visibility: 'public', createdAt: made, updatedAt: made },
    })
  })
  return out
}

/** A target's shortcut: `community:<id or name>` is that one's page. */
export function communityPath(community, label) {
  const want = String(label || '').trim().toLowerCase()
  const hit = (community?.rows || []).find((r) => r.id === want || r.value.name.toLowerCase() === want)
  if (!hit) throw new Error(`No community challenge "${label}" in the fixture (--community ${community?.mode || 'none'}). Have: ${(community?.rows || []).map((r) => `${r.id} (${r.value.name})`).join(', ') || 'none'}`)
  return `/challenge/${community.owner}/${hit.rkey}`
}

/**
 * Who is in them, for the fake AppView (--social, socialFixture.mjs): friends
 * with a tracker of their own (`[friend, tracker, days back]`) and so many
 * strangers with copies, joined from `since` days back. `logs`: what the
 * first few strangers logged, a figure each (the first also the days back).
 */
export const COMMUNITY_PEOPLE = Object.freeze({
  outside: { friends: [['jonas', 'run', 4], ['mira', 'run', 3], ['sam', 'run', 3]], strangers: 211, since: 4, logs: { from: 4, days: [5, 5, 4, 4, 3, 2] } },
  pages: { friends: [], strangers: 57, since: 9, logs: { from: 9, days: [9, 8, 8, 6, 5, 4], value: [41, 38, 30, 33, 28, 22] } },
  together: { friends: [], strangers: 83, since: 9, logs: { from: 9, days: [9, 9, 8, 7, 6, 5], value: [11200, 9400, 7000, 6300, 5100, 4800] } },
  stretch: { friends: [['jonas', 'stretch', 1]], strangers: 18, since: 1 },
  pushups: { friends: [['ana', 'pushups', 54]], strangers: 96, since: 50, logs: { from: 50, days: [20, 20, 18, 16, 9], value: [60, 55, 52, 40, 35] } },
  notes: { friends: [], strangers: 41, since: 88 },
})
