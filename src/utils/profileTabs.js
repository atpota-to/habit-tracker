// A profile's tabs, as its address names them (pure). Apart from the rest of
// the page's words (utils/friendsProfile.js, which hands them on) because the
// router and the loading page ask too (app/nav.js, app/BootScreen.jsx), and
// those are in the app's first file.

/** The three views of a profile (D15), in order; the first is the default. */
export const PROFILE_TABS = [
  { value: 'trackers', label: 'Trackers' },
  { value: 'check-ins', label: 'Check-ins' },
  { value: 'badges', label: 'Badges' },
]

/** The two people lists a profile's counts open. */
export const PEOPLE_TABS = ['followers', 'following']

// Older links named the tabs differently (data-map §5.6: activity, trackers, people).
const LEGACY_TAB = { activity: 'check-ins', people: 'followers', checkins: 'check-ins' }

/**
 * A `:tab` route param as one of 'trackers' | 'check-ins' | 'badges' |
 * 'followers' | 'following'; no tab is 'trackers'; anything unknown is null
 * (not found).
 */
export function profileTab(param) {
  if (param == null || param === '') return 'trackers'
  const t = String(param).toLowerCase()
  const known = LEGACY_TAB[t] || t
  if (PROFILE_TABS.some((x) => x.value === known) || PEOPLE_TABS.includes(known)) return known
  return null
}

/** Is a tab one of the people lists (a sub-page, not a view of the profile)? */
export const isPeopleTab = (tab) => PEOPLE_TABS.includes(tab)
