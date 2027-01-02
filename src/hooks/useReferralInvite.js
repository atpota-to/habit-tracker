import { useEffect, useState, useSyncExternalStore } from 'react'
import { getProfiles } from '../services/bskyService.js'
import { acceptReferral, declineReferral, followUser, isFollowing, useTrackers } from '../state/trackerStore.js'
import { getSync, useOnline } from '../state/syncStore.js'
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
 *                          and you don't already follow them, or block them
 *                          (a follow would write nothing)
 *   inv.avatar             their face, where they have one
 *   inv.follow, setFollow  that box, ticked until it is unticked: whoever brought you
 *                          here is the first friend to have here (D-73)
 *   inv.yes()              (resolves { answer, words, error? }) acceptReferral (the public
 *                          referral record, once), then followUser when the box is ticked
 *                          and the referral was saved. Both ride the offline-first outbox,
 *                          so a yes offline is kept and sent later; the words say so, and
 *                          say "following them" only when a follow was really written.
 *                          A yes that couldn't be saved (the referral record couldn't be
 *                          read, so a write might replace one) is no answer: the question
 *                          stays, the invite is kept, and it resolves { answer: null,
 *                          error: true, words } with why
 *   inv.no()               (returns { answer, words }) declineReferral: writes nothing, forgets the code
 *   inv.answer             null | 'yes' | 'no' | 'none' (already answered) | 'self' (your own link)
 *   inv.words              what to say once answered (utils/referrals.js#answerWords)
 *   inv.error              what to say when a yes couldn't be saved, else ''
 *   inv.busy, inv.online
 *
 * An answer clears `pendingReferrer`, so callers keep the referrer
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
  const online = useOnline()
  const { graph } = useTrackers()
  const [follow, setFollow] = useState(true)
  const [busy, setBusy] = useState(false)
  const [error, setError] = useState('')

  useEffect(() => {
    setFollow(true)
    setError('')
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
  // A follow would write nothing when you already follow them, or block them.
  const following = !!did && graph.allFollows.has(did)
  const blocked = !!did && graph.allBlocks.has(did)
  const canFollow = !!name && !following && !blocked

  const said = (d) => (d ? { answer: d.answer, words: answerWords(d.answer, name, { offline: d.offline, followed: d.followed }) } : null)

  const yes = async () => {
    if (!did || busy || answers.has(did)) return said(done)
    setBusy(true)
    setError('')
    const offline = getSync().online === false
    let res
    try {
      res = await acceptReferral()
    } catch {
      res = { ok: false, reason: 'error' }
    }
    const reason = res?.ok ? null : res?.reason
    // Not saved and not settled (the record couldn't be read): no answer yet.
    if (!res?.ok && reason !== 'attributed' && reason !== 'self' && reason !== 'none') {
      const words = answerWords('failed', name, { offline: offline || getSync().online === false })
      setError(words)
      setBusy(false)
      return { answer: null, error: true, words }
    }
    let followed = false
    if (res.ok && follow && canFollow) {
      const before = isFollowing(did)
      try {
        await followUser(did)
      } catch {
        /* the referral stands; the words won't claim the follow */
      }
      followed = !before && isFollowing(did)
    }
    const answer = res.ok ? 'yes' : reason === 'self' ? 'self' : 'none'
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
    avatar: profile?.avatar || null,
    canFollow,
    follow,
    setFollow,
    busy,
    online: online !== false,
    answer: done?.answer || null,
    words: said(done)?.words || '',
    error: done ? '' : error,
    yes,
    no,
  }
}

export default useReferralInvite
