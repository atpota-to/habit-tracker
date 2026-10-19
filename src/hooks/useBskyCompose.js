import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { markTrackerShared } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { sendComposedPost } from '../services/postService.js'
import { postBudget, hostOf } from '../utils/richtext.js'

/**
 * The Bluesky composer's state for one `openBskyCompose` payload (data-map
 * §2.19: `{ kind, message, mentions?, embed?, link?, ogImageUrl?, trackerUri?,
 * firstRun? }`). Salvaged from `BskyComposeSheet` (data-map §7.2).
 *
 * - The draft seeds from the payload, and again whenever a different payload
 *   arrives (a new object carrying the same post does not reset your edits).
 * - `left` is the grapheme budget (300 minus the message and the mention
 *   line appended at send time); `removeMention(did)` drops one.
 * - `post()` sends through `postService.sendComposedPost` (network, not the
 *   outbox), then, for a tracker's first auto-post (`trackerUri`), marks it
 *   shared so later posts go out on their own. It toasts and resolves true
 *   when posted; on failure it toasts and resolves false.
 * - `copyLink()` copies `payload.link` and says so for 2 s (`copied`).
 *
 * Returns `{ message, setMessage, mentions, removeMention, used, left, max,
 * canPost, posting, post, external, linkHost, copied, copyLink }`.
 */
export function useBskyCompose(payload) {
  const { session, oauthClient } = useAuth()
  const p = payload || {}
  const [message, setMessage] = useState(() => p.message || '')
  const [mentions, setMentions] = useState(() => p.mentions || [])
  const [posting, setPosting] = useState(false)
  const [copied, setCopied] = useState(false)
  const copiedTimer = useRef(null)

  // A new payload (not a new object for the same one) reseeds the draft.
  const seed = payload
    ? [p.kind, p.message, p.link, p.trackerUri, (p.mentions || []).map((m) => m.did).join(',')].join('|')
    : ''
  const seeded = useRef(seed)
  useEffect(() => {
    if (seeded.current === seed) return
    seeded.current = seed
    setMessage(payload?.message || '')
    setMentions(payload?.mentions || [])
    setPosting(false)
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [seed])

  useEffect(() => () => copiedTimer.current && clearTimeout(copiedTimer.current), [])

  const { used, left, max } = useMemo(() => postBudget(message, mentions), [message, mentions])
  const removeMention = useCallback((did) => setMentions((list) => list.filter((m) => m.did !== did)), [])
  const canPost = !!payload && !posting && (!!message.trim() || mentions.length > 0)

  const post = useCallback(async () => {
    const agent = oauthClient?.agent
    if (!payload || !agent || !session?.did || posting) return false
    setPosting(true)
    try {
      await sendComposedPost(agent, session.did, { message, mentions, embed: p.embed, ogImageUrl: p.ogImageUrl })
      if (p.trackerUri) markTrackerShared(p.trackerUri)
      pushToast('Posted to Bluesky', 'success', 2500)
      setPosting(false)
      return true
    } catch {
      pushToast('Couldn’t post to Bluesky. Please try again', 'error')
      setPosting(false)
      return false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [payload, oauthClient, session?.did, posting, message, mentions])

  const copyLink = useCallback(async () => {
    if (!p.link) return false
    try {
      await navigator.clipboard.writeText(p.link)
      setCopied(true)
      pushToast('Invite link copied', 'success', 2000)
      if (copiedTimer.current) clearTimeout(copiedTimer.current)
      copiedTimer.current = setTimeout(() => setCopied(false), 2000)
      return true
    } catch {
      pushToast('Couldn’t copy the link', 'error')
      return false
    }
  }, [p.link])

  const external = p.embed?.external || null
  return {
    message,
    setMessage,
    mentions,
    removeMention,
    used,
    left,
    max,
    canPost,
    posting,
    post,
    external,
    linkHost: p.link ? hostOf(p.link) : '',
    copied,
    copyLink,
  }
}
