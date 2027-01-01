// Settings (/settings; plan P5.5): every setting, under headings
// (SettingsRows), a press from the top of You. It is also where Stripe's
// checkout returns (`?support=success|cancelled`, useSupportReturn), so the
// thank-you lands here and the supporter row re-reads its status. Someone who
// isn't a supporter has the Support card first (D-47), not a row.
import { useId } from 'react'
import { SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { YOU_PATH, useBack } from '../../app/nav.js'
import { useSupportReturn } from '../../hooks/useSupportReturn.js'
import SupportCard from '../you/SupportCard.jsx'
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
          <SupportCard className={s.supportCard} />
          <SettingsRows />
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
