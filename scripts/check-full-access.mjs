#!/usr/bin/env node
// People with full access (D-55): the web's side. The server's, and sql/037
// for real, is backend/scripts/check-access.mjs.
//
//   node scripts/check-full-access.mjs
//
//   utils/fullAccess.js     the roles, what an answer reads as, the order,
//                           the only admin, every word of the page
//   utils/supportPitch.js   what the Support sheet, Settings' row and your own
//   utils/limits.js         badge say to someone who doesn't pay, and what
//                           they say once it has ended
//   the service and hook    over a fake backend: a list that couldn't be read
//                           is never an empty one, a read begun before a
//                           change never lands over it, nothing is asked for
//                           an account on its way out
//   the sources             the row is an admin's and Admin's alone, the
//                           page keeps nothing on the device, the policy
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const load = (rel) => import(pathToFileURL(path.join(ROOT, rel)).href)
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')
const code = (rel) => read(rel).replace(/^\s*\/\/.*$/gm, '').replace(/\/\*[\s\S]*?\*\//g, '')

let passed = 0
let failures = 0
const ok = (cond, what) => {
  if (cond) passed++
  else {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: expected ${JSON.stringify(b)}, got ${JSON.stringify(a)}`)
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    ok(false, `threw ${e?.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const A = await load('src/utils/fullAccess.js')
const P = await load('src/utils/supportPitch.js')
const L = await load('src/utils/limits.js')
const LG = await load('src/constants/legal.js')

const ME = 'did:plc:me'
const MIRA = 'did:plc:mira'
const ZOE = 'did:plc:zoe'
const NOBODY = 'did:plc:aaa'
const NAMES = { [ME]: 'Alex', [MIRA]: 'mira', [ZOE]: '@zoe.example' }
const LIST = [{ did: ZOE, role: 'member' }, { did: NOBODY, role: 'member' }, { did: ME, role: 'admin' }, { did: MIRA, role: 'member' }]

await group('the list, as the server answers it', () => {
  eq(A.readAccess({ success: true, people: LIST, anisota: 12 }), { people: LIST, anisota: 12 }, 'a list')
  eq(A.readAccess({ success: true, people: [], anisota: null }), { people: [], anisota: null }, 'an empty one, and a count that couldn’t be made')
  for (const bad of [null, 'x', {}, { success: false, people: [] }, { success: true }, { success: true, people: {} }]) eq(A.readAccess(bad), null, `not a list: ${JSON.stringify(bad)}`)
  eq(A.readAccess({ success: true, people: [{ did: 'alex.example', role: 'admin' }, { did: ME, role: 'owner' }, null, { did: ME, role: 'admin', by: 'x' }], anisota: -1 }), { people: [{ did: ME, role: 'admin' }], anisota: null }, 'only whole rows, and nothing else of them')
  eq(A.sortPeople(LIST, (d) => NAMES[d]).map((p) => p.did), [ME, MIRA, ZOE, NOBODY], 'admins, then by name whatever its case, then who has no name')
  eq(LIST[0].did, ZOE, 'the list itself is left as it was')
  ok(A.isLastAdmin(LIST, ME) && !A.isLastAdmin(LIST, MIRA) && !A.isLastAdmin([...LIST, { did: 'did:plc:b', role: 'admin' }], ME) && !A.isLastAdmin([], ME), 'the only admin, and nobody else')
})

await group('the page’s words', () => {
  eq(A.roleChoices().map((c) => c.value), A.ACCESS_ROLES, 'a choice for each role')
  eq([A.roleWord('admin'), A.roleWord('member')], ['Admin', ''], 'a row says only what the page doesn’t')
  eq([A.addedWords(['Mira'], 'member'), A.addedWords(['Mira', 'Jonas'], 'member'), A.addedWords(['Mira', 'Jonas', 'Priya'], 'admin')], ['Mira has full access.', 'Mira and Jonas have full access.', 'Mira and 2 others are now admins.'], 'who was added')
  eq([A.anisotaLine(0), A.anisotaLine(null), A.anisotaLine(undefined)], ['', '', ''], 'nobody through Anisota, or not known: nothing said')
  ok(/^One Anisota member has/.test(A.anisotaLine(1)) && /^12 Anisota members have/.test(A.anisotaLine(12)), 'one, and many')
  ok(A.accessErrorWords('LAST_ADMIN') === A.LAST_ADMIN_WORDS && /no longer an admin/.test(A.accessErrorWords('NOT_ADMIN')) && /Sign in/.test(A.accessErrorWords('SIGNED_OUT')) && /Try again/.test(A.accessErrorWords('NETWORK')), 'why a change wasn’t made')
  ok(A.REMOVE_WORDS.includes(`${L.SUPPORT_GRACE_DAYS} days`), 'the days the limits wait are utils/limits.js’s')
  const every = [A.ACCESS_ROW, A.ADD_WORDS, A.REMOVE_WORDS, A.SELF_WORDS, A.OFFLINE_WORDS, A.LAST_ADMIN_WORDS, ...A.roleChoices().flatMap((c) => [c.title, c.description]), ...['LAST_ADMIN', 'NOT_ADMIN', 'SIGNED_OUT', 'x'].map(A.accessErrorWords)]
  ok(every.every((w) => w && !/[—!]|'/.test(w)), 'no dash, no exclamation mark, no straight apostrophe')
})

await group('the Support sheet, its row and your badge, for someone who doesn’t pay', () => {
  const via = (source) => P.supportVia({ active: true, source })
  eq(['anisota', 'grant', 'stripe', 'apple', 'patreon'].map(via), ['anisota', 'grant', null, null, null], 'who doesn’t')
  eq([P.supportVia(null, { via: 'grant' }), P.supportVia(null, null), P.supportVia({ source: 'stripe' }, { via: 'grant' })], ['grant', null, null], 'by what this device kept until a read says')
  eq(P.thanksWords(null), 'You’re a supporter. Thank you.', 'someone who pays, as it was')
  ok(/Anisota membership/.test(P.thanksWords('anisota')) && /given/.test(P.thanksWords('grant')), 'the other two say how')
  eq([P.supportRowWord(null), P.supportRowWord('anisota'), P.supportRowWord('grant')], ['Supporter', 'Anisota member', 'Full access'], 'Settings’ row')
  for (const v of ['anisota', 'grant']) {
    const w = P.supporterSheetWords({ own: true, via: v })
    ok(!/You support/.test(w.lede) && w.action === null, `${v}: your own badge doesn’t say you support it, and has nothing to change`)
  }
  ok(/You support/.test(P.supporterSheetWords({ own: true }).lede) && P.supporterSheetWords({ own: true }).action === 'yours', 'a supporter’s does')
  eq(P.supporterSheetWords({ name: 'Mira', via: 'grant' }), P.supporterSheetWords({ name: 'Mira' }), 'someone else’s badge never says how they came by it')
})

await group('once it has ended', () => {
  const now = Date.parse('2027-01-20T12:00:00Z')
  const over = (via) => L.cleanReading({ limits: { trackers: 10, boards: 2 }, active: false, endedAt: '2027-01-10T12:00:00Z', via })
  eq(over('stripe'), over(undefined), 'support that was paid for keeps the reading it had')
  ok(!('via' in over(undefined)) && over('anisota').via === 'anisota' && over('grant').via === 'grant', 'and the other two are kept with it')
  ok(L.withoutSupportWords(over('stripe'), now).startsWith('Your support has ended. From 9 February'), 'support')
  ok(L.withoutSupportWords(over('anisota'), now).startsWith('Your Anisota membership has ended. From 9 February'), 'a membership')
  ok(L.withoutSupportWords(over('grant'), now).startsWith('Your full access has ended. From 9 February'), 'full access taken away')
  eq(P.supportCard({ reading: over('anisota') }, now).line, 'Your Anisota membership has ended. The free limits apply from 9 February.', 'the card')
  eq(L.limitsFor(over('grant'), now), null, 'and the same 30 days')
  ok(!/has ended/.test(L.withoutSupportWords(over('grant'), Date.parse('2027-03-20T12:00:00Z'))), 'after them, nothing of it')
})

/* ------------------------------------------------ the service and the hook */

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the service and the hook  (skipped: esbuild is not installed)')
}
if (esbuild) {
  const bundle = async (rel, stubs = {}) => {
    const plugin = {
      name: 'stubs',
      setup(build) {
        build.onResolve({ filter: /.*/ }, (args) => {
          const hit = Object.keys(stubs).find((k) => args.path === k || (k.startsWith('/') && args.path.endsWith(k)))
          return hit ? { path: hit, namespace: 'stub' } : undefined
        })
        build.onLoad({ filter: /.*/, namespace: 'stub' }, (args) => ({ contents: stubs[args.path], loader: 'js' }))
      },
    }
    const out = await esbuild.build({ entryPoints: [path.join(ROOT, rel)], bundle: true, write: false, format: 'esm', platform: 'node', logLevel: 'silent', define: { 'import.meta.env': '{"VITE_BACKEND_URL":"https://bff.test/"}' }, plugins: [plugin] })
    return import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)
  }
  const json = (body, status = 200) => ({ ok: status < 300, status, json: async () => body })
  const LISTED = { success: true, people: [{ did: ME, role: 'admin' }], anisota: 2 }

  await group('the service: one address, the session, and why not', async () => {
    const S = await bundle('src/services/accessService.js')
    const real = globalThis.fetch
    const asked = []
    let answer = () => json(LISTED)
    globalThis.fetch = async (url, init) => (asked.push([url, init.method, init.headers.Authorization, init.body]), answer())
    try {
      let settled = false
      const client = { sessionToken: 'tok', settled: async () => (settled = true) }
      eq(await S.fetchAccess(client), { ok: true, people: LISTED.people, anisota: 2 }, 'the list')
      ok(settled, 'a launch still asking about its session is heard out first')
      await S.saveAccess(client, MIRA, null)
      eq(asked, [['https://bff.test/api/admin/access', 'GET', 'Bearer tok', undefined], ['https://bff.test/api/admin/access', 'POST', 'Bearer tok', JSON.stringify({ did: MIRA, role: null })]], 'both calls, whole')
      answer = () => json({ success: false, error: 'LAST_ADMIN' }, 409)
      eq(await S.saveAccess(client, ME, null), { ok: false, error: 'LAST_ADMIN' }, 'the server’s word for why not')
      answer = () => json({ success: true })
      eq((await S.fetchAccess(client)).ok, false, 'an answer that isn’t a list is no list')
      answer = () => { throw new Error('offline') }
      eq(await S.fetchAccess(client), { ok: false, error: 'NETWORK' }, 'nobody answering')
      const before = asked.length
      eq(await S.fetchAccess({ sessionToken: null }), { ok: false, error: 'SIGNED_OUT' }, 'signed out')
      eq(asked.length, before, 'and nothing was asked')
    } finally {
      globalThis.fetch = real
    }
  })

  await group('the hook: what the page shows through a failure and a late answer', async () => {
    // Just enough of React to run one hook: state, refs and effects by position.
    const REACT = `
      let cells = [], at = 0, pending = []
      const same = (a, b) => a && b && a.length === b.length && a.every((x, i) => Object.is(x, b[i]))
      export const useState = (v) => { const i = at++; if (!(i in cells)) cells[i] = typeof v === 'function' ? v() : v; return [cells[i], (n) => { cells[i] = typeof n === 'function' ? n(cells[i]) : n }] }
      export const useRef = (v) => { const i = at++; return (cells[i] ||= { current: v }) }
      export const useCallback = (f, d) => { const i = at++; if (!cells[i] || !same(cells[i].d, d)) cells[i] = { f, d }; return cells[i].f }
      export const useEffect = (f, d) => { const i = at++; if (!cells[i] || !same(cells[i].d, d)) { pending.push([i, f]); cells[i] = { ...cells[i], d } } }
      globalThis.__hooks = { render(h) { at = 0; const out = h(); for (const [i, f] of pending.splice(0)) { cells[i].stop?.(); cells[i].stop = f() } return out }, reset() { cells = [] } }`
    const H = await bundle('src/hooks/useFullAccess.js', {
      react: REACT,
      '/useAuth.js': 'export const useAuth = () => globalThis.__auth',
      '/deletionStore.js': 'export const mayWrite = (d) => globalThis.__may(d)',
      '/accessService.js': 'export const fetchAccess = (...a) => globalThis.__api.fetch(...a); export const saveAccess = (...a) => globalThis.__api.save(...a)',
      '/useSupportInfo.js': 'export const readSupportStatus = (...a) => globalThis.__api.reread(...a)',
    })
    const run = () => globalThis.__hooks.render(H.useFullAccess)
    const tick = () => new Promise((r) => setTimeout(r, 0))
    const two = [{ did: ME, role: 'admin' }, { did: MIRA, role: 'admin' }]
    const good = (people) => ({ ok: true, people, anisota: 2 })
    let reread = 0
    const fresh = (api, may = () => true) => {
      globalThis.__hooks.reset()
      globalThis.__auth = { oauthClient: {}, session: { did: ME } }
      globalThis.__may = may
      reread = 0
      globalThis.__api = { reread: () => { reread++ }, ...api }
      return run()
    }

    eq(fresh({ fetch: async () => good(two) }).status, 'wait', 'nothing said until an answer')
    await tick()
    let s = run()
    eq([s.status, s.people, s.anisota], ['ready', two, 2], 'the list')

    fresh({ fetch: async () => ({ ok: false, error: 'HTTP_503' }) })
    await tick()
    eq([run().status, run().people.length], ['failed', 0], 'a read that failed says so, never an empty list')
    globalThis.__api.fetch = async () => good(two)
    await run().reload()
    eq(run().status, 'ready', 'tried again')
    globalThis.__api.fetch = async () => ({ ok: false, error: 'NETWORK' })
    await run().reload()
    eq([run().status, run().people], ['ready', two], 'a later failure leaves the list up')
    globalThis.__api.fetch = async () => ({ ok: false, error: 'NOT_ADMIN' })
    await run().reload()
    eq([run().status, run().people], ['denied', []], 'taken off meanwhile: nothing of it stays on the page')

    // A read on its way while someone is taken off: what it brings is from before.
    let late
    fresh({ fetch: () => new Promise((r) => (late = r)), save: async () => good([two[0]]) })
    eq(await run().set(MIRA, null), '', 'a change that was made')
    late(good(two))
    await tick()
    eq(run().people, [two[0]], 'and the older read never puts them back')
    eq(reread, 0, 'someone else’s change reads nothing of yours again')
    globalThis.__api.save = async () => ({ ok: false, error: 'LAST_ADMIN' })
    eq([await run().set(ME, null), run().status], ['LAST_ADMIN', 'ready'], 'one that wasn’t says why, and changes nothing')

    fresh({ fetch: async () => good(two), save: async () => good([two[1]]) })
    await tick()
    eq(await run().set(ME, null), '', 'yourself, with another admin there')
    eq([run().status, run().people, reread], ['denied', [], 1], 'the page closes, and your own support is read again')

    let calls = 0
    fresh({ fetch: async () => (calls++, good(two)), save: async () => (calls++, good(two)) }, () => false)
    await tick()
    eq([calls, await run().set(MIRA, 'admin'), calls], [0, 'SIGNED_OUT', 0], 'an account being deleted: nothing is asked')
  })
}

await group('the sources', () => {
  ok(/\n    admin && \{ id: 'access'[^}]*href: ACCESS_PATH \}/.test(code('src/screens/settings/Admin.jsx')), 'the row is an admin’s')
  for (const f of ['src/screens/settings/SettingsRows.jsx', 'src/screens/you/You.jsx']) ok(!/ACCESS_PATH/.test(code(f)), `and on Admin alone (D-71), not in ${f}`)
  ok(/path: 'settings\/access', element: page\(S\.Access\)/.test(read('src/app/routes.jsx')), 'its page')
  for (const f of ['src/hooks/useFullAccess.js', 'src/services/accessService.js', 'src/screens/settings/Access.jsx']) ok(!/localStorage|sessionStorage|indexedDB|enqueue|console\./.test(code(f)), `${f} keeps nothing on the device, queues nothing and logs nothing`)
  const info = code('src/hooks/useSupportInfo.js')
  ok(/admin: mine && state\.did === did && state\.admin === true/.test(info), 'admin is this account’s own, and only once a read has said so')
  ok(!/admin/.test(code('src/state/limitsStore.js')), 'and is never kept')
  ok(/thanksWords\(pitch\.via\)/.test(code('src/screens/settings/SupportSheet.jsx')) && /via: places\.via/.test(code('src/screens/you/SupporterSheet.jsx')), 'both sheets take their words from the model')
  const policy = JSON.stringify(LG.PRIVACY)
  ok(/Anisota/.test(policy) && /full access/.test(policy), 'the policy says both')
})

console.log(`\n${passed} passed, ${failures} failed`)
process.exit(failures ? 1 : 0)
