#!/usr/bin/env node
/**
 * check-oauth-scopes — what sign-in asks for (backend/lib/scopes.js), how a
 * granted scope is read, and the frontend's reading of it
 * (oauth-client-backend.js#grantAllowsWrite).
 *
 *   node scripts/check-oauth-scopes.mjs     → exits 0, prints a line per group
 */
import { createRequire } from 'node:module'
import { readdirSync, readFileSync } from 'node:fs'
import { dirname, join } from 'node:path'
import { fileURLToPath } from 'node:url'

const require = createRequire(import.meta.url)
const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const S = require('../backend/lib/scopes.js')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`  ✗ ${what}`)
  }
}
async function group(name, fn) {
  const before = failures
  try {
    await fn()
  } catch (e) {
    failures++
    console.error(`  ✗ ${name} threw: ${e.stack || e}`)
  }
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}
const same = (a, b) => JSON.stringify(a) === JSON.stringify(b)

await group('app collections match the record lexicons', () => {
  const records = readdirSync(join(root, 'lexicons'))
    .filter((f) => f.endsWith('.json'))
    .map((f) => JSON.parse(readFileSync(join(root, 'lexicons', f), 'utf8')))
    .filter((doc) => doc?.defs?.main?.type === 'record')
    .map((doc) => doc.id)
    .sort()
  const listed = [...S.APP_COLLECTIONS, ...S.SPACE_ONLY_COLLECTIONS]
  ok(same([...listed].sort(), records), `APP_COLLECTIONS and SPACE_ONLY_COLLECTIONS list exactly the record lexicons (missing: ${records.filter((r) => !listed.includes(r)).join(', ') || 'none'}; extra: ${listed.filter((r) => !records.includes(r)).join(', ') || 'none'})`)
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !S.APP_COLLECTIONS.includes(n)), 'no collection is in both lists')
  const set = JSON.parse(readFileSync(join(root, 'lexicons', `${S.APP_SET}.json`), 'utf8'))
  const main = set.defs.main
  ok(set.id === S.APP_SET && main.type === 'permission-set' && S.APP_SET_SCOPE === `include:${set.id}`, 'the permission set the sign-in names')
  ok(main.permissions.length === 1 && main.permissions[0].resource === 'repo' && !main.permissions[0].action, 'one repo permission, in full')
  ok(same([...main.permissions[0].collection].sort(), [...S.APP_COLLECTIONS].sort()), 'the set names exactly APP_COLLECTIONS (publish it: scripts/publish-lexicons.mjs)')
})

await group('space-only collections (P8.3, P8.4): the personal space holds them, the base never asks to write them', () => {
  const personal = JSON.parse(readFileSync(join(root, 'lexicons', 'app.ethogram.personal.json'), 'utf8')).defs.main.collections
  const group = JSON.parse(readFileSync(join(root, 'lexicons', 'app.ethogram.group.json'), 'utf8')).defs.main.collections
  ok(same([...S.SPACE_ONLY_COLLECTIONS].sort(), ['app.ethogram.entryPart', 'app.ethogram.folderPart']), 'a row\'s private part and an area\'s')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => personal.includes(n)), 'each is declared by the personal space')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !group.includes(n)), 'and by no group space')
  const base = S.baseScopeTokens({ extraTokens: ['space:x'] })
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !base.includes(`repo:${n}`) && !S.allowsRepo(base.join(' '), n, ['create'])), 'no repo: grant for them in the base')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !S.declaredScope({ registered: [n] }).split(' ').includes(`repo:${n}`)), 'nor in the client metadata, even registered')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => S.connectRefusal(n) === 'app-namespace'), 'nor through a step-up')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !S.isAppCollection(n)), 'a repo write to one is not a base gap to sign in again for')
})

await group('base scope: own lexicons, images, Bluesky posts, books and films; nothing blanket', () => {
  ok(same(S.baseScopeTokens().filter((t) => t.includes('app.ethogram')), ['include:app.ethogram.authFull']), 'our own as one set')
  ok(S.setLeftUnread(S.baseScopeTokens().join(' ')) && !S.allowsRepo(S.baseScopeTokens().join(' '), 'app.ethogram.entry'), 'a token with the word alone grants no write, and is seen as unread')
  ok(!S.setLeftUnread(S.baseScopeTokens({ plain: true }).join(' ')) && !S.setLeftUnread('atproto repo:app.ethogram.entry') && !S.setLeftUnread(null), 'the collections spelled out, an older narrow grant, or none: not')
  ok(!S.setLeftUnread(`${S.APP_SET_SCOPE} ${S.baseScopeTokens({ plain: true }).join(' ')}`), 'nor the word beside them')
  ok(same(S.baseScopeTokens({ plain: true }).filter((t) => !S.baseScopeTokens().includes(t)), S.APP_COLLECTIONS.map((n) => `repo:${n}`)), 'plain: the collections in its place, the rest the same')
  const base = S.baseScopeTokens({ plain: true })
  ok(!base.some((t) => t.startsWith('include:')), 'and no set')
  ok(base[0] === 'atproto', 'starts with atproto')
  ok(!base.includes('transition:generic'), 'no transition:generic')
  ok(!base.some((t) => t === 'repo:*' || t.startsWith('repo?')), 'no wildcard repo grant')
  ok(S.APP_COLLECTIONS.every((n) => base.includes(`repo:${n}`)), 'every app collection')
  ok(base.includes('blob:image/*'), 'image uploads')
  ok(base.includes('repo:app.bsky.feed.post?action=create&action=update'), 'Bluesky posts: create and update only')
  const scope = base.join(' ')
  ok(S.allowsRepo(scope, 'app.bsky.feed.post', ['create', 'update']) && !S.allowsRepo(scope, 'app.bsky.feed.post', ['delete']), 'posting allowed, deleting posts not')
  ok(!S.allowsRepo(scope, 'app.bsky.graph.follow', ['create']), 'no follows')
  ok(same(S.baseScopeTokens({ extraTokens: ['space:x'] }).slice(-1), ['space:x']), 'space grants appended when enabled')
  ok(base.every((t) => !/["\\\s]/.test(t)), 'every token is a valid scope token')
})

await group('declared scope: base, integrations, registered', () => {
  const declared = S.declaredScope({ registered: ['fm.teal.alpha.feed.play', 'com.atproto.server.foo', 'app.ethogram.x', 'not an nsid'] }).split(' ')
  ok(S.baseScopeTokens().every((t) => declared.includes(t)), 'covers the base word for word')
  ok(S.baseScopeTokens({ plain: true }).every((t) => declared.includes(t)), 'and its plain form')
  ok(declared.includes('repo:app.bsky.feed.post'), 'Bluesky posts in full, for a step-up')
  // Books and Films (D-31): in every sign-in, so a first book needs no second trip.
  for (const n of ['buzz.bookhive.book', 'social.popfeed.feed.log', 'social.popfeed.feed.review', 'social.popfeed.feed.listItem', 'social.popfeed.feed.list']) {
    ok(declared.includes(`repo:${n}`), `${n} declared`)
    ok(S.baseScopeTokens().includes(`repo:${n}`) && S.baseScopeTokens({ plain: true }).includes(`repo:${n}`), `${n} asked for at sign-in`)
  }
  ok(declared.includes('repo:fm.teal.alpha.feed.play'), 'a registered collection')
  ok(!declared.some((t) => t.includes('com.atproto.server') || t.includes('app.ethogram.x') || t.includes('not an')), 'refused names never declared')
})

await group('request scope: only declared words', () => {
  const declared = S.declaredScope({ registered: ['fm.teal.alpha.feed.play'] })
  const r = S.requestScope({ collections: ['fm.teal.alpha.feed.play', 'xyz.statusphere.status', 'chat.bsky.convo.message'], declared })
  ok(r.scope.split(' ').includes('repo:fm.teal.alpha.feed.play'), 'declared collection asked for')
  ok(same(r.undeclared, ['xyz.statusphere.status']), 'undeclared one held back, named')
  ok(!r.scope.includes('chat.bsky'), 'reserved one dropped')
  ok(S.requestScope({}).scope === S.baseScopeTokens().join(' '), 'nothing extra: the base')
})

await group('a refused sign-in is asked again', async () => {
  const refuse = (refused) => Object.assign(new Error('no'), { refused })
  const quiet = console.warn
  console.warn = () => {}
  try {
    let asked = []
    const got = await S.askInTurn(['a', 'b', 'b', 'c'], async (s) => { asked.push(s); if (s !== 'c') throw refuse(true); return `url ${s}` })
    ok(got === 'url c' && same(asked, ['a', 'b', 'c']), 'each wording once, until one is taken')
    asked = []
    const first = await S.askInTurn(['a', 'b'], async (s) => { asked.push(s); return s })
    ok(first === 'a' && same(asked, ['a']), 'the first one taken: nothing more')
    asked = []
    const network = await S.askInTurn(['a', 'b'], async (s) => { asked.push(s); throw refuse(undefined) }).catch((e) => e)
    ok(network instanceof Error && same(asked, ['a']), 'not a refusal (no such account, no network): not asked again')
    const last = await S.askInTurn(['a', 'b'], async (s) => { throw Object.assign(refuse(true), { word: s }) }).catch((e) => e)
    ok(last.word === 'b', 'refused every way: the last refusal')
  } finally { console.warn = quiet }
})

await group('connect refusals', () => {
  ok(S.connectRefusal('fm.teal.alpha.feed.play') === null, 'another app: fine')
  ok(S.connectRefusal('app.ethogram.entry') === 'app-namespace', 'our own')
  ok(S.connectRefusal('com.atproto.repo.strongRef') === 'reserved', 'protocol')
  ok(S.connectRefusal('chat.bsky.convo.message') === 'reserved', 'private chat')
  ok(S.connectRefusal('nope') === 'not-an-nsid' && S.connectRefusal('a.b.c"d') === 'not-an-nsid', 'malformed')
})

await group('reading a grant', () => {
  ok(S.allowsRepo('atproto transition:generic', 'anything.at.all') && S.allowsBlob('atproto transition:generic', 'video/mp4'), 'the old blanket grant allows everything')
  ok(S.allowsRepo('atproto repo:*', 'a.b.c') && S.allowsRepo('atproto repo?collection=a.b.c&action=delete', 'a.b.c', ['delete']), 'wildcard and query forms')
  ok(!S.allowsRepo('atproto repo:a.b.c?action=create', 'a.b.c', ['update']), 'an action not granted')
  ok(S.allowsBlob('blob:image/*', 'image/png') && !S.allowsBlob('blob:image/*', 'video/mp4') && S.allowsBlob('blob?accept=video/mp4&accept=image/png', 'video/mp4'), 'blob accept')
  const g = S.describeGrant(`${S.baseScopeTokens({ plain: true }).join(' ')} repo:fm.teal.alpha.feed.play`)
  ok(!g.generic && !g.anyCollection, 'not blanket')
  ok(same(g.collections, ['app.bsky.feed.post', ...S.SIGN_IN_COLLECTIONS, 'fm.teal.alpha.feed.play'].sort()), 'outside collections it can create in')
  // What a server puts in the token: the set spelled out, in its own form.
  const spelled = S.describeGrant(`atproto repo?${S.APP_COLLECTIONS.map((n) => `collection=${n}`).join('&')} blob:image/* repo:buzz.bookhive.book`)
  ok(same(spelled.missingAppCollections, []) && same(spelled.collections, ['buzz.bookhive.book']), 'the set spelled out in a token')
  ok(same(g.missingAppCollections, []) && g.images, 'all of ours, and images')
  const old = S.describeGrant('atproto repo:app.ethogram.entry')
  ok(old.missingAppCollections.includes('app.ethogram.number') && !old.missingAppCollections.includes('app.ethogram.entry'), 'an out-of-date grant names what it lacks')
  ok(same(S.beyondBase(g.collections), ['fm.teal.alpha.feed.play']), 'beyond the base: posts, books and films are already in it')
})

await group('which writes a call makes', () => {
  ok(same(S.repoWritesOf('com.atproto.repo.putRecord', { collection: 'a.b.c' }), [{ collection: 'a.b.c', actions: ['create', 'update'] }]), 'putRecord: create and update')
  ok(same(S.repoWritesOf('com.atproto.repo.deleteRecord', { collection: 'a.b.c' }), [{ collection: 'a.b.c', actions: ['delete'] }]), 'deleteRecord')
  ok(S.repoWritesOf('com.atproto.repo.applyWrites', { writes: [{ $type: 'com.atproto.repo.applyWrites#create', collection: 'x.y.z' }] })[0].actions[0] === 'create', 'applyWrites')
  ok(S.repoWritesOf('com.atproto.repo.listRecords', { collection: 'a.b.c' }).length === 0, 'a read writes nothing')
  const base = S.baseScopeTokens({ plain: true }).join(' ')
  ok(S.firstMissingWrite(base, S.repoWritesOf('com.atproto.repo.putRecord', { collection: 'app.ethogram.entry' })) === null, 'our own put is covered')
  ok(S.firstMissingWrite(base, S.repoWritesOf('com.atproto.repo.putRecord', { collection: 'fm.teal.alpha.feed.play' }))?.collection === 'fm.teal.alpha.feed.play', 'an outside put is not')
})

await group('frontend: grantAllowsWrite', async () => {
  // oauth-client-backend.js reads import.meta.env only when constructed.
  const { grantAllowsWrite } = await import('../oauth-client-backend.js')
  const grants = S.describeGrant(S.baseScopeTokens({ plain: true }).join(' '))
  ok(grantAllowsWrite(null, 'a.b.c') === null, 'unknown grant: null')
  ok(grantAllowsWrite(grants, 'app.ethogram.entry') === true, 'our own')
  ok(grantAllowsWrite(grants, 'app.bsky.feed.post') === true, 'Bluesky posts')
  ok(grantAllowsWrite(grants, 'fm.teal.alpha.feed.play') === false, 'another app: not yet')
  ok(grantAllowsWrite(S.describeGrant('atproto transition:generic'), 'fm.teal.alpha.feed.play') === true, 'old blanket grant')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
