// Sharing a link from Friends and a profile: the system share sheet where
// there is one, else the clipboard. An invite has an address of its own that
// says who is inviting, and to what where it is to a challenge or a group
// (D-78, utils/inviteLink.js), so a sign-up through one can be credited to you
// (data-map §3.6).
// A profile's link is the profile's own address and nothing more: that address
// has a preview of its own, drawn from the public trackers (D-44, docs/OG.md).
// A tracker's link and a log's are their pages' own addresses too, by DID, as
// the app shows them (a handle can change, and the link outlives it), with
// who shared it in `?ref=` (P19.7).
import { buildAppLink, buildInviteLink } from '../../utils/appLink.js'
import { activityPath, profilePath, trackerPath } from '../../app/nav.js'
import { pushToast } from '../../state/toastStore.js'

/** Your invite link: to the app, or with `to` to a challenge or a group (utils/inviteLink.js). */
export function inviteLink(session, to = null) {
  return buildInviteLink({ handle: session?.handle, did: session?.did, to }) || buildAppLink({})
}

/** A profile's public link: its own address, by handle where there is one. */
export function profileLink({ did, handle }) {
  return buildAppLink({ path: profilePath(handle || did) })
}

// A record's page, crediting whoever shares it. A DID keeps its colons, which
// an address may hold: the link is read by people.
const recordLink = (path, session) => buildAppLink({ path: path.replace(/%3A/gi, ':'), ref: session?.handle || session?.did || undefined })

/** One public tracker's link, yours or anyone's (utils/recordShare.js says which have one). */
export const trackerLink = (uri, session) => recordLink(trackerPath(uri), session)

/** One public log's link: its own page, with its replies. */
export const entryLink = (uri, session) => recordLink(activityPath(uri), session)

/** Copy words to the clipboard; resolves true when it worked. */
export async function copyText(text) {
  try {
    if (navigator?.clipboard?.writeText) {
      await navigator.clipboard.writeText(text)
      return true
    }
  } catch {
    /* fall through to the old way */
  }
  try {
    const el = document.createElement('textarea')
    el.value = text
    el.setAttribute('readonly', '')
    el.style.position = 'fixed'
    el.style.opacity = '0'
    document.body.appendChild(el)
    el.select()
    const ok = document.execCommand('copy')
    el.remove()
    return ok
  } catch {
    return false
  }
}

export const canShare = () => typeof navigator !== 'undefined' && typeof navigator.share === 'function'

/** Copy a link and say so in a toast. */
export async function copyLink(url, what = 'Link') {
  const ok = await copyText(url)
  pushToast(ok ? `${what} copied` : 'Couldn’t copy the link', ok ? 'success' : 'error', 3000)
  return ok
}

/** The system share sheet, else copy. A cancelled share says nothing. */
export async function shareLink({ url, title, text }, what = 'Link') {
  if (canShare()) {
    try {
      await navigator.share({ url, title, text })
      return true
    } catch (e) {
      if (e?.name === 'AbortError') return false
    }
  }
  return copyLink(url, what)
}
