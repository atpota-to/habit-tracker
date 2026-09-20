import Sheet from './mt/Sheet.jsx'
import FeedInspector from './FeedInspector.jsx'
import { trackOf } from '../utils/feedTimeline.js'

// THE THREAD — MULTITRACK §H "Activity detail".
//
// On a phone the selected mark opens as a sheet: the same inspector block the
// desktop feed shows in its right-hand column (who and what, the figure, the
// words, who noted it), then the replies as lines and a reply Jot.
//
// The shell owns the scrim and Escape (Layout's SheetBackdrop), so this one
// draws neither.
export default function ActivityDetailSheet({ open, uri, item, onClose }) {
  return (
    <Sheet
      open={open}
      onClose={onClose}
      scrim={false}
      flush
      title={item ? trackOf(item) : 'Mark'}
      left={
        <button type="button" className="mt-s mt-dim" onClick={onClose}>
          Close
        </button>
      }
    >
      <FeedInspector uri={uri} item={item} onClose={onClose} head="Selected mark" />
    </Sheet>
  )
}
