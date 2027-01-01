// Route errors. ScreenError replaces one screen inside its layout when it
// fails to load or render (a stale chunk after a deploy, a bug), so the rest
// of the app keeps working; RootError is the last resort when the root itself
// fails. Neither reads the tracker store (ScreenError reads only whether the
// device is online, state/syncStore.js). Errors are ink words with an icon, never
// red, and never the raw exception (it goes to the console).
//
// In the Shell the tabs and sidebar are the way out. In FocusLayout (a
// check-in, New tracker) there are none, so the flow's error is a
// FocusScreen with Leave (Esc), which goes back, or Home on a cold open.
//
// A screen whose chunk failed to load right after a deploy can't come back
// by itself: the new service worker dropped the old chunk from its precache,
// and the old URL is a 404 once the build is two days gone
// (scripts/keep-files.mjs; vercel.json keeps /assets/ out of the rule that
// answers every other address with the app's HTML). So when a new build is
// waiting (versionService) or the import failed while online, the page
// reloads at once, at most once per address in 30 seconds so a chunk that is
// really missing can't loop. A file that only failed once never gets this
// far: utils/chunkFiles.js asks for it again, past what the browser kept,
// before the screen's import is given up on.
//
// Offline, a screen that has never loaded on this device can't load at all,
// and a reload could leave the app for the browser's offline page. So the
// card says it opens when you're back online, offers no Reload, and the page
// reloads (once, as above) when the connection returns.
//
// "Your changes are kept" is said only to someone who can have changes here:
// signed in, or (while the session resolves) on a device that had a session.
// A visitor on a public page (P6.19) has none, so the words leave it out.
// A change the browser wouldn't store goes with the page: it is sent before
// the page reloads by itself, and when it can't be, the words say so and the
// reload is left to the person.
import { useEffect, useId, useState } from 'react'
import { useRouteError } from 'react-router-dom'
import { hadSession, useAuth } from '../hooks/useAuth.js'
import { letGo } from '../state/outbox.js'
import { useOnline } from '../state/syncStore.js'
import { pendingWords } from '../utils/accounts.js'
import { hasPendingReload, reloadForUpdate } from '../utils/versionService.js'
import { Button, Empty, Icons } from '../ui'
import { Page } from './Screen.jsx'
import { FocusScreen } from './FocusLayout.jsx'
import { HOME_PATH, useGoBack } from './nav.js'
import { endPrepaint } from './splash.js'
import s from './RouteError.module.css'

const reload = () => window.location.reload()
// The words beside the button said what goes with the page.
const reloadAnyway = () => {
  letGo()
  reload()
}

// The browsers' words for a module that didn't come, and Vite's for a
// screen's stylesheet: it asks for that beside the module and reports it
// first, so a screen whose both are gone says only "Unable to preload CSS".
const CHUNK_ERROR =
  /dynamically imported module|Importing a module script failed|error loading dynamically imported module|Failed to load module script|Unable to preload CSS|ChunkLoadError|Loading (CSS )?chunk/i

function messageOf(error) {
  if (!error) return ''
  if (typeof error === 'string') return error
  return error.statusText || error.message || ''
}

export function isChunkError(error) {
  return CHUNK_ERROR.test(messageOf(error))
}

const RELOAD_KEY = 'screen-error-reload'
const RELOAD_WINDOW_MS = 30 * 1000

function reloadOnce() {
  const path = window.location.pathname
  try {
    const prev = JSON.parse(window.sessionStorage.getItem(RELOAD_KEY) || 'null')
    if (prev && prev.path === path && Date.now() - prev.at < RELOAD_WINDOW_MS) return false
    window.sessionStorage.setItem(RELOAD_KEY, JSON.stringify({ path, at: Date.now() }))
  } catch {
    // No session storage: no loop guard, so don't reload on our own.
    return false
  }
  reloadForUpdate()
  return true
}

function useScreenError() {
  const error = useRouteError()
  const chunk = isChunkError(error)
  const online = useOnline()
  useEffect(() => {
    if (error) console.warn('[screen error]', error)
  }, [error])
  // Also when the connection comes back to a screen that couldn't load offline.
  const unkept = useUnkept((n) => {
    if (!n && chunk && (hasPendingReload() || online)) reloadOnce()
  }, [chunk, online])
  return { error, chunk, waiting: chunk && !online, unkept }
}

// How many changes a reload would lose (useAuth().unkeptChanges); `then` hears it too.
function useUnkept(then, deps = []) {
  const { unkeptChanges } = useAuth()
  const [unkept, setUnkept] = useState(0)
  useEffect(() => {
    let on = true
    unkeptChanges()
      .catch(() => 0)
      .then((n) => {
        if (!on) return
        setUnkept(n)
        then?.(n)
      })
    return () => {
      on = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, deps)
  return unkept
}

const WORDS = {
  reload: 'Your changes are kept. Reload to try again.',
  reloadNoChanges: 'Reload to try again.',
  offline: 'It opens when you’re back online.',
}

// Can this device hold changes of this person's? Signed in, or not known yet
// on a device that had a session; never a visitor who isn't signed in.
function useChangesKept() {
  const { isReady, isAuthenticated } = useAuth()
  return isAuthenticated || (!isReady && hadSession())
}

const lostWords = (n) => pendingWords(n, n, { back: 'reloading' })

function ReloadEmpty({ waiting = false, headingLevel = 2, unkept = 0 }) {
  const kept = useChangesKept()
  return (
    <Empty
      icon={<Icons.alert size={22} />}
      title="This page didn’t load"
      headingLevel={headingLevel}
      action={
        waiting ? undefined : (
          <Button size="sm" onClick={unkept ? reloadAnyway : reload}>
            Reload
          </Button>
        )
      }
    >
      {waiting ? WORDS.offline : unkept ? lostWords(unkept) : kept ? WORDS.reload : WORDS.reloadNoChanges}
    </Empty>
  )
}

export function ScreenError({ layout = 'shell' }) {
  const { waiting, unkept } = useScreenError()
  const leave = useGoBack(HOME_PATH)
  const titleId = useId()
  if (layout === 'focus') {
    return (
      <FocusScreen
        name="error"
        labelledBy={titleId}
        exit={{ label: 'Leave', ariaLabel: 'Leave this page', onClick: leave }}
      >
        <h1 id={titleId} className={s.flowTitle}>
          Something went wrong
        </h1>
        <ReloadEmpty waiting={waiting} unkept={unkept} />
      </FocusScreen>
    )
  }
  return (
    <Page name="error" title="Something went wrong">
      <ReloadEmpty waiting={waiting} unkept={unkept} />
    </Page>
  )
}

export function RootError() {
  const error = useRouteError()
  const kept = useChangesKept()
  const unkept = useUnkept()
  useEffect(() => {
    if (error) console.warn('[root error]', error)
  }, [error])
  // The splash index.html may have shown never stays over this page.
  useEffect(() => endPrepaint(), [])
  return (
    <main id="main" data-screen="error" tabIndex={-1} className={s.root}>
      <div className={s.column}>
        <h1 className={s.title}>Something went wrong</h1>
        <p className={s.text}>The app couldn’t start. {unkept ? lostWords(unkept) : `${kept ? 'Your changes are kept on this device. ' : ''}Reload to try again.`}</p>
        <div>
          <Button onClick={unkept ? reloadAnyway : reload}>Reload</Button>
        </div>
      </div>
    </main>
  )
}
