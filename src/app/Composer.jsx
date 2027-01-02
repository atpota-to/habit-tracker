// Composer: the Bluesky composer (plan P6.14, data-map §6.15; no artboard, so
// it is the sheet anatomy of D4b and D14: a phone sheet, a centred dialog
// from 1000px). Opened by state/uiStore.js#openBskyCompose through
// app/overlays.js and drawn by OverlayHost, so it never interrupts a
// check-in (overlays.js#holdsCompose holds it until the summary).
//
//   the message     a TextArea with the budget ("275 left", "167 left,
//                   mentions included"); over the limit it says by how much
//                   and Post waits. On desktop it takes focus with the caret
//                   after the words
//   mentions        removable chips (removing one takes it out of the post);
//                   a DID given without a handle is looked up first, and one
//                   that can't be found says who it was
//   the link card   what Bluesky will draw: the card image (best effort,
//                   only once it has loaded), the host, the title, the words
//   Copy link       the share link, with a toast naming what was copied
//   Open in another app   the words and the link taken to another Bluesky app
//                   to post from there (D-70): the one picked in Settings
//                   ("Open in Anisota"), else the list of them. It closes
//                   here once it has gone. Not in a first auto-share's
//                   preview, where only Post says yes to the later ones; it
//                   waits for a connection and for something to take
//   Post            postService.sendComposedPost (network, never the
//                   outbox). When it can't go (offline, signed out, in a
//                   space, empty, too long) it stays focusable with
//                   aria-disabled and its reason (the line by it, or the
//                   field's error), and the reason is announced once. While
//                   it posts it is busy (focus stays on it), and Cancel, the
//                   close button and the chips' remove buttons stay in place
//                   but inert. Posted: it closes and toasts "Shared to
//                   Bluesky" with View. Not posted: the draft stays, the
//                   sheet says so, and focus is still on Post to try again.
//
// A tracker's FIRST auto-share opens here as a preview (`payload.firstRun`,
// trackerStore.maybeAutoShare). Posting it is the consent: its one sentence
// says that once this one posts, later posts go out without asking, and the
// hook marks the tracker shared only after a post (markTrackerShared). Not
// now, Esc, the scrim and the close button skip this one post and record
// nothing, so the next post opens here again; the toast says so and offers
// Turn off. A post about a tracker off your profile (an auto-share, or a
// settings preview naming it in `subject`) says it is public on Bluesky
// anyway; a settings preview passes its draft's `visibility`, so a choice
// made but not saved already reads in that sentence.
//
// While the draft differs from what it opened with (or it is posting), the
// overlay is busy (overlays.js#setOverlayBusy), so a pending app update waits.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Chip, FieldLabel, Icons, PrivacyNote, ResponsiveSheet, TextArea } from '../ui'
import { useBskyApp } from '../hooks/useBskyApp.js'
import { useBskyCompose } from '../hooks/useBskyCompose.js'
import { saveShareConfig, trackerByUri, useTrackers } from '../state/trackerStore.js'
import { pushToast } from '../state/toastStore.js'
import { isTouchDevice } from '../utils/device.js'
import {
  blockerAnnouncement,
  budgetWords,
  composerPrivacy,
  firstRunLine,
  isComposable,
  mentionWords,
  namesSpace,
  notNowWords,
  offProfileName,
  overWords,
} from '../utils/shareCompose.js'
import { takeWords } from '../utils/bskyApps.js'
import { openOnBluesky } from './bluesky.js'
import { getOverlays, setOverlayBusy } from './overlays.js'
import s from './Composer.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
/** View, once it is posted: in the app picked, else the list of them (D-70). */
const viewPost = ({ uri, handle }) => openOnBluesky({ kind: 'post', uri, handle })

export default function Composer({ open, payload, onClose }) {
  const p = payload || {}
  const c = useBskyCompose(payload, { onView: viewPost })
  // The Bluesky app picked in Settings (D-70), which View and the way to another app go to.
  const bskyApp = useBskyApp()
  const { trackers } = useTrackers()
  // The tracker the post is about: an auto-share's, or a preview's `subject`.
  const aboutUri = p.trackerUri || p.subject || null
  const tracker = aboutUri ? trackers.find((t) => t.uri === aboutUri) || null : null
  const firstRun = !!(p.firstRun && p.trackerUri)
  const name = String(tracker?.value?.name || '').trim()
  // Off your profile (not in a space: that is refused outright), yet the post
  // is public. A settings preview's draft visibility stands in for the saved one.
  const offProfile = offProfileName(tracker, { visibility: p.visibility })
  // Refused before it draws: nothing to post, or something in a private space.
  const [refused] = useState(() => !isComposable(payload) || namesSpace(payload))
  const [touch] = useState(() => isTouchDevice())
  const messageRef = useRef(null)
  const postRef = useRef(null)
  const removeRefs = useRef(new Map())
  const settled = useRef(false)
  const mentionsId = useId()
  const messageId = useId()
  const reasonId = useId()
  const errorId = useId()

  // The overlay this composer draws (OverlayHost hands it the payload, not the id).
  const overlayId = useMemo(() => getOverlays().open.find((o) => o.kind === 'compose' && o.payload === payload)?.id || null, [payload])
  const busy = c.dirty || c.posting
  useEffect(() => {
    if (overlayId) setOverlayBusy(overlayId, busy)
  }, [overlayId, busy])

  const told = useRef(false)
  useEffect(() => {
    if (!refused || told.current) return
    told.current = true
    if (namesSpace(payload)) pushToast('That’s in a private space, so it isn’t posted to Bluesky.')
    onClose?.()
    // Once, on open.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  // On desktop the field has focus: put the caret after the seeded words, so typing adds to them.
  useEffect(() => {
    const el = messageRef.current
    if (touch || !el) return
    const n = el.value.length
    try {
      el.setSelectionRange(n, n)
      el.scrollTop = el.scrollHeight
    } catch {
      // Not a text field any more (refused); nothing to place.
    }
    // Once, on open.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [])

  if (refused) return null

  // Not now, the close button, Esc and the scrim are one answer to a
  // first-run preview: not this one. Nothing is recorded, so the next post
  // opens here again (only Post says yes to the later ones). Never while a
  // post is on its way.
  const dismiss = () => {
    if (c.posting) return
    if (firstRun && !settled.current) {
      settled.current = true
      const uri = p.trackerUri
      pushToast(notNowWords(name), 'info', 8000, {
        label: 'Turn off',
        onAction: () => {
          const t = trackerByUri(uri)
          if (!t) return
          saveShareConfig(t, { ...(t.value?.share || {}), enabled: false })
          pushToast(`${name || 'This tracker'} won’t post to Bluesky.`)
        },
      })
    }
    onClose?.()
  }

  const send = async () => {
    if (c.blocker || !c.canPost) return
    const res = await c.post()
    if (res) {
      settled.current = true
      onClose?.()
      return
    }
    // Not posted: the draft stays, and so does focus, on Post, to try again.
    const panel = postRef.current?.closest('[role="dialog"]')
    if (!panel?.contains(document.activeElement)) postRef.current?.focus()
  }

  // To another app (D-70): its words are over there now, so this one closes.
  const take = () =>
    openOnBluesky(
      { kind: 'compose', text: c.taken },
      {
        onOpened: () => {
          settled.current = true
          onClose?.()
        },
      },
    )

  // A removed chip takes its focused button with it: focus the next chip's,
  // else the one before, else the message.
  const remove = (did) => {
    const list = c.mentions
    const i = list.findIndex((m) => m.did === did)
    const next = list[i + 1] || list[i - 1] || null
    c.removeMention(did)
    setTimeout(() => {
      const el = next ? removeRefs.current.get(next.did) : null
      ;(el?.isConnected ? el : messageRef.current)?.focus()
    }, 0)
  }

  const budget = { used: c.used, left: c.left, max: c.max, over: c.over }
  const over = overWords(budget, c.mentions)
  // The field's error says why when it is too long; anything else is a line by Post.
  const reason = c.blocker && c.blocker.kind !== 'over' ? c.blocker.text : ''
  const blocked = !!c.blocker || !c.canPost
  const external = c.external
  // Post points at whatever says why it waits (the field's error is `<id>-error`, ui/Field.jsx#useFieldIds).
  const describedBy = [over && `${messageId}-error`, reason && reasonId, c.error && errorId].filter(Boolean).join(' ') || undefined

  return (
    <ResponsiveSheet
      open={open}
      onClose={dismiss}
      title="Post to Bluesky"
      description={firstRun ? firstRunLine(name) : undefined}
      initialFocus={touch ? undefined : messageRef}
      closeDisabled={c.posting}
      footer={
        <>
          <Button variant="secondary" onClick={dismiss} aria-disabled={c.posting ? 'true' : undefined}>
            {firstRun ? 'Not now' : 'Cancel'}
          </Button>
          {/* Never natively disabled: it keeps focus while it posts and after a failure, and reads its reason while it waits. */}
          <Button
            ref={postRef}
            full
            onClick={send}
            busy={c.posting}
            busyLabel="Posting"
            aria-disabled={!c.posting && blocked ? 'true' : undefined}
            aria-describedby={describedBy}
          >
            Post
          </Button>
        </>
      }
    >
      <div className={s.body}>
        <TextArea
          ref={messageRef}
          id={messageId}
          label="Message"
          rows={5}
          value={c.message}
          onChange={(e) => c.setMessage(e.target.value)}
          hint={budgetWords(budget, c.mentions) || undefined}
          error={over || undefined}
          readOnly={c.posting}
          autoComplete="off"
        />

        {c.mentions.length > 0 && (
          <div className={s.group}>
            <FieldLabel id={mentionsId} as="span">
              Mentions
            </FieldLabel>
            <ul role="list" aria-labelledby={mentionsId} className={s.chips}>
              {c.mentions.map((m) => {
                const w = mentionWords(m)
                return (
                  <Chip
                    key={m.did}
                    as="li"
                    tone="neutral"
                    onRemove={() => remove(m.did)}
                    removeDisabled={c.posting}
                    removeLabel={w.remove}
                    removeRef={(el) => {
                      if (el) removeRefs.current.set(m.did, el)
                      else removeRefs.current.delete(m.did)
                    }}
                    className={cx(s.chip, m.status !== 'ok' && s.chipQuiet)}
                  >
                    {w.text}
                  </Chip>
                )
              })}
            </ul>
          </div>
        )}

        {external && <LinkCard external={external} host={c.linkHost} image={p.ogImageUrl} />}

        {(p.link || !firstRun) && (
          <div className={s.tools}>
            {p.link && (
              <Button variant="secondary" size="sm" onClick={c.copyLink}>
                Copy link
              </Button>
            )}
            {!firstRun && (
              <Button variant="secondary" size="sm" onClick={take} disabled={!c.taken || !c.online || c.posting}>
                {takeWords(bskyApp)}
              </Button>
            )}
          </div>
        )}

        <PrivacyNote kind="public">{composerPrivacy({ payload, mentions: c.mentions, offProfile })}</PrivacyNote>

        {reason && (
          <p id={reasonId} className={s.reason}>
            <Icons.alert size={16} />
            <span>{reason}</span>
          </p>
        )}
        {c.error && (
          <p id={errorId} className={s.reason} role="alert">
            <Icons.alert size={16} />
            <span>{c.error}</span>
          </p>
        )}
        {/* Why Post started to wait, said once (the words don't change with each key). */}
        <p className="sr" role="status" aria-live="polite">
          {blockerAnnouncement(c.blocker)}
        </p>
      </div>
    </ResponsiveSheet>
  )
}

// The link card as Bluesky draws it: the image on top once it has loaded
// (the OG function may not be deployed; nothing waits for it), then the
// host, the title and the words.
function LinkCard({ external, host, image }) {
  const [shown, setShown] = useState(false)
  return (
    <div className={s.card} role="group" aria-label="Link card">
      {image && (
        <img
          src={image}
          alt=""
          className={s.thumb}
          data-shown={shown || undefined}
          onLoad={(e) => setShown(e.currentTarget.naturalWidth > 1)}
          onError={() => setShown(false)}
        />
      )}
      <div className={s.cardText}>
        {host && <span className={s.cardHost}>{host}</span>}
        {external.title && <span className={s.cardTitle}>{external.title}</span>}
        {external.description && <span className={s.cardDesc}>{external.description}</span>}
      </div>
    </div>
  )
}
