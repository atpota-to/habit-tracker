// PreferencesSync: applies the synced preferences record to this device
// whenever it changes (data-map §5.3, §5.4): the theme (System, Light or
// Dark; absent means System) through app/theme.js, and haptics. The cached
// theme choice in local storage is only the pre-paint copy; once the record
// loads it is the source of truth. Repeats are skipped. Renders nothing.
// Handedness and tab order are dropped (D-12); colour schemes and UI styles
// too, since the theme is only System, Light or Dark (D-5, spec §3.3a).
import { useEffect, useRef } from 'react'
import { useTrackers } from '../../state/trackerStore.js'
import { setHapticsEnabled } from '../../utils/haptics.js'
import { THEME_CHOICES, getThemeChoice, setTheme } from '../theme.js'

export default function PreferencesSync() {
  const { preferences } = useTrackers()
  const applied = useRef(null)

  useEffect(() => {
    const p = preferences?.value
    if (!p) return
    const theme = THEME_CHOICES.includes(p.theme) ? p.theme : 'system'
    const haptics = p.haptics !== false
    const sig = `${theme}|${haptics ? 1 : 0}`
    if (applied.current === sig) return
    applied.current = sig
    if (getThemeChoice() !== theme) setTheme(theme)
    setHapticsEnabled(haptics)
  }, [preferences])

  return null
}
