import DayDots from '../grain/DayDots.jsx'

// RETIRED SHAPE, GRAIN BODY. The day-segment micro-gauge is now `DayDots` —
// small SQUARES (circles are reserved for tap dots and pulse rings), ink when
// the day counted, hairline when it didn't.
//
// `cells` stays an array of 0..1 intensities, oldest→today, so existing call
// sites are unchanged; new code should use `grain/DayDots.jsx` with real
// `{ date, state }` days so today gets its accent ring.
export default function WeekSegments({ cells = [] }) {
  const days = cells.map((v, i) => ({
    date: i,
    state: v >= 1 ? 'kept' : v > 0 ? 'partial' : 'missed',
    today: false,
  }))
  return <DayDots days={days} />
}
