// PreferencesSync: applies the synced settings (`state.settings`: the
// preferences record and the private settings as one, D-49) to this device
// whenever they change (data-map §5.3, §5.4): the theme (System, Light or
// Dark; absent means System) through app/theme.js, and haptics. The cached
// theme choice in local storage is only the pre-paint copy; once the records
// load they are the source of truth, and until both have, an absent theme is
// one not read yet, so nothing is changed for it. Repeats are skipped.
// Renders nothing.
// Handedness and tab order are dropped (D-12); colour schemes and UI styles
// too, since the theme is only System, Light or Dark (D-5, spec §3.3a).
import { useEffect, useRef } from 'react'
import { useSettingsSettled, useTrackers } from '../../state/trackerStore.js'
import { setHapticsEnabled } from '../../utils/haptics.js'
import { THEME_CHOICES, getThemeChoice, setTheme } from '../theme.js'

export default function PreferencesSync() {
  const { settings } = useTrackers()
  const settled = useSettingsSettled()
  const applied = useRef(null)

  useEffect(() => {
    const p = settings?.value
    if (!p || (!settled && (p.theme === undefined || p.haptics === undefined))) return
    const theme = THEME_CHOICES.includes(p.theme) ? p.theme : 'system'
    const haptics = p.haptics !== false
    const sig = `${theme}|${haptics ? 1 : 0}`
    if (applied.current === sig) return
    applied.current = sig
    if (getThemeChoice() !== theme) setTheme(theme)
    setHapticsEnabled(haptics)
  }, [settings, settled])

  return null
}
