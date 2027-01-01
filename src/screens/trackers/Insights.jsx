// Trackers, Insights (plan P23.3, D-47; spec §6 "Trends and Insights"; no
// artboard): the place's third view beside the list and the board. Where a
// tracker's page charts one tracker, this looks across them: three figures
// for the period, what changed against the period before, how the week
// usually goes, and two trackers seen together.
//
// Only ever your own. It reads the store's whole rows (private parts
// joined), trackers in your private spaces included, and everything on it is
// worked out here from what is already on the device (utils/insights.js):
// nothing is stored, nothing is sent, and the page's foot says so. A tracker
// whose trend reads a private column waits while the parts load and is
// never drawn as nothing (architecture rule 9).
//
// The address holds what is looked at, so a link can open it narrowed:
// `?scope=` (an area, a check-in, or the trackers kept just for you),
// `?period=` (week, month, year), `?at=` (a day inside the period) and
// `?a=&b=` (the two trackers Seen together compares, by rkey):
// app/nav.js#insightsPath. The header's search narrows the trackers listed.
import { useCallback, useId, useMemo, useState } from 'react'
import { Link, useSearchParams } from 'react-router-dom'
import { Card, Empty, HBar, IconButton, Icons, PageBody, RowIcon, Segmented, Select, Skeleton, SparkPair, Swap, Tick, WeekGrid } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { trackerPath } from '../../app/nav.js'
import { areaMembersOf, goalHeld, useAreaPartsState, useCheckinConfig, useCheckinOccurrences, usePartsState, useTrackers } from '../../state/trackerStore.js'
import { deviceSettingsFor, useCheckinDevice } from '../../state/checkinDevice.js'
import { useOnline } from '../../state/syncStore.js'
import { useLoadErrorCard } from '../../state/loadErrorStore.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useReader } from '../../hooks/useReader.js'
import { SPACE_TYPES, SPACE_COPY } from '../../constants/spaces.js'
import { areaFolders } from '../../utils/areas.js'
import { privatePartsHold } from '../../utils/fieldPrivacy.js'
import { parseSpaceUri, rkeyOfUri } from '../../utils/spaceUri.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { trendBasis, trendReadsPrivate } from '../../utils/trend.js'
import {
  INSIGHT_PERIODS,
  checkinsTile,
  daysLoggedTile,
  goalsTile,
  insightPeriod,
  insightScopes,
  insightTrackers,
  insightsFootLine,
  scopedTrackers,
  seenTogether,
  shiftPeriod,
  togetherDefaults,
  weekGrid,
  whatChanged,
} from '../../utils/insights.js'
import { TrackersHeader, TrackersPhoneTop } from './TrackersTop.jsx'
import { ListState } from './Trackers.jsx'
import LoadNotice, { loadNotice } from '../shared/LoadNotice.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { useTrackersView } from './useTrackersView.js'
import s from './Trackers.module.css'
import i from './Insights.module.css'

const inPersonalSpace = (t) => parseSpaceUri(t?.space || t?.uri || '')?.type === SPACE_TYPES.personal
const inAnySpace = (t) => !!parseSpaceUri(t?.space || t?.uri || '')

/* ==========================================================================
   The address
   ========================================================================== */

function useInsightsParams() {
  const [params, setParams] = useSearchParams()
  const set = useCallback(
    (patch) => {
      setParams(
        (prev) => {
          const next = new URLSearchParams(prev)
          for (const [k, v] of Object.entries(patch)) {
            if (v) next.set(k, v)
            else next.delete(k)
          }
          return next
        },
        { replace: true },
      )
    },
    [setParams],
  )
  return {
    scope: params.get('scope') || '',
    period: params.get('period') || 'month',
    at: params.get('at') || '',
    a: params.get('a') || '',
    b: params.get('b') || '',
    set,
  }
}

/* ==========================================================================
   The parts
   ========================================================================== */

// A row's lock or eye-slash: the row's own name says it in words (row.label).
function Mark({ mark }) {
  if (mark === 'space') return <Icons.lock size={13} className={i.mark} />
  if (mark === 'off-profile') return <Icons.eyeOff size={13} className={i.mark} />
  return null
}

function Tiles({ tiles, drawKey }) {
  if (!tiles.length) return null
  return (
    <ul role="list" className={i.tiles} data-count={tiles.length}>
      {tiles.map((t, n) => (
        <li key={t.key} className={i.tile} style={{ '--i': n }}>
          <span className={i.tileLabel}>{t.label}</span>
          <Tick key={drawKey} className={i.tileValue}>
            {t.value}
          </Tick>
          {t.note && <span className={i.tileNote}>{t.note}</span>}
        </li>
      ))}
    </ul>
  )
}

function ChangeRow({ row, drawKey, n }) {
  const color = colorIdOf(row.tracker)
  return (
    <li className={i.row} data-label={color} style={{ '--i': n }}>
      {/* One run of hidden words names the row (the name first, as it is drawn); the drawn parts are for the eye. */}
      <Link to={trackerPath(row.uri)} className={i.rowLink}>
        <RowIcon color={color} icon={<TrackerGlyph tracker={row.tracker} />} />
        <span className={i.rowText} aria-hidden="true">
          <span className={i.rowName}>
            <span className={i.rowNameWords}>{row.name}</span>
            <Mark mark={row.mark} />
          </span>
          {row.pending ? <Skeleton width={132} height={12} /> : <span className={i.rowChange} data-direction={row.direction}>{row.change}</span>}
        </span>
        {row.pending ? (
          <Skeleton width={72} height={20} className={i.rowSpark} />
        ) : (
          <SparkPair now={row.spark.now} before={row.spark.before} lo={row.spark.lo} hi={row.spark.hi} drawKey={drawKey} className={i.rowSpark} />
        )}
        <span className={i.rowFigure} aria-hidden="true">
          {row.pending ? (
            <Skeleton width={44} height={16} />
          ) : (
            <>
              <Tick className={i.rowValue}>{row.figure.value || '–'}</Tick>
              {row.figure.unit && <span className={i.rowUnit}>{row.figure.unit}</span>}
            </>
          )}
        </span>
        <span className="sr">{row.label}</span>
      </Link>
    </li>
  )
}

function WhatChanged({ rows, period, drawKey, query, onClear }) {
  return (
    <Card title="What changed" headingLevel={2} pad="list" className={i.card} data-part="changed">
      <p className={i.legend} aria-hidden="true">
        <span className={i.legendItem}>
          <span className={i.legendLine} data-which="now" />
          {period.label}
        </span>
        <span className={i.legendItem}>
          <span className={i.legendLine} data-which="before" />
          {period.prev.label}
        </span>
      </p>
      {rows.length ? (
        <ul role="list" className={i.rows}>
          {rows.map((row, n) => (
            <ChangeRow key={row.uri} row={row} drawKey={drawKey} n={n} />
          ))}
        </ul>
      ) : query ? (
        <p className={i.quiet}>
          No tracker matches “{query}”.{' '}
          <button type="button" className={i.inlineAction} onClick={onClear}>
            Clear the search
          </button>
        </p>
      ) : (
        <p className={i.quiet}>
          Nothing logged {period.said === period.label ? `in ${period.label}` : period.said} or the {period.kind} before.
        </p>
      )}
    </Card>
  )
}

function YourWeek({ grid, drawKey }) {
  if (!grid) return null
  return (
    <Card title="Your week" headingLevel={2} meta={grid.since} className={i.card} data-part="week">
      <WeekGrid
        label={grid.label}
        legend={['Rarely', 'Always']}
        drawKey={drawKey}
        rows={grid.rows.map((r) => ({
          key: r.uri,
          name: r.name,
          color: colorIdOf(r.tracker),
          cells: r.cells,
          head: (
            <span className={i.gridHead}>
              <TrackerGlyph tracker={r.tracker} size={15} />
              <span className={i.gridName}>{r.name}</span>
            </span>
          ),
        }))}
      />
      {grid.sentence && <p className={i.sentence}>{grid.sentence}</p>}
    </Card>
  )
}

function SeenTogether({ options, a, b, setPair, result }) {
  const pickA = useId()
  if (options.length < 2) return null
  const color = a ? colorIdOf(a) : undefined
  return (
    <Card title="Seen together" headingLevel={2} className={i.card} data-part="together">
      <div className={i.pair}>
        <Select
          id={pickA}
          look="sunken"
          label="Compare"
          lead="Compare"
          value={a?.uri || ''}
          placeholder="Choose"
          onChange={(uri) => setPair(uri, b?.uri === uri ? a?.uri : b?.uri)}
          options={options}
        />
        <Select
          look="sunken"
          label="On days with"
          lead="on days with"
          value={b?.uri || ''}
          placeholder="Choose"
          onChange={(uri) => setPair(a?.uri === uri ? b?.uri : a?.uri, uri)}
          options={options}
        />
      </div>
      {result ? (
        <Swap view={`${a?.uri}|${b?.uri}`} className={i.together}>
          <p className={i.headline}>{result.headline}</p>
          {result.ready && (
            <div data-label={color}>
              <HBar
                layout="rows"
                tone="surface"
                label={result.label}
                segments={result.rows.map((r) => ({ label: r.label, value: r.value, display: r.text }))}
              />
            </div>
          )}
          <p className={i.note}>{result.note}</p>
        </Swap>
      ) : (
        <p className={i.note}>Pick two trackers with entries to see one on the days with the other, and on the days without.</p>
      )}
    </Card>
  )
}

/* ==========================================================================
   The screen
   ========================================================================== */

export default function Insights() {
  const titleId = useId()
  const phone = useIsMobile()
  const online = useOnline()
  const now = useMinute()
  const reader = useReader()
  const store = useTrackers()
  const view = useTrackersView()
  const [searchOpen, setSearchOpen] = useState(false)
  const q = useInsightsParams()
  const partsState = usePartsState()
  const areaParts = useAreaPartsState()
  const config = useCheckinConfig()
  const records = useCheckinOccurrences()
  const device = useCheckinDevice()
  const { trackers, entriesByTracker, folders, folderParts } = store
  const day = `${now.getFullYear()}-${now.getMonth()}-${now.getDate()}`

  const live = useMemo(() => insightTrackers(trackers), [trackers])
  const total = (trackers || []).filter((t) => !t.value?.archivedAt).length
  const blocked = ListState({ status: store.status, total, query: '', onClear: null, online, phone })
  const notice = blocked ? null : loadNotice({ ...store, total, online })
  useLoadErrorCard(store.status === 'error')

  // What a tracker's trend reads here, and whether it must wait for its
  // private parts: a part not read is never read as nothing.
  const holdOf = useCallback((t) => privatePartsHold(t, entriesByTracker?.[t.uri], partsState), [entriesByTracker, partsState])
  const basisOf = useCallback(
    (t) => {
      const own = trendBasis(t)
      if (!own || !trendReadsPrivate(t, own)) return own
      return holdOf(t) === 'unavailable' ? trendBasis(t, { viewer: true }) : own
    },
    [holdOf],
  )
  const waits = useCallback(
    (t) => {
      const own = trendBasis(t)
      return !!own && trendReadsPrivate(t, own) && holdOf(t) === 'loading'
    },
    [holdOf],
  )

  const checkinList = useMemo(() => {
    const v = config?.value && typeof config.value === 'object' ? config.value : config || {}
    const list = (Array.isArray(v.checkins) ? v.checkins : []).filter((c) => c && typeof c.id === 'string')
    return { list, pausedUntil: v.pausedUntil, pauses: v.pauses }
  }, [config])

  const scopes = useMemo(
    () =>
      insightScopes({
        trackers,
        areas: areaFolders(folders).map((f) => ({ rkey: rkeyOfUri(f.uri), name: f.value?.name, uris: areaMembersOf(f).order })),
        checkins: checkinList.list.map((c) => ({ id: c.id, name: String(c.name || '').trim() ? `${String(c.name).trim()} check-in` : 'Your check-in', uris: c.trackers })),
        isPrivate: inPersonalSpace,
      }),
    // `folderParts` and `areaParts`: areaMembersOf joins the areas' private parts from the store.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [trackers, folders, folderParts, areaParts, checkinList],
  )
  const scope = scopes.find((x) => x.value === q.scope) || scopes[0]
  const period = useMemo(
    () => insightPeriod(q.period, q.at, now),
    // The day, not the minute.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [q.period, q.at, day],
  )
  const inScope = useMemo(() => scopedTrackers(trackers, scope), [trackers, scope])
  const shown = useMemo(() => scopedTrackers(trackers, scope, view.query), [trackers, scope, view.query])

  const tiles = useMemo(
    () =>
      [
        daysLoggedTile(inScope, entriesByTracker, period, now),
        // Where the goals stand is about now: said only while the period is the one running.
        period.current ? goalsTile(inScope, entriesByTracker, { now, waits: (t) => !!goalHeld(t, entriesByTracker?.[t.uri]) }) : null,
        // Check-ins are the account's, not a scope's: said only over everything or one check-in.
        scope.kind === 'all'
          ? checkinsTile(checkinList, records, period, { deviceFor: deviceSettingsFor, now })
          : scope.kind === 'checkin'
            ? checkinsTile({ ...checkinList, list: checkinList.list.filter((c) => `checkin:${c.id}` === scope.value) }, records, period, { deviceFor: deviceSettingsFor, now })
            : null,
      ].filter(Boolean),
    // `device` is the snapshot deviceSettingsFor reads; `partsState` what goalHeld reads.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [inScope, entriesByTracker, period, day, scope, checkinList, records, device, partsState],
  )
  const rows = useMemo(
    () => whatChanged(shown, entriesByTracker, period, { basisOf, waits }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [shown, entriesByTracker, period, basisOf, waits, reader],
  )
  const grid = useMemo(
    () => weekGrid(shown, entriesByTracker, { now, basisOf, waits }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [shown, entriesByTracker, day, basisOf, waits],
  )

  // Seen together: the two named in the address, else the pair it opens on.
  const byRkey = useMemo(() => new Map(live.map((t) => [rkeyOfUri(t.uri), t])), [live])
  const defaults = useMemo(
    () => togetherDefaults(inScope, entriesByTracker, { now, basisOf, waits }),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [inScope, entriesByTracker, day, basisOf, waits],
  )
  const pickedA = byRkey.get(q.a) || null
  const pickedB = byRkey.get(q.b) || null
  const a = pickedA || (pickedB && defaults[0]?.uri === pickedB.uri ? defaults[1] : defaults[0]) || null
  const b = pickedB || (a && defaults[1]?.uri === a.uri ? defaults[0] : defaults[1]) || null
  const pairOptions = useMemo(() => {
    const list = [...inScope]
    for (const t of [a, b]) if (t && !list.some((x) => x.uri === t.uri)) list.push(t)
    return list.filter((t) => (entriesByTracker?.[t.uri] || []).length > 0 && !waits(t)).map((t) => ({ value: t.uri, label: t.value?.name || 'Untitled' }))
  }, [inScope, a, b, entriesByTracker, waits])
  const together = useMemo(
    () => (a && b && !waits(a) && !waits(b) ? seenTogether(a, b, entriesByTracker?.[a.uri] || [], entriesByTracker?.[b.uri] || [], { now, basisA: basisOf(a), basisB: basisOf(b) }) : null),
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [a, b, entriesByTracker, day, basisOf, waits, reader],
  )
  const setPair = (ua, ub) => q.set({ a: ua ? rkeyOfUri(ua) : '', b: ub ? rkeyOfUri(ub) : '' })

  const drawKey = `${period.kind}:${period.key}:${scope.value}`
  const earlier = shiftPeriod(period, -1, now)
  // The period after: the one running now is the address with no `at`.
  const goLater = () => {
    if (period.current) return
    const next = shiftPeriod(period, 1, now)
    q.set({ at: next && !insightPeriod(period.kind, next, now).current ? next : '' })
  }
  const anyPrivate = inScope.some(inAnySpace)
  const nothingYet = !live.some((t) => (entriesByTracker?.[t.uri] || []).length > 0)

  const scopeSelect =
    scopes.length > 1 ? (
      <Select
        look={phone ? 'bare' : 'outline'}
        size={phone ? 'sm' : 'md'}
        label="Show"
        lead={phone ? undefined : 'Show'}
        value={scope.value}
        onChange={(v) => q.set({ scope: v, a: '', b: '' })}
        options={scopes.map((x) => ({ value: x.value, label: phone && x.kind === 'all' ? 'Everything' : x.label }))}
      />
    ) : null

  const content = nothingYet ? (
    <Empty className={s.empty} title="Nothing to show yet">
      Insights fill in as you log: what changed since last month, how your week goes, and how two trackers move together.
    </Empty>
  ) : (
    <div className={i.page}>
      <div className={i.tools}>
        {scopeSelect}
        <div className={i.stepper}>
          <IconButton size="sm" label={`Earlier ${period.kind}`} icon={<Icons.chevronLeft size={18} />} onClick={() => q.set({ at: earlier })} />
          <Tick className={i.periodLabel}>{period.label}</Tick>
          <IconButton
            size="sm"
            label={`Later ${period.kind}`}
            icon={<Icons.chevronRight size={18} />}
            aria-disabled={period.current || undefined}
            onClick={goLater}
          />
        </div>
        <Segmented
          className={i.kinds}
          label="Period"
          stretch={phone}
          value={period.kind}
          onChange={(v) => q.set({ period: v === 'month' ? '' : v, at: '' })}
          items={INSIGHT_PERIODS}
        />
      </div>
      <Tiles tiles={tiles} drawKey={drawKey} />
      <div className={i.columns}>
        <WhatChanged rows={rows} period={period} drawKey={drawKey} query={view.query.trim()} onClear={() => view.setQuery('')} />
        <div className={i.side}>
          <YourWeek grid={grid} drawKey={drawKey} />
          <SeenTogether options={pairOptions} a={a} b={b} setPair={setPair} result={together} />
        </div>
      </div>
      <p className={i.foot}>
        {insightsFootLine({ anyPrivate })}
        {anyPrivate ? ` ${SPACE_COPY.notEncrypted}` : ''}
      </p>
    </div>
  )

  return (
    <Screen name="trackers-insights" labelledBy={titleId}>
      <div className={s.room}>
        <div className={s.boardCol}>
          <TrackersHeader view="insights" titleId={titleId} phone={phone} query={view.query} setQuery={view.setQuery} search={view.search} searchOpen={searchOpen} setSearchOpen={setSearchOpen} />
          <PageBody className={s.body}>
            {phone && <TrackersPhoneTop view="insights" query={view.query} setQuery={view.setQuery} search={view.search} searchOpen={searchOpen} setSearchOpen={setSearchOpen} />}
            {!blocked && <LoadNotice notice={notice} className={s.loadNote} />}
            {blocked || content}
          </PageBody>
        </div>
      </div>
    </Screen>
  )
}
