import { useState } from 'react'
import { Plus, ChevronLeft, Pencil, BarChart3, Share2 } from 'lucide-react'
import { useTrackers, widgetsForDashboard, deleteWidget } from '../state/trackerStore.js'
import { openDashboardEdit, openWidgetEdit, openBskyCompose } from '../state/uiStore.js'
import { useAuth } from '../hooks/useAuth.js'
import { pluralize } from '../utils/format.js'
import { widgetPostText, widgetCardEmbed } from '../utils/shareText.js'
import { ogImageUrl, shareUrl } from '../utils/og.js'
import TrackerGlyph from './TrackerGlyph.jsx'
import DashboardWidget from './DashboardWidget.jsx'

export default function InsightsView() {
  const { dashboards, status } = useTrackers()
  const [selectedUri, setSelectedUri] = useState(null)
  const selected = dashboards.find((d) => d.uri === selectedUri) || null

  if (selected) return <DashboardDetail dashboard={selected} onBack={() => setSelectedUri(null)} />

  return (
    <div className="stack gap-16">
      <div className="page-title">
        <h1>Insights</h1>
        <button className="btn btn-icon btn-ghost" onClick={() => openDashboardEdit()} title="New dashboard" aria-label="New dashboard">
          <Plus size={18} />
        </button>
      </div>

      {dashboards.length === 0 ? (
        <div className="card center stack" style={{ padding: '28px 20px', textAlign: 'center' }}>
          <div className="insights-empty-glyph">
            <BarChart3 size={26} />
          </div>
          <div>
            <div className="strong">Build a report</div>
            <p className="small muted" style={{ maxWidth: 320, margin: '4px auto 0' }}>
              Dashboards collect charts of your trackers — heatmaps, trends, and headline numbers — into a report you can revisit.
            </p>
          </div>
          <button className="btn btn-primary" onClick={() => openDashboardEdit()}>
            <Plus size={16} /> New dashboard
          </button>
        </div>
      ) : (
        <div className="dash-list">
          {dashboards.map((d) => {
            const count = (d.value?.widgets || []).length
            return (
              <button key={d.uri} type="button" className="dash-card card" onClick={() => setSelectedUri(d.uri)}>
                <span className="dash-card-glyph">
                  {d.value?.icon ? <TrackerGlyph icon={d.value.icon} kind="target" size={20} /> : <BarChart3 size={18} />}
                </span>
                <span className="grow truncate">
                  <span className="dash-card-title truncate">{d.value?.title || 'Untitled'}</span>
                  <span className="tiny muted">{pluralize(count, 'widget')}</span>
                </span>
              </button>
            )
          })}
        </div>
      )}
    </div>
  )
}

function DashboardDetail({ dashboard, onBack }) {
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
    <div className="stack gap-16">
      <div className="page-title">
        <button className="btn btn-icon btn-ghost" onClick={onBack} title="Back" aria-label="Back">
          <ChevronLeft size={18} />
        </button>
        <h1 className="grow truncate" style={{ fontSize: '1.3rem' }}>
          {dashboard.value?.title || 'Untitled'}
        </h1>
        {widgets.length > 0 && (
          <button className="btn btn-icon btn-ghost" onClick={shareReport} title="Share report to Bluesky" aria-label="Share report to Bluesky">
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

      {widgets.length === 0 ? (
        <div className="card center stack" style={{ padding: '28px 20px', textAlign: 'center' }}>
          <p className="small muted" style={{ maxWidth: 320 }}>
            No widgets yet. Add a chart or stat to start visualizing your data.
          </p>
          <button className="btn btn-primary" onClick={() => openWidgetEdit(dashboard.uri)}>
            <Plus size={16} /> Add widget
          </button>
        </div>
      ) : (
        <>
          <div className="widget-grid">
            {widgets.map((w) => (
              <DashboardWidget
                key={w.uri}
                widget={w}
                editing
                onEdit={() => openWidgetEdit(dashboard.uri, w.uri)}
                onDelete={() => deleteWidget(w)}
              />
            ))}
          </div>
          <button className="btn btn-ghost" onClick={() => openWidgetEdit(dashboard.uri)}>
            <Plus size={16} /> Add widget
          </button>
        </>
      )}
    </div>
  )
}
