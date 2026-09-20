import { cx } from '../cx.js'
import { labelOf } from '../../../utils/labels.js'
import Sw from '../Sw.jsx'

/**
 * The desktop Ledger — MULTITRACK §B.6, §F (`Desktop-Log.dc.html`).
 *
 * Days down, tracks across: `84px | repeat(n, 1fr) | 64px`, 29px rows, the
 * month totals under a 3px double ink rule. Today's unlogged cells show a
 * `--blank` underline to write in. A cell holds the value as it stands: the
 * store keeps no edit history, so nothing here strikes a correction (the
 * `mt-cell-prev` / `mt-corr` marks wait for one to exist).
 *
 * @param {Array}  tracks  [{ uri, name, unit, color }]
 * @param {Array}  rows    from utils/timeline.js#ledgerRows
 * @param {object} totals  { label, cells: [string], kept }
 */
export function Ledger({ tracks = [], rows = [], totals = null, selected = null, onSelect, className }) {
  const grid = `84px repeat(${Math.max(1, tracks.length)}, minmax(0, 1fr)) 64px`
  return (
    <div className={cx('mt-ledger', className)} style={{ '--mt-ledgercols': grid }}>
      <div className="mt-ledger-head">
        <div>Date</div>
        {tracks.map((t) => (
          <div key={t.uri} data-label={labelOf(t.color) || 'grey'}>
            <span className="mt-track-name">
              <Sw label={t.color} />
              <span className="mt-ellipsis">{t.name}</span>
            </span>
            {t.unit ? <span className="mt-track-read">{t.unit}</span> : null}
          </div>
        ))}
        <div className="mt-right">Kept</div>
      </div>

      {rows.map((r) => (
        <div key={r.key} className={cx('mt-ledger-row', r.today && 'mt-dayrow--today')}>
          <div className="mt-caps mt-caps--s">{r.label}{r.today ? ' · today' : ''}</div>
          {r.cells.map((c) => (
            <button
              key={c.id}
              type="button"
              className={cx('mt-cell', c.blank && 'mt-cell--blank', selected === c.id && 'mt-cell--sel')}
              aria-label={c.aria}
              aria-pressed={onSelect ? selected === c.id : undefined}
              onClick={onSelect ? () => onSelect(c.id, c) : undefined}
            >
              <span className="mt-ellipsis">{c.text || (c.blank ? '' : '—')}</span>
              {c.live ? <span className="mt-dot" aria-hidden="true" /> : null}
            </button>
          ))}
          <div className="mt-right mt-dim">{r.kept}</div>
        </div>
      ))}

      {totals ? (
        <div className="mt-ledger-total">
          <div className="mt-caps">{totals.label || 'Month'}</div>
          {(totals.cells || []).map((t, i) => (
            <div key={tracks[i]?.uri || i}>{t}</div>
          ))}
          <div className="mt-right">{totals.kept}</div>
        </div>
      ) : null}
    </div>
  )
}

export default Ledger
