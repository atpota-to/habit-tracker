#!/usr/bin/env node
/**
 * publish-lexicons: put every lexicon in lexicons/ on the network, so other
 * services can resolve them by NSID (atproto lexicon resolution).
 *
 * Why it matters here: when ENABLE_SPACES asks for a typed space grant
 * (`space:to.atpota.tracker.personal?…`), a Bluesky authorization server
 * resolves each space type's declaration at consent and refuses the whole
 * sign-in with `invalid_scope` if it can't. So the space lexicons must be
 * published, and the DNS record below in place, BEFORE spaces are turned on
 * (docs/SETUP.md orders the steps). A token's collections come from the
 * declaration as published, so a change to a declaration's collections (the
 * group type gaining to.atpota.tracker.membership) has to be published
 * before the code that writes the new collection ships.
 *
 * What it does:
 *   1. signs in to the publishing account with an app password
 *      (com.atproto.server.createSession);
 *   2. writes each lexicon as a `com.atproto.lexicon.schema` record in that
 *      account's public repo, rkey = the lexicon's NSID
 *      (com.atproto.repo.putRecord; re-running replaces them);
 *   3. prints the DNS TXT record(s) that point each NSID authority at the
 *      account: `_lexicon.<authority, reversed> TXT "did=<did>"`.
 *
 * Environment:
 *   LEXICON_HANDLE        the publishing account's handle (or DID)
 *   LEXICON_APP_PASSWORD  an app password for it (never the account password)
 *   LEXICON_PDS           optional: its PDS (https://…); found from the handle
 *                         otherwise (the handle's DID, then its DID document)
 *   PLC_DIRECTORY         optional: the PLC directory for a did:plc
 *                         (https://plc.directory by default)
 *
 *   node scripts/publish-lexicons.mjs --dry-run   validate and print, write nothing
 *   node scripts/publish-lexicons.mjs             publish
 *
 * Not run by any check or build: it writes to a real account.
 */
import { readdirSync, readFileSync } from 'node:fs'
import { join, dirname } from 'node:path'
import { fileURLToPath } from 'node:url'

const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const dir = join(root, 'lexicons')
const DRY = process.argv.includes('--dry-run')
const SCHEMA = 'com.atproto.lexicon.schema'

const die = (msg) => {
  console.error(`✗ ${msg}`)
  process.exit(1)
}

// ---- the lexicons ----

const docs = readdirSync(dir)
  .filter((f) => f.endsWith('.json'))
  .sort()
  .map((f) => {
    let doc
    try {
      doc = JSON.parse(readFileSync(join(dir, f), 'utf8'))
    } catch (e) {
      die(`${f}: invalid JSON (${e.message})`)
    }
    if (doc?.lexicon !== 1 || typeof doc.id !== 'string' || `${doc.id}.json` !== f) die(`${f}: not a lexicon named for its file (run npm run lint:lexicons)`)
    return doc
  })

/** The NSID's authority as a domain: to.atpota.tracker.group → tracker.atpota.to. */
function authorityDomain(nsid) {
  return String(nsid).split('.').slice(0, -1).reverse().join('.')
}
const domains = [...new Set(docs.map((d) => authorityDomain(d.id)))].sort()

// ---- the account ----

async function json(url, init) {
  const res = await fetch(url, { ...init, redirect: 'error', signal: AbortSignal.timeout(15000) })
  const body = await res.json().catch(() => ({}))
  if (!res.ok) {
    const err = new Error(`${res.status} ${body?.error || ''} ${body?.message || ''}`.trim())
    err.status = res.status
    throw err
  }
  return body
}

async function didOfHandle(handle) {
  if (handle.startsWith('did:')) return handle
  try {
    const res = await fetch(`https://${handle}/.well-known/atproto-did`, { redirect: 'error', signal: AbortSignal.timeout(10000) })
    const text = (await res.text()).trim()
    if (res.ok && text.startsWith('did:')) return text
  } catch {}
  die(`couldn’t find the DID for ${handle} (set LEXICON_PDS, or use the DID as LEXICON_HANDLE)`)
}

async function pdsOfDid(did) {
  const plc = (process.env.PLC_DIRECTORY || 'https://plc.directory').replace(/\/+$/, '')
  let doc
  if (did.startsWith('did:plc:')) doc = await json(`${plc}/${encodeURIComponent(did)}`)
  else if (did.startsWith('did:web:')) doc = await json(`https://${decodeURIComponent(did.slice(8).split(':')[0])}/.well-known/did.json`)
  else die(`unsupported DID method: ${did}`)
  const svc = (doc?.service || []).find((s) => s?.id === '#atproto_pds' || s?.id === `${did}#atproto_pds`)
  if (!svc?.serviceEndpoint) die(`${did} has no #atproto_pds service`)
  return String(svc.serviceEndpoint).replace(/\/+$/, '')
}

console.log(`${docs.length} lexicons, ${domains.length} authority domain${domains.length === 1 ? '' : 's'}:`)
for (const d of docs) console.log(`  ${d.id}  (${d.defs?.main?.type || '?'})`)

if (DRY) {
  console.log('\nDry run: nothing written. After publishing, add:')
  for (const d of domains) console.log(`  _lexicon.${d}  TXT  "did=<the publishing account's DID>"`)
  process.exit(0)
}

const handle = String(process.env.LEXICON_HANDLE || '').trim().replace(/^@/, '')
const password = String(process.env.LEXICON_APP_PASSWORD || '')
if (!handle || !password) die('set LEXICON_HANDLE and LEXICON_APP_PASSWORD (an app password), or pass --dry-run')

let pds = String(process.env.LEXICON_PDS || '').trim().replace(/\/+$/, '')
if (!pds) pds = await pdsOfDid(await didOfHandle(handle))
if (!/^https:\/\//.test(pds)) die(`the PDS must be an https:// address (got ${pds})`)

const session = await json(`${pds}/xrpc/com.atproto.server.createSession`, {
  method: 'POST',
  headers: { 'content-type': 'application/json' },
  body: JSON.stringify({ identifier: handle, password }),
}).catch((e) => die(`couldn’t sign in as ${handle} (${e.message})`))
const did = session.did
console.log(`\nSigned in as ${session.handle || handle} (${did}) on ${pds}`)

let failed = 0
for (const doc of docs) {
  try {
    await json(`${pds}/xrpc/com.atproto.repo.putRecord`, {
      method: 'POST',
      headers: { 'content-type': 'application/json', authorization: `Bearer ${session.accessJwt}` },
      body: JSON.stringify({ repo: did, collection: SCHEMA, rkey: doc.id, record: { $type: SCHEMA, ...doc } }),
    })
    console.log(`  ✓ ${doc.id}`)
  } catch (e) {
    failed++
    console.error(`  ✗ ${doc.id}: ${e.message}`)
  }
}

console.log('\nAdd this DNS record (one per authority domain), then wait for it to resolve:')
for (const d of domains) console.log(`  _lexicon.${d}  TXT  "did=${did}"`)
if (failed) die(`${failed} lexicon(s) didn’t publish`)
console.log('\nPublished. Turn ENABLE_SPACES on only once the DNS record resolves.')
