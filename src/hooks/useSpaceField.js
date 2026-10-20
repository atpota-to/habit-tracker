// One read of a group's challenge field for every board that asks at once
// (plan P6.10). A group page draws a board per challenge, and every board of
// the same substrate needs the same thing: each member's participant
// records, entries and trackers of that substrate in the space
// (spaceService#loadSpaceChallengeField, the BFF's POST /spaces/read, which
// lists every record per member). Without this, a group with a challenge a
// month fires one identical, heavy read per row on every open.
//
//   loadSpaceFieldShared(oauthClient, space, substrate) → the same promise
//   for every caller asking for (space, substrate) within SHARE_MS of the
//   first, then a fresh read.
//
// The window is short on purpose: it joins the boards that mount together
// (one commit, one tick apart), never a read that began before a change on
// this device (a board asks again only after its writes are up and have
// settled, hooks/useSpaceLeaderboard), so no board is handed a stale field.
import { loadSpaceChallengeField } from '../services/spaceService.js'

const SHARE_MS = 400
const inflight = new Map() // `${space} ${substrate}` -> { at, promise }

export function loadSpaceFieldShared(oauthClient, space, substrate) {
  const key = `${space} ${substrate || ''}`
  const now = Date.now()
  const hit = inflight.get(key)
  if (hit && hit.client === oauthClient && now - hit.at < SHARE_MS) return hit.promise
  const promise = loadSpaceChallengeField(oauthClient, space, substrate)
  const entry = { at: now, client: oauthClient, promise }
  inflight.set(key, entry)
  const drop = () => {
    if (inflight.get(key) === entry) inflight.delete(key)
  }
  promise.then(drop, drop)
  return promise
}

export default loadSpaceFieldShared
