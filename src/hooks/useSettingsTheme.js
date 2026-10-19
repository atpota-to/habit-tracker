import { useCallback, useEffect, useState } from 'react'
import { getThemeChoice, onThemeChange, setTheme } from '../app/theme.js'
import { savePreferences } from '../state/trackerStore.js'

/**
 * The theme setting (spec 3.3a, decision D-5): the choice painted now
 * ('system' | 'light' | 'dark'), kept in step with app/theme.js (another
 * tab's change arrives through PreferencesSync), and `choose(choice)`, which
 * applies it at once and writes it to `preferences.theme` so every device
 * follows (offline-first: it rides the outbox).
 *
 * Returns `[choice, choose]`.
 */
export function useSettingsTheme() {
  const [choice, setChoice] = useState(getThemeChoice)
  useEffect(() => onThemeChange(({ choice: c }) => setChoice(c)), [])
  const choose = useCallback((next) => {
    setTheme(next)
    savePreferences({ theme: next }).catch(() => {})
  }, [])
  return [choice, choose]
}

export default useSettingsTheme
