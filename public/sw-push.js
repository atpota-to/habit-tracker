/*
 * Check-in reminders in the service worker (plan P6.3, docs/design/reminders.md).
 *
 * Imported into the Workbox worker vite-plugin-pwa generates (vite.config.js,
 * `workbox.importScripts`), so it runs beside the precache. Plain script, no
 * build step: it ships as is from public/.
 *
 *   push               show the reminder the backend sent (backend/lib/push-schedule.js
 *                      #reminderPayload): "Time for your evening check-in". One per
 *                      check-in (`tag`), so a second never stacks on the first.
 *   notificationclick  open /check-in/<id>: focus a window of the app that is
 *                      already open and take it there, else open one.
 *
 * The page's own subscription work (permission, subscribe, the backend) is
 * src/services/pushService.js; nothing here talks to the backend.
 */
/* eslint-env serviceworker */

// Only a path inside this app opens: never another origin.
function safePath(url) {
  try {
    const u = new URL(String(url || '/'), self.location.origin)
    return u.origin === self.location.origin ? u.pathname + u.search + u.hash : '/'
  } catch (e) {
    return '/'
  }
}

self.addEventListener('push', (event) => {
  let data = {}
  try {
    data = event.data ? event.data.json() : {}
  } catch (e) {
    data = { title: event.data ? event.data.text() : '' }
  }
  const title = typeof data.title === 'string' && data.title ? data.title : 'Time for your check-in'
  const options = {
    body: typeof data.body === 'string' ? data.body : '',
    icon: '/pwa-192.png',
    badge: '/pwa-192.png',
    tag: typeof data.tag === 'string' && data.tag ? data.tag : 'checkin',
    renotify: false,
    data: { url: safePath(data.url), checkinId: data.checkinId || null },
  }
  if (Number.isFinite(data.at)) options.timestamp = data.at
  event.waitUntil(self.registration.showNotification(title, options))
})

self.addEventListener('notificationclick', (event) => {
  event.notification.close()
  const path = safePath(event.notification.data && event.notification.data.url)
  const target = new URL(path, self.location.origin).href
  event.waitUntil(
    (async () => {
      const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true })
      const open = windows.find((c) => new URL(c.url).origin === self.location.origin)
      if (open) {
        const focused = await open.focus().catch(() => open)
        if (focused && focused.url !== target && 'navigate' in focused) {
          return focused.navigate(target).catch(() => self.clients.openWindow(target))
        }
        return focused
      }
      return self.clients.openWindow(target)
    })(),
  )
})
