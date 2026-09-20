// Bottom-tab navigation config. The tab bar shows five tabs; their order is
// user-customizable (drag-to-reorder in Settings) and adapts to handedness.
//
// The stored order (`preferences.navOrder`) is kept in the RIGHT-HAND display
// frame (left→right). Left-hand mirrors it (row-reversed), so a tab that sits
// under the right thumb for a right-hander sits under the left thumb for a
// left-hander. Switching hands therefore mirrors the bar automatically, and the
// drag editor in Settings is WYSIWYG: it shows the live order and un-mirrors
// back to the canonical frame before saving.

import { Home, Radio, Trophy, CircleUser, BarChart3 } from 'lucide-react'

// Tab metadata, keyed by a stable id that's what we persist in `navOrder`.
// `label` is the full, formal name — aria-labels and the Settings reorder
// editor. `short` is the WORD the chrome shows.
//
// NAVIGATION IS WORDS (docs/multitrack.md rule 4). No tab icon, no
// abbreviation, no stump: five whole words that fit a 320px phone and read as
// names rather than truncation. Multitrack renames the surfaces after what
// they hold, which is also what the artboards' tab row says
// (Week.dc.html):
//
//   Tracks     the multitrack — every track across this week
//   Sessions   the shared timeline: what people logged, as tracks or a Log
//   Charts     the Insights tab: dashboards and reports
//   Leagues    the Challenges tab: the place you compete
//   You        your profile — and, from here, notifications, paper and settings
//
// `Icon` is a leftover of the retired rail and is referenced by nothing in
// the chrome any more; the keys, the routes and the mirroring below are
// preserved exactly (§L).
export const TABS = {
  // `alsoActive`: other paths that keep this tab lit — the Log is the same
  // records read down the page, not a sixth section (docs/multitrack.md §F).
  trackers: { key: 'trackers', to: '/', end: true, label: 'Trackers', short: 'Tracks', Icon: Home, alsoActive: ['/log'] },
  feed: { key: 'feed', to: '/feed', label: 'Feed', short: 'Sessions', Icon: Radio },
  insights: { key: 'insights', to: '/insights', label: 'Insights', short: 'Charts', Icon: BarChart3 },
  challenges: { key: 'challenges', to: '/challenges', label: 'Challenges', short: 'Leagues', Icon: Trophy },
  profile: { key: 'profile', to: '/profile', label: 'Profile', short: 'You', Icon: CircleUser },
}

export const TAB_KEYS = Object.keys(TABS)

// Default order in the right-hand frame: the home tab (Trackers) lands rightmost,
// under the right thumb. Left-hand reverses this so Trackers lands leftmost.
export const DEFAULT_NAV_ORDER = ['insights', 'challenges', 'feed', 'profile', 'trackers']

// Sanitize a stored order: keep only known keys, drop dupes, then append any
// missing tabs (so a build that adds a tab later still renders it) in default
// order. Always returns every tab exactly once.
export function normalizeOrder(order) {
  const seen = []
  for (const k of Array.isArray(order) ? order : []) {
    if (TAB_KEYS.includes(k) && !seen.includes(k)) seen.push(k)
  }
  for (const k of DEFAULT_NAV_ORDER) if (!seen.includes(k)) seen.push(k)
  return seen
}

// The canonical (right-hand-frame) order to persist/edit against: the user's
// saved order if present, else the default.
export function canonicalOrder(navOrder) {
  return normalizeOrder(navOrder && navOrder.length ? navOrder : DEFAULT_NAV_ORDER)
}

// The left→right display order for the current hand.
export function displayOrder(navOrder, hand) {
  const order = canonicalOrder(navOrder)
  return hand === 'left' ? [...order].reverse() : order
}

// Convert an edited display order (as shown for `hand`) back to the canonical
// right-hand frame for storage.
export function toCanonical(displayed, hand) {
  return hand === 'left' ? [...displayed].reverse() : displayed
}
