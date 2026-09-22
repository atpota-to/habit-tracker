import { useMemo } from 'react'
import PageFrame from './PageFrame.jsx'
import Row, { Group } from './mt/Row.jsx'
import Empty from './mt/Empty.jsx'
import { useAuth } from '../hooks/useAuth.js'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTrackers } from '../state/trackerStore.js'
import { startClock } from '../state/clockStore.js'
import { openPastEntry } from '../state/uiStore.js'
import { SUBSTRATE_META, substrateOf } from '../constants/kinds.js'
import { writeLastClock } from '../utils/homeView.js'

/**
 * A short page of rows that asks WHICH TRACK (docs/multitrack.md §H).
 *
 * Two callers, one shape:
 *  - `mode="record"` (`/record`): the transport's Record button when more than
 *    one time track could take the clock and none has yet. Picking one arms
 *    it, starts its clock and goes back.
 *  - `mode="past"` (`/log/past`): the Log's "Add a past entry" word, which
 *    needs a track before it can open its mechanic. Picking one REPLACES this
 *    page with that track's composer or history, so Back from there returns
 *    to the Log, not to the question.
 */
export default function ChooserPage({ mode = 'record' }) {
  const { trackers } = useTrackers()
  const { session } = useAuth()
  const close = useClosePage(mode === 'record' ? '/' : '/log')
  const record = mode === 'record'

  const options = useMemo(() => {
    const live = trackers.filter((t) => !t.value?.archivedAt)
    const list = record
      ? live.filter((t) => substrateOf(t) === 'time')
      : live.filter((t) => substrateOf(t) !== 'project')
    return list.map((t) => ({
      tracker: t,
      uri: t.uri,
      name: t.value?.name || 'Untitled',
      color: t.value?.color,
      sub: record
        ? (t.value?.categories || [])[0] || SUBSTRATE_META.time?.label || 'Time'
        : SUBSTRATE_META[substrateOf(t)]?.label || '',
    }))
  }, [trackers, record])

  const pick = (o) => {
    if (record) {
      writeLastClock(session?.did, o.uri)
      startClock(o.tracker, { category: (o.tracker.value?.categories || [])[0] || null })
      close()
      return
    }
    openPastEntry(o.tracker, { replace: true })
  }

  return (
    <PageFrame
      title={record ? 'Record' : 'A past entry'}
      back={record ? 'Tracks' : 'Log'}
      onClose={close}
      align="bottom"
    >
      <p className="mt-copy mt-dim mt-mb-3">
        {record
          ? 'Which clock should run? The one you pick is remembered on this device.'
          : 'Which track is it for? Its own way of writing opens next.'}
      </p>
      {options.length === 0 ? (
        <Empty title="Nothing to pick" copy="There is no track here that takes this kind of entry yet." />
      ) : (
        <Group as="ul">
          {options.map((o) => (
            <li key={o.uri}>
              <Row k={o.sub || ''} v={o.name} t="›" swatch={o.color} onClick={() => pick(o)} ariaLabel={o.name} />
            </li>
          ))}
        </Group>
      )}
    </PageFrame>
  )
}
