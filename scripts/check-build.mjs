#!/usr/bin/env node
// Checks what a deploy costs the people who already have the app. They fetch
// every file whose precache entry changed, one after another, behind the boot
// screen (utils/updateGate.js), so a build must not change a file it has no
// reason to.
//
//   vite.config.js    builds into a temp folder, never into dist/: the same
//                     code with another commit and time is the same files but
//                     index.html (and sw.js, which lists them); an edit to
//                     one screen, one that takes something new from the
//                     entry, changes that screen's file and the entry and no
//                     other; and every file the service worker takes as fixed
//                     has its hash in its name, so a change always reaches
//                     the people who have the app; and the entry, whose name
//                     is the same in every build, is listed with its hash
//                     And the line it writes into index.html: the files of
//                     the screen a visitor arrives at, the landing's at / with
//                     nobody signed in, a public page's where the script above
//                     it names one, and nowhere else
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
