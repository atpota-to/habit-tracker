import { Spark } from '../grain/Bars.jsx'

// RETIRED SHAPE, GRAIN BODY. The accent sparkline is now `Spark` — the 1u
// inline form of the flat bar chart, in ink. No line, no glow, no axes: the
// shape of the data is the whole decoration.
//
// `points` stays an array of numbers, oldest→newest, so existing call sites are
// unchanged; `height` is ignored (a sparkline strip is exactly 1u). New code
// should import `Spark` from `grain/Bars.jsx`.
export default function MiniSpark({ points = [] }) {
  const data = (Array.isArray(points) ? points : [])
    .filter((n) => Number.isFinite(n))
    .map((v, i) => ({ key: i, value: v }))
  return <Spark data={data} />
}
