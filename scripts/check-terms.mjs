#!/usr/bin/env node
// Accepting the terms (D-39) and the account's email address (D-40): the web's
// side. The server's is backend/scripts/check-account-contact.mjs.
//
//   node scripts/check-terms.mjs
//
//   utils/terms.js       when the terms are due, every word of the terms
//                        screen and of Settings' Email row and sheet
//   app/gate.js          where the 'terms' phase sits (its cases are in
//                        check-shell's "gate · gatePhase")
//   oauth-client-backend the session answer's `terms` and `email`, what this
//                        launch was told (the gate reads only that), the
//                        three calls, and that an address is never kept on
//                        the device, against a fake backend
//   the sources          the legal pages open under the gate and lead back,
//                        the Email row is Settings' alone and only where the
//                        backend keeps addresses, the screens take their
//                        words from utils/terms.js, the policy says what is
//                        kept
import { readFileSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const load = (rel) => import(pathToFileURL(path.join(ROOT, rel)).href)
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')

let passed = 0
const failures = []
let current = ''
function ok(cond, what) {
  if (cond) passed++
  else failures.push(`${current} · ${what}`)
}
async function group(name, fn) {
  current = name
  try {
    await fn()
  } catch (e) {
    failures.push(`${name} · threw ${e?.stack || e}`)
  }
}
const eq = (a, b) => JSON.stringify(a) === JSON.stringify(b)

const T = await load('src/utils/terms.js')
const LG = await load('src/constants/legal.js')
const gate = await load('src/app/gate.js')
const { APP_NAME } = await load('src/constants/app.js')

await group('terms · when they are due', () => {
  ok(Number.isInteger(LG.TERMS_VERSION) && LG.TERMS_VERSION >= 1 && LG.TERMS_VERSION <= 1000, 'the version is a whole number the server takes')
  ok(T.termsDue(0) === true, 'never accepted: due')
  ok(T.termsDue(LG.TERMS_VERSION - 1) === true, 'an older version: due')
  ok(T.termsDue(LG.TERMS_VERSION) === false && T.termsDue(LG.TERMS_VERSION + 3) === false, 'this version, or a later one: not due')
  for (const v of [null, undefined, '', '0', '1', 0.5, -1, NaN, Infinity, {}, [], true]) ok(T.termsDue(v) === false, `unknown is never due (${JSON.stringify(v) ?? String(v)})`)
  ok(T.termsDue(2, 3) === true && T.termsDue(3, 3) === false, 'against a version given')
  ok(T.termsChanged(0) === false && T.termsChanged(1) === true && T.termsChanged(null) === false, 'changed: only for someone who accepted before')
})

await group('terms · the screen’s words', () => {
  const first = T.termsWords({ accepted: 0, email: false })
  ok(first.title === 'Terms and privacy', 'the first time: its title')
  ok(first.read === `${APP_NAME} has {terms} and a {privacy}. Please read them before you go on.`, 'what to read, the two pages in their places')
  ok(first.email === null && first.news === null, 'a backend that keeps no addresses: nothing about email')
  ok(first.submit === 'Agree and continue' && first.agree.includes(first.submit), 'the line over the button names the button')
  ok(/18 or older/.test(first.agree), 'and the age the terms ask for')
  ok(/public records/.test(first.publicRecords) && /private space/.test(first.publicRecords), 'the honest sentence: public unless in a private space')
  const again = T.termsWords({ accepted: 1, email: false })
  ok(again.title === 'Updated terms and privacy' && again.read.includes(LG.POLICY_DATE) && again.read.includes('{terms}') && again.read.includes('{privacy}'), 'a later version: says they changed, and when')
  const withEmail = T.termsWords({ accepted: 0, email: true })
  ok(/email address/.test(withEmail.email) && /account host shares/.test(withEmail.email), 'where addresses are kept: it says so, and where the address comes from')
  ok(/account/.test(withEmail.email) && /changes to these terms/.test(withEmail.email), 'and what it is for')
  ok(withEmail.news === `Also email me tips and news about ${APP_NAME}`, 'the one choice')
  ok(eq(T.termsWords(), first), 'no arguments: the first time, no email')
  ok(eq(T.TERMS_LINKS.map((l) => [l.id, l.href]), [['terms', LG.TERMS_PATH], ['privacy', LG.PRIVACY_PATH]]), 'the two links')
  for (const l of T.TERMS_LINKS) ok(first.read.includes(`{${l.id}}`) && again.read.includes(`{${l.id}}`), `the sentence has a place for ${l.id}`)
  ok(T.termsFailure('offline') !== T.termsFailure('failed') && /connection/.test(T.termsFailure('offline')) && /Try again/.test(T.termsFailure('failed')), 'not kept: offline says so, anything else says try again')
  ok(T.termsFailure() === T.termsFailure('failed'), 'no reason: the plain one')
})

await group('email · the row and the sheet', () => {
  ok(T.emailRowValue({ offered: true, held: false, news: false }) === 'No address yet', 'no address kept')
  ok(T.emailRowValue({ offered: true, held: false, news: true }) === 'No address yet', 'a choice with no address still says so')
  ok(T.emailRowValue({ offered: true, held: true, news: false }) === 'Notices only', 'an address, no news')
  ok(T.emailRowValue({ offered: true, held: true, news: true }) === 'Notices and news', 'an address and news')
  ok(T.emailRowValue(null) === 'No address yet', 'nothing known')

  ok(T.hostName('https://bsky.social') === 'bsky.social' && T.hostName('https://pds.example:8443/') === 'pds.example:8443', 'the host from the issuer')
  ok(T.hostName('') === null && T.hostName(null) === null && T.hostName('not a url') === null, 'no issuer, or not one: null')

  const kept = T.emailSheetWords({ address: 'a@b.example', confirmed: true, news: false, granted: true }, 'https://bsky.social')
  ok(kept.address === 'a@b.example', 'the address as it is')
  ok(eq(kept.lines, ['From your account at bsky.social. Change it there.', `${APP_NAME} uses it for notices about your account and about changes to its terms.`]), 'where it is from and what it is for')
  ok(kept.newsNote === null, 'with an address the choice needs no note')
  const unconfirmed = T.emailSheetWords({ address: 'a@b.example', confirmed: false, news: true, granted: true }, 'https://bsky.social')
  ok(unconfirmed.lines.length === 3 && /isn’t confirmed/.test(unconfirmed.lines[1]), 'an address the host hasn’t confirmed: said')
  ok(T.emailSheetWords({ address: 'a@b.example', confirmed: null, news: false, granted: true }, 'https://bsky.social').lines.length === 2, 'a host that didn’t say: nothing claimed')
  ok(T.emailSheetWords({ address: 'a@b.example', confirmed: true }, null).lines[0] === 'From your account’s host. Change it there.', 'no issuer known')
  const old = T.emailSheetWords({ address: null, confirmed: null, news: false, granted: false }, 'https://bsky.social')
  ok(old.address === null && eq(old.lines, [`${APP_NAME} reads your address when you sign in. Sign out and in again to share it.`]), 'a sign-in from before: how to share it')
  const none = T.emailSheetWords({ address: null, confirmed: null, news: false, granted: true }, 'https://bsky.social')
  ok(eq(none.lines, [`bsky.social gave ${APP_NAME} no address for your account.`]), 'a host that gave none')
  ok(eq(T.emailSheetWords({ address: null, granted: true }, null).lines, [`Your account’s host gave ${APP_NAME} no address.`]), '…with no issuer known')
  const unknown = T.emailSheetWords({ address: null, confirmed: null, news: false, granted: null }, 'https://bsky.social')
  ok(eq(unknown.lines, [`${APP_NAME} has no address for your account yet.`]), 'a grant that couldn’t be read: no guess about the host')
  for (const w of [old, none, unknown]) ok(w.newsNote === `Nothing is sent until ${APP_NAME} has your address.`, 'no address: the choice says nothing is sent yet')
  ok(kept.newsLabel === `Email me tips and news about ${APP_NAME}` && none.newsLabel === kept.newsLabel, 'the choice’s label')
  ok(eq(T.emailSheetWords(null, null).lines, [`${APP_NAME} has no address for your account yet.`]), 'nothing loaded')
  ok(T.EMAIL_WORDS.title === 'Email' && Object.values(T.EMAIL_WORDS).every((w) => typeof w === 'string' && w), 'the sheet’s other words')
})

await group('words · none of the marks the copy rules forbid', () => {
  const all = [
    ...Object.values(T.termsWords({ accepted: 0, email: true })),
    ...Object.values(T.termsWords({ accepted: 1, email: true })),
    T.termsFailure('offline'),
    T.termsFailure('failed'),
    ...Object.values(T.EMAIL_WORDS),
    ...[true, false, null].flatMap((granted) => {
      const w = T.emailSheetWords({ address: granted ? 'a@b.example' : null, confirmed: false, granted }, 'https://bsky.social')
      return [...w.lines, w.newsLabel, w.newsNote]
    }),
    ...['a', 'b', 'c'].map((_, i) => T.emailRowValue({ held: i > 0, news: i > 1 })),
  ].filter((w) => typeof w === 'string')
  ok(all.length > 20, `words gathered (${all.length})`)
  for (const w of all) {
    ok(!/—|–/.test(w), `no dash: ${w}`)
    ok(!/atproto|AT Protocol|\bPDS\b/.test(w), `the Atmosphere’s words, not the protocol’s: ${w}`)
    ok(!/'/.test(w), `a typographic apostrophe: ${w}`)
    ok(!/encrypted|secure|safe\b/i.test(w), `no promise it can’t keep: ${w}`)
  }
})

await group('gate · where the terms sit', () => {
  const P = gate.GATE_PHASES
  ok(P.includes('terms'), 'a phase of its own')
  ok(P.indexOf('deleting') < P.indexOf('terms') && P.indexOf('terms') < P.indexOf('onboarding') && P.indexOf('onboarding') < P.indexOf('ready'), 'after a deletion, before first run and the app')
  ok(gate.phaseHolds('terms') === false, 'the app isn’t held still: the store loads behind it')
  const auth = { isReady: true, isAuthenticated: true, termsAccepted: 0 }
  ok(gate.gatePhase({ auth, store: { status: 'idle' }, sync: { online: true }, onboardingOpen: false }) === 'terms', 'shown before the store’s load is waited for')
  ok(gate.gatePhase({ auth: { ...auth, termsAccepted: null }, store: { status: 'idle' }, sync: { online: true }, onboardingOpen: false }) === 'booting', 'unknown: the launch goes on as before')
})

// ---- the client, against a fake backend ----
let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('check-terms: esbuild not installed (npm install): the client’s cases are skipped')
}

if (esbuild) {
  const out = await esbuild.build({
    entryPoints: [path.join(ROOT, 'oauth-client-backend.js')],
    bundle: true,
    write: false,
    format: 'esm',
    platform: 'node',
    logLevel: 'silent',
    define: { 'import.meta.env': '{"VITE_BACKEND_URL":"https://bff.test"}' },
  })
  const { BackendOAuthClient } = await import(`data:text/javascript;base64,${Buffer.from(out.outputFiles[0].text).toString('base64')}`)

  const ME = 'did:plc:me'
  const ADDRESS = 'someone@mail.example'
  const m = new Map()
  const local = {
    getItem: (k) => (m.has(k) ? m.get(k) : null),
    setItem: (k, v) => m.set(k, String(v)),
    removeItem: (k) => m.delete(k),
    key: (i) => [...m.keys()][i] ?? null,
    get length() {
      return m.size
    },
  }
  const saved = {}
  for (const k of ['window', 'localStorage', 'sessionStorage', 'fetch']) saved[k] = Object.getOwnPropertyDescriptor(globalThis, k)
  const put = (k, v) => Object.defineProperty(globalThis, k, { value: v, configurable: true, writable: true })
  put('window', { location: { origin: 'https://app.test', href: 'https://app.test/', pathname: '/' }, history: { replaceState: () => {} } })
  put('localStorage', local)
  put('sessionStorage', { getItem: () => null, setItem: () => {}, removeItem: () => {} })

  // The backend: what /oauth/session says, and what the two /account calls do.
  let session = {}
  let account = {}
  const asked = []
  put('fetch', async (url, init) => {
    const u = new URL(String(url))
    const method = init?.method || 'GET'
    const body = init?.body ? JSON.parse(init.body) : null
    asked.push({ path: u.pathname, method, body, bearer: String(init?.headers?.Authorization || '').replace(/^Bearer /, '') })
    if (u.pathname === '/oauth/session') {
      if (session instanceof Error) throw session
      return { ok: true, status: 200, json: async () => ({ authenticated: true, user: { did: ME, handle: 'me.test' }, issuer: 'https://bsky.social', ...session }) }
    }
    const a = account[`${method} ${u.pathname}`]
    if (a instanceof Error) throw a
    if (!a) return { ok: false, status: 404, json: async () => ({ error: 'NOT_FOUND' }) }
    return { ok: a.status < 400, status: a.status, json: async () => a.body }
  })
  const start = async () => {
    asked.length = 0
    const c = new BackendOAuthClient()
    await c.initialize()
    return c
  }
  const signIn = () => {
    m.clear()
    local.setItem('tracker-backend-did', ME)
    local.setItem(`tracker-backend-session-${ME}`, 'TOKEN')
  }
  const onDevice = () => [...m.entries()].map(([k, v]) => `${k}=${v}`).join('\n')
  const fails = async (p) => {
    try {
      await p
      return null
    } catch (e) {
      return e
    }
  }

  try {
    await group('client · what the session check says about the terms', async () => {
      signIn()
      session = { capabilities: { terms: true, email: false }, terms: { accepted: 0 }, email: null }
      let c = await start()
      ok(eq(c.terms, { accepted: 0 }) && c.termsAtLaunch === 0, 'a backend that keeps acceptances, none kept: this launch was told 0')
      ok(T.termsDue(c.termsAtLaunch), '…which is due')

      session = { capabilities: { terms: true }, terms: { accepted: LG.TERMS_VERSION } }
      c = await start()
      ok(c.termsAtLaunch === LG.TERMS_VERSION && !T.termsDue(c.termsAtLaunch), 'accepted: not due')

      session = { capabilities: { terms: false }, terms: null }
      c = await start()
      ok(c.terms === null && c.termsAtLaunch === null && !T.termsDue(c.termsAtLaunch), 'a backend with nowhere to keep them: unknown, never due')

      session = { capabilities: { terms: false }, terms: { accepted: 0 } }
      c = await start()
      ok(c.termsAtLaunch === null, 'an answer without the capability asks nobody')

      session = { capabilities: {} }
      c = await start()
      ok(c.termsAtLaunch === null && c.terms === null && c.email === null, 'a backend from before all this: as it was')

      for (const bad of [{ accepted: '1' }, { accepted: 1.5 }, {}, 'yes', 1]) {
        session = { capabilities: { terms: true }, terms: bad }
        c = await start()
        ok(c.terms === null && c.termsAtLaunch === null, `an answer that isn’t a whole number is unknown (${JSON.stringify(bad)})`)
      }
    })

    await group('client · offline, the gate never asks', async () => {
      signIn()
      session = { capabilities: { terms: true, email: true }, terms: { accepted: 0 }, email: { held: true, news: true } }
      let c = await start()
      ok(c.termsAtLaunch === 0, 'online: told')
      const profile = JSON.parse(local.getItem(`tracker-backend-profile-${ME}`))
      ok(eq(profile.terms, { accepted: 0 }) && eq(profile.email, { held: true, news: true }), 'the profile cache keeps what was said')
      session = new Error('offline')
      c = await start()
      ok(c.session?.did === ME && eq(c.terms, { accepted: 0 }) && eq(c.email, { held: true, news: true }), 'offline: the cached answer is there to read…')
      ok(c.termsAtLaunch === null && !T.termsDue(c.termsAtLaunch), '…but this launch wasn’t told, so nothing is due')
    })

    await group('client · accepting', async () => {
      signIn()
      session = { capabilities: { terms: true, email: true }, terms: { accepted: 0 }, email: { held: false, news: false } }
      const c = await start()
      let emitted = 0
      c.onChange(() => emitted++)
      account = { 'POST /account/terms': { status: 200, body: { success: true, accepted: LG.TERMS_VERSION } } }
      asked.length = 0
      const got = await c.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE, news: true })
      ok(got === LG.TERMS_VERSION, 'resolves the version kept')
      ok(eq(asked.map((a) => [a.method, a.path, a.bearer]), [['POST', '/account/terms', 'TOKEN']]), 'one call, as this session')
      ok(eq(asked[0].body, { version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE, client: 'web', news: true }), 'the version and date the app showed, from the web, with the choice')
      ok(c.termsAtLaunch === LG.TERMS_VERSION && eq(c.terms, { accepted: LG.TERMS_VERSION }) && !T.termsDue(c.termsAtLaunch), 'the gate’s copy moves: no longer due')
      ok(eq(c.email, { held: false, news: true }), 'the choice is known at once')
      ok(emitted >= 1, 'and the app is told')
      ok(eq(JSON.parse(local.getItem(`tracker-backend-profile-${ME}`)).terms, { accepted: LG.TERMS_VERSION }), 'the cache has it')

      asked.length = 0
      await c.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE })
      ok(!('news' in asked[0].body), 'no choice offered: none sent')

      // Not kept: nothing changes.
      session = { capabilities: { terms: true }, terms: { accepted: 0 } }
      const d = await start()
      for (const [name, answer, status] of [
        ['a 503', { status: 503, body: { error: 'not_configured' } }, 503],
        ['a 400', { status: 400, body: { error: 'BAD_REQUEST' } }, 400],
        ['a 200 that isn’t ours', { status: 200, body: { hello: 'world' } }, 0],
        ['no network', new Error('Failed to fetch'), 0],
      ]) {
        account = { 'POST /account/terms': answer }
        const e = await fails(d.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE }))
        ok(e && e.status === status, `${name}: rejects with status ${status} (${e?.status})`)
        ok(d.termsAtLaunch === 0 && eq(d.terms, { accepted: 0 }), `${name}: still due`)
      }
    })

    await group('client · the address is read, shown and never kept', async () => {
      signIn()
      session = { capabilities: { terms: true, email: true, emailGrant: true }, terms: { accepted: LG.TERMS_VERSION }, email: { held: false, news: false } }
      const c = await start()
      ok(!onDevice().includes('@'), 'nothing like an address on the device to begin with')
      account = { 'GET /account/email': { status: 200, body: { success: true, address: ADDRESS, confirmed: true, news: false, granted: true } } }
      const got = await c.loadEmail()
      ok(eq(got, { address: ADDRESS, confirmed: true, news: false, granted: true }), 'the sheet gets the address')
      ok(eq(c.email, { held: true, news: false }), 'the client keeps only that there is one')
      ok(!onDevice().includes(ADDRESS) && !onDevice().includes('mail.example'), 'the address is nowhere in this device’s storage')
      ok(!JSON.stringify(c.session).includes(ADDRESS), 'nor in the session')

      account = { 'GET /account/email': { status: 200, body: { success: true, address: null, confirmed: null, news: true, granted: false } } }
      ok(eq(await c.loadEmail(), { address: null, confirmed: null, news: true, granted: false }) && eq(c.email, { held: false, news: true }), 'none kept, a sign-in that can’t read one')
      account = { 'GET /account/email': { status: 200, body: { success: true, address: '', news: false } } }
      ok(eq(await c.loadEmail(), { address: null, confirmed: null, news: false, granted: null }), 'an empty answer is no address, and nothing is guessed')

      account = { 'POST /account/email': { status: 200, body: { success: true, news: true } } }
      asked.length = 0
      ok((await c.setEmailNews(true)) === true && eq(asked[0].body, { news: true }) && c.email.news === true, 'the choice: kept, and known')
      account = { 'POST /account/email': { status: 200, body: { success: true, news: false } } }
      ok((await c.setEmailNews(false)) === false && c.email.news === false, 'and taken back')
      asked.length = 0
      await c.setEmailNews('yes')
      ok(eq(asked[0].body, { news: false }), 'only true is a yes')

      account = { 'GET /account/email': { status: 503, body: { error: 'not_configured' } }, 'POST /account/email': new Error('offline') }
      const before = JSON.stringify(c.email)
      const e1 = await fails(c.loadEmail())
      const e2 = await fails(c.setEmailNews(true))
      ok(e1?.status === 503 && e2?.status === 0 && JSON.stringify(c.email) === before, 'a failure rejects, and changes nothing')

      await c.signOut?.().catch(() => {})
      ok(c.terms === null && c.email === null && c.termsAtLaunch === null, 'signed out: nothing of the account is left on the client')
    })

    await group('client · signed out, nothing is asked', async () => {
      m.clear()
      session = {}
      const c = await start()
      asked.length = 0
      for (const call of [() => c.acceptTerms({ version: 1, policyDate: 'x' }), () => c.loadEmail(), () => c.setEmailNews(true)]) {
        const e = await fails(call())
        ok(e && e.status === 0, 'rejects')
      }
      ok(asked.length === 0, 'and the backend hears nothing')
    })
  } finally {
    for (const [k, d] of Object.entries(saved)) {
      if (d) Object.defineProperty(globalThis, k, d)
      else delete globalThis[k]
    }
  }
}

await group('sources · the gate, the pages and the row', () => {
  const root = read('src/app/AppRoot.jsx')
  ok(/if \(phase === 'terms'\) \{[\s\S]*?if \(publicPageOf\(pathname\) === 'legal'\) return <Outlet context=\{HELD\} \/>[\s\S]*?<Lazy screen=\{S\.AcceptTerms\}/.test(root), 'under the gate the legal pages open (no way in), every other address is the terms')
  ok(root.indexOf("if (phase === 'terms')") < root.indexOf("if (phase === 'onboarding') {"), 'drawn before first run')
  ok(/AcceptTerms: \(\) => import\('\.\.\/screens\/terms\/AcceptTerms\.jsx'\)/.test(read('src/app/screens.jsx')), 'its screen is registered')

  const g = read('src/app/gate.js')
  ok(/if \(deletion\?\.flag\) return 'deleting'\n  if \(termsDue\(auth\.termsAccepted\)\) return 'terms'\n  if \(store\.status === 'idle'/.test(g), 'the gate asks after a deletion and before the store’s load')

  const page = read('src/screens/terms/AcceptTerms.jsx')
  ok(/termsWords\(\{ accepted: termsAccepted \?\? 0, email: contact\.offered \}\)/.test(page), 'the screen’s words are the model’s')
  ok(/acceptTerms\(contact\.offered \? \{ news \} : \{\}\)/.test(page), 'the choice is sent only where it was offered')
  ok(/useState\(\(\) => ticked\.has\(did\)\)/.test(page) && !/useState\(true\)/.test(page), 'the news choice starts off')
  ok(/<SignOut /.test(page), 'the way out is Sign out')
  ok(/role="alert"/.test(page) && /termsFailure\(r\.reason\)/.test(page), 'a failure is said')
  ok(/name="accept-terms"/.test(page) && /<h1 /.test(page) && (page.match(/<h1 /g) || []).length === 1, 'one <main>, one h1')
  ok(!/#[0-9a-fA-F]{3,8}\b/.test(read('src/screens/terms/AcceptTerms.module.css')), 'no hex in its styles')

  const legal = read('src/screens/legal/LegalPage.jsx')
  ok(/\|\| \(isAuthenticated && termsDue\(termsAccepted\)\)/.test(legal), 'a legal page opened from the terms leads back to them')

  const auth = read('src/hooks/useAuth.js')
  for (const fn of ['acceptTerms', 'loadEmail', 'setEmailNews']) {
    const at = auth.indexOf(`\nasync function ${fn}(`)
    const body = at < 0 ? '' : auth.slice(at, auth.indexOf('\n}\n', at))
    ok(/mayWrite\(/.test(body) && body.indexOf('mayWrite(') < body.indexOf(`client.${fn}(`), `${fn} asks mayWrite first (architecture rule 17)`)
  }

  const rows = read('src/screens/settings/SettingsRows.jsx')
  ok(/full && contact\.offered \? \{ id: 'email', group: 'account', title: EMAIL_WORDS\.title, value: emailRowValue\(contact\), \.\.\.opens\('email'\) \} : null/.test(rows), 'the Email row: Settings only, only where the backend keeps addresses')
  ok(/\{full && <EmailSheet open=\{sheet === 'email'\} onClose=\{close\} \/>\}/.test(rows), 'and opens its sheet')
  const sheet = read('src/screens/settings/EmailSheet.jsx')
  ok(/emailSheetWords\(email, oauthClient\?\.issuer\)/.test(sheet) && /EMAIL_WORDS\.newsFailed/.test(sheet), 'the sheet’s words are the model’s')
  const hook = read('src/hooks/useEmailSettings.js')
  ok(/setState\(CHECKING\)/.test(hook) && !/localStorage|sessionStorage|indexedDB/.test(hook + sheet), 'the address is asked for each time, and stored nowhere')

  const client = read('oauth-client-backend.js')
  const write = client.slice(client.indexOf('_writeProfile(did'), client.indexOf('_writeProfile(did') + 900)
  ok(/terms: this\.terms, email: this\.email/.test(write) && !/address/.test(write), 'the profile cache holds the two flags, never an address')
})

await group('policy · the pages say what is kept', () => {
  const all = (doc) => doc.flatMap(([, x]) => x).join('\n')
  const privacy = all(LG.PRIVACY)
  const terms = all(LG.TERMS)
  for (const line of [
    '**Accepting the terms:** when you accept the [[terms|/terms]] and this policy in the app, we keep your account ID, which version you accepted and its date, when you accepted it, and which app you were using.',
    '**Email address:** if your account host gives us the email address on your account when you sign in',
    'We read it again each time you sign in or open Email in Settings, so to change it, change it with your account host.',
    'We send tips and news about {app} only if you ask for them, when you accept the terms or in Settings under Email, and you can stop them there at any time.',
    'Your address isn’t public, isn’t saved in your account’s records and isn’t kept on your device.',
    'Turn tips and news by email on or off in Settings, under Email. To have us stop keeping your address at all, ask through the [[Contact page|/contact]].',
    '**Your email address, and that you accepted the terms:** until you delete your {app} data. Signing out doesn’t remove them.',
    'Where we rely on your consent, such as reminders and news by email, you can withdraw it at any time.',
  ])
    ok(privacy.includes(line), `the policy lost “${line.slice(0, 70)}…”`)
  ok(terms.includes('By accepting them in the app, or by using {app}, you agree to these terms'), 'the terms say how they are accepted')
  ok(terms.includes('For an important change, the app asks you to accept the new terms before you carry on.'), 'and what a change does')
  ok(terms.includes('within 30 days of first accepting these terms'), 'the 30 days count from the first acceptance, which the server keeps')
  ok(!/—/.test(privacy + terms), 'no em dash in either page')
  ok(/^[A-Z][a-z]+ \d{1,2}, \d{4}$/.test(LG.POLICY_DATE) && LG.POLICY_DATE.length <= 40, `the date is one the server takes (${LG.POLICY_DATE})`)
})

if (failures.length) {
  console.error(`check-terms: ${failures.length} failed, ${passed} passed`)
  for (const f of failures) console.error(`  ✗ ${f}`)
  process.exit(1)
}
console.log(`check-terms: ${passed} checks passed`)
