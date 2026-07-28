// Bottom-tab navigation config. The tab bar shows four tabs; their order is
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
// `label` is the full name — aria-labels, the Settings reorder editor, the
// desktop rail. `short` is the word the DOCK shows.
//
// THE DOCK SHOWS WHOLE WORDS. NO ABBREVIATIONS.
// The old codes were Observatory leftovers: the home tab read "Sky" (a design
// that no longer exists), Insights read "Ins" and Challenges read "Chal", which
// on a real phone look like truncation bugs rather than names.
//
// Five tabs plus the action cell share 288px of content at 320px — 46px each,
// 38px of it text — so the budget is genuinely about five characters per tab
// (see the .04em dock tracking in styles/main/50-chrome.css). Full names do not
// fit at any width: "CHALLENGES" alone measures 87px. So each tab gets a
// complete, ordinary word instead of a clipped one:
//
//   Home    the tracker list — where you land
//   Feed    unchanged
//   Stats   the Insights tab: charts and reports
//   Arena   the Challenges tab: the place you compete
//   You     your profile
//
// If a future tab genuinely needs a longer word, change what the dock SHOWS
// (fewer tabs, or the word moves to the rail) — never ship a stump.
export const TABS = {
  trackers: { key: 'trackers', to: '/', end: true, label: 'Trackers', short: 'Home', Icon: Home },
  feed: { key: 'feed', to: '/feed', label: 'Feed', short: 'Feed', Icon: Radio },
  insights: { key: 'insights', to: '/insights', label: 'Insights', short: 'Stats', Icon: BarChart3 },
  challenges: { key: 'challenges', to: '/challenges', label: 'Challenges', short: 'Arena', Icon: Trophy },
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
