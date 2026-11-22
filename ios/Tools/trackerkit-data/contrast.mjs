// What the web's own contrast check measures, line for line, for
// ContrastTests to hold the Swift port's pair list and maths against
// (10 §3.7): every pair `node scripts/design/check-tokens.mjs --verbose`
// prints, in its order, with the ratio and the two colours as printed.
import { spawnSync } from 'node:child_process'
import { fileURLToPath } from 'node:url'

const CHECK = 'scripts/design/check-tokens.mjs'

export default function register({ fixture, fail }) {
  fixture(
    'contrast-checks',
    () => {
      // The script runs on import and ends the process, so it is run as a
      // command. Its exit code is not read: a hex somewhere in src/ fails the
      // run without touching the contrast lines, which are all printed.
      const root = fileURLToPath(new URL('../../..', import.meta.url))
      const run = spawnSync(process.execPath, [CHECK, '--verbose'], { cwd: root, encoding: 'utf8', maxBuffer: 1 << 26 })
      if (run.error || typeof run.stdout !== 'string') fail(`${CHECK} did not run: ${run.error?.message || run.stderr}`)
      const lines = run.stdout.split('\n')

      const checks = []
      const decorative = []
      const pair = /^(?:ok {2}|FAIL) +([0-9.]+):1 \(min ([0-9.]+)\) (light|dark)(?: ([a-z]+))? +(\S+ on .+?) {2}(#[0-9A-F]{6}(?: ring #[0-9A-F]{6})?) \/ (#[0-9A-F]{6})(?: {2}· (.*))?$/
      const plain = /^ +([0-9.]+):1 (light|dark) +(\S+ on \S+)$/
      for (const line of lines) {
        const m = pair.exec(line)
        if (m) {
          checks.push({ theme: m[3], label: m[4] ?? null, pair: m[5], min: Number(m[2]), ratio: m[1], fg: m[6], bg: m[7] })
          continue
        }
        const d = plain.exec(line)
        if (d) decorative.push({ theme: d[2], pair: d[3], ratio: d[1] })
        else if (/^(ok|FAIL) /.test(line)) fail(`${CHECK} printed a line this exporter cannot read:\n${line}`)
      }
      // The script's own count, from its last line: nothing was dropped.
      const said = /^(\d+) contrast checks in /m.exec(run.stdout)?.[1]
      if (Number(said) !== checks.length) fail(`${CHECK} says it made ${said} contrast checks; ${checks.length} lines were read`)
      if (!decorative.length) fail(`${CHECK} --verbose printed no decorative pairs`)
      return { source: `node ${CHECK} --verbose`, count: checks.length, checks, decorative }
    },
    { depth: 2 },
  )
}
