// Sharing a link from Friends and a profile: the system share sheet where
// there is one, else the clipboard. The links go through the /s share route
// (utils/og.js#shareUrl) with your referral code, so they unfurl anywhere
// and a sign-up through one is credited to you (data-map §3.6).
import { shareUrl } from '../../utils/og.js'
import { profilePath } from '../../app/nav.js'
import { pushToast } from '../../state/toastStore.js'

const refOf = (session) => session?.handle || session?.did || undefined

/** The app's invite link with your referral code. */
export function inviteLink(session) {
  return shareUrl({ kind: 'referral', title: 'Track with me', handle: session?.handle, ref: refOf(session), to: '/' })
}

/** A profile's public link, carrying your referral code. */
export function profileLink({ did, handle, name }, session) {
  return shareUrl({ kind: 'profile', title: name || handle || 'A profile', handle, ref: refOf(session), to: profilePath(handle || did) })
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
