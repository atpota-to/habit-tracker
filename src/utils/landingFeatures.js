// The landing's words under its board (pure): the headline's second line,
// and "What else it does", the section that shows what a sample week of
// tiles can't: trackers that log themselves from another app, challenges
// and groups, each a card with a three-row sample, then four shorter items
// (check-ins, books, films and coffee, workouts and routes, agent access).
//
// Each card says only what the app does today, in the app's own words:
// a source is named as the connection form names it (connection.js's
// KNOWN_SOURCES, an NSID only for an app the form doesn't know), a group's
// way in is GROUP_COPY's, and Groups says it is in beta. The samples are
// made up, as the board's week is, and nothing here opens anything.
// screens/landing/Features.jsx draws it; scripts/check-welcome.mjs holds it
// to those words.

import { knownSource } from './connection.js'
import { GROUP_COPY } from '../constants/groups.js'

/**
 * The headline tile's second line: whose the data is, and that other apps
 * read it. Two sentences, kept apart so a narrow tile breaks between them
 * and never inside one (the owner's pick of three, 2026-12-31).
 */
export const HERO_SUB_LINES = ['You own the data.', 'Other apps can use it too.']
export const HERO_SUB = HERO_SUB_LINES.join(' ')

export const FEATURES_TITLE = 'What else it does'

/** A source in the connection form's words: the app's name where the form knows it, else its NSID. */
export function sourceWords(collection) {
  return knownSource(collection)?.name || String(collection || '')
}

// Sample rows: { id, name, reading } with a tracker's `emoji` and `color`
// (a label id), or a person's or a group's `avatar` (their name, drawn as
// initials, never coloured). A tracker that logs itself carries the
// collection it counts as `source`.

const AUTO_ROWS = [
  { id: 'posts', emoji: '💬', color: 'plum', name: 'Posts', reading: '12 posts this week', source: 'app.bsky.feed.post' },
  { id: 'artists', emoji: '🎧', color: 'slate', name: 'New artists', reading: '87 of 100 artists', source: 'fm.teal.alpha.feed.play' },
  { id: 'writing', emoji: '✍️', color: 'mustard', name: 'Writing', reading: '3 essays this month', source: 'site.standard.document' },
]

const CHALLENGE_ROWS = [
  { id: 'books', emoji: '📚', color: 'kraft', name: 'Twelve books', reading: '7 of 12 books · 2nd of 5' },
  { id: 'stretch', emoji: '🤸', color: 'moss', name: 'Stretch every day', reading: '9-day streak · 1st of 4' },
  { id: 'rides', emoji: '🚴', color: 'slate', name: 'Easy rides', reading: '3 rides this week · 4th of 9' },
]

const GROUP_ROWS = [
  { id: 'group', avatar: 'Saturday Long Run', initials: 'SR', name: 'Saturday Long Run', reading: `24 members · ${GROUP_COPY.joinPolicy.open.short}` },
  { id: 'rowan', avatar: 'Rowan', name: 'Rowan', reading: 'Pace setter' },
  { id: 'imani', avatar: 'Imani', name: 'Imani', reading: 'Member' },
]

/** The three cards, in order: the first is the wide one. */
export const FEATURE_CARDS = [
  {
    id: 'auto',
    title: 'Trackers that log themselves',
    text: 'Connect a tracker to another Atmosphere app and it counts what you do there, from Bluesky posts to any other app’s records in your account.',
    sample: 'Three trackers that log themselves',
    rows: AUTO_ROWS.map((r) => ({ ...r, from: sourceWords(r.source) })),
  },
  {
    id: 'challenges',
    title: 'Challenges',
    text: 'Set a goal, invite friends, and everyone counts toward it with a tracker of their own.',
    sample: 'Three challenges',
    rows: CHALLENGE_ROWS,
  },
  {
    id: 'groups',
    title: 'Groups',
    tag: 'Beta',
    text: 'A group keeps its name, members and roles in every app that supports Atmosphere Groups.',
    sample: 'A group and two of its members',
    rows: GROUP_ROWS,
  },
]

/** The shorter items under the cards: { id, icon (a ui/icons name), word, text }. */
export const FEATURE_NOTES = [
  { id: 'checkins', icon: 'check', word: 'Check-ins', text: 'A check-in asks about the trackers you pick, one card at a time. About two minutes.' },
  { id: 'library', icon: 'book', word: 'Books, films and coffee', text: 'Kept in Bookhive, Popfeed and Arabica, so your shelf, your diary and your brews are there too.' },
  { id: 'workouts', icon: 'run', word: 'Workouts and routes', text: 'Bring in runs and rides from GPX or FIT files. A route is saved only if you turn routes on.' },
  { id: 'agent', icon: 'bubble', word: 'Agent access', text: 'An AI agent can read your trackers and log to them in your own account.' },
]
