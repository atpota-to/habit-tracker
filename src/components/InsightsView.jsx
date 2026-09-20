import { useMemo } from 'react'
import { useTrackers, widgetsForDashboard } from '../state/trackerStore.js'
import { openDashboardEdit, openWidgetEdit, openBskyCompose } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { useChrome } from '../hooks/useChrome.js'
import { pluralize } from '../utils/format.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import DashboardWidget from './DashboardWidget.jsx'
import Row, { Group, Section } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Empty from './mt/Empty.jsx'

/**
 * CHARTS — MULTITRACK §G "Charts (insights)".
 *
 * Reports, one Section each: the report's title as the caps head, its Edit and
 * Share words beside it, then its widgets in a single column (charts want
 * width, so there is no tile grid) and one row to add another. No chip strip
 * picking "the selected report": every report is on the page, in order, the
 * way every other list in the app is.
 *
 * The screen owns no maths. Every figure comes from `utils/analytics.js` and
 * `utils/metrics.js` through `utils/insightsView.js`; every write goes through
 * the offline-first store.
 */
export default function InsightsView() {
  const { dashboards } = useTrackers()

  const chrome = useMemo(
    () => ({
      title: 'Charts',
      right: (
        <Btn variant="line" size="s" className="mt-chart-add" onClick={() => openDashboardEdit()}>
          + Report
        </Btn>
      ),
    }),
    []
  )
  useChrome(chrome)

  if (dashboards.length === 0) {
    return (
      <Empty
        title="No reports yet"
        copy="A report collects charts of your tracks — a calendar, a week of bars, a headline figure — on one page you can come back to."
        action={<Btn onClick={() => openDashboardEdit()}>+ Report</Btn>}
      />
    )
  }

  return (
    <div className="mt-charts">
      {dashboards.map((d) => (
        <Report key={d.uri} dashboard={d} />
      ))}
    </div>
  )
}

/** One report: its widgets in a column, and the row that adds another. */
function Report({ dashboard }) {
  // Re-read under useTrackers so an add / edit / remove reflects immediately.
  useTrackers()
  const { session } = useAuth()
  const widgets = widgetsForDashboard(dashboard.uri)
  const title = dashboard.value?.title || 'Untitled report'

  // Share the report's headline to Bluesky (with an OG card image) — the same
  // payload this tab has always sent.
  const shareReport = () => {
    const sub = pluralize(widgets.length, 'chart')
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

  return (
    <Section
      label={title}
      action={
        <span className="mt-chart-acts">
          <Btn variant="text" size="s" onClick={() => openDashboardEdit(dashboard.uri)} ariaLabel={`Edit the report ${title}`}>
            Edit
          </Btn>
          {widgets.length > 0 ? (
            <Btn variant="text" size="s" onClick={shareReport} ariaLabel={`Share the report ${title} to Bluesky`}>
              Share to Bluesky
            </Btn>
          ) : null}
        </span>
      }
    >
      {widgets.length === 0 ? (
        <p className="mt-meta mt-dim mt-mb-2">No charts in this report yet.</p>
      ) : (
        widgets.map((w) => (
          <DashboardWidget key={w.uri} widget={w} editing onEdit={() => openWidgetEdit(dashboard.uri, w.uri)} />
        ))
      )}
      <Group>
        <Row k="Add" v="A chart of one track" t="›" onClick={() => openWidgetEdit(dashboard.uri)} />
      </Group>
    </Section>
  )
}
