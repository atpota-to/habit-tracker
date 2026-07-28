import { clamp, cx } from '../../utils/grain.js'

/**
 * Distribution — where the total went, one 2u row per category: label, a thin
 * proportion bar, the value. Used for time categories, choice vocabularies and
 * any other "share of the whole" reading.
 *
 *   <Distribution items={byCategory} format={formatDuration} onSelect={filter} />
 */
export default function Distribution({ items = [], total, format = String, onSelect, className, ...rest }) {
  const sum = Number.isFinite(total) && total > 0
    ? total
    : items.reduce((a, b) => a + (Number(b?.value) || 0), 0)
  const pickable = typeof onSelect === 'function'

  return (
    <div className={cx('g-dist', className)} {...rest}>
      {items.map((it, i) => {
        const v = Number(it?.value) || 0
        const share = sum > 0 ? clamp((v / sum) * 100, 0, 100) : 0
        const body = (
          <div className="g-row">
            <span className="g-k g-trunc">
              <b>{it?.label ?? it?.key}</b>
            </span>
            <span className="g-grow">
              <span className="g-dist-bar" style={{ width: `${share}%`, display: 'block' }} />
            </span>
            <span className="g-v g-nowrap">{format(v)}</span>
          </div>
        )
        const cls = cx('g-dist-row', 'g-u2', pickable && 'g-u--press')
        return pickable ? (
          <button key={it?.key ?? i} type="button" className={cls} onClick={() => onSelect(it?.key, it)}>
            {body}
          </button>
        ) : (
          <div key={it?.key ?? i} className={cls}>
            {body}
          </div>
        )
      })}
    </div>
  )
}
