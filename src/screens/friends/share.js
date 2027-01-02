// Sharing a link from Friends and a profile: the system share sheet where
// there is one, else the clipboard. An invite is the app's address with your
// referral code, so a sign-up through one is credited to you (data-map §3.6).
// A profile's link is the profile's own address and nothing more: that address
// has a preview of its own, drawn from the public trackers (D-44, docs/OG.md).
import { buildAppLink } from '../../utils/appLink.js'
import { profilePath } from '../../app/nav.js'
import { pushToast } from '../../state/toastStore.js'

const refOf = (session) => session?.handle || session?.did || undefined

/** The app's invite link with your referral code. */
export function inviteLink(session) {
  return buildAppLink({ ref: refOf(session) })
}

/** Invite someone: your invite link in the system share sheet, else copied. */
export const shareInvite = (session) => shareLink({ url: inviteLink(session), title: 'Track with me', text: 'Track habits and goals with me.' }, 'Invite link')

/** A profile's public link: its own address, by handle where there is one. */
export function profileLink({ did, handle }) {
  return buildAppLink({ path: profilePath(handle || did) })
}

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
