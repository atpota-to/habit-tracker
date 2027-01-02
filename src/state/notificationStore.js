// Notifications store. Loads the current user's AppView notifications and tracks
// read-state client-side (localStorage lastSeen timestamp), since the frontend
// reads Supabase with the anon key and has no write policy. Empty until the
// consumer/AppView is deployed — the UI degrades gracefully.
//
// Groups add their own rows (an invite, being let in, people waiting to join:
// utils/atgroups.js#groupNotifications), read from the group store as it
// changes. They work without the AppView: a group's records are in spaces,
// which never reach it.
//
// So do the updates about the app (D-68: utils/news.js#newsRows), read from
// the account that publishes them (newsStore.js), from when they are news to
// this account on (`setNewsSince`: app/effects/NewsSync.jsx). And the
// community challenges the same account hosts (D-81: utils/community.js
// #communityRows over communityStore.js), from the same moment on.
import { useSyncExternalStore } from 'react'
import { COMMUNITY_OWNER_DID } from '../constants/community.js'
import { loadNotificationsResult } from '../services/notificationService.js'
import { supabase } from '../services/supabase.js'
import { groupNotifications } from '../utils/atgroups.js'
import { communityRows } from '../utils/community.js'
import { newsRows } from '../utils/news.js'
import { blockedDids, isBlocked } from './trackerStore.js'
import { getGroupState, subscribeGroups } from './groupStore.js'
import { getCommunity, subscribeCommunity } from './communityStore.js'
import { getNews, subscribeNews } from './newsStore.js'

// `items` is every row, newest first: the AppView's (`appItems`), the
// groups' (`groupItems`), and the updates' and community challenges', which
// are the app's own (`newsItems`). `failed`: the last AppView read didn't
// answer (offline, an error), so its rows are what an earlier read returned,
// not a fresh "nothing".
let state = { items: [], appItems: [], groupItems: [], newsItems: [], lastSeen: 0, loading: false, failed: false }
let _did = null
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
const merged = ({ appItems, groupItems, newsItems }) => (groupItems.length || newsItems.length ? [...appItems, ...groupItems, ...newsItems].sort((a, b) => (tsOf(b) || 0) - (tsOf(a) || 0)) : appItems)
// Put one of the three lists in, and the whole again.
const withItems = (patch) => {
  const next = { ...state, ...patch }
  return { ...next, items: merged(next) }
}

// The group rows follow the group store. Same rows, same array: no emit.
let groupKeys = ''
subscribeGroups(() => {
  const rows = groupNotifications(getGroupState())
  const keys = rows.map((r) => r.key + '|' + r.group_name).join(',')
  if (keys === groupKeys) return
  groupKeys = keys
  state = withItems({ groupItems: rows })
  emit()
})

// The app's own rows follow their two stores, the account and when it joined.
let _newsSince = null
let newsKeys = ''
function newsChanged() {
  const since = _did ? _newsSince : null
  const rows = [...newsRows(getNews().updates, { since, me: _did }), ...(isBlocked(COMMUNITY_OWNER_DID) ? [] : communityRows(getCommunity().challenges, { since, me: _did }))]
  const keys = rows.map((r) => `${r.key}|${r.record.title || r.record.name}|${r.created_at}`).join(',')
  if (keys === newsKeys) return
  newsKeys = keys
  state = withItems({ newsItems: rows })
  emit()
}
subscribeNews(newsChanged)
subscribeCommunity(newsChanged)
/** From when what the app posts is a notification to the account in use, in ms; null for not known yet. */
export function setNewsSince(since) {
  _newsSince = since
  newsChanged()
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
  newsChanged()
  refreshNotifications()
}

// Read the list again. Offline it doesn't try, and a read that fails keeps
// the items already loaded (marking `failed`), so opening the page with no
// connection never wipes what the shell loaded earlier.
export async function refreshNotifications() {
  if (!_did) return
  // No AppView here: only the group rows, which follow their own store.
  if (!supabase) return
  if (typeof navigator !== 'undefined' && navigator.onLine === false) {
    state = { ...state, failed: true }
    emit()
    return
  }
  const forDid = _did
  state = { ...state, loading: true }
  emit()
  const res = await loadNotificationsResult(forDid, 50, blockedDids())
  if (forDid !== _did) return
  state = res.ok ? withItems({ appItems: res.items, loading: false, failed: false }) : { ...state, loading: false, failed: true }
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
