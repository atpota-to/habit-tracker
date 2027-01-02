import { useCallback, useEffect, useMemo, useRef, useState } from 'react'
import { useAuth } from './useAuth.js'
import { markTrackerShared } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { useOnline } from '../state/syncStore.js'
import { sendComposedPost } from '../services/postService.js'
import { hostOf } from '../utils/richtext.js'
import { resolveDidToHandle } from '../utils/didResolver.js'
import { takenText } from '../utils/bskyApps.js'
import { composeBlocker, copiedWords, draftBudget, draftChanged, postableMentions } from '../utils/shareCompose.js'

/**
 * The Bluesky composer's state for one `openBskyCompose` payload (data-map
 * §2.19: `{ kind, message, mentions?, embed?, link?, ogImageUrl?, trackerUri?,
 * firstRun?, subject?, visibility?, omitted?, omittedAll? }`). Salvaged from `BskyComposeSheet`
 * (data-map §7.2); app/Composer.jsx draws it.
 *
 * - The draft seeds from the payload, and again whenever a different payload
 *   arrives (a new object carrying the same post does not reset your edits).
 * - Mentions: `[{ did, handle?, displayName?, status }]`, `status` 'ok',
 *   'finding' (a DID whose handle is being looked up) or 'missing' (not
 *   found: it can't be mentioned; utils/shareCompose.js#mentionWords names
 *   who). `removeMention(did)` drops one from the post.
 * - `used`, `left`, `max`, `over`: the grapheme budget (utils/richtext.js
 *   #postBudget over the message and the mentions that will post).
 * - `blocker`: why Post can't go now (utils/shareCompose.js#composeBlocker:
 *   a space, signed out, offline, empty, over), else null. `canPost` is the
 *   draft alone (something to post, within the limit, not already posting).
 * - `post()` sends through `postService.sendComposedPost` (network, not the
 *   outbox). Posted: it marks a tracker's first auto-post shared
 *   (`trackerUri`), so later posts go out on their own (only a post does
 *   that: closing a first-run preview any other way records nothing),
 *   toasts "Shared to Bluesky" with a View link to the post, and resolves
 *   `{ uri, rkey }`. Not posted: the draft stays, `error` says so, and
 *   it resolves null.
 * - `copyLink()` copies `payload.link` and toasts what it copied ("Challenge
 *   link copied"); `copied` is true for 2 s.
 * - `dirty`: the draft has moved from what the payload opened with.
 * - `taken`: the draft as words for another Bluesky app (D-72,
 *   utils/bskyApps.js#takenText), '' with nothing to take.
 *
 * `onView({ uri, handle })` opens the post it made, from the toast's View.
 */
export function useBskyCompose(payload, { onView = null } = {}) {
  const { session, oauthClient, needsSignIn } = useAuth()
  const online = useOnline()
  const p = payload || {}
  const seedMentions = (list) =>
    (list || [])
      .filter((m) => m?.did)
      .map((m) => ({
        did: m.did,
        handle: m.handle ? String(m.handle).replace(/^@/, '') : '',
        displayName: String(m.displayName || '').trim() || undefined,
        status: m.handle ? 'ok' : 'finding',
      }))
  const [message, setMessage] = useState(() => p.message || '')
  const [mentions, setMentions] = useState(() => seedMentions(p.mentions))
  const [posting, setPosting] = useState(false)
  const [error, setError] = useState('')
  const [copied, setCopied] = useState(false)
  const copiedTimer = useRef(null)
  const postingRef = useRef(false)

  // A new payload (not a new object for the same one) reseeds the draft.
  const seed = payload
    ? [p.kind, p.message, p.link, p.trackerUri, (p.mentions || []).map((m) => m?.did).join(',')].join('|')
    : ''
  const seeded = useRef(seed)
  useEffect(() => {
    if (seeded.current === seed) return
    seeded.current = seed
    setMessage(payload?.message || '')
    setMentions(seedMentions(payload?.mentions))
    setPosting(false)
    setError('')
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [seed])

  // A mention given by DID alone gets its handle (the facet is drawn over "@handle").
  const finding = mentions.filter((m) => m.status === 'finding').map((m) => m.did).join(',')
  useEffect(() => {
    if (!finding) return undefined
    let live = true
    for (const did of finding.split(',')) {
      resolveDidToHandle(did)
        .catch(() => null)
        .then((handle) => {
          if (!live) return
          setMentions((list) => list.map((m) => (m.did === did && m.status === 'finding' ? { ...m, handle: handle || '', status: handle ? 'ok' : 'missing' } : m)))
        })
    }
    return () => {
      live = false
    }
  }, [finding])

  useEffect(() => () => copiedTimer.current && clearTimeout(copiedTimer.current), [])

  const people = useMemo(() => postableMentions(mentions), [mentions])
  const { used, left, max, over } = useMemo(() => draftBudget(message, people), [message, people])
  const removeMention = useCallback((did) => setMentions((list) => list.filter((m) => m.did !== did)), [])
  // A session the backend has ended (needsSignIn) can't post either: say so, rather than fail.
  const signedIn = !!(session?.did && oauthClient?.agent) && !needsSignIn
  const canPost = !!payload && !posting && (!!message.trim() || people.length > 0) && over === 0
  const blocker = payload ? composeBlocker({ payload, message, mentions: people, online, signedIn }) : null
  const dirty = draftChanged(payload, message, mentions)

  const post = useCallback(async () => {
    const agent = oauthClient?.agent
    if (!payload || !agent || !session?.did || postingRef.current) return null
    if (composeBlocker({ payload, message, mentions: people, online, signedIn: true })) return null
    postingRef.current = true
    setPosting(true)
    setError('')
    try {
      const res = await sendComposedPost(agent, session.did, { message, mentions: people, embed: p.embed, ogImageUrl: p.ogImageUrl })
      if (p.trackerUri) markTrackerShared(p.trackerUri)
      pushToast('Shared to Bluesky', 'success', 6000, res?.uri && onView ? { label: 'View', onAction: () => onView({ uri: res.uri, handle: session.handle }) } : null)
      return res
    } catch {
      setError('That didn’t post. Your message is still here, so you can try again.')
      return null
    } finally {
      postingRef.current = false
      setPosting(false)
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [payload, oauthClient, session?.did, session?.handle, message, people, online])

  const copyLink = useCallback(async () => {
    if (!p.link) return false
    try {
      await navigator.clipboard.writeText(p.link)
      setCopied(true)
      pushToast(copiedWords(payload), 'success', 2000)
      if (copiedTimer.current) clearTimeout(copiedTimer.current)
      copiedTimer.current = setTimeout(() => setCopied(false), 2000)
      return true
    } catch {
      pushToast('Couldn’t copy the link', 'error')
      return false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [p.link, payload])

  const external = p.embed?.external || null
  const taken = useMemo(() => takenText({ message, mentions: people, link: p.link || external?.uri }), [message, people, p.link, external?.uri])
  return {
    taken,
    message,
    setMessage,
    mentions,
    removeMention,
    used,
    left,
    max,
    over,
    canPost,
    blocker,
    dirty,
    online: !!online,
    posting,
    error,
    post,
    external,
    linkHost: p.link ? hostOf(p.link) : external?.uri ? hostOf(external.uri) : '',
    copied,
    copyLink,
  }
}
