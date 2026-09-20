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
        // Multitrack day paper (--pa in public/theme.css) — the :root
        // default before initTheme runs; index.html's pre-paint script and
        // utils/theme.js repaint the live theme-color meta per mode. Keep
        // these two literals in step with those three places.
        theme_color: '#ECEBE6',
        background_color: '#ECEBE6',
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
        // Archivo + Archivo Narrow come from Google Fonts (index.html), so
        // they are not in the precache glob. CacheFirst for a year: the
        // stylesheet and the woff2 files never change under a given URL, and
        // after one online visit the app's type works offline. The system
        // stack stands in before the first fetch (display=swap).
        runtimeCaching: [
          {
            urlPattern: /^https:\/\/fonts\.googleapis\.com\/.*/i,
            handler: 'CacheFirst',
            options: {
              cacheName: 'google-fonts-stylesheets',
              expiration: { maxEntries: 10, maxAgeSeconds: 60 * 60 * 24 * 365 },
              cacheableResponse: { statuses: [0, 200] },
            },
          },
          {
            urlPattern: /^https:\/\/fonts\.gstatic\.com\/.*/i,
            handler: 'CacheFirst',
            options: {
              cacheName: 'google-fonts-webfonts',
              expiration: { maxEntries: 20, maxAgeSeconds: 60 * 60 * 24 * 365 },
              cacheableResponse: { statuses: [0, 200] },
            },
          },
        ],
      },
    }),
  ],
  server: { port: 3000, host: true },
  preview: { port: 3000 },
})
