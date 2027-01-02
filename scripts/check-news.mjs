#!/usr/bin/env node
/**
 * Updates, the news about the app (D-68, docs/UPDATES.md): the records it
 * writes against standard.site's lexicons (copies in
 * scripts/fixtures/standard/, as published on 2027-01-02), the Markdown an
 * update is written in (src/utils/markdown.js), which records are updates and
 * which are a notification (utils/news.js), the editor's rules and words
 * (utils/newsEdit.js), the store and the writer end to end over a fake host
 * (bundled by esbuild, the account stubbed), what a call made as another
 * account on this device may and may not touch
 * (oauth-client-backend.js#agentFor), a shared link's card and tags, the
 * address that vouches for the publication, and which files must not load the
 * writing side.
 *
 *   node scripts/check-news.mjs     → exits 0, prints a line per group
 */
process.env.TZ = 'Europe/London'

import { existsSync, readFileSync, readdirSync } from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'
import { MARKDOWN, NEWS_FEW, NEWS_LIMITS, NEWS_OWNER_DID, NEWS_PAGE, NEWS_PUBLICATION_RKEY, NEWS_PUBLICATION_URI, NEWS_URL, NEWS_WRITES, STANDARD } from '../src/constants/news.js'
import { APP_NAME, APP_ORIGIN } from '../src/constants/app.js'
import * as MD from '../src/utils/markdown.js'
import * as N from '../src/utils/news.js'
import * as E from '../src/utils/newsEdit.js'
import { graphemes } from '../src/utils/graphemes.js'
import { tidFrom } from '../src/utils/tid.js'
import { textFor, targetFor } from '../src/utils/notifications.js'
import { canonicalPath, newsCard, previewTarget, updateCard } from '../src/utils/pagePreview.js'
import { cardFor } from '../og/read.js'
import { tagsFor } from '../og/tags.js'
import { NEWS_MODES, NEWS_PDS, buildNewsFixture } from './preview/news.mjs'
import { didDoc } from './preview/socialNet.mjs'

const ROOT = path.dirname(path.dirname(fileURLToPath(import.meta.url)))
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')

let failures = 0
let checks = 0
function ok(cond, what) {
  checks++
  if (!cond) {
    failures++
    console.error(`    ✗ ${what}`)
  }
}
const same = (a, b, what) => {
  const A = JSON.stringify(a)
  const B = JSON.stringify(b)
  checks++
  if (A !== B) {
    failures++
    console.error(`    ✗ ${what}\n        got  ${A}\n        want ${B}`)
  }
}
async function group(name, fn) {
  const before = failures
  await fn()
  console.log(`${failures === before ? '✓' : '✗'} ${name}`)
}

const ME = 'did:plc:check7news7me'
const NOW = new Date('2026-10-18T20:20:00.000Z')
const RKEY = tidFrom(NOW.getTime() * 1000, 1)
const TID = /^[234567abcdefghij][234567abcdefghijklmnopqrstuvwxyz]{12}$/
const BLOB = { $type: 'blob', ref: { $link: 'bafkreicheck' }, mimeType: 'image/jpeg', size: 1200 }

// ---- the lexicons -----------------------------------------------------------------

const LEXICONS = Object.fromEntries(
  readdirSync(path.join(ROOT, 'scripts/fixtures/standard'))
    .map((f) => JSON.parse(read(`scripts/fixtures/standard/${f}`)))
    .map((l) => [l.id, l]),
)
const bytes = (s) => new TextEncoder().encode(s).length
const isDate = (s) => /^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:\d{2}(\.\d+)?Z$/.test(s) && !Number.isNaN(Date.parse(s))

// Why `value` isn't what `def` says, each with where.
function faults(value, def, lex, at = '') {
  const where = at || 'the record'
  if (def.type === 'ref') {
    if (def.ref.startsWith('#')) return faults(value, lex.defs[def.ref.slice(1)], lex, at)
    return LEXICONS[def.ref] ? faults(value, LEXICONS[def.ref].defs.main, LEXICONS[def.ref], at) : []
  }
  if (def.type === 'union') {
    if (!value?.$type) return [`${where} names no $type`]
    return LEXICONS[value.$type] ? faults(value, LEXICONS[value.$type].defs.main, LEXICONS[value.$type], at) : []
  }
  if (def.type === 'object') {
    const out = (def.required || []).filter((k) => value?.[k] == null).map((k) => `${at}${at && '.'}${k} is required`)
    for (const [k, v] of Object.entries(value || {})) {
      if (k === '$type') continue
      if (!def.properties[k]) out.push(`${at}${at && '.'}${k} is not in the lexicon`)
      else out.push(...faults(v, def.properties[k], lex, `${at}${at && '.'}${k}`))
    }
    return out
  }
  if (def.type === 'array') return Array.isArray(value) ? value.flatMap((v, i) => faults(v, def.items, lex, `${at}[${i}]`)) : [`${where} is not a list`]
  if (def.type === 'boolean') return typeof value === 'boolean' ? [] : [`${where} is not true or false`]
  if (def.type === 'blob') return value?.$type === 'blob' && value.ref?.$link && value.mimeType?.startsWith('image/') && value.size <= def.maxSize ? [] : [`${where} is not a picture it takes`]
  if (def.type === 'string') {
    if (typeof value !== 'string') return [`${where} is not a string`]
    if (def.maxLength && bytes(value) > def.maxLength) return [`${where} is over ${def.maxLength} bytes`]
    if (def.maxGraphemes && graphemes(value) > def.maxGraphemes) return [`${where} is over ${def.maxGraphemes} characters`]
    if (def.format === 'datetime' && !isDate(value)) return [`${where} is not a date`]
    if (def.format === 'did' && !/^did:[a-z]+:.+/.test(value)) return [`${where} is not a DID`]
    if (def.format === 'uri' && !/^[a-z]+:\/\/\S+[^/\s]$/.test(value)) return [`${where} is not an address (or ends in a slash)`]
    if (def.knownValues && !def.knownValues.includes(value)) return [`${where} is ${value}, which nobody knows`]
    return []
  }
  return [`${where}: no such type ${def.type}`]
}
const problemsOf = (record, rkey) => {
  const lex = LEXICONS[record?.$type]
  if (!lex) return [`no lexicon for ${record?.$type}`]
  return [...(TID.test(rkey) ? [] : [`the key ${rkey} is not a TID`]), ...faults(record, lex.defs.main.record, lex)]
}
const draft = (over = {}) => ({ title: 'A new thing', summary: 'What it is.', body: 'It does **this** now.', by: NEWS_OWNER_DID, ...over })
const rec = (value, rkey = RKEY, cid = 'bafycheck') => ({ uri: N.newsUri(rkey), cid, value })

await group('the addresses', () => {
  ok(TID.test(NEWS_PUBLICATION_RKEY) && NEWS_PUBLICATION_URI === `at://${NEWS_OWNER_DID}/${STANDARD.publication}/${NEWS_PUBLICATION_RKEY}`, 'the publication’s is fixed, at a TID')
  ok(NEWS_URL === `${APP_ORIGIN}/updates` && !NEWS_URL.endsWith('/'), 'its page is the app’s own')
  same([...NEWS_WRITES].sort(), Object.keys(LEXICONS).filter((id) => LEXICONS[id].defs.main.type === 'record').sort(), 'a lexicon is held here for every collection that is written')
  // What a reader asks to know the publication is this site's: its address, as the host serves it.
  same(read('public/.well-known/site.standard.publication/updates').trim(), NEWS_PUBLICATION_URI, 'the site vouches for it')
  ok(JSON.parse(read('vercel.json')).headers.some((h) => h.source === '/.well-known/site.standard.publication/(.*)' && h.headers[0].value.startsWith('text/plain')), 'as plain text')
  ok(/navigateFallbackDenylist: \[.*well-known/.test(read('vite.config.js')), 'and the worker never answers it with the app')
  ok(N.newsRkey(N.newsUri(RKEY)) === RKEY && N.newsRkey(`at://${ME}/${STANDARD.document}/${RKEY}`) === '' && N.newsRkey(`${N.newsUri(RKEY)}/x`) === '' && N.newsRkey(null) === '', 'an update’s key, out of its own address alone')
  ok(N.newsItemPath(RKEY) === `/updates/${RKEY}`, 'its page')
})

await group('the records, against the lexicons', () => {
  const pub = E.publicationRecord(null, { icon: BLOB })
  same(problemsOf(pub, NEWS_PUBLICATION_RKEY), [], 'the publication')
  same([pub.name, pub.url], [`${APP_NAME} updates`, NEWS_URL], 'its name and address')
  const held = { ...pub, name: 'Renamed elsewhere', basicTheme: { $type: 'site.standard.theme.basic' }, url: 'https://old.example' }
  const again = E.publicationRecord(held)
  same([again.name, !!again.basicTheme, again.url, again.icon], ['Renamed elsewhere', true, NEWS_URL, BLOB], 'set up again: what another app gave it stays, its address is put right')

  const doc = E.documentRecord(draft(), { rkey: RKEY, now: NOW, cover: BLOB })
  same(problemsOf(doc, RKEY), [], 'an update')
  same([doc.site, doc.path, doc.publishedAt, doc.textContent, doc.contributors], [NEWS_PUBLICATION_URI, `/${RKEY}`, NOW.toISOString(), 'It does this now.', undefined], 'in the publication, at its page, with its words bare; the account alone needs no naming')
  same(doc.content, { $type: MARKDOWN.content, flavor: 'commonmark', text: { $type: MARKDOWN.text, markdown: 'It does **this** now.' } }, 'its text is Markdown')
  const signed = E.documentRecord(draft({ by: ME, summary: '' }), { rkey: RKEY, now: NOW })
  same([problemsOf(signed, RKEY), signed.contributors, 'description' in signed, 'coverImage' in signed], [[], [{ did: ME }], false, false], 'signed by a person; no summary and no picture leave nothing behind')
  // The most the form takes is within what the lexicon does.
  const most = E.documentRecord(draft({ title: '👨‍👩‍👧‍👦'.repeat(NEWS_LIMITS.title), summary: '語'.repeat(NEWS_LIMITS.summary), body: '語'.repeat(NEWS_LIMITS.body) }), { rkey: RKEY, now: NOW })
  same([problemsOf(most, RKEY), E.draftProblem(draft({ title: '👨‍👩‍👧‍👦'.repeat(NEWS_LIMITS.title), body: '語'.repeat(NEWS_LIMITS.body) }))], [[], null], 'the longest it takes')
  ok(JSON.stringify(most).length < 400000, 'and well within what a host takes for one record')

  const other = { ...doc, tags: ['new'], bskyPostRef: { uri: 'at://x/y/z', cid: 'c' }, contributors: [{ did: ME, role: 'Editor' }] }
  const later = new Date(NOW.getTime() + 3600e3)
  const kept = E.editedDocument(other, draft({ title: 'Better', summary: '', by: ME }), { rkey: RKEY, now: later })
  same([problemsOf(kept, RKEY), kept.title, kept.publishedAt, kept.updatedAt, kept.tags, kept.bskyPostRef, kept.contributors, 'description' in kept, kept.coverImage], [[], 'Better', doc.publishedAt, later.toISOString(), ['new'], other.bskyPostRef, [{ did: ME, role: 'Editor' }], false, BLOB], 'an edit keeps the day, the picture and every field it doesn’t show')
  ok(!('coverImage' in E.editedDocument(other, draft(), { rkey: RKEY, cover: null })) && !('contributors' in E.editedDocument(other, draft(), { rkey: RKEY })), 'a picture taken away is gone, and so is a name')
  for (const mode of NEWS_MODES) for (const r of buildNewsFixture({ me: ME, mira: 'did:plc:mira', now: NOW, mode }).rows) same(problemsOf(r.value, r.rkey), [], `the harness’s ${mode}: ${r.value.title || r.value.name}`)
})

await group('Markdown, as data and never as HTML', () => {
  const B = MD.markdownBlocks
  const t = (s) => ({ type: 'text', text: s })
  same(B('One\ntwo\n\nThree'), [{ type: 'p', children: [t('One two')] }, { type: 'p', children: [t('Three')] }], 'paragraphs, a line break a space')
  same(B('# A\n## B\n### C\n###### D').map((b) => [b.type, b.level]), [['h', 2], ['h', 2], ['h', 3], ['h', 3]], 'headings start under the page’s own')
  same(B('- a\n- b\n\n3. c\n4. d').map((b) => [b.type, b.items.length, b.start]), [['ul', 2, undefined], ['ol', 2, 3]], 'lists')
  same(B('**b** *i* `c`')[0].children.map((c) => c.type), ['strong', 'text', 'em', 'text', 'code'], 'bold, italics, code')
  const link = B('[the docs](https://a.example/x_(y)) and https://b.example.')[0].children
  same(link.filter((c) => c.type === 'link').map((c) => c.href), ['https://a.example/x_(y)', 'https://b.example'], 'links, and a bare address less the full stop after it')
  for (const bad of ['[x](javascript:alert(1))', '[x](data:text/html,1)', '[x](//evil.example)', '[x](/trackers)', '[x](vbscript:x)']) ok(!JSON.stringify(B(bad)).includes('"href"'), `no link out of ${bad}`)
  same([MD.safeHref('https://a.example'), MD.safeHref('mailto:a@b.co'), MD.safeHref(' JavaScript:x'), MD.safeHref(null)], ['https://a.example', 'mailto:a@b.co', '', ''], 'what may be opened')
  same(MD.markdownText('<script>alert(1)</script>'), '<script>alert(1)</script>', 'a tag is the characters it is written with')
  same(MD.markdownText('## Hi\n\n- **a**\n- [b](https://c.example)\n\n> q'), 'Hi\n\na\nb\n\nq', 'the bare words')
  for (const src of ['', null, '***', '[', '![](', '`', '**a', '> > > > > > > > > >'.repeat(40), '- '.repeat(400), '[a]('.repeat(2000), '*'.repeat(5000), '_a_'.repeat(3000)]) {
    const t0 = performance.now()
    B(src)
    ok(performance.now() - t0 < 500, `nothing it can't read, and never long over it: ${String(src).slice(0, 12)}`)
  }
  ok(!/dangerouslySetInnerHTML|innerHTML/.test(read('src/screens/news/Markdown.jsx') + read('src/screens/news/NewsItem.jsx') + read('src/screens/news/NewsEditor.jsx')), 'and no screen writes HTML')
})

await group('which records are updates', () => {
  const v = E.documentRecord(draft({ by: ME }), { rkey: RKEY, now: NOW, cover: BLOB })
  const u = N.updateOf(rec(v), { now: NOW })
  same([u.rkey, u.title, u.summary, u.markdown, u.plain, u.by, u.at, u.updatedAt, u.cover], [RKEY, 'A new thing', 'What it is.', 'It does **this** now.', '', [ME], NOW.getTime(), null, BLOB], 'one, as the screens read it')
  ok(!N.updateOf(rec({ ...v, site: `at://${NEWS_OWNER_DID}/${STANDARD.publication}/3aaaaaaaaaa22` }), { now: NOW }), 'another publication’s document isn’t')
  ok(!N.updateOf({ ...rec(v), uri: `at://${ME}/${STANDARD.document}/${RKEY}` }, { now: NOW }), 'nor one in anyone else’s repo, whatever it says it belongs to')
  ok(!N.updateOf(rec({ ...v, title: ' ' }), { now: NOW }) && !N.updateOf(rec({ ...v, publishedAt: 'soon' }), { now: NOW }) && !N.updateOf(null) && !N.updateOf({ uri: 1, value: [] }), 'nor one with no title or no date, nor nothing')
  ok(!N.updateOf(rec({ ...v, publishedAt: '2026-10-19T09:00:00.000Z' }), { now: NOW }) && N.updateOf(rec({ ...v, publishedAt: '2026-10-19T09:00:00.000Z' }), { now: new Date('2026-10-19T09:00:01Z') }), 'one dated ahead shows once its time has come')
  const leaflet = N.updateOf(rec({ ...v, content: { $type: 'pub.leaflet.content', pages: [] }, textContent: 'Plain words.' }), { now: NOW })
  same([leaflet.markdown, leaflet.plain], ['', 'Plain words.'], 'one another app wrote in a form of its own reads as its bare words')
  const list = N.updatesOf([rec(v), rec({ ...v, publishedAt: '2026-10-01T09:00:00.000Z' }, '3aaaaaaaaaa22'), rec(v)], { now: NOW })
  same(list.map((x) => x.rkey), [RKEY, '3aaaaaaaaaa22'], 'newest first, each once')
  same(E.excerpt({ summary: '', markdown: '## Hi\n\nThe **first** paragraph.\n\nThe next.', plain: '' }), 'The first paragraph.', 'with no summary, how it begins')
})

await group('as notifications', () => {
  const u = N.updatesOf([rec(E.documentRecord(draft({ by: ME }), { rkey: RKEY, now: NOW }))], { now: NOW })
  const you = 'did:plc:check7news7you'
  const rows = N.newsRows(u, { since: 0, me: you })
  same([rows.length, rows[0].type, rows[0].actor_did, rows[0].subject_uri, rows[0].created_at], [1, 'news', NEWS_OWNER_DID, N.newsUri(RKEY), NOW.toISOString()], 'a row for everyone')
  same([textFor(rows[0]), targetFor(rows[0])], [`${APP_NAME} posted an update: A new thing`, { kind: 'news', uri: N.newsUri(RKEY) }], 'its words, and where it opens')
  ok(!N.newsRows(u, { since: 0, me: ME }).length && !N.newsRows(u, { since: 0, me: NEWS_OWNER_DID }).length, 'never to whoever wrote it')
  ok(!N.newsRows(u, { since: NOW.getTime(), me: you }).length && N.newsRows(u, { since: NOW.getTime() - 1, me: you }).length === 1, 'nor to someone who joined after')
  ok(!N.newsRows(u, { since: null, me: you }).length, 'and none while nobody knows when they did')
  same([N.newsSince({ preferences: { value: { onboardedAt: NOW.toISOString() } } }), N.newsSince({ loadedAt: 5, preferences: null }), N.newsSince({}), N.newsSince(null)], [NOW.getTime(), 0, null, null], 'from when: first run’s end; always, for an account read whole with no such date; not known before')
})

await group('the editor', () => {
  same(['title', 'summary', 'body'].map((k) => E.draftProblem(draft({ [k]: '' }))), ['title', null, 'body'], 'a title and a text are asked for, a summary isn’t')
  same([E.draftProblem(draft({ title: 'a'.repeat(NEWS_LIMITS.title + 1) })), E.draftProblem(draft({ summary: 'a'.repeat(NEWS_LIMITS.summary + 1) })), E.draftProblem(draft({ body: 'a'.repeat(NEWS_LIMITS.body + 1) })), E.draftProblem(draft({ body: '  \n' }))], ['titleLong', 'summaryLong', 'bodyLong', 'body'], 'and none too long')
  same([E.publishWords(null), E.publishWords(null, { editing: true }), E.publishWords('title'), E.publishWords('bodyLong')], ['Publish', 'Save', 'Add a title', 'Shorten the text'], 'what the button says')
  ok(E.sameDraft(draft(), draft({ title: '  A new   thing ' })) && !E.sameDraft(draft(), draft({ by: ME })), 'spaces are no change, a name is')
  same(E.cleanDraft({ title: 'a\nb', body: 'x\r\ny\n' }), { title: 'a b', summary: '', body: 'x\ny', by: NEWS_OWNER_DID }, 'as it is saved')
  for (const code of ['OFFLINE', 'SCOPE_MISSING', 'FRONTEND_SESSION_INVALID', 'InvalidSwap', 'RecordNotFound']) ok(E.writeWords({ code }, 'x') !== 'x', `a refusal says what it was: ${code}`)
  const words = JSON.stringify(E.NEWS_COPY)
  ok(!/atproto|AT Protocol|\bPDS\b|—/i.test(words), 'the words keep to spec §7')
  // Every word is drawn by something: none is left over from a version before.
  const code = ['News.jsx', 'NewsItem.jsx', 'NewsEditor.jsx', 'parts.jsx'].map((f) => read(`src/screens/news/${f}`)).join('\n') + read('src/utils/pagePreview.js') + read('src/utils/newsEdit.js').replace(/export const NEWS_COPY[\s\S]*/, '')
  const walk = (o, at) => Object.entries(o).forEach(([k, v]) => (typeof v === 'object' ? walk(v, k) : ok(new RegExp(at ? `\\b${k}\\b` : `(?:NEWS_COPY|copy)\\.${k}\\b`).test(code), `NEWS_COPY.${at ? `${at}.` : ''}${k} is used`)))
  walk(E.NEWS_COPY, '')
})

// ---- the store and the writer over a fake host ------------------------------------------

let esbuild = null
try {
  esbuild = await import('esbuild')
} catch {
  console.log('the store and the writer over a fake host  (skipped: esbuild is not installed)')
}

if (esbuild) {
  const storage = new Map()
  globalThis.localStorage = { getItem: (k) => (storage.has(k) ? storage.get(k) : null), setItem: (k, v) => void storage.set(k, String(v)), removeItem: (k) => void storage.delete(k) }
  const online = { onLine: true }
  Object.defineProperty(globalThis, 'navigator', { value: online, configurable: true })
  const G = (globalThis.__news = { me: ME, may: () => true })
  // One repo, as its host keeps it.
  const makeHost = () => {
    const rows = new Map()
    let n = 0
    const host = {
      rows, down: false, asked: [], writes: [], refuse: null,
      seed: (collection, rkey, value) => rows.set(`${collection}/${rkey}`, { uri: `at://${NEWS_OWNER_DID}/${collection}/${rkey}`, cid: `cid${++n}`, value }),
      list: (collection, { cursor, limit }) => {
        host.asked.push(`list ${collection}`)
        if (host.down) throw new Error('down')
        const all = [...rows.values()].filter((r) => r.uri.includes(`/${collection}/`)).sort((a, b) => (a.uri < b.uri ? 1 : -1))
        const from = cursor ? all.filter((r) => r.uri.split('/').pop() < cursor) : all
        const page = from.slice(0, limit)
        return { records: page, cursor: page.length ? page[page.length - 1].uri.split('/').pop() : undefined }
      },
      get: (collection, rkey) => {
        host.asked.push(`get ${collection}/${rkey}`)
        if (host.down) throw new Error('down')
        const r = rows.get(`${collection}/${rkey}`)
        if (!r) throw Object.assign(new Error('none'), { code: 'RecordNotFound' })
        return r
      },
    }
    const put = async ({ repo, collection, rkey, record, swapRecord }) => {
      if (host.refuse) throw host.refuse
      const held = rows.get(`${collection}/${rkey}`)
      if (swapRecord !== undefined && swapRecord !== (held?.cid ?? null)) throw Object.assign(new Error('Record was at another'), { status: 400 })
      host.writes.push({ repo, collection, rkey, record })
      host.seed(collection, rkey, record)
      const r = rows.get(`${collection}/${rkey}`)
      return { data: { uri: r.uri, cid: r.cid } }
    }
    const deleteRecord = async ({ repo, collection, rkey }) => {
      if (host.refuse) throw host.refuse
      host.writes.push({ repo, collection, rkey, deleted: true })
      rows.delete(`${collection}/${rkey}`)
      return {}
    }
    host.agent = { com: { atproto: { repo: { putRecord: put, deleteRecord } } }, uploadBlob: async () => ({ data: { blob: BLOB } }) }
    host.client = { agentFor: (did) => (did === NEWS_OWNER_DID && !host.signedOut ? host.agent : null) }
    return host
  }
  const stub = {
    'src/state/trackerStore.js': 'export const networkAccount = () => (globalThis.__news.me ? { did: globalThis.__news.me } : null)',
    'src/state/deletionStore.js': 'export const mayWrite = (did) => globalThis.__news.may(did)',
    'src/utils/images.js': 'export const uploadBlobImage = async ({ agent }, file) => (await agent.uploadBlob(file)).data.blob',
    'src/utils/didResolver.js': `export const fromTheirHost = async (did, fn) => fn('host')
export const listRecordsFromPds = async (h, did, collection, opts) => globalThis.__news.host.list(collection, opts)
export const getRecordFromPds = async (did, collection, rkey) => globalThis.__news.host.get(collection, rkey)`,
  }
  const abs = Object.fromEntries(Object.entries(stub).map(([k, v]) => [path.join(ROOT, k), v]))
  const out = await esbuild.build({
    stdin: { contents: "export * from './src/state/newsStore.js'\nexport * from './src/state/newsWriter.js'", resolveDir: ROOT, loader: 'js' },
    bundle: true, write: false, format: 'esm', platform: 'node', logLevel: 'silent',
    plugins: [
      {
        name: 'news-stubs',
        setup(build) {
          build.onResolve({ filter: /^react$/ }, () => ({ path: 'react', namespace: 'custom' }))
          build.onResolve({ filter: /^\./ }, async (args) => {
            if (args.pluginData?.skip) return undefined
            const r = await build.resolve(args.path, { resolveDir: args.resolveDir, kind: args.kind, importer: args.importer, pluginData: { skip: true } })
            return abs[r.path] != null ? { path: r.path, namespace: 'custom' } : r
          })
          build.onLoad({ filter: /.*/, namespace: 'custom' }, (a) => ({ contents: a.path === 'react' ? 'export const useSyncExternalStore = (_, get) => get()' : abs[a.path], loader: 'js' }))
        },
      },
    ],
  })
  const code = out.outputFiles[0].text
  let round = 0
  const load = () => import(`data:text/javascript;base64,${Buffer.from(`${code}\n// ${++round}`).toString('base64')}`)
  const key = (i) => tidFrom((NOW.getTime() - i * 3600e3) * 1000, 1)
  const start = async (count = 0, { keep = false } = {}) => {
    if (!keep) storage.clear()
    online.onLine = true
    Object.assign(G, { me: ME, may: () => true, host: makeHost() })
    for (let i = 0; i < count; i++) G.host.seed(STANDARD.document, key(i), E.documentRecord(draft({ title: `Update ${i}` }), { rkey: key(i), now: new Date(NOW.getTime() - i * 3600e3) }))
    return { S: await load(), host: G.host }
  }

  await group('reading', async () => {
    const { S, host } = await start(70)
    await S.refreshNews({ few: true })
    same([S.getNews().status, S.getNews().updates.length, S.getNews().cursor], ['ready', NEWS_FEW, undefined], 'a launch reads a few')
    await S.refreshNews({ few: true, maxAge: S.NEWS_FRESH_MS })
    ok(host.asked.length === 1, 'and not again within the hour')
    await S.refreshNews({ maxAge: 60e3 })
    same([S.getNews().updates.length, !!S.getNews().cursor], [NEWS_PAGE, true], 'the page reads a page, though a few were just read')
    await S.loadMoreNews()
    await S.loadMoreNews()
    same([S.getNews().updates.length, S.getNews().cursor, S.getNews().updates[69].title], [70, null, 'Update 69'], 'and the older ones to the end')
    host.rows.delete(`${STANDARD.document}/${key(1)}`)
    await S.refreshNews()
    ok(!S.getNews().updates.some((u) => u.title === 'Update 1'), 'one deleted elsewhere goes at the next read')
    host.down = true
    const before = S.getNews().updates
    await S.refreshNews()
    ok(S.getNews().status === 'ready' && S.getNews().stale && S.getNews().updates === before, 'a read that failed leaves what was held, and says so')
    const next = await load()
    ok(next.getNews().status === 'ready' && next.getNews().updates.length === NEWS_FEW, 'the next launch has the newest few at once')
    ok(![...storage.values()].join('').includes('textContent'), 'kept without the words twice')
    const cold = await start(3)
    cold.host.down = true
    await cold.S.refreshNews()
    same([cold.S.getNews().status, cold.S.getNews().updates.length, storage.size], ['error', 0, 0], 'with nothing held a failed read is an error, never none')
    online.onLine = false
    const off = await load()
    await off.refreshNews()
    ok(off.getNews().status === 'offline', 'or offline')
    online.onLine = true
  })

  await group('one by its address', async () => {
    const { S, host } = await start(40)
    ok((await S.loadNewsItem(key(35))).update?.title === 'Update 35', 'an old one the list doesn’t hold')
    same([(await S.loadNewsItem('3aaaaaaaaaa22')).update, S.getNews().missing[N.newsUri('3aaaaaaaaaa22')]], [null, true], 'none there: the host said so')
    host.down = true
    const res = await S.loadNewsItem(key(36))
    ok(res.error && !S.getNews().missing[N.newsUri(key(36))], 'a read that failed is never that')
  })

  await group('publishing, as the account or from another here', async () => {
    const { S, host } = await start()
    const set = await S.setUpNews(host.client)
    same([set.ok, host.writes.length, host.writes[0].rkey, host.writes[0].repo], [true, 1, NEWS_PUBLICATION_RKEY, NEWS_OWNER_DID], 'the publication, in the app’s account')
    ok((await S.loadPublication()).publication?.value.url === NEWS_URL, 'and it is there')
    const sent = await S.publishUpdate(host.client, draft({ by: ME }), { cover: new Blob(['x']) })
    const wrote = host.writes[1]
    same([sent.ok, wrote.repo, wrote.collection, wrote.record.contributors, wrote.record.coverImage, problemsOf(wrote.record, wrote.rkey)], [true, NEWS_OWNER_DID, STANDARD.document, [{ did: ME }], BLOB, []], 'an update signed by someone else is still in the app’s account, with its picture')
    same([S.getNews().updates[0].rkey, S.getNews().updates[0].by], [sent.rkey, [ME]], 'and shows at once')
    const [u] = S.getNews().updates
    await new Promise((r) => setTimeout(r, 5))
    const edit = await S.saveUpdate(host.client, u, draft({ title: 'Better', by: ME }))
    same([edit.ok, S.getNews().updates[0].title, !!S.getNews().updates[0].updatedAt, S.getNews().updates[0].cover], [true, 'Better', true, BLOB], 'an edit')
    const stale = await S.saveUpdate(host.client, u, draft({ title: 'Mine' }))
    same([stale.ok, stale.error.code, S.getNews().updates[0].title], [false, 'InvalidSwap', 'Better'], 'one made from an older version is refused, and nothing is lost')
    same([(await S.deleteUpdate(host.client, u.rkey)).ok, S.getNews().updates.length, host.rows.size], [true, 0, 1], 'deleted')
    ok((await S.saveUpdate(host.client, u, draft())).error.code === 'RecordNotFound', 'and an edit never brings it back')
  })

  await group('who may not', async () => {
    const { S, host } = await start()
    const refused = async (what, fix, code) => {
      fix()
      const r = await S.publishUpdate(host.client, draft())
      same([r.ok, r.error.code, host.writes.length], [false, code, 0], what)
    }
    await refused('the app’s account isn’t signed in here', () => (host.signedOut = true), 'FRONTEND_SESSION_INVALID')
    host.signedOut = false
    await refused('offline: nothing waits to be sent later', () => (online.onLine = false), 'OFFLINE')
    online.onLine = true
    await refused('signed out', () => (G.me = null), 'OAUTH_SESSION_MISSING')
    G.me = ME
    await refused('an account being deleted', () => (G.may = (did) => did !== ME), 'OAUTH_SESSION_MISSING')
    await refused('or the app’s own', () => (G.may = (did) => did !== NEWS_OWNER_DID), 'OAUTH_SESSION_MISSING')
    G.may = () => true
    await refused('not allowed yet', () => (host.refuse = Object.assign(new Error('no'), { code: 'SCOPE_MISSING', status: 403 })), 'SCOPE_MISSING')
  })

  await group('what was written and not sent', async () => {
    const { S } = await start()
    S.keepDraft('new', draft({ title: 'Half' }))
    S.keepDraft('3aaaaaaaaaa22', draft(), 'cid1')
    const next = await load()
    same([next.draftFor('new').draft.title, next.draftFor('3aaaaaaaaaa22').cid], ['Half', 'cid1'], 'is here at the next launch')
    next.keepDraft('new', E.blankDraft(ME))
    next.dropDraft('3aaaaaaaaaa22')
    same([next.draftFor('new'), storage.has('tracker-news-draft')], [null, false], 'and an empty one is let go')
  })
}

// ---- a call as another account ------------------------------------------------------------

await group('oauth-client-backend.js#agentFor', async () => {
  const src = read('oauth-client-backend.js')
  const body = src.slice(src.indexOf('  agentFor(did) {'), src.indexOf('  /** An object shaped like an @atproto/api Agent'))
  same([...body.matchAll(/^\s+(\w+): \(params\) => call/gm)].map((m) => m[1]), ['putRecord', 'deleteRecord'], 'writes a record or deletes one, and nothing else')
  const { BackendOAuthClient } = await import('../oauth-client-backend.js')
  const held = new Map([['tracker-backend-session-did:plc:other', 'tok-other']])
  globalThis.localStorage = { getItem: (k) => held.get(k) ?? null, setItem: (k, v) => void held.set(k, String(v)), removeItem: (k) => void held.delete(k) }
  const c = Object.assign(Object.create(BackendOAuthClient.prototype), { backendUrl: 'https://b.test', sessionToken: 'tok-me', userDid: ME, agent: { mine: true }, grants: { collections: ['x.y.z'] } })
  const told = []
  c._doubtSession = (...a) => told.push(['doubt', ...a])
  c._setSignIn = (...a) => told.push(['signin', ...a])
  c._noteSuccess = () => told.push(['ok'])
  ok(c.agentFor(ME) === c.agent && c.agentFor('did:plc:nobody') === null && c.agentFor(null) === null, 'the page’s own for the account in use, none for one that isn’t signed in')
  const realFetch = globalThis.fetch
  const sent = []
  let answer = () => new Response(JSON.stringify({ success: true, data: { uri: 'u' } }))
  globalThis.fetch = async (url, init) => {
    sent.push(new Headers(init.headers).get('authorization'))
    return answer()
  }
  const agent = c.agentFor('did:plc:other')
  await agent.com.atproto.repo.putRecord({ repo: 'did:plc:other' })
  same([sent, told], [['Bearer tok-other'], []], 'its own token, and nothing said of the session in use')
  for (const [status, code] of [[401, 'FRONTEND_SESSION_INVALID'], [403, 'SCOPE_MISSING']]) {
    answer = () => new Response(JSON.stringify({ success: false, error: 'no', code, collection: 'x.y.z', base: true }), { status })
    const e = await agent.com.atproto.repo.putRecord({}).catch((x) => x)
    same([e.code, told, c.grants.collections], [code, [], ['x.y.z']], `a ${code} of its own leaves the session in use alone`)
  }
  held.clear()
  const gone = await agent.com.atproto.repo.deleteRecord({}).catch((x) => x)
  same([gone.code, sent.length], ['FRONTEND_SESSION_INVALID', 3], 'signed out of in another tab: nothing is sent')
  globalThis.fetch = realFetch
})

// ---- a shared link ----------------------------------------------------------------------------

await group('a shared link’s card, and the tags that say which record the page is', async () => {
  same([previewTarget('/updates'), previewTarget('/updates/'), previewTarget(`/updates/${RKEY}`), previewTarget('/updates/new'), previewTarget(`/updates/${RKEY}/edit`)].map((t) => t.kind), ['news', 'news', 'update', 'home', 'home'], 'which addresses have one')
  same([canonicalPath('/updates/'), canonicalPath(`/updates/${RKEY}?ref=x`)], ['/updates', `/updates/${RKEY}`], 'their own address')
  const v = E.documentRecord(draft({ title: 'A "new" <thing>' }), { rkey: RKEY, now: NOW })
  const host = (over) => async (u) => {
    const url = new URL(String(u))
    if (url.host === 'plc.directory') return new Response(JSON.stringify(didDoc({ did: NEWS_OWNER_DID, handle: 'ethogram.app' }, NEWS_PDS.replace('.test', '.org'))))
    return over(url)
  }
  const at = (path, over, now = NOW) => cardFor(path, { now, fetch: host(over), env: {} })
  const got = await at(`/updates/${RKEY}`, (url) => new Response(JSON.stringify({ uri: N.newsUri(RKEY), cid: 'c', value: url.searchParams.get('repo') === NEWS_OWNER_DID ? v : null })))
  same([got.settled, got.card.kind, got.card.meta.title, got.card.meta.description, got.card.panel.title], [true, 'update', 'A "new" <thing>', 'What it is.', '18 October 2026'], 'an update’s')
  const { title, tags } = tagsFor(got, `/updates/${RKEY}`, APP_ORIGIN)
  ok(title.includes('A "new" <thing>') && tags.includes('A &quot;new&quot; &lt;thing&gt;') && !tags.includes('<thing>'), 'its title, escaped')
  ok(tags.includes(`<link rel="site.standard.document" href="${N.newsUri(RKEY)}">`) && tags.includes(`<link rel="site.standard.publication" href="${NEWS_PUBLICATION_URI}">`), 'and the two records')
  const page = tagsFor(await at('/updates', () => new Response('', { status: 500 })), '/updates', APP_ORIGIN).tags
  ok(page.includes(NEWS_PUBLICATION_URI) && !page.includes('site.standard.document') && newsCard().kind === 'news', 'the page of them, read from nowhere')
  const none = await at(`/updates/${RKEY}`, () => new Response(JSON.stringify({ error: 'RecordNotFound' }), { status: 400 }))
  const ahead = await at(`/updates/${RKEY}`, () => new Response(JSON.stringify({ value: v })), new Date(NOW.getTime() - 1000))
  const failed = await at(`/updates/${RKEY}`, () => new Response('', { status: 502 }))
  same([none, ahead, failed].map((g) => [g.card.kind, g.settled]), [['home', true], ['home', true], ['home', false]], 'none there, one not out yet, and a read that failed')
  ok(!tagsFor(none, `/updates/${RKEY}`, APP_ORIGIN).tags.includes('site.standard'), 'name no record')
  ok(updateCard(N.updateOf(rec(E.documentRecord(draft({ summary: '' }), { rkey: RKEY, now: NOW })), { now: NOW })).meta.description === 'It does this now.', 'with no summary, how it begins')
})

// ---- where the code is ---------------------------------------------------------------------------

await group('the rules on the files', () => {
  const strip = (s) => s.replace(/\/\*[\s\S]*?\*\//g, '').replace(/(^|\s)\/\/.*$/gm, '')
  const store = strip(read('src/state/newsStore.js'))
  const writer = strip(read('src/state/newsWriter.js'))
  const service = strip(read('src/services/newsService.js'))
  ok(![store, writer, service].some((s) => /\$type/.test(s)), 'records are built only by utils/newsEdit.js (rule 27)')
  ok(![store, writer].some((s) => /putRecord|deleteRecord|createRecord|applyWrites/.test(s)), 'and written only by services/newsService.js')
  ok(![store, writer, service].some((s) => /outbox|enqueue/i.test(s)), 'never through the outbox')
  ok(/mayWrite\(acct\.did\)/.test(writer) && /mayWrite\(NEWS_OWNER_DID\)/.test(writer), 'the writer asks about both accounts (rule 17)')
  const lazyOnly = /from '[^']*(newsEdit|newsWriter|utils\/markdown|screens\/news)[^']*'/
  const eager = ['src/app/AppRoot.jsx', 'src/app/Shell.jsx', 'src/app/nav.js', 'src/app/routes.jsx', 'src/app/gate.js', 'src/app/effects/NewsSync.jsx', 'src/state/newsStore.js', 'src/state/notificationStore.js', 'src/services/newsService.js', 'src/utils/news.js', 'src/utils/notifications.js', 'src/hooks/useNews.js', 'src/hooks/useAuth.js', 'src/screens/settings/SettingsRows.jsx', 'src/screens/landing/Landing.jsx']
  for (const f of eager) ok(!lazyOnly.test(read(f)), `${f} loads none of the writing side`)
  for (const s of ['News', 'NewsItem', 'NewsEditor']) ok(read('src/app/screens.jsx').includes(`${s}: () => import('../screens/news/${s}.jsx')`) && existsSync(path.join(ROOT, `src/screens/news/${s}.jsx`)), `${s} is a lazy screen`)
  const help = read('scripts/preview/shoot.mjs')
  ok(NEWS_MODES.every((m) => help.includes(m)), 'the harness’s help names every --news mode')
  ok(/\*\*Updates about \{app\}[^\n]*:\*\*[^\n]*IP address/.test(read('src/constants/legal.js')), 'the privacy policy says who is asked')
})

console.log(`\n${checks - failures}/${checks} checks passed`)
process.exit(failures ? 1 : 0)
