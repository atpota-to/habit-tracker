#!/usr/bin/env node
// Checks what a deploy costs the people who already have the app. They fetch
// every file whose precache entry changed, behind the boot screen
// (utils/updateGate.js), so a build must not change a file it has no reason to.
//
//   vite.config.js    builds into a temp folder, never into dist/: the same
//                     code with another commit and time is the same files but
//                     index.html (and sw.js, which lists them); an edit to
//                     one screen, one that takes something new from the
//                     entry, changes that screen's file and the entry and no
//                     other; and every file the service worker takes as fixed
//                     has its hash in its name, so a change always reaches
//                     the people who have the app; no file has its name and
//                     other bytes in another build, the page's stylesheet
//                     changed or a screen; and the entry, whose name
//                     is the same in every build, is listed with its hash
//                     And the line it writes into index.html: the files of
//                     the screen a visitor arrives at, the landing's at / with
//                     nobody signed in, a public page's where the script above
//                     it names one, and nowhere else
//   keep-files.mjs    the files of earlier builds a deployment carries: the
//                     ones the last builds had and this one hasn't, for two
//                     days and as far as there is room, as they were; its own
//                     never touched, no device told of them; and whatever is
//                     wrong with the folder Vercel hands on, a whole build
//   sw.js             the worker that build wrote, run over a pretend browser:
//                     an update asks for its files six at a time and keeps
//                     what a first install, one at a time, would have; any
//                     answer that isn't this build's file fails the whole
//                     install, and the next one asks only for the rest;
//                     what it answers, and what it leaves to the network;
//                     and the pictures it keeps: which, for how long, how
//                     many, and how they go
//   chunkFiles.js     the words the build's loader of a lazy chunk fails with
//                     when a stylesheet doesn't come, and its event, are the
//                     ones utils/chunkFiles.js reads; and the entry names the
//                     stylesheet its page links, which it puts in a page that
//                     came from another build
//   versionService.js getVersionInfo reads the commit and the time out of the
//                     page that build wrote
//   skip-build.sh     through vercel.json's ignoreCommand as Vercel runs it,
//                     in a throwaway repository: what skips a deployment,
//                     what never does, and every doubt building. And that the
//                     folders it leaves out are folders nothing in the web app
//                     or its functions is read from
//
//   node scripts/check-build.mjs
import { execFileSync, spawnSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { cpSync, existsSync, mkdirSync, mkdtempSync, readFileSync, readdirSync, rmSync, writeFileSync } from 'node:fs'
import os from 'node:os'
import path from 'node:path'
import { fileURLToPath, pathToFileURL } from 'node:url'
import vm from 'node:vm'

const ROOT = path.resolve(path.dirname(fileURLToPath(import.meta.url)), '..')
const TMP = mkdtempSync(path.join(os.tmpdir(), 'check-build-'))
process.on('exit', () => rmSync(TMP, { recursive: true, force: true }))
for (const signal of ['SIGINT', 'SIGTERM']) process.on(signal, () => process.exit(1))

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
const read = (rel) => readFileSync(path.join(ROOT, rel), 'utf8')

/* ------------------------------------------------- which merges build at all */

const vercel = JSON.parse(read('vercel.json'))
const SKIP = read('scripts/skip-build.sh')
const LEFT_OUT = [...SKIP.matchAll(/':\(exclude\)([^']+)'/g)].map((m) => m[1])

await group('skip-build.sh', () => {
  const repo = path.join(TMP, 'repo')
  const sh = execFileSync('sh', ['-c', 'command -v sh'], { encoding: 'utf8' }).trim()
  const env = { PATH: process.env.PATH, HOME: TMP, GIT_CONFIG_GLOBAL: '/dev/null', GIT_CONFIG_SYSTEM: '/dev/null' }
  const git = (...args) => execFileSync('git', ['-c', 'user.name=check', '-c', 'user.email=check@example.com', '-c', 'commit.gpgsign=false', ...args], { cwd: repo, env, encoding: 'utf8', stdio: ['ignore', 'pipe', 'pipe'] }).trim()
  // As Vercel runs it: the command whole, in a shell, in the Root Directory.
  const run = (prev, { cwd = repo, more = {} } = {}) => {
    const r = spawnSync(sh, ['-c', vercel.ignoreCommand], { cwd, env: { ...env, ...(prev === undefined ? {} : { VERCEL_GIT_PREVIOUS_SHA: prev }), ...more }, encoding: 'utf8' })
    return { skips: r.status === 0, builds: r.status === 1, code: r.status, said: r.stdout.trim() }
  }
  const put = (rel, text = 'x') => {
    mkdirSync(path.dirname(path.join(repo, rel)), { recursive: true })
    writeFileSync(path.join(repo, rel), text)
  }
  const commit = () => {
    git('add', '-A')
    git('commit', '-q', '-m', 'x')
    return git('rev-parse', 'HEAD')
  }
  // The first commit; then each case is a change on top of it, and off again.
  const COUNTS = ['src/app/App.jsx', 'src/ui/README.md', 'public/icon.svg', 'public/notes.md', 'api/og.js', 'og/read.js', 'index.html', 'package.json', 'package-lock.json', 'vite.config.js', 'postcss.config.js', 'oauth-client-backend.js', 'vercel.json', 'scripts/skip-build.sh']
  const IDLE = [...LEFT_OUT.map((f) => `${f}/inside/file.txt`), 'CLAUDE.md', 'README.md']
  mkdirSync(repo)
  git('init', '-q', '-b', 'main')
  for (const f of [...COUNTS, ...IDLE]) put(f, `first ${f}`)
  put('scripts/skip-build.sh', SKIP)
  const first = commit()
  const after = (change) => {
    git('checkout', '-q', '-B', 'case', first)
    change()
    commit()
    return run(first)
  }

  ok(LEFT_OUT.length >= 10 && ['docs', 'ios', 'backend', 'jetstream-consumer', 'group-host', 'mcp', 'sql', 'brand', 'lexicons'].every((f) => LEFT_OUT.includes(f)), `the folders left out: ${LEFT_OUT}`)
  for (const f of IDLE) ok(after(() => put(f, 'changed')).skips, `${f} alone makes no deployment`)
  ok(after(() => IDLE.forEach((f) => put(f, 'changed'))).skips, 'nor do they all together')
  ok(after(() => (put('docs/a.md'), commit(), put('ios/b.swift'), commit(), git('rm', '-q', 'sql/inside/file.txt'))).skips, 'nor over several commits, one of them taking a file away')
  for (const f of COUNTS.filter((x) => x !== 'scripts/skip-build.sh')) ok(after(() => put(f, 'changed')).builds, `${f} builds`)
  for (const f of ['new-folder/file.js', 'docs-of-src/file.js', 'src/docs/file.js', 'src/ios/file.js', '.env.production']) ok(after(() => put(f)).builds, `a new ${f} builds`)
  ok(after(() => (put('docs/a.md'), put('src/b.js'))).builds, 'docs and code together build')
  ok(after(() => (put('src/b.js'), commit(), put('docs/a.md'))).builds, 'code, then docs on top of it, builds: the whole push is compared, not its last commit')
  ok(after(() => git('rm', '-q', 'src/app/App.jsx')).builds, 'a file taken away builds')
  ok(after(() => (mkdirSync(path.join(repo, 'docs/moved')), git('mv', 'src/app/App.jsx', 'docs/moved/App.jsx'))).builds, 'one moved out of src into docs builds')
  ok(after(() => git('mv', 'docs/inside/file.txt', 'src/file.txt')).builds, 'and one moved in')
  // The change may still be building, and would stay live with nothing after it.
  const back = after(() => (put('src/app/App.jsx', 'changed'), commit(), put('src/app/App.jsx', 'first src/app/App.jsx')))
  ok(back.builds && /put back/.test(back.said), `a change taken back again builds (${back.said})`)
  ok(after(() => (put('src/app/App.jsx', 'changed'), commit(), put('src/app/App.jsx', 'first src/app/App.jsx'), commit(), put('docs/a.md'))).builds, 'with docs on top of it too')
  const merged = (change) => {
    git('checkout', '-q', '-B', 'case', first)
    git('checkout', '-q', '-B', 'side')
    change()
    git('checkout', '-q', 'case')
    put('docs/meanwhile.md')
    commit()
    git('merge', '-q', '--no-ff', '-m', 'x', 'side')
  }
  merged(() => (put('src/app/App.jsx', 'tried'), commit(), put('src/app/App.jsx', 'first src/app/App.jsx'), put('ios/b.swift'), commit()))
  ok(run(first).skips, 'a merge counts as what it brought, not as what its branch tried on the way')
  merged(() => (put('src/app/App.jsx', 'changed'), commit()))
  ok(run(first).builds, 'and builds for what it did bring')
  git('revert', '--no-edit', '-m', '1', 'HEAD')
  ok(run(first).builds, 'and when the merge is taken back')

  // Any doubt builds, with a docs change on top that would skip otherwise.
  ok(after(() => put('docs/a.md')).skips, 'the docs change the doubts are tried on')
  for (const [prev, what] of [
    [undefined, 'no last deployment named'],
    ['', 'an empty one (a branch’s first deployment)'],
    ['0123456789012345678901234567890123456789', 'one this clone has never heard of'],
    ['not a commit', 'one that is no commit'],
    ['--quiet', 'one that reads as an option'],
    ['HEAD', 'this commit itself: a redeploy'],
  ])
    ok(run(prev).builds, `${what} builds (${run(prev).code}: ${run(prev).said})`)
  const shallow = path.join(TMP, 'shallow')
  git('clone', '-q', '--depth', '1', '--branch', 'case', pathToFileURL(repo).href, shallow)
  ok(run(first, { cwd: shallow }).builds, 'a deployed commit outside the shallow clone builds')
  const deeper = path.join(TMP, 'deeper')
  git('clone', '-q', '--depth', '10', '--branch', 'case', pathToFileURL(repo).href, deeper)
  ok(run(first, { cwd: deeper }).skips, 'inside it the docs change skips')
  const bare = path.join(TMP, 'bare')
  mkdirSync(path.join(bare, 'scripts'), { recursive: true })
  cpSync(path.join(ROOT, 'scripts/skip-build.sh'), path.join(bare, 'scripts/skip-build.sh'))
  ok(run(first, { cwd: bare, more: { GIT_CEILING_DIRECTORIES: TMP } }).builds, 'files with no git (a deploy from the command line) build')
  ok(run(first, { more: { PATH: '/nowhere' } }).builds, 'no git to ask builds')
  git('rm', '-q', 'scripts/skip-build.sh')
  ok(run(first).builds, 'and so does the script gone missing')
  ok(vercel.ignoreCommand.length <= 256, 'the command is short enough for vercel.json')
})

await group('the folders skip-build.sh leaves out', async () => {
  const esbuild = (await import('esbuild')).default
  const entries = readdirSync(path.join(ROOT, 'api')).map((f) => `api/${f}`)
  const out = await esbuild.build({ absWorkingDir: ROOT, entryPoints: entries, bundle: true, write: false, outdir: TMP, metafile: true, format: 'esm', logLevel: 'silent', packages: 'external' })
  const functionInputs = Object.keys(out.metafile.inputs)
  const stray = functionInputs.filter((f) => LEFT_OUT.includes(f.split('/')[0]))
  ok(functionInputs.length > entries.length && !stray.length, `no function reads from one: ${stray}`)
})


/* --------------------------------------------------------------- the builds */

// What production's build has: the AppView and the backend named.
Object.assign(process.env, { VITE_BACKEND_URL: 'https://backend.example', VITE_SUPABASE_URL: 'https://index.example', VITE_SUPABASE_ANON_KEY: 'key' })
const { build } = await import('vite')
const hash = (data) => createHash('sha256').update(data).digest('hex')

/** One production build: { dir, files: path -> hash, modules: what it read, in the repository }. */
async function make(name, { commit, plugins = [] }) {
  process.env.VERCEL_GIT_COMMIT_SHA = commit
  const dir = path.join(TMP, name)
  const modules = new Set()
  const note = {
    name: 'check-build-modules',
    moduleParsed: ({ id }) => {
      const rel = path.relative(ROOT, id.split('?')[0])
      if (!rel.startsWith('..') && !rel.startsWith('node_modules')) modules.add(rel)
    },
  }
  await build({ root: ROOT, configFile: path.join(ROOT, 'vite.config.js'), logLevel: 'error', clearScreen: false, plugins: [note, ...plugins], build: { outDir: dir, emptyOutDir: true } })
  const files = new Map()
  for (const f of readdirSync(dir, { recursive: true, withFileTypes: true })) {
    if (!f.isFile()) continue
    const full = path.join(f.parentPath, f.name)
    files.set(path.relative(dir, full), hash(readFileSync(full)))
  }
  // The precache as the worker has it: address -> revision, null for a file it takes as fixed.
  const sw = readFileSync(path.join(dir, 'sw.js'), 'utf8')
  const entries = [...sw.matchAll(/\{url:"([^"]+)",revision:(null|"[^"]+")(?:,integrity:"([^"]+)")?\}/g)]
  const precache = new Map(entries.map((m) => [m[1], JSON.parse(m[2])]))
  const pinned = new Map(entries.filter((m) => m[3]).map((m) => [m[1], m[3]]))
  return { dir, files, modules, precache, pinned, page: readFileSync(path.join(dir, 'index.html'), 'utf8') }
}
/** The files of `b` a device that has `a` fetches, by the worker's own rule. */
const fetched = (a, b) => [...b.precache].filter(([url, rev]) => a.precache.get(url) !== rev || !a.precache.has(url)).map(([url]) => url).sort()
/** The files of `b` that are new or not what they were in `a`. */
const changed = (a, b) => [...b.files].filter(([f, h]) => a.files.get(f) !== h).map(([f]) => f).sort()
/** Those among them no device would ever be told of. */
const unseen = (a, b) => changed(a, b).filter((f) => b.precache.has(f) && !fetched(a, b).includes(f))

const one = await make('one', { commit: '1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa' })

await group('a build', () => {
  ok(one.files.has('index.html') && one.files.has('sw.js') && one.files.size > 100, `is whole (${one.files.size} files)`)
  ok(!existsSync(path.join(ROOT, 'dist')) || !one.dir.startsWith(path.join(ROOT, 'dist')), 'is not in dist/')
  const stray = [...one.modules].filter((f) => LEFT_OUT.includes(f.split(path.sep)[0]))
  ok(one.modules.size > 300 && !stray.length, `reads nothing from a folder skip-build.sh leaves out (${one.modules.size} modules): ${stray}`)
  const fixed = [...one.precache].filter(([, rev]) => rev === null).map(([url]) => url)
  const unhashed = fixed.filter((url) => !/^assets\/[^/]+-[\w-]{8}\.\w+$/.test(url))
  ok(fixed.length > 100 && !unhashed.length, `every file the worker takes as fixed has its hash in its name: ${unhashed}`)
  ok(/^[0-9a-f]{32}$/.test(one.precache.get('app.js') || ''), `app.js has a revision of its own: ${one.precache.get('app.js')}`)
  const sha = `sha384-${createHash('sha384').update(readFileSync(path.join(one.dir, 'app.js'))).digest('base64')}`
  ok(one.pinned.get('app.js') === sha && one.pinned.size === 1, `and what is in it is named, so a worker never keeps another build's as its own: ${one.pinned.get('app.js')}`)
  const asked = [...one.page.matchAll(/(?:src|href)="\/([^"]+\.(?:js|css|svg|png))"/g)].map((m) => m[1]).filter((f) => f !== 'registerSW.js')
  ok(asked.includes('app.js') && asked.every((f) => one.precache.has(f)), `what the page asks for is in the precache: ${asked}`)
  const icons = [...one.page.matchAll(/<link rel="icon"[^>]* href="\/([^"?]+)\?v=([^"]+)"/g)].map((m) => [m[1], m[2]])
  const drawing = createHash('sha256').update(readFileSync(path.join(one.dir, 'favicon.svg'))).digest('hex').slice(0, 8)
  ok(icons.map(([f]) => f).join() === 'favicon.ico,favicon.svg' && icons.every(([f, v]) => one.files.has(f) && v === drawing), `the tab's icons are in the build, each at an address that says which drawing it is: ${icons.join(' ')}`)
  const ico = readFileSync(path.join(one.dir, 'favicon.ico'))
  const sizes = Array.from({ length: ico.readUInt16LE(4) }, (_, i) => ico.readUInt8(6 + 16 * i))
  ok(ico.readUInt32LE(0) === 0x10000 && sizes.join() === '16,32,48' && !one.precache.has('favicon.ico'), `favicon.ico is an icon, ${sizes.join(', ')}, and no device keeps it`)
})

// utils/chunkFiles.js reads the words the build's loader of a lazy chunk
// fails with, and hears its event: a Vite that words either differently would
// leave a failed stylesheet unmended, and nothing else would say so.
await group('a lazy chunk’s stylesheet that fails', async () => {
  const entry = readFileSync(path.join(one.dir, 'app.js'), 'utf8')
  // chunkFiles.js says the same words itself, so the loader's are the ones in a link's error event.
  const words = /addEventListener\("error",\(\)=>[\w$]+\(new Error\(`(Unable to preload CSS for )\$\{([\w$]+)\}`\)/.exec(entry)
  ok(!!words, 'the loader rejects with "Unable to preload CSS for <file>"')
  const { styleOf } = await import(pathToFileURL(path.join(ROOT, 'src/utils/chunkFiles.js')).href)
  ok(!!words && styleOf(new Error(`${words[1]}/assets/Board-B4Me8J_9.css`)) === '/assets/Board-B4Me8J_9.css', 'which chunkFiles.js reads the file out of')
  ok(!!words && new RegExp(`[\\w$]\\.href=${words[2].replaceAll('$', '\\$')}[,;]`).test(entry), 'the file named as its link’s href has it')
  ok(entry.includes('"vite:preloadError"'), 'and says so in the event chunkFiles.js listens for')
  ok(/function\((\w+)\)\{return"\/"\+\1\}/.test(entry), 'a file is asked for from the root, as its name there begins')
})

// The page's stylesheet, by what links it.
const styles = (b) => [...b.page.matchAll(/<link rel="stylesheet"[^>]* href="\/([^"]+)"/g)].map((m) => m[1]).join()
const entryNames = (b) => [...new Set(readFileSync(path.join(b.dir, 'app.js'), 'utf8').match(/assets\/index-[\w-]{8}\.css/g) || [])].join()

// The page and the entry can come from two builds, so the entry says which
// stylesheet is its own (vite.config.js#ownStyles).
await group('the entry and its stylesheet', () => {
  ok(/^assets\/index-[\w-]{8}\.css$/.test(styles(one)) && entryNames(one) === styles(one), `the entry names the one its page links: ${entryNames(one)}, ${styles(one)}`)
  ok(!/%OWN_STYLES%|__OWN_STYLES__/.test(readFileSync(path.join(one.dir, 'app.js'), 'utf8')), 'in place of every mark for it')
})

await group('a visitor’s screen, asked for by the page', () => {
  // What a screen needs, read off the built files: the imports at the top of
  // each.
  const needs = (screen) => {
    const js = new Set()
    const visit = (f) => {
      if (f === 'app.js' || js.has(f)) return
      js.add(f)
      for (const m of readFileSync(path.join(one.dir, f), 'utf8').matchAll(/(?:^|;|\})import(?:[^"'();]*from)?["'](\.{1,2}\/[^"']+)["']/g)) visit(path.join(path.dirname(f), m[1]))
    }
    visit([...one.files.keys()].find((f) => new RegExp(`^assets/${screen}-[\\w-]{8}\\.js$`).test(f)))
    return js
  }
  const scripts = [...one.page.matchAll(/<script>([\s\S]*?)<\/script>/g)].map((m) => m[1])
  const line = scripts.find((x) => x.includes('modulepreload'))
  ok(line && !one.page.includes('screen-ahead-->'), 'the line is there, in its place')
  ok(one.page.indexOf(line) < one.page.indexOf('rel="stylesheet"') && one.page.indexOf('<meta charset') < 1000, 'above the stylesheet, and under the charset')
  ok(scripts.indexOf(line) > scripts.findIndex((x) => x.includes('window.__early={')), 'and under the script that says which public page this is')
  /** The links it puts in the page, as [rel, as, href]. `early`: what that script left. */
  const links = (address, stored = {}, early) => {
    const added = []
    const { pathname, search } = new URL(address, 'https://app.example')
    const localStorage = { getItem: (k) => (stored === null ? (() => { throw new Error('no storage') })() : (stored[k] ?? null)) }
    const document = { createElement: () => ({}), head: { appendChild: (l) => added.push(l) } }
    new Function('window', '__early', 'location', 'localStorage', 'document', line)({ __early: early }, early, { pathname, search }, localStorage, document)
    return added.filter((l) => l.rel !== 'preconnect')
  }
  const PUBLIC = { tracker: 'Tracker', challenge: 'Challenge', activity: 'Activity', profile: 'Profile' }
  for (const [page, screen] of [[null, 'Landing'], ...Object.entries(PUBLIC)]) {
    const js = needs(screen)
    const asked = page ? links('/x/y', {}, { page }) : links('/')
    const of = (rel) => asked.filter((l) => l.rel === rel).map((l) => l.href.slice(1))
    ok(js.size > 3 && of('modulepreload').sort().join() === [...js].sort().join(), `${screen}: each script it needs and no other: ${of('modulepreload').length} of ${js.size}`)
    const css = of('preload')
    ok(css.length > 1 && css.every((f) => f.endsWith('.css')) && asked.filter((l) => l.rel === 'preload').every((l) => l.as === 'style'), `${screen}: and its styles: ${css.length}`)
    ok(asked.length === js.size + css.length && asked.every((l) => l.crossOrigin === '' && one.precache.has(l.href.slice(1))), `${screen}: as Vite asks for them itself, and every one is in the build`)
  }
  ok(links('/').some((l) => /^\/assets\/Landing-.*css$/.test(l.href)), 'the landing’s own styles')
  ok(links('/?ref=mira.example').length === links('/').length, 'with a shared link’s ?ref= too')
  for (const a of ['/sign-in', '/trackers', '/profile/mira.example', '/privacy', '/check-in/evening', '/?signin=n&session=s&did=did:plc:x', '/?session=s']) ok(!links(a).length, `nothing at ${a}, unless the script above it names a page`)
  ok(!links('/x', {}, { page: 'settings' }).length, 'nor for a page that isn’t one of these')
  const hint = read('src/hooks/useAuth.js').match(/const SESSION_HINT = '([^']+)'/)?.[1]
  ok(!!hint && !links('/', { [hint]: '1' }).length, `nothing on a device that had a session (${hint})`)
  ok(!links('/', null).length, 'nor, and no error, where storage is refused')
})

const two = await make('two', { commit: '2222222bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb' })

await group('the same code with another commit and time', async () => {
  ok(one.page !== two.page, 'is another page')
  const diff = changed(one, two)
  ok(diff.join() === 'index.html,sw.js' && one.files.size === two.files.size, `is the same files but index.html and sw.js: ${diff.length} changed, ${diff.slice(0, 4)}`)
  ok(fetched(one, two).join() === 'index.html', `one file to fetch: ${fetched(one, two).slice(0, 4)}`)
})

// One screen edited, as its chunk sees it: a line that uses something the
// entry had not handed to any screen before.
const SCREEN = 'src/screens/achievements/Achievements.jsx'
const edit = {
  name: 'check-build-edit',
  enforce: 'pre',
  transform: (code, id) => (path.relative(ROOT, id) === SCREEN ? `${code}\nimport { reloadForUpdate as edited } from '../../utils/versionService.js'\nglobalThis.edited = edited\n` : undefined),
}
const three = await make('three', { commit: '1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', plugins: [edit] })

await group('an edit to one screen', () => {
  const diff = fetched(one, three)
  const rest = diff.filter((f) => !['app.js', 'index.html'].includes(f) && !/^assets\/Achievements-[\w-]{8}\.js$/.test(f))
  ok(three.files.size === one.files.size && diff.length === 3 && !rest.length, `is three files to fetch of ${three.precache.size}, the page, the entry and the screen: ${diff.length}, ${(rest.length ? rest : diff).slice(0, 4)}`)
  ok(!unseen(one, three).length && !unseen(one, two).length, `and the worker is told of each: ${unseen(one, three)}`)
})

// The page's own stylesheet edited. Nothing but the page and the entry may name
// it: see namesHold and ownStyles in vite.config.js.
const sheet = {
  name: 'check-build-sheet',
  enforce: 'pre',
  transform: (code, id) => (path.relative(ROOT, id) === 'src/ui/base.css' ? `${code}\n.check-build-edited { color: inherit; }\n` : undefined),
}
const four = await make('four', { commit: '1111111aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa', plugins: [sheet] })

await group('an edit to the page’s stylesheet', () => {
  const diff = fetched(one, four)
  ok(/^assets\/index-[\w-]{8}\.css$/.test(styles(four)) && styles(one) !== styles(four), `is another stylesheet: ${styles(one)}, ${styles(four)}`)
  ok(diff.join() === ['app.js', styles(four), 'index.html'].join(), `and three files to fetch, it, the page and the entry: ${diff.slice(0, 5)}`)
  ok(entryNames(four) === styles(four), `which names it: ${entryNames(four)}`)
  ok(!unseen(one, four).length, `and the worker is told of each: ${unseen(one, four)}`)
  const naming = [...four.files.keys()].filter((f) => /^assets\/.*\.js$/.test(f) && readFileSync(path.join(four.dir, f), 'utf8').includes(path.basename(styles(four))))
  ok(!naming.length, `no chunk names it: ${naming}`)
  const lazy = [...four.files.keys()].filter((f) => /^assets\/.*\.js$/.test(f) && readFileSync(path.join(four.dir, f), 'utf8').includes('__vite__mapDeps='))
  ok(lazy.length > 0 && lazy.every((f) => readFileSync(path.join(four.dir, f), 'utf8').includes('"app.js"')), `though ${lazy} loads one of its own lazily, and says what that needs`)
})

await group('a file’s name says what is in it', () => {
  const builds = { one, two, three, four }
  for (const [a, b] of [['one', 'two'], ['one', 'three'], ['one', 'four'], ['three', 'four']]) {
    const other = [...builds[a].files].filter(([f, h]) => f.startsWith('assets/') && builds[b].files.has(f) && builds[b].files.get(f) !== h).map(([f]) => f)
    ok(!other.length, `under /assets/, in ${a} and ${b}: ${other}`)
  }
})

/* ------------------------------------------- the files of earlier builds */

// Three real builds deployed one after another, over copies, and then made up
// ones for what a few builds can't show: two days, the room there is, and
// every way the folder Vercel hands on can come back.
await group('keep-files.mjs', async () => {
  const { keepFiles, KEEP_MS, KEEP_BYTES } = await import(pathToFileURL(path.join(ROOT, 'scripts/keep-files.mjs')).href)
  const DAY = 24 * 60 * 60 * 1000
  const names = (dir) => readdirSync(dir).sort()
  const deploy = (from, name) => {
    const dir = path.join(TMP, `deployed-${name}`)
    cpSync(from.dir, dir, { recursive: true })
    return dir
  }
  const cache = path.join(TMP, 'handed-on')
  const a = deploy(one, 'a')
  ok(JSON.stringify(keepFiles({ dist: a, cache, now: 1 * DAY })) === '{"kept":0,"bytes":0,"dropped":0}' && names(path.join(a, 'assets')).join() === names(path.join(one.dir, 'assets')).join(), 'the first build carries nothing')
  const b = deploy(three, 'b')
  const gone = [...one.files.keys()].filter((f) => f.startsWith('assets/') && !three.files.has(f))
  const did = keepFiles({ dist: b, cache, now: 1 * DAY + 1 })
  ok(gone.length === 1 && did.kept === 1 && gone.every((f) => hash(readFileSync(path.join(b, f))) === one.files.get(f)), `the next one carries what it renamed, as it was: ${gone}`)
  ok([...three.files].every(([f, h]) => hash(readFileSync(path.join(b, f))) === h), 'and every file of its own is as the build wrote it, the worker’s list and the page with them')
  ok(!gone.some((f) => three.precache.has(f) || three.page.includes(f)), 'so no device is told of the others')
  const c = deploy(one, 'c')
  keepFiles({ dist: c, cache, now: 1 * DAY + 2 })
  ok(names(path.join(c, 'assets')).length === names(path.join(one.dir, 'assets')).length + 1, 'and a build that is taken back to the one before carries the one between')
  ok([...one.files].every(([f, h]) => hash(readFileSync(path.join(c, f))) === h), 'its own as they were')

  /** One build of these files ({ name: text }), at this time: what is in its assets then. */
  const made = (files, now, { into = cache2, more } = {}) => {
    const dist = mkdtempSync(path.join(TMP, 'made-'))
    mkdirSync(path.join(dist, 'assets'))
    for (const [f, text] of Object.entries(files)) writeFileSync(path.join(dist, 'assets', f), text)
    more?.(dist)
    const said = keepFiles({ dist, cache: into, now })
    return { said, dist, is: Object.fromEntries(names(path.join(dist, 'assets')).filter((f) => !f.startsWith('deep')).map((f) => [f, readFileSync(path.join(dist, 'assets', f), 'utf8')])) }
  }
  let cache2 = path.join(TMP, 'handed-on-2')
  const fresh = () => (cache2 = mkdtempSync(path.join(TMP, 'handed-on-')))
  made({ 'A-aaaaaaaa.js': 'a1', 'B-bbbbbbbb.css': 'b' }, 1)
  const t = 10 * DAY
  const second = made({ 'A-a2a2a2a2.js': 'a2', 'B-bbbbbbbb.css': 'b' }, t)
  ok(second.is['A-aaaaaaaa.js'] === 'a1' && second.said.kept === 1 && second.said.bytes === 2, 'one that was in the last build is carried, however long that build was up')
  ok(made({ 'A-a3a3a3a3.js': 'a3' }, t + KEEP_MS - 1).is['A-aaaaaaaa.js'] === 'a1', 'until two days after a build first came without it')
  const later = made({ 'A-a3a3a3a3.js': 'a3' }, t + KEEP_MS)
  ok(!later.is['A-aaaaaaaa.js'] && later.is['A-a2a2a2a2.js'] === 'a2' && later.is['B-bbbbbbbb.css'] === 'b' && later.said.dropped === 1, `and then not: ${Object.keys(later.is)}`)
  ok(!existsSync(path.join(cache2, 'assets/A-aaaaaaaa.js')) && names(path.join(cache2, 'assets')).length === 3, 'nor handed on')
  const back = made({ 'A-a2a2a2a2.js': 'a2' }, t + KEEP_MS + 1)
  made({ 'A-a4a4a4a4.js': 'a4' }, t + 3 * KEEP_MS)
  ok(back.is['A-a3a3a3a3.js'] === 'a3' && made({ 'A-a4a4a4a4.js': 'a4' }, t + 4 * KEEP_MS - 1).is['A-a2a2a2a2.js'] === 'a2', 'one a build has again begins its two days again')

  // A name with other bytes in it, which no build of ours makes (above): the newest is the one handed on.
  fresh()
  made({ 'A-aaaaaaaa.js': 'old' }, 1)
  const same = made({ 'A-aaaaaaaa.js': 'new' }, 2)
  ok(same.is['A-aaaaaaaa.js'] === 'new' && made({ 'B-bbbbbbbb.js': 'b' }, 3).is['A-aaaaaaaa.js'] === 'new', 'a build’s own file is never written over, and is what is handed on')

  fresh()
  const big = 'x'.repeat(Math.floor(KEEP_BYTES / 4))
  for (let i = 0; i < 6; i++) made({ [`N-${i}${i}${i}${i}${i}${i}${i}${i}.js`]: big + i }, DAY + i)
  const full = made({ 'N-zzzzzzzz.js': 'z' }, DAY + 9)
  ok(Object.keys(full.is).join() === 'N-33333333.js,N-44444444.js,N-55555555.js,N-zzzzzzzz.js' && full.said.bytes <= KEEP_BYTES, `with no more room, those gone last stay: ${Object.keys(full.is)}`)

  fresh()
  const odd = made({ 'A-aaaaaaaa.js': 'a', 'plain.js': 'p', 'registerSW.js': 'r' }, 1, { more: (d) => mkdirSync(path.join(d, 'assets/deep-aaaaaaaa.js')) })
  ok(Object.keys(JSON.parse(readFileSync(path.join(cache2, 'list.json'), 'utf8'))).includes('A-aaaaaaaa.js') && odd.said.kept === 0 && names(path.join(cache2, 'assets')).join() === 'A-aaaaaaaa.js', 'only files with a hash in their name are handed on')

  // What Vercel hands on is a folder that may be old, cut short or gone.
  const list = () => path.join(cache2, 'list.json')
  const spoil = (name, how) => {
    fresh()
    made({ 'A-aaaaaaaa.js': 'a1', 'B-bbbbbbbb.js': 'b1' }, 1)
    how()
    const r = made({ 'C-cccccccc.js': 'c' }, 2)
    ok(r.is['C-cccccccc.js'] === 'c' && Object.keys(r.is).every((f) => NAMES.test(f)), `${name}: the build is whole: ${Object.keys(r.is)}`)
    return Object.keys(r.is)
      .filter((f) => !f.startsWith('C-'))
      .join()
  }
  const NAMES = /^[ABC]-\w{8}\.js$/
  ok(spoil('a list that isn’t one', () => writeFileSync(list(), '{"A-aaaa')) === '', 'and begins again')
  ok(spoil('a list of something else', () => writeFileSync(list(), '{"A-aaaaaaaa.js":{"size":"2","gone":0},"B-bbbbbbbb.js":{"size":2,"gone":0}}')) === 'B-bbbbbbbb.js', 'only what it can have written is read')
  fresh()
  mkdirSync(path.join(cache2, 'assets'))
  writeFileSync(path.join(cache2, 'up-aaaaaaaa.js'), 'u')
  writeFileSync(list(), '{"../up-aaaaaaaa.js":{"size":1,"gone":0}}')
  const up = made({ 'A-aaaaaaaa.js': 'a' }, 2)
  ok(up.said.kept === 0 && !existsSync(path.join(up.dist, 'up-aaaaaaaa.js')), 'and a name that leads out of the folder is no name')
  ok(spoil('no list', () => rmSync(list())) === '', 'and begins again')
  ok(spoil('a file that is gone', () => rmSync(path.join(cache2, 'assets/A-aaaaaaaa.js'))) === 'B-bbbbbbbb.js', 'the other is carried')
  ok(spoil('a file cut short', () => writeFileSync(path.join(cache2, 'assets/A-aaaaaaaa.js'), 'a')) === 'B-bbbbbbbb.js', 'and that one never is')
  ok(spoil('a folder in a file’s place', () => (rmSync(path.join(cache2, 'assets/A-aaaaaaaa.js')), mkdirSync(path.join(cache2, 'assets/A-aaaaaaaa.js')))) === 'B-bbbbbbbb.js', 'the same')
  ok(spoil('what a copy left half way', () => writeFileSync(path.join(cache2, 'assets/Z-zzzzzzzz.js.part'), 'z')) === 'A-aaaaaaaa.js,B-bbbbbbbb.js' && !names(path.join(cache2, 'assets')).some((f) => f.endsWith('.part')), 'and it is cleared away')

  // As Vercel runs it: after the build, and never the reason one fails.
  ok(JSON.parse(read('package.json')).scripts.build === 'vite build && node scripts/keep-files.mjs', 'npm run build runs it once the build, and so the worker’s list, is written')
  const run = (args, env = {}) => spawnSync(process.execPath, [path.join(ROOT, 'scripts/keep-files.mjs'), ...args], { encoding: 'utf8', env: { PATH: process.env.PATH, ...env }, cwd: TMP })
  const local = run([])
  ok(local.status === 0 && !local.stdout && !local.stderr, `on anybody’s own computer it does nothing: ${local.stdout}${local.stderr}`)
  fresh()
  const by = run(['--dist', deploy(one, 'd'), '--cache', cache2])
  ok(by.status === 0 && /^Files of earlier builds: 0 carried/.test(by.stdout) && existsSync(list()), `and there it says what it did: ${by.stdout.trim()}`)
  for (const [what, args] of [
    ['no build to add to', ['--dist', path.join(TMP, 'nowhere'), '--cache', cache2]],
    ['a folder it can’t write in', ['--dist', deploy(one, 'e'), '--cache', path.join(TMP, 'deployed-e/index.html')]],
  ]) {
    const r = run(args)
    ok(r.status === 0 && /none carried/.test(r.stderr), `${what} doesn’t fail the deployment: ${r.status}, ${r.stderr.trim().slice(0, 80)}`)
  }
  ok(names(path.join(TMP, 'deployed-e/assets')).join() === names(path.join(one.dir, 'assets')).join(), 'and leaves the build as it was')

  // In a repository as Vercel has one: no arguments, its own dist, and the
  // folder under node_modules, which is what is handed on (npm install leaves it).
  const repo = path.join(TMP, 'on-vercel')
  mkdirSync(path.join(repo, 'scripts'), { recursive: true })
  cpSync(path.join(ROOT, 'scripts/keep-files.mjs'), path.join(repo, 'scripts/keep-files.mjs'))
  const built = (from, env) => {
    rmSync(path.join(repo, 'dist'), { recursive: true, force: true })
    cpSync(from.dir, path.join(repo, 'dist'), { recursive: true })
    return spawnSync(process.execPath, ['scripts/keep-files.mjs'], { encoding: 'utf8', env: { PATH: process.env.PATH, ...env }, cwd: repo })
  }
  built(one, {})
  ok(!existsSync(path.join(repo, 'node_modules')), 'not on Vercel, nothing is kept')
  const on = [built(one, { VERCEL: '1' }), built(three, { VERCEL: '1' })]
  ok(/: 0 carried/.test(on[0].stdout) && /: 1 carried/.test(on[1].stdout) && gone.every((f) => existsSync(path.join(repo, 'dist', f))), `on Vercel, the second build has the first one’s: ${on[1].stdout.trim()}`)
  ok(readdirSync(repo).sort().join() === 'dist,node_modules,scripts' && readdirSync(path.join(repo, 'node_modules')).join() === '.cache', 'all of it under node_modules/.cache')
})

/* -------------------------------------------------------------- the worker */

const SITE = 'https://app.example'
const PRECACHE = `workbox-precache-v2-${SITE}/`
const typeOf = (f) => ({ js: 'text/javascript', html: 'text/html; charset=utf-8', css: 'text/css', svg: 'image/svg+xml' })[f.split('.').pop()] || 'application/octet-stream'
class FetchEvent {}
/** A browser's takes an address from where the worker is. */
class SiteRequest extends Request {
  constructor(input, init) {
    super(typeof input === 'string' ? new URL(input, SITE) : input, init)
  }
}
const tick = (n = 1) => new Promise((done) => (n > 1 ? setImmediate(() => tick(n - 1).then(done)) : setImmediate(done)))

/** A browser's Cache Storage, as far as the worker goes. Bodies are read whole before anything is kept. */
function cacheStorage() {
  const all = new Map() // name -> Map(address -> { status, headers, body })
  const href = (r) => new URL(typeof r === 'string' ? r : r.url, SITE).href
  const store = { all, full: null, read: [] } // `read`: every answer handed out
  const open = async (name) => {
    if (!all.has(name)) all.set(name, new Map())
    const at = all.get(name)
    return {
      keys: async (only) => [...at.keys()].filter((url) => only === undefined || url === href(only)).map((url) => new Request(url)),
      match: async (r) => {
        const held = at.get(href(r))
        if (held) store.read.push(new Response(held.body, held))
        return held && store.read.at(-1)
      },
      put: async (r, res) => {
        const body = Buffer.from(await res.arrayBuffer())
        if (store.full?.(href(r))) throw new DOMException('no room', 'QuotaExceededError')
        at.set(href(r), { status: res.status, headers: [...res.headers], body })
      },
      delete: async (r) => at.delete(href(r)),
    }
  }
  return Object.assign(store, { open, keys: async () => [...all.keys()], has: async (n) => all.has(n), delete: async (n) => all.delete(n), match: async (r) => (await Promise.all([...all.keys()].map((n) => open(n).then((c) => c.match(r))))).find(Boolean) })
}

/**
 * The worker of `built`, in a browser whose caches are `caches` and where
 * another is `active` (an update) or none is (a first install). `over(file)`
 * answers for the server: undefined for the file as built, or `{ status,
 * type, body, headers, redirected, error, never, noCors }`.
 */
function workerOf(built, { caches = cacheStorage(), active = true, over = () => undefined } = {}) {
  const heard = {}
  const out = { caches, asked: [], most: 0, skipped: 0, heard, waits: [], ahead: 0 }
  // The worker's clock, which a case puts forward (`ahead`, ms).
  class WorkerDate extends Date {
    static now() {
      return Date.now() + out.ahead
    }
  }
  let now = 0
  const ask = async (request, init) => {
    const r = typeof request === 'string' ? new Request(new URL(request, SITE), init) : request
    const url = new URL(r.url)
    const file = url.pathname.slice(1)
    out.asked.push({ file, url: r.url, cache: r.cache, credentials: r.credentials, integrity: r.integrity, mode: r.mode })
    out.most = Math.max(out.most, ++now)
    try {
      await tick(8)
      const said = over(file, r) || {}
      if (said.never) return await new Promise(() => {})
      if (said.error || (said.noCors && r.mode === 'cors')) throw new TypeError('Failed to fetch')
      const body = said.body ?? readFileSync(path.join(built.dir, file))
      if (r.integrity && r.integrity !== `sha384-${createHash('sha384').update(body).digest('base64')}`) throw new TypeError('Failed to fetch')
      const res = new Response(body, { status: said.status || 200, headers: { 'content-type': said.type || typeOf(file), ...said.headers } })
      return Object.defineProperty(res, 'redirected', { value: !!said.redirected })
    } finally {
      now--
    }
  }
  const self = vm.createContext({
    console, Error, Date: WorkerDate, URL, Request: SiteRequest, Response, Headers, FetchEvent, Blob, TextEncoder, TextDecoder, MessageChannel, AbortController, crypto: globalThis.crypto, performance, clearTimeout, queueMicrotask,
    // A look for a new build, which the pictures take for as long as one may still be coming in, holds nothing up.
    setTimeout: (fn, ms, ...a) => ((t) => (ms === 250 ? t.unref() : t))(setTimeout(fn, ms, ...a)),
    location: new URL('/sw.js', SITE),
    registration: { scope: `${SITE}/`, active: active ? {} : null, showNotification: async (title, o) => void (out.shown = { title, ...o }) },
    clients: { claim: async () => {}, matchAll: async () => [], openWindow: async (u) => (out.opened = u) },
    caches,
    fetch: ask,
    importScripts: () => (out.imported = true),
    skipWaiting: async () => void out.skipped++,
    addEventListener: (type, fn) => (heard[type] ||= []).push(fn),
  })
  self.self = self
  vm.runInContext(readFileSync(path.join(built.dir, 'sw.js'), 'utf8'), self)
  /** An event, and everything it is made to wait for. Resolves what it was answered with. */
  const fire = async (type, more = {}) => {
    const waits = []
    let answer
    const event = Object.assign(new FetchEvent(), { type, waitUntil: (p) => void (waits.push(p), out.waits.push(p)), respondWith: (p) => void (answer = Promise.resolve(p)), ...more })
    for (const fn of heard[type] || []) fn(event)
    for (let i = 0; i < waits.length; i++) await waits[i]
    return answer
  }
  /** Everything any event was made to wait for, what came after its answer too. */
  const settle = async () => {
    for (let i = 0; i < out.waits.length; i++) await out.waits[i]
  }
  const installs = () => fire('install').then(() => true, () => false)
  /** What the cache holds: address -> the hash of its body. */
  const kept = () => new Map([...(caches.all.get(PRECACHE) || [])].map(([url, v]) => [url, hash(v.body)]))
  return Object.assign(out, { self, ask, fire, settle, installs, kept })
}
const text = (m) => [...m].map((x) => x.join(' ')).sort().join('\n')

await group('the worker, in a first install', async () => {
  const w = workerOf(one, { active: false })
  ok(await w.installs(), 'installs')
  ok(w.most === 1 && w.asked.length === one.precache.size, `asks for one file at a time, each once: ${w.most} at most, ${w.asked.length} of ${one.precache.size}`)
  ok(w.kept().size === one.precache.size && !w.imported, 'keeps them all, and is one file itself')
  ok(w.self.fetch === w.ask, 'and the browser’s own fetch is never touched')
})

// A device that has `one`, and what it is left with when `next` installs over it.
const device = async () => {
  const w = workerOf(one, { active: false })
  await w.installs()
  await w.fire('activate')
  return w.caches
}
const whole = workerOf(three, { active: false })
await whole.installs()
const WHOLE = text(whole.kept())

await group('the worker, in an update', async () => {
  const caches = await device()
  let w = workerOf(three, { caches })
  ok((await w.installs()) && w.asked.map((a) => a.file).sort().join() === fetched(one, three).join(), `asks for what changed and nothing else: ${w.asked.map((a) => a.file)}`)
  await w.fire('activate')
  ok(text(w.kept()) === WHOLE, 'and has, once it has taken over, what a first install of it has')
  ok(w.self.fetch === w.ask, 'the browser’s own fetch put back')

  w = workerOf(three)
  ok(await w.installs(), 'with everything to fetch it installs')
  ok(w.most >= 6 && w.most <= 7, `six ahead of the one being kept: ${w.most} at once`)
  ok(text(w.kept()) === WHOLE, 'the same files under the same names as one at a time')
  const how = (l) => l.map((a) => [a.url, a.cache, a.credentials, a.integrity].join(' ')).join('\n')
  ok(how(w.asked) === how(whole.asked), 'asked for in the same order and the same way')
  ok(w.asked.filter((a) => a.integrity).length === 1, 'the entry with its hash')

  w = workerOf(three, { caches: w.caches })
  ok((await w.installs()) && !w.asked.length && w.self.fetch === w.ask, 'with nothing to fetch it asks for nothing')
  ok((await workerOf(one, { caches: await device() }).installs()) && (await workerOf(one, { caches }).installs()), 'the build before, put back, installs over it too')
})

await group('the worker, when a file of an update isn’t what it should be', async () => {
  const other = [...three.precache.keys()].find((f) => /^assets\/.*\.js$/.test(f) && fetched(one, three).includes(f))
  const html = three.page
  const CASES = {
    'a missing file': [other, { status: 404, type: 'text/plain', body: 'no' }],
    'a server’s error': ['index.html', { status: 500 }],
    'the app’s page in place of a script': [other, { type: 'text/html; charset=utf-8', body: html }],
    'the app’s page in place of the entry': ['app.js', { type: 'text/html; charset=utf-8', body: html }],
    'another build’s entry': ['app.js', { body: 'globalThis.other = 1' }],
    'another build’s page': ['index.html', { body: two.page }],
    'a page that is no build’s': ['index.html', { body: '<!doctype html><title>Sign in to the Wi-Fi</title>' }],
    'an answer from another address': [other, { redirected: true }],
    'an empty answer': [other, { status: 204, body: null }],
    'no answer': [other, { error: true }],
  }
  for (const [what, [file, answer]] of Object.entries(CASES)) {
    const caches = await device()
    const before = workerOf(one, { caches }).kept()
    let w = workerOf(three, { caches, over: (f) => (f === file ? answer : undefined) })
    ok(!(await w.installs()), `${what} fails the install`)
    const after = w.kept()
    ok([...before].every(([url, h]) => after.get(url) === h), `${what}: the build in use is whole`)
    ok([...after].every(([url, h]) => before.has(url) || whole.kept().get(url) === h) && ![...after.keys()].some((u) => u.startsWith(`${SITE}/${file}`) && !before.has(u)), `${what}: nothing kept that isn’t the new build’s own`)
    const first = w.asked.length
    w = workerOf(three, { caches })
    const again = await w.installs()
    await w.fire('activate')
    ok(again && w.asked.length <= first && text(w.kept()) === WHOLE, `${what}: the next one is whole (${w.asked.length} files)`)
  }
  // No room for the third file; then a page or a worker gone half way through.
  const full = cacheStorage()
  full.full = () => (full.all.get(PRECACHE)?.size || 0) >= 3
  let w = workerOf(three, { caches: full })
  const roomless = await w.installs()
  ok(!roomless && w.kept().size === 3, `no room fails it, with ${w.kept().size} kept`)
  full.full = null
  w = workerOf(three, { caches: full })
  ok((await w.installs()) && w.asked.length === three.precache.size - 3 && text(w.kept()) === WHOLE, `and the next asks for the rest: ${w.asked.length}`)
  const caches = cacheStorage()
  let n = 0
  w = workerOf(three, { caches, over: () => (++n > 40 ? { never: true } : undefined) })
  let settled = false
  w.installs().then(() => (settled = true))
  for (let held = -1; held !== w.kept().size; await new Promise((done) => setTimeout(done, 300))) held = w.kept().size
  const held = w.kept().size
  ok(!settled && held > 30 && held <= 40, `one that is stopped has whole files and no more: ${held}`)
  w = workerOf(three, { caches })
  ok((await w.installs()) && w.asked.length === three.precache.size - held && text(w.kept()) === WHOLE, `and the next goes on from there: ${w.asked.length}`)
})

await group('what the worker answers', async () => {
  const w = workerOf(three, { caches: await device() })
  await w.installs()
  await w.fire('activate')
  w.asked.length = 0
  /** What a request is answered with: a body, or null where the worker leaves it to the browser. */
  const get = async (url, more = {}) => {
    const request = { url: new URL(url, SITE).href, method: 'GET', mode: 'no-cors', destination: '', headers: new Headers(), ...more }
    const res = await w.fire('fetch', { request })
    return res ? await (await res).text() : null
  }
  const go = (url) => get(url, { mode: 'navigate', destination: 'document' })
  for (const url of ['/', '/trackers', '/check-in/evening?x=1', '/profile/mira.example', '/signin', '/settings?support=thanks', '/apis']) ok((await go(url)) === three.page, `${url} is the app`)
  for (const url of ['/s', '/s?title=A&to=%2Ftrackers', '/api/og?path=/', '/api/share']) ok((await go(url)) === null, `${url} goes to the server`)
  ok((await get('/app.js')) === readFileSync(path.join(three.dir, 'app.js'), 'utf8'), 'the entry comes from the cache')
  for (const [url, more] of [
    ['https://backend.example/oauth/session', {}],
    ['https://index.example/rest/v1/x', {}],
    ['https://host.example/xrpc/com.atproto.repo.listRecords?repo=did:plc:x', {}],
    ['/api/og?path=/', { destination: 'image' }],
    ['/trackers', { method: 'POST' }],
  ]) ok((await get(url, more)) === null, `${more.method || 'GET'} ${url} is left alone`)
  ok(!w.asked.length, 'with nothing asked of the network')

  await w.fire('push', { data: { json: () => ({ title: 'Time for your evening check-in', url: '/check-in/evening', tag: 'evening' }) } })
  ok(w.shown?.title === 'Time for your evening check-in' && w.shown.data.url === '/check-in/evening' && w.shown.tag === 'evening', 'a push is shown')
  await w.fire('notificationclick', { notification: { close: () => {}, data: w.shown?.data } })
  ok(w.opened === `${SITE}/check-in/evening`, `and pressed, opens the check-in: ${w.opened}`)
  ok(w.heard.pushsubscriptionchange?.length === 1, 'a subscription that changes is heard of')
  const before = w.skipped
  await w.fire('message', { data: { type: 'SKIP_WAITING' } })
  ok(before === 1 && w.skipped === 2, `and it takes over when asked: ${before}, ${w.skipped}`)
})

/* ------------------------------------------------------------ its pictures */

const BLOB = '/xrpc/com.atproto.sync.getBlob'
const PICTURES = 'tracker-pictures-v1'
const MIRA = 'did:plc:miramiramiramiramiramira'
const DAY = 24 * 60 * 60 * 1000
/** The cid a host gives a blob. */
function cidOf(body) {
  let n = 0n
  for (const byte of [1, 0x55, 0x12, 0x20, ...createHash('sha256').update(body).digest()]) n = (n << 8n) | BigInt(byte)
  n <<= 2n // 288 bits are 58 letters of five
  let out = ''
  for (let i = 0; i < 58; i++, n >>= 5n) out = 'abcdefghijklmnopqrstuvwxyz234567'[Number(n & 31n)] + out
  return `b${out}`
}

await group('the pictures the worker keeps', async () => {
  ok(cidOf('hello world') === 'bafkreifzjut3te2nhyekklss27nh3k72ysco7y32koao5eei66wof36n5e', 'a cid is worked out as everyone does')
  const photo = Buffer.from('a photo of the harbour')
  const cid = cidOf(photo)
  const at = (c = cid, { host = 'https://host.example', did = MIRA } = {}) => `${host}${BLOB}?did=${encodeURIComponent(did)}&cid=${c}`
  const IMG = { mode: 'no-cors', destination: 'image' }
  /** A worker in use, its server's answer to a picture in `w.says`. */
  const inUse = (says = { type: 'image/jpeg', body: photo }) => {
    const w = workerOf(one, { over: (file, r) => (typeof w.says === 'function' ? w.says(r) : w.says) })
    w.says = says
    return w
  }
  /** What an <img> gets: `{ status, type, text }`, 'left' where the worker leaves it to the browser, 'nothing' when it fails. */
  const look = async (w, url = at(), more = {}) => {
    const fire = () => w.fire('fetch', { request: { url, method: 'GET', headers: new Headers(more.with), ...IMG, ...more } }).then((r) => r || 'left', () => 'nothing')
    let answer = await fire()
    if (answer.status === 302 && answer.headers.get('location') === url) {
      // The browser sent there itself: it asks the worker again, which leaves it.
      answer = await fire()
      if (answer === 'left') answer = await w.ask(new Request(url, { mode: 'no-cors' })).catch(() => 'nothing')
    }
    const out = typeof answer === 'string' ? answer : { status: answer.status, type: answer.headers.get('content-type'), text: Buffer.from(await answer.arrayBuffer()).toString() }
    await w.settle()
    return out
  }
  const held = (w) => [...(w.caches.all.get(PICTURES)?.keys() || [])]
  const SHOWN = JSON.stringify({ status: 200, type: 'image/jpeg', text: String(photo) })
  const isShown = (x) => JSON.stringify(x) === SHOWN

  let w = inUse()
  ok(isShown(await look(w)) && w.asked.length === 1 && w.asked[0].mode === 'cors' && w.asked[0].credentials === 'omit', `one is fetched, with nothing that signs in: ${JSON.stringify(w.asked)}`)
  ok(held(w).join() === `${SITE}${BLOB}?did=${encodeURIComponent(MIRA)}&cid=${cid}`, `and kept under whose it is and which: ${held(w)}`)
  ok([...w.caches.all.get(PICTURES).values()][0].headers.map(([k]) => k).sort().join() === 'content-type,x-fetched,x-size,x-used', 'with none of the host’s other headers')
  ok(isShown(await look(w)) && isShown(await look(w, at(cid, { host: 'https://moved.example' }))) && isShown(await look(w, `https://host.example${BLOB}?cid=${cid}&did=${MIRA}`)) && w.asked.length === 1, 'looked at again it asks for nothing, whatever host has it and however it is written')
  w.says = { error: true }
  ok(isShown(await look(w)) && (await look(w, at(cidOf('another')))) === 'nothing', 'offline it is shown, and one that isn’t here isn’t')

  // What the page is given and what is kept of it.
  const other = Buffer.from('a photo of something else')
  const big = Buffer.alloc(2_000_001, 7)
  for (const [what, says, url, status = 200] of [
    ['a page in place of a picture', { type: 'text/html', body: photo }],
    ['a picture taken down', { status: 400, type: 'application/json', body: '{}' }, at(), 400],
    ['an answer the host says not to store', { type: 'image/jpeg', body: photo, headers: { 'cache-control': 'private, no-store' } }],
    ['a picture that isn’t the one it is called', { type: 'image/jpeg', body: other }],
    ['one over 2 MB that says so', { type: 'image/png', body: big, headers: { 'content-length': String(big.length) } }, at(cidOf(big))],
    ['and one that doesn’t', { type: 'image/png', body: big }, at(cidOf(big))],
  ]) {
    w = inUse(says)
    const got = await look(w, url)
    ok(got.status === status && got.text === String(says.body) && !held(w).length && w.asked.length === 1, `${what} is handed on as it is, and not kept`)
  }
  for (const [what, says] of [
    ['one behind a redirect to an address good for a minute', { type: 'image/jpeg', body: photo, redirected: true, headers: { 'cache-control': 'private' } }],
    ['one the host calls private', { type: 'image/jpeg', body: photo, headers: { 'cache-control': 'private, max-age=0' } }],
  ]) {
    w = inUse(says)
    await look(w)
    ok(held(w).length === 1, `${what} is kept`)
  }
  w = inUse({ type: 'image/jpeg', body: photo, noCors: true })
  ok(isShown(await look(w)) && w.asked.map((a) => a.mode).join() === 'cors,no-cors' && !held(w).length, `a host that won’t have CORS: the browser is sent there, and it is shown and not kept: ${w.asked.map((a) => a.mode)}`)
  // One that never ends, and says nothing of it.
  let sent = 0
  w = inUse((r) => ({
    type: 'image/jpeg',
    body: new ReadableStream({ pull: (c) => (r.signal.aborted || sent > 20e6 ? c.close() : (c.enqueue(new Uint8Array(65536)), void (sent += 65536))) }),
  }))
  const endless = await w.fire('fetch', { request: { url: at(), method: 'GET', headers: new Headers(), ...IMG } })
  await w.settle()
  ok(endless.status === 200 && sent < 2.5e6 && !held(w).length, `one that never ends is read no further than what is kept: ${sent}`)
  await endless.body.cancel()
  const gone = new AbortController()
  w = inUse({ error: true })
  const left = look(w, at(), { signal: gone.signal })
  gone.abort()
  ok((await left) === 'nothing' && w.asked.length === 1, 'one the page has gone on without is nobody’s to ask for again')
  w.says = { type: 'image/jpeg', body: photo }
  ok(isShown(await look(w)) && held(w).length === 1, 'and the next look at it keeps it')

  // Everything else goes by.
  w = inUse()
  for (const [what, url, more] of [
    ['the app’s own read of its bytes', at(), { destination: '', mode: 'cors' }],
    ['a part of one', at(), { with: { range: 'bytes=0-1' } }],
    ['one that signs in', at(), { with: { authorization: 'DPoP x' } }],
    ['a video', at(), { destination: 'video' }],
    ['a write', at(), { method: 'POST' }],
    ['a picture in a space', `https://host.example/xrpc/com.atproto.space.getBlob?space=x&did=${MIRA}&cid=${cid}`, {}],
    ['one through the backend', `https://backend.example/groups/blob?did=${MIRA}&cid=${cid}`, {}],
    ['a picture of another kind', `https://cdn.example/x.jpg?from=${BLOB}&did=${MIRA}&cid=${cid}`, {}],
    ['no cid', `https://host.example${BLOB}?did=${MIRA}`, {}],
    ['the app’s own', '/pwa-192.png?x', {}],
  ]) ok((await look(w, new URL(url, SITE).href, more)) === 'left' && !held(w).length, `${what} is left alone`)
  ok(!w.asked.length, 'and nothing was asked for them')

  // A new build waits for this worker to have nothing to do.
  w = inUse({ never: true })
  const given = w.fire('fetch', { request: { url: at(), method: 'GET', headers: new Headers(), ...IMG } })
  await new Promise((r) => setTimeout(r, 300))
  w.self.registration.waiting = {}
  const back = await Promise.race([given, new Promise((r) => setTimeout(r, 2000))])
  ok(back?.status === 302 && back.headers.get('location') === at(), `one whose host hasn’t answered is given back to the browser then: ${back?.status}`)
  const busy = () => Promise.race([w.settle().then(() => 'free'), new Promise((r) => setTimeout(r, 200, 'busy'))])
  ok((await busy()) === 'busy', 'this worker has something to do until it is asked for that one again')
  ok((await look(w)) === 'left' && w.asked.length === 1 && (await busy()) === 'free', 'and that goes by, and it has nothing more to do')
  // One that stops half way keeps it busy just the same. The worker's own 2 s are real here.
  for (const [what, says] of [['kept', {}], ['not kept', { headers: { 'cache-control': 'no-store' } }]]) {
    let cut = null
    w = inUse((r) => ({
      type: 'image/jpeg',
      body: new ReadableStream({ start: (c) => (c.enqueue(new Uint8Array(photo)), r.signal.addEventListener('abort', () => ((cut ??= Date.now()), c.error(r.signal.reason)))) }),
      ...says,
    }))
    const half = await w.fire('fetch', { request: { url: at(), method: 'GET', headers: new Headers(), ...IMG } })
    await new Promise((r) => setTimeout(r, 2600))
    ok(half.status === 200 && !cut, `one that stops half way, to be ${what}, is waited for while nothing waits for this worker`)
    w.self.registration.waiting = {}
    const since = Date.now()
    const ended = await Promise.race([Promise.all([half.arrayBuffer().catch(() => 'cut'), w.settle()]), new Promise((r) => setTimeout(r, 4000, ['still coming']))])
    ok(ended[0] === 'cut' && cut - since > 1500 && !held(w).length, `and cut short once a build has waited 2 s: ${ended[0]}, ${cut && cut - since} ms`)
  }

  // 30 days from when it was fetched, used or not.
  w = inUse()
  await look(w)
  w.ahead = 29 * DAY
  ok(isShown(await look(w)) && w.asked.length === 1, 'after 29 days it is still shown')
  w.ahead = 31 * DAY
  w.says = { status: 400, type: 'application/json', body: '{}' }
  ok((await look(w)).status === 400 && w.asked.length === 2 && !held(w).length, 'after 31 the host is asked again, and one it has taken down is gone')
  ok(w.asked.map((a) => a.cache).join() === 'default,no-cache', `the host itself, not what the browser kept of its answer: ${w.asked.map((a) => a.cache)}`)
  w = inUse()
  await look(w)
  w.ahead = -2 * DAY
  await look(w)
  ok(w.asked.length === 2, 'and a clock put back doesn’t keep one for longer')

  // How many: the ones not looked at for longest go first.
  const nth = (i) => Buffer.from(`photo ${i}`)
  w = inUse((r) => ({ type: 'image/png', body: nth(new URL(r.url).searchParams.get('n')) }))
  const see = (i) => look(w, `${at(cidOf(nth(i)))}&n=${i}`)
  const has = (i) => held(w).some((k) => k.endsWith(cidOf(nth(i))))
  for (let i = 0; i < 150; i++) await see(i)
  w.ahead = DAY
  for (let i = 0; i < 10; i++) await see(i)
  for (let i = 150; i < 400; i++) await see(i)
  ok(held(w).length >= 190 && held(w).length <= 221, `about two hundred at most: ${held(w).length}`)
  ok(w.caches.read.length > 200 && w.caches.read.every((r) => r.bodyUsed), 'none of those counted is held on to, which would keep its room once it is deleted')
  ok(has(399) && has(250) && !has(20) && !has(149), 'the last ones looked at are there, and the first ones not')
  w = inUse((r) => ({ type: 'image/png', body: nth(new URL(r.url).searchParams.get('n')) }))
  for (let i = 0; i < 190; i++) await see(i)
  w.ahead = DAY
  for (let i = 0; i < 10; i++) await see(i)
  w.ahead = 2 * DAY
  for (let i = 190; i < 260; i++) await see(i)
  ok([...Array(10).keys()].every(has) && !has(10) && !has(30), 'and one looked at since outlives those that weren’t')
  const heavy = (i) => Buffer.alloc(1_900_000, i + 1)
  w = inUse((r) => ({ type: 'image/png', body: heavy(+new URL(r.url).searchParams.get('n')) }))
  for (let i = 0; i < 40; i++) await look(w, `${at(cidOf(heavy(i)))}&n=${i}`)
  const bytes = [...w.caches.all.get(PICTURES).values()].reduce((n, v) => n + v.body.length, 0)
  ok(bytes > 40e6 && bytes <= 57e6, `about 50 MB at most: ${Math.round(bytes / 1e6)}`)

  // Another build, and no room.
  const caches = await device()
  w = workerOf(one, { caches, over: () => ({ type: 'image/jpeg', body: photo }) })
  await look(w)
  w = workerOf(three, { caches })
  await w.installs()
  await w.fire('activate')
  ok(held(w).length === 1, 'another build finds them where they were')
  w = workerOf(three, { caches: await device().then(async (c) => (await look(workerOf(one, { caches: c, over: () => ({ type: 'image/jpeg', body: photo }) })), c)) })
  w.ahead = 40 * DAY
  await w.installs()
  ok(!held(w).length, 'and lets go of the old ones as it installs')
  const before = workerOf(one, { caches }).kept().size
  caches.full = (url) => url.includes('getBlob')
  w = workerOf(one, { caches, over: () => ({ type: 'image/png', body: other }) })
  const shown = await look(w, at(cidOf(other)))
  ok(shown.text === String(other) && !caches.all.has(PICTURES) && w.kept().size === before, 'with no room it is shown, every picture goes, and the app’s own files stay')
  caches.full = null
  caches.open = async () => {
    throw new Error('No cache')
  }
  ok((await look(w, at(cidOf(other)))).text === String(other), 'a cache that can’t be opened is nothing to the page')

  // One on its way as they all go (a sign-out).
  w = inUse()
  let arrive
  const waits = new Promise((done) => (arrive = done))
  const seen = w.fire('fetch', { request: { url: at(), method: 'GET', headers: new Headers(), ...IMG } })
  await tick(3)
  await w.caches.delete(PICTURES)
  arrive()
  await Promise.all([waits, seen])
  await w.settle()
  ok(w.asked.length === 1 && !w.caches.all.has(PICTURES), 'one on its way as they go goes with them')

  // The page's side of it (utils/keptPictures.js).
  w = inUse()
  await look(w)
  const was = Object.getOwnPropertyDescriptor(globalThis, 'navigator')
  Object.defineProperty(globalThis, 'caches', { value: w.caches, configurable: true })
  const controlled = (controller) => Object.defineProperty(globalThis, 'navigator', { value: { serviceWorker: { controller } }, configurable: true })
  try {
    const K = await import(pathToFileURL(path.join(ROOT, 'src/utils/keptPictures.js')).href)
    controlled({})
    const url = await K.keptPictureUrl(MIRA, cid)
    w.says = { error: true }
    ok(url?.startsWith('/') && isShown(await look(w, new URL(url, SITE).href)), `the page finds one that is here, and the worker shows it: ${url}`)
    ok((await K.keptPictureUrl(MIRA, cidOf('another'))) === null, 'and not one that isn’t')
    controlled(null)
    ok((await K.keptPictureUrl(MIRA, cid)) === null, 'nor any on a page no worker answers')
    controlled({})
    ok((await K.makeRoom()) === true && !w.caches.all.has(PICTURES) && (await K.makeRoom()) === false, 'they make room for something else, once')
    ok((await K.keptPictureUrl(MIRA, cid)) === null && !w.caches.all.has(PICTURES), 'and looking for one makes no cache')
    w.says = { type: 'image/jpeg', body: photo }
    await look(w)
    await K.makeRoomForBuild()
    ok(held(w).length === 1, 'a build that failed for another reason leaves them, and nothing beside them')
    w.caches.full = (u) => u.endsWith('/room')
    await K.makeRoomForBuild()
    ok(!w.caches.all.has(PICTURES), 'and one there was no room for has them go')
    w.caches.full = null
    await look(w)
    ok((await K.forgetPictures()) === true && !w.caches.all.has(PICTURES), 'an account leaving the device has all of them go')
    w.caches.delete = async () => false
    await look(w)
    ok((await K.forgetPictures()) === false, 'and it is said when they won’t')
  } finally {
    delete globalThis.caches
    Object.defineProperty(globalThis, 'navigator', was)
  }
})

await group('getVersionInfo', async () => {
  const { getVersionInfo } = await import(pathToFileURL(path.join(ROOT, 'src/utils/versionService.js')).href)
  const info = (page) => {
    const meta = page?.match(/<meta name="app-build" content="([^"]*)"/)
    globalThis.document = { querySelector: (q) => (q === 'meta[name="app-build"]' && meta ? { getAttribute: () => meta[1] } : null) }
    try {
      return getVersionInfo()
    } finally {
      delete globalThis.document
    }
  }
  const [a, b] = [info(one.page), info(two.page)]
  ok(a.commit === '1111111' && b.commit === '2222222', `reads the commit: ${a.commit}, ${b.commit}`)
  const age = (Date.now() - a.buildTime) / 1000
  ok(a.buildTime < b.buildTime && age > 0 && age < 300, `and the build's time: ${a.buildTime?.toISOString()}`)
  const none = [info(read('index.html')), info(''), getVersionInfo()]
  ok(none.every((v) => v.commit === 'dev' && v.buildTime === null), 'a page with no stamp, or no page at all, is dev with no date')
  ok(/content="%APP_BUILD%"/.test(read('index.html')), 'index.html has its place')
})

if (failures.length) {
  console.error(failures.map((f) => `FAIL ${f}`).join('\n'))
  console.error(`\ncheck-build: ${failures.length} failed, ${passed} passed`)
  process.exit(1)
}
console.log(`check-build: ${passed} checks passed`)
