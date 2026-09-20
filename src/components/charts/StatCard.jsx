import Row, { Group } from '../mt/Row.jsx'

/**
 * A headline figure — total, average, streak, success rate.
 *
 * MULTITRACK has no card and no hero ring: a figure and its caption are a ROW
 * PAIR (§G "Charts", rule 5 — everything is a row). The widget's own head has
 * already printed the figure large; these two rows say what it is and over
 * what, in the same grammar as every setting in the app.
 *
 * Presentational — the value is computed by the widget renderer
 * (`utils/insightsView.js#computeStat`).
 */
export default function StatCard({ value, label, sublabel, unit }) {
  return (
    <Group>
      <Row
        k={label || 'Figure'}
        v={
          <span className="mt-chart-statfig">
            <span className="mt-fig mt-num">{value}</span>
            {unit ? <span className="mt-meta mt-dim">{unit}</span> : null}
          </span>
        }
      />
      {sublabel ? <Row k="Scope" v={sublabel} /> : null}
    </Group>
  )
}
