// One check-in's setup (placeholder; P3.9 builds it) at /check-ins/:id;
// `new` makes one.
import { useParams } from 'react-router-dom'
import { CHECKINS_PATH, useBack } from '../../app/nav.js'
import { useCheckinName } from '../checkin/useCheckinName.js'
import Placeholder from '../Placeholder.jsx'

export default function CheckinSetup() {
  const { id } = useParams()
  const { checkin, name } = useCheckinName(id)
  const back = useBack(CHECKINS_PATH, 'Check-ins')
  const title = id === 'new' ? 'New check-in' : checkin ? name : 'Check-in'
  return (
    <Placeholder
      name="checkin-setup"
      title={title}
      back={back}
      plan="P3.9"
      what="a check-in’s name, trackers, schedule, times on this device and reminders"
    />
  )
}
