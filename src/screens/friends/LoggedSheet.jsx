// What a friend logged, in full (spec §6 "What a friend logged", §10.72): a
// press on a chip of a FriendCard, on its note or on its route opens this, a
// sheet on a phone and a dialog on desktop, over the feed it was pressed in.
//
//   - the tracker's emoji and name, who logged it and when;
//   - what was logged (utils/friendsFeed.js#cardLog): the figure, what was
//     written with it, a line for each log where there are several, its route;
//   - About this tracker: its description, how this week is going, its kind,
//     its goal and how it is set up (the rows Discover's sheet says,
//     DiscoverSheet.jsx), and the way to its own page;
//   - the like and the replies (`like`, `thread`: the card's own, since a
//     card has one thread for everything on it, so its figures and these
//     agree);
//   - Share (`onShare`: this log's own link, P19.7), where it has one;
//   - Track this too (TrackTooFoot.jsx).
//
// How this week is going is read from the index when the sheet opens
// (usePeopleWeek), only where it says more than the log does
// (friendsProfile.js#weekAddsUp) and the log is this week's, so the figure is
// there to be found and its row never comes and goes.
//
// Yours has no About and nothing to copy: its action is the way to your
// tracker. On the entry's own page the thread is already on the page, so the
// card passes none. Signed out (a public page, D-22) the sheet only reads.
//
// `log` is null while the card holds it no more (it was deleted meanwhile):
// what it showed stays, and stays drawn while the sheet sinks.
import { useRef } from 'react'
import { Link } from 'react-router-dom'
import { Button, DotLine, IconButton, List, ListRow, ResponsiveSheet, RowIcon, Section, Skeleton } from '../../ui'
import { openTracker, trackerPath } from '../../app/nav.js'
import { useTrackers } from '../../state/trackerStore.js'
import { usePeopleWeek } from '../../hooks/usePeopleWeek.js'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { weekWindow } from '../../utils/dates.js'
import { discoverDetails, trackerHead, weekAddsUp } from '../../utils/friendsProfile.js'
import { emojiFor } from '../../utils/trackerGlyph.js'
import { shareWords } from '../../utils/recordShare.js'
import RouteFigure from '../shared/RouteFigure.jsx'
import { shareIcon } from '../shared/shareItems.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { detailRows } from './DiscoverSheet.jsx'
import TrackTooFoot, { useTrackTooNote } from './TrackTooFoot.jsx'
import { canShare } from './share.js'
import s from './LoggedSheet.module.css'

export default function LoggedSheet({ open, onClose, log, person, name, mine = false, now, like, thread, onShare }) {
  const last = useRef(null)
  if (log) last.current = log
  const shown = last.current
  const signedOut = useSignedOut()
  const { trackers } = useTrackers()
  const record = shown?.record || null
  const about = !!record && !!shown.trackerUri && !mine
  const row = about ? { uri: shown.trackerUri, did: person.did, handle: person.handle, kind: shown.substrate, name: shown.name, record } : null
  const copy = about ? (trackers || []).find((t) => t.value?.source?.uri === row.uri) || null : null
  const note = useTrackTooNote(copy)
  const thisWeek = about && (record.visibility || 'public') === 'public' && weekAddsUp(row) && shown.item.date >= weekWindow(now, now).cols[0].key
  const week = usePeopleWeek(person.did, { now, active: thisWeek })
  if (!shown) return null

  // This log is one of the week's, so a week with none in it is a failed read.
  const logged = (thisWeek && !week.loading && week.byTracker[row.uri]) || []
  const head = logged.length ? trackerHead(row, logged, now, { partial: week.partial }) : null
  const details = about ? discoverDetails(row, { now }) : null
  const emoji = emojiFor({ substrate: shown.substrate, value: record || shown.item })
  const toOwn = () => {
    onClose?.()
    openTracker(shown.trackerUri)
  }
  const track = about && !signedOut
  const share = onShare ? <IconButton label={shareWords(canShare(), 'this check-in')} icon={shareIcon(20)} size="lg" onClick={onShare} /> : null

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={shown.name}
      description={<DotLine text={[name, shown.when].filter(Boolean).join(' · ')} />}
      leading={<RowIcon color={shown.color} icon={<TrackerGlyph emoji={emoji} size={20} />} />}
      footer={
        track ? (
          <>
            {share}
            <TrackTooFoot row={row} copy={copy} title={shown.name} onClose={onClose} />
          </>
        ) : mine && shown.trackerUri ? (
          <>
            {share}
            <Button full variant="secondary" onClick={toOwn}>{`Open ${shown.name}`}</Button>
          </>
        ) : undefined
      }
    >
      <div className={s.sheet}>
        {(shown.figure || shown.lines.length > 0 || shown.route) && (
          <div className={s.logged}>
            {shown.figure && <p className={s.figure}>{shown.figure}</p>}
            {shown.lines.length > 0 && (
              <ul role="list" className={s.lines} aria-label="Logged">
                {shown.lines.map((l) => (
                  <li key={l.id} className={s.line}>
                    {l.head && <strong className={s.head}>{l.head}</strong>}
                    {l.text && <span className={s.text}>{l.text}</span>}
                  </li>
                ))}
              </ul>
            )}
            {shown.route && (
              <div className={s.route}>
                <RouteFigure polyline={shown.route.polyline} color={shown.route.color} label={shown.route.label} size="lg" tone="surface" />
              </div>
            )}
          </div>
        )}

        {about && (
          <Section title="About this tracker" headingLevel={3}>
            {details.description && <p className={s.about}>{details.description}</p>}
            <List label="About this tracker">
              {thisWeek && (week.loading || head) && (
                <ListRow size="md" title={head?.label || 'This week'} value={week.loading ? <Skeleton width={72} height={14} /> : [head.value, head.unit].filter(Boolean).join(' ')} />
              )}
              {detailRows(details.rows)}
              <ListRow size="md" title="Open the tracker" href={trackerPath(row.uri)} linkAs={Link} onClick={onClose} />
            </List>
            {track && note && <p className={s.copy}>{note}</p>}
          </Section>
        )}

        {thread && (
          <Section title={shown.others ? 'Replies to this check-in' : 'Replies'} headingLevel={3} action={like || undefined}>
            {thread}
          </Section>
        )}
      </div>
    </ResponsiveSheet>
  )
}
