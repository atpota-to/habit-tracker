// Counting visits (D-52): Vercel Web Analytics, which sets no cookie and is
// never given an account. main.jsx calls countVisits once.
//
// Three things are held here, and scripts/check-visits.mjs fails without
// them:
//   - Only at the app's own address (APP_ORIGIN, or a build's VITE_APP_URL):
//     a preview, the dev server and the harness load nothing and send
//     nothing.
//   - Every event passes utils/visits.js#visitFilter, so what is sent is the
//     kind of page (/profile/[actor]), never the address: no handle, no
//     record, no private space, no query.
//   - Nothing waits for it. The package and Vercel's script
//     (/_vercel/insights/script.js, this origin's own) are asked for once
//     the page has loaded and the browser is idle, and a failure of either
//     is nothing.
//
// This is the only file that imports @vercel/analytics. A custom event
// (track) would carry words of our own choosing to Vercel: the privacy
// policy (constants/legal.js) says what is counted, so change the two
// together.
import { matchRoutes } from 'react-router-dom'
import { APP_ORIGIN } from '../constants/app.js'
import { countsVisits, pagePattern, visitFilter } from '../utils/visits.js'

const HERE = String(import.meta.env.VITE_APP_URL || APP_ORIGIN).replace(/\/+$/, '')

function whenQuiet(run) {
  const idle = () => (window.requestIdleCallback ? window.requestIdleCallback(run, { timeout: 5000 }) : setTimeout(run, 2000))
  if (document.readyState === 'complete') idle()
  else window.addEventListener('load', idle, { once: true })
}

export function countVisits(routes) {
  if (typeof window === 'undefined' || !countsVisits(window.location.origin, HERE)) return
  const patternFor = (pathname) => {
    const matches = matchRoutes(routes, pathname)
    return matches ? pagePattern(matches.map((m) => m.route.path)) : null
  }
  whenQuiet(() => {
    import('@vercel/analytics')
      .then(({ inject }) => inject({ mode: 'production', beforeSend: visitFilter(patternFor) }))
      .catch(() => {})
  })
}
