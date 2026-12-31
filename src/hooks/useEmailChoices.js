import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import { mayWrite } from '../state/deletionStore.js'
import { fetchEmailChoices, saveEmailChoices } from '../services/emailService.js'

const NONE = { known: false, email: null, confirmed: false, news: false, notifications: false }

/**
 * Settings → Email: the address the account's host gave at sign-in and the
 * two opt-in choices (services/emailService.js).
 *
 * Returns `{ known, email, confirmed, news, notifications, saving, set }`.
 * `known` is false until the first read lands; `email` is null when no
 * address is kept (Settings then shows no Email rows). `set(key, on)` saves
 * one choice ('news' | 'notifications'), showing it at once and putting it
 * back with a toast if the save fails.
 *
 * `enabled: false` reads nothing: the address is asked for only where it is
 * shown. It lives in this hook's memory and nowhere else on the device.
 * Nothing is read or saved for an account on its way out (architecture rule
 * 17, deletionStore's mayWrite), asked again after each wait.
 */
export function useEmailChoices({ enabled = true } = {}) {
  const { oauthClient, isAuthenticated, session } = useAuth()
  const did = session?.did || null
  const [state, setState] = useState(NONE)
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    let live = true
    if (!enabled || !isAuthenticated || !did || !mayWrite(did)) {
      setState(NONE)
      return undefined
    }
    fetchEmailChoices(oauthClient).then((r) => {
      if (live && r.ok && mayWrite(did)) setState({ known: true, email: r.email, confirmed: r.confirmed, news: r.news, notifications: r.notifications })
    })
    return () => {
      live = false
    }
  }, [enabled, isAuthenticated, did]) // eslint-disable-line react-hooks/exhaustive-deps

  const set = useCallback(
    async (key, on) => {
      if (key !== 'news' && key !== 'notifications') return
      if (!did || !mayWrite(did)) return
      const before = state
      setState({ ...state, [key]: on })
      setSaving(true)
      const r = await saveEmailChoices(oauthClient, { [key]: on })
      setSaving(false)
      if (!mayWrite(did)) return
      if (r.ok) {
        setState({ known: true, email: r.email, confirmed: r.confirmed, news: r.news, notifications: r.notifications })
      } else {
        setState(before)
        pushToast('Couldn’t save your email choice. Try again.', 'error')
      }
    },
    [state, oauthClient, did],
  )

  return { ...state, saving, set }
}
