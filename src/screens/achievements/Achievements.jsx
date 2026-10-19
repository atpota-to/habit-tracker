// Achievements (placeholder; P6.13 builds it): level, badges, how XP was
// earned. The level-up toast's See it opens it.
import { YOU_PATH, useBack } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

export default function Achievements() {
  const back = useBack(YOU_PATH, 'You')
  return <Placeholder name="achievements" title="Achievements" back={back} plan="P6.13" what="your level, badges and how you earned them" />
}
