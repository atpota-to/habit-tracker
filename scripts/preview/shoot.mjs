#!/usr/bin/env node
// Headless preview harness — screenshot any screen of the app with realistic
// data and no AT Protocol login.
//
//   node scripts/preview/shoot.mjs / /feed /profile
//   node scripts/preview/shoot.mjs --size both detail:Run log:'Garden log'
//
// What it does:
//   1. starts `npm run dev` on a free port (or reuses $PREVIEW_URL),
//      with VITE_BACKEND_URL pointing at a SAME-ORIGIN fake BFF path
//      (http://127.0.0.1:<port>/__bff) so there is no CORS to satisfy;
//   2. intercepts that path in the browser and answers it from
//      ./fixture.mjs — /oauth/session says "yes, you're signed in" and
//      /oauth/proxy is a tiny in-memory PDS (listRecords / getRecord /
//      describeRepo / putRecord / createRecord / deleteRecord; writes are
//      accepted, stored and echoed). Every other outbound host (Supabase,
//      public.api.bsky.app, plc.directory …) gets a harmless empty success;
//   3. seeds localStorage before the first script runs — the session token,
//      the `tracker-had-session` boot hint, and the `tracker-cache-v2-<did>`
//      store snapshot — so the app boots authenticated WITH data;
//   4. waits for real tracker names (not the skeleton, not the login page)
//      and writes scripts/preview/out/<name>-<size>.png.
//
// Exits non-zero on any console error, page error, unhandled rejection or a
// Vite error overlay, printing what happened.

import * as __fs from 'node:fs'
import * as __path from 'node:path'
import { fileURLToPath as __fileURLToPath } from 'node:url'
import { spawn } from 'node:child_process'
import { createRequire } from 'node:module'
import { createServer } from 'node:net'
import { mkdirSync } from 'node:fs'
import { dirname, join, resolve } from 'node:path'
import { fileURLToPath } from 'node:url'
import { execSync } from 'node:child_process'

import { buildFixture, buildSpaceFixture, PREVIEW_DID, SPACE_MEMBERS } from './fixture.mjs'

const HERE = dirname(fileURLToPath(import.meta.url))
const ROOT = resolve(HERE, '../..')
const OUT_DIR = process.env.PREVIEW_OUT || join(HERE, 'out')
const BFF_PATH = '/__bff'
const SESSION_TOKEN = 'preview-harness-session-token'

const SIZES = {
  phone: { name: 'phone', viewport: { width: 390, height: 844 }, deviceScaleFactor: 2, isMobile: true, hasTouch: true },
  desktop: { name: 'desktop', viewport: { width: 1280, height: 800 }, deviceScaleFactor: 1, isMobile: false, hasTouch: false },
}

// ------------------------------------------------------------------ playwright

// Playwright may be a local dep, or only installed globally (the browsers
// themselves live at $PLAYWRIGHT_BROWSERS_PATH either way).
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
  throw new Error(
    'Could not find playwright. Install it locally (`npm i -D playwright-core`) or globally (`npm i -g playwright`).',
  )
}

// ------------------------------------------------------------------------ args

function parseArgs(argv) {
  const opts = { targets: [], wait: 0, full: false, size: 'phone', theme: 'light', keep: false, steps: [], tag: '', spaces: false, loggedOut: false }
  for (let i = 0; i < argv.length; i++) {
    const a = argv[i]
    if (a === '--wait') opts.wait = Number(argv[++i]) || 0
    else if (a === '--full') opts.full = true
    else if (a === '--size') opts.size = String(argv[++i] || 'phone')
    else if (a === '--theme') opts.theme = String(argv[++i] || 'light')
    else if (a === '--out') opts.outDir = resolve(String(argv[++i]))
    else if (a === '--click') opts.steps.push({ kind: 'click', arg: String(argv[++i] || '') })
    else if (a === '--type') opts.steps.push({ kind: 'type', arg: String(argv[++i] || '') })
    else if (a === '--press') opts.steps.push({ kind: 'press', arg: String(argv[++i] || '') })
    else if (a === '--tag') opts.tag = String(argv[++i] || '').replace(/[^A-Za-z0-9_-]+/g, '-')
    else if (a === '--safe-area') {
      // A notch phone's insets: iPhone 15 Pro is 59pt above, 34pt below.
      const m = /^(\d+),(\d+)$/.exec(String(argv[i + 1] || ''))
      if (m) { i++; opts.safeArea = { top: Number(m[1]), bottom: Number(m[2]) } } else opts.safeArea = { top: 59, bottom: 34 }
    }
    else if (a === '--spaces') opts.spaces = true
    else if (a === '--logged-out') opts.loggedOut = true
    else if (a === '--keep') opts.keep = true
    else if (a === '--verbose') opts.verbose = true
    else if (a === '-h' || a === '--help') opts.help = true
    else if (a.startsWith('--')) throw new Error(`Unknown flag ${a}`)
    else opts.targets.push(a)
  }
  if (!SIZES[opts.size] && opts.size !== 'both') throw new Error(`--size must be phone | desktop | both`)
  if (!['light', 'dark'].includes(opts.theme)) throw new Error('--theme must be light | dark')
  if (!opts.targets.length) opts.targets = ['/']
  return opts
}

const USAGE = `
Usage: node scripts/preview/shoot.mjs [flags] <target> [target…]

Targets
  /  /feed  /insights  /challenges  /profile  /settings  /leaderboard
  /trackers/new  /quick-log  /notifications          (URL-addressable sheets)
  sheet:<path>                                       (open <path> AS a bottom sheet)
  detail:<Tracker name>   log:<Tracker name>   history:<Tracker name>
  folder:<Folder name>                               (fixture-name shortcuts)

Flags
  --size phone|desktop|both   default phone (390x844 @2x / 1280x800 @1x)
  --wait <ms>                 extra settle time before the shot
  --full                      full-page screenshot
  --theme light|dark          default light
  --out <dir>                 default scripts/preview/out
  --spaces                    serve atproto Spaces: the fake BFF reports the space: grant,
                              the fake PDS answers listSpaces with one private space and one
                              group (3 members, named "Morning run crew"), and /spaces/read
                              assembles the group. Off by default — no PDS serves spaces yet,
                              so the plain run IS the common case.
  --logged-out                no session: the fake BFF says nobody is signed in and nothing is
                              seeded, so the target renders the LANDING page (its sample week,
                              the Sign in sheet with --click "Sign in", the hosts with
                              --click "Create an account")
  --keep                      keep the dev server running on exit (prints the URL)
  --verbose                   echo every console message, page error and failed request

Env
  PREVIEW_URL   reuse an already-running dev server instead of spawning one.
                It MUST have been started with
                VITE_BACKEND_URL=<that origin>/__bff
`.trim()

// ------------------------------------------------------------------- dev server

function freePort() {
  return new Promise((res, rej) => {
    const s = createServer()
    s.on('error', rej)
    s.listen(0, '127.0.0.1', () => {
      const { port } = s.address()
      s.close(() => res(port))
    })
  })
}

async function waitForServer(url, timeoutMs = 90_000) {
  const deadline = Date.now() + timeoutMs
  while (Date.now() < deadline) {
    try {
      const r = await fetch(url, { redirect: 'manual' })
      if (r.status < 500) return true
    } catch {}
    await new Promise((r) => setTimeout(r, 250))
  }
  return false
}

async function startDevServer(port) {
  const origin = `http://127.0.0.1:${port}`
  const child = spawn('npm', ['run', 'dev', '--', '--port', String(port), '--strictPort', '--host', '127.0.0.1'], {
    cwd: ROOT,
    env: {
      ...process.env,
      // Auth goes through the fake BFF on this very origin (no CORS, no preflight).
      VITE_USE_BACKEND_OAUTH: 'true',
      VITE_BACKEND_URL: `${origin}${BFF_PATH}`,
      VITE_APP_URL: origin,
      // Supabase stays UNSET on purpose: src/services/supabase.js then exports
      // null and every AppView read degrades to empty, which is exactly the
      // app's real "consumer not deployed yet" state. (Requests to *.supabase.co
      // are stubbed too, in case someone sets these.)
      VITE_SUPABASE_URL: process.env.VITE_SUPABASE_URL || '',
      VITE_SUPABASE_ANON_KEY: process.env.VITE_SUPABASE_ANON_KEY || '',
      VITE_PATREON_URL: '',
      BROWSER: 'none',
    },
    stdio: ['ignore', 'pipe', 'pipe'],
  })
  let log = ''
  child.stdout.on('data', (b) => (log += b.toString()))
  child.stderr.on('data', (b) => (log += b.toString()))
  child.on('exit', (code) => {
    if (code) process.stderr.write(`\n[dev server exited ${code}]\n${log}\n`)
  })
  const ok = await waitForServer(origin)
  if (!ok) {
    child.kill('SIGTERM')
    throw new Error(`Dev server never came up on ${origin}\n${log}`)
  }
  return { origin, child, getLog: () => log }
}

// --------------------------------------------------------------- the fake PDS

// An in-memory repo keyed collection → rkey → { uri, cid, value }. Writes land
// here, so anything logged during a preview session reads back consistently.
function makeRepo(fixture) {
  const repo = new Map()
  for (const [collection, rows] of Object.entries(fixture.records)) {
    const m = new Map()
    for (const r of rows) m.set(r.uri.split('/').pop(), { ...r })
    repo.set(collection, m)
  }
  const col = (c) => {
    if (!repo.has(c)) repo.set(c, new Map())
    return repo.get(c)
  }
  return {
    list: (c) => [...col(c).values()],
    get: (c, rkey) => col(c).get(rkey) || null,
    put(c, rkey, value) {
      const row = { uri: `at://${fixture.did}/${c}/${rkey}`, cid: `bafyreipreview${Date.now().toString(36)}`, value }
      col(c).set(rkey, row)
      return row
    },
    del: (c, rkey) => col(c).delete(rkey),
    collections: () => [...repo.entries()].filter(([, m]) => m.size).map(([c]) => c),
  }
}

// An in-memory permissioned side: space -> repo did -> collection -> rows,
// plus the space list and each space's members. Exactly the three things
// com.atproto.space.* / com.atproto.simplespace.* are asked for. Null unless
// --spaces was passed, in which case nothing below ever runs.
function makeSpaceRepo(sf) {
  if (!sf) return null
  const K = (s, d, c) => `${s}\u0000${d}\u0000${c}`
  const data = new Map()
  for (const [space, byRepo] of Object.entries(sf.repos)) {
    for (const [repoDid, byCol] of Object.entries(byRepo)) {
      for (const [collection, rows] of Object.entries(byCol)) {
        const m = new Map()
        for (const r of rows) m.set(r.rkey, { ...r })
        data.set(K(space, repoDid, collection), m)
      }
    }
  }
  const spaces = new Map(sf.spaces.map((x) => [x.uri, { ...x }]))
  const members = new Map(Object.entries(sf.members).map(([u, l]) => [u, l.map((m) => ({ ...m }))]))
  const col = (s, d, c) => {
    const k = K(s, d, c)
    if (!data.has(k)) data.set(k, new Map())
    return data.get(k)
  }
  return {
    spaceList: () => [...spaces.values()],
    addSpace(uri, type, skey) {
      spaces.set(uri, { uri, type, skey })
      if (!members.has(uri)) members.set(uri, [])
    },
    delSpace(uri) {
      spaces.delete(uri)
      members.delete(uri)
    },
    members: (u) => members.get(u) || [],
    putMember(u, did, read, write) {
      const l = members.get(u) || []
      const i = l.findIndex((m) => m.did === did)
      if (i >= 0) l[i] = { did, read, write }
      else l.push({ did, read, write })
      members.set(u, l)
    },
    removeMember(u, did) {
      members.set(u, (members.get(u) || []).filter((m) => m.did !== did))
    },
    list: (s, d, c) => [...col(s, d, c).values()],
    get: (s, d, c, rkey) => col(s, d, c).get(rkey) || null,
    put(s, d, c, rkey, value) {
      const row = { rkey, cid: `bafyreipreviewspace${Date.now().toString(36)}`, collection: c, value }
      col(s, d, c).set(rkey, row)
      return row
    },
    del: (s, d, c, rkey) => col(s, d, c).delete(rkey),
    // Every member repo's records in one space — what the backend's credential
    // dance returns from POST /spaces/read (there is no firehose for this).
    across(s, collections) {
      const want = collections && collections.length ? new Set(collections) : null
      const out = []
      const dids = new Set()
      for (const [k, m] of data) {
        const [sp, repoDid, c] = k.split('\u0000')
        if (sp !== s) continue
        dids.add(repoDid)
        if (want && !want.has(c)) continue
        for (const r of m.values()) {
          out.push({ uri: `${sp}/${repoDid}/${c}/${r.rkey}`, cid: r.cid, rkey: r.rkey, did: repoDid, space: sp, collection: c, value: r.value })
        }
      }
      return { records: out, members: [...dids] }
    },
  }
}

const json = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})
const ok = (data) => json({ success: true, data })
// The BFF signals XRPC failures in the BODY (`success:false`), so a 200 here is
// correct AND keeps the browser from logging "Failed to load resource" for the
// perfectly normal RecordNotFound on an absent singleton.
const fail = (error, code) => json({ success: false, error, code }, 200)

function handleXrpc(repo, fixture, method, params, body, spaces) {
  // --- atproto Spaces (only when --spaces): the permissioned repo the app
  // reaches through the same BFF proxy. Without the flag these fall through to
  // the default empty success, which is what a PDS with no Spaces support
  // effectively is — and probeSupport never even gets here, because
  // /oauth/session reports no `space:` grant.
  if (spaces && (method.startsWith('com.atproto.space.') || method.startsWith('com.atproto.simplespace.'))) {
    switch (method) {
      case 'com.atproto.space.listSpaces':
        return ok({ spaces: spaces.spaceList() })
      case 'com.atproto.space.listRecords': {
        const rows = spaces.list(params.space, params.repo, params.collection)
        return ok({
          records: rows.map((r) => ({
            uri: `${params.space}/${params.repo}/${params.collection}/${r.rkey}`,
            cid: r.cid,
            rkey: r.rkey,
            collection: r.collection || params.collection,
            value: r.value,
          })),
        })
      }
      case 'com.atproto.space.getRecord': {
        const row = spaces.get(params.space, params.repo, params.collection, params.rkey)
        if (!row) return fail(`Could not locate record: ${params.collection}/${params.rkey}`, 'RecordNotFound')
        return ok({ uri: `${params.space}/${params.repo}/${params.collection}/${row.rkey}`, cid: row.cid, value: row.value })
      }
      case 'com.atproto.space.putRecord':
      case 'com.atproto.space.createRecord': {
        const rkey = body.rkey || `preview${Math.random().toString(36).slice(2, 12)}`
        const row = spaces.put(body.space, body.repo || fixture.did, body.collection, rkey, body.record)
        return ok({ uri: `${body.space}/${body.repo || fixture.did}/${body.collection}/${rkey}`, cid: row.cid })
      }
      case 'com.atproto.space.deleteRecord':
        spaces.del(body.space, body.repo || fixture.did, body.collection, body.rkey)
        return ok({})
      case 'com.atproto.simplespace.createSpace': {
        const skey = body.skey || `preview${Math.random().toString(36).slice(2, 10)}`
        const uri = `at://${fixture.did}/space/${body.type}/${skey}`
        spaces.addSpace(uri, body.type, skey)
        return ok({ uri })
      }
      case 'com.atproto.simplespace.getSpace':
        return ok({
          uri: params.space,
          readPolicy: { $type: 'com.atproto.simplespace.defs#memberListPolicy' },
          writePolicy: { $type: 'com.atproto.simplespace.defs#memberListPolicy' },
          appAccess: { $type: 'com.atproto.simplespace.defs#open' },
        })
      case 'com.atproto.simplespace.updateSpace':
        return ok({})
      case 'com.atproto.simplespace.deleteSpace':
        spaces.delSpace(body.space)
        return ok({})
      case 'com.atproto.simplespace.putMember':
        spaces.putMember(body.space, body.did, body.read !== false, body.write !== false)
        return ok({})
      case 'com.atproto.simplespace.removeMember':
        spaces.removeMember(body.space, body.did)
        return ok({})
      case 'com.atproto.simplespace.listMembers':
        return ok({ members: spaces.members(params.space) })
      default:
        return ok({})
    }
  }
  switch (method) {
    case 'com.atproto.repo.listRecords': {
      const rows = repo.list(params.collection)
      const limit = Math.max(1, Math.min(100, Number(params.limit) || 50))
      // Cursor = the index we got to. One page is usually enough, but the
      // loaders page until `cursor` is absent, so honour it properly.
      const start = params.cursor ? Number(params.cursor) || 0 : 0
      const page = rows.slice(start, start + limit)
      const next = start + limit < rows.length ? String(start + limit) : undefined
      return ok({ records: page.map(({ uri, cid, value }) => ({ uri, cid, value })), cursor: next })
    }
    case 'com.atproto.repo.getRecord': {
      const row = repo.get(params.collection, params.rkey)
      if (!row) return fail(`Could not locate record: ${params.collection}/${params.rkey}`, 'RecordNotFound')
      return ok({ uri: row.uri, cid: row.cid, value: row.value })
    }
    case 'com.atproto.repo.describeRepo':
      return ok({
        did: fixture.did,
        handle: fixture.handle,
        didDoc: {},
        collections: repo.collections(),
        handleIsCorrect: true,
      })
    case 'com.atproto.repo.putRecord':
    case 'com.atproto.repo.createRecord': {
      const collection = body.collection
      const rkey = body.rkey || `preview${Math.random().toString(36).slice(2, 12)}`
      const row = repo.put(collection, rkey, body.record)
      return ok({ uri: row.uri, cid: row.cid, commit: { cid: row.cid, rev: '1' }, validationStatus: 'valid' })
    }
    case 'com.atproto.repo.deleteRecord':
      repo.del(body.collection, body.rkey)
      return ok({ commit: { cid: 'bafyreipreviewdel', rev: '1' } })
    case 'com.atproto.repo.uploadBlob':
      return ok({ blob: { $type: 'blob', ref: { $link: 'bafkreipreviewblob' }, mimeType: 'image/jpeg', size: 1 } })
    case 'app.bsky.actor.getProfile':
      return ok({
        did: fixture.did,
        handle: fixture.handle,
        displayName: fixture.displayName,
        description: 'Headless preview harness fixture.',
        followersCount: 0,
        followsCount: 0,
        postsCount: 0,
      })
    default:
      // Anything the app grows later: a harmless empty success rather than a
      // thrown error that would trip the console-error check.
      return ok({})
  }
}

function handleBff(repo, fixture, pathname, searchParams, method, postData, spaces, loggedOut = false) {
  const route = pathname.slice(BFF_PATH.length) || '/'
  if (route === '/oauth/session') {
    // --logged-out: what the real BFF says to a browser with no session, so
    // Layout renders the landing page instead of the shell.
    if (loggedOut) return json({ authenticated: false })
    return json({
      authenticated: true,
      user: { did: fixture.did, handle: fixture.handle, displayName: fixture.displayName, avatar: null },
      // Gate 1 of two (docs/SPACES.md "Turning it on"): the backend has to have
      // asked for the `space:` OAuth grants. spaceService.probeSupport reads
      // exactly this before it will even try listSpaces.
      capabilities: { spaces: !!spaces },
    })
  }
  // The one read that can't go through the XRPC proxy: another member's
  // permissioned repo needs a space credential the confidential backend holds.
  if (route === '/spaces/read') {
    if (!spaces) return ok({ records: [], members: [], partial: false, failures: [] })
    let b = {}
    try {
      b = JSON.parse(postData || '{}')
    } catch {}
    const out = spaces.across(b.space, b.collections || [])
    return ok({ records: out.records, members: out.members, partial: false, failures: [] })
  }
  if (route === '/oauth/logout') return json({ success: true })
  if (route === '/oauth/upload-blob') {
    return ok({ blob: { $type: 'blob', ref: { $link: 'bafkreipreviewblob' }, mimeType: 'image/jpeg', size: 1 } })
  }
  if (route === '/oauth/proxy') {
    const xrpc = method.header || ''
    const params = Object.fromEntries(searchParams.entries())
    let body = {}
    if (postData) {
      try {
        body = JSON.parse(postData)
      } catch {}
    }
    return handleXrpc(repo, fixture, xrpc, params, body, spaces)
  }
  if (route.startsWith('/stripe/')) return json({ success: true, data: { configured: false } })
  if (route.startsWith('/moderation/')) return json({ success: true })
  return ok({})
}

// A believable empty answer for whatever third-party host the app reaches for.
// The type matters: index.html links Google Fonts, and answering a stylesheet
// with JSON makes the browser log a MIME error we'd then count as a failure.
// Web fonts: served from the local cache written by fetch-fonts.mjs when it
// exists (so type renders in Archivo, as in the artboards); stubbed otherwise.
const __FONT_DIR = __path.join(__path.dirname(__fileURLToPath(import.meta.url)), 'fonts')
function serveFont(url) {
  try {
    if (url.hostname === 'fonts.googleapis.com') {
      const p = __path.join(__FONT_DIR, 'fonts.css')
      if (__fs.existsSync(p)) return { status: 200, contentType: 'text/css', body: __fs.readFileSync(p, 'utf8') }
    }
    if (url.hostname === 'fonts.gstatic.com') {
      const p = __path.join(__FONT_DIR, __path.basename(url.pathname))
      if (__fs.existsSync(p)) return { status: 200, contentType: 'font/woff2', body: __fs.readFileSync(p) }
    }
  } catch {}
  return null
}

function stubExternal(url, resourceType, spaceMembers) {
  if (resourceType === 'stylesheet') return { status: 200, contentType: 'text/css', body: '/* preview stub */' }
  if (resourceType === 'font') return { status: 200, contentType: 'font/woff2', body: '' }
  if (resourceType === 'image') {
    return {
      status: 200,
      contentType: 'image/gif',
      body: Buffer.from('R0lGODlhAQABAIAAAAAAAP///yH5BAEAAAAALAAAAAABAAEAAAIBRAA7', 'base64'),
    }
  }
  if (url.hostname.endsWith('supabase.co')) return { status: 200, contentType: 'application/json', body: '[]' }
  if (url.pathname.includes('/xrpc/')) {
    const m = url.pathname.split('/xrpc/')[1] || ''
    if (m.includes('searchActorsTypeahead')) return json({ actors: [] })
    if (m.includes('getProfiles')) {
      // Under --spaces the member list has to read as people, not as truncated
      // DIDs: answer for the fixture's own group members and nobody else.
      if (spaceMembers) {
        const want = url.searchParams.getAll('actors')
        const profiles = want
          .map((d) => spaceMembers.find((m2) => m2.did === d))
          .filter(Boolean)
          .map((m2) => ({ did: m2.did, handle: m2.handle, displayName: m2.displayName, avatar: undefined }))
        if (profiles.length) return json({ profiles })
      }
      return json({ profiles: [] })
    }
    return json({})
  }
  return json({})
}

// ------------------------------------------------------------------ targeting

// A target string → { name, path, asSheet }.
function resolveTarget(raw, fixture) {
  const byName = (kind, label, suffix) => {
    const list = kind === 'folder' ? fixture.snapshot.folders : fixture.snapshot.trackers
    const want = label.trim().toLowerCase()
    const hit = list.find((t) => String(t.value?.name || '').toLowerCase() === want)
    if (!hit) {
      const names = list.map((t) => t.value?.name).join(', ')
      throw new Error(`No ${kind} named "${label}" in the fixture. Have: ${names}`)
    }
    const { collection, rkey } = splitUri(hit.uri)
    return `/profile/${fixture.did}/${collection}/${rkey}${suffix ? `/${suffix}` : ''}`
  }

  const [head, ...rest] = raw.split(':')
  const arg = rest.join(':')
  let path
  let asSheet = false
  switch (head) {
    case 'sheet':
      path = arg
      asSheet = true
      break
    case 'detail':
      path = byName('tracker', arg)
      asSheet = true
      break
    case 'log':
      path = byName('tracker', arg, 'log')
      asSheet = true
      break
    case 'history':
      path = byName('tracker', arg, 'history')
      asSheet = true
      break
    case 'folder':
      path = byName('folder', arg)
      asSheet = true
      break
    default:
      path = raw
  }
  if (!path.startsWith('/')) throw new Error(`Target "${raw}" must be a path starting with "/"`)
  return { name: slug(raw), path, asSheet }
}

const splitUri = (uri) => {
  const m = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/.exec(uri)
  return { did: m[1], collection: m[2], rkey: m[3] }
}

function slug(s) {
  const out = s
    .replace(/^\/+|\/+$/g, '')
    .replace(/to\.atpota\.tracker\./g, '')
    .replace(/did:plc:[a-z0-9]+/gi, 'me')
    .replace(/[^a-z0-9]+/gi, '-')
    .replace(/^-+|-+$/g, '')
    .toLowerCase()
  return out || 'home'
}

// ----------------------------------------------------------------------- main

async function main() {
  const opts = parseArgs(process.argv.slice(2))
  if (opts.help) {
    console.log(USAGE)
    return 0
  }

  const outDir = opts.outDir || OUT_DIR
  mkdirSync(outDir, { recursive: true })

  const now = new Date()
  const fixture = buildFixture(PREVIEW_DID, now, { theme: opts.theme })
  // The permissioned side, only when asked for. Off, the app sees a backend
  // with no `space:` grant — which is every deployment today.
  const spaceFixture = opts.spaces ? buildSpaceFixture(PREVIEW_DID, now) : null
  // The signed-in account is in its own group, so it has to resolve too —
  // otherwise its member row reads as a truncated DID.
  const spaceProfiles = opts.spaces
    ? [{ did: fixture.did, handle: fixture.handle, displayName: fixture.displayName }, ...SPACE_MEMBERS]
    : null

  const { chromium } = loadPlaywright()

  let server = null
  let origin = process.env.PREVIEW_URL
  if (origin) {
    origin = origin.replace(/\/+$/, '')
    if (!(await waitForServer(origin, 10_000))) throw new Error(`PREVIEW_URL ${origin} is not answering`)
  } else {
    const port = await freePort()
    server = await startDevServer(port)
    origin = server.origin
  }

  const browser = await chromium.launch({ args: ['--no-sandbox', '--disable-dev-shm-usage'] })
  const sizes = opts.size === 'both' ? ['phone', 'desktop'] : [opts.size]
  const problems = []
  const written = []

  try {
    for (const sizeName of sizes) {
      const size = SIZES[sizeName]
      // A fresh fake PDS per size: a click path that WRITES records must not
      // leave the desktop pass with two of everything the phone pass created.
      const repo = makeRepo(fixture)
      const spaces = makeSpaceRepo(spaceFixture)
      const context = await browser.newContext({
        viewport: size.viewport,
        deviceScaleFactor: size.deviceScaleFactor,
        isMobile: size.isMobile,
        hasTouch: size.hasTouch,
        colorScheme: opts.theme === 'dark' ? 'dark' : 'light',
        locale: 'en-GB',
        timezoneId: Intl.DateTimeFormat().resolvedOptions().timeZone,
        reducedMotion: 'reduce', // no crossfade mid-shot
      })

      // (3) Seed storage before ANY page script runs, so index.html's pre-paint
      //     script and trackerStore's cache read both see a signed-in user.
      //     Under --logged-out only the pre-paint keys land: no session hint,
      //     no token, no cache — a first visit.
      await context.addInitScript(
        ({ did, token, snapshot, mode, loggedOut }) => {
          try {
            if (!loggedOut) {
              localStorage.setItem('tracker-had-session', '1')
              localStorage.setItem('tracker-backend-did', did)
              localStorage.setItem('tracker-backend-session-' + did, token)
              localStorage.setItem('tracker-cache-v2-' + did, snapshot)
            }
            localStorage.setItem('tracker-color-mode', mode)
            localStorage.setItem('tracker-color-scheme', 'sky')
            localStorage.setItem('tracker-ui-style', 'default')
            localStorage.setItem('tracker-hand', 'right')
            localStorage.setItem('tracker-notif-seen-' + did, String(Date.now()))
          } catch {}
        },
        {
          did: fixture.did,
          token: SESSION_TOKEN,
          snapshot: JSON.stringify(fixture.snapshot),
          mode: opts.theme,
          loggedOut: opts.loggedOut,
        },
      )

      // (2) The fake BFF …
      await context.route(`**${BFF_PATH}/**`, async (route) => {
        const req = route.request()
        const url = new URL(req.url())
        const res = handleBff(
          repo,
          fixture,
          url.pathname,
          url.searchParams,
          { http: req.method(), header: req.headers()['x-xrpc-method'] },
          req.postData(),
          spaces,
          opts.loggedOut,
        )
        await route.fulfill(res)
      })

      // … and everything that isn't this dev server.
      await context.route(
        (url) => url.hostname !== '127.0.0.1' && url.hostname !== 'localhost',
        async (route) => {
          const req = route.request()
          const u = new URL(req.url())
          await route.fulfill(serveFont(u) || stubExternal(u, req.resourceType(), spaceProfiles))
        },
      )

      const page = await context.newPage()
      const tag = (t) => `[${sizeName}] ${t}`
      page.on('console', (m) => {
        if (opts.verbose) console.log(`    [console.${m.type()}] ${m.text().slice(0, 400)}`)
        if (m.type() !== 'error') return
        const text = m.text()
        // Vite's own dev noise about a stubbed request isn't an app failure.
        if (/Failed to load resource/.test(text)) return
        problems.push(tag(`console.error: ${text}`))
      })
      page.on('pageerror', (e) => {
        if (opts.verbose) console.log(`    [pageerror] ${e.stack || e.message}`)
        problems.push(tag(`pageerror: ${e.message}`))
      })
      page.on('requestfailed', (r) => {
        if (opts.verbose) console.log(`    [requestfailed] ${r.url()} ${r.failure()?.errorText || ''}`)
      })

      for (const rawTarget of opts.targets) {
        const target = resolveTarget(rawTarget, fixture)
        if (target.asSheet && !size.isMobile) {
          console.log(`  note: ${rawTarget} renders as a PAGE at desktop width — sheets are mobile-only.`)
        }
        await gotoTarget(page, origin, target)
        await waitForApp(page, opts.loggedOut)
        // --safe-area: stand in for the status bar and the home indicator. The
        // app reads every inset through --safe-top / --safe-bottom (theme.css),
        // so overriding the two tokens on :root is exactly what env() would do
        // on the device; the tinted bands show what iOS would cover.
        if (opts.safeArea) {
          await page.evaluate(({ top, bottom }) => {
            const r = document.documentElement
            r.style.setProperty('--safe-top', top + 'px')
            r.style.setProperty('--safe-bottom', bottom + 'px')
          }, opts.safeArea)
          await page.waitForTimeout(120)
        }
        // Scripted steps (--click / --type / --press), applied to every target
        // in this run, in order. A click finds a button/link/role by its
        // accessible name first, then any visible text; `sel:` prefixes a CSS
        // selector; `nth:<n>:<text>` picks the n-th (0-based) text match.
        for (const step of opts.steps) {
          try {
            if (step.kind === 'press') {
              await page.keyboard.press(step.arg)
            } else if (step.kind === 'type') {
              await page.keyboard.type(step.arg, { delay: 10 })
            } else {
              let m = /^nth:(\d+):(.*)$/.exec(step.arg)
              const nth = m ? Number(m[1]) : 0
              const text = m ? m[2] : step.arg
              let loc
              if (text.startsWith('sel:')) loc = page.locator(text.slice(4)).nth(nth)
              else {
                // Exact accessible-name matches first ('Day' must not resolve to
                // 'Today'), then substring matches, then any visible text.
                outer: for (const exact of [true, false]) {
                  for (const role of ['button', 'link', 'tab', 'radio', 'menuitem']) {
                    const byRole = page.getByRole(role, { name: text, exact })
                    if ((await byRole.count()) > nth) { loc = byRole.nth(nth); break outer }
                  }
                }
                if (!loc) {
                  const exactText = page.getByText(text, { exact: true })
                  loc = (await exactText.count()) > nth ? exactText.nth(nth) : page.getByText(text, { exact: false }).nth(nth)
                }
              }
              await loc.click({ timeout: 4000 })
            }
            await page.waitForTimeout(350)
          } catch (e) {
            problems.push(tag(`step ${step.kind} "${step.arg}" failed on ${target.path}: ${String(e.message || e).split('\n')[0]}`))
            break
          }
        }
        if (opts.wait) await page.waitForTimeout(opts.wait)

        const overlay = await page.locator('vite-error-overlay').count()
        if (overlay) {
          const text = await page.locator('vite-error-overlay').first().innerText().catch(() => '(overlay)')
          problems.push(tag(`vite error overlay on ${target.path}: ${text.slice(0, 500)}`))
        }
        const rootEmpty = await page.evaluate(() => !document.getElementById('root')?.firstElementChild)
        if (rootEmpty) problems.push(tag(`#root rendered nothing on ${target.path}`))

        if (opts.safeArea) {
          await page.evaluate(({ top, bottom }) => {
            document.querySelectorAll('[data-preview-overlay]').forEach((n) => n.remove())
            const band = (css) => {
              const d = document.createElement('div')
              d.setAttribute('data-preview-overlay', '')
              d.setAttribute('style', 'position:fixed;left:0;right:0;z-index:2147483647;pointer-events:none;background:rgba(192,57,43,.28);' + css)
              document.body.appendChild(d)
            }
            band('top:0;height:' + top + 'px')
            band('bottom:0;height:' + bottom + 'px')
          }, opts.safeArea)
        }
        const file = join(outDir, `${target.name}${opts.tag ? '-' + opts.tag : ''}-${sizeName}.png`)
        await page.screenshot({ path: file, fullPage: opts.full })
        written.push(file)
        console.log(`  ${target.path}  ->  ${file}`)
      }

      await context.close()
    }
  } finally {
    await browser.close()
    if (server && !opts.keep) server.child.kill('SIGTERM')
  }

  if (opts.keep && server) console.log(`\nDev server left running at ${server.origin} (VITE_BACKEND_URL=${server.origin}${BFF_PATH})`)

  if (problems.length) {
    console.error(`\n${problems.length} page error(s):`)
    for (const p of problems) console.error(`  - ${p}`)
    return 1
  }
  console.log(`\n${written.length} screenshot(s) in ${outDir}`)
  return 0
}

// Navigate, opening record permalinks AS SHEETS when asked: classifyLocation
// only makes a bottom sheet when history state carries a `background` AND the
// viewport is mobile, so a cold load of /profile/:did/:nsid/:rkey is a PAGE.
// We reproduce the in-app tap by pushing react-router's own history-state
// shape ({ usr, key, idx }) and firing popstate.
async function gotoTarget(page, origin, target) {
  if (!target.asSheet) {
    await page.goto(origin + target.path, { waitUntil: 'domcontentloaded' })
    return
  }
  await page.goto(origin + '/', { waitUntil: 'domcontentloaded' })
  await waitForApp(page)
  await page.evaluate((path) => {
    const idx = (window.history.state?.idx ?? 0) + 1
    window.history.pushState(
      { usr: { background: { pathname: '/', search: '' } }, key: 'preview' + idx, idx },
      '',
      path,
    )
    window.dispatchEvent(new PopStateEvent('popstate', { state: window.history.state }))
  }, target.path)
  await page.waitForTimeout(350)
}

// "Ready" means: the authenticated shell is up (it owns the dock / desktop nav
// — the logged-out landing page is `.mt-landing` and the pre-auth splash an
// empty app shell), and no skeleton is left on screen. On surfaces that list
// trackers we additionally hold out for a fixture name, so we never shoot the
// loading state. Under --logged-out "ready" is the landing page itself with
// its sample week drawn (the sample shares three names with the fixture).
const FIXTURE_NAME_RE = /Reading time|Garden log|Kitchen reno|Strength log/

async function waitForApp(page, loggedOut = false) {
  // `attached`, not `visible`: the pre-auth splash IS an empty, zero-height
  // `.mt-app`, so a visibility wait would sit there until it timed out.
  await page.waitForSelector('.mt-app', { state: 'attached', timeout: 30_000 })
  if (loggedOut) {
    await page.waitForSelector('.mt-landing', { state: 'attached', timeout: 30_000 })
    await page.waitForFunction((src) => new RegExp(src).test(document.body.textContent || ''), FIXTURE_NAME_RE.source, {
      timeout: 30_000,
    })
    await page.evaluate(() => document.fonts?.ready).catch(() => {})
    await page.waitForTimeout(250)
    return
  }
  if (await page.locator('.mt-landing').count()) {
    throw new Error('The landing page rendered — the fake /oauth/session was not accepted.')
  }
  // `attached` again: the dock is display:none at desktop widths (the side
  // rail takes over) and the locator resolves to the dock first.
  await page.waitForSelector('.mt-dock, .mt-desk-nav', { state: 'attached', timeout: 30_000 })
  // The page-level boot skeleton only (a screen's own inner bones may
  // legitimately outlive it): the shell's aria-hidden multitrack.
  await page.waitForFunction(
    () => !document.querySelector('.mt-page > .mt-tl[aria-hidden="true"]'),
    null,
    { timeout: 30_000 }
  )
  // Tracker names, when this surface has any to show — bounded, because
  // /settings and /leaderboard legitimately have none.
  await page
    .waitForFunction((src) => new RegExp(src).test(document.body.textContent || ''), FIXTURE_NAME_RE.source, {
      timeout: 4_000,
    })
    .catch(() => {})
  await page.evaluate(() => document.fonts?.ready).catch(() => {})
  await page.waitForTimeout(250)
}

main()
  .then((code) => process.exit(code))
  .catch((e) => {
    console.error(e?.stack || String(e))
    process.exit(1)
  })
