#!/usr/bin/env node
// Gather a run's accessibility files into one markdown report, so an audit
// reads one file instead of hundreds (README.md "Accessibility").
//
//   node scripts/preview/a11y-report.mjs <dir>              -> <dir>/a11y-report.md
//   node scripts/preview/a11y-report.mjs <dir> --out <file>  (or --out - for stdout)
//
// Reads every *.axe.json (shoot.mjs --axe) and *.focus.json (--focus-walk)
// under <dir>, at any depth, and writes: a summary; axe's WCAG A/AA
// violations by rule (impact, nodes, shots and screens, the commonest
// targets, a sample target with its html and axe's summary, every shot);
// best practice and needs-review the same way, shorter; the focus walk's
// problems by kind (no visible ring, covered by a fixed or sticky element,
// off-screen) and its notes; then every screen (the target shot) with its
// shots' figures. Deterministic: the same files give the same report.
//
// Exits 0 with the report written (a finding is the report's to say, not
// the exit code's), 1 when <dir> holds no such file or can't be read.

import { readdirSync, readFileSync, statSync, writeFileSync } from 'node:fs'
import { join, relative, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

import { impactRank } from './a11y.mjs'

/** Every *.axe.json and *.focus.json under `dir` (sorted), parsed; `bad` the ones that wouldn't parse. */
export function collectA11yFiles(dir) {
  const out = { axe: [], focus: [], bad: [] }
  const walk = (d) => {
    for (const name of readdirSync(d).sort()) {
      const p = join(d, name)
      let st
      try {
        st = statSync(p)
      } catch {
        continue
      }
      if (st.isDirectory()) walk(p)
      else if (/\.(axe|focus)\.json$/.test(name)) {
        const kind = name.endsWith('.axe.json') ? 'axe' : 'focus'
        const file = relative(dir, p)
        try {
          out[kind].push({ file, data: JSON.parse(readFileSync(p, 'utf8')) })
        } catch (e) {
          out.bad.push({ file, error: String(e.message || e).split('\n')[0] })
        }
      }
    }
  }
  walk(dir)
  return out
}

// ------------------------------------------------------------------ markdown

const code = (s) => {
  const t = String(s ?? '').replace(/\s+/g, ' ').trim()
  if (!t) return '–'
  return t.includes('`') ? `\`\` ${t} \`\`` : `\`${t}\``
}
const cell = (s) => String(s ?? '').replace(/\s+/g, ' ').replace(/\|/g, '\\|').trim() || '–'
const plural = (n, one, many = `${one}s`) => `${n} ${n === 1 ? one : many}`
const targetOf = (node) => (Array.isArray(node?.target) ? node.target.join(' >>> ') : String(node?.target ?? ''))
const shotOf = (entry) => entry.data.shot || entry.file.replace(/\.(axe|focus)\.json$/, '')
const table = (head, rows) => (rows.length ? [`| ${head.join(' | ')} |`, `|${head.map(() => '---').join('|')}|`, ...rows.map((r) => `| ${r.map(cell).join(' | ')} |`)].join('\n') : '')

// One axe list (violations, bestPractice or incomplete) across every shot,
// by rule: the shots, the nodes, the commonest targets, a sample.
function byRule(axe, key) {
  const rules = new Map()
  for (const e of axe) {
    const shot = shotOf(e)
    for (const r of e.data[key] || []) {
      if (!rules.has(r.id)) rules.set(r.id, { id: r.id, impact: r.impact, help: r.help, helpUrl: r.helpUrl, wcag: r.wcag || [], nodes: 0, shots: new Map(), screens: new Set(), targets: new Map(), sample: null })
      const g = rules.get(r.id)
      if (impactRank(r.impact) < impactRank(g.impact)) g.impact = r.impact
      g.nodes += r.nodeCount ?? r.nodes.length
      g.shots.set(shot, (g.shots.get(shot) || 0) + (r.nodeCount ?? r.nodes.length))
      g.screens.add(e.data.name || shot)
      for (const n of r.nodes || []) {
        const t = targetOf(n)
        if (!g.targets.has(t)) g.targets.set(t, new Set())
        g.targets.get(t).add(shot)
        if (!g.sample) g.sample = { shot, node: n }
      }
    }
  }
  return [...rules.values()].sort((a, b) => impactRank(a.impact) - impactRank(b.impact) || b.nodes - a.nodes || a.id.localeCompare(b.id))
}

function ruleSection(g, { full = true } = {}) {
  const lines = []
  lines.push(`### ${code(g.id)} · ${g.impact || 'no impact given'} · ${plural(g.nodes, 'node')} in ${plural(g.shots.size, 'shot')} (${plural(g.screens.size, 'screen')})`)
  lines.push('')
  lines.push(`${g.help}${g.wcag.length ? ` (WCAG ${g.wcag.join(', ')})` : ''}${g.helpUrl ? ` · <${g.helpUrl}>` : ''}`)
  lines.push('')
  const targets = [...g.targets].sort((a, b) => b[1].size - a[1].size || a[0].localeCompare(b[0]))
  if (targets.length) {
    lines.push('Commonest targets:')
    for (const [t, shots] of targets.slice(0, full ? 5 : 3)) lines.push(`- ${code(t)}: ${plural(shots.size, 'shot')}`)
    if (targets.length > (full ? 5 : 3)) lines.push(`- and ${plural(targets.length - (full ? 5 : 3), 'other target')}`)
    lines.push('')
  }
  if (g.sample) {
    const { shot, node } = g.sample
    lines.push(`Sample, from ${code(shot)}: ${code(targetOf(node))}`)
    lines.push('')
    lines.push('```html')
    lines.push(String(node.html || '').replace(/\s+/g, ' ').trim().slice(0, 400))
    lines.push('```')
    if (node.summary) {
      lines.push('')
      for (const l of String(node.summary).split('\n').map((x) => x.trim()).filter(Boolean).slice(0, full ? 4 : 2)) lines.push(`> ${l}`)
    }
    lines.push('')
  }
  const shots = [...g.shots].sort((a, b) => a[0].localeCompare(b[0]))
  lines.push(`Shots: ${shots.map(([s, n]) => `${code(s)} (${n})`).join(', ')}`)
  lines.push('')
  return lines
}

// The focus walk's problems and notes, by kind (the words before any detail).
const kindOf = (what) => String(what).replace(/ \(.*$/, '').replace(/: \d+ of 4 points.*$/, '')
function focusKinds(focus, key) {
  const kinds = new Map()
  for (const e of focus) {
    const shot = shotOf(e)
    for (const p of e.data[key] || []) {
      const kind = kindOf(p.what)
      if (!kinds.has(kind)) kinds.set(kind, { kind, rows: [], shots: new Set() })
      const g = kinds.get(kind)
      g.shots.add(shot)
      const s = (e.data.stops || []).find((x) => x.i === p.stop) || null
      g.rows.push({ shot, stop: s ? s.i + 1 : '–', role: s?.role || s?.tag || '–', name: s?.name ?? '', selector: s?.selector || '', what: p.what, by: s?.covered?.by || '' })
    }
  }
  return [...kinds.values()].sort((a, b) => b.rows.length - a.rows.length || a.kind.localeCompare(b.kind))
}

/**
 * The markdown report for `files` (collectA11yFiles' shape). `dir` names the
 * folder in the head.
 */
export function buildA11yReport(files, { dir = '.' } = {}) {
  const axe = [...files.axe].sort((a, b) => shotOf(a).localeCompare(shotOf(b)))
  const focus = [...files.focus].sort((a, b) => shotOf(a).localeCompare(shotOf(b)))
  const shots = new Set([...axe, ...focus].map(shotOf))
  const tools = [...new Set(axe.map((e) => e.data.tool).filter(Boolean))].sort()
  const L = []
  L.push('# Accessibility report')
  L.push('')
  L.push(
    `${code(dir)}: ${plural(shots.size, 'shot')}; ${plural(axe.length, 'axe run')}${tools.length ? ` (${tools.join(', ')}: WCAG 2.0, 2.1 and 2.2 A and AA, best practice as notes)` : ''}, ${plural(focus.length, 'focus walk')}.`,
  )
  L.push('')

  const violations = byRule(axe, 'violations')
  const best = byRule(axe, 'bestPractice')
  const review = byRule(axe, 'incomplete')
  const problems = focusKinds(focus, 'problems')
  const notes = focusKinds(focus, 'notes')
  const shotsWith = (key) => axe.filter((e) => (e.data[key] || []).length).length
  const nodes = (rules) => rules.reduce((n, g) => n + g.nodes, 0)
  const stops = focus.reduce((n, e) => n + (e.data.stops || []).length, 0)
  const focusFailing = focus.filter((e) => (e.data.problems || []).length).length
  const missing = axe.filter((e) => (e.data.missing || []).length)

  L.push('## Summary')
  L.push('')
  L.push(
    table(
      ['', 'rules', 'nodes', 'shots'],
      [
        ['WCAG A/AA violations', violations.length, nodes(violations), `${shotsWith('violations')} of ${axe.length}`],
        ['Best practice (notes)', best.length, nodes(best), `${shotsWith('bestPractice')} of ${axe.length}`],
        ['Needs review (axe incomplete)', review.length, nodes(review), `${shotsWith('incomplete')} of ${axe.length}`],
      ],
    ),
  )
  L.push('')
  if (focus.length) {
    const count = (kind) => problems.find((g) => g.kind === kind)?.rows.length || 0
    L.push(
      `Focus walk: ${plural(stops, 'stop')} in ${plural(focus.length, 'shot')}; ${plural(problems.reduce((n, g) => n + g.rows.length, 0), 'problem')} in ${plural(focusFailing, 'shot')} ` +
        `(no visible focus indicator ${count('no visible focus indicator')}, covered by a fixed or sticky element ${problems.filter((g) => g.kind.startsWith('covered by')).reduce((n, g) => n + g.rows.length, 0)}, off-screen ${count('off-screen after scrolling')}, keyboard trap ${count('Tab does not leave it')}).`,
    )
    L.push('')
  }
  if (missing.length) {
    L.push(`**Not checked:** ${missing.map((e) => `${code(shotOf(e))} (${e.data.missing.join(', ')} did not run)`).join(', ')}.`)
    L.push('')
  }
  if (files.bad.length) {
    L.push(`**Unreadable:** ${files.bad.map((b) => `${code(b.file)} (${b.error})`).join(', ')}.`)
    L.push('')
  }

  if (axe.length) {
    L.push('## WCAG A/AA violations, by rule')
    L.push('')
    if (!violations.length) L.push('None.', '')
    for (const g of violations) L.push(...ruleSection(g))
    L.push('## Best practice (notes), by rule')
    L.push('')
    if (!best.length) L.push('None.', '')
    for (const g of best) L.push(...ruleSection(g, { full: false }))
    L.push('## Needs review (axe incomplete), by rule')
    L.push('')
    L.push(review.length ? table(['rule', 'impact', 'nodes', 'shots', 'sample target', 'why'], review.map((g) => [code(g.id), g.impact || '–', g.nodes, g.shots.size, code(targetOf(g.sample?.node)), String(g.sample?.node?.summary || '').split('\n').map((x) => x.trim()).filter(Boolean).slice(1, 2).join(' ').slice(0, 160)])) : 'None.')
    L.push('')
  }

  if (focus.length) {
    L.push('## Focus walk problems')
    L.push('')
    if (!problems.length) L.push('None.', '')
    for (const g of problems) {
      L.push(`### ${g.kind}: ${plural(g.rows.length, 'stop')} in ${plural(g.shots.size, 'shot')}`)
      L.push('')
      const covered = g.kind.startsWith('covered by')
      L.push(table(['shot', 'stop', 'role', 'name', covered ? 'covered by' : 'selector'], g.rows.map((r) => [code(r.shot), r.stop, r.role, r.name ? `"${String(r.name).slice(0, 60)}"` : '–', code(covered ? r.by : r.selector)])))
      L.push('')
    }
    L.push('## Focus walk notes')
    L.push('')
    L.push(notes.length ? table(['note', 'stops', 'shots', 'first'], notes.map((g) => [g.kind, g.rows.length, g.shots.size, `${code(g.rows[0].shot)} stop ${g.rows[0].stop}${g.rows[0].name ? ` "${String(g.rows[0].name).slice(0, 40)}"` : ''}`])) : 'None.')
    L.push('')
  }

  // By screen: the target each shot was taken of (its name less size and theme).
  L.push('## By screen')
  L.push('')
  const screens = new Map()
  for (const [kind, list] of [['axe', axe], ['focus', focus]]) {
    for (const e of list) {
      const key = e.data.name || shotOf(e)
      if (!screens.has(key)) screens.set(key, { key, path: e.data.path, screen: e.data.screen, shots: new Map() })
      const sc = screens.get(key)
      const shot = shotOf(e)
      if (!sc.shots.has(shot)) sc.shots.set(shot, { shot, size: e.data.size, theme: e.data.theme })
      sc.shots.get(shot)[kind] = e.data
    }
  }
  for (const sc of [...screens.values()].sort((a, b) => a.key.localeCompare(b.key))) {
    L.push(`### ${code(sc.key)}${sc.path ? ` · ${code(sc.path)}` : ''}${sc.screen ? ` · data-screen ${code(sc.screen)}` : ''}`)
    L.push('')
    const rows = [...sc.shots.values()].sort((a, b) => a.shot.localeCompare(b.shot))
    L.push(
      table(
        ['shot', 'WCAG rules (nodes)', 'best practice', 'to review', 'focus stops', 'focus problems', 'walk ended'],
        rows.map((r) => {
          const v = r.axe?.violations || []
          return [
            code(r.shot),
            r.axe ? (v.length ? v.map((x) => `${x.id} (${x.nodeCount})`).join(', ') : '0') : '–',
            r.axe ? (r.axe.bestPractice || []).length : '–',
            r.axe ? (r.axe.incomplete || []).length : '–',
            r.focus ? (r.focus.stops || []).length : '–',
            r.focus ? (r.focus.problems || []).map((p) => `${kindOf(p.what)} (stop ${p.stop + 1})`).join(', ') || '0' : '–',
            r.focus ? r.focus.ended : '–',
          ]
        }),
      ),
    )
    L.push('')
  }
  return `${L.join('\n').replace(/\n{3,}/g, '\n\n').trimEnd()}\n`
}

/** One line for the terminal: what the report found. */
export function reportLine(files) {
  const v = files.axe.reduce((n, e) => n + (e.data.violations || []).length, 0)
  const failing = files.axe.filter((e) => (e.data.violations || []).length).length
  const fp = files.focus.reduce((n, e) => n + (e.data.problems || []).length, 0)
  return `${files.axe.length} axe file(s), ${failing} with WCAG A/AA violations (${v} rule hit(s)); ${files.focus.length} focus walk(s), ${fp} problem stop(s)${files.bad.length ? `; ${files.bad.length} unreadable` : ''}`
}

async function main(argv) {
  let dir = null
  let out = null
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    if (a === '--out') {
      out = argv[++i]
      if (!out) throw new Error('--out needs a file (or - for stdout)')
    } else if (a === '-h' || a === '--help') {
      console.log('Usage: node scripts/preview/a11y-report.mjs <dir> [--out <file>|-]\n  Gathers every *.axe.json and *.focus.json under <dir> into one markdown report (default <dir>/a11y-report.md).')
      return 0
    } else if (a.startsWith('--')) throw new Error(`Unknown flag ${a}`)
    else if (dir) throw new Error('one <dir>')
    else dir = a
  }
  if (!dir) throw new Error('Usage: node scripts/preview/a11y-report.mjs <dir> [--out <file>|-]')
  dir = resolve(dir)
  const files = collectA11yFiles(dir)
  if (!files.axe.length && !files.focus.length) {
    console.error(`a11y-report: no *.axe.json or *.focus.json under ${dir} (shoot with --axe and/or --focus-walk)`)
    return 1
  }
  const md = buildA11yReport(files, { dir })
  if (out === '-') process.stdout.write(md)
  else {
    const file = resolve(out || join(dir, 'a11y-report.md'))
    writeFileSync(file, md)
    console.log(`a11y-report: ${reportLine(files)} -> ${file}`)
  }
  return 0
}

if (process.argv[1] && resolve(process.argv[1]) === fileURLToPath(import.meta.url)) {
  main(process.argv.slice(2))
    .then((code) => process.exit(code))
    .catch((e) => {
      console.error(`a11y-report: ${e?.message || e}`)
      process.exit(1)
    })
}
