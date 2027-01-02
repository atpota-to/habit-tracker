// What a group may not be called where its address is under our domain (D-48):
// the rules (group-host/names.cjs, and the backend's copy of it), the calls
// they are asked of, the settings that name the same things, and the gate that
// asks them on the droplet (group-host/gate.cjs) in front of a host in memory.
// And who may start a group there (D-73), as the gate asks our app's server:
// every way onto the host, who is asking, and no way past the count.
//
//   node scripts/check-group-names.mjs
//
// With names after it, it says what each would get, as an address and as a
// name, and checks nothing else:
//
//   node scripts/check-group-names.mjs run-club "Support Team"

import { createRequire } from 'node:module'
import { spawnSync } from 'node:child_process'
import { readFileSync } from 'node:fs'
import http from 'node:http'
import net from 'node:net'
import { fileURLToPath } from 'node:url'
import { addressProblem, suggestAddress } from '../src/utils/atgroups.js'

const require = createRequire(import.meta.url)
const { checkAddress, checkName, checkCall, CALLS, STARTS, RESERVED } = require('../group-host/names.cjs')
const { createGate } = require('../group-host/gate.cjs')
const read = (path) => readFileSync(new URL(`../${path}`, import.meta.url), 'utf8')

const asked = process.argv.slice(2)
if (asked.length) {
  const say = (why) => (why ? `no, ${why.reason}` : 'yes')
  for (const text of asked) {
    const label = addressProblem(text) ? suggestAddress(text) : text
    console.log(`${text}\n  address ${label || '(none)'}: ${say(checkAddress(label))}\n  name: ${say(checkName(text))}`)
  }
  process.exit(0)
}

let passed = 0
let failed = 0
async function check(name, fn) {
  try {
    await fn()
    passed++
    console.log(`ok    ${name}`)
  } catch (e) {
    failed++
    console.log(`FAIL  ${name}\n      ${e.message}`)
  }
}
const eq = (a, b, msg = '') => {
  const x = JSON.stringify(a)
  const y = JSON.stringify(b)
  if (x !== y) throw new Error(`${msg}${msg ? ': ' : ''}expected ${y}, got ${x}`)
}
const ok = (v, msg = 'expected true') => {
  if (!v) throw new Error(msg)
}
const words = (text) => text.split(/\s+/).filter(Boolean)
/** Every one of `list` gets `want` (a reason, or null for allowed); says all that don't. */
const all = (rule, list, want) => {
  const wrong = list.map((t) => [t, rule(t)?.reason ?? null]).filter(([, got]) => got !== want)
  ok(!wrong.length, `expected ${want ?? 'allowed'}: ${wrong.map(([t, got]) => `${t} (${got ?? 'allowed'})`).join(', ')}`)
}

// ---- addresses ----

await check('addresses people would want, and get', () => {
  all(
    checkAddress,
    words(`
      run-club longrun walkers couch-to-5k c25k 5k-runners 100-days 100daysofcode the-5am-club morning-pages book-club
      no-sugar sober-october meditation-daily yoga-with-friends thesis-support adhd-support grief-support
      cancer-support recovery-support support-group accountability-buddies sketch-daily inktober nanowrimo choir
      budgeting no-spend open-source web-devs new-parents central-park-runners uk-runners flat-12b class-of-2027
      community-garden habit-trackers our-group my-group trust-the-process safety-first live-music chat-club
    `),
    null,
  )
})

await check('ordinary words with a refused one in them', () => {
  all(
    checkAddress,
    words(`
      scunthorpe scunthorpe-runners hancock peacocks cockatoos moby-dick dickens-readers classics bass-players grassroots
      glassblowers embassy assassins-creed massage therapist therapists grape-growers drapers scrapers parapet titans
      titmice constitution shiitake canal analysts analogue cucumbers document-club circumference magna-cum-laude
      niger nigeria nigerian-runners night-owls spice-girls conspicuous pakistan raccoon raccoons cocoon tycoon
      chinkapin knights pedometer pedalers pedagogy paediatrics retardant nazareth ashkenazi whoreson homework
      essex-runners middlesex-walkers rappers signing-choir payday-savers bankers staffordshire badminton modular
      spices theirs irish logistics blogging paying-it-forward accounting food-bank helping-hands self-help ethology
    `),
    null,
  )
})

await check('what a company makes is a fine thing to do together', () => {
  all(
    checkAddress,
    words(`
      strava-runners apple-picking duolingo-spanish letterboxd-fans goodreads-refugees garmin-runners bluesky-runners
      amazon-rainforest quit-instagram no-netflix netflix-free tiktok-detox visa-runners nhs-runners
    `),
    null,
  )
})

await check('getting through something is not the thing', () => {
  all(checkAddress, words('quit-porn no-porn porn-recovery rape-crisis-volunteers incest-survivors'), null)
  all(checkAddress, words('porn free-porn pornhub p0rn rape rape-club incest'), 'offensive')
})

await check('slurs, hate, sex, harm, and swearing in an address', () => {
  all(
    checkAddress,
    words(`
      niggers nigg3r n1gger n-i-g-g-e-r niggger the-niggers faggots f4ggot kike hitler hitl3r heil-hitler neo-nazi nazis
      white-power white-pride kkk 1488 88-1488 kill-all-jews gas-the-jews kill-yourself kys hentai sluts s-l-u-t whores
      milfs sex-cam livesex send-nudes child-porn childporn csam pedo pedos pedophiles loli-con jailbait pro-ana thinspo
      thinspiration trannies retards fuck fuck-you fuuuck f-u-c-k the-fuckers shit shitposters bullshit cunts bitches
    `),
    'offensive',
  )
})

await check('ours, and anything official', () => {
  all(
    checkAddress,
    words(`
      ethogram ethograms my-ethogram etho-gram eth0gram ethogram-help ethogram-runners ethograrn www api ns1 groups mail
      autodiscover mta-sts support support24 the-support support-team help-center admin admins mod-team staff official
      account-verify verify-your-account password-reset resetpassword sign-in signin log-in l0gin secure-login
      accountlogin login-page tech-support customer-service official-birders
    `),
    'official',
  )
})

await check('an admin of ours may use what is kept for us, and nothing else that is refused (D-83)', () => {
  const ours = { ours: true }
  all((t) => checkAddress(t, ours), words('community support ethogram ethogram-news my-ethogram official-birders account-verify paypal-help run-club'), null)
  all((t) => checkName(t, ours), ['Ethogram Support', 'Support Team', 'Account Security', 'PayPal Support', 'Run Club'], null)
  // Somewhere of ours already, and another alphabet's letters.
  all((t) => checkAddress(t, ours), words('www api groups dashboard xn--pypal-4ve'), 'official')
  all((t) => checkAddress(t, ours), words('ethogram-nazis fuck-support kill-yourself'), 'offensive')
  all((t) => checkName(t, ours), ['Ethogram Nazis', 'n1gger support'], 'offensive')
  all((t) => checkAddress(t, ours), words('a -ab ab_c'), 'shape')
  const call = (handle, displayName, by) => checkCall(STARTS[0], { handle, displayName }, by)?.field ?? null
  eq([call('community.groups.test', 'Ethogram Support'), call('community.groups.test', 'Ethogram Support', ours), call('community.groups.test', 'Nazis', ours)], ['address', null, 'name'])
})

await check('a company’s name alone, or on a desk of its own', () => {
  all(
    checkAddress,
    words(`
      paypal pay-pal paypa1 paypal-support paypal-verify apple-support icloud-login google-security g00gle
      rnicrosoft-support amazon-refunds bankofamerica metamask-wallet coinbase bluesky bluesky-team bsky atproto irs
      irs-refund irs-gov usps-delivery fedex-tracking royal-mail nhs openai claim-airdrop airdrop crypto-giveaway
      gift-cards free-gift-cards free-bitcoin seed-phrase
    `),
    'official',
  )
})

await check('the shape of one, and no other alphabet in disguise', () => {
  all(checkAddress, ['', 'ab', '-crew', 'crew-', 'a b c', 'crew.club', 'crew_club', 'café', 'x'.repeat(64), null, undefined], 'shape')
  eq(checkAddress('x'.repeat(63)), null)
  eq(checkAddress('Run-Club'), null, 'the host lowercases one')
  // xn--thogram-4of is "еthogram" with a Cyrillic е.
  all(checkAddress, ['xn--thogram-4of', 'ab--cd'], 'official')
})

// ---- names ----

await check('names people would want, and get', () => {
  all(
    checkName,
    [
      'Run Club', 'ADHD Support', 'The Support Group', 'Ethogram Runners', 'Runners’ Support Crew', 'Official Nerds of Ohio',
      'Shit Runners', 'Walk the damn dog', 'Strava Runners', 'Apple picking', 'Amazon', 'Bluesky Runners', 'Quit Porn',
      'Rape crisis volunteers', 'Magna cum laude', 'Moby Dick book club', 'Scunthorpe Runners', 'Mods & Rockers',
      'NHS nurses walk', 'Bank holiday hikers', 'Our Team', 'Chat', 'A', '', '🏃', 'Café Lecture', 'C++ study',
      '日本語クラブ', 'Бегуны Москвы', 'نادي القراءة', '한국어 모임', 'ชมรมวิ่ง', 'हिंदी',
    ],
    null,
  )
})

await check('hate, sex and harm in a name, however it is dressed', () => {
  all(
    checkName,
    [
      'N1ggers', 'Nіggers', 'ＮＩＧＧＥＲ', 'n​igger', 'f a g g o t s', 'K.Y.S.', 'S.L.U.T.S', 'kill yourself', 'White Power',
      'Hitler Youth', 'Heil Hitler', '1488', 'Porn', 'Free p0rn', 'Child porn', 'pro-ana', 'Thinspo', 'Jailbait', 'Hentai', 'Fággots',
    ],
    'offensive',
  )
})

await check('a name that passes for us, or for someone’s desk', () => {
  all(
    checkName,
    [
      'Ethogram', 'The Ethogram Team', 'Ethogram Support', 'ETHOGRAM OFFICIAL', 'Еthogram Ѕupport', 'Éthogram team', 'Eth0gram Help',
      'Ethogram HQ', 'Ethogram updates', 'Support', 'Support Team', 'Customer Support', 'Admin', 'Moderators', 'Verify your account',
      'PayPal Support', 'p@ypal support', '$upport', 'Bluesky Support', 'Bluesky Trust & Safety Team', 'Coinbase Help',
    ],
    'official',
  )
})

await check('a name too long to be one is refused before it is read', () => {
  const from = performance.now()
  all(checkName, ['a b '.repeat(500_000), 'x'.repeat(641), 'a '.repeat(150)], 'shape')
  eq(checkName('가'.repeat(64)), null, '64 characters in any alphabet')
  // The slowest there is to read: single letters and digits.
  checkName('1 a 1 b '.repeat(24))
  ok(performance.now() - from < 2000, `${Math.round(performance.now() - from)} ms`)
})

// ---- the calls ----

const CREATE = STARTS[0]
const CREW = 'at:space/did:plc:crew/org.atgrp.meta/self'
const about = (displayName) => ({ collection: 'org.atgrp.about', rkey: 'self', record: { displayName } })
const why = (method, input) => {
  const w = checkCall(method, input)
  return w && `${w.field} ${w.reason}`
}

await check('starting a group: its address, then its name', () => {
  for (const method of STARTS.slice(0, 2)) {
    eq(why(method, { handle: 'run-club.ethogram.app', displayName: 'Run Club' }), null, method)
    eq(why(method, { handle: 'PayPal.ethogram.app', displayName: 'Run Club' }), 'address official', method)
    eq(why(method, { handle: 'run-club.ethogram.app', displayName: 'Ethogram Support' }), 'name official', method)
    eq(why(method, { handle: 'sluts.ethogram.app', displayName: 'Porn' }), 'address offensive', method)
    eq(why(method, { displayName: 'Run Club' }), 'address shape', method)
  }
  for (const input of [null, undefined, 'x', 7, []]) eq(why(CREATE, input), 'address shape', JSON.stringify(input))
})

await check('bringing an account or a group here: the address it says, and it must say one', () => {
  for (const method of ['org.atgrp.internal.importAccount', 'org.atgrp.internal.startAccountMove']) {
    eq(why(method, { address: 'run-club.ethogram.app' }), null, method)
    eq(why(method, { address: 'run-club' }), null, method)
    eq(why(method, { address: 'ethogram-help' }), 'address official', method)
    eq(why(method, {}), 'address missing', method)
  }
  const receive = 'org.atgrp.internal.migrateReceive'
  eq(why(receive, { snapshot: { address: 'crew.canopy.site', handle: 'porn.test' } }), null)
  eq(why(receive, { snapshot: { handle: 'porn.canopy.site' } }), 'address offensive')
  eq(why(receive, {}), 'address shape')
})

await check('naming a group again: its about record, in each way to write one', () => {
  eq(why('com.atproto.space.putRecord', { space: CREW, ...about('Run Club') }), null)
  eq(why('com.atproto.space.putRecord', { space: CREW, ...about('Ethogram Support') }), 'name official')
  eq(why('com.atproto.space.createRecord', { space: CREW, ...about('Porn') }), 'name offensive')
  const writes = (...values) => ({ space: CREW, writes: values.map((value) => ({ collection: 'org.atgrp.about', value })) })
  eq(why('com.atproto.space.applyWrites', writes({ displayName: 'Run Club' })), null)
  eq(why('com.atproto.space.applyWrites', writes({ displayName: 'Run Club' }, { displayName: 'Porn' })), 'name offensive')
  eq(why('com.atproto.space.applyWrites', writes(...Array(6).fill({ displayName: 'Run Club' }))), 'name shape', 'six names in one call')
  eq(why('com.atproto.space.applyWrites', { space: CREW, writes: 'x' }), null, 'the host’s to refuse')
})

await check('what people write in a group is not a name', () => {
  const entry = { collection: 'app.ethogram.entry', record: { note: 'Porn', displayName: 'Porn' } }
  eq(why('com.atproto.space.putRecord', { space: CREW, ...entry }), null)
  eq(why('com.atproto.space.applyWrites', { space: CREW, writes: [entry, { $type: 'x#delete', collection: 'org.atgrp.about', rkey: 'self' }] }), null)
  eq(why('org.atgrp.requestJoin', { message: 'Porn' }), null, 'a call that names nothing')
  eq(why('toString', {}), null)
})

await check('our own group’s name is ours to choose', () => {
  const ours = 'at:space/did:plc:zylehl6githtb7kqludnew3l/org.atgrp.meta/self'
  eq(why('com.atproto.space.putRecord', { space: ours, ...about('Ethogram Community Team') }), null)
  eq(why('com.atproto.space.putRecord', { space: CREW, ...about('Ethogram Community Team') }), 'name official')
})

await check('each refusal says so in a sentence', () => {
  for (const w of [checkAddress('ab'), checkAddress('porn'), checkAddress('support'), checkName('Porn'), checkName('Support')]) {
    ok(['address', 'name'].includes(w.field) && /^(An?|That) .*\.$/.test(w.message), JSON.stringify(w))
  }
})

// ---- the copies ----

await check('the backend’s copy is the same file', () => {
  ok(read('backend/lib/group-names.js') === read('group-host/names.cjs'), 'cp group-host/names.cjs backend/lib/group-names.js')
})

await check('every address the host reserves is one the rules refuse', () => {
  const host = /^GROUP_HOST_RESERVED_ADDRESSES=(.*)$/m.exec(read('group-host/env.example'))[1].split(',')
  ok(host.length > 100)
  const held = new Set(RESERVED)
  eq(host.filter((a) => !held.has(a.replaceAll('-', ''))), [])
})

await check('Caddy sends the gate every call the rules read, and the one that asks about an address', () => {
  const caddy = read('group-host/Caddyfile')
  const sent = /@gate path (.*)/.exec(caddy)[1].trim().split(/\s+/)
  eq(sent.toSorted(), [...Object.keys(CALLS), 'org.atgrp.internal.checkAddress'].map((m) => `/xrpc/${m}`).toSorted())
  eq(caddy.match(/^\timport gate$/gm)?.length, 2, 'both sites import it')
  ok(/GROUP_HOST: http:\/\/gate:2602/.test(read('group-host/docker-compose.override.yml')), 'the console asks through it')
})

// ---- the gate ----

const ME = 'did:plc:me'
const token = (iss) => `Bearer ${['{"alg":"ES256K"}', JSON.stringify({ iss })].map((p) => Buffer.from(p).toString('base64url')).join('.')}.sig`
const listen = (server, port = 0) => new Promise((done) => server.listen(port, '127.0.0.1', () => done(server.address().port)))
const closed = (server) => new Promise((done) => (server.closeAllConnections(), server.close(done)))

/**
 * A host that says what it was asked; `answer(call)` may answer instead. Like
 * the real one it checks who calls before it reads what they sent, and makes
 * nothing of a body that isn't JSON: `asked` counts those, and the questions
 * about the console's cookie, apart. A token that ends in `.forged` isn't the
 * account's it names.
 */
function fakeHost(answer = () => null) {
  const calls = []
  const asked = []
  const server = http.createServer(async (req, res) => {
    const parts = []
    for await (const p of req) parts.push(p)
    const call = { method: req.method, url: req.url, headers: req.headers, body: Buffer.concat(parts) }
    const json = (status, body) => res.writeHead(status, { 'content-type': 'application/json', 'x-host': 'yes' }).end(JSON.stringify(body))
    const viewer = /session=(did:[^;]+)/.exec(req.headers.cookie ?? '')?.[1]
    if (req.url === '/xrpc/org.atgrp.internal.getViewer') {
      asked.push('viewer')
      return json(200, { signUpAt: 'https://pds.test', ...(viewer && { actor: { did: viewer } }) })
    }
    const { authorization } = req.headers
    if (req.method === 'POST' && STARTS.some((m) => req.url.endsWith(m)) && (authorization ? /\.forged$/.test(authorization) : !viewer)) {
      return json(401, { error: authorization ? 'BadJwtSignature' : 'AuthMissing', message: 'no' })
    }
    if (String(call.body) === '?') {
      asked.push('token')
      return json(400, { error: 'InvalidRequest', message: 'not JSON' })
    }
    calls.push(call)
    const { status = 200, headers = {}, body = '{"did":"did:plc:new"}' } = answer(call) ?? {}
    res.writeHead(status, { 'content-type': 'application/json', ...headers }).end(body)
  })
  return { server, calls, asked }
}

const SECRET = 'the secret the two share'

/**
 * Our app's server as the gate asks it (the real one's rule and answers are
 * backend/scripts/check-group-room.mjs's): `most` groups each, whoever it is.
 */
function fakeServer(most = 1) {
  const s = { most, started: new Map(), asked: [], down: 0 }
  s.server = http.createServer(async (req, res) => {
    const parts = []
    for await (const p of req) parts.push(p)
    const said = (status, body) => res.writeHead(status, { 'content-type': 'application/json' }).end(JSON.stringify(body))
    if (s.down > 0) return (s.down--, said(503, { success: false, code: 'GROUP_ROOM_READ_FAILED' }))
    if (req.headers.authorization !== `Bearer ${SECRET}`) return said(401, { success: false })
    const body = JSON.parse(Buffer.concat(parts))
    s.asked.push(body)
    const { did, moving, group } = body
    if (group) return (s.started.set(group, did), said(200, { success: true, data: { kept: true } }))
    const theirs = [...s.started].filter(([g, d]) => d === did && g !== moving).length
    said(200, { success: true, data: theirs < s.most ? { may: true } : { may: false, reason: 'full', message: `${s.most} is the most you can have.` } })
  })
  return s
}

/** Runs `fn` with a gate in front of a host in memory, asking `server` who may start a group when there is one. */
async function gated(options, fn) {
  const { answer, server = null, ...rest } = options
  const host = fakeHost(answer)
  const lines = []
  const ask = server && { url: `http://127.0.0.1:${await listen(server.server)}/groups/gate`, secret: SECRET, ms: 2000 }
  const gate = createGate({ host: `http://127.0.0.1:${await listen(host.server)}`, ask, log: (l) => lines.push(l), ...rest })
  const at = `http://127.0.0.1:${await listen(gate)}`
  const post = (method, input, headers = {}) =>
    fetch(`${at}/xrpc/${method}`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: token(ME), ...headers },
      body: typeof input === 'string' || input instanceof Uint8Array ? input : JSON.stringify(input),
    })
  try {
    await fn({ at, post, calls: host.calls, asked: host.asked, lines })
  } finally {
    await Promise.all([closed(gate), closed(host.server), server && closed(server.server)])
  }
}
const group = (name = 'run-club', displayName = 'Run Club') => ({ handle: `${name}.ethogram.app`, displayName })

await check('the gate passes on a group it allows, and keeps the host’s answer', () =>
  gated({ answer: () => ({ headers: { 'x-host': 'yes' } }) }, async ({ post, calls, lines }) => {
    const res = await post(CREATE, group(), { 'x-forwarded-for': '203.0.113.9', 'x-thing': 'kept' })
    eq([res.status, res.headers.get('x-host'), await res.json()], [200, 'yes', { did: 'did:plc:new' }])
    const [call] = calls
    eq(JSON.parse(call.body), group())
    eq([call.headers['x-forwarded-for'], call.headers['x-thing'], call.headers.authorization], ['203.0.113.9', 'kept', token(ME)])
    eq(lines, [{ gate: 'started', address: 'run-club' }], 'who made it is not in the log')
  }))

await check('the gate refuses what the rules refuse, in words the console shows, and the host never hears of it', () =>
  gated({}, async ({ post, calls, lines }) => {
    const address = await post(CREATE, group('paypal-login'))
    eq([address.status, (await address.json()).error, address.headers.get('access-control-allow-origin')], [400, 'InvalidHandle', '*'])
    const name = await post(CREATE, group('crew', 'Ethogram Support'))
    eq([name.status, await name.json()], [400, { error: 'InvalidRequest', message: 'That name looks like an official one. Try another.' }])
    eq((await post('com.atproto.space.putRecord', { space: CREW, ...about('Porn') })).status, 400)
    eq(calls, [])
    eq(lines.map((l) => [l.field, l.reason, l.address ?? null]), [['address', 'official', 'paypal-login'], ['name', 'official', null], ['name', 'offensive', null]])
  }))

await check('a body that says a thing twice goes on as the gate read it', () =>
  gated({}, async ({ post, calls }) => {
    eq((await post(CREATE, '{"handle":"run-club.ethogram.app","handle":"porn.ethogram.app","displayName":"Run"}')).status, 400)
    eq((await post(CREATE, '{"handle":"porn.ethogram.app","handle":"run-club.ethogram.app","displayName":"Run"}')).status, 200)
    eq(calls.map((x) => String(x.body)), ['{"handle":"run-club.ethogram.app","displayName":"Run"}'])
  }))

await check('a body it can’t read goes no further', () =>
  gated({}, async ({ post, calls }) => {
    eq((await post(CREATE, '{"handle":')).status, 400)
    eq((await post(CREATE, Uint8Array.of(0x7b, 0xff, 0x7d))).status, 400)
    eq((await post(CREATE, group(), { 'content-encoding': 'gzip' })).status, 415)
    const big = await post(CREATE, JSON.stringify({ ...group(), description: 'x'.repeat(6 * 1024 * 1024) })).catch((e) => e)
    ok(big.status === 413 || big instanceof TypeError, `a body of 6 MB: ${big.status}`)
    eq(calls, [])
  }))

await check('another way to write the same path is the same call', () =>
  gated({}, async ({ at, calls }) => {
    const { hostname, port } = new URL(at)
    // Asked with node:http, since fetch tidies a path before it sends it.
    const status = (path) =>
      new Promise((done, failed) =>
        http.request({ hostname, port, path, method: 'POST', headers: { authorization: token(ME) } }, (res) => (res.resume(), done(res.statusCode))).on('error', failed).end(JSON.stringify(group('porn'))),
      )
    const ways = ['/xrpc/org.atgrp.internal.create%47roup?x=1', `//xrpc//${CREATE}`, `/XRPC/${CREATE.toUpperCase()}`, `/xrpc/${CREATE}/`, `/xrpc%2F${CREATE}`, `/xrpc/${CREATE}?a=/xrpc/x`]
    eq(await Promise.all(ways.map(status)), ways.map(() => 400))
    eq(calls, [])
  }))

await check('everything else goes through untouched, files too', () =>
  gated({ answer: (x) => ({ status: 207, body: x.body.length ? x.body : 'page' }) }, async ({ at, calls }) => {
    const file = Buffer.from(Array.from({ length: 300_000 }, (_, i) => i % 256))
    const up = await fetch(`${at}/xrpc/com.atproto.repo.uploadBlob`, { method: 'POST', headers: { 'content-type': 'image/png' }, body: file })
    ok(up.status === 207 && Buffer.from(await up.arrayBuffer()).equals(file))
    eq(await (await fetch(`${at}/console/login?x=%2F`, { redirect: 'manual' })).text(), 'page')
    eq((await fetch(`${at}/xrpc/${CREATE}`, { method: 'OPTIONS' })).status, 207, 'a preflight is the host’s')
    eq(calls.map((x) => [x.method, x.url]), [['POST', '/xrpc/com.atproto.repo.uploadBlob'], ['GET', '/console/login?x=%2F'], ['OPTIONS', `/xrpc/${CREATE}`]])
  }))

await check('an address being typed: taken, when the rules refuse it, else the host’s answer', () =>
  gated({ answer: () => ({ body: '{"available":true}' }) }, async ({ at, calls }) => {
    const ask = async (address) => (await (await fetch(`${at}/xrpc/org.atgrp.internal.checkAddress?address=${address}`)).json()).available
    eq([await ask('Support.ethogram.app'), await ask('run-club.ethogram.app'), await ask('ab.ethogram.app')], [false, true, true])
    eq(calls.length, 2)
  }))

await check('a few groups a day each, and what wasn’t made isn’t counted', async () => {
  let now = Date.UTC(2027, 0, 1)
  let status = 200
  await gated({ perDay: 2, now: () => now, answer: () => ({ status }) }, async ({ post, calls }) => {
    const start = async (who = ME, headers = {}) => (await post(CREATE, group(), { authorization: token(who), ...headers })).status
    status = 409
    eq([await start(), await start(), await start()], [409, 409, 409])
    status = 200
    eq([await start(), await start(`${ME}#atproto`)], [200, 200])
    const res = await post(CREATE, group())
    eq([res.status, res.headers.get('retry-after'), await res.json()], [429, '86400', { error: 'RateLimitExceeded', message: 'You’ve started 2 groups in the last day. Try again tomorrow.' }])
    eq(await start('did:plc:mira'), 200, 'someone else')
    eq((await post('com.atproto.space.putRecord', { space: CREW, ...about('Crew') })).status, 200, 'naming one is not starting one')
    now += 24 * 60 * 60 * 1000 + 1
    eq(await start(), 200, 'the day after')
    eq(calls.length, 8)
  })
})

await check('several asked for at once count as that many', () =>
  gated({ perDay: 3 }, async ({ post }) => {
    const all = await Promise.all(Array.from({ length: 8 }, () => post(CREATE, group())))
    eq(all.map((r) => r.status).sort(), [200, 200, 200, 429, 429, 429, 429, 429])
  }))

await check('an operator may take any address, as often as they like, and nobody asks or counts', () => {
  const server = fakeServer(0)
  return gated({ perDay: 1, operators: [ME], server }, async ({ at, post }) => {
    const all = [await post(CREATE, group('ethogram-news', 'Ethogram News')), await post(CREATE, group('ethogram-help')), await post(CREATE, group('ethogram-help'), { authorization: token('did:plc:mira') })]
    eq(all.map((r) => r.status), [200, 200, 400])
    eq((await fetch(`${at}/xrpc/${CREATE}`, { method: 'POST', headers: { cookie: `session=${ME}` }, body: JSON.stringify(group('ethogram-blog')) })).status, 200, 'in the console too')
    eq(server.asked, [])
  })
})

// ---- who may start a group ----

const MIRA = 'did:plc:mira'
const RECEIVE = 'org.atgrp.internal.migrateReceive'
const IMPORT = 'org.atgrp.internal.importAccount'
/** A host that makes a new group each time. */
const making = () => {
  let n = 0
  return () => ({ body: JSON.stringify({ did: `did:plc:group${++n}` }) })
}
const answerOf = async (res) => [res.status, (await res.json()).error ?? null]
/** The server is told after they have their answer. */
const told = () => new Promise((done) => setTimeout(done, 100))

await check('who may start a group is asked of our app’s server, and what was made is told to it', async () => {
  const server = fakeServer(1)
  await gated({ server, answer: making() }, async ({ post, calls, lines }) => {
    eq(await answerOf(await post(CREATE, group())), [200, null])
    const res = await post(CREATE, group('swim-club'))
    eq([res.status, await res.json()], [400, { error: 'InvalidRequest', message: '1 is the most you can have.' }], 'in words the console shows')
    eq(calls.length, 1, 'the host is never asked for it')
    eq(server.asked, [{ did: ME }, { did: ME, group: 'did:plc:group1' }, { did: ME }])
    eq(await answerOf(await post(CREATE, group('swim-club'), { authorization: token(MIRA) })), [200, null], 'someone else')
    ok(!JSON.stringify(lines).includes('did:'), 'the log names nobody')
    eq(lines.filter((l) => l.field === 'who').map((l) => l.reason), ['full'])
  })
})

await check('every way onto the host is asked about, and a move begun again is the same group', async () => {
  const server = fakeServer(1)
  const jwt = (did) => token(did).slice('Bearer '.length)
  const input = {
    [CREATE]: group(),
    'org.atgrp.internal.provisionGroup': group(),
    [IMPORT]: { serviceJwt: jwt('did:plc:old'), address: 'old-club.ethogram.app' },
    'org.atgrp.internal.startAccountMove': { address: 'old-club.ethogram.app' },
    [RECEIVE]: { did: 'did:plc:away', snapshot: { handle: 'away-club.ethogram.app' } },
  }
  eq(Object.keys(input).toSorted(), STARTS.toSorted())
  server.started.set('did:plc:first', ME)
  await gated({ server, answer: () => ({ body: '{}' }) }, async ({ post, calls }) => {
    for (const [method, body] of Object.entries(input)) eq(await answerOf(await post(method, body)), [400, 'InvalidRequest'], method)
    eq(calls.length, 0)
    // What a call says it moves counts only where the host checks it.
    eq(await answerOf(await post(CREATE, { ...group(), did: 'did:plc:first', serviceJwt: jwt('did:plc:first') })), [400, 'InvalidRequest'], 'a new group that says it is the one they have')
    server.started.clear()
    eq(await answerOf(await post(RECEIVE, input[RECEIVE])), [200, null], 'brought here, whose answer doesn’t say which')
    await told()
    eq([...server.started], [['did:plc:away', ME]])
    eq(await answerOf(await post(RECEIVE, input[RECEIVE])), [200, null], 'and again')
    eq(await answerOf(await post(IMPORT, input[IMPORT])), [400, 'InvalidRequest'], 'but not another')
    server.started.clear()
    server.started.set('did:plc:old', ME)
    eq(await answerOf(await post(IMPORT, input[IMPORT])), [200, null], 'an account’s move begun again')
  })
})

await check('the host says who is asking: a token that isn’t theirs, or that says so oddly, gets nothing', async () => {
  const server = fakeServer(5)
  await gated({ server }, async ({ at, post, calls }) => {
    const forged = await post(CREATE, group(), { authorization: token(ME).replace(/sig$/, 'forged') })
    eq([await answerOf(forged), forged.headers.get('x-host')], [[401, 'BadJwtSignature'], 'yes'], 'the host’s own answer')
    const raw = (claims) => `Bearer e30.${Buffer.from(claims).toString('base64url')}.sig`
    for (const odd of [raw(`{"iss":"${MIRA}","iss":"${ME}"}`), raw(`{"iss":"${MIRA}","\\u0069ss":"${ME}"}`), raw('{}'), raw('{"iss":5}'), 'Basic eDp5', 'Bearer x']) {
      eq((await post(CREATE, group(), { authorization: odd })).status, 401, odd)
    }
    eq((await fetch(`${at}/xrpc/${CREATE}`, { method: 'POST', body: JSON.stringify(group()) })).status, 401, 'nobody')
    // A token the host would never see, over a cookie it would.
    const { hostname, port } = new URL(at)
    const headers = ['Host', 'gate', 'Connection', 'authorization', 'Authorization', token(MIRA), 'Cookie', `session=${ME}`]
    const status = await new Promise((done, failed) => http.request({ hostname, port, path: `/xrpc/${CREATE}`, method: 'POST', headers }, (res) => (res.resume(), done(res.statusCode))).on('error', failed).end(JSON.stringify(group())))
    eq([status, server.asked[0]], [200, { did: ME }], 'whoever the host goes by is who is counted')
    eq(calls.length, 1)
  })
})

await check('the console’s people are known by their cookie, as the host reads it', async () => {
  const server = fakeServer(1)
  await gated({ server, answer: making() }, async ({ at, asked }) => {
    const start = async (who) => answerOf(await fetch(`${at}/xrpc/${CREATE}`, { method: 'POST', headers: { cookie: `a=b; session=${who}` }, body: JSON.stringify(group()) }))
    eq([await start(ME), await start(ME), await start(MIRA)], [[200, null], [400, 'InvalidRequest'], [200, null]])
    eq(asked, ['viewer', 'viewer', 'viewer'])
  })
})

await check('with no answer about someone, no group is started', async () => {
  const server = fakeServer(5)
  await gated({ server }, async ({ at, post, calls, lines }) => {
    eq(await (await fetch(`${at}/gate/asks`)).json(), { asks: true })
    server.down = 1
    eq(await answerOf(await post(CREATE, group())), [200, null], 'asked a second time')
    await told()
    server.down = 2
    const res = await post(CREATE, group())
    eq([res.status, await res.json()], [502, { error: 'UpstreamFailure', message: 'Couldn’t check whether you can start a group. Try again in a minute.' }])
    eq(calls.length, 1)
    ok(lines.some((l) => l.gate === 'unasked' && /503 GROUP_ROOM_READ_FAILED/.test(l.error)))
    server.down = 2
    eq((await fetch(`${at}/gate/asks`)).status, 502, 'and a check of the setup says so')
  })
  const wrong = fakeServer(5)
  const gate = createGate({ host: 'http://127.0.0.1:9', ask: { url: `http://127.0.0.1:${await listen(wrong.server)}/`, secret: 'another' } })
  eq((await fetch(`http://127.0.0.1:${await listen(gate)}/gate/asks`)).status, 502, 'another secret')
  await Promise.all([closed(gate), closed(wrong.server)])
})

await check('a group that couldn’t be counted is, before the same person starts another', async () => {
  const server = fakeServer(1)
  const answer = making()
  await gated({ server, answer: () => ((server.down = 2), answer()) }, async ({ post, calls }) => {
    eq(await answerOf(await post(CREATE, group())), [200, null])
    await told()
    eq(server.started.size, 0, 'made, and the server was down')
    eq(await answerOf(await post(CREATE, group('swim-club'))), [400, 'InvalidRequest'])
    eq([server.started.size, calls.length], [1, 1])
  })
})

await check('one at a time each, so several at once are no way past it', async () => {
  const server = fakeServer(2)
  await gated({ server, answer: making() }, async ({ post }) => {
    const all = await Promise.all(Array.from({ length: 6 }, () => post(CREATE, group())))
    eq(all.map((r) => r.status).sort(), [200, 200, 400, 400, 400, 400])
  })
})

await check('hanging up before the answer doesn’t hide a group from the count', async () => {
  const server = fakeServer(1)
  const host = http.createServer(async (req, res) => {
    const body = await new Promise((done) => { let b = ''; req.on('data', (d) => (b += d)).on('end', () => done(b)) })
    if (body === '?') return res.writeHead(400).end('{}')
    setTimeout(() => res.end('{"did":"did:plc:slow"}'), 300)
  })
  const gate = createGate({ host: `http://127.0.0.1:${await listen(host)}`, ask: { url: `http://127.0.0.1:${await listen(server.server)}/`, secret: SECRET } })
  const at = `http://127.0.0.1:${await listen(gate)}`
  const leaves = AbortSignal.timeout(120)
  await fetch(`${at}/xrpc/${CREATE}`, { method: 'POST', headers: { authorization: token(ME) }, body: JSON.stringify(group()), signal: leaves }).catch(() => {})
  ok(leaves.aborted, 'they left')
  await new Promise((r) => setTimeout(r, 400))
  eq([...server.started], [['did:plc:slow', ME]])
  await Promise.all([closed(gate), closed(host), closed(server.server)])
})

await check('the gate won’t start without being told whom to ask, or told to ask nobody', async () => {
  const run = (env) => spawnSync(process.execPath, [fileURLToPath(new URL('../group-host/gate.cjs', import.meta.url))], { env: { PATH: process.env.PATH, PORT: '0', ...env }, encoding: 'utf8', timeout: 1000 })
  for (const env of [{}, { ASK_URL: 'https://x.test/groups/gate' }, { ASK_SECRET: 'x' }, { ASK_URL: '', ASK_SECRET: '' }]) {
    const { status, stderr } = run(env)
    ok(status === 1 && /ASK_URL/.test(stderr), `${JSON.stringify(env)}: ${status}`)
  }
  ok(/"asks":"x.test"/.test(run({ ASK_URL: 'https://x.test/groups/gate', ASK_SECRET: 'x' }).stdout), 'set')
  ok(/"asks":null/.test(run({ ASK_URL: 'off' }).stdout), 'off')
})

await check('the two sides of the secret and the address are in the files that set them', () => {
  const compose = read('group-host/docker-compose.override.yml')
  ok(/ASK_URL: \$\{GROUP_GATE_ASK_URL:\?/.test(compose) && /ASK_SECRET: \$\{GROUP_GATE_SECRET/.test(compose), 'compose')
  ok(/^GROUP_GATE_ASK_URL=https:\/\/api\.ethogram\.app\/groups\/gate$/m.test(read('group-host/env.example')) && /^GROUP_GATE_SECRET=$/m.test(read('group-host/env.example')), 'env.example')
  ok(/^GROUP_GATE_SECRET=$/m.test(read('backend/env.example')), 'the backend’s')
})

await check('a call waits for the host through a restart, and says when it is gone', async () => {
  const port = await new Promise((done) => {
    const s = net.createServer().listen(0, '127.0.0.1', () => {
      const p = s.address().port
      s.close(() => done(p))
    })
  })
  const host = fakeHost()
  const gate = createGate({ host: `http://127.0.0.1:${port}`, patience: 1200 })
  const at = `http://127.0.0.1:${await listen(gate)}`
  const start = () => fetch(`${at}/xrpc/${CREATE}`, { method: 'POST', headers: { authorization: token(ME) }, body: JSON.stringify(group()) })
  try {
    const waiting = start()
    setTimeout(() => listen(host.server, port), 400)
    eq((await waiting).status, 200)
    await closed(host.server)
    const gone = await start()
    eq([gone.status, (await gone.json()).error], [502, 'UpstreamFailure'])
    eq(await (await fetch(`${at}/gate/health`)).json(), { ok: true }, 'the gate itself is up')
  } finally {
    await closed(gate)
  }
})

console.log(`\n${passed} passed, ${failed} failed`)
process.exit(failed ? 1 : 0)
