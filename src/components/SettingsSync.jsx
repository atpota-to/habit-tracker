import { useEffect, useRef } from 'react'
import { useTrackers } from '../state/trackerStore.js'
import { setHand } from '../utils/hand.js'
import { setThemeChoice, setScheme, setUiStyle } from '../utils/theme.js'
import { setHapticsEnabled } from '../utils/haptics.js'

// Applies the synced `preferences` record (handedness, theme) from the user's PDS
// to the DOM + local cache whenever it changes, so settings follow across devices.
// The local storage read at boot (initHand/initTheme) is just a fast pre-paint
// cache; on sign-in the synced record is the source of truth and overwrites it.
// Renders nothing — it's a side-effect bridge between the store and the DOM.
export default function SettingsSync() {
  const { preferences } = useTrackers()
  const applied = useRef(null)

  useEffect(() => {
    const p = preferences?.value
    if (!p) return
    // Skip redundant re-applies (savePreferences re-emits the same values).
    const sig = `${p.hand ?? ''}|${p.theme ?? ''}|${p.scheme ?? ''}|${p.uiStyle ?? ''}|${p.haptics === false ? '0' : '1'}`
    if (applied.current === sig) return
    applied.current = sig
    if (p.hand) setHand(p.hand)
    if (p.theme) setThemeChoice(p.theme)
    if (p.scheme) setScheme(p.scheme)
    if (p.uiStyle) setUiStyle(p.uiStyle)
    setHapticsEnabled(p.haptics !== false)
  }, [preferences])

  return null
}
