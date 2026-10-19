import { useEffect, useState, useSyncExternalStore } from 'react'
import { getProfiles } from '../services/bskyService.js'
import { acceptReferral, declineReferral, followUser } from '../state/trackerStore.js'
import { getSync, useSync } from '../state/syncStore.js'
import { inviterHandle, inviterName } from '../utils/firstRunProfile.js'
import { answerWords } from '../utils/referrals.js'

/**
 * A pending invite (a ?ref= link: trackerStore's `pendingReferrer`, `{ did,
 * ref }`) and the one way to answer it (plan P6.15; data-map §2.18, §6.13).
 * First run (onboarding/ProfileStep) and the Settings row ("You were
 * invited", settings/ReferralSheet) both read it, so the name lookup and the
 * yes, no and follow logic live here once.
 *
 *   const inv = useReferralInvite(referrer)
 *   inv.name, inv.handle   who invited you, in words (utils/firstRunProfile.js
 *                          #inviterName: their display name, else "@handle",
 *                          else null when only a DID is known)
 *   inv.canFollow          "Also follow them" is offered only when they have a name
 *   inv.follow, setFollow  that box
 *   inv.yes()              (resolves { answer, words }) acceptReferral (the public referral record, once),
 *                          then followUser when the box is ticked. Both ride the
 *                          offline-first outbox, so a yes offline is kept and
 *                          sent later; the words say so
 *   inv.no()               (returns { answer, words }) declineReferral: writes nothing, forgets the code
 *   inv.answer             null | 'yes' | 'no' | 'none' (already answered)
 *   inv.words              what to say once answered (utils/referrals.js#answerWords)
 *   inv.busy, inv.online
 *
 * Answering clears `pendingReferrer` at once, so callers keep the referrer
 * they opened with (the sheet holds it while it closes; first run latches
 * it). The answer is remembered here for the session, keyed by the
 * inviter's DID, so a step that unmounts and comes back (first run's Back and
 * Next) shows the answer, never the question again.
 *
 * The profile is read once per DID through getProfiles (the public Bluesky
 * AppView, which never throws); a miss (offline) is not remembered, so it is
 * asked again once the connection is back.
 */

const profiles = new Map() // did -> profile row
const asking = new Set() // dids with a read in flight
const answers = new Map() // did -> { answer, followed, offline }
const listeners = new Set()
let version = 0
const bump = () => {
  version++
  listeners.forEach((l) => l())
}
const subscribe = (l) => {
  listeners.add(l)
  return () => listeners.delete(l)
}
const read = () => version

/** For checks: forget every remembered answer and profile. */
export function resetReferralInvites() {
  profiles.clear()
  asking.clear()
  answers.clear()
  bump()
}

export function useReferralInvite(referrer) {
  useSyncExternalStore(subscribe, read, read)
  const did = referrer?.did || null
  const { online } = useSync()
  const [follow, setFollow] = useState(false)
  const [busy, setBusy] = useState(false)

  useEffect(() => {
    setFollow(false)
  }, [did])

  useEffect(() => {
    if (!did || profiles.has(did) || asking.has(did) || online === false) return
    asking.add(did)
    getProfiles([did])
      .then((m) => {
        const p = m?.get?.(did)
        if (p && (p.displayName || p.handle)) profiles.set(did, p)
      })
      .catch(() => {})
      .finally(() => {
        asking.delete(did)
        bump()
      })
  }, [did, online])

  const profile = did ? profiles.get(did) || null : null
  const name = did ? inviterName(referrer, profile) : null
  const handle = did ? inviterHandle(referrer, profile) : null
  const done = did ? answers.get(did) || null : null

  const said = (d) => (d ? { answer: d.answer, words: answerWords(d.answer, name, { offline: d.offline, followed: d.followed }) } : null)

  const yes = async () => {
    if (!did || busy || answers.has(did)) return said(done)
    setBusy(true)
    const offline = getSync().online === false
    let answer = 'none'
    let followed = false
    try {
      const res = await acceptReferral()
      answer = res?.ok === false ? 'none' : 'yes'
      if (follow && name) {
        await followUser(did)
        followed = true
      }
    } catch {
      answer = 'none'
    }
    const d = { answer, followed, offline }
    answers.set(did, d)
    setBusy(false)
    bump()
    return said(d)
  }

  const no = () => {
    if (!did || busy || answers.has(did)) return said(done)
    declineReferral()
    const d = { answer: 'no', followed: false, offline: false }
    answers.set(did, d)
    bump()
    return said(d)
  }

  return {
    did,
    name,
    handle: handle && handle !== name ? handle : null,
    canFollow: !!name,
    follow,
    setFollow,
    busy,
    online: online !== false,
    answer: done?.answer || null,
    words: said(done)?.words || '',
    yes,
    no,
  }
}

export default useReferralInvite
