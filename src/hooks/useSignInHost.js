// useSignInHost(): the host the account in use signs in at ('bsky.social'),
// for the words and the link of Delete account. The backend says it with the
// session (`issuer`, oauth-client-backend.js); an older backend doesn't, and
// then it is found from the account's own identity.
//
// `{ host, busy, failed, again }`: `host` null while it isn't known.
import { useCallback, useEffect, useState } from 'react'
import { useAuth } from './useAuth.js'
import { resolveSignInHost } from '../services/identityService.js'

const hostOf = (url) => {
  try {
    return url ? new URL(url).host : null
  } catch {
    return null
  }
}

export function useSignInHost() {
  const { session, oauthClient } = useAuth()
  const did = session?.did || null
  const said = hostOf(oauthClient?.issuer)
  const [found, setFound] = useState({ did: null, host: null, failed: false })
  const [tries, setTries] = useState(0)
  useEffect(() => {
    if (!did || said) return undefined
    const ctrl = new AbortController()
    resolveSignInHost(did, { signal: ctrl.signal })
      .then((host) => setFound({ did, host, failed: !host }))
      .catch(() => {})
    return () => ctrl.abort()
  }, [did, said, tries])
  const again = useCallback(() => {
    setFound({ did: null, host: null, failed: false })
    setTries((n) => n + 1)
  }, [])
  const mine = found.did === did ? found : { host: null, failed: false }
  const host = said || mine.host
  return { host, busy: !!did && !host && !mine.failed, failed: !host && mine.failed, again }
}

export default useSignInHost
