import { defineConfig, transformWithEsbuild } from 'vite'
import react from '@vitejs/plugin-react'
import { VitePWA } from 'vite-plugin-pwa'
import { readFileSync, writeFileSync } from 'node:fs'
import { execSync } from 'node:child_process'
import { createHash } from 'node:crypto'
import { resolve } from 'node:path'
import { APP_NAME, APP_SHORT_NAME, APP_DESCRIPTION, APP_ORIGIN } from './src/constants/app.js'
import { splashMarkup } from './src/app/splash.js'

const pkg = JSON.parse(readFileSync(new URL('./package.json', import.meta.url)))

// Which deploy this is, for Settings' version row: the commit's first seven
// characters and the build's time in seconds. On Vercel the commit comes from
// the env; locally we shell out to git; either can fail harmlessly and fall
// back to 'dev'. It goes into index.html alone (a meta tag that
// utils/versionService.js reads), never into the code: a stamp in the code
// would make every build a new one, and everyone who has the app would fetch
// it again for a merge that changed nothing in it (scripts/check-build.mjs).
function buildStamp() {
  let commit = process.env.VERCEL_GIT_COMMIT_SHA || ''
  if (!commit) {
    try {
      commit = execSync('git rev-parse HEAD', { encoding: 'utf8' }).trim()
    } catch {
      commit = ''
    }
  }
  return `${commit ? commit.slice(0, 7) : 'dev'} ${Math.floor(Date.now() / 1000)}`
}

// Which drawing the tab's icon is. Browsers keep an icon by its address, for a
// week or more, so index.html's links carry this: a new drawing is a new
// address, and a build that leaves it alone changes nothing.
const iconMark = () => createHash('sha256').update(readFileSync(new URL('./public/favicon.svg', import.meta.url))).digest('hex').slice(0, 8)

// index.html can't import, so its <title>, apple-mobile-web-app-title,
// description and default link-preview tags say %APP_NAME%, %APP_DESCRIPTION%
// and %APP_ORIGIN%, and this fills them in from src/constants/app.js in dev
// and in the build (the origin from VITE_APP_URL where a build sets one), with
// %APP_BUILD% from buildStamp and %APP_ICON% from iconMark. It runs before
// Vite's own %ENV% replacement, which leaves names it doesn't know alone.
function appWords() {
  const origin = String(process.env.VITE_APP_URL || APP_ORIGIN).replace(/\/+$/, '')
  const words = { APP_NAME, APP_DESCRIPTION, APP_ORIGIN: origin, APP_BUILD: buildStamp(), APP_ICON: iconMark() }
  const esc = (v) => String(v).replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
  return {
    name: 'app-words',
    transformIndexHtml: {
      order: 'pre',
      handler: (html) => html.replace(/%(APP_NAME|APP_DESCRIPTION|APP_ORIGIN|APP_BUILD|APP_ICON)%/g, (_, key) => esc(words[key])),
    },
  }
}

// A screen's code is a file of its own, which the browser only hears of once
// the entry has come and run. So the build writes the files of the screens a
// visitor arrives at into the page, with a line that asks for the one the
// address draws beside the entry:
//   /                 the landing, on a device no session is known on
//                     (hooks/useAuth.js's SESSION_HINT, which decides nothing
//                     but how loading looks), and not on the way back from
//                     signing in
//   a public page     the screen src/app/earlyReads.js's script above it names,
//                     which it does only on a device that has had no account.
//                     Its index (the AppView) is another host, so the page
//                     also starts connecting to it
// Every other address and everyone signed in gets nothing from it. Vite finds
// the scripts' links in the page when the screen is imported and adds only its
// stylesheets, which are here by then.
const AHEAD = {
  landing: 'src/screens/landing/Landing.jsx',
  tracker: 'src/screens/tracker/Tracker.jsx',
  challenge: 'src/screens/challenge/Challenge.jsx',
  activity: 'src/screens/friends/Activity.jsx',
  profile: 'src/screens/profile/Profile.jsx',
}
const AHEAD_SLOT = '<!--screen-ahead-->'
function screenAhead() {
  let index = ''
  return {
    name: 'screen-ahead',
    apply: 'build',
    configResolved(c) {
      try {
        index = new URL(c.env.VITE_SUPABASE_URL.trim()).origin
      } catch {
        index = ''
      }
    },
    transformIndexHtml: {
      order: 'post',
      handler(html, { bundle }) {
        const chunks = Object.values(bundle || {}).filter((f) => f.type === 'chunk')
        const all = [] // each file once: many are several screens'
        const at = (f) => (all.includes(f) ? all.indexOf(f) : all.push(f) - 1)
        const screens = {}
        for (const [page, file] of Object.entries(AHEAD)) {
          const screen = chunks.find((f) => f.facadeModuleId?.endsWith(`/${file}`))
          if (!screen) throw new Error(`screen-ahead: ${file} is not a file of its own in this build`)
          const files = new Set()
          const styles = new Set()
          const visit = (chunk) => {
            if (!chunk || chunk.isEntry || files.has(chunk.fileName)) return
            files.add(chunk.fileName)
            for (const css of chunk.viteMetadata?.importedCss || []) styles.add(css)
            for (const name of chunk.imports) visit(bundle[name])
          }
          visit(screen)
          screens[page] = [...files, ...styles].map((f) => at(f.replace(/^assets\//, '')))
        }
        const script = `(function(){try{var p=window.__early?__early.page:location.pathname==='/'&&!/[?&]session=/.test(location.search)&&localStorage.getItem('tracker-had-session')!=='1'&&'landing',f=${JSON.stringify(all)},s=${JSON.stringify(screens)}[p],a=function(r,h,c){var l=document.createElement('link');l.rel=r;if(c)l.as='style';l.crossOrigin='';l.href=h;document.head.appendChild(l)};if(!s)return;${index ? `if(p!=='landing')a('preconnect',${JSON.stringify(index)});` : ''}s.forEach(function(i){var c=/css$/.test(f[i]);a(c?'preload':'modulepreload','/assets/'+f[i],c)})}catch(e){}})();`
        if (!html.includes(AHEAD_SLOT)) throw new Error('screen-ahead: index.html has no place for it')
        return html.replace(AHEAD_SLOT, () => `<script>${script}</script>`)
      },
    },
  }
}

// A file's name has to say what is in it: the service worker and the browser
// keep a file under /assets/ by its name alone, and never look again. Vite
// breaks that for one kind. A chunk that loads another one lazily lists the
// files that will need, and the list is written after the chunk has its name. A
// name in it that changes renames the chunk too, by way of what it imports, but
// not past the entry, whose name never changes (entryFileNames, below). So the
// list could name the page's own stylesheet, and a change to that left the chunk
// its name with other bytes in it: a device with the app kept the old ones, and
// asked for a stylesheet that was gone from then on, at every launch.
//
// The entry's files are on any page that is running, so nothing has to ask for
// them: wherever such a list names one, this writes the entry instead, which
// the page has by then too. `augmentChunkHash` gave those chunks a new name
// once (2027-01-01), for the devices that hold one of them as it was.
// scripts/check-build.mjs builds twice, with the stylesheet changed.
const FILES_LISTED = /(__vite__mapDeps=\(i,m=__vite__mapDeps,d=\(m\.f\|\|\(m\.f=)(\[[^\]]*\])/
function namesHold() {
  return {
    name: 'names-hold',
    apply: 'build',
    augmentChunkHash: (chunk) => (!chunk.isEntry && chunk.dynamicImports.length ? 'the entry’s files unnamed' : undefined),
    generateBundle: {
      order: 'post',
      handler(_, bundle) {
        const chunks = Object.values(bundle).filter((f) => f.type === 'chunk')
        const entry = chunks.find((f) => f.isEntry)
        const onThePage = new Set()
        const visit = (chunk) => {
          if (!chunk || onThePage.has(chunk.fileName)) return
          onThePage.add(chunk.fileName)
          for (const css of chunk.viteMetadata?.importedCss || []) onThePage.add(css)
          for (const name of chunk.imports) visit(bundle[name])
        }
        visit(entry)
        for (const chunk of chunks) {
          if (chunk.isEntry || !chunk.dynamicImports.length) continue
          if (chunk.code.includes('__VITE_PRELOAD__')) throw new Error(`names-hold: ${chunk.fileName} has no list yet`)
          chunk.code = chunk.code.replace(FILES_LISTED, (all, before, list) => before + JSON.stringify(JSON.parse(list).map((f) => (onThePage.has(f) ? entry.fileName : f))))
          const still = [...onThePage].filter((f) => f.endsWith('.css') && chunk.code.includes(f))
          if (still.length) throw new Error(`names-hold: ${chunk.fileName} still names ${still}`)
        }
      },
    },
  }
}

// The page and the entry can be of two builds: the service worker that answers
// the one may have given way to the next by the time the other is asked for.
// The page names its stylesheet by its hash and the entry has one name in every
// build, so the new code then runs over the old styles, and nothing says so.
// So the entry carries the name of the stylesheet made with it, and puts that
// one in the page when it isn't there (src/utils/chunkFiles.js#pageStyles).
// The name is written in after the stylesheet has it, which changes the entry
// whenever the stylesheet does: it is listed with its revision, so a device
// hears of that, and it changes with nearly every deploy as it is.
const OWN_STYLES = '%OWN_STYLES%'
function ownStyles() {
  return {
    name: 'own-styles',
    config: (_, { command }) => ({ define: { __OWN_STYLES__: JSON.stringify(command === 'build' ? OWN_STYLES : '') } }),
    generateBundle: {
      order: 'post',
      handler(_, bundle) {
        const entry = Object.values(bundle).find((f) => f.type === 'chunk' && f.isEntry)
        const styles = [...(entry?.viteMetadata?.importedCss || [])]
        if (styles.length !== 1) throw new Error(`own-styles: the entry has ${styles.length} stylesheets, not one`)
        if (!entry.code.includes(OWN_STYLES)) throw new Error('own-styles: the entry has no place for its name')
        entry.code = entry.code.replaceAll(OWN_STYLES, `/${styles[0]}`)
      },
    },
  }
}

// The splash (the animated mark, the name, a line of words: src/ui/splash.js)
// is written into index.html where it says <!--BOOT_SPLASH-->, in dev and in
// the build, so a slow first load paints it before any of the app's code is
// here, drawn from the mark's one drawing (src/ui/brandMark.js) like every
// other form of the mark. The app then takes that node over
// (src/app/splash.js, which makes the same one where a page came without).
// In dev the styles come with the code, so there it shows no sooner than
// the app does.
const SPLASH_SLOT = '<!--BOOT_SPLASH-->'
function bootSplash() {
  return {
    name: 'boot-splash',
    transformIndexHtml: {
      order: 'pre',
      handler: (html) => html.replace(SPLASH_SLOT, () => splashMarkup()),
    },
  }
}

// The entry has one name in every build, so a worker that is installing one
// build while another goes out, or the one before is put back, would keep that
// one's file as its own; where the other has no such file the answer is the
// app's HTML, and the next launch is a blank page. So the precache names what is
// in it: a file that isn't this build's fails the install, the device stays on
// the build it has, and the next check tries again.
let outDir = 'dist'
const outDirOf = () => ({ name: 'out-dir', configResolved: (c) => void (outDir = resolve(c.root, c.build.outDir)) })
function entryAsBuilt(entries) {
  const sha = () => `sha384-${createHash('sha384').update(readFileSync(resolve(outDir, 'app.js'))).digest('base64')}`
  return { manifest: entries.map((e) => (e.url === 'app.js' ? { ...e, integrity: sha() } : e)), warnings: [] }
}

// The service worker, in one file. Workbox writes it (`workbox`, below), and what
// the app adds goes in at its top, in this order, each in a scope of its own:
// plain scripts in public/. They could be imported (importScripts), as Workbox's
// own code can, but a browser looks for a new worker by asking for it and then
// for each thing it imports, one after another, and every launch waits for that
// (utils/updateGate.js): one file is one round trip. `thisBuild` is for
// sw-install.js: the page's stamp, and the list of files, which is the one
// Workbox is given and not a copy of it.
const WORKER_PARTS = ['sw-push.js', 'sw-install.js', 'sw-pictures.js']
function oneWorker() {
  return {
    name: 'one-worker',
    apply: 'build',
    enforce: 'post',
    closeBundle: {
      order: 'post',
      sequential: true,
      async handler(error) {
        if (error) return
        const file = resolve(outDir, 'sw.js')
        const worker = readFileSync(file, 'utf8')
        const LIST = '[{url:"'
        if (worker.split(LIST).length !== 2) throw new Error('one-worker: no list of files in sw.js')
        const stamp = /<meta name="app-build" content="([^"]+)"/.exec(readFileSync(resolve(outDir, 'index.html'), 'utf8'))?.[1]
        if (!stamp) throw new Error('one-worker: index.html has no stamp')
        const parts = WORKER_PARTS.map((name) => `(function(){${readFileSync(resolve('public', name), 'utf8')}\n})();`)
        const { code } = await transformWithEsbuild(`self.thisBuild=${JSON.stringify({ stamp })};\n${parts.join('\n')}`, 'sw-parts.js', { minify: true, legalComments: 'none' })
        writeFileSync(file, code + worker.replace(LIST, () => `self.thisBuild.files=${LIST}`))
      },
    },
  }
}

// https://vitejs.dev/config/
export default defineConfig({
  define: {
    __APP_VERSION__: JSON.stringify(pkg.version),
  },
  build: {
    rollupOptions: {
      output: {
        // What one changed file costs everyone who has the app: they fetch
        // every renamed file again, a few at a time, behind the boot screen
        // (utils/updateGate.js). Nearly every chunk imports the entry, so the
        // entry keeps one name, or any change renames them all. At the root,
        // never under assets/: vite-plugin-pwa takes a name there for a
        // hashed one and would give it no revision, and updates would stop
        // reaching anyone. And exports keep their own names, since Rollup's
        // short ones (a, b, c…) are dealt out again when one is added.
        // scripts/check-build.mjs holds all three.
        entryFileNames: 'app.js',
        minifyInternalExports: false,
      },
    },
  },
  plugins: [
    react(),
    appWords(),
    screenAhead(),
    namesHold(),
    ownStyles(),
    bootSplash(),
    outDirOf(),
    VitePWA({
      registerType: 'autoUpdate',
      includeAssets: ['favicon.svg', 'apple-touch-icon.png'],
      manifest: {
        // The name is D-14's (src/constants/app.js).
        name: APP_NAME,
        short_name: APP_SHORT_NAME,
        description: APP_DESCRIPTION,
        // The splash and the window before the page paints. A manifest takes
        // one value, so it is the check-in ink (--checkin #17161D in
        // src/ui/tokens.css), not the light --page #FFFFFF. Either colour is
        // a jump on one of the two themes (ink to the white page and white to
        // the dark page #131218 are both about 18:1), so the choice is which
        // jump: a white splash on a dark device is a glare in a dark room,
        // where an ink one on a light device is a beat of the app's own dark
        // surface (the Home hero, the check-in) before white. The splash icon
        // is then the tile on its own colour, which reads as the mark's
        // sheets alone on the ink. theme_color matches it so the
        // status bar over the splash does too; once the page loads,
        // index.html's two theme-color metas and src/app/theme.js paint the
        // bar per theme.
        theme_color: '#17161D',
        background_color: '#17161D',
        display: 'standalone',
        orientation: 'portrait',
        start_url: '/',
        scope: '/',
        categories: ['productivity', 'lifestyle', 'health'],
        icons: [
          { src: '/pwa-192.png', sizes: '192x192', type: 'image/png', purpose: 'any' },
          { src: '/pwa-512.png', sizes: '512x512', type: 'image/png', purpose: 'any' },
          { src: '/pwa-maskable-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' },
        ],
      },
      workbox: {
        // Precache the app shell and serve index.html for offline navigations
        // (SPA). The app itself reads cached data from IndexedDB/localStorage.
        globPatterns: ['**/*.{js,css,html,svg,png,ico,woff2}'],
        manifestTransforms: [entryAsBuilt],
        navigateFallback: '/index.html',
        cleanupOutdatedCaches: true,
        // A freshly-deployed worker activates and claims clients immediately;
        // versionService then reloads the page so the new build is applied.
        skipWaiting: true,
        clientsClaim: true,
        maximumFileSizeToCacheInBytes: 8 * 1024 * 1024,
        // Workbox's own code goes in sw.js too, and the app's parts, which
        // oneWorker puts there, are no files for it to keep.
        inlineWorkboxRuntime: true,
        // favicon.ico is for what can't draw the SVG, so no device is made
        // to fetch it with the app.
        globIgnores: ['**/node_modules/**/*', 'favicon.ico', ...WORKER_PARTS],
        // The web fonts are self-hosted (src/ui/fonts.css, @fontsource): their
        // woff2 files are build assets, so the precache glob above already
        // carries them and the type works offline with no runtime caching.
        //
        // The share route (/s, api/share.js) and the API are server responses,
        // never the app shell: without this an installed PWA answers /s from
        // the cache and its `to` redirect is lost (data-map §5.5). Workbox
        // tests these against the path and query.
        navigateFallbackDenylist: [/^\/s(?:[?#]|$)/, /^\/api\//, /^\/\.well-known\//],
      },
    }),
    oneWorker(),
  ],
  server: { port: 3000, host: true },
  preview: { port: 3000 },
})
