#!/usr/bin/env node
// Drives the controls in the UI gallery (sections 10 to 14 and 20 to 24) with
// a keyboard and a pointer and asserts the behaviour spec 5 and 8 ask for:
// sheets and dialogs trap and restore focus, close on Esc and on the scrim,
// and make the page inert; the menu button pattern; roving radiogroups;
// native radios and toggles; names and descriptions resolve; every target is
// at least 44px (measured by hit-testing, so a pseudo-element that extends a
// link's hit area counts); no focus ring is cut off by an overflow ancestor;
// a data-final answer is not pressed by the double click that opened its sheet;
// a bottom sheet's fill covers the page under a simulated iOS keyboard;
// and the check-in inputs: a digit typed on the amount slider starts the
// value, arrows on a rating never mark an answer that was not logged, and a
// nudge that reaches its limit keeps focus.
//
//   node scripts/design/check-controls.mjs
//   GALLERY_URL=http://localhost:3000/ui-gallery.html node scripts/design/check-controls.mjs
//
// Exits 1 on any failed assertion or console error. Starts its own Vite
// server (with its own dep cache) unless GALLERY_URL is set.
import { createRequire } from 'node:module'
import { execSync } from 'node:child_process'
import { createServer as createNetServer } from 'node:net'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const SECTIONS = ['10-Actions', '11-Choosing', '12-Fields', '13-Lists', '14-Overlays', '20-Data', '21-Tiles', '22-Checkin', '23-Social', '24-Shell']

// Targets under 44px on purpose, with the reason (README, Known gaps). Matched
// against the element's outerHTML.
const SMALL_OK = [
  [/class="[^"]*_name_[^"]*" href="#run"/, "the Ledger's row-name link fills DD1's 37px row pitch: a deliberate exception (owner, 2026-10-20), a pointer-first desktop list"],
]

function loadPlaywright() {
  const roots = [join(ROOT, 'node_modules/')]
  try {
    roots.push(join(execSync('npm root -g', { encoding: 'utf8' }).trim(), '/'))
  } catch {}
  roots.push('/opt/node22/lib/node_modules/', '/usr/lib/node_modules/', '/usr/local/lib/node_modules/')
  for (const root of roots) {
    for (const pkg of ['playwright', 'playwright-core']) {
      try {
        const mod = createRequire(root)(pkg)
        if (mod?.chromium) return mod
      } catch {}
    }
  }
  throw new Error('Could not find playwright.')
}

function freePort() {
  return new Promise((res, rej) => {
    const srv = createNetServer()
    srv.unref()
    srv.on('error', rej)
    srv.listen(0, '127.0.0.1', () => {
      const { port } = srv.address()
      srv.close(() => res(port))
    })
  })
}

let vite = null
let base = process.env.GALLERY_URL
if (!base) {
  const { createServer } = await import('vite')
  const port = await freePort()
  vite = await createServer({
    root: ROOT,
    configFile: join(ROOT, 'vite.config.js'),
    logLevel: 'warn',
    clearScreen: false,
    cacheDir: join(ROOT, 'node_modules/.vite-controls'),
    optimizeDeps: {
      entries: ['ui-gallery.html'],
      include: ['react', 'react/jsx-dev-runtime', 'react-dom', 'react-dom/client'],
    },
    server: { host: '127.0.0.1', port, strictPort: true, hmr: false, open: false },
  })
  await vite.listen()
  base = `http://127.0.0.1:${port}/ui-gallery.html`
}

const { chromium } = loadPlaywright()
const browser = await chromium.launch()
let passed = 0
const failures = []

function check(name, ok, detail = '') {
  if (ok) passed++
  else failures.push(`${name}${detail ? `: ${detail}` : ''}`)
}

async function open(section, { phone = false, theme = 'light', init = null } = {}) {
  const ctx = await browser.newContext(
    phone
      ? { viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, colorScheme: theme }
      : { viewport: { width: 1280, height: 900 }, colorScheme: theme },
  )
  const page = await ctx.newPage()
  if (init) await page.addInitScript(...init)
  const errors = []
  page.on('console', (m) => m.type() === 'error' && errors.push(m.text()))
  page.on('pageerror', (e) => errors.push(e.message))
  await page.goto(`${base}?section=${section}&theme=${theme}`, { waitUntil: 'load', timeout: 120000 })
  await page.waitForFunction(() => document.documentElement.dataset.galleryReady === '1', null, { timeout: 60000 })
  return { ctx, page, errors }
}

const active = (page) =>
  page.evaluate(() => {
    const el = document.activeElement
    return {
      tag: el?.tagName,
      role: el?.getAttribute('role'),
      name: el?.getAttribute('aria-label') || el?.textContent?.trim().slice(0, 60),
      checked: el?.getAttribute('aria-checked'),
      inDialog: !!el?.closest('[role="dialog"]'),
      isPanel: el?.getAttribute('role') === 'dialog',
      testid: el?.getAttribute('data-testid'),
    }
  })

// ------------------------------------------------------------ focus rings

// Tab through the section and, at each stop, find the outline that marks it
// (on the element; or, when the element is invisible or draws none, on an
// ancestor or a sibling of one, the :has(:focus-visible) pattern) and check
// that no ancestor with clipping overflow cuts it. Text fields draw their
// focus as an inset ring (spec 5, Field), so they are not asked for one.
async function focusRings(page) {
  await page.evaluate(() => {
    window.scrollTo(0, 0)
    document.activeElement?.blur?.()
    document.querySelector('[data-section]')?.setAttribute('tabindex', '-1')
    document.querySelector('[data-section]')?.focus()
  })
  const clipped = []
  const missing = []
  for (let i = 0; i < 400; i++) {
    await page.keyboard.press('Tab')
    const r = await page.evaluate(() => {
      const el = document.activeElement
      const root = document.querySelector('[data-section]')
      if (!el || !root || !root.contains(el) || el === root) return { out: true }
      const id = el.outerHTML.slice(0, 140) // to say which: the rows of a list all start alike
      const css = (n) => getComputedStyle(n)
      const visible = (n) => {
        const s = css(n)
        const b = n.getBoundingClientRect()
        return s.opacity !== '0' && s.visibility !== 'hidden' && b.width > 2 && b.height > 2 && !n.classList.contains('sr')
      }
      const ringed = (n) => {
        const s = css(n)
        return s.outlineStyle !== 'none' && parseFloat(s.outlineWidth) > 0 && visible(n)
      }
      // A control that keeps a 44px hit area but draws a smaller visible
      // shape on ::before or ::after rings that shape, so read the pseudo too.
      const pseudoRinged = (n) =>
        visible(n) &&
        ['::before', '::after'].some((p) => {
          const s = getComputedStyle(n, p)
          return s.content !== 'none' && s.outlineStyle !== 'none' && parseFloat(s.outlineWidth) > 0
        })
      let ring = ringed(el) || pseudoRinged(el) ? el : null
      for (let a = el.parentElement, k = 0; !ring && a && k < 5; a = a.parentElement, k++) {
        if (ringed(a)) ring = a
        else for (const c of a.children) if (c !== el && ringed(c)) ring = c
      }
      const textual = el.matches('textarea, input:not([type]), input[type="text"], input[type="search"], input[type="date"], input[type="email"], input[type="number"], input[role="spinbutton"]')
      if (!ring) return { id, missing: !textual }
      const s = css(ring)
      const grow = parseFloat(s.outlineWidth) + parseFloat(s.outlineOffset || 0)
      const b = ring.getBoundingClientRect()
      const box = { l: b.left - grow, t: b.top - grow, r: b.right + grow, b: b.bottom + grow }
      for (let a = ring.parentElement; a && a !== document.body; a = a.parentElement) {
        const o = css(a)
        if ([o.overflowX, o.overflowY].every((v) => v === 'visible')) continue
        const ab = a.getBoundingClientRect()
        const clip = { l: ab.left + a.clientLeft, t: ab.top + a.clientTop }
        clip.r = clip.l + a.clientWidth
        clip.b = clip.t + a.clientHeight
        const cut = [box.l < clip.l - 0.5 && o.overflowX !== 'visible' ? 'left' : null, box.r > clip.r + 0.5 && o.overflowX !== 'visible' ? 'right' : null, box.t < clip.t - 0.5 && o.overflowY !== 'visible' ? 'top' : null, box.b > clip.b + 0.5 && o.overflowY !== 'visible' ? 'bottom' : null].filter(Boolean)
        if (cut.length) return { id, clipped: `${cut.join('+')} by ${a.tagName.toLowerCase()}.${String(a.className).split(' ')[0]}` }
      }
      return { id }
    })
    if (r.out) break
    if (r.clipped) clipped.push(`${r.clipped}: ${r.id}`)
    if (r.missing) missing.push(r.id)
  }
  return { clipped, missing }
}

// ------------------------------------------------------------ static audit

// Names, ids, and 44px targets in every controls section, at both sizes.
async function audit(section, phone) {
  const { ctx, page, errors } = await open(section, { phone })
  const report = await page.evaluate(() => {
    const root = document.querySelector('[data-section]')
    const out = { unnamed: [], danglingIds: [], small: [] }
    const nameOf = (el) => {
      const lb = el.getAttribute('aria-labelledby')
      if (lb) return lb.split(/\s+/).map((id) => document.getElementById(id)?.textContent || '').join(' ').trim()
      if (el.getAttribute('aria-label')) return el.getAttribute('aria-label').trim()
      if (el.labels && el.labels.length) return [...el.labels].map((l) => l.textContent).join(' ').trim()
      if (el.tagName === 'INPUT' || el.tagName === 'TEXTAREA') return (el.getAttribute('title') || '').trim()
      return (el.textContent || '').trim()
    }
    // How far the hit area reaches from the box's centre along one axis: a
    // pseudo-element that extends a link (::before, ::after) answers
    // elementFromPoint as the link, so it counts.
    const hits = (target, x, y) => {
      const at = document.elementFromPoint(x, y)
      return !!at && (at === target || target.contains(at) || (target.htmlFor && at === target.control))
    }
    const reach = (target, cx, cy, dx, dy) => {
      let n = 0
      for (let i = 1; i <= 60; i++) {
        if (!hits(target, cx + dx * i, cy + dy * i)) break
        n = i
      }
      return n
    }
    const interactive = root.querySelectorAll('button, a[href], input, textarea, select, [role="radio"], [role="menuitem"]')
    for (const el of interactive) {
      if (el.closest('[aria-hidden="true"]')) continue
      if (!nameOf(el)) out.unnamed.push(el.outerHTML.slice(0, 120))
      // The target is the element, or the label that wraps a native input.
      const box = (el.matches('input[type="radio"], input[type="checkbox"]') && el.closest('label')) || el
      let r = box.getBoundingClientRect()
      if (r.width === 0 && r.height === 0) continue
      if (r.width >= 43.5 && r.height >= 43.5) continue
      box.scrollIntoView({ block: 'center', inline: 'center' })
      r = box.getBoundingClientRect()
      const cx = r.left + r.width / 2
      const cy = r.top + r.height / 2
      if (!hits(box, cx, cy)) continue // covered (a picture, a closed state): not a target here
      const w = r.width >= 43.5 ? r.width : reach(box, cx, cy, -1, 0) + reach(box, cx, cy, 1, 0) + 1
      const h = r.height >= 43.5 ? r.height : reach(box, cx, cy, 0, -1) + reach(box, cx, cy, 0, 1) + 1
      if (w < 43.5 || h < 43.5) out.small.push(`${Math.round(w)}x${Math.round(h)} ${el.outerHTML.slice(0, 160)}`)
    }
    for (const el of root.querySelectorAll('[aria-labelledby], [aria-describedby], [aria-controls], label[for]')) {
      for (const attr of ['aria-labelledby', 'aria-describedby', 'aria-controls', 'for']) {
        const v = el.getAttribute(attr)
        if (!v) continue
        for (const id of v.split(/\s+/)) if (!document.getElementById(id)) out.danglingIds.push(`${attr}=${id}`)
      }
    }
    return out
  })
  const tag = `${section} ${phone ? 'phone' : 'desktop'}`
  const small = report.small.filter((s) => !SMALL_OK.some(([re]) => re.test(s)))
  check(`${tag}: every control has a name`, report.unnamed.length === 0, report.unnamed.join(' | '))
  check(`${tag}: every aria id reference resolves`, report.danglingIds.length === 0, report.danglingIds.join(', '))
  check(`${tag}: every target is at least 44px`, small.length === 0, small.join(' | '))
  const rings = await focusRings(page)
  check(`${tag}: no focus ring is cut off by an overflow ancestor`, rings.clipped.length === 0, rings.clipped.join(' | '))
  check(`${tag}: every Tab stop draws a focus ring`, rings.missing.length === 0, rings.missing.join(' | '))
  check(`${tag}: no console errors`, errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ overlays

async function overlays(phone) {
  const tag = phone ? 'phone' : 'desktop'
  const { ctx, page, errors } = await open('14-Overlays', { phone })
  const dialog = page.locator('[role="dialog"][aria-modal="true"]')

  // Sheet: open from the keyboard.
  await page.locator('[data-testid="open-sheet"]').focus()
  await page.keyboard.press('Enter')
  await dialog.waitFor({ state: 'visible' })
  let a = await active(page)
  check(`${tag} sheet: focus moves into the dialog on open`, a.inDialog, JSON.stringify(a))
  check(`${tag} sheet: is labelled by its title`, (await dialog.getAttribute('aria-labelledby')) !== null)
  const label = await page.evaluate(() => {
    const d = document.querySelector('[role="dialog"][aria-modal="true"]')
    return document.getElementById(d.getAttribute('aria-labelledby'))?.textContent
  })
  check(`${tag} sheet: its name is "Log a run"`, label === 'Log a run', label)
  const inert = await page.evaluate(() => ({
    root: document.getElementById('root').inert,
    overflow: document.documentElement.style.overflow,
  }))
  check(`${tag} sheet: the page behind is inert`, inert.root === true)
  check(`${tag} sheet: the page behind does not scroll`, inert.overflow === 'hidden', inert.overflow)

  let escaped = false
  for (let i = 0; i < 16; i++) {
    await page.keyboard.press('Tab')
    a = await active(page)
    if (!a.inDialog) escaped = true
  }
  check(`${tag} sheet: Tab stays inside`, !escaped)
  for (let i = 0; i < 16; i++) {
    await page.keyboard.press('Shift+Tab')
    a = await active(page)
    if (!a.inDialog) escaped = true
  }
  check(`${tag} sheet: Shift+Tab stays inside`, !escaped)

  // The day picker inside is a group of native radios: one name, three
  // radios, Today chosen, and the arrows choose.
  const day = dialog.getByRole('group', { name: 'Day' })
  const days = await day.locator('input[type="radio"]').evaluateAll((els) => ({ n: els.length, names: new Set(els.map((e) => e.name)).size }))
  check(`${tag} sheet: the day chips are three native radios in one group`, days.n === 3 && days.names === 1, JSON.stringify(days))
  await day.getByRole('radio', { name: 'Today' }).focus()
  await page.keyboard.press('ArrowRight')
  check(`${tag} sheet: arrows choose the next day`, await day.getByRole('radio', { name: 'Yesterday' }).isChecked())
  await page.keyboard.press('ArrowRight')
  check(`${tag} sheet: Pick a day opens a date field`, (await dialog.locator('input[type="date"]').count()) === 1)

  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'detached' })
  a = await active(page)
  check(`${tag} sheet: Esc closes it and focus goes back to the opener`, a.testid === 'open-sheet', JSON.stringify(a))
  const after = await page.evaluate(() => ({ root: document.getElementById('root').inert, overflow: document.documentElement.style.overflow }))
  check(`${tag} sheet: the page is live again after close`, after.root === false && after.overflow === '', JSON.stringify(after))

  // Scrim press closes.
  await page.locator('[data-testid="open-sheet"]').click()
  await dialog.waitFor({ state: 'visible' })
  await page.mouse.click(10, 10)
  await dialog.waitFor({ state: 'detached' })
  check(`${tag} sheet: a press on the scrim closes it`, true)

  // The close button closes and restores.
  await page.locator('[data-testid="open-sheet"]').click()
  await dialog.waitFor({ state: 'visible' })
  await dialog.getByRole('button', { name: 'Close' }).click()
  await dialog.waitFor({ state: 'detached' })
  a = await active(page)
  check(`${tag} sheet: the close button closes it and restores focus`, a.testid === 'open-sheet', JSON.stringify(a))

  // Dialog: initial focus on Cancel.
  await page.locator('[data-testid="open-dialog"]').focus()
  await page.keyboard.press('Enter')
  await dialog.waitFor({ state: 'visible' })
  a = await active(page)
  check(`${tag} dialog: initialFocus lands on Cancel`, a.name === 'Cancel', JSON.stringify(a))
  const box = await dialog.boundingBox()
  const vw = phone ? 390 : 1280
  check(`${tag} dialog: no wider than 520px`, box.width <= 520.5, String(box.width))
  check(`${tag} dialog: centred`, Math.abs(box.x + box.width / 2 - vw / 2) < 2, JSON.stringify(box))
  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'detached' })
  a = await active(page)
  check(`${tag} dialog: Esc restores focus to the opener`, a.testid === 'open-dialog', JSON.stringify(a))

  // ResponsiveSheet: a sheet on a phone, a dialog on desktop.
  await page.locator('[data-testid="open-responsive"]').click()
  await dialog.waitFor({ state: 'visible' })
  // Measured once it has risen (--dur-rise), not mid-way.
  await dialog.evaluate((el) => Promise.all(el.getAnimations().map((x) => x.finished)))
  const rb = await dialog.boundingBox()
  const vh = phone ? 844 : 900
  if (phone) check('phone responsive: sits on the bottom edge', Math.abs(rb.y + rb.height - vh) < 2, JSON.stringify(rb))
  else check('desktop responsive: centred, not on the bottom edge', Math.abs(rb.y + rb.height / 2 - vh / 2) < 2, JSON.stringify(rb))
  // A native radio group inside: arrows choose.
  await dialog.locator('input[type="radio"]').first().focus()
  await page.keyboard.press('ArrowDown')
  const second = await dialog.locator('input[type="radio"]').nth(1).isChecked()
  check(`${tag} responsive: native radios move with the arrows`, second)
  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'detached' })

  // A data-final answer: the end of the double click that opened the sheet is
  // not one. In the page, so a slow machine can't stretch the double click.
  const said = page.locator('[data-testid="delete-said"]')
  const pressed = (presses) =>
    page.evaluate(async (presses) => {
      const wait = (ms) => new Promise((r) => setTimeout(r, ms))
      const button = (name) => [...document.querySelectorAll('[role="dialog"][aria-modal="true"] button')].find((b) => b.textContent.trim() === name)
      document.querySelector('[data-testid="open-delete"]').click()
      while (!button('Delete')) await wait(5)
      for (const [name, after, detail, late] of presses) {
        await wait(after)
        const press = new MouseEvent('click', { bubbles: true, cancelable: true, detail })
        if (late) await wait(late)
        button(name)?.dispatchEvent(press)
      }
      await wait(50)
    }, presses)
  await pressed([['Delete', 60, 2]])
  check(`${tag} data-final: the second half of a double click doesn't answer`, (await said.textContent()) === 'Nothing deleted yet.' && (await dialog.count()) === 1, await said.textContent())
  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'detached' })
  await pressed([['Cancel', 60, 2]])
  await dialog.waitFor({ state: 'detached', timeout: 5000 }).catch(() => {})
  check(`${tag} data-final: Cancel answers at once`, (await dialog.count()) === 0)
  await pressed([['Delete', 60, 2, 700]])
  check(`${tag} data-final: opened again, on a busy page that heard it 0.7 s late, nor does it`, (await said.textContent()) === 'Nothing deleted yet.' && (await dialog.count()) === 1, await said.textContent())
  await page.keyboard.press('Escape')
  await dialog.waitFor({ state: 'detached' })
  await pressed([['Delete', 700, 1]])
  await dialog.waitFor({ state: 'detached', timeout: 5000 }).catch(() => {})
  check(`${tag} data-final: a press after 0.6 s answers`, (await said.textContent()) === 'Deleted.', await said.textContent())
  await page.reload({ waitUntil: 'load' })
  await page.waitForFunction(() => document.documentElement.dataset.galleryReady === '1', null, { timeout: 60000 })
  await pressed([['Delete', 60, 0]])
  await dialog.waitFor({ state: 'detached', timeout: 5000 }).catch(() => {})
  check(`${tag} data-final: a key's press answers at once`, (await said.textContent()) === 'Deleted.', await said.textContent())

  // Menu button.
  const trigger = page.getByRole('button', { name: 'More: block or report' })
  await trigger.focus()
  await page.keyboard.press('Enter')
  check(`${tag} menu: aria-expanded after Enter`, (await trigger.getAttribute('aria-expanded')) === 'true')
  a = await active(page)
  check(`${tag} menu: opens on the first item`, a.role === 'menuitem' && a.name === 'Report', JSON.stringify(a))
  await page.keyboard.press('ArrowDown')
  check(`${tag} menu: ArrowDown moves`, (await active(page)).name === 'Block')
  await page.keyboard.press('ArrowDown')
  check(`${tag} menu: skips a disabled item`, (await active(page)).name === 'Leave group')
  await page.keyboard.press('ArrowDown')
  check(`${tag} menu: wraps round`, (await active(page)).name === 'Report')
  await page.keyboard.press('End')
  check(`${tag} menu: End`, (await active(page)).name === 'Leave group')
  await page.keyboard.press('Home')
  check(`${tag} menu: Home`, (await active(page)).name === 'Report')
  await page.keyboard.press('b')
  check(`${tag} menu: a letter jumps`, (await active(page)).name === 'Block')
  await page.keyboard.press('Escape')
  a = await active(page)
  check(`${tag} menu: Esc closes and returns to the trigger`, a.name === 'More: block or report' && (await trigger.getAttribute('aria-expanded')) === 'false', JSON.stringify(a))
  await page.keyboard.press('ArrowUp')
  check(`${tag} menu: ArrowUp opens on the last item`, (await active(page)).name === 'Leave group')
  await page.keyboard.press('Enter')
  const chose = await page.locator('[data-testid="menu-said"]').textContent()
  a = await active(page)
  check(`${tag} menu: choosing calls onSelect and returns focus`, chose === 'Chose Leave group.' && a.name === 'More: block or report', `${chose} ${JSON.stringify(a)}`)
  await trigger.click()
  await page.mouse.click(5, 5)
  check(`${tag} menu: a press outside closes it`, (await trigger.getAttribute('aria-expanded')) === 'false')

  // Toasts sit in a live region.
  const region = await page.locator('[role="status"][aria-live="polite"][aria-label="Messages"]').count()
  check(`${tag} toasts: a polite live region holds them`, region >= 1)

  check(`${tag} overlays: no console errors`, errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ under the keyboard

// A bottom sheet's fill under the iOS keyboard (ui/useKeyboardFill.js). No
// Chromium has that keyboard, so this is its geometry, simulated: the
// visual viewport is faked a keyboard short, the sheet's fixed layer is
// pushed up by the keyboard's height and clipped at its own edges (as WebKit
// clips it from iOS 26), and the rules iOS alone reads, inside @supports
// (-webkit-touch-callout: none), are copied out of it. What it shows is that
// the fill, page content, sits where the layer ends and covers what is
// below; what iOS paints there is for an iPhone to say.
const KEYBOARD = 340

function fakeKeyboard({ ios }) {
  const real = window.visualViewport
  const events = new EventTarget()
  window.__keyboard = 0
  const fake = {
    get height() { return real.height - window.__keyboard },
    get width() { return real.width },
    get scale() { return 1 },
    get offsetTop() { return window.__keyboard },
    get offsetLeft() { return 0 },
    addEventListener: (...a) => events.addEventListener(...a),
    removeEventListener: (...a) => events.removeEventListener(...a),
    dispatchEvent: (e) => events.dispatchEvent(e),
  }
  Object.defineProperty(window, 'visualViewport', { configurable: true, get: () => fake })
  if (!ios) return
  const supports = CSS.supports.bind(CSS)
  CSS.supports = (...a) => (String(a[0]).includes('-webkit-touch-callout') ? true : supports(...a))
}

async function keyboardFill({ phone = true, ios = true } = {}) {
  const tag = `${ios ? 'iOS' : 'not iOS'}${phone ? '' : ' desktop'} keyboard`
  const { ctx, page, errors } = await open('14-Overlays', { phone, init: [fakeKeyboard, { ios }] })
  const height = phone ? 844 : 900
  const rules = await page.evaluate(() => {
    const out = []
    const walk = (list) => {
      for (const rule of list) {
        if (rule instanceof CSSSupportsRule && rule.conditionText.includes('-webkit-touch-callout')) out.push(...[...rule.cssRules].map((r) => r.cssText))
        else if (rule.cssRules && !(rule instanceof CSSStyleRule)) walk(rule.cssRules)
      }
    }
    for (const sheet of document.styleSheets) walk(sheet.cssRules)
    const style = document.createElement('style')
    style.textContent = out.join('\n')
    document.head.appendChild(style)
    return out.length
  })
  check(`${tag}: the sheet has rules for iOS alone`, rules >= 3, `${rules}`)

  // up: the keyboard's height, 0 for down. The layer moves as iOS moves it.
  const keyboard = (up) =>
    page.evaluate((h) => {
      let style = document.getElementById('fake-keyboard')
      if (!style) {
        style = document.head.appendChild(document.createElement('style'))
        style.id = 'fake-keyboard'
      }
      style.textContent = h ? `[data-overlay] > [class*="layer"] { top: -${h}px !important; bottom: ${h}px !important; overflow: clip !important; }` : ''
      window.__keyboard = h
      window.visualViewport.dispatchEvent(new Event('resize'))
    }, up)
  const read = () =>
    page.evaluate(() => {
      const host = [...document.querySelectorAll('[data-overlay]')].pop()
      const box = (el) => el.getBoundingClientRect()
      const fill = host?.querySelector('[class*="fill"]')
      if (!fill) return { fill: false, overlays: document.querySelectorAll('[data-overlay]').length, page: document.documentElement.scrollHeight }
      const surface = getComputedStyle(fill, '::before')
      return {
        fill: true,
        on: fill.hasAttribute('data-on'),
        drawn: getComputedStyle(fill).display !== 'none',
        top: Math.round(box(fill).top),
        bottom: Math.round(box(fill).bottom),
        layer: Math.round(box(host.querySelector('[class*="layer"]')).bottom),
        panel: [Math.round(box(host.querySelector('[role="dialog"]')).left), Math.round(box(host.querySelector('[role="dialog"]')).width)],
        surface: [parseFloat(surface.left), parseFloat(surface.width), parseFloat(surface.top)],
        fading: getComputedStyle(fill).animationName !== 'none',
        page: document.documentElement.scrollHeight,
      }
    })
  const settle = () => page.waitForTimeout(150)

  const opener = phone ? page.locator('[data-testid="open-sheet"]') : page.getByRole('button', { name: 'Join', exact: true }).last()
  await opener.scrollIntoViewIfNeeded()
  const pageBefore = await page.evaluate(() => document.documentElement.scrollHeight)
  await opener.click()
  await page.waitForTimeout(900)
  let g = await read()
  check(`${tag}: a sheet has a fill, off while no field has focus`, g.fill && !g.on && !g.drawn && g.page === pageBefore, JSON.stringify(g))

  const field = page.locator('[data-overlay] input[type="text"], [data-overlay] textarea, [data-overlay] input:not([type])').first()
  if (phone && ios) {
    await field.focus()
    await settle()
    g = await read()
    check(`${tag}: a field takes focus and the fill is on, where the layer ends`, g.on && g.drawn && Math.abs(g.top - g.layer) <= 1, JSON.stringify(g))
    check(`${tag}: the page is no longer for it`, g.page === pageBefore, `${g.page} vs ${pageBefore}`)

    await keyboard(KEYBOARD)
    await settle()
    g = await read()
    check(`${tag}: the keyboard is up: the fill starts where the layer ends`, g.layer === height - KEYBOARD && Math.abs(g.top - g.layer) <= 1, JSON.stringify(g))
    check(`${tag}: and covers the page to the screen's bottom`, g.bottom >= height, `${g.bottom}`)
    check(`${tag}: the sheet's surface spans the sheet and reaches up behind it`, g.surface[0] === g.panel[0] && g.surface[1] === g.panel[1] && g.surface[2] === -64, JSON.stringify(g))

    await page.evaluate(() => window.scrollBy(0, 140))
    await settle()
    g = await read()
    check(`${tag}: the page moves under the layer and the fill follows`, Math.abs(g.top - g.layer) <= 1, JSON.stringify(g))

    for (let i = 0; i < 5; i++) {
      await page.evaluate(() => window.scrollTo(0, document.documentElement.scrollHeight))
      await settle()
    }
    g = await read()
    check(`${tag}: at the page's end it still covers the screen`, Math.abs(g.top - g.layer) <= 1 && g.bottom >= height, JSON.stringify(g))
    check(`${tag}: and has made the page a screen longer at the most`, g.page > pageBefore && g.page <= pageBefore + height + 1, `${g.page - pageBefore}px`)

    await page.evaluate(() => document.activeElement.blur())
    await keyboard(0)
    await settle()
    g = await read()
    check(`${tag}: the keyboard is down: off, and the page is as long as it was`, !g.on && !g.drawn && g.page === pageBefore, JSON.stringify(g))

    await field.focus()
    await keyboard(KEYBOARD)
    await settle()
    await page.keyboard.press('Escape')
    await page.waitForTimeout(80)
    g = await read()
    check(`${tag}: closing with the keyboard up, the fill goes with the sheet`, g.fill && g.fading, JSON.stringify(g))
    await keyboard(0)
    await page.waitForTimeout(600)
    g = await read()
    check(`${tag}: closed: nothing is left on the page`, !g.fill && g.overlays === 0 && g.page === pageBefore, JSON.stringify(g))
  } else {
    if (await field.count()) await field.focus()
    await keyboard(KEYBOARD)
    await settle()
    g = await read()
    check(`${tag}: ${ios ? 'a dialog has' : 'there is'} no fill drawn`, g.fill && !g.drawn, JSON.stringify(g))
  }

  check(`${tag}: no console errors`, errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ choosing

async function choosing() {
  const { ctx, page, errors } = await open('11-Choosing')

  // Segmented radio: "How precise"
  const group = page.getByRole('radiogroup', { name: /How precise/ })
  const stops = await group.locator('[role="radio"]').evaluateAll((els) => els.map((e) => e.tabIndex))
  check('segmented radio: one Tab stop', stops.filter((t) => t === 0).length === 1, JSON.stringify(stops))
  await group.getByRole('radio', { name: '5.2', exact: true }).focus()
  await page.keyboard.press('ArrowRight')
  let a = await active(page)
  check('segmented radio: ArrowRight moves and chooses', a.name === '5.25' && a.checked === 'true', JSON.stringify(a))
  await page.keyboard.press('ArrowRight')
  a = await active(page)
  check('segmented radio: wraps round', a.name === '5' && a.checked === 'true', JSON.stringify(a))
  await page.keyboard.press('End')
  check('segmented radio: End', (await active(page)).name === '5.25')
  await page.keyboard.press('Home')
  check('segmented radio: Home', (await active(page)).name === '5')
  await page.keyboard.press('ArrowLeft')
  check('segmented radio: ArrowLeft wraps back', (await active(page)).name === '5.25')

  // Filter: aria-pressed, one at a time.
  const filter = page.getByRole('group', { name: 'Show check-ins from' }).first()
  await filter.getByRole('button', { name: 'All' }).click()
  const pressed = await filter.getByRole('button').evaluateAll((els) => els.map((e) => e.getAttribute('aria-pressed')))
  check('segmented filter: aria-pressed follows the press', JSON.stringify(pressed) === JSON.stringify(['false', 'true', 'false']), JSON.stringify(pressed))

  // Nav: aria-current on exactly one.
  const nav = page.getByRole('navigation', { name: 'View' }).first()
  await nav.getByRole('button', { name: 'Board' }).click()
  const current = await nav.locator('[aria-current="page"]').allTextContents()
  check('segmented nav: aria-current="page" on the chosen one', JSON.stringify(current) === '["Board"]', JSON.stringify(current))

  // Swatches.
  const swatches = page.getByRole('radiogroup', { name: 'Colour' }).first()
  await swatches.getByRole('radio', { name: 'Brick' }).focus()
  await page.keyboard.press('ArrowRight')
  a = await active(page)
  check('swatches: arrows move and choose', a.name === 'Slate' && a.checked === 'true', JSON.stringify(a))

  // ChoiceCard: native radios, named by the title, described by the text.
  const who = page.getByRole('group', { name: 'Who can see it' })
  const pub = who.getByRole('radio', { name: 'Public' })
  check('choice card: the radio is named by its title', (await pub.count()) === 1)
  const desc = await pub.evaluate((el) => document.getElementById(el.getAttribute('aria-describedby'))?.textContent)
  check('choice card: and described by its description', /Like a Bluesky post/.test(desc || ''), desc)
  await who.getByRole('radio', { name: /Off your profile/ }).focus()
  await page.keyboard.press('ArrowDown')
  check('choice card: arrows choose the next card', await who.getByRole('radio', { name: 'A private space' }).isChecked())
  await who.getByText('Public', { exact: true }).click()
  check('choice card: a press anywhere on the card chooses it', await pub.isChecked())

  // Tiles: the hidden input still takes focus and arrows.
  await page.getByRole('radio', { name: 'An amount', exact: true }).focus()
  await page.keyboard.press('ArrowRight')
  check('choice tiles: arrows choose', await page.getByRole('radio', { name: 'A rating', exact: true }).isChecked())

  // ChipToggle.
  const sleep = page.getByRole('button', { name: 'Sleep', exact: true })
  await sleep.click()
  check('chip toggle: aria-pressed turns on', (await sleep.getAttribute('aria-pressed')) === 'true')
  check('chip toggle: the count follows', (await page.getByText('5 picked').count()) === 1)
  // With a second line (D-60): the chip is named by both lines, stands 48px,
  // and one beside it with nothing to add is as tall.
  const lined = page.getByRole('button', { name: 'Sleep 7 to 9 hrs', exact: true })
  await lined.click()
  check('chip toggle with a second line: named by both lines, and it presses', (await lined.getAttribute('aria-pressed')) === 'true')
  const linedBox = await lined.boundingBox()
  const plainBox = await page.getByRole('button', { name: 'Journal', exact: true }).last().boundingBox()
  check('chip toggle with a second line: 48px or more', linedBox.height >= 48, `${linedBox.height}px`)
  check('chip toggle with a second line: one without is as tall in its row', plainBox.y !== linedBox.y || plainBox.height === linedBox.height, `${plainBox.height}px beside ${linedBox.height}px`)

  // Checkbox rows.
  const morning = page.getByRole('checkbox', { name: 'Morning check-in' })
  await morning.check()
  check('checkbox: the row checks', await morning.isChecked())

  check('choosing: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ fields

async function fields() {
  const { ctx, page, errors } = await open('12-Fields')
  const goal = page.getByRole('textbox', { name: 'Goal' })
  check('field: an error sets aria-invalid', (await goal.getAttribute('aria-invalid')) === 'true')
  const described = await goal.evaluate((el) => el.getAttribute('aria-describedby').split(' ').map((id) => document.getElementById(id)?.textContent))
  check('field: the error and the unit describe it', described.some((t) => /Use a number/.test(t)) && described.includes('km'), JSON.stringify(described))
  const weight = page.getByRole('textbox', { name: 'Weight' })
  check('field: type="number" uses the decimal keypad', (await weight.getAttribute('inputmode')) === 'decimal')
  // A press on the unit focuses the input.
  await page.getByText('kg', { exact: true }).click()
  check('field: a press on the unit focuses the input', (await active(page)).tag === 'INPUT')
  // Search with Clear.
  const clear = page.getByRole('button', { name: 'Clear search' })
  await clear.click()
  const people = page.getByRole('searchbox', { name: 'Find people' }).first()
  check('search: Clear empties it and keeps focus', (await people.inputValue()) === '' && (await active(page)).tag === 'INPUT')
  check('fields: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ actions

async function actions() {
  const { ctx, page, errors } = await open('10-Actions')
  const busy = page.getByRole('button', { name: /Create Run/ })
  check('button: busy sets aria-busy', (await busy.getAttribute('aria-busy')) === 'true')
  const nativeDisabled = await busy.evaluate((el) => el.disabled)
  check('button: busy stays focusable (aria-disabled, not disabled)', (await busy.getAttribute('aria-disabled')) === 'true' && !nativeDisabled)
  await busy.focus()
  check('button: busy takes focus', (await active(page)).name.includes('Create Run'))
  const picks = page.getByRole('radiogroup', { name: 'Quick picks' }).filter({ hasText: 'reaches 20' }).first()
  await picks.getByRole('radio', { name: /5\.9 km/ }).focus()
  await page.keyboard.press('ArrowRight')
  const a = await active(page)
  check('pick group: arrows move and choose', /10 km/.test(a.name) && a.checked === 'true', JSON.stringify(a))
  const like = page.getByRole('button', { name: 'Like' })
  await like.click()
  check('icon button: pressed toggles aria-pressed', (await like.getAttribute('aria-pressed')) === 'false')
  check('actions: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

// ------------------------------------------------------------ the back row

// Its words give way before the buttons beside them do: a window 320 wide
// loses 15 to a scroll bar, and a fallback font is wider.
async function backRows() {
  const { ctx, page } = await open('13-Lists', { phone: true })
  const rows = await page.evaluate(() =>
    [...document.querySelectorAll('[class*="_backRow_"]')].map((row) => {
      row.style.width = '240px'
      const edge = row.getBoundingClientRect().right
      const out = [...row.querySelectorAll('*')].filter((el) => !el.closest('.sr') && el.getBoundingClientRect().right > edge + 0.5)
      return { text: row.textContent.trim(), out: out.map((el) => `${el.tagName} ${Math.round(el.getBoundingClientRect().right - edge)}px`) }
    }),
  )
  check('the gallery has back rows with buttons beside them', rows.some((r) => r.text.includes('Groups and challenges')), JSON.stringify(rows))
  for (const r of rows) check(`the back row fits: ${r.text}`, !r.out.length, r.out.join(', '))
  await ctx.close()
}

// ------------------------------------------------------------ the check-in

async function checkin(phone) {
  const tag = phone ? 'phone' : 'desktop'
  const { ctx, page, errors } = await open('22-Checkin', { phone })

  // AmountInput: a digit on the focused slider starts the value with it.
  const slider = page.getByRole('slider', { name: 'Distance in km' }).first()
  for (const [typed, want] of [
    ['5.9', '5.9 km'],
    ['12', '12.0 km'],
    ['7.35', '7.4 km'],
  ]) {
    await slider.focus()
    await page.keyboard.type(typed)
    await page.keyboard.press('Enter')
    await page.waitForTimeout(50)
    const v = await slider.getAttribute('aria-valuetext')
    check(`${tag} amount: typing ${typed} on the slider logs ${want}`, v === want, v)
  }
  // Enter opens the field with the value selected, so typing replaces it.
  await slider.focus()
  await page.keyboard.press('Enter')
  await page.keyboard.type('3')
  await page.keyboard.press('Enter')
  await page.waitForTimeout(50)
  check(`${tag} amount: Enter then typing replaces the value`, (await slider.getAttribute('aria-valuetext')) === '3.0 km')
  // A nudge that reaches the minimum keeps focus.
  await slider.focus()
  await page.keyboard.press('Home')
  const less = page.getByRole('button', { name: '0.1 km less' }).first()
  await less.focus()
  await page.keyboard.press('Enter')
  let a = await active(page)
  check(`${tag} amount: at the minimum the nudge keeps focus`, a.name === '0.1 km less', JSON.stringify(a))
  check(`${tag} amount: and says aria-disabled`, (await less.getAttribute('aria-disabled')) === 'true')
  await page.getByRole('button', { name: '0.1 km more' }).first().focus()
  await page.keyboard.press('Enter')
  check(`${tag} amount: the other nudge still works`, (await slider.getAttribute('aria-valuetext')) === '0.1 km')

  // CountInput: pressing One less down to 0 keeps focus on the button.
  const glasses = page.getByRole('spinbutton', { name: 'Glasses of water today' })
  const fewer = page.getByRole('button', { name: 'One less' }).first()
  await fewer.focus()
  for (let i = 0; i < 6; i++) await page.keyboard.press('Enter')
  a = await active(page)
  check(`${tag} count: reaching 0 keeps focus on One less`, a.name === 'One less', JSON.stringify(a))
  check(`${tag} count: the value is 0`, (await glasses.getAttribute('aria-valuenow')) === '0')

  // RatingInput: arrows move focus, never aria-checked; only a commit logs.
  const mood = page.getByRole('radiogroup', { name: 'How was today, overall?' }).first()
  await mood.getByRole('radio', { name: '4, Good' }).click()
  // The words of the checked answers (the digit beside each is aria-hidden).
  const checkedNow = () =>
    mood.locator('[role="radio"][aria-checked="true"]').evaluateAll((els) => els.map((e) => e.textContent.slice(1)).join('|'))
  check(`${tag} rating: a click logs Good`, (await checkedNow()) === '4, Good', await checkedNow())
  await page.keyboard.press('ArrowRight')
  a = await active(page)
  check(`${tag} rating: ArrowRight moves focus to Great`, /5, Great$/.test(a.name), JSON.stringify(a))
  check(`${tag} rating: and Good is still the checked answer`, (await checkedNow()) === '4, Good', await checkedNow())
  await page.keyboard.press('Tab')
  check(`${tag} rating: leaving the group leaves Good checked`, (await checkedNow()) === '4, Good', await checkedNow())
  await mood.getByRole('radio', { name: '4, Good' }).focus()
  await page.keyboard.press('ArrowRight')
  await page.keyboard.press(' ')
  check(`${tag} rating: Space logs the answer under focus`, (await checkedNow()) === '5, Great', await checkedNow())

  // The desktop check-in's queue marks the current card.
  if (!phone) {
    const queue = page.getByRole('navigation', { name: 'Tonight' })
    check('desktop queue: one row is aria-current="step"', (await queue.locator('[aria-current="step"]').allTextContents()).join() === 'Mood Now')
    check('desktop queue: an answered card reopens by name', (await queue.getByRole('button', { name: 'Water, 8 of 8. Change it' }).count()) === 1)
  }

  check(`${tag} check-in: no console errors`, errors.length === 0, errors.join(' | '))
  await ctx.close()
}

async function social() {
  const { ctx, page, errors } = await open('23-Social')
  // The more slot hosts a Menu that owns its popup.
  const more = page.getByRole('button', { name: 'More: mute or report' })
  check('feed: the more button is a menu button', (await more.getAttribute('aria-haspopup')) === 'menu' && (await more.getAttribute('aria-expanded')) === 'false')
  await more.focus()
  await page.keyboard.press('Enter')
  check('feed: Enter opens it on the first item', (await active(page)).name === 'Mute Mira')
  await page.keyboard.press('Escape')
  // A LevelCard with only onOpen is a button.
  check('level card: onOpen alone makes a button', (await page.getByRole('button', { name: /^Level 4, Seedling/ }).count()) === 1)
  // A standings name link: the row draws the ring, and it is not cut.
  const mira = page.getByRole('link', { name: 'Mira Okafor' }).first()
  check('standings: the name is a link', (await mira.count()) === 1)
  check('social: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

async function tiles() {
  const { ctx, page, errors } = await open('21-Tiles', { phone: true })
  // Disclosure: Enter toggles aria-expanded and the rows appear.
  const fold = page.getByRole('button', { name: /Morning check-in/ })
  check('disclosure: starts folded', (await fold.getAttribute('aria-expanded')) === 'false')
  await fold.focus()
  await page.keyboard.press('Enter')
  check('disclosure: Enter opens it', (await fold.getAttribute('aria-expanded')) === 'true')
  const panel = await fold.getAttribute('aria-controls')
  check('disclosure: its rows are shown', (await page.locator(`[id="${panel}"] li`).count()) === 2)
  // Select: a native select under the face; choosing updates the face.
  const show = page.getByRole('combobox', { name: 'Show' }).first()
  await show.selectOption({ label: 'This month' })
  check('select: choosing an option changes the shown value', (await show.evaluate((el) => el.parentElement.textContent)).includes('This month'))
  // Ledger group heads head their rows.
  check('ledger: group heads are scope="rowgroup"', (await page.locator('th[scope="rowgroup"]').count()) === 3 && (await page.locator('th[scope="colgroup"]').count()) === 0)
  check('tiles: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

async function shell() {
  const { ctx, page, errors } = await open('24-Shell')
  const start = page.getByRole('link', { name: /Start Evening check-in/ }).or(page.getByRole('button', { name: /Start Evening check-in/ })).first()
  const name = await start.getAttribute('aria-label')
  check('sidebar: the check-in is named in the order it reads', name === '6 to go, Start Evening check-in', name)
  const step = page.locator('[aria-current="step"]')
  check('step list: the current step is aria-current="step"', (await step.count()) === 1 && /Details/.test(await step.textContent()))
  check('shell: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

async function choosingMore() {
  const { ctx, page, errors } = await open('11-Choosing')
  // Stepper: at its minimum the nudge keeps focus.
  const coffee = page.getByRole('spinbutton', { name: 'Coffee limit' })
  await coffee.focus()
  await page.keyboard.press('Home')
  const less = page.getByRole('button', { name: '1 cups less' })
  await less.focus()
  await page.keyboard.press('Enter')
  check('stepper: at the minimum the nudge keeps focus', (await active(page)).name === '1 cups less')
  // A decimal step.
  const goal = page.getByRole('spinbutton', { name: 'Weekly goal in km' })
  await page.getByRole('button', { name: '0.5 km more' }).click()
  check('stepper: a decimal step adds 0.5', (await goal.getAttribute('aria-valuetext')) === '6.0 km', await goal.getAttribute('aria-valuetext'))
  // A grouped figure: plain while it is typed over, and read back as the language groups (the context is en-US).
  const steps = page.getByRole('spinbutton', { name: 'Steps a day' })
  const figure = () => steps.inputValue()
  check('stepper: a grouped figure at rest', (await figure()) === '12,500', await figure())
  await steps.click()
  check('stepper: plain, and all of it selected, once it has focus', (await figure()) === '12500' && (await steps.evaluate((el) => [el.selectionStart, el.selectionEnd].join())) === '0,5', await figure())
  await page.keyboard.press('Tab')
  check('stepper: left as it was, it is as it was', (await figure()) === '12,500', await figure())
  for (const [typed, want] of [
    ['1,500', '1,500'],
    ['8000', '8,000'],
  ]) {
    await steps.click()
    await page.keyboard.type(typed)
    await page.keyboard.press('Enter')
    check(`stepper: ${typed} typed is ${want}`, (await steps.getAttribute('aria-valuetext')) === `${want} steps`, await steps.getAttribute('aria-valuetext'))
    await page.keyboard.press('Tab')
  }
  // StarRating (D-31): one slider in halves, read as words.
  const stars = page.getByRole('slider', { name: 'Your stars' })
  const said = () => stars.getAttribute('aria-valuetext')
  check('stars: read as words', (await said()) === '3½ stars', await said())
  await stars.focus()
  for (const [key, want] of [
    ['ArrowRight', '4 stars'],
    ['PageDown', '3 stars'],
    ['End', '5 stars'],
    ['Home', '½ star'],
    ['4', '4 stars'],
    ['Delete', 'No stars'],
  ]) {
    await page.keyboard.press(key)
    check(`stars: ${key} gives ${want}`, (await said()) === want, await said())
  }
  const box = await stars.boundingBox()
  await page.mouse.click(box.x + box.width * 0.25, box.y + box.height / 2)
  check('stars: a press on the second star’s left half gives 1½', (await said()) === '1½ stars', await said())
  check('stars: read only is an image with its words', (await page.getByRole('img', { name: '4½ stars' }).count()) === 1)
  // ChoiceGroup with value/onChange: the group names the radios.
  const who = page.getByRole('group', { name: 'Who can see it' })
  const names = await who.locator('input[type="radio"]').evaluateAll((els) => new Set(els.map((e) => e.name)).size)
  check('choice group: a managed group gives its cards one name', names === 1)
  check('choosing more: no console errors', errors.length === 0, errors.join(' | '))
  await ctx.close()
}

try {
  // Warm the dev server.
  const warm = await open('10-Actions')
  await warm.ctx.close()
  for (const section of SECTIONS) for (const phone of [false, true]) await audit(section, phone)
  await overlays(false)
  await overlays(true)
  await keyboardFill()
  await keyboardFill({ ios: false })
  await keyboardFill({ phone: false })
  await choosing()
  await choosingMore()
  await fields()
  await actions()
  await backRows()
  await checkin(false)
  await checkin(true)
  await tiles()
  await social()
  await shell()
} catch (e) {
  failures.push(`crashed: ${e.stack || e.message}`)
} finally {
  await browser.close()
  if (vite) await vite.close()
}

for (const f of failures) console.log(`FAIL ${f}`)
console.log(`${passed} passed, ${failures.length} failed`)
process.exit(failures.length ? 1 : 0)
