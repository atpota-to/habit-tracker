import { Line } from './mt/log/index.js'
import { openActivity } from '../state/uiStore.js'
import { whoOf, trackOf, clockOf, feedEntryText } from '../utils/feedTimeline.js'
import { useAuth } from '../hooks/useAuth.js'

// ONE ACTIVITY, AS ONE LINE — MULTITRACK §F.
//
// The card is gone: a feed item is a line of the Log (time · who · track ·
// entry · their total), and pressing it opens the thread, where the words,
// the images, the replies and the moderation actions live. The Sessions
// screen builds its own <Log> out of the same lines; this wrapper is for the
// surfaces that show a bare run of them (the profile's Activity tab), so they
// keep their import and their props.
//
// `showActor={false}` (a profile, where every line is by the same person)
// drops the WHO column's name — the page has already said who this is.
export default function FeedActivityCard({ item, hideFollow = false, showActor = true }) {
  const { session } = useAuth()
  if (!item) return null
  return (
    <div className="mt-feed-lines">
      <Line
        time={clockOf(item)}
        swatch={item.color || null}
        who={showActor ? whoOf(item, session?.did) : undefined}
        track={trackOf(item)}
        entry={feedEntryText(item)}
        total={item.total || ''}
        onPress={() => openActivity(item.uri, item)}
      />
    </div>
  )
}
