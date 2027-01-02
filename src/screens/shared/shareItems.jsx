// Share, for a More menu (P19.7, D-44; spec §6 "Sharing a link"): a tracker's
// link or one log's, each its page's own address, so what is pasted shows that
// page's card (docs/OG.md). The system's share sheet where there is one, else
// the link is copied and the item says so.
//
//   items: [shareTrackerItem(tracker, { session, who }), reportItem(…), …].filter(Boolean)
//
// Each is null where the link would have no card of its own: off a profile, or
// in a space (utils/recordShare.js). `session` is who shares it (credited in
// the link), `who` whose it is, left out for your own.
import { Icons } from '../../ui'
import { entryHasCard, entryShareName, shareTitle, shareWords, trackerHasCard } from '../../utils/recordShare.js'
import { canShare, entryLink, shareLink, trackerLink } from '../friends/share.js'

/** The action's icon: what the press does here, share or copy. */
export const shareIcon = (size = 18) => (canShare() ? <Icons.share size={size} /> : <Icons.copy size={size} />)

/** One log's link, shared now: `name` is "Run 8.4 km". */
export const shareEntry = ({ uri, name, who = '' }, session) => shareLink({ url: entryLink(uri, session), title: shareTitle(name, who) })

/** The item that shares a tracker (`{ uri, space?, value }`), or null. */
export function shareTrackerItem(tracker, { session = null, who = '' } = {}) {
  if (!trackerHasCard(tracker)) return null
  return {
    label: shareWords(canShare(), 'this tracker'),
    icon: shareIcon(),
    onSelect: () => shareLink({ url: trackerLink(tracker.uri, session), title: shareTitle(tracker.value?.name || 'A tracker', who) }),
  }
}

/** The item that shares one of your entries from its own row, or null: "Share", beside Edit and Delete, which wear no icons. */
export function shareEntryItem(tracker, entry, { session = null } = {}) {
  if (!entryHasCard(tracker, entry)) return null
  return { label: shareWords(canShare()), onSelect: () => shareEntry({ uri: entry.uri, name: entryShareName(tracker, entry) }, session) }
}
