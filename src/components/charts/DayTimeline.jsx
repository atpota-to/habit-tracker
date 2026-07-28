import { useEffect, useMemo, useState } from 'react'
import Bars from '../grain/Bars.jsx'
import { localKey } from '../../utils/analytics.js'
import { formatDuration } from '../../utils/duration.js'
import { UNIT } from '../grain/constants.js'

// One day of time sessions, read as a band of the clock. `sessions` come from
// analytics.sessionsForDay; `date` ('YYYY-MM-DD') pins the day; `live` is the
// running session ({ startedAt, category }) when this tracker's clock ticks on
// `date`.
//
// GRAIN: the zoomable/pannable Observatory band is retired — a day is 24 flat
// marks, one per local hour, sized by the seconds tracked inside it. The hour a
// clock is running in reads in the accent (a LIVE value, rule 3) and grows every
// second. No playhead, no zoom buttons, no grid, no per-category tints.

const DAY_SECONDS = 86400

// Seconds since local midnight for an ISO timestamp (null when unparseable).
function secondsOfDay(iso) {
  const d = new Date(iso)
  if (Number.isNaN(+d)) return null
  return d.getHours() * 3600 + d.getMinutes() * 60 + d.getSeconds()
}

const hh = (h) => String(h).padStart(2, '0')

export default function DayTimeline({ sessions = [], categories = [], color, height = 96, date = null, live = null }) {
  const [tick, setTick] = useState(0)

  // Tick every second while a clock runs here so the live hour grows. (The
  // store holds no interval; consumers derive from startedAt.)
  useEffect(() => {
    if (!live) return
    const id = setInterval(() => setTick((t) => t + 1), 1000)
    return () => clearInterval(id)
  }, [live])

  const dayKey = date ?? (sessions[0]?.startedAt ? localKey(new Date(sessions[0].startedAt)) : localKey(new Date()))

  const model = useMemo(() => {
    const hours = new Array(24).fill(0)
    // Spread a [start, end) span of the local day across the hours it covers.
    const spread = (startSec, endSec) => {
      const a = Math.max(0, Math.min(DAY_SECONDS, startSec))
      const b = Math.max(a, Math.min(DAY_SECONDS, endSec))
      for (let h = Math.floor(a / 3600); h < 24 && h * 3600 < b; h++) {
        hours[h] += Math.max(0, Math.min(b, (h + 1) * 3600) - Math.max(a, h * 3600))
      }
    }

    let total = 0
    for (const s of sessions) {
      if (!s?.startedAt) continue
      const start = secondsOfDay(s.startedAt)
      if (start == null) continue
      const secs = Math.max(0, Number(s.seconds) || 0)
      spread(start, start + secs)
      total += secs
    }

    // The live, growing session (accent).
    let liveHour = null
    if (live?.startedAt && localKey(new Date(live.startedAt)) === dayKey) {
      const start = secondsOfDay(live.startedAt)
      if (start != null) {
        const now = new Date()
        const nowSec = Math.min(DAY_SECONDS, now.getHours() * 3600 + now.getMinutes() * 60 + now.getSeconds())
        spread(start, Math.max(start + 1, nowSec))
        total += Math.max(1, nowSec - start)
        liveHour = hh(Math.min(23, Math.floor(nowSec / 3600)))
      }
    }

    return {
      total,
      liveHour,
      data: hours.map((v, h) => ({ key: hh(h), label: `${hh(h)}:00`, value: v })),
    }
    // `tick` forces a per-second recompute so the live hour grows.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [sessions, live, dayKey, tick])

  const units = Math.max(2, Math.round((Number(height) || UNIT * 3) / UNIT))

  return (
    <div>
      <div className="g-u g-u--bare">
        <div className="g-row">
          <span className="g-k">{live ? 'Recording' : 'Tracked'}</span>
          <span className={live ? 'g-v g-v--ac' : 'g-v'}>
            {formatDuration(model.total)}
            {live?.category ? ` · ${live.category}` : ''}
          </span>
        </div>
      </div>
      <Bars
        data={model.data}
        height={`calc(var(--u) * ${units})`}
        selectedKey={model.liveHour}
        axis={['00:00', '06:00', '12:00', '18:00', '23:00']}
        format={formatDuration}
        ariaLabel={`Time tracked by hour on ${dayKey}`}
      />
    </div>
  )
}
