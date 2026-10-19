// The leaderboard (placeholder; P6.16 builds it).
import { YOU_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Leaderboard() {
  const back = useBack(YOU_PATH, 'You')
  return <Placeholder name="leaderboard" title="Leaderboard" back={back} plan="P6.16" what="the leaderboard" />
}
