// First run's profile step, the parts that aren't React (plan P6.2,
// data-map §6.13).
//
//   probeBskyProfile(agent, did)   { status: 'found' | 'absent' | 'failed', record }
//   inviterName(ref, profile)      who a ?ref= invite is from, in words, or null
//   profileWrite(mode, draft, typed)   what Finish hands commitOnboardingProfile
//
// The probe tells "there is no Bluesky profile" apart from "Bluesky couldn't
// be asked" (offline, a 5xx, a timeout, an answer with no record in it).
// Only the first may start the profile fresh; the second is retried and said.

import { isRecordMissing } from './recordNotFound.js'

/**
 * Read the account's `app.bsky.actor.profile/self` with the store's agent
 * (oauthClient.agent). Never throws.
 */
export async function probeBskyProfile(agent, did) {
  if (!agent?.com?.atproto?.repo?.getRecord || !did) return { status: 'failed', record: null }
  const at = { repo: did, collection: 'app.bsky.actor.profile' }
  try {
    const res = await agent.com.atproto.repo.getRecord({ ...at, rkey: 'self' })
    const record = res?.data?.value || null
    return { status: record ? 'found' : 'failed', record }
  } catch (e) {
    const absent = await isRecordMissing(e, 'self', async () => (await agent.com.atproto.repo.listRecords({ ...at, limit: 100 })).data)
    return { status: absent ? 'absent' : 'failed', record: null }
  }
}

/**
 * Who invited you, in words: the inviter's display name, else their
 * "@handle" (from their profile, or the ?ref= handle itself). null when only
 * a DID is known: then the invite can't name anyone, so it offers no follow.
 * `ref` is state.pendingReferrer ({ did, ref }), `profile` getProfiles' row.
 */
export function inviterName(ref, profile) {
  if (profile?.displayName) return profile.displayName
  if (profile?.handle) return `@${String(profile.handle).replace(/^@/, '')}`
  const r = String(ref?.ref || '').trim()
  if (r && !r.startsWith('did:')) return `@${r.replace(/^@/, '')}`
  return null
}

/** The inviter's "@handle" when it is known, for under the name. */
export function inviterHandle(ref, profile) {
  if (profile?.handle) return `@${String(profile.handle).replace(/^@/, '')}`
  const r = String(ref?.ref || '').trim()
  return r && !r.startsWith('did:') ? `@${r.replace(/^@/, '')}` : null
}

/**
 * The name and bio Finish writes. "Use Bluesky" writes nothing. "Import and
 * edit" writes the copy in the fields. "Start fresh" (and the editor shown
 * when there is no Bluesky profile, or it couldn't be checked) writes only
 * what the person typed: an untouched field keeps following Bluesky, so a
 * later change of name there still shows here. `typed` is { name, bio }.
 */
export function profileWrite(mode, draft = {}, typed = {}) {
  if (mode === 'sync') return { displayName: '', description: '' }
  if (mode === 'import') return { displayName: draft.displayName || '', description: draft.description || '' }
  return { displayName: typed.name ? draft.displayName || '' : '', description: typed.bio ? draft.description || '' : '' }
}
