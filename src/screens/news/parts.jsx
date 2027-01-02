// What the Updates pages share (D-68): who signed an update, its picture,
// sharing one, and the gate a write goes through.
import { useCallback, useEffect, useState } from 'react'
import { Link } from 'react-router-dom'
import { AlertIcon, Avatar, BrandMark, Button, ResponsiveSheet } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { openAccounts } from '../../app/overlays.js'
import { APP_NAME } from '../../constants/app.js'
import { NEWS_OWNER_DID, NEWS_WRITES } from '../../constants/news.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useProfiles } from '../../hooks/useProfiles.js'
import { useWriteAccess } from '../../hooks/useWriteAccess.js'
import { pushToast } from '../../state/toastStore.js'
import { openBskyCompose } from '../../state/uiStore.js'
import { buildAppLink } from '../../utils/appLink.js'
import { resolveImageUrl } from '../../utils/images.js'
import { newsItemPath } from '../../utils/news.js'
import { NEWS_COPY, excerpt, newsDay, shareMessage, writeWords } from '../../utils/newsEdit.js'
import { externalEmbed } from '../../utils/richtext.js'
import { shareLink } from '../friends/share.js'
import s from './News.module.css'

/** The people who signed it, by name: `{ did, name, avatar }`, `name` '' until it is known. */
function useSigners(by) {
  const rows = useProfiles(by)
  return by.map((did) => {
    const p = rows.find((r) => r.did === did)
    return { did, known: !!p, name: p?.displayName || (p?.handle ? `@${p.handle}` : ''), avatar: p?.avatar || '' }
  })
}

/** When it came out, and whether it was changed since: "2 January 2027 · Edited". */
export function When({ update }) {
  return (
    <>
      <time dateTime={update.publishedAt}>{newsDay(update.at)}</time>
      {update.updatedAt ? ` · ${NEWS_COPY.edited}` : null}
    </>
  )
}

/** Who it is from: the person who signed it, else the app. Their face, their name, and when. */
export function Byline({ update, signedOut = false }) {
  const [person] = useSigners(update.by.slice(0, 1))
  // A name that can't be had: it is still the app's own account that published it.
  const app = !person || (person.known && !person.name)
  return (
    <div className={s.byline}>
      {app ? <BrandMark size={40} /> : <Avatar name={person.name || '·'} src={person.avatar || undefined} size={40} />}
      <div className={s.bylineWords}>
        <p className={s.bylineName}>{app ? APP_NAME : signedOut || !person.name ? person.name || '\u00a0' : <Link to={profilePath(person.did)}>{person.name}</Link>}</p>
        <p className={s.when}>
          <When update={update} />
        </p>
      </div>
    </div>
  )
}

/** Its picture, from the app's own account. What it shows is said in the text (the record has no words for it). */
export function Cover({ blob }) {
  const [url, setUrl] = useState(null)
  const [gone, setGone] = useState(false)
  useEffect(() => {
    let here = true
    setGone(false)
    resolveImageUrl(NEWS_OWNER_DID, { image: blob }).then((u) => here && setUrl(u))
    return () => {
      here = false
    }
  }, [blob])
  if (gone) return null
  return <div className={s.cover}>{url && <img src={url} alt="" onError={() => setGone(true)} />}</div>
}

const linkOf = (update, session) => buildAppLink({ path: newsItemPath(update.rkey), ref: session?.handle || session?.did || undefined })

/** The share sheet, else copy the link. */
export const shareUpdate = (update, session) => shareLink({ url: linkOf(update, session), title: update.title }, 'Link')

/** The Bluesky composer with its title and its link's card, as the account in use. */
export function shareToBluesky(update, session) {
  const link = linkOf(update, session)
  openBskyCompose({ kind: 'news', message: shareMessage(update), link, embed: externalEmbed({ uri: link, title: update.title, description: excerpt(update) }) })
}

/** Say a write that failed, unless a sheet is already saying why. */
export function sayFailure(res, fallback) {
  if (!res || res.ok || res.asked) return
  pushToast(writeWords(res.error, fallback), 'error')
}

/**
 * The gate a write goes through. Sign-in doesn't ask to publish updates
 * (backend/lib/scopes.js), and only the app's own account can be asked, from
 * inside it: so in that account this sends it to its server to allow it, and
 * in any other offers the switch. `guard(write)` runs the write and opens the
 * sheet when it is known not to be allowed, or the host said so.
 *
 * `returnPath`: where the trip or the switch comes back to. `onLeave()`:
 * called as the page is about to go, to keep what was written.
 */
export function useNewsGate(writer, returnPath, { onLeave } = {}) {
  const self = !!writer?.self
  const access = useWriteAccess(NEWS_WRITES, { returnPath })
  const { switchAccount } = useAuth()
  const [open, setOpen] = useState(false)
  const [switching, setSwitching] = useState(false)
  const known = self ? access.allowed : null
  const guard = useCallback(
    async (write) => {
      if (known === false) {
        setOpen(true)
        return { ok: false, asked: true }
      }
      const res = await write()
      if (res && !res.ok && res.error?.code === 'SCOPE_MISSING') {
        setOpen(true)
        return { ...res, asked: true }
      }
      return res
    },
    [known],
  )
  const toOwner = useCallback(async () => {
    setSwitching(true)
    onLeave?.()
    const res = await switchAccount(NEWS_OWNER_DID, { to: returnPath })
    if (res?.ok) return // the page is reloading as the other account
    setSwitching(false)
    setOpen(false)
    // It asks there what has to be settled first (a change not sent yet, a sign-in that ended).
    openAccounts()
  }, [switchAccount, returnPath, onLeave])
  const allow = async () => {
    onLeave?.()
    if (await access.ask()) setOpen(false)
  }
  const words = NEWS_COPY.allow
  const sheet = (
    <ResponsiveSheet
      open={open}
      onClose={() => setOpen(false)}
      title={self ? words.title : words.switchTitle}
      description={[self ? words.line : words.switchLine, onLeave ? words.kept : ''].filter(Boolean).join(' ')}
      footer={
        self ? (
          <Button full busy={access.asking} busyLabel="Leaving for your account’s server" onClick={allow}>
            {words.action}
          </Button>
        ) : (
          <Button full busy={switching} busyLabel="Switching" onClick={toOwner}>
            {words.switchAction}
          </Button>
        )
      }
    >
      {self && access.error ? (
        <p className={s.alert} role="alert">
          <AlertIcon />
          <span>{access.error}</span>
        </p>
      ) : null}
    </ResponsiveSheet>
  )
  return { guard, sheet, toOwner, switching }
}
