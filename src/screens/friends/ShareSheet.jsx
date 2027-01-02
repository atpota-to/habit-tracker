// Which log to share, from a card of several (P19.7; spec §6 "Sharing a
// link"). Each log has a page, and so a link and a card, of its own; a card has
// none. So its More menu has one Share, and this asks which: a row for each,
// named as the rest of that menu names them ("Run 8.4 km"). A press shares it
// (or copies its link) and the sheet goes.
import { List, ListRow, ResponsiveSheet, RowIcon } from '../../ui'
import { emojiFor } from '../../utils/trackerGlyph.js'
import { colorOfItem } from '../../utils/friendsFeed.js'
import { shareOneWords } from '../../utils/recordShare.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { canShare } from './share.js'

/** `logs`: `[{ item, name }]`, kept after close so the sheet sinks with its rows; `onPick(log)`. */
export default function ShareSheet({ open, onClose, logs, onPick }) {
  const title = shareOneWords(canShare())
  return (
    <ResponsiveSheet open={open} onClose={onClose} title={title}>
      <List label={title}>
        {logs.map((l) => (
          <ListRow
            key={l.item.uri}
            size="md"
            title={l.name}
            chevron={false}
            leading={<RowIcon size={36} color={colorOfItem(l.item)} icon={<TrackerGlyph emoji={emojiFor({ substrate: l.item.substrate, value: l.item.trackerRecord || l.item.tracker?.value || l.item })} size={18} />} />}
            onClick={() => {
              // Shared first, while the press still counts as one: a browser opens its share sheet for nothing else.
              onPick(l)
              onClose()
            }}
          />
        ))}
      </List>
    </ResponsiveSheet>
  )
}
