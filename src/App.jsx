import { useEffect } from 'react'
import Layout from './components/Layout.jsx'
import { refreshAutoTheme } from './utils/theme.js'

// The app root. GRAIN's ground is PAPER — a flat `--pa` page — so there is no
// backdrop layer, no parallax and nothing animating behind the content: Layout
// owns the whole frame.
//
// One job survives from the retired sky: an account that never PINNED a paper
// (the theme choice is two-state now — Day or Night — with no auto option)
// defaults to the clock's paper, and something has to keep that current while
// the app stays open. refreshAutoTheme re-derives `data-theme-mode` for
// unpinned accounts only and, critically, does NOT persist a pin (writing one
// would silently freeze the clock default on whatever it last said).
export default function App() {
  useEffect(() => {
    const id = setInterval(refreshAutoTheme, 60_000)
    // A PWA resumed from the background may have missed hours of ticks.
    const onVisible = () => {
      if (!document.hidden) refreshAutoTheme()
    }
    document.addEventListener('visibilitychange', onVisible)
    return () => {
      clearInterval(id)
      document.removeEventListener('visibilitychange', onVisible)
    }
  }, [])

  return <Layout />
}
