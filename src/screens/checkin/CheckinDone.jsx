// A check-in's summary (placeholder; P3.7 builds it): every answer still
// changeable, what is public, the streak.
import { useId } from 'react'
import { useParams } from 'react-router-dom'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { HOME_PATH, useGoBack } from '../../app/nav.js'
import { BuiltIn } from '../Placeholder.jsx'
import { useCheckinName } from './useCheckinName.js'
import s from '../Screens.module.css'

export default function CheckinDone() {
  const { id } = useParams()
  const { name } = useCheckinName(id)
  const back = useGoBack(HOME_PATH)
  const titleId = useId()
  return (
    <FocusScreen
      name="checkin-done"
      labelledBy={titleId}
      title={name}
      exit={{ label: 'Done', ariaLabel: 'Close the summary', onClick: back }}
    >
      <h1 id={titleId} className={s.flowTitle}>
        That’s today.
      </h1>
      <BuiltIn plan="P3.7" what="the summary: change any answer, what is public, the streak" />
    </FocusScreen>
  )
}
