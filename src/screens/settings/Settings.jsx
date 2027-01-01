// Settings (/settings; plan P5.5): the same rows You shows (SettingsRows,
// one component, so the two never disagree), under headings, plus the few
// that only live here: posting to Bluesky for every tracker, vibrate on a
// tap, replaying first run and the app's version. It is also where Stripe's
// checkout returns (`?support=success|cancelled`, useSupportReturn), so the
// thank-you lands here and the supporter row re-reads its status.
import { useId } from 'react'
import { SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { YOU_PATH, useBack } from '../../app/nav.js'
import { useSupportReturn } from '../../hooks/useSupportReturn.js'
import SettingsRows from './SettingsRows.jsx'
import s from './Settings.module.css'

export default function Settings() {
  useSupportReturn()
  const back = useBack(YOU_PATH, 'You')
  const titleId = useId()
  return (
    <Screen name="settings" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Settings" back={back} titleId={titleId} />
        <ScreenBody>
          <SettingsRows layout="sections" full />
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
