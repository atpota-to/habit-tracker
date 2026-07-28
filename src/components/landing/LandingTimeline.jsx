import Badge from '../grain/Badge.jsx'
import { SUBSTRATE_META } from '../../constants/kinds.js'

// A day of logs, one entry per tracker type, so a visitor sees the whole toolset
// used in sequence.
//
// Grain: this is literally the margin-jot grammar — a permanent 44px timestamp
// gutter with the words beside it — so the landing page shows the same object
// the app is built from rather than an illustration of one. No spine, no dots,
// no scroll-triggered reveal (motion is not content).
const ENTRIES = [
  { t: '07:12', substrate: 'number', text: 'Ran 5.2 km before work' },
  { t: '09:40', substrate: 'time', text: 'Deep work session, 2h 15m' },
  { t: '12:15', substrate: 'dataset', text: 'Added “Klara and the Sun”, rated 4' },
  { t: '15:00', substrate: 'list', text: 'Garden log: repotted the basil' },
  { t: '18:30', substrate: 'number', text: 'Darts vs Sam, 217 to 191' },
  { t: '21:00', substrate: 'project', text: 'Finish the novel: first edit done' },
  { t: '21:30', substrate: 'number', text: 'Meditated, 8-day streak' },
]

export default function LandingTimeline() {
  return (
    <div>
      {ENTRIES.map((e, i) => (
        <div className="g-jot" key={i}>
          <div className="g-jot-gut">
            <span>{e.t}</span>
          </div>
          <div className="g-jot-text g-grow">
            <span className="g-spread">
              <span className="g-grow g-trunc">{e.text}</span>
              <Badge>{SUBSTRATE_META[e.substrate]?.label || e.substrate}</Badge>
            </span>
          </div>
        </div>
      ))}
    </div>
  )
}
