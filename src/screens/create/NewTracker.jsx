// New tracker (placeholder; P4.4 builds it), a flow in FocusLayout at
// /trackers/new: the four steps with live previews, or one page with every
// setting. Cancel (or Esc) goes back.
import { useId } from 'react'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { TRACKERS_PATH, useGoBack } from '../../app/nav.js'
import { BuiltIn } from '../Placeholder.jsx'
import s from '../Screens.module.css'

export default function NewTracker() {
  const back = useGoBack(TRACKERS_PATH)
  const titleId = useId()
  return (
    <FocusScreen
      name="create"
      labelledBy={titleId}
      title="New tracker"
      exit={{ label: 'Cancel', ariaLabel: 'Cancel the new tracker', onClick: back }}
    >
      <h1 id={titleId} className={s.flowTitle}>
        New tracker
      </h1>
      <BuiltIn plan="P4.4" what="making a tracker: the four steps, or every setting on one page" />
    </FocusScreen>
  )
}
