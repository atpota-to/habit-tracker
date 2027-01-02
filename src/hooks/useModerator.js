// useModerator(): the moderator's side, for a screen (D-66).
//
//   { moderator, did, client, index, state }
//
// `moderator` is true only for a signed-in account the backend's
// MODERATOR_DIDS names, where there is a backend to ask. For anyone else the
// rest is empty and nothing is read. `index` is what stands now
// (utils/moderator.js#standingIndex), read once a session when a screen that
// offers the controls is first drawn.
import { useEffect } from 'react'
import { useAuth } from './useAuth.js'
import { ensureModeration, useModerationState } from '../state/moderationStore.js'
import { moderationEnabled } from '../services/moderationService.js'
import { EMPTY_STANDING } from '../utils/moderator.js'

const NOBODY = Object.freeze({ moderator: false, did: null, client: null, index: EMPTY_STANDING, state: null })

export function useModerator({ load = true } = {}) {
  const { isAuthenticated, moderator, oauthClient, session } = useAuth()
  const did = session?.did || null
  const on = !!isAuthenticated && moderator === true && moderationEnabled && !!did
  const state = useModerationState()
  useEffect(() => {
    if (on && load) ensureModeration(oauthClient, did)
  }, [on, load, did, oauthClient])
  if (!on) return NOBODY
  const mine = state.did === did ? state : null
  return { moderator: true, did, client: oauthClient, index: mine?.index || EMPTY_STANDING, state: mine }
}

export default useModerator
