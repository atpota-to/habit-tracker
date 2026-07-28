import Sheet from './Sheet.jsx'
import UserProfileBody from './UserProfileBody.jsx'
import ModerationMenu from './ModerationMenu.jsx'
import { useAuth } from '../hooks/useAuth.js'

// Another user's public profile (works for your own DID too — the view others
// see). A thin bottom-sheet wrapper around the shared <UserProfileBody>, which
// the standalone /profile/:actor page (ProfilePage) reuses. Everything shown is
// public data; degrades gracefully while the AppView consumer is dark.
//
// GRAIN: there is no sheet-scoped identity treatment any more — the body is the
// same flat run of rows in the sheet and on the page, so no wrapper class.
export default function UserProfileSheet({ open, did, actor, tab, onClose }) {
  const { session } = useAuth()
  const isMe = did && did === session?.did
  // THE TITLE IS THE SUBJECT. "Profile" spent a 2u header line on a noun, while
  // the person's actual name sat below it and truncated (at 320px "Marguerite
  // Vandermeulen" needs 208px and had 161px). The name goes up top where the
  // line is full width; the block below keeps the avatar and handle.
  //
  // Wrapped in a `.g-trunc` span deliberately: `.g-sheet-title` is `display:
  // flex`, so `text-overflow: ellipsis` on the div never reaches a bare text
  // run and a long name is HARD-CUT ("Marguerite Vanderr" at 320px, 254px of
  // text in a 189px cell). `.g-sheet-title > *` is the primitive's own hook for
  // exactly this; it can come out when the flex container handles the string
  // case itself.
  const name = isMe ? 'Your public profile' : actor?.displayName || (actor?.handle ? `@${actor.handle}` : 'Profile')
  const title = <span className="g-trunc">{name}</span>
  // The ⋯ moderation menu lives in the sheet HEADER (not repeated inside the
  // identity block) — ModerationMenu renders nothing for your own DID, so the
  // header action self-hides on your own profile. The handle rides `actor` when
  // the sheet was opened from a card that carried it; the report flow works
  // with just the DID otherwise.
  return (
    <Sheet
      open={open}
      onClose={onClose}
      title={title}
      headerActions={did && <ModerationMenu target={{ type: 'account', did, handle: actor?.handle }} />}
    >
      <UserProfileBody did={did} actor={actor} tab={tab} active={open} hideModeration hideName={!isMe} />
    </Sheet>
  )
}
