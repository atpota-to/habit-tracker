// Accessibility checks of real screens, for shoot.mjs (README.md
// "Accessibility: --axe, --aria, --focus-walk"). The gallery's controls are
// proved by scripts/design/check-controls.mjs and the tokens' contrast by
// scripts/design/check-tokens.mjs; these run the same kind of checks on a
// screen as the harness draws it, with the fixture's data, in its theme:
//
//   --axe [notes]            axe-core's WCAG 2.0/2.1/2.2 A and AA rules (best
//                            practice as notes) -> <shot>.axe.json
//   --aria                   the accessibility tree a screen reader is given
//                            (Playwright's ariaSnapshot) -> <shot>.aria.txt
//   --focus-walk [n] [notes] Tab from the top, n stops at most: each stop's
//                            role, name, box, ring and cover -> <shot>.focus.json
//
// axe-core is optional, like playwright: found in the repo's node_modules,
// the global node_modules, or at AXE_CORE (axe.min.js, or the package's
// folder). The PNG is the same with or without these: axe is evaluated (no
// <script> added) and puts back the scroll it moved; --aria (which marks
// inert subtrees aria-hidden for the read, then unmarks them) and the focus
// walk (a throwaway start point, focus and scroll moved) run after the shot.
//
// Pure helpers (axeReport, axeLines, focusLines, parseA11yFlag) are exported
// for scripts/check-preview-social.mjs; a11y-report.mjs aggregates the files.

import { execSync } from 'node:child_process'
import { existsSync, readFileSync, statSync } from 'node:fs'
import { dirname, join } from 'node:path'

/** The axe tags that are WCAG A and AA (2.0, 2.1, 2.2): a violation of one fails the run. */
export const WCAG_TAGS = ['wcag2a', 'wcag2aa', 'wcag21a', 'wcag21aa', 'wcag22a', 'wcag22aa']
/** What --axe asks axe to run: the WCAG tags, and best practice (reported as notes). */
export const AXE_TAGS = [...WCAG_TAGS, 'best-practice']
/** Rules that must have run for a shot to count as checked (a theme's colours among them). */
export const AXE_REQUIRED = ['color-contrast']
/** A rule's nodes kept in <shot>.axe.json (the count is always whole). */
export const AXE_NODES_KEPT = 50
/** Tabs in a row that may leave focus where it was (a date field's parts) before it is a trap. */
export const SAME_MAX = 8
/** --focus-walk without a number. */
export const FOCUS_WALK_DEFAULT = 60
export const FOCUS_WALK_MAX = 500

const IMPACT_ORDER = ['critical', 'serious', 'moderate', 'minor']
export const impactRank = (impact) => {
  const i = IMPACT_ORDER.indexOf(impact)
  return i === -1 ? IMPACT_ORDER.length : i
}

// ------------------------------------------------------------------ the flags

/**
 * --axe [notes], --focus-walk [<n>] [notes]: the optional words after the
 * flag. `argv[i]` is the flag; returns { value, next } where `next` is the
 * index of the last word consumed. A target is a path or a shortcut with a
 * colon, so neither a bare number nor `notes` is ever one.
 */
export function parseA11yFlag(argv, i) {
  const flag = argv[i]
  let next = i
  if (flag === '--axe') {
    const notes = argv[next + 1] === 'notes'
    if (notes) next++
    return { value: { notes }, next }
  }
  if (flag === '--focus-walk') {
    let n = FOCUS_WALK_DEFAULT
    if (/^\d+$/.test(String(argv[next + 1] ?? ''))) n = Number(argv[++next])
    if (!Number.isInteger(n) || n < 1 || n > FOCUS_WALK_MAX) throw new Error(`--focus-walk ${n}: want a number of stops from 1 to ${FOCUS_WALK_MAX}`)
    const notes = argv[next + 1] === 'notes'
    if (notes) next++
    return { value: { n, notes }, next }
  }
  throw new Error(`parseA11yFlag: ${flag} is not an accessibility flag`)
}

// ------------------------------------------------------------------- axe-core

/**
 * Find axe.min.js: $AXE_CORE (the file, or a folder holding it or the
 * package), the repo's node_modules, then the global ones. Returns
 * { path, source, version }; throws with the install line when there is none.
 */
export function loadAxe(root) {
  const tried = []
  const fileIn = (p) => {
    if (!p) return null
    try {
      const st = statSync(p)
      if (st.isFile()) return p
      for (const f of ['axe.min.js', 'axe.js', 'node_modules/axe-core/axe.min.js', 'axe-core/axe.min.js']) if (existsSync(join(p, f))) return join(p, f)
    } catch {}
    return null
  }
  const roots = []
  if (process.env.AXE_CORE) roots.push(process.env.AXE_CORE)
  roots.push(join(root, 'node_modules/axe-core'))
  try {
    roots.push(join(execSync('npm root -g', { encoding: 'utf8', stdio: ['ignore', 'pipe', 'ignore'] }).trim(), 'axe-core'))
  } catch {}
  roots.push('/opt/node22/lib/node_modules/axe-core', '/usr/lib/node_modules/axe-core', '/usr/local/lib/node_modules/axe-core')
  for (const r of [...new Set(roots)]) {
    tried.push(r)
    const path = fileIn(r)
    if (!path) continue
    const source = readFileSync(path, 'utf8')
    let version = /axe v(\d+\.\d+\.\d+)/.exec(source.slice(0, 400))?.[1] || null
    if (!version) {
      try {
        version = JSON.parse(readFileSync(join(dirname(path), 'package.json'), 'utf8')).version
      } catch {}
    }
    return { path, source, version: version || 'unknown' }
  }
  throw new Error(
    `--axe needs axe-core and none was found (tried ${tried.join(', ')}). Install it for this checkout without touching package.json: ` +
      "`npm i --no-save --no-package-lock axe-core` (or anywhere, then AXE_CORE=<path to axe.min.js>)",
  )
}

/**
 * Run axe on the page as it stands: evaluated, not added as a <script>, the
 * harness's own overlays left out, the scroll put back. Returns axe's raw
 * results (violations and incomplete with their nodes; passes and
 * inapplicable as rule ids).
 */
export async function runAxe(page, axe) {
  const has = await page.evaluate(() => typeof window.axe?.run === 'function')
  if (!has) await page.evaluate(axe.source)
  return page.evaluate(
    async ({ tags }) => {
      const results = await window.axe.run(
        { exclude: [['[data-preview-overlay]']] },
        { runOnly: { type: 'tag', values: tags }, resultTypes: ['violations', 'incomplete'], restoreScroll: true, iframes: false, elementRef: false },
      )
      const ids = (list) => list.map((r) => r.id)
      return {
        engine: results.testEngine?.version || null,
        url: results.url,
        violations: results.violations,
        incomplete: results.incomplete,
        passes: ids(results.passes),
        inapplicable: ids(results.inapplicable),
      }
    },
    { tags: AXE_TAGS },
  )
}

const isWcag = (tags = []) => tags.some((t) => WCAG_TAGS.includes(t))
// wcag143 -> 1.4.3: the success criteria a rule maps to.
const criteria = (tags = []) =>
  tags
    .map((t) => /^wcag(\d)(\d)(\d+)$/.exec(t))
    .filter(Boolean)
    .map((m) => `${m[1]}.${m[2]}.${m[3]}`)
const shapeRule = (r) => ({
  id: r.id,
  impact: r.impact || null,
  help: r.help,
  helpUrl: r.helpUrl,
  wcag: criteria(r.tags),
  tags: r.tags,
  nodeCount: r.nodes.length,
  nodes: r.nodes.slice(0, AXE_NODES_KEPT).map((n) => ({
    target: n.target,
    impact: n.impact || null,
    html: String(n.html || '').slice(0, 400),
    summary: n.failureSummary || null,
  })),
})
const byImpact = (a, b) => impactRank(a.impact) - impactRank(b.impact) || b.nodeCount - a.nodeCount || a.id.localeCompare(b.id)

/**
 * <shot>.axe.json: `meta` (the shot, its path, screen, size, theme) plus the
 * WCAG A/AA violations, the best-practice findings and what axe could not
 * decide (incomplete: needs review), each with its rule id, impact, help,
 * criteria and nodes (target selectors, the html, axe's summary). `notes`:
 * --axe notes, so violations are reported as notes rather than problems.
 */
export function axeReport(raw, meta, { notes = false, version = null } = {}) {
  const ran = new Set([...raw.passes, ...raw.inapplicable, ...raw.violations.map((v) => v.id), ...raw.incomplete.map((v) => v.id)])
  return {
    tool: `axe-core ${raw.engine || version || 'unknown'}`,
    ...meta,
    url: raw.url,
    mode: notes ? 'notes' : 'problems',
    runOnly: AXE_TAGS,
    missing: AXE_REQUIRED.filter((id) => !ran.has(id)),
    violations: raw.violations.filter((v) => isWcag(v.tags)).map(shapeRule).sort(byImpact),
    bestPractice: raw.violations.filter((v) => !isWcag(v.tags)).map(shapeRule).sort(byImpact),
    incomplete: raw.incomplete.map(shapeRule).sort(byImpact),
    passes: [...raw.passes].sort(),
    inapplicable: [...raw.inapplicable].sort(),
  }
}

const ruleWords = (rules) => rules.map((r) => `${r.id} (${r.impact || 'n/a'}) x${r.nodeCount}`).join(', ')

/**
 * What a shot's axe report adds to the run: { problems, notes } lines (the
 * file named in each). WCAG violations are problems unless --axe notes; best
 * practice and needs-review are notes; a required rule that didn't run is a
 * problem (the shot was not checked).
 */
export function axeLines(report, file) {
  const problems = []
  const notes = []
  const v = report.violations
  if (v.length) (report.mode === 'notes' ? notes : problems).push(`axe: ${v.length} WCAG A/AA rule(s) fail: ${ruleWords(v)} (${file})`)
  if (report.missing?.length) problems.push(`axe: ${report.missing.join(', ')} did not run (${file})`)
  if (report.bestPractice.length) notes.push(`axe best practice: ${ruleWords(report.bestPractice)} (${file})`)
  if (report.incomplete.length) notes.push(`axe needs review: ${ruleWords(report.incomplete)} (${file})`)
  return { problems, notes }
}

// ---------------------------------------------------------------- the tree

/**
 * --aria: the accessibility tree, as Playwright's ariaSnapshot of <body>
 * gives it, less what is inert: an open sheet makes the rest of <body>
 * inert, which the browser's accessibility tree (and so a screen reader)
 * leaves out but ariaSnapshot would still list. Those subtrees are marked
 * aria-hidden for the read and unmarked after; a comment line on top says
 * which were left out. Returns the file's text.
 */
export async function ariaText(page) {
  const inert = await page.evaluate(() => {
    const els = [...document.querySelectorAll('body [inert]')].filter((el) => !el.closest('[aria-hidden="true"]') && !el.parentElement?.closest('[inert]'))
    window.__previewInert = els
    for (const el of els) el.setAttribute('aria-hidden', 'true')
    return els.map((el) => el.tagName.toLowerCase() + (el.id ? `#${el.id}` : ''))
  })
  let text
  try {
    text = await page.locator('body').ariaSnapshot({ timeout: 15_000 })
  } finally {
    await page
      .evaluate(() => {
        for (const el of window.__previewInert || []) el.removeAttribute('aria-hidden')
        delete window.__previewInert
      })
      .catch(() => {})
  }
  const head = inert.length ? `# left out, as the accessibility tree leaves it out: ${inert.length} inert subtree(s) (${inert.join(', ')})\n` : ''
  return `${head}${text}${text.endsWith('\n') ? '' : '\n'}`
}

// ---------------------------------------------------------- the focus walk

/**
 * --focus-walk <n>: from the top of the page (a throwaway start point before
 * everything else in <body>), press Tab up to `limit` times. At each stop:
 * the element's role and accessible name (the browser's accessibility tree,
 * through CDP), tag, a selector and the html, its box after the browser
 * scrolled to it and whether that is inside the viewport, whether a visible
 * focus indicator is drawn, and whether a fixed or sticky element covers it.
 *
 * The indicator is found by comparing computed styles with the page before
 * the walk began (nothing focused; the pointer moved off the page): the
 * outline, box-shadow and border of the element, of its ::before and
 * ::after, of its ancestors (five up) and their children (the
 * :has(:focus-visible) pattern: a label rings its hidden radio, a select's
 * face rings for its native control) and of what it holds. An outline,
 * shadow or border that changed on something visible is a ring; a change of
 * background, colour or underline alone is a weak mark (a note: spec 3.5
 * asks for the ring). Stops early when focus comes back to the first stop,
 * revisits a stop, or leaves the document.
 *
 * `limit` counts stops: a date or time field takes a Tab per part, and those
 * presses are one stop; SAME_MAX presses in a row that leave focus where it
 * was are a keyboard trap.
 *
 * Returns { limit, ended, stops, problems, notes }: problems are a stop with
 * no visible indicator, one whose centre a fixed or sticky element covers,
 * one still off-screen after scrolling, and a keyboard trap.
 */
export async function focusWalk(page, limit = FOCUS_WALK_DEFAULT) {
  // Nothing under the pointer: a hover state that moves as the page scrolls
  // would read as a change.
  await page.mouse.move(-50, -50).catch(() => {})
  await page.evaluate(installWalker)
  let cdp = null
  try {
    cdp = await page.context().newCDPSession(page)
  } catch {}
  const stops = []
  let ended = `the limit (${limit} stops)`
  // Presses that left focus on the stop it was on: a date or time field
  // takes a Tab per part; more than SAME_MAX in a row is a trap.
  let same = 0
  try {
    for (let i = 0; i < limit; ) {
      await page.keyboard.press('Tab')
      // Two frames for the scroll into view to land, then the stop; then a
      // baseline for anything drawn since (one round trip).
      const stop = await page.evaluate(async (i) => {
        await new Promise((r) => requestAnimationFrame(() => requestAnimationFrame(r)))
        const s = window.__previewA11y.stop(i)
        if (!s.end && !s.same) window.__previewA11y.refresh()
        return s
      }, i)
      if (stop.end) {
        ended = stop.end
        break
      }
      if (stop.same) {
        if (++same < SAME_MAX) continue
        const at = stops.at(-1)
        at?.problems.push(`Tab does not leave it (${SAME_MAX} presses): a keyboard trap`)
        ended = `focus stayed on ${stop.same}`
        break
      }
      same = 0
      i++
      if (cdp) Object.assign(stop, await axNode(cdp))
      if (stop.axIgnored) stop.notes.push('focusable but left out of the accessibility tree (a screen reader is not told where focus is)')
      stops.push(stop)
    }
  } catch (e) {
    // The page went away under the walk (a stop that navigates on focus).
    ended = `the walk broke off: ${String(e?.message || e).split('\n')[0]}`
  } finally {
    await cdp?.detach().catch(() => {})
    await page.evaluate(() => window.__previewA11y?.done()).catch(() => {})
  }
  const problems = []
  const notes = []
  for (const s of stops) {
    for (const p of s.problems) problems.push({ stop: s.i, what: p })
    for (const n of s.notes) notes.push({ stop: s.i, what: n })
  }
  if (!stops.length) notes.push({ stop: null, what: `no Tab stop (${ended})` })
  if (ended.startsWith('the walk broke off')) notes.push({ stop: null, what: ended })
  return { limit, ended, stops, problems, notes }
}

// The focused element's role and name as the accessibility tree has them.
async function axNode(cdp) {
  let objectId = null
  try {
    const { result } = await cdp.send('Runtime.evaluate', {
      expression: '(() => { let el = document.activeElement; while (el && el.shadowRoot && el.shadowRoot.activeElement) el = el.shadowRoot.activeElement; return el })()',
    })
    objectId = result?.objectId
    if (!objectId) return {}
    const { nodes } = await cdp.send('Accessibility.getPartialAXTree', { objectId, fetchRelatives: false })
    const node = nodes?.[0]
    if (!node) return {}
    if (node.ignored) return { role: null, name: null, axIgnored: true }
    return { role: node.role?.value ?? null, name: node.name?.value ?? '' }
  } catch {
    return {}
  } finally {
    if (objectId) await cdp.send('Runtime.releaseObject', { objectId }).catch(() => {})
  }
}

/**
 * What a shot's focus walk adds to the run: { problems, notes } lines, one
 * per kind, naming the stops. `notes`: --focus-walk … notes.
 */
export function focusLines(report, file, { notes: asNotes = false } = {}) {
  const problems = []
  const notes = []
  const at = (i) => {
    const s = report.stops.find((x) => x.i === i)
    return s ? `${i + 1} ${s.role || s.tag}${s.name ? ` "${String(s.name).slice(0, 40)}"` : ''}` : 'the walk'
  }
  const group = (list) => {
    const kinds = new Map()
    for (const p of list) {
      const kind = p.what.replace(/ \(.*$/, '')
      if (!kinds.has(kind)) kinds.set(kind, [])
      kinds.get(kind).push(p.stop)
    }
    return [...kinds].map(([kind, idx]) => `${kind}: ${idx.slice(0, 6).map(at).join(', ')}${idx.length > 6 ? ` and ${idx.length - 6} more` : ''}`)
  }
  const said = group(report.problems)
  if (said.length) (asNotes ? notes : problems).push(`focus walk (${report.stops.length} stops, ended at ${report.ended}): ${said.join('; ')} (${file})`)
  const quiet = group(report.notes)
  if (quiet.length) notes.push(`focus walk: ${quiet.join('; ')} (${file})`)
  return { problems, notes }
}

// Installed in the page (self-contained: no closure over Node). Snapshots
// every element's ring-relevant styles before the walk, then answers stop(i).
function installWalker() {
  window.__previewA11y?.done()
  const PROPS = [
    'outlineStyle',
    'outlineWidth',
    'outlineColor',
    'outlineOffset',
    'boxShadow',
    'borderTopStyle',
    'borderTopWidth',
    'borderTopColor',
    'borderRightStyle',
    'borderRightWidth',
    'borderRightColor',
    'borderBottomStyle',
    'borderBottomWidth',
    'borderBottomColor',
    'borderLeftStyle',
    'borderLeftWidth',
    'borderLeftColor',
    'backgroundColor',
    'backgroundImage',
    'color',
    'textDecorationLine',
    'opacity',
  ]
  const OUTLINE = PROPS.slice(0, 4)
  const BORDER = PROPS.slice(5, 17)
  const copy = (s) => {
    const o = {}
    for (const p of PROPS) o[p] = s[p]
    return o
  }
  const pseudo = (el, p) => {
    const s = getComputedStyle(el, p)
    return s.content === 'none' || s.content === 'normal' ? null : { ...copy(s), content: s.content }
  }
  const snap = (el) => ({ self: copy(getComputedStyle(el)), before: pseudo(el, '::before'), after: pseudo(el, '::after') })
  const alpha = (c) => {
    if (!c || c === 'transparent') return 0
    const slash = /\/\s*([\d.]+)(%?)\s*\)$/.exec(c)
    if (slash) return Number(slash[1]) / (slash[2] ? 100 : 1)
    const rgba = /^rgba\([^,]+,[^,]+,[^,]+,\s*([\d.]+)\)$/.exec(c)
    return rgba ? Number(rgba[1]) : 1
  }
  const outlineOn = (s) => s.outlineStyle !== 'none' && (s.outlineStyle === 'auto' || parseFloat(s.outlineWidth) > 0) && alpha(s.outlineColor) > 0
  const shadowOn = (s) => !!s.boxShadow && s.boxShadow !== 'none'
  const borderOn = (s) => ['Top', 'Right', 'Bottom', 'Left'].some((side) => s[`border${side}Style`] !== 'none' && parseFloat(s[`border${side}Width`]) > 0 && alpha(s[`border${side}Color`]) > 0)
  const outlineWords = (s) => `outline ${s.outlineWidth} ${s.outlineStyle} ${s.outlineColor}${parseFloat(s.outlineOffset) ? ` offset ${s.outlineOffset}` : ''}`
  const borderWords = (s) => {
    const side = ['Top', 'Right', 'Bottom', 'Left'].find((x) => parseFloat(s[`border${x}Width`]) > 0 && s[`border${x}Style`] !== 'none') || 'Top'
    return `border ${s[`border${side}Width`]} ${s[`border${side}Style`]} ${s[`border${side}Color`]}`
  }
  // What changed between `base` and `cur` (one element's self or one pseudo).
  const diff = (cur, base) => {
    const out = []
    if (!cur) return out
    if (!base) {
      // A pseudo-element that wasn't there: a mark drawn for focus.
      const drawn = outlineOn(cur) || shadowOn(cur) || borderOn(cur) || alpha(cur.backgroundColor) > 0 || (cur.content && cur.content !== '""' && cur.content !== "''")
      if (drawn) out.push({ strong: true, words: outlineOn(cur) ? outlineWords(cur) : shadowOn(cur) ? `box-shadow ${cur.boxShadow}` : borderOn(cur) ? borderWords(cur) : 'appears' })
      return out
    }
    if (outlineOn(cur) && OUTLINE.some((p) => cur[p] !== base[p])) out.push({ strong: true, words: outlineWords(cur) })
    if (shadowOn(cur) && cur.boxShadow !== base.boxShadow) out.push({ strong: true, words: `box-shadow ${cur.boxShadow}` })
    if (borderOn(cur) && BORDER.some((p) => cur[p] !== base[p])) out.push({ strong: true, words: borderWords(cur) })
    if (cur.backgroundColor !== base.backgroundColor || cur.backgroundImage !== base.backgroundImage) out.push({ strong: false, words: `background ${cur.backgroundColor}` })
    if (cur.color !== base.color) out.push({ strong: false, words: `colour ${cur.color}` })
    if (cur.textDecorationLine !== base.textDecorationLine) out.push({ strong: false, words: `text-decoration ${cur.textDecorationLine}` })
    if (cur.opacity !== base.opacity) out.push({ strong: false, words: `opacity ${cur.opacity}` })
    return out
  }
  // Drawn where a person can see it: not hidden, not transparent, not the
  // 1px .sr box, not clipped away.
  const visible = (n) => {
    if (n.checkVisibility && !n.checkVisibility({ checkOpacity: true, checkVisibilityCSS: true })) return false
    const s = getComputedStyle(n)
    const b = n.getBoundingClientRect()
    if (b.width <= 2 || b.height <= 2) return false
    if (/rect\(0(px)?,? 0(px)?,? 0(px)?,? 0(px)?\)/.test(s.clip || '')) return false
    if (/inset\(50%\)/.test(s.clipPath || '')) return false
    return true
  }
  const describe = (n) => {
    if (!n || n.nodeType !== 1) return String(n)
    let d = n.tagName.toLowerCase()
    if (n.id) d += `#${n.id}`
    const cls = typeof n.className === 'string' ? n.className.trim().split(/\s+/).filter(Boolean).slice(0, 2) : []
    if (cls.length) d += `.${cls.join('.')}`
    for (const a of ['role', 'data-screen', 'data-shell', 'aria-label', 'name', 'type', 'href']) {
      const v = n.getAttribute(a)
      if (v != null && !(a === 'type' && n.tagName !== 'INPUT')) {
        d += `[${a}="${v.slice(0, 40)}"]`
        break
      }
    }
    return d
  }
  const path = (n) => {
    const parts = []
    for (let a = n, k = 0; a && a.nodeType === 1 && a !== document.body && k < 3; a = a.parentElement, k++) parts.unshift(describe(a))
    return parts.join(' > ')
  }
  const snippet = (n) => String(n.outerHTML || '').replace(/\s+/g, ' ').slice(0, 240)
  const activeOf = () => {
    let el = document.activeElement
    while (el && el.shadowRoot && el.shadowRoot.activeElement) el = el.shadowRoot.activeElement
    return el
  }
  // What could draw a ring for `el`: itself, what it holds, its ancestors
  // five up and their children.
  const neighbourhood = (el) => {
    const out = []
    const seen = new Set()
    const add = (n, rel) => {
      if (!n || n.nodeType !== 1 || seen.has(n)) return
      seen.add(n)
      out.push({ n, rel })
    }
    add(el, 'self')
    let k = 0
    for (const d of el.querySelectorAll('*')) {
      if (++k > 40) break
      add(d, 'inside')
    }
    let a = el.parentElement
    for (let up = 1; a && up <= 5 && a !== document.body && a !== document.documentElement; up++, a = a.parentElement) {
      add(a, `ancestor ${up}`)
      for (const c of a.children) add(c, `in ancestor ${up}`)
    }
    return out
  }
  const base = new WeakMap()
  const skip = (n) => n.closest('svg') && n.tagName.toLowerCase() !== 'svg'
  const baseline = (except = null) => {
    for (const n of document.querySelectorAll('body *')) {
      if (base.has(n) || skip(n) || except?.has(n)) continue
      base.set(n, snap(n))
    }
  }

  // No transitions while the walk reads rings: a field a step left focused
  // would still be fading its ring out when the baseline is taken, and read
  // as having none of its own.
  const still = document.createElement('style')
  still.setAttribute('data-preview-a11y-still', '')
  still.textContent = '*, *::before, *::after { transition: none !important; animation-duration: 0s !important; }'
  document.head.append(still)

  // The top of the page: a throwaway start point before everything else.
  window.scrollTo(0, 0)
  document.activeElement?.blur?.()
  const start = document.createElement('span')
  start.tabIndex = -1
  start.setAttribute('data-preview-a11y-start', '')
  start.setAttribute('aria-hidden', 'true')
  start.style.cssText = 'position:absolute;top:0;left:0;width:1px;height:1px;overflow:hidden;'
  document.body.prepend(start)
  start.focus({ preventScroll: true })
  baseline()

  let first = null
  let last = null
  const visited = new Set()
  window.__previewA11y = {
    done() {
      start.remove()
      still.remove()
    },
    stop(i) {
      // A ring that transitions in is read as it ends, not a frame in.
      for (const a of document.getAnimations?.() || []) {
        if (typeof CSSTransition !== 'undefined' && a instanceof CSSTransition) {
          try {
            a.finish()
          } catch {}
        }
      }
      const el = activeOf()
      if (start.isConnected && el !== start) start.remove()
      if (!el || el === document.body || el === document.documentElement) return { end: 'focus left the document' }
      if (el === start) return { end: 'Tab moved nothing' }
      // Still on the last stop: Tab moved inside it (a date or time field's
      // parts), or it keeps focus (a trap); the walk decides which.
      if (el === last) return { same: describe(el) }
      if (first && el === first) return { end: 'back at the first stop' }
      if (visited.has(el)) return { end: `a stop came round again (${describe(el)})` }
      if (!first) first = el
      last = el
      visited.add(el)

      const hood = neighbourhood(el)
      const problems = []
      const notes = []
      // The ring: the strongest change on something visible, nearest first.
      const pieces = []
      let unknown = false
      for (const { n, rel } of hood) {
        const was = base.get(n)
        const now = snap(n)
        if (!was) {
          if (n !== el) continue
          unknown = true
          // No baseline (drawn after the walk began): what it draws now.
          if (visible(n) && (outlineOn(now.self) || shadowOn(now.self))) pieces.push({ n, rel, on: 'self', strong: true, words: outlineOn(now.self) ? outlineWords(now.self) : `box-shadow ${now.self.boxShadow}`, absolute: true })
          for (const p of ['before', 'after']) if (now[p] && visible(n) && (outlineOn(now[p]) || shadowOn(now[p]))) pieces.push({ n, rel, on: `::${p}`, strong: true, words: outlineOn(now[p]) ? outlineWords(now[p]) : `box-shadow ${now[p].boxShadow}`, absolute: true })
          continue
        }
        if (!visible(n)) continue
        for (const d of diff(now.self, was.self)) pieces.push({ n, rel, on: 'self', ...d })
        for (const p of ['before', 'after']) for (const d of diff(now[p], was[p])) pieces.push({ n, rel, on: `::${p}`, ...d })
      }
      const strong = pieces.filter((p) => p.strong)
      const best = strong[0] || pieces[0] || null
      const ring = {
        drawn: strong.length ? 'yes' : pieces.length ? 'weak' : 'no',
        on: best ? `${best.rel === 'self' ? 'the element' : best.rel}${best.on !== 'self' ? ` ${best.on}` : ''}: ${describe(best.n)}` : null,
        how: (strong.length ? strong : pieces).slice(0, 3).map((p) => `${p.rel === 'self' ? '' : `${p.rel} `}${p.on !== 'self' ? `${p.on} ` : ''}${p.words}`),
        noBaseline: unknown || undefined,
      }
      if (ring.drawn === 'no') problems.push(unknown ? 'no visible focus indicator (no baseline: drawn after the walk began)' : 'no visible focus indicator')
      else if (ring.drawn === 'weak') notes.push(`marked only by ${pieces.map((p) => p.words.split(' ')[0]).filter((w, k, all) => all.indexOf(w) === k).join(', ')} (spec 3.5 asks for the ring)`)

      // The box to judge: the element's, or the ring's when the element is
      // the 1px hidden input a label rings.
      const own = el.getBoundingClientRect()
      const ringEl = best?.n || null
      const target = (own.width <= 2 || own.height <= 2) && ringEl && ringEl !== el ? ringEl : el
      const b = target.getBoundingClientRect()
      const vw = window.innerWidth
      const vh = window.innerHeight
      const inside = b.left >= -0.5 && b.top >= -0.5 && b.right <= vw + 0.5 && b.bottom <= vh + 0.5
      const meets = b.right > 0 && b.bottom > 0 && b.left < vw && b.top < vh
      const viewport = inside ? 'in' : meets ? 'partly' : 'out'
      if (viewport === 'out') problems.push('off-screen after scrolling')

      // Cut by an overflow ancestor (as check-controls asks of the gallery).
      let clipped = null
      if (best?.strong && /^outline/.test(best.words) && best.on === 'self') {
        const s = getComputedStyle(best.n)
        const grow = parseFloat(s.outlineWidth) + parseFloat(s.outlineOffset || 0)
        const r = best.n.getBoundingClientRect()
        const box = { l: r.left - grow, t: r.top - grow, r: r.right + grow, b: r.bottom + grow }
        for (let a = best.n.parentElement; a && a !== document.body && !clipped; a = a.parentElement) {
          const o = getComputedStyle(a)
          if ([o.overflowX, o.overflowY].every((v) => v === 'visible')) continue
          const ab = a.getBoundingClientRect()
          const c = { l: ab.left + a.clientLeft, t: ab.top + a.clientTop }
          c.r = c.l + a.clientWidth
          c.b = c.t + a.clientHeight
          const cut = [box.l < c.l - 0.5 && o.overflowX !== 'visible' ? 'left' : null, box.r > c.r + 0.5 && o.overflowX !== 'visible' ? 'right' : null, box.t < c.t - 0.5 && o.overflowY !== 'visible' ? 'top' : null, box.b > c.b + 0.5 && o.overflowY !== 'visible' ? 'bottom' : null].filter(Boolean)
          if (cut.length) clipped = `${cut.join('+')} by ${describe(a)}`
        }
        if (clipped) notes.push(`the ring is cut off (${clipped})`)
      }

      // Covered: what is drawn at the centre (and near the corners).
      const related = (hit) => {
        if (!hit) return true
        if (hit === el || el.contains(hit) || hit.contains(el)) return true
        if (ringEl && (hit === ringEl || ringEl.contains(hit))) return true
        if (el.labels && [...el.labels].some((l) => l === hit || l.contains(hit) || hit.contains(l))) return true
        return false
      }
      const stuck = (hit) => {
        for (let a = hit; a && a.nodeType === 1; a = a.parentElement) {
          const pos = getComputedStyle(a).position
          if (pos === 'fixed' || pos === 'sticky') return a.contains(el) ? null : { n: a, position: pos }
        }
        return null
      }
      const probe = (x, y) => {
        if (x < 0 || y < 0 || x >= vw || y >= vh) return null
        const hit = document.elementFromPoint(x, y)
        if (related(hit)) return null
        const over = stuck(hit)
        return over ? { by: describe(over.n), position: over.position, hit: describe(hit) } : { by: null, hit: describe(hit) }
      }
      const cx = b.left + b.width / 2
      const cy = b.top + b.height / 2
      const centre = viewport === 'out' ? null : probe(cx, cy)
      let covered = null
      if (centre?.by) {
        covered = { by: centre.by, position: centre.position }
        problems.push(`covered by a ${centre.position} element (${centre.by})`)
      } else if (centre) notes.push(`its centre shows ${centre.hit}, which is neither it nor fixed`)
      // Four points a quarter in from each edge (inside any rounded corner,
      // which hit-testing leaves to what is below).
      if (!covered && viewport !== 'out') {
        const points = [
          [b.left + b.width / 4, cy],
          [b.right - b.width / 4, cy],
          [cx, b.top + b.height / 4],
          [cx, b.bottom - b.height / 4],
        ]
          .map(([x, y]) => probe(x, y))
          .filter((p) => p?.by)
        if (points.length) notes.push(`partly covered: ${points.length} of 4 points under a ${points[0].position} element (${points[0].by})`)
      }

      return {
        i,
        tag: el.tagName.toLowerCase(),
        type: el.tagName === 'INPUT' ? el.type : undefined,
        selector: path(el),
        html: snippet(el),
        box: { x: Math.round(b.left), y: Math.round(b.top), w: Math.round(b.width), h: Math.round(b.height) },
        scroll: { x: Math.round(window.scrollX), y: Math.round(window.scrollY) },
        viewport,
        focusVisible: el.matches(':focus-visible'),
        ring,
        clipped: clipped || undefined,
        covered,
        problems,
        notes,
      }
    },
  }
  // Elements drawn after the walk began get a baseline once they are not
  // the focused one's neighbourhood.
  window.__previewA11y.refresh = () => {
    const el = activeOf()
    baseline(el ? new Set(neighbourhood(el).map((x) => x.n)) : null)
  }
}
