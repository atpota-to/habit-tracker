// What a counted visit says of an address (D-52). Visits to the web app are
// counted by Vercel Web Analytics (app/visits.js), and an address here names
// people and records: a handle or a DID, a record's key, a private space,
// and for a moment after signing in the session itself (?session=). So the
// address is never what is sent. What is sent is the route it matched, as
// the route table writes it, each part that varies as its name:
//
//   /profile/mira.bsky.social/app.ethogram.number/3lf2  →  /profile/[actor]/[nsid]/[rkey]/[...]
//   /settings/spaces?x=1#y                              →  /settings/spaces
//   an address no route matches                         →  /[...]
//
// No query and no fragment, ever. Pure: the matcher is passed in
// (react-router's, over app/routes.jsx), so nothing typed into an address
// reaches a pattern except by being a word the route table has.
// scripts/check-visits.mjs.

/** What an address no route matches is counted as. */
export const OTHER_PAGE = '/[...]'

const nameOf = (part) => (part === '*' ? '[...]' : part[0] === ':' ? `[${part.slice(1).replace(/\?$/, '')}]` : part)

/** The paths of the routes an address matched, root first, as one pattern: ['/', 'profile/:actor'] is '/profile/[actor]'. */
export function pagePattern(paths) {
  const parts = (paths || []).flatMap((p) => String(p ?? '').split('/')).filter(Boolean)
  return `/${parts.map(nameOf).join('/')}`
}

/**
 * The address a visit is counted under: the origin and the page's pattern.
 * `patternFor(pathname)` gives the pattern, or null where no route matches.
 * Null for an address that can't be read.
 */
export function countedUrl(href, patternFor) {
  try {
    const url = new URL(href)
    return url.origin + (patternFor(url.pathname) || OTHER_PAGE)
  } catch {
    return null
  }
}

/**
 * Vercel's `beforeSend`: every event goes out under `countedUrl`, or not at
 * all (null) where that can't be worked out. A page is counted when the path
 * changes, so a change to the query alone (a board picked, a period stepped)
 * isn't a second visit.
 */
export function visitFilter(patternFor) {
  let last = null
  return (event) => {
    try {
      const { pathname } = new URL(event.url)
      if (event.type === 'pageview') {
        if (pathname === last) return null
        last = pathname
      }
      const url = countedUrl(event.url, patternFor)
      return url ? { ...event, url } : null
    } catch {
      return null
    }
  }
}

/** Visits are counted at the app's own address alone: never on a preview, a dev server or the harness. */
export const countsVisits = (origin, appOrigin) => !!origin && origin === appOrigin
