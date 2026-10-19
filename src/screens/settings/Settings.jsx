// Settings (placeholder; P5.5 builds the rest; P6.15 the supporter section).
// Wired already: the theme (System, Light or Dark, synced through
// preferences.theme, decision D-5) and the keyboard shortcuts switch (on
// this device, D-17; spec §8). It also handles the Stripe return
// (`?support=`), since /settings is the checkout's return address.
import { useEffect, useState } from 'react'
import { useCheckinDevice, setKeyboardShortcuts } from '../../state/checkinDevice.js'
import { savePreferences } from '../../state/trackerStore.js'
import { useSupportReturn } from '../../hooks/useSupportReturn.js'
import { Checkbox, Section, Segmented } from '../../ui'
import { getThemeChoice, onThemeChange, setTheme } from '../../app/theme.js'
import { YOU_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

const THEMES = [
  { value: 'system', label: 'System' },
  { value: 'light', label: 'Light' },
  { value: 'dark', label: 'Dark' },
]

export default function Settings() {
  useSupportReturn()
  const back = useBack(YOU_PATH, 'You')
  const { keyboardShortcuts } = useCheckinDevice()
  const [theme, setThemeChoice] = useState(getThemeChoice)
  useEffect(() => onThemeChange(({ choice }) => setThemeChoice(choice)), [])

  const pickTheme = (choice) => {
    setTheme(choice)
    savePreferences({ theme: choice }).catch(() => {})
  }

  return (
    <Placeholder name="settings" title="Settings" back={back} plan="P5.5" what="the rest of your settings">
      <Section title="Appearance">
        <Segmented kind="radio" label="Theme" items={THEMES} value={theme} onChange={pickTheme} />
      </Section>
      <Section title="On this device">
        <Checkbox
          label="Keyboard shortcuts"
          description="Single keys: Space starts a check-in on Home, N makes a tracker, / searches."
          checked={keyboardShortcuts}
          onChange={(e) => setKeyboardShortcuts(e.target.checked)}
        />
      </Section>
    </Placeholder>
  )
}
