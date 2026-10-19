// Blocked accounts (placeholder; P5.5 and P6.12 build it).
import { SETTINGS_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Blocked() {
  const back = useBack(SETTINGS_PATH, 'Settings')
  return (
    <Placeholder
      name="blocked"
      title="Blocked accounts"
      back={back}
      plan="P5.5"
      what="the accounts you have blocked, and unblocking them"
    />
  )
}
