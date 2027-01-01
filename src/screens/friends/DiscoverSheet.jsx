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
// The action and its line are TrackTooFoot.jsx's. Signed out (a profile opened
// from a shared link, D-22) there is no account to copy it into: the sheet
// only reads, with no action and no line about a copy.
//
// `row` is the tile's discovery row, or null while closed; what it showed
// stays drawn while it sinks.
import { useRef } from 'react'
import { Link } from 'react-router-dom'
import { List, ListRow, ResponsiveSheet, RowIcon } from '../../ui'
import { profilePath } from '../../app/nav.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { discoverDetails } from '../../utils/friendsProfile.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import TrackTooFoot, { useTrackTooNote } from './TrackTooFoot.jsx'
import s from './Friends.module.css'

/** The rows of `discoverDetails`: a list of names reads under its label, anything else beside it. */
export const detailRows = (rows) => rows.map((r) => (r.wide ? <ListRow key={r.key} title={r.label} subtitle={r.value} /> : <ListRow key={r.key} size="md" title={r.label} value={r.value} />))

export default function DiscoverSheet({ row, copy, showOwner = true, onClose }) {
  const last = useRef(null)
  if (row) last.current = { row, copy }
  const signedOut = useSignedOut()
  const shown = last.current
  const note = useTrackTooNote(shown?.copy)
  if (!shown) return null

  const d = discoverDetails(shown.row)
  const byline = shown.row.handle ? `@${shown.row.handle}` : ''

  return (
    <ResponsiveSheet
      open={!!row}
      onClose={onClose}
      title={d.title}
      leading={<RowIcon color={d.color} icon={<TrackerGlyph emoji={d.emoji} size={20} />} />}
      footer={signedOut ? undefined : <TrackTooFoot row={shown.row} copy={shown.copy} title={d.title} onClose={onClose} />}
    >
      <div className={s.discSheet}>
        {d.description && <p className={s.discAbout}>{d.description}</p>}
        <List label="About this tracker">
          {detailRows(d.rows)}
          {showOwner && <ListRow size="md" title="Whose it is" value={byline || 'See their profile'} href={profilePath(shown.row.did)} linkAs={Link} onClick={onClose} />}
        </List>
        {note && !signedOut && <p className={s.discNote}>{note}</p>}
      </div>
    </ResponsiveSheet>
  )
}
