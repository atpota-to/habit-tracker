// Home (placeholder; P3.1 builds it): the next check-in, what is still to
// come, today and this week. Already wired: the greeting and date, the next
// check-in as a row, and Space to start it (spec §8).
import { Link } from 'react-router-dom'
import { useNextCheckin } from '../../hooks/useNextCheckin.js'
import { useMinute } from '../../hooks/useMinute.js'
import { List, ListRow } from '../../ui'
import { useShortcuts } from '../../app/keyboard.js'
import { openCheckin } from '../../app/nav.js'
import Placeholder from '../Placeholder.jsx'

function greeting(now) {
  const h = now.getHours()
  if (h < 12) return 'Good morning'
  if (h < 18) return 'Good afternoon'
  return 'Good evening'
}

const dayWords = (now) => now.toLocaleDateString(undefined, { weekday: 'long', day: 'numeric', month: 'long' })

export default function Home() {
  const now = useMinute()
  const next = useNextCheckin()
  useShortcuts({ Space: next ? () => openCheckin(next.checkin.id) : undefined })
  return (
    <Placeholder
      name="home"
      title={greeting(now)}
      kicker={dayWords(now)}
      plan="P3.1"
      what="Home: the next check-in, what is still to come, today and this week"
    >
      {next && (
        <List label="Next check-in">
          <ListRow variant="card" title={next.name} subtitle={next.text} value="Start" href={next.href} linkAs={Link} />
        </List>
      )}
    </Placeholder>
  )
}
