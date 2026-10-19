// Route errors. ScreenError replaces one screen inside its layout when it
// fails to load or render (a stale chunk after a deploy, a bug), so the rest
// of the app keeps working; RootError is the last resort when the root itself
// fails. Neither reads the store. Errors are ink words with an icon, never
// red, and never the raw exception (it goes to the console).
//
// In the Shell the tabs and sidebar are the way out. In FocusLayout (a
// check-in, New tracker) there are none, so the flow's error is a
// FocusScreen with Leave (Esc), which goes back, or Home on a cold open.
//
// A screen whose chunk failed to load right after a deploy can't come back
// by itself: the new service worker dropped the old chunk from its precache,
// and the old URL now answers with the app's HTML. So when a new build is
// waiting (versionService) or the import failed while online, the page
// reloads at once, at most once per address in 30 seconds so a chunk that is
// really missing can't loop.
import { useEffect, useId } from 'react'
import { useRouteError } from 'react-router-dom'
import { hasPendingReload, reloadForUpdate } from '../utils/versionService.js'
import { Button, Empty, Icons } from '../ui'
import { Page } from './Screen.jsx'
import { FocusScreen } from './FocusLayout.jsx'
import { HOME_PATH, useGoBack } from './nav.js'
import s from './RouteError.module.css'

const reload = () => window.location.reload()

const CHUNK_ERROR =
  /dynamically imported module|Importing a module script failed|error loading dynamically imported module|Failed to load module script|ChunkLoadError|Loading (CSS )?chunk/i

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
  useEffect(() => {
    if (error) console.warn('[screen error]', error)
    const online = typeof navigator === 'undefined' || navigator.onLine !== false
    if (chunk && (hasPendingReload() || online)) reloadOnce()
  }, [error, chunk])
  return { error, chunk }
}

const WORDS = 'Your changes are kept. Reload to try again.'

function ReloadEmpty({ headingLevel = 2 }) {
  return (
    <Empty
      icon={<Icons.alert size={22} />}
      title="This page didn’t load"
      headingLevel={headingLevel}
      action={
        <Button size="sm" onClick={reload}>
          Reload
        </Button>
      }
    >
      {WORDS}
    </Empty>
  )
}

export function ScreenError({ layout = 'shell' }) {
  useScreenError()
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
        <ReloadEmpty />
      </FocusScreen>
    )
  }
  return (
    <Page name="error" title="Something went wrong">
      <ReloadEmpty />
    </Page>
  )
}

export function RootError() {
  const error = useRouteError()
  useEffect(() => {
    if (error) console.warn('[root error]', error)
  }, [error])
  return (
    <main id="main" data-screen="error" tabIndex={-1} className={s.root}>
      <div className={s.column}>
        <h1 className={s.title}>Something went wrong</h1>
        <p className={s.text}>The app couldn’t start. Your changes are kept on this device. Reload to try again.</p>
        <div>
          <Button onClick={reload}>Reload</Button>
        </div>
      </div>
    </main>
  )
}
