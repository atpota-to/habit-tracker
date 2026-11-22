// F-models (05 §5.0): the check-tracker-models fixture, from its verbatim copy
// in ios/Tools/models-fixture.mjs (00 C-57).

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const COPY = 'ios/Tools/models-fixture.mjs'
const BEGIN = '// ---- BEGIN verbatim copy ----\n'
const END = '// ---- END verbatim copy ----\n'

// The copy still equals the lines of the bench its header names, or the run
// stops, saying what to do.
function assertVerbatim(fail) {
  const copy = fs.readFileSync(path.join(ROOT, COPY), 'utf8')
  const header = /^\/\/ Source: (\S+) lines (\d+)-(\d+)$/m.exec(copy)
  if (!header) fail(`${COPY} has no "// Source: <script> lines <a>-<b>" line`)
  const [, script, first, last] = header
  const from = copy.indexOf(BEGIN)
  const to = copy.indexOf(END)
  if (from < 0 || to < from) fail(`${COPY} has lost its BEGIN and END markers`)
  const body = copy.slice(from + BEGIN.length, to)
  const lines = fs.readFileSync(path.join(ROOT, script), 'utf8').split('\n')
  const source = `${lines.slice(Number(first) - 1, Number(last)).join('\n')}\n`
  if (body === source) return
  const whole = lines.join('\n')
  const at = whole.indexOf(body)
  const hint =
    at >= 0
      ? `The copy is still in the bench, but from line ${whole.slice(0, at).split('\n').length}: correct the line numbers in its header.`
      : `The bench's fixture has changed: copy its lines (from "const NOW" to "const eOf") between the markers again, and correct the line numbers in the header.`
  fail(`${COPY} is not lines ${first}-${last} of ${script}. ${hint}`)
}

export default function register({ fixture, load, fail, LONDON }) {
  // NOW (Saturday 19 September 2026, 14:32 London), the 16 trackers in the
  // bench's order (run water floss mood weight coffee sleep posts reading
  // garden meals strength darts kitchen old older), their entries by tracker
  // URI, the running clock, and WEEK (dates.weekWindow(NOW, NOW), its Dates
  // as ISO instants).
  fixture(
    'models-fixture',
    async () => {
      assertVerbatim(fail)
      const m = await load(COPY)
      return { zone: LONDON, now: m.NOW, trackers: m.trackers, entriesByTracker: m.entriesByTracker, runningTimer: m.runningTimer, week: m.WEEK }
    },
    { zone: LONDON, depth: 3 },
  )
}
