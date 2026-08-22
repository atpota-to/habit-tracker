import { useMemo, useState } from 'react'
import { Plus, Pencil, Share2 } from 'lucide-react'
import { useTrackers, widgetsForDashboard } from '../state/trackerStore.js'
import { openDashboardEdit, openWidgetEdit, openBskyCompose, openDetail } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { pluralize } from '../utils/format.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import { substrateOf } from '../constants/kinds.js'
import { dailyItemCounts, dailyDurationTotals } from '../utils/analytics.js'
import { lastNDays } from '../utils/metrics.js'
import TrackerGlyph from './TrackerGlyph.jsx'
import DashboardWidget from './DashboardWidget.jsx'
import PageHead from './grain/PageHead.jsx'
import Section from './grain/Section.jsx'
import Row, { Group } from './grain/Row.jsx'
import CoreSample from './grain/CoreSample.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Btn from './grain/Btn.jsx'
import EmptyState from './grain/EmptyState.jsx'

// The window every core sample is read over: four weeks, today at the right edge.
const CORE_DAYS = 28
// Substrates that carry datapoints (project milestones aren't a daily series).
const CORED = ['number', 'time', 'list', 'dataset']

// Collapse a tracker's raw entries into one datapoint per local day, per
// substrate — the same projection utils/analytics.js does for the charts, so
// there is exactly one source of series maths.
function dailySeries(substrate, raw) {
  if (substrate === 'time') return dailyDurationTotals(raw)
  if (substrate === 'list' || substrate === 'dataset') return dailyItemCounts(raw)
  return raw
}

// THE CORE SAMPLE: one band per tracker, 28 day cells, today at the right edge.
// Filled = the day was logged; `--hr` = a day that passed empty; transparent =
// before the tracker existed. Read as a column it is a geological core, and it
// needs no legend.
function buildCores(trackers, entriesByTracker) {
  const out = []
  for (const t of trackers) {
    if (t.value?.archivedAt) continue
    const substrate = substrateOf(t)
    if (!CORED.includes(substrate)) continue
    const born = String(t.value?.createdAt || '').slice(0, 10)
    const raw = entriesByTracker[t.uri] || []
    const days = lastNDays(dailySeries(substrate, raw), CORE_DAYS).map((d) => ({
      date: d.date,
      // A day before the tracker existed is NO DATA, not a miss — voids keep the
      // core honest about how long the record actually runs.
      state: d.state === 'hit' ? 'kept' : born && d.date < born ? 'none' : 'missed',
    }))
    const kept = days.filter((d) => d.state === 'kept').length
    const live = days.filter((d) => d.state !== 'none').length
    out.push({ uri: t.uri, name: t.value?.name || 'Untitled', icon: t.value?.icon, substrate, days, kept, live })
  }
  return out
}

export default function InsightsView() {
  const { trackers, entriesByTracker, dashboards } = useTrackers()
  const { session } = useAuth()
  const [selectedUri, setSelectedUri] = useState(null)
  // Fall back to the first report so the tab always lands on content, and so
  // deleting the selected dashboard can't strand the view on nothing.
  const selected = dashboards.find((d) => d.uri === selectedUri) || dashboards[0] || null
  // Read here (under useTrackers) so widget adds/edits/deletes reflect in the
  // head tools and the body alike.
  const selectedWidgets = selected ? widgetsForDashboard(selected.uri) : []

  const cores = useMemo(() => buildCores(trackers, entriesByTracker), [trackers, entriesByTracker])

  // The thinnest seam: the tracker running the emptiest over the window. Only
  // meaningful once a tracker has actually been alive for a few days and there
  // is something to compare it against — a real reading, not decoration.
  const seam = useMemo(() => {
    const candidates = cores.filter((c) => c.live >= 7)
    if (candidates.length < 2) return null
    const thin = candidates.reduce((a, b) => (b.kept / b.live < a.kept / a.live ? b : a))
    const thick = candidates.reduce((a, b) => (b.kept / b.live > a.kept / a.live ? b : a))
    if (thin.uri === thick.uri) return null
    return thin
  }, [cores])

  const filled = cores.reduce((n, c) => n + c.kept, 0)
  // "days" appears at both ends on purpose: dropping the trailing unit made
  // "131 days … in the last 28" read as broken arithmetic.
  const note = cores.length
    ? `${pluralize(filled, 'day')} filled across ${pluralize(cores.length, 'tracker')} in the last ${CORE_DAYS} days.`
    : 'Nothing to read yet — log something and the core builds itself.'

  // Share the selected report's headline to Bluesky (with an OG card image).
  const shareReport = () => {
    if (!selected) return
    const title = selected.value?.title || 'My report'
    const sub = pluralize(selectedWidgets.length, 'chart')
    const og = { kind: 'log', title, subtitle: sub, handle: session?.handle }
    const link = shareUrl({ ...og, ref: session?.handle || session?.did, to: '/insights' })
    openBskyCompose({
      kind: 'log',
      message: widgetPostText({ title, sublabel: sub }),
      embed: widgetCardEmbed({ link, title, valueText: sub }),
      link,
      ogImageUrl: ogImageUrl(og),
    })
  }

  const coreSection = cores.length > 0 && (
    <Section label={`Core sample · ${CORE_DAYS} days`}>
      <Group>
        {cores.map((c) => (
          <CoreSample
            key={c.uri}
            label={c.name}
            days={c.days}
            cells={CORE_DAYS}
            // The denominator is the days the tracker has been alive, not the
            // window — the strip's voids are NO DATA, so a young tracker isn't
            // scored against days it didn't exist (and the seam row agrees).
            value={`${c.kept}/${c.live}`}
            onPress={() => openDetail(c.uri)}
            ariaLabel={`${c.name}, ${c.kept} of the last ${c.live} days logged`}
          />
        ))}
      </Group>
    </Section>
  )

  const seamSection = seam && (
    <Section label="Thinnest seam">
      <Group>
        <Row
          units={2}
          label={seam.name}
          // The sub says WHY this tracker is called out; the number prints
          // once, in the value slot, in the same ink voice as the cores above.
          sub="Logged least often over the window"
          value={`${seam.kept}/${seam.live}`}
          chevron
          onPress={() => openDetail(seam.uri)}
        />
      </Group>
    </Section>
  )

  const reportsSection = (
    <Section
      label="Reports"
      action={
        dashboards.length > 0 ? (
          // The report tools ride the head that owns the report — they always
          // act on the selected one, the only report this section shows.
          // Flush-packed: a small glyph in a 44px target carries its own air.
          <span style={{ display: 'flex', alignItems: 'center', gap: 0 }}>
            {selectedWidgets.length > 0 && (
              <Btn
                size="sm"
                variant="quiet"
                iconOnly
                icon={<Share2 size={14} />}
                onClick={shareReport}
                title="Share report to Bluesky"
                ariaLabel="Share report to Bluesky"
              />
            )}
            {selected && (
              <Btn
                size="sm"
                variant="quiet"
                iconOnly
                icon={<Pencil size={14} />}
                onClick={() => openDashboardEdit(selected.uri)}
                title="Edit report"
                ariaLabel="Edit report"
              />
            )}
            <Btn size="sm" variant="quiet" icon={<Plus size={14} />} onClick={() => openDashboardEdit()}>
              New
            </Btn>
          </span>
        ) : null
      }
    >
      {dashboards.length === 0 ? (
        // `bare`: the section head above already says REPORTS, and the head
        // drops its own "+ New" while this state is showing, so there is
        // exactly one call to action on the screen.
        <EmptyState
          bare
          action={
            <Btn icon={<Plus size={16} />} onClick={() => openDashboardEdit()}>
              New report
            </Btn>
          }
        >
          A report collects charts of your trackers — heatmaps, trends, headline numbers — into one page you can come
          back to.
        </EmptyState>
      ) : (
        <>
          <ChipStrip role="tablist" aria-label="Reports">
            {dashboards.map((d) => {
              const active = selected?.uri === d.uri
              return (
                <Chip
                  key={d.uri}
                  role="tab"
                  aria-selected={active}
                  selected={active}
                  icon={d.value?.icon ? <TrackerGlyph icon={d.value.icon} size={13} /> : null}
                  onClick={() => setSelectedUri(d.uri)}
                >
                  {d.value?.title || 'Untitled'}
                </Chip>
              )
            })}
          </ChipStrip>

          {selected && <DashboardBody key={selected.uri} dashboard={selected} />}
        </>
      )}
    </Section>
  )

  return (
    <div>
      {/* No `count`: the note under the title already says "across 9 trackers",
          and the bare 9 in the head repeated it 30px away with no label at all. */}
      <PageHead title="Insights" note={note} />

      {/* The tab's own content leads: once a report exists it renders first —
          the core sample repeats a reading Home already gives, so it follows.
          With no report yet the cores lead instead, so an empty state never
          opens the tab. */}
      {dashboards.length > 0 ? (
        <>
          {reportsSection}
          {coreSection}
          {seamSection}
        </>
      ) : (
        <>
          {coreSection}
          {seamSection}
          {reportsSection}
        </>
      )}
    </div>
  )
}

// The selected report's widgets. Widget 0 is the report's headline (its number
// prints in full); the rest follow in one column — charts want width, so there
// is no tile grid. Blocks separate by exactly 1u of paper: each widget's own
// header hairline is its frame, so the column never doubles gap with rule.
function DashboardBody({ dashboard }) {
  // Re-read widgets reactively so adds/edits/deletes reflect immediately.
  useTrackers()
  const widgets = widgetsForDashboard(dashboard.uri)

  return (
    <div>
      {widgets.map((w, i) => {
        const widget = (
          <DashboardWidget widget={w} hero={i === 0} editing onEdit={() => openWidgetEdit(dashboard.uri, w.uri)} />
        )
        return i === 0 ? (
          <div key={w.uri}>{widget}</div>
        ) : (
          <div key={w.uri} className="g-mt-5">
            {widget}
          </div>
        )
      })}
      <div className="g-mt-5">
        <Row
          units={2}
          label="Add widget"
          sub="A chart or a headline number"
          value={<Plus size={16} />}
          tone="quiet"
          onPress={() => openWidgetEdit(dashboard.uri)}
        />
      </div>
    </div>
  )
}
