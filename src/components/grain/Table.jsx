import { cx } from '../../utils/grain.js'

/**
 * Table — hairline rows, tabular numerals, numeric columns right-aligned. It
 * wraps itself in a `.g-scroll-x`, so a wide table scrolls instead of pushing
 * the page sideways.
 *
 * `columns: [{ key, label, numeric, width }]`
 * `rows: [{ id, cells: { [key]: node } }]`
 *
 *   <Table columns={cols} rows={rows} onRowPress={(row) => open(row.id)} />
 */
export default function Table({ columns = [], rows = [], onRowPress, empty, className, ...rest }) {
  const pressable = typeof onRowPress === 'function'
  if (rows.length === 0 && empty != null) return empty
  return (
    <div className="g-scroll-x">
      <table className={cx('g-table', className)} {...rest}>
        <thead>
          <tr>
            {columns.map((c) => (
              <th
                key={c.key}
                className="g-th"
                scope="col"
                style={{
                  ...(c.width != null ? { width: c.width } : null),
                  ...(c.numeric ? { textAlign: 'right' } : null),
                }}
              >
                {c.label}
              </th>
            ))}
          </tr>
        </thead>
        <tbody>
          {rows.map((r) => (
            <tr
              key={r.id}
              className={cx(pressable && 'g-tr--press')}
              tabIndex={pressable ? 0 : undefined}
              role={pressable ? 'button' : undefined}
              onClick={pressable ? () => onRowPress(r) : undefined}
              onKeyDown={
                pressable
                  ? (e) => {
                      if (e.key !== 'Enter' && e.key !== ' ') return
                      e.preventDefault()
                      onRowPress(r)
                    }
                  : undefined
              }
            >
              {columns.map((c) => (
                <td key={c.key} className={cx('g-td', c.numeric && 'g-td--num')}>
                  {r.cells?.[c.key]}
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
    </div>
  )
}
