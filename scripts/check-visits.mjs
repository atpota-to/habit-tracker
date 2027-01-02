// Counting visits (D-52): what Vercel Web Analytics is told, and where.
//
//   utils/visits.js   an address as the kind of page it is, over the app's
//                     own route table and react-router's matcher: nothing of
//                     a real address is sent (no handle, DID, record key,
//                     private space, query or fragment; the session a
//                     sign-in comes back with least of all), an address no
//                     route matches is one fixed word, a change to the query
//                     alone isn't a second visit, and whatever can't be
//                     worked out isn't sent
//   app/visits.js     only at the app's own address, every event through
//                     that filter, asked for after the page has loaded; the
//                     one file that imports @vercel/analytics
//   the pages         index.html and the share page send only the site as
//                     the referrer, to this site too
//   the policy        says visits are counted, and no longer that there are
//                     no analytics
//
//   node scripts/check-visits.mjs
//
// Shaped like check-shell.mjs: ok(cond, what) inside group(name, fn), a final
// count, exit 1 on any failure.
import path from 'node:path'
import { readdirSync, readFileSync } from 'node:fs'
import { fileURLToPath, pathToFileURL } from 'node:url'
import { matchRoutes } from 'react-router-dom'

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
const eq = (a, b, what) => ok(JSON.stringify(a) === JSON.stringify(b), `${what}: ${JSON.stringify(a)}`)

const V = await load('src/utils/visits.js')
const { APP_ORIGIN } = await load('src/constants/app.js')
const LG = await load('src/constants/legal.js')

// The route table's own paths, read from its source (it is JSX): every
// `path: '…'` and every legacy redirect, under the root, as the router has them.
const table = read('src/app/routes.jsx')
const paths = [...table.matchAll(/\bpath: '([^']+)'/g)].map((m) => m[1]).filter((p) => p !== '/')
const legacy = [...table.matchAll(/^\s+\['([^']+)', '\/[^']*'\],$/gm)].map((m) => m[1])
const routes = [{ path: '/', children: [{ index: true }, ...[...paths, ...legacy].map((p) => ({ path: p }))] }]
const patternFor = (pathname) => {
  const matches = matchRoutes(routes, pathname)
  return matches ? V.pagePattern(matches.map((m) => m.route.path)) : null
}
const SITE = APP_ORIGIN
const counted = (address) => V.countedUrl(SITE + address, patternFor)

const DID = 'did:plc:z72i7hdynmk6r22z27h6tvur'
const HANDLE = 'mira.bsky.social'
const SECRETS = [DID, encodeURIComponent(DID), HANDLE, '3lf2abcxyz22', 'evening', 'sekret-token', 'app.ethogram', 'self', '?', '#', '%']

await group('utils/visits.js · a pattern from the routes matched', () => {
  ok(paths.length > 30 && paths.includes('profile/:actor/:nsid/:rkey/*') && paths.includes('space/:authority/:type/:skey/:did/:nsid/:rkey/*') && legacy.includes('feed/*'), `the route table was read: ${paths.length} paths, ${legacy.length} redirects`)
  eq(V.pagePattern(['/', 'profile/:actor']), '/profile/[actor]', 'a part that varies is its name')
  eq(V.pagePattern(['/', undefined, undefined, undefined]), '/', 'the index route is /')
  eq(V.pagePattern(['/', 'trackers/new/*']), '/trackers/new/[...]', 'a splat is [...]')
  eq(V.pagePattern(['/', ':a?/b']), '/[a]/b', 'an optional part too')
  eq(V.pagePattern(null), '/', 'nothing matched by name is /')
  eq(V.OTHER_PAGE, '/[...]', 'what no route matches is counted as')
})

await group('utils/visits.js · an address is counted as the kind of page, never itself', () => {
  const cases = [
    ['/', '/'],
    ['/?ref=' + HANDLE, '/'],
    [`/sign-in?signin=abc&session=sekret-token&did=${encodeURIComponent(DID)}`, '/sign-in'],
    ['/create-account', '/create-account'],
    ['/trackers/board?board=3lf2abcxyz22', '/trackers/board'],
    ['/trackers/insights?scope=private&period=week&at=2027-01-01', '/trackers/insights'],
    ['/friends/groups?group=' + encodeURIComponent(`at:space/${DID}/app.ethogram.group/3lf2abcxyz22`), '/friends/groups'],
    ['/friends/groups/members?group=longrun.sample.org', '/friends/groups/members'],
    ['/friends/groups/requests?group=longrun.sample.org', '/friends/groups/requests'],
    [`/profile/${HANDLE}`, '/profile/[actor]'],
    [`/profile/${DID}/followers`, '/profile/[actor]/[tab]'],
    ['/profile/edit', '/profile/edit'],
    [`/profile/${HANDLE}/app.ethogram.number/3lf2abcxyz22`, '/profile/[actor]/[nsid]/[rkey]/[...]'],
    [`/profile/${HANDLE}/app.ethogram.number/3lf2abcxyz22/edit/goal`, '/profile/[actor]/[nsid]/[rkey]/[...]'],
    [`/space/${DID}/app.ethogram.personal/self/${DID}/app.ethogram.dataset/3lf2abcxyz22/history`, '/space/[authority]/[type]/[skey]/[did]/[nsid]/[rkey]/[...]'],
    [`/challenge/${DID}/3lf2abcxyz22`, '/challenge/[did]/[rkey]'],
    [`/activity/${DID}/3lf2abcxyz22#reply`, '/activity/[did]/[rkey]'],
    ['/check-in/evening/done', '/check-in/[id]/done'],
    ['/check-ins/evening', '/check-ins/[id]'],
    ['/trackers/new/details?kind=auto', '/trackers/new/[...]'],
    ['/settings/delete-account', '/settings/delete-account'],
    ['/privacy', '/privacy'],
    [`/no/such/page/${HANDLE}?session=sekret-token`, '/[...]'],
    ['/feed/sekret-token', '/feed/[...]'],
  ]
  for (const [address, pattern] of cases) {
    const got = counted(address)
    ok(got === SITE + pattern, `${address} is ${pattern}: ${got}`)
    const rest = String(got).slice(SITE.length)
    ok(SECRETS.every((s) => !rest.includes(s)), `and carries nothing of the address: ${rest}`)
  }
  eq(V.countedUrl('not an address', patternFor), null, 'an address that can’t be read is not counted')
  eq(V.countedUrl(SITE + '/x', () => null), SITE + '/[...]', 'no route: the one word')
})

await group('utils/visits.js · the filter every event passes', () => {
  const send = V.visitFilter(patternFor)
  const view = (address) => send({ type: 'pageview', url: SITE + address })
  eq(view(`/profile/${HANDLE}`), { type: 'pageview', url: `${SITE}/profile/[actor]` }, 'a page view goes out under its pattern')
  eq(view(`/profile/${HANDLE}?tab=x`), null, 'the same page with another query isn’t a second visit')
  eq(view(`/profile/${DID}`), { type: 'pageview', url: `${SITE}/profile/[actor]` }, 'another page of the same kind is')
  eq(view('/trackers/board'), { type: 'pageview', url: `${SITE}/trackers/board` }, 'and the next page')
  eq(view('/trackers/board?board=3lf2abcxyz22'), null, 'a board picked isn’t one')
  eq(view(`/profile/${DID}`), { type: 'pageview', url: `${SITE}/profile/[actor]` }, 'going back is')
  eq(send({ type: 'event', url: `${SITE}/profile/${DID}?session=sekret-token` }), { type: 'event', url: `${SITE}/profile/[actor]` }, 'any other event is sent under the pattern too')
  eq(send({ type: 'pageview', url: '::' }), null, 'an address that can’t be read: nothing is sent')
  eq(send({ type: 'pageview' }), null, 'no address: nothing is sent')
  const broken = V.visitFilter(() => {
    throw new Error('no')
  })
  eq(broken({ type: 'pageview', url: SITE + '/' }), null, 'a matcher that fails: nothing is sent')
})

await group('utils/visits.js · only at the app’s own address', () => {
  ok(V.countsVisits(APP_ORIGIN, APP_ORIGIN), 'the app’s address')
  for (const origin of ['http://localhost:3000', 'http://127.0.0.1:4173', 'https://habit-tracker-git-main-atpotato.vercel.app', 'https://www.ethogram.app', 'https://ethogram.app.evil.example', '', null, undefined]) {
    ok(!V.countsVisits(origin, APP_ORIGIN), `not at ${origin}`)
  }
})

await group('app/visits.js · how it is asked for', () => {
  const code = read('src/app/visits.js')
  const gate = code.indexOf('!countsVisits(window.location.origin, HERE)) return')
  const asked = code.indexOf("import('@vercel/analytics')")
  ok(gate > 0 && asked > gate, 'nothing is loaded before the address is the app’s own')
  ok(/const HERE = String\(import\.meta\.env\.VITE_APP_URL \|\| APP_ORIGIN\)/.test(code), 'the app’s address is APP_ORIGIN, or the build’s own')
  ok(/inject\(\{ mode: 'production', beforeSend: visitFilter\(patternFor\) \}\)/.test(code), 'every event passes the filter, and the script is this site’s own (never the debug one from another host)')
  ok(/matchRoutes\(routes, pathname\)/.test(code) && /pagePattern\(matches\.map\(\(m\) => m\.route\.path\)\)/.test(code), 'the pattern is the route table’s')
  ok(/whenQuiet\(\(\) => \{\s+import\('@vercel\/analytics'\)/.test(code) && /addEventListener\('load', idle, \{ once: true \}\)/.test(code), 'asked for once the page has loaded, and idle')
  ok(/\.catch\(\(\) => \{\}\)/.test(code), 'a failure is nothing')
  ok(!/\btrack\b\(|pageview\(/.test(code), 'no event of our own')
  ok(!/identify|enableCookie|\bva\(/.test(code), 'and nothing that has Vercel’s script keep an id or set a cookie')
  const main = read('src/main.jsx')
  ok(/import \{ countVisits \} from '\.\/app\/visits\.js'/.test(main) && /\ncountVisits\(routes\)\n/.test(main), 'main.jsx starts it, over the one route table')

  const walk = (dir) => readdirSync(path.join(ROOT, dir), { withFileTypes: true }).flatMap((e) => (e.isDirectory() ? walk(`${dir}/${e.name}`) : /\.(jsx?|mjs)$/.test(e.name) ? [`${dir}/${e.name}`] : []))
  const users = ['src', 'api', 'og'].flatMap(walk).concat('oauth-client-backend.js').filter((f) => /@vercel\/analytics|_vercel\/insights|window\.va\b/.test(read(f)))
  eq(users, ['src/app/visits.js'], 'the one file that touches Vercel’s analytics')
  ok(JSON.parse(read('package.json')).dependencies['@vercel/analytics'], 'the package is a dependency')
})

await group('the pages · only the site is named as the referrer', () => {
  ok(read('index.html').includes('<meta name="referrer" content="strict-origin" />'), 'index.html')
  ok(read('api/share.js').includes('<meta name="referrer" content="strict-origin">'), 'the share page, which leads into the app')
})

await group('the policy · says visits are counted', () => {
  const privacy = LG.PRIVACY.flatMap(([, x]) => x).join('\n')
  for (const line of [
    'We don’t sell your data, show ads or use advertising trackers. In a browser, we count visits without cookies: the kind of page that was opened, never whose it is or who you are.',
    'In a browser, it also counts visits for us with Vercel Web Analytics, which sets no cookies.',
    'it’s told the kind of page, such as “a profile” or “Settings”, and never the page’s address, so not whose profile or which tracker.',
    'We don’t give it your account ID.',
    'The iPhone and iPad app counts nothing.',
  ]) {
    ok(privacy.includes(line), `the policy lost “${line.slice(0, 70)}…”`)
  }
  ok(!/(don’t|never) use analytics|or use analytics/i.test(privacy), 'and no longer says there are no analytics')
})

console.log(`check-visits: ${passed} passed, ${failures.length} failed`)
if (failures.length) {
  for (const f of failures) console.error(`  FAIL ${f}`)
  process.exit(1)
}
