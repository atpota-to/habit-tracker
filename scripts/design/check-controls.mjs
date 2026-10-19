#!/usr/bin/env node
// Drives the controls in the UI gallery (sections 10 to 14) with a keyboard
// and a pointer and asserts the behaviour spec 5 and 8 ask for: sheets and
// dialogs trap and restore focus, close on Esc and on the scrim, and make the
// page inert; the menu button pattern; roving radiogroups; native radios and
// toggles; names and descriptions resolve; every target is at least 44px.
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
const SECTIONS = ['10-Actions', '11-Choosing', '12-Fields', '13-Lists', '14-Overlays']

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

async function open(section, { phone = false, theme = 'light' } = {}) {
  const ctx = await browser.newContext(
    phone
      ? { viewport: { width: 390, height: 844 }, deviceScaleFactor: 1, isMobile: true, hasTouch: true, colorScheme: theme }
      : { viewport: { width: 1280, height: 900 }, colorScheme: theme },
  )
  const page = await ctx.newPage()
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
    const interactive = root.querySelectorAll('button, a[href], input, textarea, select, [role="radio"], [role="menuitem"]')
    for (const el of interactive) {
      if (el.closest('[aria-hidden="true"]')) continue
      if (!nameOf(el)) out.unnamed.push(el.outerHTML.slice(0, 120))
      // The target is the element, or the label that wraps a native input.
      const box = (el.matches('input[type="radio"], input[type="checkbox"]') && el.closest('label')) || el
      const r = box.getBoundingClientRect()
      if (r.width === 0 && r.height === 0) continue
      if (r.width < 43.5 || r.height < 43.5) out.small.push(`${Math.round(r.width)}x${Math.round(r.height)} ${el.outerHTML.slice(0, 100)}`)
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
  check(`${tag}: every control has a name`, report.unnamed.length === 0, report.unnamed.join(' | '))
  check(`${tag}: every aria id reference resolves`, report.danglingIds.length === 0, report.danglingIds.join(', '))
  check(`${tag}: every target is at least 44px`, report.small.length === 0, report.small.join(' | '))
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

  // The day picker inside is a roving radiogroup: one Tab stop for three radios.
  const radios = await page.evaluate(() =>
    [...document.querySelectorAll('[role="dialog"][aria-modal="true"] [role="radiogroup"][aria-label="Day"] [role="radio"]')].map((r) => r.tabIndex),
  )
  check(`${tag} sheet: the day radiogroup has one Tab stop`, radios.filter((t) => t === 0).length === 1, JSON.stringify(radios))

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
  await page.waitForTimeout(300)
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
  const said = await page.locator('[data-testid="menu-said"]').textContent()
  a = await active(page)
  check(`${tag} menu: choosing calls onSelect and returns focus`, said === 'Chose Leave group.' && a.name === 'More: block or report', `${said} ${JSON.stringify(a)}`)
  await trigger.click()
  await page.mouse.click(5, 5)
  check(`${tag} menu: a press outside closes it`, (await trigger.getAttribute('aria-expanded')) === 'false')

  // Toasts sit in a live region.
  const region = await page.locator('[role="status"][aria-live="polite"][aria-label="Notifications"]').count()
  check(`${tag} toasts: a polite live region holds them`, region >= 1)

  check(`${tag} overlays: no console errors`, errors.length === 0, errors.join(' | '))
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
  const sleep = page.getByRole('button', { name: 'Sleep' })
  await sleep.click()
  check('chip toggle: aria-pressed turns on', (await sleep.getAttribute('aria-pressed')) === 'true')
  check('chip toggle: the count follows', (await page.getByText('5 picked').count()) === 1)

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

try {
  // Warm the dev server.
  const warm = await open('10-Actions')
  await warm.ctx.close()
  for (const section of SECTIONS) for (const phone of [false, true]) await audit(section, phone)
  await overlays(false)
  await overlays(true)
  await choosing()
  await fields()
  await actions()
} catch (e) {
  failures.push(`crashed: ${e.stack || e.message}`)
} finally {
  await browser.close()
  if (vite) await vite.close()
}

for (const f of failures) console.log(`FAIL ${f}`)
console.log(`${passed} passed, ${failures.length} failed`)
process.exit(failures.length ? 1 : 0)
