// Follow all on Friends (D-56): count your Bluesky follows here, or stop,
// with one press. It is Settings' own switch (D-36, trackerStore
// #setBskyGraph): nothing is copied, your Bluesky blocks stay as they were
// set, and whoever you unfollowed only here stays unfollowed. `read` is what
// the page just read of the lists (hooks/useFriendsBluesky), so the people
// behind it answer at once, offline too. Says what it did in a toast, since
// the button can't: the ones who aren't here are followed as they join.
import { getTrackerState, setBskyGraph } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { graphSettings } from '../../utils/bskyGraph.js'
import { FOLLOWING_ALL, STOPPED_ALL } from '../../utils/friendsBluesky.js'

/** Resolves whether it was saved. */
export async function followAll(on, read = null) {
  try {
    const { blocks } = graphSettings(getTrackerState().preferences?.value)
    if (!(await setBskyGraph({ follows: !!on, blocks }, read))) throw new Error('not saved')
    pushToast(on ? FOLLOWING_ALL : STOPPED_ALL, 'info')
    return true
  } catch {
    pushToast('Couldn’t change that. Try again.', 'error')
    return false
  }
}
