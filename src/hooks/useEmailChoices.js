import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { pushToast } from '../state/toastStore.js'
import { fetchEmailChoices, saveEmailChoices } from '../services/emailService.js'

/**
 * Settings → Email: the address the account's host gave at sign-in and the
 * two opt-in choices (services/emailService.js).
 *
 * Returns `{ known, email, confirmed, news, notifications, saving, set }`.
 * `known` is false until the first read lands; `email` is null when no
 * address is kept (Settings then shows no Email rows). `set(key, on)` saves
 * one choice ('news' | 'notifications'), showing it at once and putting it
 * back with a toast if the save fails.
 */
export function useEmailChoices() {
  const { oauthClient, isAuthenticated, session } = useAuth()
  const did = session?.did || null
  const [state, setState] = useState({ known: false, email: null, confirmed: false, news: false, notifications: false })
  const [saving, setSaving] = useState(false)

  useEffect(() => {
    let live = true
    if (!isAuthenticated) {
      setState({ known: false, email: null, confirmed: false, news: false, notifications: false })
      return undefined
    }
    fetchEmailChoices(oauthClient).then((r) => {
      if (live && r.ok) setState({ known: true, email: r.email, confirmed: r.confirmed, news: r.news, notifications: r.notifications })
    })
    return () => {
      live = false
    }
  }, [isAuthenticated, did]) // eslint-disable-line react-hooks/exhaustive-deps

  const set = useCallback(
    async (key, on) => {
      if (key !== 'news' && key !== 'notifications') return
      const before = state
      setState({ ...state, [key]: on })
      setSaving(true)
      const r = await saveEmailChoices(oauthClient, { [key]: on })
      setSaving(false)
      if (r.ok) {
        setState({ known: true, email: r.email, confirmed: r.confirmed, news: r.news, notifications: r.notifications })
      } else {
        setState(before)
        pushToast('Couldn’t save your email choice. Try again.', 'error')
      }
    },
    [state, oauthClient],
  )

  return { ...state, saving, set }
}
