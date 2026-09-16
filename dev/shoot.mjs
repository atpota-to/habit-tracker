// Screenshot every screen and sheet of the running harness.
//   node dev/shoot.mjs [outDir] [--mode=dark|light] [--w=390] [--h=844]
import { chromium } from 'playwright'
import { mkdirSync } from 'node:fs'
import { TODAY } from './seed.mjs'

const args = Object.fromEntries(process.argv.slice(3).map(a => a.replace(/^--/, '').split('=')))
const OUT = process.argv[2] || '/tmp/shots'
const MODE = args.mode || 'dark'
const W = +(args.w || 390), H = +(args.h || 844)
const BASE = 'http://127.0.0.1:5310'
mkdirSync(OUT, { recursive: true })

// name -> { path, fresh?, act? }  — act runs after load to open a sheet
export const SCREENS = [
  { name: 'home',            path: '/' },
  { name: 'home-empty',      path: '/', fresh: true },
  { name: 'insights',        path: '/insights' },
  { name: 'feed',            path: '/feed' },
  { name: 'challenges',      path: '/challenges' },
  { name: 'challenges-empty',path: '/challenges', fresh: true },
  { name: 'profile',         path: '/profile' },
  { name: 'settings',        path: '/settings' },
  { name: 'leaderboard',     path: '/leaderboard' },
  { name: 'login',           path: '/', anon: true },
  { name: 'sheet-quicklog',       path: '/', act: 'quicklog' },
  { name: 'sheet-quicklog-empty', path: '/', fresh: true, act: 'quicklog' },
  { name: 'sheet-create',         path: '/', act: 'create' },
  { name: 'sheet-detail-number',  path: '/', act: 'detail:Water' },
  { name: 'sheet-detail-weight',  path: '/', act: 'detail:Body weight' },
  { name: 'sheet-detail-rating',  path: '/', act: 'detail:Mood' },
  { name: 'sheet-detail-time',    path: '/', act: 'detail:Practice' },
  { name: 'sheet-detail-list',    path: '/', act: 'detail:Garden log' },
  { name: 'sheet-detail-dataset', path: '/', act: 'detail:Workout' },
  { name: 'sheet-detail-game',    path: '/', act: 'detail:Darts' },
  { name: 'sheet-detail-project', path: '/', act: 'detail:Build the shed' },
  { name: 'sheet-spec',           path: '/', act: 'spec:Workout' },
  { name: 'sheet-challenge',      path: '/challenges', act: 'firstrow' },
  { name: 'sheet-notifications',  path: '/', act: 'notifications' },
]

async function open(p, s) {
  // Pin Date to the seed's anchor day so the board reads as a live account, not
  // one abandoned since July. (page.clock needs Playwright ≥ 1.45.)
  if (p.clock?.setFixedTime) await p.clock.setFixedTime(new Date(TODAY))
  const url = `${BASE}${s.path}?mode=${MODE}${s.fresh ? '&fresh=1' : ''}${s.anon ? '&anon=1' : ''}`
  await p.goto(url, { waitUntil: 'networkidle' })
  await p.waitForTimeout(1500)
  const act = s.act
  if (!act) return
  const clickText = (re) => p.evaluate(src => {
    const rx = new RegExp(src, 'i')
    const el = [...document.querySelectorAll('button,[role=radio],[role=button],a')]
      .find(e => rx.test((e.textContent || e.getAttribute('aria-label') || '').replace(/\s+/g, ' ')) && !e.disabled)
    if (!el) return false; el.click(); return true
  }, re)
  if (act === 'quicklog') await clickText('quick log')
  else if (act === 'create') { await clickText('quick log'); await p.waitForTimeout(500); await clickText('new tracker|^new$') }
  else if (act === 'notifications') await clickText('notification')
  else if (act === 'firstrow') await clickText('july hydration')
  else if (act.startsWith('detail:')) await clickText(act.slice(7).replace(/[.*+?^${}()|[\]\\]/g, '\\$&'))
  else if (act.startsWith('spec:')) { await clickText(act.slice(5)); await p.waitForTimeout(800); await clickText('full spec') }
  await p.waitForTimeout(1200)
}

if (import.meta.url === `file://${process.argv[1]}`) {
  const b = await chromium.launch({ executablePath: '/opt/pw-browsers/chromium-1194/chrome-linux/chrome' })
  const ctx = await b.newContext({ viewport: { width: W, height: H }, hasTouch: true, isMobile: true, deviceScaleFactor: 2 })
  for (const s of SCREENS) {
    const p = await ctx.newPage()
    const errs = []
    p.on('pageerror', e => errs.push(e.message.slice(0, 130)))
    try {
      await open(p, s)
      await p.screenshot({ path: `${OUT}/${s.name}.png`, fullPage: true })
      const h = await p.evaluate(() => document.body.scrollHeight)
      console.log(`${s.name.padEnd(24)} h=${String(h).padStart(5)} ${errs.length ? 'ERR ' + errs[0] : ''}`)
    } catch (e) { console.log(`${s.name.padEnd(24)} FAILED ${e.message.slice(0, 80)}`) }
    await p.close()
  }
  await b.close()
}
