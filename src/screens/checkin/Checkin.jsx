// The check-in (placeholder; P3.4 to P3.6 build it): one card at a time on
// the check-in surface, in FocusLayout. Leave (or Esc) goes back; answers so
// far are kept once there are any. The summary's chunk is fetched on mount,
// so a deploy mid check-in can't strand the last step (app/screens.jsx).
import { useEffect, useId } from 'react'
import { useParams } from 'react-router-dom'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { HOME_PATH, useGoBack } from '../../app/nav.js'
import { preloadScreen } from '../../app/screens.jsx'
import { BuiltIn } from '../Placeholder.jsx'
import { useCheckinName } from './useCheckinName.js'
import s from '../Screens.module.css'

export default function Checkin() {
  const { id } = useParams()
  const { checkin, name } = useCheckinName(id)
  const back = useGoBack(HOME_PATH)
  const titleId = useId()
  useEffect(() => preloadScreen('CheckinDone'), [])
  return (
    <FocusScreen
      name="checkin"
      surface="checkin"
      labelledBy={titleId}
      title={name}
      exit={{ label: 'Leave', ariaLabel: 'Leave the check-in. Answers so far are saved', onClick: back }}
    >
      <h1 id={titleId} className={s.flowTitle}>
        {name}
      </h1>
      {checkin ? (
        <BuiltIn plan="P3.4" what="the check-in, one card at a time" />
      ) : (
        <BuiltIn plan="P3.9" what="setting up check-ins (there is no check-in with this name)" />
      )}
    </FocusScreen>
  )
}
