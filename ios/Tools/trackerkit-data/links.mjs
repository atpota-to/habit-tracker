// F-links (06 §5.2, §5.3, §5.18; unit 2d of K2.8): what the web's own code
// answers for rich text, the app's links and the record permalinks, so the
// Swift ports (Util/Social/Share/RichText.swift, OG.swift and
// Util/Routing/Permalinks.swift) are checked against the JS row by row.
//
//   js-richtext-posts.json    richtext.js: buildRichText, clampPostText, postBudget, externalEmbed,
//                             and the posts services/postService.js#sendComposedPost makes of them
//   js-richtext-host.json     richtext.js#hostOf: `new URL(x).host` over whole and broken addresses
//   js-links-og.json          og.js#ogImageUrl and #shareUrl, appLink.js#buildAppLink and its origin
//   js-links-share.json       where api/share.js sends a person who opens a /s link (and the rows
//                             the port answers otherwise, having no IDNA: `idna`)
//   js-links-permalinks.json  permalinks.js: every function, over whole and broken URIs and paths
//
// Every case is either on a list of awkward inputs or drawn from a seeded
// generator (mulberry32), so a second run writes the same bytes. Nothing
// reads the clock or Math.random.
//
// How values are spelled, because JSON cannot hold them all:
// - an argument the JS was not given (`undefined`) is a key left out;
// - a string JS cut inside a surrogate pair is written without the lone
//   half, and the row says so (`titleLone`, `descriptionLone`, `lone`).
// The Swift suites that read these are RichTextTests, OGTests and
// PermalinksTests.

import fs from 'node:fs'
import path from 'node:path'
import { fileURLToPath } from 'node:url'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '../../..')
const NS = 'to.atpota.tracker'

/* ---- the generator --------------------------------------------------------- */

function mulberry32(seed) {
  let a = seed >>> 0
  return () => {
    a = (a + 0x6d2b79f5) | 0
    let t = Math.imul(a ^ (a >>> 15), 1 | a)
    t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296
  }
}

function random(seed) {
  const next = mulberry32(seed)
  const int = (lo, hi) => lo + Math.floor(next() * (hi - lo + 1))
  const pick = (list) => list[int(0, list.length - 1)]
  return { next, int, pick, chance: (p) => next() < p }
}

// How much is drawn. The committed files are one helping from the seeds as
// they are written; `build` below can ask for more, from other seeds.
const ONCE = { times: 1, seed: 0 }

// A row with the keys whose value is undefined left out, in the order given.
const row = (fields) => Object.fromEntries(Object.entries(fields).filter(([, v]) => v !== undefined))
const pointsOf = (s) => Array.from(s).length
const hasLoneSurrogate = (s) => /[\ud800-\udbff](?![\udc00-\udfff])|(?<![\ud800-\udbff])[\udc00-\udfff]/.test(s)

/* ---- rich text --------------------------------------------------------------- */

// Words whose UTF-8, UTF-16 and code point lengths all differ, and the
// things a post is made of.
const WORDS = [
  'Run', 'km', 'a', 'go', 'word', 'logged', 'Canal loop', 'é', 'e\u0301', 'Ünï', '日本語', 'かな', 'שלום', 'مرحبا', '😀', '🏃', '🏃🏽‍♀️', '👍🏽', '👨‍👩‍👧', '🇬🇧',
  '𝒳', '𐍈', '’', '“x”', '…', '·', '–', '#Run', '@mira.test', 'https://x.test/a?b=1', '0', '42', '-',
]
// What stands between words: a space mostly, then the spaces trimEnd strips
// and two it does not (U+0085, U+200B).
const GAPS = [' ', ' ', ' ', ' ', ' ', ' ', '  ', '\n', '\n\n', '\t', '\u00a0', '\u3000', '\ufeff', '\u2028', '\u0085', '\u200b', '']

function sentence(r, points, { words = WORDS, gaps = GAPS } = {}) {
  let s = ''
  while (pointsOf(s) < points) s += r.pick(words) + r.pick(gaps)
  return s
}

const DIDS = ['did:plc:mira', 'did:plc:jonas', 'did:plc:preview7harness7fixturez', 'did:web:example.com']
const HANDLES = ['mira.test', 'jonas.test', 'a.b', 'cc.dd', 'x', 'mira.bsky.social', 'alexrivera.bsky.social', 'xn--bcher-kva.example', 'a-very-long-handle-for-someone.bsky.social']
const BLOB = { $type: 'blob', ref: { $link: 'bafkreihdwdcefgh4dqkjv67uzcmw7ojee6xedzdetojuzjevtenxquvyku' }, mimeType: 'image/png', size: 4821 }

async function postsFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const { buildRichText, clampPostText, postBudget, externalEmbed, utf8Len, POST_MAX_GRAPHEMES } = await load('src/utils/richtext.js')
  const { sendComposedPost } = await load('src/services/postService.js')
  if (POST_MAX_GRAPHEMES !== 300) fail(`richtext.js#POST_MAX_GRAPHEMES is ${POST_MAX_GRAPHEMES}, not 300: RichText.postMaxGraphemes must follow`)

  // buildRichText. A segment is a string, null, or { text?, mention?, link?, tag? }.
  const r = random(61 + seed)
  const builds = [
    // 06 §5.2's rows.
    ['Hi ', { text: '@mira.test', mention: 'did:plc:mira' }, ' 🏃🏽‍♀️ ', { text: 'link', link: 'https://x.test' }, ' ', { text: '#Run', tag: '#Run' }, '', null, { text: '' }],
    ['a', 'b'],
    [{ text: 'x', mention: 'did:plc:mira', link: 'https://x.test', tag: 'Run' }],
    ['Run 🏃🏽‍♀️ go\n\n', { text: '@mira.test', mention: 'did:plc:mira' }, ' ', { text: '@jonas.test', mention: 'did:plc:jonas' }],
    ['', { text: '@a.b', mention: 'did:a' }],
    // No segments, nothing but empty ones, features that are empty strings.
    [],
    ['', null, {}, { text: '' }, { mention: 'did:plc:mira' }],
    [{ text: 'x', mention: '' }, { text: 'y', link: '' }, { text: 'z', tag: '' }],
    [{ text: 'a', tag: '#' }, { text: 'b', tag: '##Run' }, { text: 'c', tag: 'Run#' }, { text: 'd', tag: '#\u0301x' }, { text: 'e', tag: ' #Run' }],
    [{ text: 'é’😀', link: 'https://x.test' }, { text: 'e\u0301', mention: 'did:plc:mira' }, { text: '\u0000', tag: 'nul' }],
    [{ text: '\ufeff', link: 'https://x.test/\ufeff' }, '\ufeff', { text: '👨‍👩‍👧', mention: 'did:plc:jonas' }],
  ]
  const segment = () => {
    const kind = r.int(0, 11)
    if (kind === 0) return null
    if (kind <= 4) return r.chance(0.1) ? '' : r.pick(WORDS) + r.pick(GAPS)
    const text = r.chance(0.1) ? '' : r.pick(WORDS)
    const seg = r.chance(0.08) ? {} : { text }
    if (r.chance(0.5)) seg.mention = r.chance(0.1) ? '' : r.pick(DIDS)
    if (r.chance(0.3)) seg.link = r.chance(0.1) ? '' : r.pick(['https://x.test', 'https://bsky.app/profile/mira.test', 'at://did:plc:me/x/y'])
    if (r.chance(0.3)) seg.tag = r.pick(['Run', '#Run', '##x', '#', '', 'é', '#😀'])
    return seg
  }
  while (builds.length < 200 * times) builds.push(Array.from({ length: r.int(0, 8) }, segment))
  const build = builds.map((segments) => {
    const result = buildRichText(segments)
    // A facet's range is bytes of the text's UTF-8: read each back.
    const bytes = new TextEncoder().encode(result.text)
    if (utf8Len(result.text) !== bytes.length) fail('richtext.js#utf8Len is no longer the UTF-8 length')
    for (const facet of result.facets || []) {
      const { byteStart, byteEnd } = facet.index
      if (!(byteStart >= 0 && byteStart < byteEnd && byteEnd <= bytes.length)) fail(`buildRichText gave a facet outside its text: ${JSON.stringify(facet.index)}`)
    }
    return { segments, result }
  })

  // clampPostText. Most rows have a small limit, so the cut, the last space
  // before it and the 0.6 line are all inside a short string.
  const rc = random(62 + seed)
  const clamps = [
    // 06 §5.2's rows.
    ['x'.repeat(301)],
    [Array.from({ length: 80 }, (_, i) => `word${i}`).join(' ')],
    ['😀'.repeat(305)],
    ['a '.repeat(200), 10],
    [`${'😀'.repeat(150)} ${'x'.repeat(200)}`],
    // 03 §5.8's rows.
    ['word '.repeat(70)],
    ['short'],
    // The edges of the count, of the 0.6 line and of what trimEnd strips.
    ['x'.repeat(300)], ['x'.repeat(299)], ['😀'.repeat(300)], ['😀'.repeat(301)], [''], [' '], ['   ', 2],
    ['  fits  ', 8], ['abc def', 0], ['abc def', 1], ['abc def', 2], ['abc def', -1], ['abc def', -5], ['abc def', 6], ['abc def', 7], ['abc def', 8],
    ['aaaaaa bbbb', 10], ['aaaaaaa bbb', 10], ['aaaaa bbbbb', 10], ['aaaaaa  bbb', 10], ['aaaaaa\u00a0 bbb', 10], ['aaaaaa \u00a0bbb', 10],
    ['aaaaaaaa\u3000b', 10], ['aaaaaaaa\ufeffbb', 10], ['aaaaaaaa\u0085bb', 10], ['aaaaaaaa\u200bbb', 10], ['aaaaaaaa\nbb', 10], ['aaaaaaa \nbb', 10],
    ['😀😀😀 😀😀😀😀😀😀', 8], ['😀😀😀😀 😀😀😀😀😀', 8], ['😀😀😀😀😀 😀😀😀😀', 8], ['🏃🏽‍♀️ 🏃🏽‍♀️ 🏃🏽‍♀️', 10], ['e\u0301e\u0301e\u0301 e\u0301e\u0301e\u0301', 9],
    ['x'.repeat(61), 60], ['word '.repeat(13), 60], ['x'.repeat(276), 275], [`${'word '.repeat(54)}tail and more`, 275],
  ]
  while (clamps.length < 300 * times) {
    const max = rc.chance(0.75) ? rc.int(4, 40) : rc.pick([60, 100, 275, 300])
    const text = sentence(rc, max + rc.int(-3, 12))
    clamps.push(rc.chance(0.06) && max === 300 ? [text] : [text, max])
  }
  // A limit of -2 or less and no space in the cut: -1 is past max * 0.6, so the JS takes slice(0, -1),
  // one UTF-16 unit, which can be the second half of a pair. The first half then stops trimEnd.
  clamps.push(
    ['a\n😀xxx', -2], ['a\u00a0😀xxx', -2], ['a\n😀xxxx', -3], ['\ufeff😀xxx', -2], ['a\n😀\n😀xxx', -2], ['😀xxx', -2], ['a\nbxxx', -2], ['a\t\n😀xxx', -4], ['a \n😀xxx', -2], ['a, \n😀xxx', -2],
    ['a\n😀xxx', -1], ['a\n😀xxx', 0], ['a\n😀xxx', 1],
  )
  // Any limit below 1, which no caller passes and the JS answers all the same: short strings of
  // letters, pairs and the whitespace trimEnd strips, so a cut pair has something before it to keep.
  const rn = random(66 + seed)
  const SMALL = ['a', 'b', ' ', '\n', '\u00a0', '\ufeff', '😀', '🏃', ',', 'é']
  const some = (n, from) => Array.from({ length: n }, () => rn.pick(from)).join('')
  for (let i = 0; i < 40 * times; i++) {
    const max = rn.int(-6, 0)
    // Half the rows end their cut on a pair, with no space before it; the rest fall where they fall.
    if (max <= -2 && rn.chance(0.5)) clamps.push([some(rn.int(0, 4), SMALL.filter((c) => c !== ' ')) + rn.pick(['😀', '🏃']) + some(1 - max, ['a', 'b', ',', 'é', '\n']), max])
    else clamps.push([some(rn.int(1, 9), SMALL), max])
  }
  const clamp = clamps.map(([text, max]) => {
    const r = max === undefined ? clampPostText(text) : clampPostText(text, max)
    // Where the JS cut a pair in two, its answer ends with the pair's first half and the "…". No Swift
    // string can hold the half, so the row holds the text without it and says so.
    const lone = /[\ud800-\udbff]…$/.test(r)
    const out = lone ? `${r.slice(0, -2)}…` : r
    if (hasLoneSurrogate(out)) fail(`clampPostText left a lone surrogate inside its text: ${JSON.stringify(text)}`)
    if (lone && !(max <= -2)) fail(`clampPostText cut a pair in two at a limit of ${max}: only -2 and below should (06 §2.15)`)
    return row({ text, max, lone: lone || undefined, r: out })
  })
  if (clamp.filter((c) => c.lone).length < 10) fail('fewer than ten clamp rows cut a pair in two')

  // postBudget. A mention is { did, handle }; one with no handle, or null, counts 2.
  const rb = random(63 + seed)
  const budgets = [
    // 06 §5.2's and 03 §5.8's rows.
    ['Hello', []], ['Hello', ['mira.bsky.social']], ['Hello', ['a.b', 'cc.dd']], ['', ['x']], ['👍🏽', []], ['x'.repeat(320), []], [null, []],
    ['hi', ['mira.test']], ['y'.repeat(287), ['mira.test']],
    ['Hello', [null]], ['Hello', ['']], ['Hello', [null, 'a.b', '']], ['🏃🏽‍♀️', ['😀.test']], ['x', ['mira.test'], 10], ['x', [], 0], ['xx', [], 1], ['', [], -3],
  ]
  while (budgets.length < 150 * times) {
    const message = rb.chance(0.08) ? null : sentence(rb, rb.int(0, 40))
    const handles = Array.from({ length: rb.int(0, 4) }, () => (rb.chance(0.12) ? null : rb.chance(0.08) ? '' : rb.pick([...HANDLES, '😀.test', 'é.test'])))
    budgets.push(rb.chance(0.25) ? [message, handles, rb.int(-2, 80)] : [message, handles])
  }
  const budget = budgets.map(([message, handles, max]) => {
    // The two things a list can hold that have no handle count the same.
    const asObjects = handles.map((h) => (h === null ? {} : { did: 'did:plc:x', handle: h }))
    const withNulls = handles.map((h) => (h === null ? null : { did: 'did:plc:x', handle: h }))
    const result = max === undefined ? postBudget(message, asObjects) : postBudget(message, asObjects, max)
    const other = max === undefined ? postBudget(message, withNulls) : postBudget(message, withNulls, max)
    if (JSON.stringify(result) !== JSON.stringify(other)) fail('postBudget counts a null mention and one with no handle differently')
    if (!handles.length && JSON.stringify(postBudget(message, null, max ?? 300)) !== JSON.stringify({ ...result, max: max ?? 300 })) fail('postBudget reads a null list and an empty one differently')
    return row({ message, handles, max, r: result })
  })

  // externalEmbed. The title is cut at 300 UTF-16 units and the description at 1000.
  const re = random(64 + seed)
  const long = (units, tail) => 't'.repeat(units) + tail
  const embeds = [
    // 06 §5.2's rows.
    { uri: 'https://x', title: 't'.repeat(305), description: null },
    { uri: '', title: 'A title', description: 'x' },
    { uri: null, title: 'A title', description: 'x' },
    { uri: 'https://x.test/s?title=Run', title: 'Run · 5 km', description: 'Check in once or twice a day. Track anything.', image: BLOB },
    { uri: 'https://x.test', title: '', description: '' },
    { uri: 'https://x.test', title: null, description: null, image: null },
    // A cut on each side of a surrogate pair.
    { uri: 'https://x.test', title: long(298, '😀x'), description: long(998, '😀x') },
    { uri: 'https://x.test', title: long(299, '😀x'), description: long(999, '😀x') },
    { uri: 'https://x.test', title: long(300, '😀x'), description: long(1000, '😀x') },
    { uri: 'https://x.test', title: long(297, '🏃🏽‍♀️'), description: long(996, '🏃🏽‍♀️'), image: BLOB },
    { uri: 'https://x.test', title: long(296, 'e\u0301e\u0301e\u0301'), description: 'd'.repeat(1000) },
    { uri: 'https://x.test', title: 't'.repeat(300), description: 'd'.repeat(1001) },
  ]
  while (embeds.length < 58 * times) {
    const titleUnits = re.chance(0.3) ? re.int(290, 299) : re.int(0, 40)
    const title = re.chance(0.08) ? null : sentence(re, titleUnits)
    const description = re.chance(0.08) ? null : re.chance(0.1) ? long(re.int(990, 999), sentence(re, 8)) : sentence(re, re.int(0, 60))
    embeds.push(row({ uri: re.pick(['https://x.test', 'https://app.test/s?kind=log&title=Run', '/s?title=x', 'at://did:plc:me/x/y']), title, description, image: re.chance(0.3) ? BLOB : undefined }))
  }
  const embed = embeds.map((args) => {
    const result = externalEmbed(args)
    if (!result) return { ...args, r: null }
    // JS keeps the first half of a pair the cut falls inside. No Swift
    // string can hold it, so the row holds the text without it and says so.
    const out = { $type: result.$type, external: { ...result.external } }
    const flags = {}
    for (const key of ['title', 'description']) {
      const text = out.external[key]
      if (/[\ud800-\udbff]$/.test(text)) {
        out.external[key] = text.slice(0, -1)
        flags[`${key}Lone`] = true
      }
      if (hasLoneSurrogate(out.external[key])) fail(`externalEmbed left a lone surrogate inside its ${key}`)
    }
    return { ...args, ...flags, r: out }
  })

  // The post sendComposedPost puts: the message cut to leave room for the
  // mention line, then one facet over each "@handle".
  const rp = random(65 + seed)
  const posts = [
    // 03 §5.8's and check-sharing's rows.
    ['  Join me 🏃🏽‍♀️ go  ', [{ did: 'did:plc:mira', handle: 'mira.test' }, { did: 'did:plc:jonas', handle: 'jonas.test' }, { did: 'did:plc:x', handle: '' }]],
    ['Hello world', []],
    ['y'.repeat(287), [{ did: 'did:plc:mira', handle: 'mira.test' }]],
    ['y'.repeat(288), [{ did: 'did:plc:mira', handle: 'mira.test' }]],
    ['x'.repeat(400), []],
    ['x'.repeat(276), [{ did: 'did:plc:mira', handle: 'mira.test' }, { did: 'did:plc:jonas', handle: 'jonas.test' }]],
    ['', [{ did: 'did:a', handle: 'a.b' }]],
    ['   ', [{ did: 'did:a', handle: 'a.b' }, null, { did: '', handle: 'no.did' }, { handle: 'no.did' }]],
    ['Run 🏃🏽‍♀️ go', [{ did: 'did:plc:mira', handle: 'mira.test' }, { did: 'did:plc:jonas', handle: 'jonas.test' }]],
    ['', []],
    ['   ', []],
    ['\ufeff\u00a0', [null]],
  ]
  while (posts.length < 66 * times) {
    const mentions = Array.from({ length: rp.int(0, 5) }, () => (rp.chance(0.08) ? null : rp.chance(0.08) ? { did: '', handle: rp.pick(HANDLES) } : { did: rp.pick(DIDS), handle: rp.chance(0.08) ? '' : rp.pick(HANDLES) }))
    const reserve = mentions.filter((m) => m && m.did && m.handle).reduce((n, m) => n + m.handle.length + 2, 2)
    const room = Math.max(60, 300 - (reserve > 2 ? reserve : 0))
    const pad = () => rp.pick(['', '', ' ', '\n', '\u00a0 '])
    const message = pad() + sentence(rp, rp.chance(0.6) ? room + rp.int(-6, 6) : rp.int(1, 40), { gaps: [' ', ' ', ' ', ' ', '\n', '\u00a0', ''] }) + pad()
    posts.push([message, mentions])
  }
  const composed = []
  for (const [message, mentions] of posts) {
    const put = []
    const agent = {
      com: { atproto: { repo: { putRecord: async (args) => (put.push(args), { data: { uri: `at://${args.repo}/${args.collection}/${args.rkey}`, cid: 'c' } }) } } },
    }
    let error
    try {
      await sendComposedPost(agent, 'did:plc:alex', { message, mentions })
    } catch (err) {
      error = err.message
    }
    if (error !== undefined) {
      if (error !== 'empty post') fail(`sendComposedPost threw ${JSON.stringify(error)} for ${JSON.stringify(message)}`)
      composed.push({ message, mentions, error })
      continue
    }
    const { text, facets } = put[0].record
    if (pointsOf(text) > 300 && mentions.filter((m) => m && m.did && m.handle).length < 4) fail(`sendComposedPost put ${pointsOf(text)} code points`)
    composed.push(row({ message, mentions, text, facets }))
  }

  return {
    about:
      'richtext.js, and the posts postService.js makes with it. build: buildRichText(segments), a segment being a string, null or { text?, mention?, link?, tag? }; `result` is what it returned, with no `facets` key when there are none. clamp: clampPostText(text, max), `max` left out where the JS was given none; `lone` says the JS text holds one more UTF-16 unit before its "…", the first half of a pair the cut fell inside (a limit of -2 or less), which the row leaves out. budget: postBudget(message, mentions, max), `handles` being each mention\'s handle (null for a mention that is null or has none). embed: externalEmbed({ uri, title, description, image }); `r` is null or the embed; titleLone or descriptionLone says the JS text ends with one more UTF-16 unit, the first half of a pair the cut fell inside, which the row leaves out. composed: sendComposedPost(agent, did, { message, mentions }): `text` and `facets` of the record it put, or `error` where it threw.',
    build,
    clamp,
    budget,
    embed,
    composed,
  }
}

/* ---- hostOf ------------------------------------------------------------------ */

// `new URL(x).host` for addresses whose host is ASCII: every answer is the
// URL standard's, which RichText.hostOf follows by hand.
const HOSTS = [
  // 06 §5.2's rows.
  'https://bsky.app/profile/x?ref=1', 'https://Example.TEST:8080/a', 'mailto:x@y', 'not a url', '',
  // Default ports, and the port's edges.
  'https://example.com:443/', 'http://example.com:80/', 'http://example.com:443/', 'https://example.com:80/', 'ws://h:80', 'wss://h:443', 'ws://h:443', 'ftp://h:21/', 'ftp://h:80/',
  'https://example.com:/x', 'https://example.com:0/', 'https://example.com:00443/', 'https://example.com:08080/x', 'https://example.com:65535/', 'https://example.com:65536/',
  'https://example.com:99999/', 'https://example.com:99999999999999999999/', 'https://example.com:80a/', 'https://example.com:8080:1/', 'https://example.com: 80/', 'https://example.com:-1/',
  // The scheme, and what follows it.
  'HTTP://EXAMPLE.com', 'HtTpS://X.TEST', 'http:example.com', 'http:/example.com/x', 'http:////example.com', 'http:\\\\example.com\\x', 'https:/\\example.com', 'wss:\\\\\\x', 'ftp:/\\/x:21',
  'http://', 'https://', 'https:///x', 'http://?x', 'http:', 'http:/', 'http:#x', '1http://x', 'http//x', ':x', '+a://x', 'a+b-c.d://Host/', 'ht_tp://x', 'h ttp://x', 'http ://x',
  '/s?x=1', '/s?kind=log&title=Run', '//example.com/x', 'example.com', 'example.com:80', 'localhost:3000/x', 'c:\\x', 'a:b', 'a:', 'a:/', 'a://', 'a:///x',
  // Spaces and controls around and inside.
  '  https://example.com/  ', '  https://exa\tmple.com/  ', '\u0000https://x.test/\u001f', '\thttps://x.test\n', 'h\nttp://exam\tple.com/', 'https://exa\tmple.com/', 'https://exa mple.com/', 'https://x.test\u0000/', '\u00a0https://x.test',
  // Who it is, before the host.
  'https://user:pw@example.com/x', 'https://a@b@example.com/', 'https://a:b@c:d@example.com:8443/', 'https://example.com:8443@evil.test/', 'http://user@/x', 'http://@/x', 'http://@example.com/',
  'http://:80/', 'http://:@example.com/', 'https://example.com/a@b', 'https://example.com?a@b', 'https://example.com#a@b:1', 'https://example.com\\@evil.test/', 'https://evil.test\\@example.com/',
  // Where the host ends.
  'https://example.com#frag', 'https://example.com?q', 'https://example.com\\x', 'https://example.com.:443', 'https://example.com./', 'https://.example.com/', 'https://a..b/', 'https://./', 'https://../',
  // Escapes and the characters a host may not hold.
  'https://%65xample.com/', 'http://exa%6Dple.com/', 'http://EXA%4dPLE.com/', 'http://a%2Fb/', 'http://a%25b/', 'http://a%20b/', 'http://a%3Ab/', 'http://example.com%3A80/', 'http://a%/', 'http://a%zz/',
  'http://%FF.com/', 'http://%C3.com/', 'http://a%9Bb/', 'https:%\n9b', 'http://a\ufffdb/', 'http://a|b/', 'http://a^b/', 'http://a<b/', 'http://a>b/', 'http://a[b/', 'http://a]b/', 'http://a{b}/', 'http://a`b/', 'http://a"b/', "http://a'b/", 'http://a!$&()*+,;=b/', 'http://a_b.c-d/', 'http://a~b/',
  // A host that ends in a number is an IPv4 address.
  'http://1.2.3.4/', 'http://1.2.3.4./', 'http://1.2.3.4../', 'http://1.2.3.4.5/', 'http://1.2.3/', 'http://1.2/', 'http://1/', 'http://256.1.1.1/', 'http://1.256/', 'http://1.2.3.256/', 'http://1.2.65536/',
  'http://1.16777216/', 'http://0300.0250.0.1/', 'http://0xC0A80001/', 'http://0XC0.0xa8.0.1/', 'http://4294967295/', 'http://4294967296/', 'http://99999999999999999999/', 'http://1.2.3.08/', 'http://1.2.3.0x/',
  'http://0x/', 'http://0x.0x/', 'http://09/', 'http://00/', 'http://0/', 'http://1.a/', 'http://a.1/', 'http://a.0x1/', 'http://a.1./', 'http://1e3/', 'http://0x7f.1/', 'http://1..2/', 'http://.1/', 'http://1.2.3.4x/',
  // IPv6, in brackets.
  'https://[::1]:8080/', 'https://[2001:DB8:0:0:0:0:0:1]/', 'http://[::]/', 'http://[::ffff:1.2.3.4]/', 'http://[1:2:3:4:5:6:7:8]/', 'http://[1::8]/', 'http://[1:0:0:2:0:0:0:3]/', 'http://[0:0:1:0:0:1:0:0]/',
  'http://[1:0:0:0:1:0:0:0]/', 'http://[0:1:0:1:0:1:0:1]/', 'http://[::1/', 'http://[1:2:3:4:5:6:7]/', 'http://[1:2:3:4:5:6:7:8:9]/', 'http://[::1::]/', 'http://[g::1]/', 'http://[::1]x/', 'http://[::12345]/',
  'http://[::1.2.3]/', 'http://[::1.2.3.4.5]/', 'http://[1:2:3:4:5:6:1.2.3.4]/', 'http://[1:2:3:4:5:6:7:1.2.3.4]/', 'http://[::01.2.3.4]/', 'http://[::1.2.3.256]/', 'http://[::1.2.3.]/', 'http://[::.1.2.3]/',
  'http://[ABCD:EF01::]/', 'http://[:1]/', 'http://[1:]/', 'http://[]/', 'http://[:]/', 'http://[:::]/', 'http://[1:2:3:4:5:6:7::]/', 'http://[::2:3:4:5:6:7:8]/', 'http://[1::2:3:4:5:6:7:8]/', 'http://[::1%eth0]/',
  'http://[::1]:/', 'http://[::1]:80/', 'http://[0::0:1.2.3.4]/', 'http://[ffff:ffff:ffff:ffff:ffff:ffff:255.255.255.255]/', 'http://[00000::1]/', 'http://[0001:02:3::]/',
  // file: has a host of its own kind.
  'file:///x', 'file://host/x', 'file://HOST/x', 'file://localhost/x', 'file://LOCALHOST/', 'file://C:/x', 'file://c|/x', 'file://cc:/x', 'file:x', 'file:/x', 'file:\\\\host\\x', 'file://host:80/', 'file://u@host/',
  'file://', 'file://?x', 'file://1.2.3/', 'file://[::1]/x', 'file://a%20b/',
  // Schemes the standard does not know: the host is kept as it was written.
  'foo://Bar:80/x', 'foo:bar', 'foo:/bar', 'foo://', 'foo:///x', 'foo://h?x', 'foo://h#x', 'foo://h\\x', 'foo://a b/', 'foo://a%20b/', 'foo://A%4dB/', 'foo://[::1]:9/', 'foo://[::1', 'foo://x:80', 'foo://x:',
  'foo://:80', 'foo://u:p@H/', 'foo://u@/', 'foo://é.test/', 'foo://a\u007fb/', 'foo://a\u0001b/', 'foo://1.2.3/', 'foo://a|b/', 'foo://a^b/', 'foo://a<b/', "foo://a!$&'()*+,;=b/", 'foo://x:65536/', 'foo://x:65535/',
  'blob:https://example.com/uuid', 'data:text/plain,hi', 'javascript:alert(1)', 'about:blank', 'tel:+1', 'urn:isbn:1', 'did:plc:me', 'at://did:plc:me/to.atpota.tracker.number/3k', 'to.atpota.tracker://oauth/callback',
]

// Hosts that are not ASCII, or spell an "xn--" label: the standard runs
// them through IDNA, which RichText.hostOf does not (06 §2.15). Not compared.
// (Escapes that are not UTF-8 are compared: they read as U+FFFD, which no
// host may hold, with IDNA or without.)
const IDNA_HOSTS = [
  'http://bücher.de/', 'https://BÜCHER.de:8443/', 'http://xn--bcher-kva.de/', 'http://XN--BCHER-KVA.de/', 'http://xn--/', 'http://a.xn--b/', 'http://%C3%A9.com/', 'http://faß.de/',
  'http://ａｂｃ.com/', 'http://a\u00adb.com/', 'http://日本語.jp/', 'http://a。b/', 'http://é.1/', 'file://é/x', 'ws://ünï:80',
]

function hostFixture(hostOf, fail, more = ONCE) {
  const { times, seed } = more
  const r = random(71 + seed)
  const schemes = ['http', 'https', 'HTTPS', 'ws', 'wss', 'ftp', 'foo', 'at', 'web+x', 'file']
  const slashes = ['://', '://', '://', '://', ':', ':/', ':///', ':\\\\', ':/\\', '://\\/']
  const users = ['', '', '', '', 'u@', 'u:p@', '@', 'a@b@', ':@', 'a%40b@']
  const names = [
    'example.com', 'Example.COM', 'bsky.app', 'app.test', 'localhost', 'a', 'A.B.c', 'a-b.c_d', 'x.y.z.', '.x', 'a..b', '%61pp.test', 'a%2eb', '1.2.3.4', '127.1', '0x7f.0.0.1', '0177.1', '1.2.3', '4294967295',
    '4294967296', '1.2.3.4.5', '256.0.0.1', '0.0.0.256', '1.0x', '08', '0x', 'a.5', '5.a', '[::1]', '[1:2::3]', '[::FFFF:1.2.3.4]', '[1:2:3:4:5:6:7:8]', '[0:0:0:1::]', '[::1', '[1]', '[z::]', 'a b', 'a|b', 'a^b', 'a%b', 'a%2Fb',
    '', 'x:y', '!', '~', "it's", 'a,b', '*.test', '(x)',
  ]
  const ports = ['', '', '', '', ':', ':80', ':443', ':21', ':8080', ':0', ':080', ':65535', ':65536', ':8a', ':99999999999', ':80:80', ': 80']
  const tails = ['', '', '/', '/p/a.th?q=1#f', '?q', '#f', '\\p', '/a@b', '?a:b', '/\t', ' ']
  const rows = HOSTS.map((s) => ({ s }))
  while (rows.length < 620 * times) rows.push({ s: r.pick(schemes) + r.pick(slashes) + r.pick(users) + r.pick(names) + r.pick(ports) + r.pick(tails) })
  for (const s of IDNA_HOSTS) rows.push({ s, idna: true })

  const seen = new Set()
  const out = []
  for (const { s, idna } of rows) {
    if (seen.has(s)) continue
    seen.add(s)
    const host = hostOf(s)
    let parsed = true
    try {
      new URL(s)
    } catch {
      parsed = false
    }
    // hostOf hands back its input where the address does not parse: say which, since a host can equal its input.
    if (parsed ? host !== new URL(s).host : host !== s) fail(`richtext.js#hostOf is no longer new URL(x).host, or x: ${JSON.stringify(s)}`)
    if (!idna && parsed && /[^\u0000-\u007f]|(^|\.)xn--/.test(host)) fail(`${JSON.stringify(s)} has a host IDNA made (${host}): move it to IDNA_HOSTS`)
    out.push(row({ s, host, parsed, idna }))
  }
  return {
    about:
      'richtext.js#hostOf(s): `host` is new URL(s).host, or s itself where `parsed` is false (the address is no URL). Rows marked `idna` have a host that is not ASCII or spells an xn-- label; the URL standard runs those through IDNA and RichText.hostOf does not, so they are listed and not compared (06 §2.15).',
    hosts: out,
  }
}

/* ---- the app's links ------------------------------------------------------------ */

const LINK_TEXT = [
  'Run', 'Autumn kilometres', 'Run · km & “x”', '1 chart', '5 km', '🏃 é ’', 'a b+c/d?e=f&g~h*i-j_k.l!m\'n(o)p', '100%', '%41', '0', 'false', ' ', 'x=y', '#1', '@alex.test', 'alex.test',
  'did:plc:preview7harness7fixturez', '/profile/did:plc:mira/to.atpota.tracker.challenge/c1', '/', '/friends/groups', 'at://did:plc:me/space/to.atpota.tracker.personal/self', '\u0000', 'e\u0301', '𝒳',
]
const REFS = [undefined, undefined, null, '', '@', '@@x', '@alex.test', 'alex.test', 'did:plc:alex', 'a b', '🏃', 'x&y=z', '%41', 'a@b', ' @x']

// appLink.js#appOrigin reads the page's origin; a pinned `window` is the
// page. With none it falls back to the build's VITE_APP_URL, which is unset here.
function atOrigin(origin, fn) {
  const had = Object.getOwnPropertyDescriptor(globalThis, 'window')
  if (origin) globalThis.window = { location: { origin } }
  try {
    return fn()
  } finally {
    if (had) Object.defineProperty(globalThis, 'window', had)
    else delete globalThis.window
  }
}

async function ogFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const { ogImageUrl, shareUrl } = await load('src/utils/og.js')
  const { appOrigin, buildAppLink } = await load('src/utils/appLink.js')
  if (appOrigin() !== '') fail('appLink.js#appOrigin answers something with no page and no VITE_APP_URL: the rows with no origin would be wrong')

  // What appOrigin makes of VITE_APP_URL where there is no page. The line is
  // read out of the file: import.meta.env cannot be set from here.
  const source = fs.readFileSync(path.join(ROOT, 'src/utils/appLink.js'), 'utf8')
  const line = /^ {2}return (\(env \|\| ''\)\.replace\(\/\\\/\+\$\/, ''\))$/m.exec(source)
  if (!line) fail('src/utils/appLink.js no longer strips the trailing slashes of VITE_APP_URL the way links.mjs reads it.')
  const fromEnv = new Function('env', `return ${line[1]}`)
  const origins = [null, '', 'https://app.test', 'https://app.test/', 'https://app.test///', 'https://app.test/x/', '/', '//', 'http://localhost:3000/', ' https://app.test/ ', 'https://app.test/\u0301'].map((env) => ({
    env,
    origin: fromEnv(env),
  }))

  const r = random(81 + seed)
  const ORIGINS = ['', '', 'https://app.test', 'http://localhost:3000']
  const KEYS = ['kind', 'title', 'subtitle', 'value', 'unit', 'handle', 'to']
  const value = () => (r.chance(0.12) ? null : r.chance(0.12) ? '' : r.pick(LINK_TEXT))
  const pairs = () => {
    const keys = [...new Set(Array.from({ length: r.int(0, 7) }, () => r.pick(KEYS)))]
    return keys.map((k) => [k, k === 'kind' && r.chance(0.8) ? r.pick(['log', 'goal', 'record', 'streak', 'challenge', 'referral', 'profile']) : value()])
  }

  const ogs = [
    // 06 §5.3's row, and check-sharing's.
    ['', [['kind', 'log'], ['title', 'B'], ['subtitle', '1 chart'], ['handle', null]]],
    ['', [['kind', 'log'], ['title', 'Evening check-in'], ['subtitle', 'Water · Stretch · Run'], ['handle', 'alexrivera.bsky.social']]],
    ['https://app.test', [['kind', 'challenge'], ['title', 'Autumn kilometres'], ['subtitle', 'Most km in October.'], ['handle', 'alex.test']]],
    ['', []],
    ['https://app.test', []],
  ]
  while (ogs.length < 110 * times) ogs.push([r.pick(ORIGINS), pairs()])
  const og = ogs.map(([origin, params]) => ({ origin, params, url: atOrigin(origin, () => ogImageUrl(Object.fromEntries(params))) }))

  const shares = [
    // 06 §5.3's rows, and check-social-models' and check-sharing's.
    ['', [['kind', 'challenge'], ['title', 'Autumn kilometres'], ['to', '/profile/did:plc:mira/to.atpota.tracker.challenge/c1']], '@alex.test'],
    ['https://app.test', [['title', 'x']], undefined],
    ['', [['kind', 'challenge'], ['title', 'Autumn kilometres'], ['subtitle', 'Most km in October.'], ['handle', 'alex.test'], ['to', '/profile/did:plc:mira/to.atpota.tracker.challenge/c1']], 'alex.test'],
    ['', [['kind', 'referral'], ['title', 'Join @alexrivera.bsky.social on [App name]'], ['subtitle', 'Check in once or twice a day. Track anything.'], ['handle', 'alexrivera.bsky.social'], ['to', '/']], 'alexrivera.bsky.social'],
    ['', [], undefined],
    ['', [], '@'],
    ['https://app.test', [['to', '/']], '@@x'],
  ]
  while (shares.length < 150 * times) shares.push([r.pick(ORIGINS), pairs(), r.pick(REFS)])
  const share = shares.map(([origin, params, ref]) => row({ origin, params, ref, url: atOrigin(origin, () => shareUrl(ref === undefined ? Object.fromEntries(params) : { ...Object.fromEntries(params), ref })) }))

  // buildAppLink. `params` may hold a `ref` of its own, which takes the place of the first.
  const PATHS = [undefined, undefined, '/', 'invite', '/invite', '', 'a/b', '//x', '?x', '#x', 'é', '/friends/groups', '/profile/did:plc:mira', ' /x', '/a b', '.evil.test/x', '@evil.test/x', ':8080']
  const APP_KEYS = ['c', 'e', 'group', 'tab', 'ref', 'a b', 'to']
  const apps = [
    // 06 §5.3's row.
    ['', '@alex', 'invite', [['c', 'at://x'], ['e', '']]],
    ['', undefined, undefined, undefined],
    ['https://app.test', 'alex.test', undefined, undefined],
    ['', '@', '/', []],
    ['', '@alex', '/', [['ref', 'other']]],
    ['', '@alex', '/', [['a', '1'], ['ref', ''], ['b', '2']]],
    ['', '@alex', '/', [['a', '1'], ['ref', null]]],
    ['', undefined, '/', [['a', '1'], ['ref', '@kept']]],
    ['https://app.test', undefined, '.evil.test/x', undefined],
    ['https://app.test', undefined, '@evil.test/x', undefined],
    ['https://app.test', undefined, ':8080', undefined],
  ]
  while (apps.length < 130 * times) {
    const keys = [...new Set(Array.from({ length: r.int(0, 4) }, () => r.pick(APP_KEYS)))]
    apps.push([r.pick(ORIGINS), r.pick(REFS), r.pick(PATHS), r.chance(0.15) ? undefined : keys.map((k) => [k, value()])])
  }
  const app = apps.map(([origin, ref, path_, params]) =>
    row({ origin, ref, path: path_, params, url: atOrigin(origin, () => buildAppLink(row({ ref, path: path_, params: params && Object.fromEntries(params) }))) }),
  )

  return {
    about:
      'og.js and appLink.js. origins: what appLink.js#appOrigin makes of VITE_APP_URL (`env`) where there is no page: its trailing slashes stripped. og: ogImageUrl(params), share: shareUrl({ ...params, ref }), app: buildAppLink({ ref, path, params }); `params` is the object\'s entries in order, a key left out where the JS was given undefined, and `origin` is the page\'s origin ("" for none).',
    origins,
    og,
    share,
    app,
  }
}

/* ---- where a /s link lands -------------------------------------------------------- */

// 06 §5.3's table, then the places a browser's reading of an address and a
// naive one part ways.
const TOS = [
  '/profile/did:plc:mira/to.atpota.tracker.challenge/c1', '/profile/did:plc:me?session=abc&did=did:plc:evil&signin=n&error=e&tab=1', '/profile/x?session=1&did=2', '/profile/x?ref=old',
  '/\\evil.test/x', '//evil.test/x', '///profile/x', '/x/..//evil.test', 'https://evil.test/', 'profile/x', '/friends#frag', '/a\\b', '/profile/x?tab=a\\b', '/profile/a b', '/profile/x/../y',
  '/profile/did:plc:mira/to.atpota.tracker.number/run/history',
  // Another site, in every spelling.
  '//', '/\\', '\\\\evil.test', '\\/evil.test', '/\t/evil.test', '/\n/evil.test', '/\r\\evil.test', '//\tevil.test/x', '/\t\n\r/evil.test', '////evil.test', '/\\/evil.test', '/\\\\evil.test',
  '/\\/\\evil.test', '//evil.test', '//evil.test?x=1', '//evil.test#f', '//evil.test/profile/x?tab=1', '//app.test:443@evil.test/x', '//evil.test\\@app.test/x', '///?#',
  '//evil.test\\x', '//user@evil.test/x', '//app.test@evil.test/x', '//evil.test:443/x', '//EVIL.test/', '//evil.test./', '/.//evil.test', '/..//evil.test', '/%2e%2e//evil.test', '/x/%2E%2E//evil.test/y',
  '/./\\evil.test', '/a/../..//evil.test', '//a b/', '//[::1', '//[::1]/x', '//:80/x', '//@/x', '//evil.test:99999/', '//evil.test:8a/', '//%65vil.test/x', '//a%2Fb/x', '//%9b/x', '//app.test%FF/x',
  // This site, named.
  '//app.test/x', '//app.test', '//app.test?x=1', '//app.test#f', '//app.test\\x', '//APP.TEST:443/x?a=1', '//user@app.test/x', '//u:p@app.test:443/x', '//app.test:8080/x', '//app.test:80/x', '//app.test:/x',
  '//app.test./x', '//%61pp.test/x', '//app.test/..//evil.test', '//app.test//evil.test', '//localhost:3000/x', '//127.0.0.1:3000/x', '//0x7f.1:3000/x', '//127.1:3000/x',
  // Dot segments.
  '/..', '/.', '/a/..', '/a/../', '/a/.', '/a/./', '/a/./b/.', '/a/b/../../c', '/%2e%2e/x', '/a/%2E./b', '/a/.%2e', '/a/%2e/b', '/a/%2E', '/a/..b', '/a/.../b', '/a/..%2f', '/a/%2e%2e%2e', '/../../x', '/a//..', '/a//../b',
  '/x/..\\..\\y', '/a\\..\\b', '/.\\x',
  // What a path keeps and what it escapes.
  '/', '/x ', '/x \n', '/x\u0000', '/a\u0000b', '/\u007f', '/é', '/😀', '/e\u0301', '/%41', '/%zz', '/%', '/a%2Fb', '/a%20b', '/a+b', '/a"b', '/a<b>', '/a`b', '/a{b}', '/a^b', '/a|b', "/a'b", '/a;b,c', '/a:b@c', '/a=b&c',
  '/a!$()*', '/a~b', '/a[b]', '/\u00a0x', '/x\u2028y', '/a\tb', '/a\nb', '//x', '/x//y', '/x/', '/x//', '/x///y//',
  // The query.
  '/x?', '/x??a=1', '/x?=', '/x?&&', '/x?a', '/x?a=', '/x?=a', '/x?a=b=c', '/x?a=1&a=2', '/x?session', '/x?session=', '/x?Session=1&DID=2&SIGNIN=3&Error=4', '/x?a=1&session=s&b=2&did=d&c=3&signin=n&d=4&error=e',
  '/x?session=1&session=2', '/x?%73ession=1', '/x?ses%73ion=1&d%69d=2', '/x?%73ession=1&d%69d=2&sign%69n=3&%65rror=4', '/x?Session=1&DID=2', '/x?tab=a\\b', '/x', '/x?session%20=1', '/x? session=1', '/x?ref=a&b=1&ref=c', '/x?ref', '/x?ref=&a=1', '/x?REF=old', '/x?%72ef=old', '/x?é=ü', '/x?a=%C3é',
  '/x?a=%C3', '/x?a=%FF%FE', '/x?a=%', '/x?a=%4', '/x?a=1%', '/x?q=a+b%20c', '/x?q=%2B', "/x?a='q'", '/x?a="q"<>', '/x?a=`{}|^', '/x?a=\\b', '/x?a=/b/?c', '/x?a=1#b=2', '/x?#', '/x#?a=1', '/x?a=\u0000', '/x?a=\tb',
  '/x?a= b ', '/x?to=/y', '/x?a=😀', '/x?a=e\u0301', '/x?a=1&', '/x?&a=1', '/?session=1', '?session=1', '/x?a=%EF%BB%BF', '/x?a;b=c',
  // Not a path on this site at all.
  '', ' /x', 'x', 'evil.test', '.', '..', './x', '../x', '?x=1', '#x', 'http:/x', 'javascript:alert(1)', 'data:text/html,x', 'to.atpota.tracker://oauth/callback', 'at://did:plc:me/x/y', '\u0000/x', '\\x', '\t/x',
]

// A whole query written by hand: repeats, escapes, and `to` or `ref` left out or empty.
const SHARE_QUERIES = [
  '', 'kind=challenge&title=Autumn+kilometres', 'to', 'to=', 'to=&ref=', 'ref=alex.test', 'ref=%40alex.test', 'ref=@', 'ref=@@x', 'ref=+@x', 'ref=a+b', 'ref=a%20b', 'ref=%F0%9F%8F%83', 'ref=a%26b%3Dc',
  'to=/x&to=/y', 'to=/y&ref=a&ref=b&to=/x', 'ref=&ref=b&to=/x', 'to=&to=/x', 'TO=/x&Ref=a', 'to=%2Fx%3Fa%3D1%26session%3Ds', 'to=/x?a=1&session=s', 'to=/x&session=s&did=d', 'to=%2F%5Cevil.test%2Fx',
  'to=%2F%2Fevil.test', 'to=/a+b', 'to=%2Fa%2Bb', 'to=/a%20b', 'to=/a%2520b', 'to=/x%', 'to=/x%zz', 'to=/%C3%A9', 'to=/%C3', 'to=/x%3Fq%3D%252B', 'to=/x?q=%2B', 'to=/x%23f&ref=a', '&&to=/x&&ref=a&&', 'to=/x;ref=a', '%74o=/x&r%65f=a', 'to=/profile/did:plc:mira&ref=did:plc:alex', 'kind=log&title=Run&hue=200&subtitle=s&to=/trackers&ref=@alex.test',
  'to=/x?ref=old&ref=new', 'to=/x%3Fref%3Dold', 'to=/x%3Fref%3Dold&ref=', 'to=/x%3Fref%3Dold&ref=@', 'to=/x&ref=@alex.test', 'to=/x&ref=@@x', 'session=abc&did=did:plc:evil&to=/&signin=n&error=e',
  'session=abc&did=did:plc:evil&to=/x&signin=n&error=e',
]

// A `to` whose host only IDNA maps onto the site's: this site to api/share.js,
// another site to AppLinks.shareDestination, which runs no IDNA and lands on
// Home (06 §2.21). Listed with both answers, not compared.
const IDNA_TOS = [
  '//\\a\ufeffpp.test/[', '//ａｐｐ.ｔｅｓｔ/x', '//ａpp.test/profile/x?tab=1&session=s', '//APP。test/x', '//a\u00adpp.test/x', '//app\u200b.test/x#f', '/\\ＡＰＰ.test\\x', '//u@ａpp.test:443/x',
]
// The same on a site whose name is not ASCII, which a browser's origin spells
// with "xn--": a `to` that writes the name out is this site only through IDNA.
const IDN_ORIGIN = 'https://xn--bcher-kva.de'
const IDN_TOS = ['//bücher.de/x', '//BÜCHER.de/x?a=1', '//bu\u0308cher.de/x', '/\\bücher.de:443/profile/x']

async function shareFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const { default: handler } = await load('api/share.js')

  // The address the page sends a person to, or null where the handler threw.
  const destination = async (origin, q) => {
    // The query is handed over as it is written, so nothing in it may be the address's own to cut or strip.
    if (/[#\t\n\r]|[\u0000-\u0020]$/.test(q)) fail(`${JSON.stringify(q)} would not reach api/share.js whole: escape its "#", tabs, line breaks and last space`)
    let html
    try {
      html = await handler(new Request(`${origin}/s${q === '' ? '' : `?${q}`}`)).text()
    } catch (err) {
      if (!(err instanceof TypeError)) throw err
      return null
    }
    const script = /<script>location\.replace\((.*)\)<\/script>/s.exec(html)
    if (!script) fail('api/share.js no longer sends a person on with location.replace(…): links.mjs reads the address there')
    const dest = JSON.parse(script[1])
    // The address is a path on the page's own site, whatever the link said.
    if (!/^\/(?![/\\])/.test(dest)) fail(`api/share.js sent ${JSON.stringify(q)} to ${JSON.stringify(dest)}, which is not a path on its own site`)
    const landed = new URL(dest, origin)
    if (landed.origin !== origin) fail(`api/share.js sent ${JSON.stringify(q)} off its own site: ${dest}`)
    if (['session', 'did', 'signin', 'error'].some((k) => landed.searchParams.has(k))) fail(`api/share.js kept a sign-in's own parameter: ${dest}`)
    return dest
  }
  // A query with every `to` taken out: where the same link lands when it names no place.
  const withoutTo = (q) => new URLSearchParams([...new URLSearchParams(q)].filter(([k]) => k !== 'to')).toString()

  const rowsFor = async (origin, queries, idna = []) => {
    const seen = new Set()
    const out = []
    for (const q of queries) {
      if (seen.has(q)) continue
      seen.add(q)
      const dest = await destination(origin, q)
      if (dest !== null) out.push({ q, dest })
      else {
        const home = await destination(origin, withoutTo(q))
        if (home === null) fail(`api/share.js threw for ${JSON.stringify(q)} with its "to" taken out`)
        out.push({ q, throws: true, home })
      }
    }
    for (const q of idna) {
      const to = new URLSearchParams(q).get('to')
      // The name as the link writes it: not ASCII, so only IDNA makes it this site's.
      if (!/^[/\\]{2,}[^/\\?#]*[^\u0000-\u007f]/.test(to)) fail(`${JSON.stringify(to)} names no host outside ASCII: it is no IDNA row`)
      const dest = await destination(origin, q)
      const home = await destination(origin, withoutTo(q))
      if (dest === null || home === null) fail(`api/share.js threw for the IDNA row ${JSON.stringify(q)}`)
      if (dest === home) fail(`${JSON.stringify(q)} lands where it would with no "to": api/share.js no longer reads its host as this site's, so it shows no difference`)
      out.push({ q, dest, idna: true, home })
    }
    return out
  }

  const r = random(91 + seed)
  const form = (pairs) => new URLSearchParams(pairs).toString()
  const withRef = (to, ref) => form(ref === undefined ? [['to', to]] : [['to', to], ['ref', ref]])
  const refs = [undefined, undefined, 'alex.test', '@alex.test', '@', '', '@@x', 'did:plc:alex', 'a b', 'é', 'x&y=z']

  // The table of 06 §5.3 as it stands there, then every awkward `to` with
  // and without a referrer, the hand-written queries, and draws.
  const main = [
    withRef('/profile/did:plc:mira/to.atpota.tracker.challenge/c1', 'alex.test'),
    '',
    withRef('/profile/did:plc:me?session=abc&did=did:plc:evil&signin=n&error=e&tab=1', '@alex.test'),
    withRef('/profile/x?session=1&did=2'),
    withRef('/profile/x?ref=old', 'new'),
    withRef('/\\evil.test/x'),
    withRef('//evil.test/x'),
    withRef('///profile/x', '@alex.test'),
    withRef('/x/..//evil.test'),
    withRef('https://evil.test/'),
    withRef('profile/x'),
    withRef('/friends#frag'),
    withRef('/a\\b', '@alex.test'),
    withRef('/profile/x?tab=a\\b'),
    withRef('/profile/a b'),
    withRef('/profile/x/../y'),
    withRef('/profile/did:plc:mira/to.atpota.tracker.number/run/history', '@alex.test'),
  ]
  for (const to of TOS) main.push(withRef(to), withRef(to, '@r'))
  main.push(...SHARE_QUERIES)

  const leads = ['/', '/', '/', '/', '/', '//', '/\\', '///', '/\t/', '/./', '/../', '/x/..//', '/%2e%2e/', '/.%2E/', '/a/../', '']
  const sites = ['evil.test', 'app.test', 'APP.test', 'app.test:443', 'app.test:8443', 'user@app.test', 'u:p@evil.test', 'app.test.', 'app.test@evil.test', 'evil.test\\@app.test', 'profile', '[::1]', 'a b', '']
  const segments = [
    'profile', 'did:plc:mira', 'to.atpota.tracker.number', 'run', 'history', 'edit', 'friends', 'a b', 'é', '😀', '%41', '%zz', '%', '.', '..', '%2e', '.%2E', '%2E%2e', 'a.b', '..a', 'x;y', "it's", '"q"', '<b>', '`', '{x}', '^', '|',
    '~', '!', "$&'()*+,;=:@", '\u007f', '\u0001', '\u00a0', '+', '',
  ]
  const queries = [
    '', '', '', '?', '?tab=1', '?session=abc&did=did:plc:evil&signin=n&error=e&tab=1', '?session=1&did=2', '?ref=old', '?ref=old&ref=older&x=1', '?Session=1&DID=2', '?a=1&session&b=2', '?tab=a\\b', '?q=a+b%20c', '?q=é&😀=1',
    '?a=%C3é', '?=x', '?&&a=1&&', '?a=b=c', '??x', '?a=1%', "?a='q'", '?a="q"<>', '?to=/x', '?error', '?a=/b/../c',
  ]
  const fragments = ['', '', '', '', '#frag', '#', '#?x=1', '#/x']
  const drawn = () => {
    const lead = r.pick(leads)
    const site = /^\/[/\\\t]/.test(lead) ? r.pick(sites) : ''
    const parts = Array.from({ length: r.int(0, 4) }, () => r.pick(segments))
    const tail = parts.map((p) => r.pick(['/', '/', '/', '/', '\\', '//']) + p).join('')
    return lead + site + (site && tail ? tail : tail.slice(1)) + r.pick(queries) + r.pick(fragments)
  }
  while (main.length < 620 * times) main.push(withRef(drawn(), r.pick(refs)))

  // Two more sites: one with a port, one named by its address.
  const local = SHARE_QUERIES.slice(0, 12).concat(
    ['/x', '//localhost:3000/x', '//localhost/x', '//localhost:80/x', '//LOCALHOST:3000/x?session=1', '//localhost:03000/x', '//app.test/x', '//localhost:3000', '/\\localhost:3000\\x', '//u@localhost:3000/x#f'].flatMap((to) => [
      withRef(to),
      withRef(to, '@r'),
    ]),
  )
  const numbered = ['/x', '//127.0.0.1:3000/x', '//127.1:3000/x', '//0x7f.1:3000/x', '//2130706433:3000/x', '//0177.0.0.1:3000/x', '//127.0.0.1/x', '//127.0.0.2:3000/x', '//127.0.0.1.:3000/x', '//[::1]:3000/x', '//127.0.0.1:3000'].flatMap(
    (to) => [withRef(to), withRef(to, '@r')],
  )

  const both = (tos) => tos.flatMap((to) => [withRef(to), withRef(to, '@alex.test')])
  const named = ['/x', '//xn--bcher-kva.de/x', '//XN--BCHER-KVA.de:443/x?session=1', '//xn--bcher-kva.de', '//evil.test/x', '//xn--bcher-kva.de.evil.test/x', '//bcher-kva.de/x', '//xn--bcher.de/x']

  return {
    about:
      'api/share.js: where a person who opens `<origin>/s?<q>` is sent, read out of the page\'s location.replace(…). `dest` is that address. Where `throws` is true the handler threw (the link\'s `to` is no address a browser can read) and `home` is where the same query lands with every `to` taken out, which is what AppLinks.shareDestination answers (06 §2.21: land on / when the parse fails). Rows marked `idna` have a `to` whose host is not ASCII and is this site\'s only once IDNA has mapped it: api/share.js keeps its path (`dest`), and AppLinks.shareDestination, which runs no IDNA, reads another site and answers `home` (06 §2.21); they are listed with both answers and not compared with `dest`.',
    sites: [
      { origin: 'https://app.test', rows: await rowsFor('https://app.test', main, both(IDNA_TOS)) },
      { origin: 'http://localhost:3000', rows: await rowsFor('http://localhost:3000', local) },
      { origin: 'http://127.0.0.1:3000', rows: await rowsFor('http://127.0.0.1:3000', numbered) },
      { origin: IDN_ORIGIN, rows: await rowsFor(IDN_ORIGIN, both(named), both(IDN_TOS)) },
    ],
  }
}

/* ---- permalinks -------------------------------------------------------------------- */

async function permalinksFixture(load, fail, more = ONCE) {
  const { times, seed } = more
  const { PROFILE_TABS, splitAtUri, recordUri, recordPathForUri, parseRecordRoute, isFlowPath, composerForCollection } = await load('src/utils/permalinks.js')
  const { TRACKER_COLLECTIONS: C } = await load('src/services/trackerService.js')
  const tabs = [...PROFILE_TABS]
  const r = random(101 + seed)

  const ME = 'did:plc:me'
  const spaceRecord = `at://did:plc:auth/space/${NS}.space.group/3kx/did:plc:me/${NS}.time/3ky`
  const dids = [ME, 'did:plc:test', 'did:plc:auth', 'did:web:example.com', 'alice.bsky.social', 'é', 'a b', '']
  const nsids = [C.number, C.time, C.list, C.dataset, C.game, C.project, C.challenge, C.entry, C.checkin, 'n', 'com.example.x', 'space', '']
  const rkeys = ['run', '3ky', 'self', 'evening-2026-10-18-1', 'a%2Fb', 'é', 'e\u0301', '']

  // splitAtUri and recordPathForUri: check-tracker-models' rows, then whole and broken URIs.
  const uris = [
    `at://did:plc:test/${C.number}/run`, `at://did:plc:abc/${C.challenge}/3k2a`, spaceRecord, `at://did:plc:auth/space/${NS}.space.personal/self/did:plc:me/${NS}.number/abc`, 'not-a-uri', '', null,
    'at://did:plc:x/only-two', `at://did:plc:me/space/${NS}.personal/self`, `at://did:plc:me/space/${NS}.group/3kgrp/did:plc:you`, `at://did:plc:me/space/${NS}.group/3kgrp/did:plc:you/${C.number}`,
    'at://did:plc:me/space', 'at://did:plc:me/space/a', 'at://did:plc:me/space//b/c/d/e', 'at://did:plc:me/space/a/b/c/d/e/f/g', 'at://a/b/c/d', 'at://a/b/', 'at://a//c', 'at:///b/c', 'at://a/b/c/', 'at:/a/b/c',
    'AT://a/b/c', ' at://a/b/c', 'at://a/b/c ', 'at://a/b/c\n', 'at://a\n/b/c', 'at://a/b/c?x', 'at://a/b/c#x', 'at://é/b/c', 'at://a/\u0301b/c', 'https://a/b/c', 'at://a/Space/b/c', 'at://a/spaces/b',
  ]
  while (uris.length < 220 * times) {
    const kind = r.int(0, 5)
    if (kind <= 1) uris.push(`at://${r.pick(dids)}/${r.pick(nsids)}/${r.pick(rkeys)}`)
    else if (kind <= 3) uris.push(`at://${r.pick(dids)}/space/${r.pick([`${NS}.personal`, `${NS}.group`, 't', ''])}/${r.pick(['self', '3kx', ''])}/${r.pick(dids)}/${r.pick(nsids)}/${r.pick(rkeys)}`)
    else if (kind === 4) uris.push(`at://${r.pick(dids)}/space/${r.pick([`${NS}.personal`, 't'])}/${r.pick(['self', '3kx'])}${r.pick(['', '/', `/${ME}`, `/${ME}/${C.number}`, `/${ME}/${C.number}/`])}`)
    else uris.push(`at://${r.pick(dids)}/${r.pick(nsids)}/${r.pick(rkeys)}${r.pick(['/', '/x', '//', ''])}`)
  }
  const suffixes = [undefined, undefined, undefined, 'history', 'log', 'edit', 'edit/goal', '', null]
  const split = uris.map((uri) => ({ uri, r: splitAtUri(uri) }))
  const paths = [
    { uri: `at://did:plc:test/${C.number}/run` }, { uri: spaceRecord }, { uri: `at://did:plc:test/${C.number}/run`, suffix: 'edit/goal' }, { uri: `at://did:plc:test/${C.number}/run`, suffix: '' },
    { uri: `at://did:plc:me/space/${NS}.personal/self` }, { uri: null }, { uri: '', suffix: 'history' },
  ]
  for (const uri of uris) paths.push(row({ uri, suffix: r.pick(suffixes) }))
  const recordPath = paths.map((p) => ({ ...p, r: 'suffix' in p ? recordPathForUri(p.uri, p.suffix) : recordPathForUri(p.uri) }))

  // recordUri, public and in a space, with parts left empty.
  const spaces = [
    undefined, undefined, null, { authority: 'did:plc:auth', type: `${NS}.space.group`, skey: '3kx' }, { authority: 'did:b', type: 't', skey: 'k' }, { authority: '', type: 't', skey: 'k' }, { authority: 'did:b', type: '', skey: 'k' },
    { authority: 'did:b', type: 't', skey: '' }, { authority: ME, type: `${NS}.personal`, skey: 'self' },
  ]
  const made = [
    ['did:plc:me', C.time, '3ky', { authority: 'did:plc:auth', type: `${NS}.space.group`, skey: '3kx' }], ['did:a', 'n', 'r'], ['did:a', 'n', 'r', { authority: 'did:b', type: 't', skey: 'k' }], ['', '', ''],
    ['', 'n', 'r', { authority: 'did:b', type: 't', skey: 'k' }], ['did:a', '', 'r', { authority: 'did:b', type: 't', skey: 'k' }], ['did:a', 'n', '', { authority: 'did:b', type: 't', skey: 'k' }],
  ]
  while (made.length < 90 * times) {
    const space = r.pick(spaces)
    made.push(space === undefined ? [r.pick(dids), r.pick(nsids), r.pick(rkeys)] : [r.pick(dids), r.pick(nsids), r.pick(rkeys), space])
  }
  const uri = made.map(([actor, nsid, rkey, space]) => {
    const result = space === undefined ? recordUri(actor, nsid, rkey) : recordUri(actor, nsid, rkey, space)
    // What recordUri makes, splitAtUri reads back.
    if (result !== null && actor && nsid && rkey && ![actor, nsid, rkey].some((p) => p.includes('/')) && nsid !== 'space') {
      const back = splitAtUri(result)
      if (!back || back.did !== actor || back.collection !== nsid || back.rkey !== rkey) fail(`splitAtUri does not read back recordUri(${JSON.stringify([actor, nsid, rkey, space])})`)
    }
    return row({ actor, nsid, rkey, space, r: result })
  })

  // parseRecordRoute: check-tracker-models', check-shell's and check-friends' rows, then 06 §5.18's, then draws.
  const routes = [
    '/profile/did:plc:me', '/profile/alice.bsky.social/activity', '/profile/did:plc:me/nsid', `/profile/did:plc:me/${C.number}/run`, `/profile/did:plc:me/${C.number}/run/history`, `/profile/did:plc:me/${C.list}/x/log`,
    `/profile/did:plc:me/${C.number}/run/edit/goal`, `/space/did:plc:auth/t/3kx/did:plc:me/${C.time}/3ky/edit/categories`, '/space/a%3Ab/t/k/d/n/r/log', `/space/did:plc:auth/t/3kx/did:plc:me/${C.time}`, '/profile/edit',
    '/trackers', '', null,
    '/profile/a%40b/trackers', '/profile/did:plc:me/followers/', '//profile//did:plc:me//', `/profile/did:plc:me/${C.number}/run/weird`, `/profile/did:plc:me/${C.number}/run/edit`, '/space/a/t/k/d/n/r/history',
    '/space/a/t/k/d/n/r/edit', '/profile', '/profile/did:x/Trackers', '/profile/Edit', '/profile/EDIT/', '/profile/%45dit', '/profile/%65dit', '/profile/edit/followers', '/profile/%E0%A4%A',
    `/profile/%E0%A4%A/${C.number}/r1`, `/profile/%E0%A4%A/${C.number}/r1/edit`, `/space/%E0%A4%A/${NS}.personal/self/did:plc:me/${C.number}/r2`, `/space/did:plc:me/${NS}.personal/self/did:plc:me/${C.number}/r2/%E0%A4%A`,
    `/profile/did:plc:me/${C.number}/r%E0%A4%A`,
    ...tabs.map((t) => `/profile/did:plc:mira/${t}`),
    // Past the ends, and the words in another case or escaped.
    '/', '//', 'profile/did:plc:me', 'profile', '/Profile/did:plc:me', '/PROFILE/x', '/%70rofile/x', '/space', '/space/a/t/k/d/n', '/Space/a/t/k/d/n/r', '/%73pace/a/t/k/d/n/r', '/space/a/t/k/d/n/r/edit/goal/more',
    '/space/a/t/k/d/n/r/history/more', '/space/a/t/k/d/n/r/Edit', '/space/a/t/k/d/n/r/%65dit', '/space/a/t/k/d/n/r/%65dit/%67oal', '/space/a//t/k/d/n/r', '/space/%20/t/k/d/n/r', '/space/a/t/k/d/n/r/%00',
    `/profile/did:plc:me/${C.number}/run/Edit`, `/profile/did:plc:me/${C.number}/run/%65dit`, `/profile/did:plc:me/${C.number}/run/edit/goal/more`, `/profile/did:plc:me/${C.number}/run/history/more`,
    '/profile/did:plc:me/trackers/x', '/profile/did:plc:me/%74rackers', '/profile/did:plc:me/check-ins', '/profile/did:plc:me/trackers\u0301', '/profile/ed\u0130t', '/profile/ed\u0131t', '/profile/edit\u0301',
    '/profile/edit%20', '/profile/%20edit', '/profile/e%64it', '/profile/EdIt/x/y', '/profile/edit/x/y/edit', '/profile/%', '/profile/%zz/x/y', '/profile/a%2Fb', '/profile/a%2Fb/c%2Fd/e%2Ff', '/profile/é', '/profile/%C3%A9',
    '/profile/a+b', '/profile/a b', '/profile/./..', '/profile/did:plc:me?tab=1', '/profile/did:plc:me#x', '/profile/did:plc:me/\u212a', '/profile/\u212a', '\\profile\\x', '/profile\\x',
  ]
  const actors = [ME, 'did:plc:mira', 'alice.bsky.social', 'a%40b', 'did%3Aplc%3Ame', 'edit', 'Edit', 'EDIT', '%45dit', '%65DIT', 'ed\u0130t', 'edit%20', '%E0%A4%A', '%', '%zz', 'é', '%C3%A9', '😀', 'a+b', '.', 'profile', 'space']
  const thirds = [...tabs, 'Trackers', 'x', 'nsid', '%74rackers', C.number, C.time, C.list, C.challenge, 'n', '%6E', 'é', 'edit']
  const keys = ['run', '3ky', 'self', 'r%E0%A4%A', 'a%2Fb', 'é', 'edit', 'x', '%']
  const fourths = ['history', 'log', 'edit', 'Edit', 'weird', '%65dit', '%E0%A4%A', 'é', 'edit']
  const fifths = ['goal', 'categories', 'details', '%67oal', '%E0%A4%A', 'more']
  const join = (parts) => {
    const sep = () => r.pick(['/', '/', '/', '/', '/', '/', '//'])
    return r.pick(['/', '/', '/', '', '//']) + parts.map((p, i) => (i ? sep() : '') + p).join('') + r.pick(['', '', '', '/', '//'])
  }
  const drawnRoute = () => {
    if (r.chance(0.35)) {
      const count = r.int(1, 10)
      const all = ['space', r.pick(['did:plc:auth', 'a%3Ab', '%E0%A4%A', 'é']), r.pick(['t', `${NS}.group`, '%74']), r.pick(['3kx', 'self', '%']), r.pick(actors), r.pick(thirds), r.pick(keys), r.pick(fourths), r.pick(fifths), 'more']
      return join(all.slice(0, count))
    }
    const count = r.int(1, 7)
    const all = [r.chance(0.92) ? 'profile' : r.pick(['Profile', 'trackers', 'space']), r.pick(actors), r.pick(thirds), r.pick(keys), r.pick(fourths), r.pick(fifths), 'more']
    return join(all.slice(0, count))
  }
  while (routes.length < 560 * times) routes.push(drawnRoute())
  const route = [...new Set(routes)].map((p) => ({ p, r: parseRecordRoute(p) }))

  // isFlowPath: check-tracker-models' and check-shell's rows, 06 §5.18's, then the routes above.
  const flows = [
    ['/check-in/evening'], ['/check-in/evening/'], ['/check-in/evening/done'], ['/check-in/evening/other'], ['/check-in'], ['/check-ins'], ['/check-ins/morning'], ['/check-ins/new'], ['/trackers/new'], ['/trackers/new/'],
    ['/trackers/new/goal'], ['/trackers/new/2'], ['/trackers'], ['/trackers/board'], ['/'], ['/friends'], ['/profile/edit'], ['/profile'], [`/profile/did:plc:me/${C.number}/run/edit`],
    [`/profile/did:plc:me/${C.number}/run/edit/goal`], [`/space/did:plc:auth/t/3kx/did:plc:me/${C.time}/3ky/edit`], [`/profile/did:plc:me/${C.number}/run`], [`/profile/did:plc:me/${C.list}/x/log`], ['/quick-log'],
    ['/compose'], ['/settings'], [null], ['/', { firstRun: true }], ['/friends', { firstRun: true }], ['/', { busy: true }], ['/friends/groups', { busy: true }], ['/friends/groups'], ['/friends/groups/new'],
    ['/friends/groups/new-group'], ['/profile/edit/'], ['//profile/edit'], ['/profile/Edit'], ['/profile/EDIT/'], ['/profile/%45dit'], ['/profile/%65DIT'], ['/profile/%65dit'], ['/profile/edit/followers'],
    ['/profile/did:plc:me/edit'], ['/profile/%E0%A4%A'], [`/profile/%E0%A4%A/${C.number}/r1/edit`],
    // Past the ends of each rule.
    [''], ['trackers/new'], ['/trackers/newer'], ['/trackers/new/a/b/c'], ['/Trackers/new'], ['/trackers/New'], ['/x/trackers/new'], ['/check-in/'], ['/check-in//done'], ['/check-in/done'], ['/check-in/a/done/'],
    ['/check-in/a/Done'], ['/check-in/a/done/x'], ['/check-in/a\nb'], ['/check-in/a/done\n'], ['/Check-in/a'], ['/check-ins/'], ['/check-ins/a/b'], ['/check-ins/a\n'], ['/check-ins//a'], ['/friends/groups/new/'],
    ['/friends/groups/new/x'], ['/friends/groups/New'], ['/friends/groups/new-groups'], ['/profile/ed\u0130t'], ['/profile/edit%20'], ['/profile/%'], ['/profile//edit'], ['/profile/edit//'], ['profile/edit'],
    ['/space/a/t/k/d/n/r/edit/goal'], ['/space/a/t/k/d/n/r/Edit'], ['/space/a/t/k/d/n/r/%65dit'], [`/profile/did:plc:me/${C.number}/run/%65dit`], [`/profile/edit/${C.number}/run/edit`], ['/', {}],
    ['/trackers', { firstRun: false, busy: false }], ['/trackers', { firstRun: true, busy: true }],
  ]
  for (const p of routes.slice(90)) flows.push(r.chance(0.04) ? [p, r.pick([{ firstRun: true }, { busy: true }])] : [p])
  const flowSeen = new Set()
  const flow = []
  for (const [p, opts] of flows) {
    const key = JSON.stringify([p, opts])
    if (flowSeen.has(key)) continue
    flowSeen.add(key)
    flow.push(row({ p, firstRun: opts?.firstRun, busy: opts?.busy, r: opts === undefined ? isFlowPath(p) : isFlowPath(p, opts) }))
  }

  const composerNsids = [C.dataset, C.time, C.game, C.list, C.number, C.project, 'x', ...Object.values(C), '', null, `${NS}.Dataset`, `${NS}.dataset `, `${NS}.list\u0301`, 'dataset', `${NS}.`, `x.${NS}.list`]
  const composer = [...new Set(composerNsids)].map((nsid) => ({ nsid, r: composerForCollection(nsid) }))

  return {
    about:
      'permalinks.js. tabs: PROFILE_TABS, in its own order. split: splitAtUri(uri). recordPath: recordPathForUri(uri, suffix). uri: recordUri(actor, nsid, rkey, space). route: parseRecordRoute(p). flow: isFlowPath(p, { firstRun, busy }). composer: composerForCollection(nsid). An argument the JS was not given is a key left out; null is null.',
    tabs,
    split,
    recordPath,
    uri,
    route,
    flow,
    composer,
  }
}

/* ---- registration -------------------------------------------------------------------- */

const FIXTURES = {
  'js-richtext-posts': (load, fail, more) => postsFixture(load, fail, more),
  'js-richtext-host': async (load, fail, more) => hostFixture((await load('src/utils/richtext.js')).hostOf, fail, more),
  'js-links-og': (load, fail, more) => ogFixture(load, fail, more),
  'js-links-share': (load, fail, more) => shareFixture(load, fail, more),
  'js-links-permalinks': (load, fail, more) => permalinksFixture(load, fail, more),
}

export default function register({ fixture, load, fail, LONDON }) {
  for (const [name, build] of Object.entries(FIXTURES)) fixture(name, () => build(load, fail), { zone: LONDON, depth: name === 'js-links-share' ? 3 : 2 })
}

/**
 * A larger comparison than the committed one: the same lists, with `times`
 * as many draws from seeds moved on by `seed`. Nothing here writes a file.
 * A script outside the repo imports this, writes each answer as
 * `<name>.json` into a scratch folder, and runs the three Swift suites with
 * TRACKERKIT_LINKS_FIXTURES naming that folder (JSLinksFixture.swift):
 *
 *   for (const name of names) fs.writeFileSync(`${dir}/${name}.json`, JSON.stringify(await build(name, { load, fail, times: 20, seed: 1000 })))
 *
 * Run it with TZ=Europe/London, as the tool runs this module. `load` is
 * import() of a path from the repo root and `fail` throws.
 */
export const names = Object.keys(FIXTURES)
export function build(name, { load, fail, times = 1, seed = 0 }) {
  return FIXTURES[name](load, fail, { times, seed })
}
