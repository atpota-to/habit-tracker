import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS, TRACKER_SUBSTRATES, buildAtUri } from '../services/trackerService.js'
import { readAcrossMembers } from '../services/spaceService.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri, parseSpaceUri } from '../utils/spaceUri.js'
import { GONE_REFUSALS } from '../constants/spaces.js'
import { myFeedItems, feedItemFromRecords } from '../utils/feedItem.js'
import { remoteReadFailure } from '../utils/trackerPage.js'

const PUBLIC_URI = /^at:\/\/([^/]+)\/([^/]+)\/([^/]+)$/

/**
 * The feed item behind an activity permalink (`/activity/:did/:rkey`).
 * Salvaged from `ActivityDetailSheet` (data-map §7.2).
 *
 * - `given` (the row the app opened it from) is used as it is.
 * - Your own entry comes from the offline-first store, so it reads offline,
 *   unlisted ones included (it is your thread).
 * - Anyone else's is read cold off their PDS: the entry, then its tracker
 *   (name, colour, engagement gate) and their Bluesky profile, all public
 *   reads that need no AppView.
 * - Someone else's entry in a group (a space-form `uri`) is never on their
 *   public repo: it and its tracker are read across the group through the
 *   backend (spaceService#readAcrossMembers, that one member's repo only).
 *   A refusal that the group is gone for you reads as gone; any other
 *   refusal, as no answer (`refused` carries its code).
 *
 * `totalOf` is passed through to `myFeedItems` for your own item's running
 * total. Returns `{ uri, item, loading, failed, refused, busy, retry }`: `uri` is the
 * entry's at-uri (the thread loads by it either way) and `item` stays null
 * until something lands. A cold read that came back without it is one of
 * two answers (utils/trackerPage.js#remoteReadFailure, as useRemoteRecord):
 * no such record or account (`failed` false: it is gone), or no answer at
 * all, a network or server error (`failed`), which `retry()` reads again
 * (`busy` while it does, the failed state kept so its Try again keeps
 * focus) and which is read again on its own once the device is back
 * online.
 */
// A member's entry in a space and the tracker it names, from their repo there.
async function readSpaceEntry(oauthClient, uri) {
  const p = parseSpaceUri(uri)
  const out = await readAcrossMembers(oauthClient, p.spaceUri, [TRACKER_COLLECTIONS.entry, ...TRACKER_SUBSTRATES.map((k) => TRACKER_COLLECTIONS[k])], { dids: [p.did] })
  const records = (out?.records || []).filter((r) => r?.did === p.did && r.value)
  const entry = records.find((r) => r.collection === TRACKER_COLLECTIONS.entry && r.rkey === p.rkey) || null
  if (!entry) {
    // A writer's server that didn't answer isn't an absence.
    if (out?.partial || out?.truncated) throw Object.assign(new Error('A member’s server didn’t answer'), { status: 502 })
    throw Object.assign(new Error('RecordNotFound'), { status: 400, error: 'RecordNotFound' })
  }
  const tracker = records.find((r) => r.uri === entry.value?.tracker) || null
  return { entry: { uri: entry.uri, cid: entry.cid || null, value: entry.value }, tracker: tracker ? { uri: tracker.uri, cid: tracker.cid || null, value: tracker.value } : null }
}

export function useActivityItem(did, rkey, { given = null, uri: givenUri = null, totalOf = null } = {}) {
  const { session, oauthClient } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const uri = givenUri || (did && rkey ? buildAtUri(did, TRACKER_COLLECTIONS.entry, rkey) : null)

  const mineItem = useMemo(() => {
    if (given || !session?.did || did !== session.did || !uri) return null
    for (const t of trackers) {
      const list = entriesByTracker[t.uri] || []
      if (!list.some((e) => e.uri === uri)) continue
      const items = myFeedItems([t], { [t.uri]: list }, {
        did: session.did,
        handle: session.handle,
        totalOf,
        includeUnlisted: true,
      })
      return items.find((it) => it.uri === uri) || null
    }
    return null
  }, [given, session?.did, session?.handle, did, uri, trackers, entriesByTracker, totalOf])

  // The cold read, tagged with the entry it was made for, so a page reused
  // for another entry never shows the last one's; until it answers for this
  // entry the page is loading (never a moment of "gone" before the read).
  const reads = !given && !mineItem && !!did && !!rkey
  const key = `${isSpaceUri(givenUri) ? givenUri : ''}|${did || ''}|${rkey || ''}`
  const inSpace = isSpaceUri(givenUri)
  const [cold, setCold] = useState({ key: '', item: null, failed: false, refused: null })
  const [inFlight, setInFlight] = useState(false)
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (!reads) return undefined
    let alive = true
    setInFlight(true)
    ;(async () => {
      try {
        let entry
        let track
        if (inSpace) {
          ;({ entry, tracker: track } = await readSpaceEntry(oauthClient, givenUri))
        } else {
          entry = await getRecordFromPds(did, TRACKER_COLLECTIONS.entry, rkey)
          const m = PUBLIC_URI.exec(entry?.value?.tracker || '')
          track = m ? await getRecordFromPds(m[1], m[2], m[3]).catch(() => null) : null
        }
        const profiles = await getProfiles([did]).catch(() => new Map())
        if (!alive) return
        setCold({ key, item: feedItemFromRecords(entry, track, profiles.get(did) || null, { did, rkey }), failed: false, refused: null })
      } catch (e) {
        // The head stays plain; the thread still loads by uri. An answer of
        // no is gone; no answer is a retry. A space read's refusal is gone
        // only when the group is gone for you.
        const refused = e?.code === 'SpaceRefused' ? e.refused || null : null
        const failed = refused ? !GONE_REFUSALS.has(refused) : remoteReadFailure(e) === 'failed'
        if (alive) setCold((c) => (c.key === key && c.item ? c : { key, item: null, failed, refused }))
      } finally {
        if (alive) setInFlight(false)
      }
    })()
    return () => {
      alive = false
    }
    // key names did and rkey
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [reads, key, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])

  const answered = cold.key === key
  const fetched = answered ? cold.item : null
  const failed = reads && answered && !fetched && cold.failed
  // Back online after a read that didn't answer: read it again.
  const { online } = useSync()
  useEffect(() => {
    if (online !== false && failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return { uri, item: given || mineItem || fetched, loading: reads && !answered, failed, refused: answered ? cold.refused : null, busy: failed && inFlight, retry }
}
