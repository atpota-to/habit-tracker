// The sheet of someone else's tracker's tile, on Discover and on a profile's
// Trackers (spec §10.46; data-map §3.4): what Track this too would copy, said
// before you copy it. A tile says what kind of tracker it is, or its owner's
// figure; a press on it opens this, a sheet on a phone and a dialog on
// desktop, with the rest of the public record
// (utils/friendsProfile.js#discoverDetails):
//
//   - the tracker's emoji and name, and its description;
//   - Kind, Goal, and how it is set up (a form's columns, a clock's
//     categories, a notes tracker's choices, a project's steps);
//   - Whose it is, the way to its owner's profile (left out on that profile,
//     `showOwner={false}`);
//   - what a copy takes, then Track this too. Once you have your copy the
//     action is Tracking it, the way to it, as on the tile.
//
// Nothing of its owner's entries: their figures are on their profile.
//
// Track this too closes the sheet and copies (trackToo.js: who can see a
// health tracker is asked first, and the toast offers Open). Until the store
// has loaded your trackers the action holds, as the tile's does: busy while
// they load, held with the reason when they couldn't or wait on a
// connection, and the sheet stays. Signed out (a profile opened from a shared
// link, D-22) there is no account to copy it into: the sheet only reads, with
// no action and no line about a copy.
//
// `row` is the tile's discovery row, or null while closed; what it showed
// stays drawn while it sinks.
import { useRef } from 'react'
import { Link } from 'react-router-dom'
import { Button, Icons, List, ListRow, ResponsiveSheet, RowIcon } from '../../ui'
import { openTracker, profilePath } from '../../app/nav.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { discoverDetails } from '../../utils/friendsProfile.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { TRACK_TOO_WAITS, trackThisToo } from './trackToo.js'
import s from './Friends.module.css'

const COPY_NOTE = 'Track this too makes your own copy: the same setup, none of their entries.'

export default function DiscoverSheet({ row, copy, showOwner = true, onClose }) {
  const last = useRef(null)
  if (row) last.current = { row, copy }
  const own = useOwnRecords()
  const signedOut = useSignedOut()
  const shown = last.current
  if (!shown) return null

  const d = discoverDetails(shown.row)
  const mine = shown.copy
  const waits = mine ? null : TRACK_TOO_WAITS[own]
  const held = !!waits && own !== 'wait'
  const byline = shown.row.handle ? `@${shown.row.handle}` : ''

  const track = () => {
    // trackThisToo says why it holds; the sheet stays for that.
    if (!waits) onClose?.()
    trackThisToo(shown.row)
  }
  const openCopy = () => {
    onClose?.()
    openTracker(mine.uri)
  }

  return (
    <ResponsiveSheet
      open={!!row}
      onClose={onClose}
      title={d.title}
      leading={<RowIcon color={d.color} icon={<TrackerGlyph emoji={d.emoji} size={20} />} />}
      footer={
        signedOut ? undefined : mine ? (
          <Button full variant="secondary" icon={<Icons.check size={16} strokeWidth={2.6} />} onClick={openCopy} aria-label={`Tracking it. Open your copy of ${d.title}`}>
            Tracking it
          </Button>
        ) : (
          <Button
            full
            icon={<Icons.plus size={14} strokeWidth={2.8} />}
            busy={own === 'wait'}
            busyLabel="Loading your trackers"
            aria-disabled={held ? 'true' : undefined}
            onClick={track}
          >
            Track this too
          </Button>
        )
      }
    >
      <div className={s.discSheet}>
        {d.description && <p className={s.discAbout}>{d.description}</p>}
        <List label="About this tracker">
          {d.rows.map((r) =>
            r.wide ? <ListRow key={r.key} title={r.label} subtitle={r.value} /> : <ListRow key={r.key} size="md" title={r.label} value={r.value} />,
          )}
          {showOwner && <ListRow size="md" title="Whose it is" value={byline || 'See their profile'} href={profilePath(shown.row.did)} linkAs={Link} onClick={onClose} />}
        </List>
        {!mine && !signedOut && <p className={s.discNote}>{held ? waits.toast : COPY_NOTE}</p>}
      </div>
    </ResponsiveSheet>
  )
}
