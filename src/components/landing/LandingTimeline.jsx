// A day of logs, one entry per tracker type, so a visitor sees the whole toolset
// used in sequence.
//
// Grain: this is literally the margin-jot grammar — a permanent 44px timestamp
// gutter with the words beside it — so the landing page shows the same object
// the app is built from rather than an illustration of one. No spine, no dots,
// no scroll-triggered reveal (motion is not content).
//
// The substrate badge that used to sit on the right of each line is gone. It was
// worth 44–99px of a ~230px text column, so at 320px every line was cut mid-word
// ("Added “Klara and the Sun”, rated…") — and the whole point of this block is
// that a stranger can read the day. The kinds are named a section above, in the
// mechanics themselves.
const ENTRIES = [
  { t: '07:12', text: 'Ran 5.2 km before work' },
  { t: '09:40', text: 'Deep work session, 2h 15m' },
  { t: '12:15', text: 'Rated “Klara and the Sun” 4/5' },
  { t: '15:00', text: 'Garden log: repotted the basil' },
  { t: '18:30', text: 'Darts vs Sam, 217 to 191' },
  { t: '21:00', text: 'Novel: first edit done' },
  { t: '21:30', text: 'Meditated, 8-day streak' },
]

export default function LandingTimeline() {
  return (
    <div>
      {ENTRIES.map((e, i) => (
        <div className="g-jot" key={i}>
          <div className="g-jot-gut">
            <span>{e.t}</span>
          </div>
          <div className="g-jot-text g-grow">{e.text}</div>
        </div>
      ))}
    </div>
  )
}
