#!/usr/bin/env node
// A static server for a production build, answering as the hosting does
// (vercel.json): a missing file under /assets/ is a 404 that carries the same
// max-age as the file would, and every other address is the app's page. For
// running the harness against a real build (PREVIEW_URL), where the dev server
// can't show what a deploy does to a page: hashed chunks, each with its
// stylesheets, loaded by the build's own loader.
//
//   VITE_USE_BACKEND_OAUTH=true VITE_BACKEND_URL=http://127.0.0.1:4317/__bff \
//   VITE_APP_URL=http://127.0.0.1:4317 npx vite build --outDir /tmp/built
//   node scripts/preview/serve-built.mjs /tmp/built --fail 'NewArea-.*\.css$' --mode kept &
//   PREVIEW_URL=http://127.0.0.1:4317 node scripts/preview/shoot.mjs /trackers/board
//
//   --port <n>        4317
//   --fail <regex>    files under /assets/ whose path matches fail
//   --mode gone       with a 404 every time: the server no longer has the file
//                     (the default)
//   --mode kept       the server has the file and the browser kept a 404 for
//                     it: a link or an import is answered 404 until a fetch()
//                     has asked for the file, which is what `cache: 'reload'`
//                     replaces in a real cache. (The harness intercepts
//                     requests, which turns the browser's own cache off, so
//                     the kept answer is played here.)
//   --times <n>       only the first n matching requests fail
//   --page <build>    the page is this other build's, and so are the files under
//                     /assets/ that the one served hasn't got: an older page
//                     running newer code, which is what a service worker that
//                     takes over between the two leaves (data-map §5.5)
//
// GET /__fault answers { hits: [{ path, failed, dest }] }, what was asked for
// among the failing files; /__fault?clear=1 forgets it, /__fault?times=<n>
// sets how many more fail.
import { createServer } from 'node:http'
import { readFile } from 'node:fs/promises'
import { extname, join, normalize } from 'node:path'

const args = process.argv.slice(2)
const flag = (name, fallback) => (args.includes(name) ? args[args.indexOf(name) + 1] : fallback)
const root = args[0]
if (!root || root.startsWith('--')) {
  console.error('usage: serve-built.mjs <build folder> [--port n] [--fail regex] [--mode gone|kept] [--times n] [--page <build folder>]')
  process.exit(2)
}
const port = Number(flag('--port', '4317'))
const fail = flag('--fail', null) ? new RegExp(flag('--fail')) : null
const mode = flag('--mode', 'gone')
const pageOf = flag('--page', root)
let left = flag('--times', null) === null ? Infinity : Number(flag('--times'))
const hits = []
const asked = new Set()

const TYPES = {
  '.html': 'text/html; charset=utf-8',
  '.js': 'application/javascript; charset=utf-8',
  '.css': 'text/css; charset=utf-8',
  '.svg': 'image/svg+xml',
  '.png': 'image/png',
  '.woff2': 'font/woff2',
  '.webmanifest': 'application/manifest+json',
}
const ASSET = { 'cache-control': 'public, max-age=600' }
const PAGE = { 'cache-control': 'public, max-age=0, must-revalidate' }
const missing = (res, headers = {}) => res.writeHead(404, { ...headers, 'content-type': 'text/plain' }).end('Not found')

createServer(async (req, res) => {
  const url = new URL(req.url, 'http://localhost')
  if (url.pathname === '/__fault') {
    if (url.searchParams.has('times')) left = Number(url.searchParams.get('times'))
    if (url.searchParams.has('clear')) {
      hits.length = 0
      asked.clear()
    }
    return res.writeHead(200, { 'content-type': 'application/json' }).end(JSON.stringify({ hits }))
  }
  const path = normalize(url.pathname)
  // Vercel's own scripts (Web Analytics) are not part of a build.
  if (path.startsWith('/_vercel/')) return missing(res)
  const asset = path.startsWith('/assets/')
  if (asset && fail?.test(path)) {
    const dest = req.headers['sec-fetch-dest'] || ''
    if (mode === 'kept' && dest === 'empty') asked.add(path)
    const failed = left > 0 && !(mode === 'kept' && asked.has(path))
    hits.push({ path: path + url.search, failed, dest })
    if (failed) {
      left -= 1
      return missing(res, ASSET)
    }
  }
  try {
    const body = await readFile(join(path === '/index.html' ? pageOf : root, path)).catch((e) => (asset && pageOf !== root ? readFile(join(pageOf, path)) : Promise.reject(e)))
    res.writeHead(200, { ...(asset ? ASSET : PAGE), 'content-type': TYPES[extname(path)] || 'application/octet-stream' }).end(body)
  } catch {
    if (asset) return missing(res, ASSET)
    res.writeHead(200, { ...PAGE, 'content-type': TYPES['.html'] }).end(await readFile(join(pageOf, 'index.html')))
  }
}).listen(port, '127.0.0.1', () => console.log(`serving ${root} at http://127.0.0.1:${port}`))
