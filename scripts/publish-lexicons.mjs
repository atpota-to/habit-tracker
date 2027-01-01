// Publish lexicons/*.json as com.atproto.lexicon.schema records (rkey = the
// NSID) in the brand account's public repo, so any app or host can look up
// what an app.ethogram.* record is. A host resolves an NSID through the DNS
// TXT record _lexicon.<authority> (did=<this account>), then reads the record.
//
//   node scripts/publish-lexicons.mjs            what would change; no sign-in
//   node scripts/publish-lexicons.mjs --publish  write it, then read it back
//
// .github/workflows/lexicons.yml runs the second on every push to main that
// changes one. --publish signs in with an app password from
// ETHO_GRAM_PASSWORD, which is never printed. A schema already published word
// for word is left alone, and one published here that has no file any more is
// named, never deleted. Behind a proxy, run it with NODE_USE_ENV_PROXY=1.
import { readdirSync, readFileSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'
import { isDeepStrictEqual } from 'node:util'

const DID = 'did:plc:t6nrcpfchakxdkz7zzeahgkd'
const COLLECTION = 'com.atproto.lexicon.schema'
const publish = process.argv.includes('--publish')
const dir = join(dirname(fileURLToPath(import.meta.url)), '..', 'lexicons')

async function call(url, { method = 'GET', body, token } = {}) {
  const res = await fetch(url, {
    method,
    headers: {
      ...(body ? { 'content-type': 'application/json' } : {}),
      ...(token ? { authorization: `Bearer ${token}` } : {}),
    },
    body: body ? JSON.stringify(body) : undefined,
    signal: AbortSignal.timeout(30_000),
  })
  const text = await res.text()
  let json = null
  try { json = text ? JSON.parse(text) : {} } catch { /* not JSON */ }
  if (!res.ok || json === null) {
    const nsid = new URL(url).pathname.split('/').pop()
    throw new Error(`${nsid}: HTTP ${res.status} ${json?.error ?? ''} ${json?.message ?? ''}`.trim())
  }
  return json
}

const didDoc = await call(`https://plc.directory/${DID}`)
const pds = didDoc.service?.find((s) => s.id === '#atproto_pds')?.serviceEndpoint
if (didDoc.id !== DID || !pds?.startsWith('https://')) throw new Error('No PDS in the DID document')
const xrpc = (nsid) => `${pds}/xrpc/${nsid}`

async function published() {
  const out = new Map()
  let cursor = ''
  do {
    const q = new URLSearchParams({ repo: DID, collection: COLLECTION, limit: '100', ...(cursor ? { cursor } : {}) })
    const page = await call(`${xrpc('com.atproto.repo.listRecords')}?${q}`)
    for (const r of page.records) out.set(r.uri.split('/').pop(), r.value)
    cursor = page.records.length ? page.cursor : ''
  } while (cursor)
  return out
}

const files = readdirSync(dir).filter((f) => f.endsWith('.json')).sort()
const records = files.map((f) => {
  const doc = JSON.parse(readFileSync(join(dir, f), 'utf8'))
  if (`${doc.id}.json` !== f || doc.lexicon !== 1) throw new Error(`${f}: its id or its version is wrong`)
  return { $type: COLLECTION, ...doc }
})

console.log(`${didDoc.alsoKnownAs?.[0] ?? DID} (${DID}) at ${pds}`)
const before = await published()
const todo = records.filter((r) => !isDeepStrictEqual(before.get(r.id), r))
for (const r of todo) console.log(`${before.has(r.id) ? 'change' : 'new   '} ${r.id}`)
for (const id of before.keys()) if (!records.some((r) => r.id === id)) console.log(`no file for ${id}, left as it is`)
console.log(`${records.length} files, ${todo.length} to write`)

if (publish && todo.length) {
  const password = process.env.ETHO_GRAM_PASSWORD?.trim()
  if (!password) {
    console.error('ETHO_GRAM_PASSWORD is not set here, so nothing was written (docs/SETUP.md §7).')
    process.exit(1)
  }
  const session = await call(xrpc('com.atproto.server.createSession'), {
    method: 'POST',
    body: { identifier: DID, password },
  })
  try {
    if (session.did !== DID) throw new Error('Signed in as another account, so nothing was written')
    for (const record of todo) {
      await call(xrpc('com.atproto.repo.putRecord'), {
        method: 'POST',
        token: session.accessJwt,
        body: { repo: DID, collection: COLLECTION, rkey: record.id, record },
      })
      console.log(`wrote  ${record.id}`)
    }
  } finally {
    await call(xrpc('com.atproto.server.deleteSession'), { method: 'POST', token: session.refreshJwt })
      .catch((e) => console.error(`Signing out failed: ${e.message}`))
  }
  const after = await published()
  const wrong = records.filter((r) => !isDeepStrictEqual(after.get(r.id), r))
  if (wrong.length) {
    console.error(`Read back wrong or missing: ${wrong.map((r) => r.id).join(', ')}`)
    process.exit(1)
  }
  console.log(`Published: all ${records.length} read back as written.`)
}
