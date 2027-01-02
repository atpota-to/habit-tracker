// What the shell says in Home's words (pure): the greeting and the date its
// loading page draws (app/BootPlaces.jsx), and when the next check-in reads
// as due (hooks/useNextCheckin.js, the sidebar's). They are Home's
// (utils/homeModel.js hands them on), and they live apart from it because the
// shell is in the app's first file: an import of Home's whole model there
// would bring a tracker page's and a challenge's words with it.

import { dayKey, normalizeSchedule } from './checkin.js'

const validDate = (d) => d instanceof Date && !Number.isNaN(d.getTime())

/** An upcoming check-in this close (minutes) reads as the hero's "6 to go" (D1 at 20:20, asking at 20:30). */
export const SOON_MINUTES = 60

/**
 * Does an upcoming occurrence read as due now? A set time later today
 * within SOON_MINUTES (D1 at 8:20 PM, asking at 8:30 PM: "6 to go", "It asks at
 * 8:30 PM, or start now"); a random moment never does. `next` is
 * utils/checkin.js#nextOccurrence's. Home's hero and the sidebar's chip
 * (hooks/useNextCheckin) both ask this, so they say the same at 20:20.
 */
export function dueSoon(checkin, next, now) {
  if (next?.state !== 'upcoming' || !validDate(now) || !validDate(next.at)) return false
  if (normalizeSchedule(checkin?.schedule).kind === 'random') return false
  return next.date === dayKey(now) && (next.at.getTime() - now.getTime()) / 60000 <= SOON_MINUTES
}

/** 'morning' before noon, 'afternoon' before six, then 'evening' (local time). */
export function partOfDay(now) {
  const h = validDate(now) ? now.getHours() : 12
  if (h < 12) return 'morning'
  if (h < 18) return 'afternoon'
  return 'evening'
}

/** "Good morning", "Good afternoon", "Good evening" by local time. */
export function greetingFor(now) {
  return `Good ${partOfDay(now)}`
}

/** "Sunday 18 October" in the viewer's locale (en-GB draws the artboards'). */
export function dateLine(now, locale) {
  if (!validDate(now)) return ''
  return now.toLocaleDateString(locale, { weekday: 'long', day: 'numeric', month: 'long' })
}
