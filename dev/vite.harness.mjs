// Screenshot harness: the REAL app, with only auth stubbed and the store fed a
// seeded localStorage snapshot. Nothing under src/ is modified.
//
//   npx vite --config dev/vite.harness.mjs
//   http://127.0.0.1:5310/insights?mode=light&hand=left
//
// Any navigation path serves dev/harness.html, so BrowserRouter resolves the
// real route while the seed script still runs before the app boots.
import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { readFileSync } from 'node:fs'
import { fileURLToPath } from 'node:url'
const r = (p) => fileURLToPath(new URL(p, import.meta.url))

const serveHarnessEverywhere = {
  name: 'harness-fallback',
  configureServer(server) {
    server.middlewares.use(async (req, res, next) => {
      const url = (req.url || '').split('?')[0]
      const isAsset = /\.[a-z0-9]+$/i.test(url) || url.startsWith('/@') || url.startsWith('/node_modules') || url.startsWith('/src/') || url.startsWith('/dev/')
      if (isAsset || !(req.headers.accept || '').includes('text/html')) return next()
      const html = await server.transformIndexHtml(req.url, readFileSync(r('./harness.html'), 'utf8'), req.url)
      res.setHeader('Content-Type', 'text/html')
      res.end(html)
    })
  },
}

export default defineConfig({
  root: r('..'),
  plugins: [react(), serveHarnessEverywhere],
  server: { port: 5310, host: '127.0.0.1', open: false },
  resolve: { alias: [{ find: /.*\/hooks\/useAuth\.js$/, replacement: r('./authStub.js') }] },
})
