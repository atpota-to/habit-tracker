// Updates (D-68) for the screens: what was read, and who may write one.
//
//   useNewsList()        the page: reads the newest as it opens, and again
//                        when the connection is back
//   useNewsItem(rkey)    one update: `{ status, update }`
//   useNewsWriter()      null, or how this device may publish
import { useCallback, useEffect, useMemo, useState } from 'react'
import { NEWS_OWNER_DID, NEWS_OWNER_HANDLE } from '../constants/news.js'
import { loadMoreNews, loadNewsItem, refreshNews, useNews } from '../state/newsStore.js'
import { useOnline } from '../state/syncStore.js'
import { newsUri } from '../utils/news.js'
import { APP_NAME } from '../constants/app.js'
import { useAuth } from './useAuth.js'

const MINUTE = 60 * 1000

export function useNewsList() {
  const news = useNews()
  const online = useOnline()
  useEffect(() => {
    refreshNews({ maxAge: MINUTE })
  }, [online])
  const retry = useCallback(() => refreshNews(), [])
  return {
    // 'loading' until the first answer, then 'ready', else 'error' or 'offline'.
    status: news.status === 'idle' ? 'loading' : news.status,
    updates: news.updates,
    refreshing: news.refreshing,
    stale: news.stale,
    hasMore: !!news.cursor,
    loadingMore: news.loadingMore,
    more: loadMoreNews,
    retry,
  }
}

/**
 * One update. `status`: 'ready' with `update`, 'missing' once the host has
 * said there is no such record, 'loading', 'error' or 'offline'. One the page
 * holds shows at once and is read again behind.
 */
export function useNewsItem(rkey) {
  const news = useNews()
  const online = useOnline()
  const [failed, setFailed] = useState(false)
  const [asking, setAsking] = useState(false)
  const uri = newsUri(rkey)
  const update = useMemo(() => news.updates.find((u) => u.uri === uri) || null, [news.updates, uri])
  const load = useCallback(async () => {
    setAsking(true)
    const res = await loadNewsItem(rkey)
    setAsking(false)
    setFailed(!!res.error)
    return res
  }, [rkey])
  useEffect(() => {
    if (online === false) return
    load()
  }, [load, online])
  const status = update ? 'ready' : news.missing[uri] ? 'missing' : online === false ? 'offline' : failed && !asking ? 'error' : 'loading'
  return { status, update, asking, retry: load }
}

/**
 * How this device may publish, or null when it can't: the app's account is
 * signed in here (state/newsWriter.js). `self`: it is the account in use.
 * `signers`: who an update can be from, `{ did, name, handle }`: the app's
 * account first, then the people signed in here. `me`: the account in use.
 */
export function useNewsWriter() {
  const { accounts, session, isAuthenticated } = useAuth()
  const me = isAuthenticated ? session?.did || null : null
  return useMemo(() => {
    if (!me) return null
    const here = (accounts || []).filter((a) => a.signedIn || a.did === me)
    if (me !== NEWS_OWNER_DID && !here.some((a) => a.did === NEWS_OWNER_DID)) return null
    const people = here.filter((a) => a.did !== NEWS_OWNER_DID).map((a) => ({ did: a.did, name: a.displayName || (a.handle ? `@${a.handle}` : a.did), handle: a.handle || '' }))
    return { self: me === NEWS_OWNER_DID, me, signers: [{ did: NEWS_OWNER_DID, name: APP_NAME, handle: NEWS_OWNER_HANDLE }, ...people] }
  }, [accounts, me])
}
