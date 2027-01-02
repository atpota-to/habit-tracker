// Community challenges (D-81): the one read of them.
//
// They are one account's public records (constants/community.js), so they are
// read from its own host, with no session and no index between: whoever asks
// gets the same answer, signed in or not. Each is held to what a record of
// the app's can say (utils/foreign.js), as any other account's challenge is.
// A read that failed throws, and is never none (architecture rule 9).
//
// Making one, changing one and joining one are any challenge's
// (trackerStore's createChallenge, updateChallenge and joinChallenge).
import { COMMUNITY_OWNER_DID, COMMUNITY_PAGE } from '../constants/community.js'
import { fromTheirHost, listRecordsFromPds } from '../utils/didResolver.js'
import { communityOf } from '../utils/community.js'
import { TRACKER_COLLECTIONS } from './trackerService.js'

/** The community challenges, newest first: `[{ uri, cid, value }]`, out of that account's newest page of them. */
export async function readCommunity() {
  const page = await fromTheirHost(COMMUNITY_OWNER_DID, (pds) => listRecordsFromPds(pds, COMMUNITY_OWNER_DID, TRACKER_COLLECTIONS.challenge, { limit: COMMUNITY_PAGE }))
  // A page of something else in the host's place (a sign-in page for a hotel's network) isn't an empty list.
  if (!Array.isArray(page?.records)) throw new Error('No answer')
  return communityOf(page.records)
}
