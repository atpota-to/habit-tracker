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
import { FEEDBACK_WRITES, USERINPUT } from '../src/constants/feedback.js'
import { NEWS_WRITES, STANDARD } from '../src/constants/news.js'
import { LIBRARIES } from '../src/utils/library.js'

const require = createRequire(import.meta.url)
const root = join(dirname(fileURLToPath(import.meta.url)), '..')
const S = require('../backend/lib/scopes.js')
// The most collections one step-up takes, read as text: the registry itself needs the backend's packages.
const REGISTRY = { MAX_PER_REQUEST: Number(/const MAX_PER_REQUEST = (\d+)/.exec(readFileSync(join(dirname(fileURLToPath(import.meta.url)), '../backend/lib/scope-registry.js'), 'utf8'))?.[1]) }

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
  ok(same([...S.SPACE_ONLY_COLLECTIONS].sort(), ['app.ethogram.entryPart', 'app.ethogram.folderPart', 'app.ethogram.privateSettings']), 'a row\'s private part, an area\'s and the private settings')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => personal.includes(n)), 'each is declared by the personal space')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !group.includes(n)), 'and by no group space')
  const base = S.baseScopeTokens({ extraTokens: ['space:x'] })
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !base.includes(`repo:${n}`) && !S.allowsRepo(base.join(' '), n, ['create'])), 'no repo: grant for them in the base')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !S.declaredScope({ registered: [n] }).split(' ').includes(`repo:${n}`)), 'nor in the client metadata, even registered')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => S.connectRefusal(n) === 'app-namespace'), 'nor through a step-up')
  ok(S.SPACE_ONLY_COLLECTIONS.every((n) => !S.isAppCollection(n)), 'a repo write to one is not a base gap to sign in again for')
})

await group('base scope: own lexicons, images, Bluesky posts, books and films; the email (read) only where asked for; nothing blanket', () => {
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
  // The email is opt-in (backend/lib/config.js, ENABLE_EMAIL): an extra token,
  // so a host that refuses it can be asked without it.
  ok(!base.some((t) => t.startsWith('account')) && !S.baseScopeTokens().some((t) => t.startsWith('account')), 'the base alone asks for no email')
  const withEmail = S.baseScopeTokens({ extraTokens: [S.EMAIL_SCOPE], plain: true })
  ok(S.EMAIL_SCOPE === 'account:email' && withEmail.includes('account:email') && !withEmail.some((t) => t.startsWith('account:email?')), 'email: read only, never manage')
  ok(S.baseScopeTokens({ extraTokens: [S.EMAIL_SCOPE] }).includes('account:email'), 'the set form asks for the email too')
  ok(!base.some((t) => t.startsWith('identity:') || t === 'account:repo' || t.startsWith('account:repo?')), 'no identity or repo-import grants')
  const scope = base.join(' ')
  ok(!S.allowsEmail(scope) && S.allowsEmail(withEmail.join(' ')), 'the base grant reads no email; with the word it does')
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
  // Feedback (D-61): the board's records are declared so a step-up can ask
  // for them, and never asked for at sign-in, whose every wording would then
  // change for everyone (and gain nine lines on the host's page).
  const feedback = Object.values(USERINPUT)
  ok(same([...S.INTEGRATIONS.userinput.collections].sort(), [...feedback].sort()), 'the feedback collections are the app\'s own list (src/constants/feedback.js)')
  for (const n of feedback) {
    ok(declared.includes(`repo:${n}`), `${n} declared`)
    ok(!S.baseScopeTokens().includes(`repo:${n}`) && !S.baseScopeTokens({ plain: true }).includes(`repo:${n}`), `${n} not asked for at sign-in`)
    ok(S.connectRefusal(n) === null, `${n} may be asked for by a step-up`)
  }
  // Coffee (D-82): Arabica's six, asked for at the first save.
  ok(same([...S.INTEGRATIONS.arabica.collections].sort(), [...LIBRARIES.coffee.collections].sort()), 'the coffee collections are the app\'s own list (src/utils/library.js)')
  ok(LIBRARIES.coffee.collections.length <= REGISTRY.MAX_PER_REQUEST, 'they fit one step-up')
  for (const n of LIBRARIES.coffee.collections) {
    ok(declared.includes(`repo:${n}`) && S.connectRefusal(n) === null, `${n} declared, and a step-up may ask for it`)
    ok(!S.baseScopeTokens().includes(`repo:${n}`) && !S.baseScopeTokens({ plain: true }).includes(`repo:${n}`), `${n} not asked for at sign-in`)
  }
  const roles = [FEEDBACK_WRITES.everyone, [...FEEDBACK_WRITES.everyone, ...FEEDBACK_WRITES.moderator], [...FEEDBACK_WRITES.everyone, ...FEEDBACK_WRITES.moderator, ...FEEDBACK_WRITES.owner]]
  ok(roles.every((list) => list.length <= REGISTRY.MAX_PER_REQUEST && list.every((n) => feedback.includes(n))), 'each role\'s writes fit one step-up')
  ok(same([...roles[2]].sort(), [...feedback].sort()), 'the owner\'s writes are all nine')
  // Updates (D-68): the same, for the one account that writes them.
  ok(same([...S.INTEGRATIONS.standard.collections].sort(), [...NEWS_WRITES].sort()) && same([...NEWS_WRITES].sort(), Object.values(STANDARD).sort()), 'the news collections are the app\'s own list (src/constants/news.js)')
  for (const n of NEWS_WRITES) {
    ok(declared.includes(`repo:${n}`) && S.connectRefusal(n) === null, `${n} declared, and a step-up may ask for it`)
    ok(!S.baseScopeTokens().includes(`repo:${n}`) && !S.baseScopeTokens({ plain: true }).includes(`repo:${n}`), `${n} not asked for at sign-in`)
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
  const withEmailScope = S.baseScopeTokens({ extraTokens: [S.EMAIL_SCOPE], plain: true }).join(' ')
  ok(!g.generic && !g.anyCollection, 'not blanket')
  ok(same(g.collections, ['app.bsky.feed.post', ...S.SIGN_IN_COLLECTIONS, 'fm.teal.alpha.feed.play'].sort()), 'outside collections it can create in')
  // What a server puts in the token: the set spelled out, in its own form.
  const spelled = S.describeGrant(`atproto repo?${S.APP_COLLECTIONS.map((n) => `collection=${n}`).join('&')} blob:image/* repo:buzz.bookhive.book`)
  ok(same(spelled.missingAppCollections, []) && same(spelled.collections, ['buzz.bookhive.book']), 'the set spelled out in a token')
  ok(same(g.missingAppCollections, []) && g.images, 'all of ours, and images')
  const old = S.describeGrant('atproto repo:app.ethogram.entry')
  ok(old.missingAppCollections.includes('app.ethogram.number') && !old.missingAppCollections.includes('app.ethogram.entry'), 'an out-of-date grant names what it lacks')
  ok(same(S.beyondBase(g.collections), ['fm.teal.alpha.feed.play']), 'beyond the base: posts, books and films are already in it')
  ok(g.email === false && S.describeGrant(withEmailScope).email === true && S.describeGrant('atproto repo:a.b.c').email === false, 'describeGrant says whether the email is readable')
  ok(S.allowsEmail('atproto account:email') && S.allowsEmail('atproto account:email?action=read') && S.allowsEmail('atproto account:email?action=manage') && S.allowsEmail('atproto account?attr=email'), 'account:email forms')
  ok(S.allowsEmail('atproto transition:email') && !S.allowsEmail('atproto transition:generic'), 'transition:email yes; the blanket grant never covered email')
  ok(!S.allowsEmail('atproto account:repo') && !S.allowsEmail('atproto account:email?action=delete') && !S.allowsEmail('atproto account:email?attr=email') && !S.allowsEmail(null), 'not email: another attr, an unknown action, a malformed token, no grant')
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

await group('account email: what a sign-in keeps', async () => {
  const require = createRequire(import.meta.url)
  const E = require('../backend/lib/account-email.js')
  ok(E.looksLikeEmail('a@b.co') && !E.looksLikeEmail('nope') && !E.looksLikeEmail('a b@c.d') && !E.looksLikeEmail(`${'x'.repeat(320)}@b.co`) && !E.looksLikeEmail(undefined), 'shape check')
  const reply = (status, body) => ({ fetchHandler: async (path) => { ok(path === '/xrpc/com.atproto.server.getSession', 'asks getSession'); return new Response(JSON.stringify(body), { status }) } })
  const got = await E.fetchAccountEmail(reply(200, { did: 'did:plc:x', email: 'a@b.co', emailConfirmed: true }))
  ok(got && got.email === 'a@b.co' && got.confirmed === true, 'reads the address and confirmation')
  ok((await E.fetchAccountEmail(reply(200, { did: 'did:plc:x' }))) === null, 'no address: null')
  ok((await E.recordAccountEmail('did:plc:x', reply(200, { email: 'a@b.co' }), { allowed: false })) === 'not-granted', 'without the grant it asks nothing')
  ok((await E.recordAccountEmail('did:plc:x', reply(500, {}), { allowed: true })) === 'failed', 'a failure never throws')
  const none = E.rowToChoices(null)
  ok(none.email === null && none.news === false && none.notifications === false, 'no row: no address, both choices off')
  const row = E.rowToChoices({ email: 'a@b.co', email_confirmed: true, news_opt_in: true, notify_opt_in: false })
  ok(row.email === 'a@b.co' && row.confirmed && row.news && !row.notifications, 'a row reads as its choices')
  const sql = readFileSync(join(root, 'sql/027_account_email.sql'), 'utf8')
  ok(/news_opt_in\s+BOOLEAN NOT NULL DEFAULT FALSE/.test(sql) && /notify_opt_in\s+BOOLEAN NOT NULL DEFAULT FALSE/.test(sql), 'both choices start off in the table')
  ok(/ENABLE ROW LEVEL SECURITY/.test(sql) && /REVOKE ALL ON trackerapp\.trackerapp_account_emails FROM anon, authenticated/.test(sql), 'the table is private to the backend')
})

await group('frontend: email choices', async () => {
  const { readChoices } = await import('../src/services/emailService.js')
  ok(readChoices({ success: true, email: 'a@b.co', confirmed: true, news: true, notifications: false })?.news === true, 'reads an answer')
  ok(readChoices({ success: true, email: null }).email === null && readChoices({ success: true }).news === false, 'no address, choices off')
  ok(readChoices({ success: false }) === null && readChoices(null) === null && readChoices({ success: 'yes' }) === null, 'anything else is not an answer')
  const Y = await import('../src/utils/youSettings.js')
  ok(Y.emailNewsChoices().map((c) => c.value).join() === 'on,off' && Y.emailNotificationChoices().map((c) => c.value).join() === 'on,off', 'On and Off for each')
  ok(Y.emailSheetWords('a@b.co').includes('a@b.co') && Y.emailSheetWords(null) === '', 'the sheet names the address')
})

await group('email sending: Resend, opt-ins, unsubscribe', async () => {
  const M = require('../backend/lib/email-send.js')
  const R = require('../backend/lib/email-runs.js')
  const config = {
    configured: true,
    apiKey: 'key',
    from: 'Tracker <hi@example.com>',
    replyTo: '',
    postalAddress: M.DEFAULT_POSTAL_ADDRESS,
    unsubscribeSecret: 'secret',
    appName: 'Tracker',
    appUrl: 'https://app.example',
    backendUrl: 'https://api.example',
    missing: [],
  }
  const did = 'did:plc:abc'
  // Unsubscribe links: signed per account and kind.
  const t = M.unsubscribeToken('secret', did, 'news')
  ok(t && M.verifyUnsubscribeToken('secret', did, 'news', t), 'a link verifies')
  ok(!M.verifyUnsubscribeToken('secret', 'did:plc:other', 'news', t) && !M.verifyUnsubscribeToken('secret', did, 'notifications', t) && !M.verifyUnsubscribeToken('other', did, 'news', t), 'not for another account, kind or secret')
  ok(!M.unsubscribeToken('secret', did, 'account') && !M.verifyUnsubscribeToken('secret', did, 'news', undefined), 'no link for account notices; a missing token fails')
  // Composing.
  const news = M.composeEmail(config, { did, to: 'a@b.co', kind: 'news', subject: ' Hi ', body: 'Hello <b>there</b>\n\nhttps://evil.example/x and https://app.example/notifications' })
  ok(news.subject === 'Hi' && news.to === 'a@b.co', 'subject and recipient')
  ok(news.headers['List-Unsubscribe']?.startsWith('<https://api.example/email/unsubscribe?') && news.headers['List-Unsubscribe-Post'] === 'List-Unsubscribe=One-Click', 'one-click unsubscribe headers')
  ok(news.text.includes('Unsubscribe: https://api.example/email/unsubscribe?') && news.text.includes('Greenville, SC') && news.html.includes('Greenville, SC'), 'the footer has the link and postal address')
  ok(news.html.includes('&lt;b&gt;there&lt;/b&gt;') && !news.html.includes('<b>there'), 'the body is escaped in HTML')
  ok(!news.html.includes('href="https://evil.example') && news.html.includes('href="https://app.example/notifications"'), 'only our own links are clickable')
  const notice = M.composeEmail(config, { did, to: 'a@b.co', kind: 'account', subject: 'x', body: 'y' })
  ok(!notice.headers['List-Unsubscribe'] && !notice.text.includes('Unsubscribe'), 'an account notice has no unsubscribe link')
  let threw = false
  try { M.composeEmail(config, { did, to: 'a@b.co', kind: 'promo', subject: 'x', body: 'y' }) } catch { threw = true }
  ok(threw, 'an unknown kind throws')
  // Digest lines.
  ok(M.notificationLine({ type: 'follow', actor_handle: 'mira.bsky.social' }) === '@mira.bsky.social followed you', 'a follow line')
  ok(M.notificationLine({ type: 'comment', actor_handle: 'm', record: { text: 'x'.repeat(200) } }).endsWith('…'), 'a long reply is cut')
  const rows = Array.from({ length: 12 }, (_, i) => ({ type: 'like', actor_handle: `p${i}` }))
  const digest = M.digestFor(config, rows)
  ok(digest.subject === '12 new notifications in Tracker' && digest.body.includes('and 2 more') && digest.body.includes('https://app.example/notifications'), 'the digest lists ten and counts the rest')
  // Sending through Resend.
  let sent = null
  const fetchImpl = async (url, init) => {
    sent = { url, init, body: JSON.parse(init.body) }
    return new Response(JSON.stringify({ id: 'e1' }), { status: 200 })
  }
  const r = await M.sendEmail(config, news, { idempotencyKey: 'k1', fetchImpl })
  ok(r.ok && r.id === 'e1', 'a send answers its id')
  ok(sent.url === 'https://api.resend.com/emails' && sent.init.headers.Authorization === 'Bearer key' && sent.init.headers['Idempotency-Key'] === 'k1', 'posts to Resend with the key and idempotency key')
  ok(sent.body.from === config.from && sent.body.to[0] === 'a@b.co' && sent.body.headers['List-Unsubscribe-Post'], 'from, to and headers')
  const bad = await M.sendEmail(config, news, { fetchImpl: async () => new Response(JSON.stringify({ message: 'bad domain' }), { status: 422 }) })
  ok(!bad.ok && bad.status === 422 && bad.error === 'bad domain', 'a refusal is answered, not thrown')
  ok((await M.sendEmail({ ...config, configured: false }, news, { fetchImpl })).error === 'not-configured', 'unconfigured: nothing sent')
  const echoed = await M.sendEmail(config, news, { fetchImpl: async () => new Response(JSON.stringify({ message: 'Invalid `to` field: Someone <someone@mail.example>, other@mail.example.' }), { status: 422 }) })
  ok(echoed.ok === false && !/@/.test(echoed.error) && /\[address\]/.test(echoed.error) && /Invalid `to` field/.test(echoed.error), 'a refusal that repeats the address is kept without it, so no log line carries one')
  const thrown = await M.sendEmail(config, news, { fetchImpl: async () => { throw new Error('connect failed for someone@mail.example') } })
  ok(thrown.ok === false && thrown.status === 0 && !/@/.test(thrown.error), 'and so is an error that names it')

  // A fake Supabase for the runs.
  // `moderated` is what sql/038's probe answers ({ dids, uris }), or an error;
  // with none the function isn't there, as before sql/038.
  const fakeDb = (tables, { moderated = { error: { code: 'PGRST202' } } } = {}) => {
    const updates = []
    const asked = []
    const rpc = async (name, args) => {
      asked.push({ name, args })
      if (moderated.error) return { data: null, error: moderated.error }
      return { data: { dids: (args.p_dids || []).filter((d) => (moderated.dids || []).includes(d)), uris: (args.p_uris || []).filter((u) => (moderated.uris || []).includes(u)) }, error: null }
    }
    const from = (name) => {
      const q = { name, filters: [], op: 'select', patch: null }
      const api = {
        select() { return api },
        update(patch) { q.op = 'update'; q.patch = patch; return api },
        eq(c, v) { q.filters.push((r) => r[c] === v); return api },
        gt(c, v) { q.filters.push((r) => (c === 'did' ? r[c] > v : new Date(r[c]) > new Date(v))); return api },
        lte(c, v) { q.filters.push((r) => new Date(r[c]) <= new Date(v)); return api },
        or(expr) {
          const ids = [...expr.matchAll(/(did|subject_did)\.eq\.([^,]+)/g)].map((m) => [m[1], m[2]])
          q.filters.push((r) => ids.some(([c, v]) => r[c] === v))
          return api
        },
        order(c, { ascending = true, nullsFirst = !ascending } = {}) { q.order = [...(q.order || []), { c, ascending, nullsFirst }]; return api },
        limit(n) { q.limit = n; return api },
        then(resolve) {
          if (!(name in tables)) return resolve({ data: null, error: { code: '42P01', message: `relation "${name}" does not exist` } })
          const rows = (tables[name] || []).filter((r) => q.filters.every((f) => f(r)))
          if (q.op === 'update') {
            rows.forEach((r) => Object.assign(r, q.patch))
            updates.push({ name, patch: q.patch, n: rows.length })
            return resolve({ data: null, error: null })
          }
          const by = (a, b) => {
            for (const { c, ascending, nullsFirst } of q.order || []) {
              if ((a[c] ?? null) === (b[c] ?? null)) continue
              if (a[c] == null || b[c] == null) return (a[c] == null) === nullsFirst ? -1 : 1
              return (a[c] < b[c] ? -1 : 1) * (ascending ? 1 : -1)
            }
            return 0
          }
          return resolve({ data: [...rows].sort(by).slice(0, q.limit || rows.length), error: null })
        },
      }
      return api
    }
    return { from, updates, rpc, asked }
  }
  const accounts = [
    { did: 'did:plc:a', email: 'a@b.co', email_confirmed: true, notify_opt_in: true, notify_opt_in_at: '2026-12-01T00:00:00Z', notify_sent_until: '2026-12-10T00:00:00Z', news_opt_in: true },
    { did: 'did:plc:b', email: 'b@b.co', email_confirmed: false, notify_opt_in: true, notify_opt_in_at: '2026-12-01T00:00:00Z', notify_sent_until: null, news_opt_in: true },
    { did: 'did:plc:c', email: 'c@b.co', email_confirmed: true, notify_opt_in: false, notify_opt_in_at: null, notify_sent_until: null, news_opt_in: false },
    { did: 'did:plc:d', email: 'd@b.co', email_confirmed: true, notify_opt_in: true, notify_opt_in_at: '2026-12-12T00:00:00Z', notify_sent_until: '2026-12-01T00:00:00Z', news_opt_in: false },
  ]
  const notes = [
    { recipient_did: 'did:plc:a', type: 'follow', actor_did: 'did:plc:x', actor_handle: 'x', indexed_at: '2026-12-11T00:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'like', actor_did: 'did:plc:blocked', actor_handle: 'bl', indexed_at: '2026-12-11T01:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'like', actor_did: 'did:plc:y', actor_handle: 'old', indexed_at: '2026-12-09T00:00:00Z' },
    { recipient_did: 'did:plc:d', type: 'like', actor_did: 'did:plc:y', actor_handle: 'whileoff', indexed_at: '2026-12-05T00:00:00Z' },
  ]
  const blocks = [{ did: 'did:plc:blocked', subject_did: 'did:plc:a' }]
  const db = fakeDb({ trackerapp_account_emails: accounts, trackerapp_notifications: notes, trackerapp_block_records: blocks })
  const outbox = []
  const send = async (_c, message, opts) => {
    outbox.push({ message, opts })
    return { ok: true, id: 'x' }
  }
  const now = Date.parse('2026-12-14T14:00:00Z')
  const stats = await R.runDigest({ now, db, config, send })
  ok(stats.accounts === 2 && stats.sent === 1 && stats.nothing === 1 && stats.failed === 0, 'only opted-in, confirmed accounts; one with news, one without')
  ok(outbox.length === 1 && outbox[0].message.to === 'a@b.co', 'the digest goes to its own account')
  const body = outbox[0].message.text
  ok(body.includes('@x followed you') && !body.includes('@bl') && !body.includes('@old'), 'new notifications only, none from a blocked account')
  ok(outbox[0].opts.idempotencyKey === 'digest:did:plc:a:2026-12-14T14:00:00.000Z', 'keyed per account and run')
  ok(accounts[0].notify_sent_until === '2026-12-14T14:00:00.000Z' && accounts[3].notify_sent_until === '2026-12-14T14:00:00.000Z', 'the mark moves to the run time')
  ok(!outbox.some((o) => o.message.text.includes('whileoff')), 'nothing from before notifications were turned back on')
  const again = await R.runDigest({ now, db, config, send })
  ok(again.sent === 0 && outbox.length === 1, 'a second run sends nothing new')
  const failing = fakeDb({ trackerapp_account_emails: [{ ...accounts[0], notify_sent_until: '2026-12-10T00:00:00Z' }], trackerapp_notifications: notes, trackerapp_block_records: [] })
  const f = await R.runDigest({ now, db: failing, config, send: async () => ({ ok: false, status: 500, error: 'x' }) })
  ok(f.failed === 1 && failing.updates.length === 0, 'a failed send leaves the mark for the next run')
  // More accounts than one run reads: whoever has waited longest goes first, so the next run begins with the rest.
  const many = Array.from({ length: 503 }, (_, i) => ({ did: `did:plc:m${String(i).padStart(3, '0')}`, email: `m${i}@b.co`, email_confirmed: true, notify_opt_in: true, notify_opt_in_at: '2026-12-01T00:00:00Z', notify_sent_until: i === 502 ? null : '2026-12-10T00:00:00Z' }))
  const manyDb = fakeDb({ trackerapp_account_emails: many, trackerapp_notifications: [], trackerapp_block_records: [] })
  const waiting = () => many.filter((a) => a.notify_sent_until !== new Date(now).toISOString() && a.notify_sent_until !== new Date(now + 1000).toISOString()).map((a) => a.did)
  await R.runDigest({ now, db: manyDb, config, send })
  ok(waiting().join() === 'did:plc:m499,did:plc:m500,did:plc:m501', 'one never mailed goes before any, then the oldest marks')
  await R.runDigest({ now: now + 1000, db: manyDb, config, send })
  ok(waiting().length === 0, 'the run after reaches the ones the first had no room for')
  ok((await R.runDigest({ now, db, config: { ...config, configured: false }, send })).accounts === 0, 'unconfigured: nothing read or sent')
  // With sql/032 the view of both kinds of block is read: a Bluesky block
  // that counts here leaves its notifications out too.
  const edgesDb = fakeDb({ trackerapp_account_emails: [{ ...accounts[0], notify_sent_until: '2026-12-10T00:00:00Z' }], trackerapp_notifications: notes, trackerapp_block_edges: [{ did: 'did:plc:a', subject_did: 'did:plc:x' }] })
  const edgesOut = []
  await R.runDigest({ now, db: edgesDb, config, send: async (_c, m) => { edgesOut.push(m); return { ok: true, id: 'y' } } })
  ok(edgesOut.length === 1 && !edgesOut[0].text.includes('@x') && edgesOut[0].text.includes('@bl'), 'blocks read from trackerapp_block_edges where it exists, the table alone where it does not')
  ok(R.latest('2026-12-01T00:00:00Z', '2026-12-12T00:00:00Z') === '2026-12-12T00:00:00Z' && R.latest(null, '2026-12-12T00:00:00Z') === '2026-12-12T00:00:00Z' && R.latest(null, null) === null, 'the later of two marks')
  // What a moderator took down (sql/038, D-66) is never emailed: the digest
  // reads with the server's key, which passes the index's own rules.
  const E = 'at://did:plc:a/app.ethogram.entry/e1'
  const modNotes = [
    { recipient_did: 'did:plc:a', type: 'follow', actor_did: 'did:plc:fine', actor_handle: 'fine', indexed_at: '2026-12-11T00:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'follow', actor_did: 'did:plc:stopped', actor_handle: 'stopped', indexed_at: '2026-12-11T01:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'comment', actor_did: 'did:plc:rude', actor_handle: 'rude', subject_uri: E, reason_uri: 'at://did:plc:rude/app.ethogram.comment/hidden', record: { text: 'hidden words' }, indexed_at: '2026-12-11T02:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'challenge_invite', actor_did: 'did:plc:friend', actor_handle: 'friend', subject_uri: 'at://did:plc:stopped/app.ethogram.challenge/c', indexed_at: '2026-12-11T03:00:00Z' },
    { recipient_did: 'did:plc:a', type: 'like', actor_did: 'did:plc:kind', actor_handle: 'kind', subject_uri: E, indexed_at: '2026-12-11T04:00:00Z' },
  ]
  const modAccount = () => [{ ...accounts[0], notify_sent_until: '2026-12-10T00:00:00Z' }]
  const digestOf = async (moderated) => {
    const mdb = fakeDb({ trackerapp_account_emails: modAccount(), trackerapp_notifications: modNotes, trackerapp_block_records: [] }, moderated === undefined ? undefined : { moderated })
    const out = []
    const st = await R.runDigest({ now, db: mdb, config, send: async (_c, m) => { out.push(m); return { ok: true, id: 'm' } } })
    return { st, out, mdb }
  }
  const taken = await digestOf({ dids: ['did:plc:stopped'], uris: ['at://did:plc:rude/app.ethogram.comment/hidden'] })
  const takenText = taken.out[0]?.text || ''
  ok(taken.out.length === 1 && takenText.includes('@fine') && takenText.includes('@kind'), 'the digest still goes, with what stands')
  ok(!takenText.includes('@stopped'), 'nothing from a stopped account')
  ok(!takenText.includes('@rude') && !takenText.includes('hidden words'), 'nor a hidden reply, nor its words')
  ok(!takenText.includes('@friend'), 'nor an invite to a stopped account\'s challenge')
  const askedOf = taken.mdb.asked[0]
  ok(askedOf?.name === 'trackerapp_moderated' && askedOf.args.p_dids.includes('did:plc:stopped') && askedOf.args.p_dids.includes('did:plc:a') && askedOf.args.p_uris.includes(E), 'it asks about who did it, what it is about and whose that is')
  ok(askedOf.args.p_dids.length <= 200 && askedOf.args.p_uris.length <= 200, 'within what the probe reads')
  const before036 = await digestOf(undefined)
  ok(before036.out.length === 1 && before036.out[0].text.includes('@stopped') && before036.out[0].text.includes('@rude'), 'where sql/038 isn\'t applied nothing is hidden and the digest goes as before')
  const dark = await digestOf({ error: { code: '57014', message: 'timeout' } })
  ok(dark.out.length === 0 && dark.st.failed === 1 && dark.mdb.updates.length === 0, 'when the question fails nothing is sent, and the mark stays for the next run')

  // Newsletter.
  ok(R.readNewsletterInput({ issue: '2027-01', subject: 's', body: 'b' }).dryRun === true, 'a dry run unless told otherwise')
  ok(R.readNewsletterInput({ issue: '2027-01', subject: 's', body: 'b', dryRun: 'false' }).dryRun === true, 'only false itself sends')
  ok(R.readNewsletterInput({ issue: 'Bad Issue', subject: 's', body: 'b' }).error && R.readNewsletterInput({ issue: 'x', subject: '', body: 'b' }).error, 'bad input refused')
  const newsOut = []
  const dry = await R.sendNewsletter({ issue: '2027-01', subject: 'S', body: 'B', dryRun: true }, { db, config, send: async (_c, m) => { newsOut.push(m); return { ok: true } } })
  ok(dry.recipients === 1 && dry.sent === 0 && newsOut.length === 0, 'a dry run counts and sends nothing')
  const real = await R.sendNewsletter({ issue: '2027-01', subject: 'S', body: 'B', dryRun: false }, { db, config, send: async (_c, m, o) => { newsOut.push({ m, o }); return { ok: true } } })
  ok(real.sent === 1 && newsOut[0].m.to === 'a@b.co' && newsOut[0].o.idempotencyKey === 'news:2027-01:did:plc:a', 'only opted-in confirmed accounts, keyed per issue')

  const sql = readFileSync(join(root, 'sql/028_email_sending.sql'), 'utf8')
  ok(/ADD COLUMN IF NOT EXISTS notify_sent_until TIMESTAMPTZ/.test(sql), '028 adds the digest mark')
  const vercel = JSON.parse(readFileSync(join(root, 'backend/vercel.json'), 'utf8'))
  ok(vercel.crons?.length === 1 && vercel.crons[0].path === '/api/email/notify' && /^\d+ \d+ \* \* \*$/.test(vercel.crons[0].schedule), 'one daily cron, for the digest (Hobby allows daily)')
  ok(['/email/unsubscribe', '/email/notify', '/email/newsletter'].every((p) => vercel.rewrites.some((r) => r.source === p)), 'the email routes are wired')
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
