import { useMemo } from 'react'
import { Timeline } from '../mt/timeline/index.js'
import { LANE, windowFor } from '../../utils/timeline.js'

// The landing page's three short sections (docs/multitrack.md §G "Login").
//
// No bento, no tiles, no icons: ONE column of three sections, each one
// sentence and a static mini multitrack drawn in grey — the real
// `mt/timeline` engine, handed made-up marks, so a stranger sees the actual
// thing the app is before they sign in. Nothing here reads a store, a service
// or the network; the samples are pure data built once.
//
// Grey is deliberate. A tape label names a track the visitor does not have
// yet, so the samples wear `--label-grey` (the `color: null` default) and the
// colour only shows up once a track is theirs.

const COLS = 7

// A day's fraction of the week, with a 0..1 x for each column edge.
const at = (day) => day / COLS
const to = (day) => (day + 1) / COLS

function bar(id, day, frac) {
  return { id, kind: 'bar', x0: at(day), x1: to(day), y0: LANE.barBase - frac * LANE.barMax, y1: LANE.barBase }
}

function clip(id, day, frac) {
  return {
    id,
    kind: 'clip',
    x0: at(day),
    x1: at(day) + (1 / COLS) * Math.min(1, frac),
    y0: LANE.clipTop,
    y1: LANE.clipTop + LANE.clipH,
  }
}

function ticks(id, day, n) {
  return Array.from({ length: n }, (_, i) => ({
    id: `${id}-${i}`,
    kind: 'tick',
    x0: at(day),
    y0: LANE.tickTop,
    index: i,
  }))
}

function flag(id, day, stub) {
  return { id, kind: 'flag', x0: at(day) + 0.5 / COLS, y0: LANE.flagTop, y1: LANE.flagTop + LANE.flagH, stub }
}

function rows(id, day, n) {
  return Array.from({ length: n }, (_, i) => ({
    id: `${id}-${i}`,
    kind: 'row',
    x0: at(day),
    x1: to(day),
    y0: LANE.rowTop,
    index: i,
  }))
}

function diamond(id, day, done) {
  return { id, kind: done ? 'diamond' : 'diamond-plan', x0: at(day) + 0.5 / COLS, y0: LANE.diamondTop }
}

const SECTIONS = [
  {
    key: 'week',
    title: 'A week, across the screen',
    copy: 'Every tracker is a track and time runs left to right. One glance says what you kept and what you did not — misses are counted, never scolded.',
    tracks: [
      { uri: 'w1', name: 'Run', reading: '14.2 of 20 km' },
      { uri: 'w2', name: 'Water', reading: '6 of 8 today' },
      { uri: 'w3', name: 'Mood', reading: 'okay · 3' },
    ],
    marks: {
      w1: [bar('w1a', 2, 0.8), bar('w1b', 4, 0.61), bar('w1c', 5, 0.42)],
      w2: [...ticks('w2a', 0, 8), ...ticks('w2b', 2, 7), ...ticks('w2c', 4, 8), ...ticks('w2d', 5, 6)],
      w3: [0, 1, 2, 3, 4, 5].map((d, i) => ({
        id: `w3-${d}`,
        kind: 'step',
        x0: at(d),
        x1: to(d),
        y0: LANE.stepTop + (1 - [3, 4, 2, 3, 4, 3][i] / 5) * LANE.stepSpan,
      })),
    },
  },
  {
    key: 'kinds',
    title: 'Six kinds of record, one grammar',
    copy: 'A session is a clip, a note is a flag, a set of fields is a stack of rows, a project is a region with a diamond on every step. Log it however it happens.',
    tracks: [
      { uri: 'k1', name: 'Reading', reading: '2 h 44 wk' },
      { uri: 'k2', name: 'Garden log', reading: '3 notes wk' },
      { uri: 'k3', name: 'Strength', reading: '3 sessions wk' },
      { uri: 'k4', name: 'Kitchen', reading: '5 of 9 steps' },
    ],
    marks: {
      k1: [clip('k1a', 0, 0.42), clip('k1b', 2, 0.66), clip('k1c', 4, 0.5), clip('k1d', 5, 0.78)],
      k2: [flag('k2a', 1, 'Mulched'), flag('k2b', 3, 'Staked'), flag('k2c', 5)],
      k3: [...rows('k3a', 0, 3), ...rows('k3b', 2, 2), ...rows('k3c', 4, 3)],
      k4: [
        { id: 'k4r', kind: 'region', x0: 0, x1: 1, y0: LANE.regionTop, y1: LANE.regionTop + LANE.regionH },
        diamond('k4a', 1, true),
        diamond('k4b', 3, true),
        diamond('k4c', 6, false),
      ],
    },
  },
  {
    key: 'now',
    title: 'Now is a playhead',
    copy: 'The line down the week is this minute. A running clock is the clip touching it, and it keeps running when you close the app or pick the phone up on another device.',
    tracks: [
      { uri: 'n1', name: 'Deep work', reading: '4 h 10 wk', live: '0:42' },
      { uri: 'n2', name: 'Words', reading: '1,240 today' },
    ],
    marks: {
      n1: [clip('n1a', 1, 0.7), clip('n1b', 3, 0.55), { ...clip('n1c', 5, 0.35), live: true }],
      n2: [bar('n2a', 1, 0.7), bar('n2b', 2, 0.55), bar('n2c', 3, 0.9), bar('n2d', 4, 0.75), bar('n2e', 5, 0.62)],
    },
  },
]

export default function LandingSections() {
  // One `now` for the whole page, so the three samples agree and the playhead
  // does not jitter between them.
  const now = useMemo(() => new Date(), [])
  const win = useMemo(() => windowFor('week', now, now), [now])

  return (
    <>
      {SECTIONS.map((s) => (
        <section key={s.key} className="mt-landing-sec">
          <h2 className="mt-h">{s.title}</h2>
          <p className="mt-copy mt-dim mt-mt-2 mt-mb-3">{s.copy}</p>
          <div className="mt-landing-tl">
            <Timeline
              zoom="week"
              window={win}
              now={now}
              tracks={s.tracks}
              marksByTrack={s.marks}
              size="mini"
              rulerLabel="Track"
            />
          </div>
        </section>
      ))}
    </>
  )
}
