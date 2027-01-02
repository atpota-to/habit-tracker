// The build's files a page is missing: a lazy chunk's that didn't come the
// first time, asked for again, past what the browser kept, before the chunk is
// given up on (loadChunk); and the page's own stylesheet, where the page came
// from another build than its code (pageStyles, at the end).
//
// The build loads a lazy chunk's stylesheets beside its module (Vite's
// preload helper, in /app.js), and that helper remembers every file it has
// asked for. So a stylesheet that fails once is never asked for again on
// this page: the import that met the failure rejects ("Unable to preload CSS
// for /assets/x.css"), and the next import of that chunk, or of any other
// that shares the stylesheet, resolves with the module alone. A screen loaded
// ahead in the background has its failure swallowed, so the screen then
// draws with none of its styles; one opened cold shows the error page, and
// its Reload can't help while the browser keeps the failed answer (a 404
// under /assets/ is kept ten minutes, as the file itself is: vercel.json).
//
// So every lazy chunk is loaded through loadChunk:
//
//   a stylesheet that failed   is fetched again with `cache: 'reload'`, which
//                              goes to the server and replaces what the
//                              browser kept, then linked again beside the
//                              failed link; the import is made once more
//   a module named in the      is fetched again the same way, and the import
//   failure                    made once more (Safari's words name no file:
//                              RouteError's reload is all there is)
//   a file that is gone        (a 404 past the cache: this page is a build more
//                              than two days gone, which the server no longer
//                              has: scripts/keep-files.mjs) rejects, and
//                              RouteError reloads into the new build
//
// and no chunk is taken while a stylesheet the page asked for is still
// missing: it is tried again first, and the chunk rejects if it can't be had,
// so nothing is ever drawn without its styles. Which chunks a stylesheet
// belongs to isn't known here, so that holds every chunk not yet loaded: a
// page whose server lacks one of its files is a page to reload, and
// RouteError does, into a cold load of the screen asked for.
//
// The helper's own words and its event are what this reads: check-build
// holds the built /app.js to them.
//
// The page's own stylesheet. /app.js has one name in every build and the
// stylesheet beside it in index.html has its hash, so the two can be of two
// builds: a page the old service worker answered, whose /app.js was asked for
// a moment later, when the new worker had taken over. The old stylesheet still
// comes (a deployment carries the last builds' files), the page hears of no
// change of worker, since that came before its first script, and so nothing
// reloads it. A CSS module's class names change with the file, so every part
// of the shell and of ui/ whose styles the deploy touched was drawn with none:
// the tiles on You one under another with no gaps, their grid having no rule
// (2027-01-02). So /app.js carries the name of the stylesheet it was built
// with (vite.config.js#ownStyles), and before anything is drawn pageStyles
// puts that one in the page in the other's place.

const STYLE_FAILED = /Unable to preload CSS for (\S+)/
const MODULE_FAILED = /(?:Failed to fetch dynamically imported module|error loading dynamically imported module): (\S+)/

const wordsOf = (error) => (typeof error === 'string' ? error : error?.message || '')

/** The stylesheet a failed import names, as the build asked for it, or null. */
export function styleOf(error) {
  return STYLE_FAILED.exec(wordsOf(error))?.[1] || null
}

/** The module a failed import names (Chrome's and Firefox's words do), or null. */
export function moduleOf(error) {
  return MODULE_FAILED.exec(wordsOf(error))?.[1] || null
}

// A stylesheet that couldn't be had is not asked for again for this long.
export const RETRY_AFTER_MS = 5000

// How long the first drawing waits for the page's own stylesheet. It is nearly
// always in the worker's cache already; past this the page is drawn as it is,
// and restyled when it comes.
export const PAGE_STYLES_MS = 4000

const hrefOf = (link) => link.getAttribute('href') || ''

// Is this link's stylesheet in the page? A link that failed has no sheet, or
// in Chrome an empty one; one still loading has none yet.
function hasStyles(link) {
  try {
    return !!link.sheet && link.sheet.cssRules.length > 0
  } catch {
    return false
  }
}

/**
 * One page's files: `{ load, note, missing, page }`. `fetch` and `doc` are
 * the browser's unless a check passes its own.
 */
export function chunkFiles({ fetch = (...args) => globalThis.fetch(...args), doc = () => globalThis.document, now = () => Date.now() } = {}) {
  // href -> the failure it was reported with, while its stylesheet isn't in the page.
  const broken = new Map()
  // href -> the attempt under way, so two chunks that share one make one.
  const mending = new Map()
  // href -> when it last couldn't be had: every screen loaded ahead asks, and
  // one answer serves them all for a few seconds.
  const gaveUp = new Map()

  const linksOf = (href) => [...doc().querySelectorAll('link[rel="stylesheet"]')].filter((l) => hrefOf(l) === href)

  // Ask the server itself: true when the file is there, as the kind it should
  // be (a host that answers a missing file with a page says 200 too).
  async function fetchAgain(url, kind) {
    try {
      const res = await fetch(url, { cache: 'reload' })
      if (!res.ok || !kind.test(res.headers.get('content-type') || '')) return false
      await res.arrayBuffer()
      return true
    } catch {
      return false
    }
  }

  // A new link after `after` (the failed one stays: the build's helper may
  // still be listening to it), or at the end of the head.
  const link = (href, after) =>
    new Promise((resolve) => {
      const el = doc().createElement('link')
      el.rel = 'stylesheet'
      el.crossOrigin = ''
      el.href = href
      el.addEventListener('load', () => resolve(true))
      el.addEventListener('error', () => {
        el.remove()
        resolve(false)
      })
      if (after) after.after(el)
      else doc().head.appendChild(el)
    })

  async function mendStyle(href, beside) {
    const links = linksOf(href)
    if (links.some(hasStyles)) return true
    if (!(await fetchAgain(href, /css/))) return false
    const after = links[links.length - 1] || beside || null
    // The second address is for a browser that still answers the first from
    // what it kept: the server reads the same file whatever the query.
    return (await link(href, after)) || (await link(`${href}?again=1`, after))
  }

  function mend(href, beside) {
    let attempt = mending.get(href)
    if (!attempt) {
      if (now() - (gaveUp.get(href) ?? -Infinity) < RETRY_AFTER_MS) return Promise.resolve(false)
      attempt = mendStyle(href, beside)
        .catch(() => false)
        .then((ok) => {
          mending.delete(href)
          if (ok) {
            broken.delete(href)
            gaveUp.delete(href)
          } else gaveUp.set(href, now())
          return ok
        })
      mending.set(href, attempt)
    }
    return attempt
  }

  // Every stylesheet that failed is in the page again, or the failure is thrown.
  async function mendAll() {
    for (const [href, error] of [...broken]) if (!(await mend(href))) throw error
  }

  /**
   * Hear of a failed import: its stylesheet is missing until it is had again.
   * The helper reports only the first stylesheet that failed, so every other
   * link the page has with no styles is taken as missing too (one that is only
   * still loading is found loaded when it is looked at). Returns the
   * stylesheet named, or null when the failure isn't a stylesheet's.
   */
  function note(error) {
    const href = styleOf(error)
    if (!href) return null
    const failure = error instanceof Error ? error : new Error(`Unable to preload CSS for ${href}`)
    if (!broken.has(href)) broken.set(href, failure)
    for (const l of doc().querySelectorAll('link[rel="stylesheet"]')) {
      const other = hrefOf(l)
      if (other.startsWith('/') && !hasStyles(l) && !broken.has(other)) broken.set(other, new Error(`Unable to preload CSS for ${other}`))
    }
    return href
  }

  /**
   * Load a lazy chunk with its files: `importer` is the dynamic import, called
   * again once when a file that failed could be had after all.
   */
  function load(importer) {
    const once = async (error) => {
      if (note(error)) {
        await mendAll()
        return importer()
      }
      const url = moduleOf(error)
      if (url && (await fetchAgain(url, /javascript/))) return importer()
      throw error
    }
    const take = () => importer().catch(once)
    return broken.size ? mendAll().then(take) : take()
  }

  /**
   * The page's own stylesheet, as this build made it. Null when the page has
   * it (or `href` is empty: the dev server), so nothing waits; else a promise
   * of whether it is in now, which never rejects. It goes where the other
   * build's was, under every lazy chunk's, and that one goes once it is in, so
   * nothing on screen (the splash) is without styles meanwhile. Where it can't
   * be had the page keeps what it came with.
   */
  function page(href) {
    if (!href || linksOf(href).length) return null
    const others = [...doc().querySelectorAll('link[rel="stylesheet"]')].filter((l) => hrefOf(l).startsWith('/assets/'))
    return mend(href, others[others.length - 1]).then((ok) => {
      if (ok) others.forEach((l) => l.remove())
      return ok
    })
  }

  return { load, note, missing: () => [...broken.keys()], page }
}

const files = chunkFiles()

// An import that isn't made through loadChunk reports its failure here.
if (typeof window !== 'undefined') window.addEventListener?.('vite:preloadError', (event) => files.note(event.payload))

/** Load a lazy chunk (a screen, a sheet) with its stylesheets: `() => import('./X.jsx')`. */
export const loadChunk = (importer) => files.load(importer)

// The build writes the name over this (vite.config.js#ownStyles); empty from
// the dev server, whose styles come with the code.
const OWN_STYLES = typeof __OWN_STYLES__ === 'undefined' ? '' : __OWN_STYLES__

/**
 * Before the first drawing: null when the page came with this build's
 * stylesheet, which is nearly always, else a promise that settles once it is
 * in, can't be had, or PAGE_STYLES_MS has gone.
 */
export function pageStyles() {
  const coming = files.page(OWN_STYLES)
  return coming && Promise.race([coming, new Promise((r) => setTimeout(r, PAGE_STYLES_MS))])
}
