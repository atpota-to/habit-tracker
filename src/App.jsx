import { useEffect } from 'react'
import Layout from './components/Layout.jsx'
import { getThemeChoice, setThemeChoice } from './utils/theme.js'

// The app root. GRAIN's ground is PAPER — a flat `--pa` page — so there is no
// backdrop layer, no parallax and nothing animating behind the content: Layout
// owns the whole frame.
//
// One job survives from the retired sky: the theme choice 'system' means AUTO —
// day/night paper by the user's local clock — and something has to keep that
// current while the app stays open (the sky backdrop used to own the tick).
// Re-applying the choice is idempotent: utils/theme.js#setThemeChoice('system')
// re-derives `data-theme-mode` from the clock and, critically, does NOT persist
// a pin (writing one would silently turn auto into a fixed mode).
export default function App() {
  useEffect(() => {
    const retick = () => {
      if (getThemeChoice() === 'system') setThemeChoice('system')
    }
    const id = setInterval(retick, 60_000)
    // A PWA resumed from the background may have missed hours of ticks.
    const onVisible = () => {
      if (!document.hidden) retick()
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      clearInterval(id)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [])

  return <Layout />
}
