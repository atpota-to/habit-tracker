import { defineConfig } from 'vite'
import react from '@vitejs/plugin-react'
import { VitePWA } from 'vite-plugin-pwa'
import { readFileSync } from 'node:fs'
import { execSync } from 'node:child_process'

const pkg = JSON.parse(readFileSync(new URL('./package.json', import.meta.url)))

// Build-time stamp so the app knows exactly which deploy it's running (shown in
// Settings; the auto-refresh itself keys off the service worker, not this). On
// Vercel the commit comes from the env; locally we shell out to git; either can
// fail harmlessly and fall back to 'dev'.
function buildInfo() {
  let commit = process.env.VERCEL_GIT_COMMIT_SHA || ''
  if (!commit) {
    try {
      commit = execSync('git rev-parse HEAD', { encoding: 'utf8' }).trim()
    } catch {
      commit = ''
    }
  }
  return {
    __COMMIT_SHORT__: JSON.stringify(commit ? commit.slice(0, 7) : 'dev'),
    __BUILD_TIMESTAMP__: JSON.stringify(String(Math.floor(Date.now() / 1000))),
  }
}

// https://vitejs.dev/config/
export default defineConfig({
  define: {
    __APP_VERSION__: JSON.stringify(pkg.version),
    ...buildInfo(),
  },
  plugins: [
    react(),
    VitePWA({
      registerType: 'autoUpdate',
      includeAssets: ['favicon.svg', 'apple-touch-icon.png'],
      manifest: {
        name: 'tracker: habits, goals, and data',
        short_name: 'tracker',
        description: 'Track habits, goals, and data on the AT Protocol. Works offline.',
        // The light page colour (--page in src/ui/tokens.css): one static
        // value for the splash and the install sheet. index.html's two
        // theme-color metas and src/app/theme.js paint the live bar per theme;
        // P7.2 finishes the manifest's colours and icons.
        theme_color: '#FFFFFF',
        background_color: '#FFFFFF',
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
        navigateFallback: '/index.html',
        cleanupOutdatedCaches: true,
        // A freshly-deployed worker activates and claims clients immediately;
        // versionService then reloads the page so the new build is applied.
        skipWaiting: true,
        clientsClaim: true,
        maximumFileSizeToCacheInBytes: 8 * 1024 * 1024,
        // Check-in reminders (P6.3): the push and notificationclick handlers,
        // a plain script in public/ the generated worker imports.
        importScripts: ['sw-push.js'],
        // The web fonts are self-hosted (src/ui/fonts.css, @fontsource): their
        // woff2 files are build assets, so the precache glob above already
        // carries them and the type works offline with no runtime caching.
        //
        // The share route (/s, api/share.js) and the API are server responses,
        // never the app shell: without this an installed PWA answers /s from
        // the cache and its `to` redirect is lost (data-map §5.5). Workbox
        // tests these against the path and query.
        navigateFallbackDenylist: [/^\/s(?:[?#]|$)/, /^\/api\//],
      },
    }),
  ],
  server: { port: 3000, host: true },
  preview: { port: 3000 },
})
