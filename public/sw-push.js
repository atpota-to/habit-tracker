/*
 * Check-in reminders in the service worker (plan P6.3, docs/design/reminders.md).
 *
 * Imported into the Workbox worker vite-plugin-pwa generates (vite.config.js,
 * `workbox.importScripts`), so it runs beside the precache. Plain script, no
 * build step: it ships as is from public/.
 *
 *   push                    show the reminder the backend sent (backend/lib/push-schedule.js
 *                           #reminderPayload): "Time for your evening check-in". One per
 *                           check-in (`tag`), so they never pile up, but a new one
 *                           replacing an old one still alerts (`renotify`): a check-in
 *                           that asks three times a day reminds three times.
 *   notificationclick       open /check-in/<id>. With a window of the app open, focus it
 *                           and ask the page to route there itself (so a form's leave
 *                           guard still asks); navigate the window only when no page
 *                           answers; with none open, open one.
 *   pushsubscriptionchange  the push service replaced this browser's subscription:
 *                           subscribe again with the same key and tell any open page,
 *                           which sends the new one to the backend (the next open does
 *                           it otherwise: src/hooks/useReminders.js#useAppReminders).
 *
 * A group's invite comes the same way (backend/lib/space-notify.js#invitePayload:
 * kind 'group-invite', tag 'group-invite', url /friends/groups), so it shows and
 * opens with the same code.
 *
 *   message                 { type: 'SKIP_WAITING' }, from a page that finds this
 *                           worker installed and still waiting: ask again to take
 *                           over (src/utils/versionService.js#letIn says why).
 *
 * The page's own subscription work (permission, subscribe, the backend) is
 * src/services/pushService.js; nothing here talks to the backend.
 */
/* eslint-env serviceworker */

// A small mark in white on transparent: Android draws the status-bar badge
// from the image's alpha only, so a full-colour square would be a white block.
const BADGE = '/pwa-badge-96.png'
const ANSWER_WAIT_MS = 1500

self.addEventListener('message', (event) => {
  if (event.data && event.data.type === 'SKIP_WAITING') self.skipWaiting()
})

// Only a path inside this app opens: never another origin.
function safePath(url) {
  try {
    const u = new URL(String(url || '/'), self.location.origin)
    return u.origin === self.location.origin ? u.pathname + u.search + u.hash : '/'
  } catch (e) {
    return '/'
  }
}

// Post `msg` to a window and wait (a little) for its { ok } answer.
function ask(client, msg, ms) {
  return new Promise((resolve) => {
    let done = false
    const finish = (v) => {
      if (done) return
      done = true
      resolve(v)
    }
    const timer = setTimeout(() => finish(false), ms)
    try {
      const ch = new MessageChannel()
      ch.port1.onmessage = (e) => {
        clearTimeout(timer)
        finish(!!(e.data && e.data.ok))
      }
      client.postMessage(msg, [ch.port2])
    } catch (e) {
      clearTimeout(timer)
      finish(false)
    }
  })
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
    badge: BADGE,
    tag: typeof data.tag === 'string' && data.tag ? data.tag : 'checkin',
    renotify: true,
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
      if (!open) return self.clients.openWindow(target)
      const focused = (await open.focus().catch(() => open)) || open
      if (focused.url === target) return focused
      if (await ask(focused, { type: 'reminder:open', path }, ANSWER_WAIT_MS)) return focused
      if ('navigate' in focused) return focused.navigate(target).catch(() => self.clients.openWindow(target))
      return self.clients.openWindow(target)
    })(),
  )
})

self.addEventListener('pushsubscriptionchange', (event) => {
  event.waitUntil(
    (async () => {
      const old = event.oldSubscription
      const key = old && old.options && old.options.applicationServerKey
      if (!event.newSubscription && key) {
        try {
          const existing = await self.registration.pushManager.getSubscription()
          if (!existing) await self.registration.pushManager.subscribe({ userVisibleOnly: true, applicationServerKey: key })
        } catch (e) {
          // The page subscribes again on its next open (permission permitting).
        }
      }
      const windows = await self.clients.matchAll({ type: 'window', includeUncontrolled: true })
      windows.forEach((c) => {
        try {
          c.postMessage({ type: 'reminders:resync' })
        } catch (e) {}
      })
    })(),
  )
})
