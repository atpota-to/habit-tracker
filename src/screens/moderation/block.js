// Block someone, with Undo (data-map §2.15): the one block action every
// moderation surface uses (the block confirm in profile/Moderation.jsx, and
// "Block them too" on the report sheet once a report is sent).
//
// Blocking writes through the offline-first store (`blockUser`), which also
// drops your follow of them; Undo unblocks and, when there was a follow,
// puts it back. They are never told.
import { blockUser, followUser, isFollowing, unblockUser } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { whoWords } from '../../utils/moderation.js'

/** Block someone, and offer Undo that also restores a follow the block dropped. */
export function blockWithUndo(person) {
  const did = person?.did
  if (!did) return
  const wasFollowing = isFollowing(did)
  const done = blockUser(did)
  pushToast(`Blocked ${whoWords(person)}`, 'info', 5000, {
    label: 'Undo',
    onAction: async () => {
      // The block writes, then drops the follow: let it finish first, so
      // the follow put back here is the last word.
      await done?.catch?.(() => {})
      await unblockUser(did)
      if (wasFollowing) await followUser(did)
    },
  })
}

/** The line that says what a block does, beside every Block that asks first. */
export const BLOCK_WORDS = 'You won’t see each other’s check-ins, likes or replies here, and you’ll stop following them. They aren’t told.'
