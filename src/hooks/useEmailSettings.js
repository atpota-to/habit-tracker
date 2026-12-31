// useEmailSettings(active): what the server keeps to reach the account in use
// (D-40), for Settings' Email sheet.
//
//   const { status, email, retry, setNews, saving } = useEmailSettings(open)
//
// status  'checking'  still asking
//         'ready'     `email` is { address, confirmed, news, granted }
//         'failed'    it couldn't be read (never taken for "no address")
//
// Asked each time the sheet opens, since the server reads the address again
// from the account's host on the way, and dropped when it closes: the address
// is never kept on the device. `setNews(yes)` keeps the one choice and
// resolves whether it was kept.
import { useCallback, useEffect, useState } from 'react'
import { loadEmail, setEmailNews, useAuth } from './useAuth.js'
import { useSync } from '../state/syncStore.js'

const CHECKING = { status: 'checking', email: null }

export function useEmailSettings(active = true) {
  const { session } = useAuth()
  const { online } = useSync()
  const did = session?.did || null
  const [state, setState] = useState(CHECKING)
  const [nonce, setNonce] = useState(0)
  const [saving, setSaving] = useState(false)
  useEffect(() => {
    setState(CHECKING)
    if (!active || !did) return undefined
    if (online === false) {
      setState({ status: 'failed', email: null })
      return undefined
    }
    let alive = true
    loadEmail().then((email) => alive && setState(email ? { status: 'ready', email } : { status: 'failed', email: null }))
    return () => {
      alive = false
    }
  }, [active, did, online, nonce])
  const retry = useCallback(() => setNonce((n) => n + 1), [])
  const setNews = useCallback(async (news) => {
    setSaving(true)
    const ok = await setEmailNews(news)
    setSaving(false)
    if (ok) setState((s) => (s.email ? { ...s, email: { ...s.email, news: news === true } } : s))
    return ok
  }, [])
  return { status: state.status, email: state.email, retry, setNews, saving }
}
