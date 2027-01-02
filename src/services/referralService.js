// Referral program — attribution + rewards.
//
// Attribution is record-based (there's no central account DB; the AppView is a
// read-only aggregation over the firehose). A new user who arrives through
// someone's invite link writes an app.ethogram.referral record pointing at
// their referrer; the consumer indexes it and the `trackerapp_referrals` view
// counts referrals per referrer. This module reads that view (anon key) and maps
// a referral count to rewards. It degrades to null/zero when Supabase isn't
// configured or the consumer hasn't been deployed yet (like feedService).
//
// The referral link carries the referrer's handle as `?ref=…`; the app captures
// it on first load (before the OAuth redirect, so it survives the round-trip)
// and, after sign-in, writes the referral record only once the user accepts
// it (state/trackerStore.js#acceptReferral).

import { supabase } from './supabase.js'
import { readInvitePath } from '../utils/inviteLink.js'

const REFERRALS_VIEW = 'trackerapp_referrals'
const PENDING_REF_KEY = 'tracker-pending-ref'

// ---- reward ladder ----------------------------------------------------------
// Thresholds that turn referrals into rewards. XP is AppView-authoritative (the
// referrer doesn't hold their referees' records locally, so it can only be
// scored server-side — the inverse of streaks/dashboards, which are local-only).
export const REFERRAL_XP = 100 // XP granted per confirmed referral
// The two rungs below are the legacy ladder's, and nothing offers them now:
// a colour scheme changes nothing visible, and time as a supporter is counted
// and given by the server (D-72: utils/invites.js), by its own rule and numbers.
// So the invites page shows only rewards that exist (D-23,
// utils/referrals.js#OMITTED_REWARDS).
export const PREMIUM_SCHEMES_AT = 3 // was: all premium color schemes, free
export const SUPPORTER_AT = 10 // was: supporter-tier perks, free

// Referral rank names by count (a parallel ladder to leveling TITLES).
export const REFERRAL_TIERS = [
  { min: 1, name: 'Friend' },
  { min: 3, name: 'Advocate' },
  { min: 10, name: 'Ambassador' },
  { min: 25, name: 'Champion' },
]
export function referralTier(count = 0) {
  let tier = null
  for (const t of REFERRAL_TIERS) if (count >= t.min) tier = t
  return tier ? tier.name : null
}
// The next legacy rung ("N more to unlock …"), or null past both. Nothing in
// the app shows it: its words promise the two rungs above (D-23).
export function nextReferralReward(count = 0) {
  if (count < PREMIUM_SCHEMES_AT) return { at: PREMIUM_SCHEMES_AT, reward: 'all premium color schemes' }
  if (count < SUPPORTER_AT) return { at: SUPPORTER_AT, reward: 'supporter perks, free' }
  return null
}

// A referral count's XP and tier (what the invites page shows), plus the two
// legacy rung flags, which nothing shows (D-23).
export function referralPerks(count = 0) {
  const c = Math.max(0, Number(count) || 0)
  return {
    count: c,
    xp: c * REFERRAL_XP,
    premiumSchemes: c >= PREMIUM_SCHEMES_AT, // legacy rung, not shown
    supporter: c >= SUPPORTER_AT, // legacy rung, not shown
    tier: referralTier(c),
  }
}

// ---- AppView reads ----------------------------------------------------------
// How many people a DID has referred (0 if none/undeployed; null on hard error
// is coerced to 0 by callers). The view exposes one row per referrer.
export async function loadReferralCount(did) {
  if (!supabase || !did) return 0
  try {
    const { data, error } = await supabase
      .from(REFERRALS_VIEW)
      .select('referrals')
      .eq('referrer_did', did)
      .maybeSingle()
    if (error) return 0
    return Number(data?.referrals) || 0
  } catch {
    return 0
  }
}

// The same count, telling "nobody" from "couldn't ask": a number (0 when the
// view has no row for the DID, which is a real "nobody yet" once the AppView
// answers), or null when the AppView isn't configured or the read failed (an
// error answer, a thrown fetch). The invites page reads this one, so a failed
// read is hedged rather than printed as 0 (hooks/useReferralStats).
export async function readReferralCount(did) {
  if (!supabase || !did) return null
  try {
    const { data, error } = await supabase
      .from(REFERRALS_VIEW)
      .select('referrals')
      .eq('referrer_did', did)
      .maybeSingle()
    if (error) return null
    return Math.max(0, Number(data?.referrals) || 0)
  } catch {
    return null
  }
}

// Count + perks in one call. No caller: the invites page reads
// readReferralCount through hooks/useReferralStats.
export async function loadReferralStats(did) {
  const count = await loadReferralCount(did)
  return referralPerks(count)
}

// The top referrers (for a referral leaderboard, if surfaced).
export async function loadReferralLeaderboard({ limit = 25 } = {}) {
  if (!supabase) return []
  try {
    const { data, error } = await supabase
      .from(REFERRALS_VIEW)
      .select('referrer_did,handle,referrals')
      .order('referrals', { ascending: false })
      .limit(limit)
    if (error) return []
    return (data || []).map((r) => ({ did: r.referrer_did, handle: r.handle || null, referrals: Number(r.referrals) || 0 })).filter((r) => r.referrals > 0)
  } catch {
    return []
  }
}

// ---- the invite's address, and who it credits --------------------------------
// What is kept: the inviter's handle or DID; for an invite's own address, what
// it was to after a '#' ("mira.example#challenge"), which no handle or DID can
// hold; and, once they have been asked about it, "#asked".
const INVITED_TO = ['app', 'challenge', 'group']
const keep = (ref, to = '', asked = false) => localStorage.setItem(PENDING_REF_KEY, [ref, to, asked ? 'asked' : ''].join('#').replace(/#+$/, ''))

/**
 * At boot, before anything else reads the address: who invited this person,
 * kept on the device (it must live through the trip to their host and back),
 * and the address turned into the one the invite opens, so the router and
 * every script after this see only that. An invite's own address
 * (utils/inviteLink.js), or any address with `?ref=`, which links made before
 * 2027-01-02 and posts about a tracker or a challenge carry. `known`: someone
 * has signed in on this device, so an invite to the app shows who invited them
 * rather than the front page.
 */
export function captureRefFromUrl({ known = false } = {}) {
  if (typeof window === 'undefined') return null
  try {
    const url = new URL(window.location.href)
    const invite = readInvitePath(url.pathname)
    const ref = invite?.ref || url.searchParams.get('ref')
    // An invite's address that names nobody is the app's.
    if (!ref && /^\/invite(\/|$)/.test(url.pathname)) window.history.replaceState({}, '', '/')
    if (!ref) return getPendingRef()
    // Whoever invited them stands over whoever's shared link they open after.
    if (invite || !getPendingInvite()) keep(ref, invite ? invite.to?.kind || 'app' : '')
    url.searchParams.delete('ref')
    const path = !invite ? url.pathname + url.search : invite.to || !known ? invite.path : `/profile/${encodeURIComponent(ref)}`
    window.history.replaceState({}, '', path + (url.hash || ''))
    return ref
  } catch {
    return null
  }
}

const pending = () => {
  try {
    return (localStorage.getItem(PENDING_REF_KEY) || '').split('#')
  } catch {
    return ['']
  }
}
/** Who invited this person, as the link named them, or null. */
export const getPendingRef = () => pending()[0] || null
/**
 * The invite they opened, `{ ref, to: 'app' | 'challenge' | 'group' }`, or null:
 * a link that only names who shared it (`?ref=`) invited nobody to anything.
 */
export function getPendingInvite() {
  const [ref, to] = pending()
  return ref && INVITED_TO.includes(to) ? { ref, to } : null
}
/** What that invite was to ('challenge' or 'group'), else 'link': the record's `via`. */
export const getPendingVia = () => (['challenge', 'group'].includes(pending()[1]) ? pending()[1] : 'link')
/** Have they been asked who invited them? Once is enough: Settings keeps the question. */
export const pendingAsked = () => pending()[2] === 'asked'
export function markPendingAsked() {
  const [ref, to] = pending()
  try {
    if (ref) keep(ref, to, true)
  } catch {}
}
export function clearPendingRef() {
  try {
    localStorage.removeItem(PENDING_REF_KEY)
  } catch {}
}
