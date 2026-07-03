// Notifications store. Loads the current user's AppView notifications and tracks
// read-state client-side (localStorage lastSeen timestamp), since the frontend
// reads Supabase with the anon key and has no write policy. Empty until the
// consumer/AppView is deployed — the UI degrades gracefully.
import { useSyncExternalStore } from 'react'
import { loadNotifications } from '../services/notificationService.js'
import { blockedDids } from './trackerStore.js'

let state = { items: [], lastSeen: 0, loading: false }
let _did = null
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

const seenKey = (did) => `tracker-notif-seen-${did}`
function readSeen(did) {
  try {
    return Number(localStorage.getItem(seenKey(did))) || 0
  } catch {
    return 0
  }
}
function writeSeen(did, ts) {
  try {
    localStorage.setItem(seenKey(did), String(ts))
  } catch {}
}

export function tsOf(n) {
  return new Date(n?.indexed_at || n?.created_at || 0).getTime()
}

export function initNotifications(did) {
  if (!did || _did === did) return
  _did = did
  state = { ...state, lastSeen: readSeen(did) }
  emit()
  refreshNotifications()
}

export async function refreshNotifications() {
  if (!_did) return
  state = { ...state, loading: true }
  emit()
  const items = await loadNotifications(_did, 50, blockedDids())
  state = { ...state, items, loading: false }
  emit()
}

// Mark everything up to the newest item as seen (server-clock comparison).
export function markAllRead() {
  if (!_did) return
  const newest = state.items.reduce((m, n) => Math.max(m, tsOf(n)), state.lastSeen)
  writeSeen(_did, newest)
  state = { ...state, lastSeen: newest }
  emit()
}

export function useNotifications() {
  return useSyncExternalStore(subscribe, () => state)
}
export function unreadCount(items, lastSeen) {
  return (items || []).filter((n) => tsOf(n) > lastSeen).length
}
