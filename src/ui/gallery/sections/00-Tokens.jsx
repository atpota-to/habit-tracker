// Every token in the current theme, read from tokens.css itself so the page
// cannot drift from the file: the neutral and check-in colours as swatches,
// shadows, radii, space and sizes drawn to scale, every label role for every
// label, text-on-surface contrast, and the type scale.
import { useLayoutEffect, useRef, useState } from 'react'
import tokensSource from '../../tokens.css?raw'
import { contrast, tokenAt } from '../contrast.js'
import s from './00-Tokens.module.css'

export const title = 'Tokens'

const LABELS = ['brick', 'slate', 'mustard', 'moss', 'plum', 'kraft', 'grey']
const ROLES = [
  'solid', 'on-solid', 'on-solid-dim', 'on-solid-line', 'on-white', 'glass', 'tint', 'ink',
  'ink-deep', 'mark', 'soft', 'mid', 'dot', 'bright', 'ring',
]

// The groups of the first :root block, in file order. The raw label palette
// is shown through the label roles instead (each role is that palette).
function parseGroups(src) {
  const start = src.indexOf(':root {')
  const body = src.slice(start + 7, src.indexOf('\n}', start))
  const groups = []
  let group = null
  for (const line of body.split('\n')) {
    const g = line.match(/\/\*\s*@group\s+(.+?)\s*\*\//)
    if (g) {
      group = { name: g[1], tokens: [] }
      groups.push(group)
      continue
    }
    if (!group) continue
    for (const m of line.matchAll(/(--[\w-]+)\s*:/g)) group.tokens.push(m[1])
  }
  return groups.filter((g) => !g.name.startsWith('Label palette'))
}

const GROUPS = parseGroups(tokensSource)

function kindOf(name, value) {
  if (/shadow/.test(name)) return 'shadow'
  if (/^--r-/.test(name)) return 'radius'
  if (/^--(s-\d+|gutter|gutter-title|main-pad)$/.test(name)) return 'space'
  if (/^--(font|fw|fs|lh|ls)-/.test(name)) return 'value'
  if (value && typeof CSS !== 'undefined' && CSS.supports('color', value)) return 'color'
  if (/^-?\d/.test(value) && /px$/.test(value)) return 'size'
  return 'value'
}

function useTokenValues(names, theme) {
  const [values, setValues] = useState({})
  useLayoutEffect(() => {
    const root = document.documentElement
    setValues(Object.fromEntries(names.map((n) => [n, tokenAt(root, n)])))
  }, [names, theme])
  return values
}

const ALL_NAMES = GROUPS.flatMap((g) => g.tokens)

function Token({ name, value }) {
  const kind = kindOf(name, value)
  const sw = { '--sw': `var(${name})` }
  return (
    <li className={s.token} data-kind={kind}>
      {kind === 'color' && <span className={s.swatch} style={sw} aria-hidden="true" />}
      {kind === 'shadow' && <span className={s.shadow} style={{ boxShadow: `var(${name})` }} aria-hidden="true" />}
      {kind === 'radius' && <span className={s.radius} style={{ borderRadius: `var(${name})` }} aria-hidden="true" />}
      {(kind === 'space' || kind === 'size') && (
        <span className={s.bar} aria-hidden="true">
          <span style={{ width: `min(100%, var(${name}))` }} />
        </span>
      )}
      <span className={s.tokenText}>
        <code className={s.name}>{name}</code>
        <span className={s.value}>{value || ' '}</span>
      </span>
    </li>
  )
}

const reducedMotion = () => window.matchMedia('(prefers-reduced-motion: reduce)').matches

function TokenGroups({ theme }) {
  const values = useTokenValues(ALL_NAMES, theme)
  return GROUPS.map((g) => (
    <div key={g.name} className={s.group}>
      <h3 className={s.groupTitle}>{g.name}</h3>
      {g.name === 'Motion' && reducedMotion() && (
        <p className={s.note}>Reduced motion is on, so slides read as a 120ms fade here.</p>
      )}
      <ul role="list" className={s.tokens}>
        {g.tokens.map((n) => (
          <Token key={n} name={n} value={values[n]} />
        ))}
      </ul>
    </div>
  ))
}

// ------------------------------------------------------------- text matrix

const TEXT = ['--ink', '--ink-2', '--ink-3', '--dim', '--faint']
const SURFACES = ['--page', '--canvas', '--surface', '--sunken', '--fill', '--fill-2', '--fill-3', '--fill-on', '--raised']
const QUIET = ['--page', '--canvas', '--surface', '--sunken']
const allowed = (t, bg) => t !== '--faint' || QUIET.includes(bg)

function useRatios(ref, theme) {
  const [ratios, setRatios] = useState({})
  useLayoutEffect(() => {
    const out = {}
    for (const el of ref.current.querySelectorAll('[data-pair]')) {
      const cs = getComputedStyle(el)
      out[el.dataset.pair] = contrast(cs.color, cs.backgroundColor)
    }
    setRatios(out)
  }, [ref, theme])
  return ratios
}

function TextMatrix({ theme }) {
  const ref = useRef(null)
  const ratios = useRatios(ref, theme)
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>Text on surfaces</h3>
      <p className={s.note}>
        Contrast in this theme. Faint is for the page, canvas, surface and sunken only.
      </p>
      <div className={s.scroller} ref={ref}>
        <table className={s.matrix}>
          <caption className="sr">Contrast of each text colour on each surface</caption>
          <thead>
            <tr>
              <th scope="col">
                <span className="sr">Text</span>
              </th>
              {SURFACES.map((bg) => (
                <th key={bg} scope="col">
                  <code>{bg}</code>
                </th>
              ))}
            </tr>
          </thead>
          <tbody>
            {TEXT.map((t) => (
              <tr key={t}>
                <th scope="row">
                  <code>{t}</code>
                </th>
                {SURFACES.map((bg) => {
                  const key = `${t}|${bg}`
                  const r = ratios[key]
                  const ok = allowed(t, bg)
                  return (
                    <td key={bg}>
                      <span
                        className={s.cell}
                        data-pair={key}
                        data-off={ok ? undefined : ''}
                        style={{ color: `var(${t})`, background: `var(${bg})` }}
                      >
                        <span className={s.cellSample}>Aa</span>
                        <span className={s.cellRatio}>{r ? `${r.toFixed(1)}:1` : ' '}</span>
                        {!ok && <span className={s.cellOff}>Not used</span>}
                      </span>
                    </td>
                  )
                })}
              </tr>
            ))}
          </tbody>
        </table>
      </div>
    </div>
  )
}

// ------------------------------------------------------------- labels

const WEEK = [
  ['M', 3.2],
  ['T', 0],
  ['W', 0],
  ['T', 5],
  ['F', 0],
  ['S', 5.9],
  ['S', 0],
]

function LabelCard({ id, theme }) {
  const ref = useRef(null)
  const [vals, setVals] = useState({})
  useLayoutEffect(() => {
    setVals(Object.fromEntries(ROLES.map((r) => [r, tokenAt(ref.current, `--l-${r}`)])))
  }, [theme])

  return (
    <article className={s.label} data-label={id} ref={ref} aria-labelledby={`label-${id}`}>
      <h4 id={`label-${id}`} className={s.labelName}>
        {id}
      </h4>

      <ul role="list" className={s.roles}>
        {ROLES.map((r) => (
          <li key={r} className={s.role}>
            <span className={s.roleSwatch} style={{ '--sw': `var(--l-${r})` }} aria-hidden="true" />
            <span className={s.tokenText}>
              <code className={s.name}>--l-{r}</code>
              <span className={s.value}>{vals[r] || ' '}</span>
            </span>
          </li>
        ))}
      </ul>

      <div className={s.specimens}>
        <div className={s.solid} data-surface="solid">
          <span className={s.solidHead}>Mood</span>
          <span className={s.solidQ}>How was your mood?</span>
          <span className={s.solidHint}>Tap an answer to log it and move on.</span>
          <span className={s.solidRow}>
            <span className={s.glass}>Okay</span>
            <span className={s.wash}>5 km</span>
            <span className={s.pick}>5.9 km</span>
          </span>
          <span className={s.outline}>Change it first</span>
        </div>

        <div className={s.tile}>
          <span className={s.tileHead}>Run</span>
          <span className={s.tileFigure}>
            14.1 <span className={s.tileDeep}>/ 20 km</span>
          </span>
          <span className={s.tileInk}>5.9 to go tonight</span>
          <span className={s.bars} role="img" aria-label="This week: logged on 3 of 7 days">
            {WEEK.map(([d, v], i) => (
              <span key={i} className={s.barCol}>
                <span className={s.barTrack}>
                  <span
                    className={v ? s.barOn : s.barOff}
                    style={{ height: v ? `${Math.round((v / 6) * 100)}%` : undefined }}
                  />
                </span>
                <span className={s.barDay}>{d}</span>
              </span>
            ))}
          </span>
          <span className={s.mid} aria-hidden="true">
            <span />
          </span>
        </div>

        <div className={s.dark} data-surface="dark">
          <span className={s.chip}>
            <span className={s.dot} aria-hidden="true" />
            Run
          </span>
          <span
            className={s.progress}
            role="progressbar"
            aria-label="Check-in progress"
            aria-valuemin={1}
            aria-valuemax={5}
            aria-valuenow={3}
            aria-valuetext="Question 3 of 5"
          >
            <span className={s.segDone} />
            <span className={s.segDone} />
            <span className={s.segNow} />
            <span className={s.segTodo} />
            <span className={s.segTodo} />
          </span>
        </div>

        <span className={s.onSurface} aria-hidden="true">
          <span className={s.swatchSolid} />
          <span className={s.swatchSolid} data-on="canvas" />
        </span>
      </div>
    </article>
  )
}

function Labels({ theme }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>Labels</h3>
      <p className={s.note}>
        Put <code>data-label</code> on an element and read the <code>--l-*</code> roles inside it. No label, or an
        unknown one, is grey.
      </p>
      <div className={s.labels}>
        {LABELS.map((id) => (
          <LabelCard key={id} id={id} theme={theme} />
        ))}
      </div>
    </div>
  )
}

// ------------------------------------------------------------- check-in

function Checkin() {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>Check-in surface</h3>
      <div className={s.hero} data-surface="dark">
        <span className={s.heroTop}>
          <span className={s.heroDim}>Evening check-in</span>
          <span className={s.heroFaint}>23-day streak</span>
        </span>
        <span className={s.heroFigure}>6 to go</span>
        <span className={s.heroDim}>About 2 minutes</span>
        <span className={s.queue}>
          {['brick', 'slate', 'plum', 'moss', 'kraft', 'mustard', 'grey'].map((id) => (
            <span key={id} className={s.chip} data-label={id}>
              <span className={s.dot} aria-hidden="true" />
              {id[0].toUpperCase() + id.slice(1)}
            </span>
          ))}
        </span>
        <span className={s.strip}>
          <span>Mood: Good</span>
          <span className={s.heroKeys}>
            <kbd className={s.kbd} data-kbd>
              N
            </kbd>
            <span className={s.heroDim}>Add a note</span>
          </span>
        </span>
        <span className={s.start}>Start</span>
      </div>
      <p className={s.keyRow}>
        <kbd className={s.kbd} data-kbd>
          Space
        </kbd>
        <span className={s.note}>A key hint on the page. Hidden on touch-only devices.</span>
      </p>
    </div>
  )
}

// ------------------------------------------------------------- type

const TYPE = [
  ['Hero number (desktop)', 'hero-xl', 'display', 800, '--ls-tighter', '6 to go'],
  ['Hero number (phone), card question (desktop)', 'hero', 'display', 800, '--ls-tight', '6 to go'],
  ['Card question (phone)', 'question', 'display', 800, '--ls-tight', 'How was your mood?'],
  ['Page title (desktop)', 'title-xl', 'display', 800, '--ls-tight', 'Trackers'],
  ['Page title (phone)', 'title', 'display', 800, '--ls-tight', 'Friends'],
  ['Sub-page title', 'subtitle', 'display', 800, null, 'Groups and challenges'],
  ['Sheet title', 'sheet', 'display', 800, null, 'Join the challenge'],
  ['Section heading', 'section', 'display', 800, null, 'This week'],
  ['Primary button', 'button', 'display', 800, null, 'Log 5.9 km'],
  ['Primary button (panel)', 'button-sm', 'display', 800, null, 'Start'],
  ['Row title', 'row', 'text', 700, null, 'Evening check-in'],
  ['Body', 'body', 'text', 500, null, 'Picked chard. Last of the tomatoes are on the sill.'],
  ['Secondary', 'secondary', 'text', 600, null, 'About 2 minutes'],
  ['Caption, meta', 'caption', 'text', 600, null, 'Evening check-in · 20:12'],
  ['Tab label, kbd, ledger header', 'micro', 'text', 800, null, 'Trackers'],
]

const WEIGHTS = [
  ['display', 700],
  ['display', 800],
  ['text', 400],
  ['text', 500],
  ['text', 600],
  ['text', 700],
  ['text', 800],
]

const TYPE_NAMES = TYPE.flatMap(([, k]) => [`--fs-${k}`, `--lh-${k}`])

function TypeScale({ theme }) {
  const values = useTokenValues(TYPE_NAMES, theme)
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>Type</h3>
      <ul role="list" className={s.type}>
        {TYPE.map(([role, k, family, weight, ls, sample]) => (
          <li key={k} className={s.typeRow}>
            <span
              className={s.typeSample}
              style={{
                fontFamily: `var(--font-${family})`,
                fontSize: `var(--fs-${k})`,
                lineHeight: `var(--lh-${k})`,
                fontWeight: weight,
                letterSpacing: ls ? `var(${ls})` : undefined,
              }}
            >
              {sample}
            </span>
            <span className={s.typeMeta}>
              {role} · {parseInt(values[`--fs-${k}`], 10) || ''}/{parseInt(values[`--lh-${k}`], 10) || ''} ·{' '}
              {weight} · {family === 'display' ? 'Gabarito' : 'Rethink Sans'} · <code>--fs-{k}</code>
            </span>
          </li>
        ))}
      </ul>
      <ul role="list" className={s.weights}>
        {WEIGHTS.map(([family, w]) => (
          <li key={family + w} style={{ fontFamily: `var(--font-${family})`, fontWeight: w }}>
            {family === 'display' ? 'Gabarito' : 'Rethink Sans'} {w} · 0123456789
          </li>
        ))}
      </ul>
    </div>
  )
}

export function Section({ theme }) {
  return (
    <div className={s.root}>
      <TokenGroups theme={theme} />
      <TextMatrix theme={theme} />
      <Labels theme={theme} />
      <Checkin />
      <TypeScale theme={theme} />
    </div>
  )
}
