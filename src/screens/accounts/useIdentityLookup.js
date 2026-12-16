// useIdentityLookup(): look up the account behind a typed handle before the
// trip to its host (services/identityService.js#resolveSignInIdentity), for
// the sign-in page and the Accounts sheet's Add an account. One lookup at a
// time: a new one, cancel() or unmounting drops the last. It takes at least
// FINDING_MIN_MS, as anisota's does, so a fast answer doesn't flash the
// button's spinner. Resolves `{ identity }` (with `host`, possibly null),
// `{ error: 'not-found' | 'failed' }` or `{ aborted: true }`.
import { useCallback, useEffect, useRef } from 'react'
import { resolveSignInIdentity } from '../../services/identityService.js'
import { IdentityNotFoundError } from '../../utils/signInIdentity.js'

export const FINDING_MIN_MS = 450

const waitUntil = (at) => new Promise((r) => setTimeout(r, Math.max(0, at - Date.now())))

export function useIdentityLookup() {
  const ctrl = useRef(null)
  useEffect(() => () => ctrl.current?.abort(), [])

  const cancel = useCallback(() => {
    ctrl.current?.abort()
    ctrl.current = null
  }, [])

  const lookup = useCallback(async (value) => {
    ctrl.current?.abort()
    const c = typeof AbortController !== 'undefined' ? new AbortController() : null
    ctrl.current = c
    const settle = Date.now() + FINDING_MIN_MS
    try {
      const identity = await resolveSignInIdentity(value, { signal: c?.signal })
      await waitUntil(settle)
      return c?.signal.aborted ? { aborted: true } : { identity }
    } catch (error) {
      if (c?.signal.aborted) return { aborted: true }
      await waitUntil(settle)
      if (c?.signal.aborted) return { aborted: true }
      return { error: error instanceof IdentityNotFoundError ? 'not-found' : 'failed' }
    } finally {
      if (ctrl.current === c) ctrl.current = null
    }
  }, [])

  return { lookup, cancel }
}

export default useIdentityLookup
