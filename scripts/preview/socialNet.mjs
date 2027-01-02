// The other hosts the app reaches, answered consistently with the social
// fixture (shoot.mjs --social, and --logged-out, whose visitor reads public
// pages off the owner's PDS with the AppView dark; the identity half alone
// for --referral):
//
//   the public Bluesky AppView (utils/appViewService.js, public.api.bsky.app)
//     app.bsky.actor.getProfiles (25 actors at most, as Bluesky enforces),
//     app.bsky.actor.getProfile, app.bsky.actor.searchActorsTypeahead,
//     app.bsky.graph.getFollows (from the app.bsky.graph.follow records in
//     that person's repo: Alex follows Priya and Ben there under --social),
//     com.atproto.identity.resolveHandle
//   typeahead.waow.tech, asked first when someone looks for a person: its
//     app.bsky.actor.searchActorsTypeahead, with the same people
//   the PLC directory (utils/plcDirectoryService.js, plc.directory)
//   the PDS's /.well-known/oauth-protected-resource (its sign-in host)
//     GET /<did> -> a DID document whose #atproto_pds is the fake PDS
//   that fake PDS (socialFixture.mjs#SOCIAL_PDS), everyone's public repo
//     com.atproto.repo.getRecord, listRecords (newest first, as a PDS pages
//     them), describeRepo; Alex's own repo is the harness's live in-memory
//     one, so a write made during a click path reads back here too. Under
//     --pds (flags.mjs#parsePds) it goes wrong, for everyone or one person,
//     every read or one method (hold:alex/listRecords: a page's entries
//     wait while its record answers): error answers 502, hold is held
//     until the shot (held(), which shoot.mjs waits on before asking
//     handle())
//
// And, whatever the flags, the signed-in account's own host (OWN_PDS,
// ownHostAnswer below): what the session's answer names, where the app reads
// its own public records straight from (src/services/ownRepo.js). A host of
// its own, so that --pds never reaches the account's own reads.
//
// Anything else returns null and falls through to shoot.mjs#stubExternal
// (images there stay a 1x1 GIF). Every answer carries
// Access-Control-Allow-Origin, as the real hosts do.

import { BLOCKED } from './fixture.mjs'
import { SOCIAL_PDS } from './socialFixture.mjs'

const APPVIEW_HOST = 'public.api.bsky.app'
const PEOPLE_HOST = 'typeahead.waow.tech'
const PEOPLE_SEARCH = 'app.bsky.actor.searchActorsTypeahead'
const BSKY_FOLLOW = 'app.bsky.graph.follow'
const PLC_HOST = 'plc.directory'
const PDS_HOST = new URL(SOCIAL_PDS).host

const answer = (body, status = 200) => ({
  status,
  contentType: 'application/json',
  headers: { 'access-control-allow-origin': '*', 'cache-control': 'no-store' },
  body: JSON.stringify(body),
})
const lower = (s) => String(s || '').trim().toLowerCase().replace(/^@/, '')

/** The account's own host, as /oauth/session names it (`pds`). */
export const OWN_PDS = 'https://home.preview.test'
/** What it is under --pictures: one of Bluesky's hosts, whose pictures Bluesky's picture host has small (pictures.mjs). */
export const OWN_BSKY_PDS = 'https://home.us-east.host.bsky.network'

/** The DID document of `p` ({ did, handle }), whose repo is at `pds`. */
export const didDoc = (p, pds = SOCIAL_PDS) => ({
  '@context': ['https://www.w3.org/ns/did/v1'],
  id: p.did,
  alsoKnownAs: [`at://${p.handle}`],
  verificationMethod: [],
  service: [{ id: '#atproto_pds', type: 'AtprotoPersonalDataServer', serviceEndpoint: pds }],
})

// getRecord and listRecords (newest first) over `rows(collection)`, as a PDS
// answers them. `afterAll`: the cursor comes after every page with a record
// in it, the last one too, as the reference PDS gives it.
export function repoAnswer(method, q, { did, rows, afterAll = false }) {
  const key = (r) => r.uri.split('/').pop()
  const collection = q.get('collection')
  if (method === 'com.atproto.repo.getRecord') {
    const rkey = q.get('rkey')
    const row = rows(collection).find((r) => key(r) === rkey)
    return row ? answer({ uri: row.uri, cid: row.cid, value: row.value }) : answer({ error: 'RecordNotFound', message: `Could not locate record: at://${did}/${collection}/${rkey}` }, 400)
  }
  if (method !== 'com.atproto.repo.listRecords') return null
  const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 50))
  const reverse = q.get('reverse') === 'true'
  const sorted = [...rows(collection)].sort((a, b) => (key(a) < key(b) ? 1 : key(a) > key(b) ? -1 : 0))
  if (reverse) sorted.reverse()
  const cursor = q.get('cursor')
  const from = cursor ? sorted.filter((r) => (reverse ? key(r) > cursor : key(r) < cursor)) : sorted
  const page = from.slice(0, limit)
  return answer({ records: page.map((r) => ({ uri: r.uri, cid: r.cid, value: r.value })), ...(from.length > limit || (afterAll && page.length) ? { cursor: key(page[page.length - 1]) } : {}) })
}

/**
 * What the account's own host answers to `url`, or null when it isn't asked.
 * `repoOf(did)`: that account's in-memory repo (makeRepo in shoot.mjs), null
 * for one it doesn't hold.
 */
export function ownHostAnswer(url, repoOf) {
  if (url.origin !== OWN_PDS && url.origin !== OWN_BSKY_PDS) return null
  const did = url.searchParams.get('repo')
  const repo = repoOf(did)
  if (!repo) return answer({ error: 'InvalidRequest', message: `Could not find repo: ${did}` }, 400)
  const method = url.pathname.startsWith('/xrpc/') ? url.pathname.slice('/xrpc/'.length) : ''
  return repoAnswer(method, url.searchParams, { did, rows: (c) => repo.list(c), afterAll: true }) || answer({ error: 'MethodNotImplemented', message: 'Method Not Implemented' }, 501)
}

/**
 * `directory`: Map did -> person (socialFixture.mjs#buildDirectory).
 * `repos`: the social fixture's repos, or null for identity only.
 * `liveRepo`: the harness's own repo for `did` (makeRepo in shoot.mjs).
 * `counts(did)`: { followers, follows } for a profile view, optional (0
 * without: --logged-out with the AppView dark has no graph to count).
 * `pds`: --pds, `{ mode: 'error' | 'hold', did, method }` (`did` null: every
 * repo on the PDS, an unknown one too, as a host that is down; `method` null:
 * every read, else only that one, 'com.atproto.repo.listRecords'), or null.
 * `faceOf(did)`: --pictures, everyone's Bluesky picture; without, nobody has one.
 */
export function makeSocialNet({ directory, repos = null, liveRepo = null, did = null, counts = null, pds: failing = null, faceOf = null }) {
  const people = new Map(directory)
  for (const b of BLOCKED) if (!people.has(b.did)) people.set(b.did, { key: b.did, did: b.did, handle: b.handle, displayName: '', description: '' })
  const byHandle = new Map([...people.values()].map((p) => [lower(p.handle), p]))
  const find = (actor) => people.get(actor) || byHandle.get(lower(actor)) || null

  const profileView = (p) => ({
    did: p.did,
    handle: p.handle,
    displayName: p.displayName || undefined,
    description: p.description || undefined,
    avatar: faceOf?.(p.did),
    followersCount: counts ? counts(p.did).followers : 0,
    followsCount: counts ? counts(p.did).follows : 0,
    postsCount: 0,
    indexedAt: '2026-01-01T00:00:00.000Z',
  })

  // Someone's Bluesky follows (app.bsky.graph.follow in their repo), newest
  // first, as getFollows pages them: { subject did, rkey }.
  const bskyFollows = (actorDid) =>
    rowsOf(actorDid, BSKY_FOLLOW)
      .map((r) => ({ subject: r.value?.subject, rkey: r.uri.split('/').pop() }))
      .filter((f) => f.subject)
      .sort((a, b) => (a.rkey < b.rkey ? 1 : a.rkey > b.rkey ? -1 : 0))

  function appView(method, q) {
    switch (method) {
      case 'app.bsky.actor.getProfiles': {
        // Bluesky refuses more than 25 actors in one call; so does this.
        const actors = q.getAll('actors')
        if (actors.length > 25) return answer({ error: 'InvalidRequest', message: `actors must not have more than 25 elements (got ${actors.length})` }, 400)
        return answer({ profiles: actors.map(find).filter(Boolean).map(profileView) })
      }
      case 'app.bsky.graph.getFollows': {
        const p = find(q.get('actor') || '')
        if (!p) return answer({ error: 'InvalidRequest', message: 'Profile not found' }, 400)
        const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 50))
        const cursor = q.get('cursor')
        const all = bskyFollows(p.did).filter((f) => !cursor || f.rkey < cursor)
        const page = all.slice(0, limit)
        return answer({
          subject: profileView(p),
          follows: page.map((f) => find(f.subject)).filter(Boolean).map(profileView),
          ...(all.length > limit ? { cursor: page[page.length - 1].rkey } : {}),
        })
      }
      case 'app.bsky.actor.getProfile': {
        const p = find(q.get('actor'))
        return p ? answer(profileView(p)) : answer({ error: 'InvalidRequest', message: 'Profile not found' }, 400)
      }
      case 'com.atproto.identity.resolveHandle': {
        const p = byHandle.get(lower(q.get('handle')))
        return p ? answer({ did: p.did }) : answer({ error: 'InvalidRequest', message: 'Unable to resolve handle' }, 400)
      }
      case PEOPLE_SEARCH: {
        const term = lower(q.get('q') || q.get('term'))
        const limit = Math.max(1, Math.min(100, Number(q.get('limit')) || 10))
        if (!term) return answer({ actors: [] })
        const score = (p) => {
          const h = lower(p.handle)
          const words = lower(p.displayName).split(/\s+/)
          if (h.startsWith(term)) return 0
          if (words.some((w) => w.startsWith(term)) || lower(p.displayName).startsWith(term)) return 1
          if (h.includes(term) || lower(p.displayName).includes(term)) return 2
          return -1
        }
        const hits = []
        for (const p of people.values()) {
          const s = score(p)
          if (s >= 0) hits.push({ p, s: s + (p.crowd ? 10 : 0) })
        }
        hits.sort((a, b) => a.s - b.s)
        return answer({ actors: hits.slice(0, limit).map(({ p }) => profileView(p)) })
      }
      default:
        return null
    }
  }

  // The rows of one collection in someone's repo, as { uri, cid, value }.
  const rowsOf = (repoDid, collection) => {
    if (repoDid === did && liveRepo) return liveRepo.list(collection)
    return repos?.[repoDid]?.[collection] || []
  }
  const collectionsOf = (repoDid) => {
    if (repoDid === did && liveRepo) return liveRepo.collections()
    return Object.entries(repos?.[repoDid] || {})
      .filter(([, rows]) => rows.length)
      .map(([c]) => c)
  }

  // --pds: does this read of `repo` on the people's PDS go wrong?
  const fails = (repo, method) => !!failing && (!failing.method || failing.method === method) && (!failing.did || find(repo || '')?.did === failing.did)

  function pds(method, q) {
    if (fails(q.get('repo'), method) && failing.mode === 'error') return answer({ error: 'InternalServerError', message: 'The PDS did not answer (preview --pds error)' }, 502)
    const p = find(q.get('repo') || '')
    if (!p) return answer({ error: 'InvalidRequest', message: `Could not find repo: ${q.get('repo')}` }, 400)
    if (method === 'com.atproto.repo.describeRepo') return answer({ did: p.did, handle: p.handle, didDoc: didDoc(p), collections: collectionsOf(p.did), handleIsCorrect: true })
    return repoAnswer(method, q, { did: p.did, rows: (c) => rowsOf(p.did, c) })
  }

  /** A response for `url`, or null to let the default stub answer. */
  function handle(url, resourceType) {
    if (resourceType === 'image' || resourceType === 'stylesheet' || resourceType === 'font') return null
    const xrpc = url.pathname.startsWith('/xrpc/') ? url.pathname.slice('/xrpc/'.length) : null
    if (url.host === PEOPLE_HOST && xrpc === PEOPLE_SEARCH) return appView(xrpc, url.searchParams)
    if (url.host === APPVIEW_HOST && xrpc) return appView(xrpc, url.searchParams)
    if (!repos) return null // --referral alone: identity only
    if (url.host === PLC_HOST) {
      const id = decodeURIComponent(url.pathname.slice(1))
      const p = people.get(id)
      return p && !id.includes('/') ? answer(didDoc(p)) : answer({ message: `DID not registered: ${id}` }, 404)
    }
    if (url.host === PDS_HOST && xrpc) return pds(xrpc, url.searchParams)
    // Where its accounts sign in (services/identityService.js#resolveSignInHost):
    // the sign-in page's "Continue at bsky.social", as a Bluesky-hosted PDS says.
    if (url.host === PDS_HOST && url.pathname === '/.well-known/oauth-protected-resource') {
      return answer({ resource: SOCIAL_PDS, authorization_servers: ['https://bsky.social'] })
    }
    return null
  }

  /** --pds hold: is `url` a read to hold until the shot (then answered by handle())? */
  function held(url, resourceType) {
    if (resourceType === 'image' || resourceType === 'stylesheet' || resourceType === 'font') return false
    return !!repos && failing?.mode === 'hold' && url.host === PDS_HOST && url.pathname.startsWith('/xrpc/') && fails(url.searchParams.get('repo'), url.pathname.slice('/xrpc/'.length))
  }

  return { handle, held, find }
}
