// Sharing one tracker or one log by its link (P19.7, D-44; docs/OG.md, "The
// links the app gives"): which of them have a link to give, and the words.
//
// PURE. The links are screens/friends/share.js's, the menu items
// screens/shared/shareItems.jsx's.
//
// A link is offered exactly where its page has a card of its own
// (utils/pagePreview.js): a public tracker, and a log that shows on its
// owner's profile. One off the profile or in a space gets the app's own card
// wherever it is pasted, so that a preview never says something is there, and
// Share isn't offered for it: making it public comes first.
import { entryOnProfile, feedItemFor } from './feedItem.js'
import { decorateOwnItem, entryNames } from './friendsFeed.js'
import { spaceOfUri } from './spaceUri.js'

/** Has a tracker (`{ uri, space?, value }`) a link with a card of its own? */
export const trackerHasCard = (tracker) => !!tracker?.uri && entryOnProfile(tracker, null)

/** Has one of its entries (`{ uri, value }`)? */
export const entryHasCard = (tracker, entry) => !!entry?.uri && entryOnProfile(tracker, entry)

/**
 * Has a feed item, someone else's entry? The index lists only what is on a
 * profile; one read straight off its owner's host says when it isn't
 * (`offProfile`, feedItem.js#feedItemFromRecords). A project's step and a
 * running clock are no entry.
 */
export const itemHasCard = (item) => !!item?.uri && item.type !== 'milestone' && !item.live && !item.offProfile && !spaceOfUri(item.uri)

/**
 * The action's words. `native`: this browser has a share sheet; without one
 * the link is copied, and the words say that. `what` is left out in a row's
 * own menu, beside Edit and Delete.
 */
export const shareWords = (native, what = '') => (native ? ['Share', what].filter(Boolean).join(' ') : 'Copy link')

/** A card of several logs: which one is asked first (ShareSheet.jsx). */
export const shareOneWords = (native) => (native ? 'Share a link' : 'Copy a link')

/**
 * One of your entries by name, as a friend's feed names it: "Run 8.4 km",
 * "Garden log: Garlic in", a form's row by its tracker alone. A share sheet
 * hands these words to another app, so they are never the history row's own,
 * which your private columns are joined into.
 */
export function entryShareName(tracker, entry) {
  const item = decorateOwnItem(feedItemFor(tracker, entry), tracker)
  if (!item) return ''
  const name = entryNames([item])[0].long
  return item.substrate === 'list' && item.title ? `${name}: ${item.title}` : name
}

/** What the system's share sheet calls it: "Run 8.4 km · Mira Okafor", as the page's own title has it; your own by its name alone. */
export const shareTitle = (what, who = '') => [what, who].filter(Boolean).join(' · ')
