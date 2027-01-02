#!/usr/bin/env node
// Accepting the terms (D-40), and what the terms step and the app say about
// the account's email address (D-41): the web's side. The server's is
// backend/scripts/check-account-terms.mjs; the scope words, the email
// service's answers and the sending are scripts/check-oauth-scopes.mjs's.
//
//   node scripts/check-terms.mjs
//
//   utils/terms.js       when the terms are due, every word of the terms
//                        screen, the newsletter's tick among them
//   app/gate.js          where the 'terms' phase sits (its cases are in
//                        check-shell's "gate · gatePhase")
//   oauth-client-backend the session answer's `terms` and `email`, what this
//                        launch was told (the gate reads only that), the one
//                        call, and that an address is never kept on the
//                        device, against a fake backend
//   the sources          the legal pages open under the gate and lead back,
//                        the two email rows are Settings' alone and only
//                        where an address is kept, nothing of an account on
//                        its way out is read or saved, the screens take their
//                        words from the models, the policy says what is kept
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
const Y = await load('src/utils/youSettings.js')
const { APP_NAME } = await load('src/constants/app.js')

await group('terms · the words stay out of the app’s first file', () => {
  for (const f of ['src/app/nav.js', 'src/hooks/useAuth.js', 'src/utils/terms.js', 'src/utils/pagePreview.js']) ok(!/from '[^']*constants\/legal\.js'/.test(read(f)), `${f} asks constants/legalFacts.js, not every word of the legal pages`)
})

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
  ok(withEmail.news === null, 'no address kept for this account: nowhere to send a newsletter, so no tick')
  const held = T.termsWords({ accepted: 0, email: true, held: true })
  ok(held.news === `Also email me the newsletter: tips and news about ${APP_NAME}` && held.email === withEmail.email, 'an address kept: the one choice, by the name Settings gives it')
  ok(T.termsWords({ accepted: 0, email: false, held: true }).news === null, 'a backend that keeps no addresses offers none, whatever else it says')
  ok(eq(T.termsWords(), first), 'no arguments: the first time, no email')
  ok(eq(T.TERMS_LINKS.map((l) => [l.id, l.href]), [['terms', LG.TERMS_PATH], ['privacy', LG.PRIVACY_PATH]]), 'the two links')
  for (const l of T.TERMS_LINKS) ok(first.read.includes(`{${l.id}}`) && again.read.includes(`{${l.id}}`), `the sentence has a place for ${l.id}`)
  ok(T.termsFailure('offline') !== T.termsFailure('failed') && /connection/.test(T.termsFailure('offline')) && /Try again/.test(T.termsFailure('failed')), 'not kept: offline says so, anything else says try again')
  ok(T.termsFailure() === T.termsFailure('failed'), 'no reason: the plain one')
})

await group('email · the two rows’ sheets', () => {
  const news = Y.emailNewsChoices()
  const notify = Y.emailNotificationChoices()
  ok(eq(news.map((c) => [c.value, c.title]), [['on', 'On'], ['off', 'Off']]) && eq(notify.map((c) => [c.value, c.title]), [['on', 'On'], ['off', 'Off']]), 'On and Off for each')
  ok(/newsletter/.test(news[0].description) && /tips/.test(news[0].description), 'the newsletter says what it brings, tips among it')
  ok(/about your account/.test(news[1].description), 'off still says we may write about the account')
  ok(/as well as in the app/.test(notify[0].description) && /stay in the app/.test(notify[1].description), 'email notifications: beside the app’s own, or only there')
  ok(Y.emailSheetWords('a@b.example') === 'Sent to a@b.example, the address your account host shares with us. Change it with your account host.', 'the sheet names the address and where to change it')
  ok(Y.emailSheetWords(null) === '' && Y.emailSheetWords('') === '', 'no address: nothing said')
})

await group('words · none of the marks the copy rules forbid', () => {
  const all = [
    ...Object.values(T.termsWords({ accepted: 0, email: true, held: true })),
    ...Object.values(T.termsWords({ accepted: 1, email: true, held: true })),
    T.termsFailure('offline'),
    T.termsFailure('failed'),
    ...Y.emailNewsChoices().flatMap((c) => [c.title, c.description]),
    ...Y.emailNotificationChoices().flatMap((c) => [c.title, c.description]),
    Y.emailSheetWords('a@b.example'),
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

  // The backend: what /oauth/session says, and what /account/terms does.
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
      session = { capabilities: { terms: true, email: true }, terms: { accepted: 0 }, email: { held: true, news: true, email: ADDRESS, address: ADDRESS } }
      let c = await start()
      ok(c.termsAtLaunch === 0, 'online: told')
      const profile = JSON.parse(local.getItem(`tracker-backend-profile-${ME}`))
      ok(eq(profile.terms, { accepted: 0 }) && eq(profile.email, { held: true }), 'the profile cache keeps what was said: that one is held, and nothing more')
      ok(!onDevice().includes(ADDRESS) && !onDevice().includes('mail.example'), 'an address a backend sent by mistake is nowhere in this device’s storage')
      session = new Error('offline')
      c = await start()
      ok(c.session?.did === ME && eq(c.terms, { accepted: 0 }) && eq(c.email, { held: true }), 'offline: the cached answer is there to read…')
      ok(c.termsAtLaunch === null && !T.termsDue(c.termsAtLaunch), '…but this launch wasn’t told, so nothing is due')
    })

    await group('client · accepting', async () => {
      signIn()
      session = { capabilities: { terms: true, email: true }, terms: { accepted: 0 }, email: { held: true } }
      const c = await start()
      let emitted = 0
      c.onChange(() => emitted++)
      account = { 'POST /account/terms': { status: 200, body: { success: true, accepted: LG.TERMS_VERSION, news: true } } }
      asked.length = 0
      const got = await c.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE, news: true })
      ok(got === LG.TERMS_VERSION, 'resolves the version kept')
      ok(eq(asked.map((a) => [a.method, a.path, a.bearer]), [['POST', '/account/terms', 'TOKEN']]), 'one call, as this session')
      ok(eq(asked[0].body, { version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE, client: 'web', news: true }), 'the version and date the app showed, from the web, with the newsletter’s tick')
      ok(c.termsAtLaunch === LG.TERMS_VERSION && eq(c.terms, { accepted: LG.TERMS_VERSION }) && !T.termsDue(c.termsAtLaunch), 'the gate’s copy moves: no longer due')
      ok(eq(c.email, { held: true }) && !onDevice().includes('"news"'), 'the choice itself is the server’s to keep: nothing of it on the device')
      ok(emitted >= 1, 'and the app is told')
      ok(eq(JSON.parse(local.getItem(`tracker-backend-profile-${ME}`)).terms, { accepted: LG.TERMS_VERSION }), 'the cache has it')

      asked.length = 0
      await c.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE })
      ok(!('news' in asked[0].body), 'no tick: nothing sent about the newsletter')
      asked.length = 0
      await c.acceptTerms({ version: LG.TERMS_VERSION, policyDate: LG.POLICY_DATE, news: false })
      ok(!('news' in asked[0].body), 'an unticked box turns nothing off: nothing sent')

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

    await group('client · signing out leaves nothing of the terms or the email', async () => {
      signIn()
      session = { capabilities: { terms: true, email: true }, terms: { accepted: LG.TERMS_VERSION }, email: { held: true } }
      const c = await start()
      ok(eq(c.email, { held: true }) && typeof c.loadEmail === 'undefined' && typeof c.setEmailNews === 'undefined', 'the client knows one is held, and has no call that reads the address')
      await c.signOut?.().catch(() => {})
      ok(c.terms === null && c.email === null && c.termsAtLaunch === null, 'signed out: nothing of the account is left on the client')
    })

    await group('client · signed out, nothing is asked', async () => {
      m.clear()
      session = {}
      const c = await start()
      asked.length = 0
      const e = await fails(c.acceptTerms({ version: 1, policyDate: 'x' }))
      ok(e && e.status === 0, 'rejects')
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
  ok(/termsWords\(\{ accepted: termsAccepted \?\? 0, email: contact\.offered, held: contact\.held \}\)/.test(page), 'the screen’s words are the model’s')
  ok(/acceptTerms\(words\.news && news \? \{ news: true \} : \{\}\)/.test(page), 'the tick is sent only where it was offered, and only as a yes')
  ok(/useState\(\(\) => ticked\.has\(did\)\)/.test(page) && !/useState\(true\)/.test(page), 'the newsletter’s tick starts off')
  ok(/<SignOut /.test(page), 'the way out is Sign out')
  ok(/role="alert"/.test(page) && /termsFailure\(r\.reason\)/.test(page), 'a failure is said')
  ok(/name="accept-terms"/.test(page) && /<h1 /.test(page) && (page.match(/<h1 /g) || []).length === 1, 'one <main>, one h1')
  ok(!/#[0-9a-fA-F]{3,8}\b/.test(read('src/screens/terms/AcceptTerms.module.css')), 'no hex in its styles')

  const legal = read('src/screens/legal/LegalPage.jsx')
  ok(/\|\| \(isAuthenticated && termsDue\(termsAccepted\)\)/.test(legal), 'a legal page opened from the terms leads back to them')

  const auth = read('src/hooks/useAuth.js')
  {
    const at = auth.indexOf('\nasync function acceptTerms(')
    const body = at < 0 ? '' : auth.slice(at, auth.indexOf('\n}\n', at))
    ok(/mayWrite\(/.test(body) && body.indexOf('mayWrite(') < body.indexOf('client.acceptTerms('), 'acceptTerms asks mayWrite first (architecture rule 17)')
  }
  ok(!/loadEmail|setEmailNews/.test(auth), 'the auth hook reads no address')

  const rows = read('src/screens/settings/SettingsRows.jsx')
  ok(/email\?\.email \? \{ id: 'emailNews', group: 'account', title: 'Email newsletter', value: onOffWord\(email\.news\), \.\.\.opens\('emailNews'\) \} : null/.test(rows), 'Email newsletter: Settings only, only where an address is kept')
  ok(/email\?\.email \? \{ id: 'emailNotify', group: 'account', title: 'Email notifications', value: onOffWord\(email\.notifications\), \.\.\.opens\('emailNotify'\) \} : null/.test(rows), 'Email notifications: the same')
  ok(/useEmailChoices\(\{ enabled: true \}\)/.test(rows) && !/useEmailChoices|SettingsRows/.test(read('src/screens/you/You.jsx')), 'the address is read only where the rows are shown: Settings, never You')
  ok(/description=\{emailSheetWords\(email\.email\)\}[\s\S]*?options=\{emailNewsChoices\(\)\}/.test(rows) && /options=\{emailNotificationChoices\(\)\}/.test(rows), 'the sheets’ words are the model’s')
  const hook = read('src/hooks/useEmailChoices.js')
  const service = read('src/services/emailService.js')
  ok(!/localStorage|sessionStorage|indexedDB|document\.cookie/.test(hook + service), 'the address is held in memory only, stored nowhere')
  ok(/if \(!enabled \|\| !isAuthenticated \|\| !did \|\| !mayWrite\(did\)\) \{/.test(hook), 'nothing is read where it isn’t shown, signed out, or for an account on its way out')
  ok(/if \(live && r\.ok && mayWrite\(did\)\)/.test(hook), 'asked again once the read lands')
  {
    const at = hook.indexOf('async (key, on) => {')
    const body = hook.slice(at, hook.indexOf('[state, oauthClient, did]', at))
    ok(body.indexOf('mayWrite(did)') > 0 && body.indexOf('mayWrite(did)') < body.indexOf('saveEmailChoices('), 'a choice asks mayWrite before it saves (architecture rule 17)')
    ok(body.lastIndexOf('mayWrite(did)') > body.indexOf('await saveEmailChoices('), 'and again after the wait')
  }

  const client = read('oauth-client-backend.js')
  const write = client.slice(client.indexOf('_writeProfile(did'), client.indexOf('_writeProfile(did') + 900)
  ok(/terms: this\.terms, email: this\.email/.test(write) && !/address/.test(write), 'the profile cache holds the two flags, never an address')
  ok(/this\.email = data\.email && typeof data\.email === 'object' \? \{ held: data\.email\.held === true \} : null/.test(client), 'and of the email only whether one is held')
})

await group('policy · the pages say what is kept', () => {
  const all = (doc) => doc.flatMap(([, x]) => x).join('\n')
  const privacy = all(LG.PRIVACY)
  const terms = all(LG.TERMS)
  for (const line of [
    '**Accepting the terms:** when you accept the [[terms|/terms]] and this policy in the app, we keep your account ID, which version you accepted and its date, when you accepted it, and which app you were using.',
    '**Email address:** when you sign in, {app} asks your account host for the email address on your account, and your account host shows that request on its sign-in screen.',
    'If it gives us the address, we keep it with your account ID, along with whether your account host says it’s confirmed',
    'We don’t show it to anyone, put it in your account’s records, keep it on your device or sell it.',
    'We update it each time you sign in, and remove it if your account no longer has one. To change it, change it with your account host.',
    '**Newsletter and email notifications:** both are off until you turn them on, in Settings or, for the newsletter, when you accept the terms.',
    'we send you at most one email a day listing the notifications you’d otherwise see only in the app',
    'We send either one only if your account host says your address is confirmed.',
    'You can turn either off in Settings at any time, or with the unsubscribe link in every one of these emails.',
    'We email you our newsletter or notifications only if you turn them on, and you can turn them off at any time.',
    '**Resend** sends our emails. When we email you, it gets your address and the email’s contents',
    'To have us stop keeping your address at all, ask through the [[Contact page|/contact]]: we delete it and don’t keep it again.',
    '**That you accepted the terms:** until you delete your {app} data.',
    '**Email address and email choices:** until you ask us to delete them, delete your {app} data, or your account no longer has an address. Signing out doesn’t remove them.',
    'Where we rely on your consent, such as reminders, the newsletter and email notifications, you can withdraw it at any time.',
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
