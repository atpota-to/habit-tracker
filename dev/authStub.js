// Harness-only auth stub. Reports an always-signed-in session so the shell
// renders without an OAuth round trip. The agent is a no-op that resolves
// empty — the harness forces navigator.onLine false so the store short-circuits
// to its localStorage snapshot and never actually reads the network.
import { DID } from './seed.mjs'
const ok = () => Promise.resolve({ data: { records: [], cursor: undefined } })
const agent = new Proxy({}, { get: () => new Proxy({}, { get: () => ok }) })
// `?anon=1` reports a signed-OUT session so the sign-in screen (and the
// create-account host chooser) can be looked at too.
const anon = typeof location !== 'undefined' && new URLSearchParams(location.search).get('anon') === '1'
export function hadSession() { return !anon }
export function useAuth() {
  return {
    isReady: true,
    isAuthenticated: !anon,
    authError: null,
    session: { did: DID, handle: 'dame.art' },
    oauthClient: { agent },
    login: () => {},
    logout: () => {},
  }
}
