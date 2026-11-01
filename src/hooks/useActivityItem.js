import { useCallback, useEffect, useMemo, useState } from 'react'
import { useAuth } from './useAuth.js'
import { useTrackers } from '../state/trackerStore.js'
import { useSync } from '../state/syncStore.js'
import { getProfiles } from '../services/bskyService.js'
import { TRACKER_COLLECTIONS, TRACKER_SUBSTRATES, buildAtUri } from '../services/trackerService.js'
import { readAcrossMembers, readCutShort } from '../services/spaceService.js'
import { confirmSpaceLink, refreshSpaces, spaceLinkState, useSpaces } from '../state/spaceStore.js'
import { getRecordFromPds } from '../utils/didResolver.js'
import { isSpaceUri, parseSpaceUri, spaceOfUri } from '../utils/spaceUri.js'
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
 *   refusal, as no answer (`refused` carries its code). Each is asked for
 *   as one record (the backend's `record`: com.atproto.space.getRecord on
 *   that member's host), the entry and then the tracker it names, never
 *   their whole listing; a backend that doesn't know `record` lists that
 *   member's records of that one collection, and the record is found in
 *   it. When a read stopped short of their records for good (the backend's
 *   'truncated', spaceService#readCutShort), `cut` is set beside `failed`:
 *   reading again gets the same, so a page says so rather than only Try
 *   again.
 * - A group that isn't one of yours, opened from a link, is read only once
 *   the person says to (spaceStore#spaceLinkState): reading it tells
 *   whoever runs the group who they are. Until then `confirm` is set (with
 *   `failed`, so a page that doesn't ask yet says it didn't load, never that
 *   it is gone), nothing is read, and `retry()` reads nothing; `open()` says
 *   to (spaceStore#confirmSpaceLink), then reads.
 * - Signed in on an account where private spaces don't work (the space
 *   store's check said no: spaceStore's `supported` false, with its
 *   reason), a group's record can't be opened here at all: nothing is read
 *   and nothing asks (no 'Open this group?' that couldn't lead anywhere).
 *   `failed` is set with `refused: 'unsupported'` (utils/spacesView.js
 *   #remoteSpaceWhy words it, as useSpaceRecord's 'unsupported'), never
 *   `confirm`, and `retry()` reads nothing. Where that check got no answer
 *   (`supported` false, no reason: offline, a server error), it is no
 *   "can't": `failed` with no `refused` (it didn't load), nothing asked or
 *   read, and `retry()` asks the space store to check again
 *   (spaceStore#refreshSpaces), after which it asks or reads as above.
 *
 * `totalOf` is passed through to `myFeedItems` for your own item's running
 * total. Returns `{ uri, item, loading, failed, refused, cut, confirm, busy,
 * retry, open }`: `uri` is the entry's at-uri (the thread loads by it either
 * way) and `item` stays null until something lands. A cold read that came
 * back without it is one of two answers (utils/trackerPage.js
 * #remoteReadFailure, as useRemoteRecord):
 * no such record or account (`failed` false: it is gone), or no answer at
 * all, a network or server error (`failed`), which `retry()` reads again
 * (`busy` while it does, the failed state kept so its Try again keeps
 * focus) and which is read again on its own once the device is back
 * online.
 */
// One record of one member in a space (the backend's `record` read), and the
// read's answer: `found` is that record, or null.
async function readOneInSpace(oauthClient, space, did, collection, rkey) {
  const out = await readAcrossMembers(oauthClient, space, [collection], { dids: [did], record: { did, collection, rkey } })
  const found = (out?.records || []).find((r) => r?.did === did && (r.collection || collection) === collection && r.rkey === rkey && r.value) || null
  return { out, found }
}
const TRACKER_NSIDS = new Set(TRACKER_SUBSTRATES.map((k) => TRACKER_COLLECTIONS[k]))
// A member's entry in a space and the tracker it names, from their repo there.
async function readSpaceEntry(oauthClient, uri) {
  const p = parseSpaceUri(uri)
  const { out, found: entry } = await readOneInSpace(oauthClient, p.spaceUri, p.did, TRACKER_COLLECTIONS.entry, p.rkey)
  if (!entry) {
    // A writer's server that didn't answer isn't an absence; nor is a
    // read cut short before it (`cut`: the same again next time).
    if (out?.partial || out?.truncated) throw Object.assign(new Error('A member’s server didn’t answer'), { status: 502, cut: readCutShort(out, p.did, TRACKER_COLLECTIONS.entry) })
    throw Object.assign(new Error('RecordNotFound'), { status: 400, error: 'RecordNotFound' })
  }
  // Its tracker: one of that member's own, in the same space (an entry
  // names its tracker's space-form uri). One that didn't read is no name.
  const t = parseSpaceUri(entry.value?.tracker)
  let tracker = null
  if (t && t.spaceUri === p.spaceUri && t.did === p.did && t.rkey && TRACKER_NSIDS.has(t.collection)) {
    tracker = (await readOneInSpace(oauthClient, p.spaceUri, t.did, t.collection, t.rkey).catch(() => null))?.found || null
  }
  return { entry: { uri: entry.uri, cid: entry.cid || null, value: entry.value }, tracker: tracker ? { uri: tracker.uri || entry.value.tracker, cid: tracker.cid || null, value: tracker.value } : null }
}

export function useActivityItem(did, rkey, { given = null, uri: givenUri = null, totalOf = null } = {}) {
  const { session, oauthClient } = useAuth()
  const { trackers, entriesByTracker } = useTrackers()
  const sp = useSpaces()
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
  const wanted = !given && !mineItem && !!did && !!rkey
  const key = `${isSpaceUri(givenUri) ? givenUri : ''}|${did || ''}|${rkey || ''}`
  const inSpace = isSpaceUri(givenUri)
  // A group's record waits until the space store knows your groups, then
  // asks first when the group isn't one of yours (signed out it is read,
  // and fails, as before: no session holds what the read needs). Where
  // spaces don't work for this account it is neither asked nor read: it
  // can't be opened here (as useSpaceRecord's 'unsupported'); where the
  // check that says so got no answer, it didn't load ('unknown').
  const known = sp.status === 'ready' || sp.status === 'unsupported'
  const spacesOff = inSpace && !!session?.did && known && (!sp.supported || !oauthClient?.readSpace)
  const link = spacesOff ? (sp.reason == null && !!oauthClient?.readSpace ? 'unknown' : 'unsupported') : inSpace && session?.did ? spaceLinkState(spaceOfUri(givenUri), sp) : 'open'
  const confirm = wanted && link === 'confirm'
  const reads = wanted && link === 'open'
  const [cold, setCold] = useState({ key: '', item: null, failed: false, refused: null, cut: false })
  const [inFlight, setInFlight] = useState(false)
  const [nonce, setNonce] = useState(0)
  useEffect(() => {
    if (!reads) return undefined
    let alive = true
    setInFlight(true)
    ;(async () => {
      try {
        // Their profile beside the records, not after them.
        const profilesP = getProfiles([did]).catch(() => new Map())
        let entry
        let track
        if (inSpace) {
          ;({ entry, tracker: track } = await readSpaceEntry(oauthClient, givenUri))
        } else {
          entry = await getRecordFromPds(did, TRACKER_COLLECTIONS.entry, rkey)
          const m = PUBLIC_URI.exec(entry?.value?.tracker || '')
          track = m ? await getRecordFromPds(m[1], m[2], m[3]).catch(() => null) : null
        }
        const profiles = await profilesP
        if (!alive) return
        setCold({ key, item: feedItemFromRecords(entry, track, profiles.get(did) || null, { did, rkey }), failed: false, refused: null, cut: false })
      } catch (e) {
        // The head stays plain; the thread still loads by uri. An answer of
        // no is gone; no answer is a retry. A space read's refusal is gone
        // only when the group is gone for you.
        const refused = e?.code === 'SpaceRefused' ? e.refused || null : null
        const failed = refused ? !GONE_REFUSALS.has(refused) : remoteReadFailure(e) === 'failed'
        if (alive) setCold((c) => (c.key === key && c.item ? c : { key, item: null, failed, refused, cut: failed && !!e?.cut }))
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
  const retry = useCallback(() => {
    // The spaces check didn't answer: ask it again; its answer reads or asks.
    if (link === 'unknown') refreshSpaces().catch(() => {})
    setNonce((n) => n + 1)
  }, [link])
  const open = useCallback(() => {
    if (inSpace) confirmSpaceLink(spaceOfUri(givenUri))
  }, [inSpace, givenUri])

  const answered = cold.key === key
  const fetched = answered ? cold.item : null
  const cantOpen = wanted && link === 'unsupported'
  const failed = confirm || cantOpen || (wanted && link === 'unknown') || (reads && answered && !fetched && cold.failed)
  // Back online after a read that didn't answer: read it again.
  const { online } = useSync()
  useEffect(() => {
    if (online !== false && failed) retry()
    // Only the change back to online asks again.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [online])

  return {
    uri,
    item: given || mineItem || fetched,
    loading: (wanted && link === 'wait') || (reads && !answered),
    failed,
    refused: cantOpen ? 'unsupported' : reads && answered ? cold.refused : null,
    cut: reads && answered && !fetched && !!cold.cut,
    confirm,
    busy: failed && reads && inFlight,
    retry,
    open,
  }
}
