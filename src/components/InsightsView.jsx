import { useState } from 'react'
import { Plus, Pencil, BarChart3, Share2 } from 'lucide-react'
import { useTrackers, widgetsForDashboard, deleteWidget } from '../state/trackerStore.js'
import { openDashboardEdit, openWidgetEdit, openBskyCompose } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { pluralize } from '../utils/format.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import TrackerGlyph from './TrackerGlyph.jsx'
import PageGreeting from './PageGreeting.jsx'
import DashboardWidget from './DashboardWidget.jsx'

// Insights: greeting on the sky, then a chip row that switches between report
// dashboards (the old list→detail navigation, flattened — the active chip IS
// the report's title), then the selected report as hero widget + 2-up grid.
export default function InsightsView() {
  const { dashboards } = useTrackers()
  const [selectedUri, setSelectedUri] = useState(null)
  // Fall back to the first report so the tab always lands on content, and so
  // deleting the selected dashboard can't strand the view on nothing.
  const selected = dashboards.find((d) => d.uri === selectedUri) || dashboards[0] || null

  return (
    <div>
      <PageGreeting>
        Here’s <b>your month.</b>
      </PageGreeting>

      {dashboards.length === 0 ? (
        <div className="insights-empty">
          <div className="insights-empty-glyph">
            <BarChart3 size={26} />
          </div>
          <div className="insights-empty-kicker">Build a report</div>
          <p className="small muted">
            Dashboards collect charts of your trackers — heatmaps, trends, and headline numbers — into a report you can
            revisit.
          </p>
          <button className="btn btn-primary" onClick={() => openDashboardEdit()}>
            <Plus size={16} /> New dashboard
          </button>
        </div>
      ) : (
        <>
          <div className="dash-strip">
            <div className="dash-tabs" role="tablist" aria-label="Dashboards">
              {dashboards.map((d) => {
                const active = selected?.uri === d.uri
                return (
                  <button
                    key={d.uri}
                    type="button"
                    role="tab"
                    aria-selected={active}
                    className={`chip${active ? ' chip-active' : ''}`}
                    onClick={() => setSelectedUri(d.uri)}
                  >
                    {d.value?.icon && (
                      <span className="chip-glyph">
                        <TrackerGlyph icon={d.value.icon} kind="target" size={13} />
                      </span>
                    )}
                    <span className="truncate">{d.value?.title || 'Untitled'}</span>
                  </button>
                )
              })}
            </div>
            <button type="button" className="chip chip-ghost" onClick={() => openDashboardEdit()} aria-label="New dashboard">
              <Plus size={13} /> New
            </button>
          </div>

          {selected && <DashboardBody key={selected.uri} dashboard={selected} />}
        </>
      )}
    </div>
  )
}

function DashboardBody({ dashboard }) {
  // Re-read widgets reactively so adds/edits/deletes reflect immediately.
  useTrackers()
  const { session } = useAuth()
  const widgets = widgetsForDashboard(dashboard.uri)

  const shareReport = () => {
    const title = dashboard.value?.title || 'My report'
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
    <div>
      <div className="dash-meta">
        <span className="dash-meta-count tnum">{pluralize(widgets.length, 'widget')}</span>
        {widgets.length > 0 && (
          <button
            className="btn btn-icon btn-ghost"
            onClick={shareReport}
            title="Share report to Bluesky"
            aria-label="Share report to Bluesky"
          >
            <Share2 size={17} />
          </button>
        )}
        <button
          className="btn btn-icon btn-ghost"
          onClick={() => openDashboardEdit(dashboard.uri)}
          title="Edit dashboard"
          aria-label="Edit dashboard"
        >
          <Pencil size={17} />
        </button>
      </div>

      {/* Widget 0 is the report's headline and spans both columns; the rest
          flow 2-up. The dashed add tile is always the grid's last cell — when
          the report is empty it's the only cell (and goes full width). */}
      <div className="widget-grid">
        {widgets.map((w, i) => (
          <DashboardWidget
            key={w.uri}
            widget={w}
            hero={i === 0}
            editing
            onEdit={() => openWidgetEdit(dashboard.uri, w.uri)}
            onDelete={() => deleteWidget(w)}
          />
        ))}
        <button type="button" className="widget-add-tile" onClick={() => openWidgetEdit(dashboard.uri)}>
          <Plus size={16} />
          <span>Add widget</span>
          <span className="widget-add-tile-hint">Add a chart or stat to start visualizing your data.</span>
        </button>
      </div>
    </div>
  )
}
