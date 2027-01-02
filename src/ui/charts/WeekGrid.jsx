import { labelAttr } from '../labels.js'
import s from './WeekGrid.module.css'

const LETTERS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']
const NAMES = ['Monday', 'Tuesday', 'Wednesday', 'Thursday', 'Friday', 'Saturday', 'Sunday']

/**
 * WeekGrid: trackers down, the days of the week across, each square shaded
 * by how often that day held something (D-51; spec §6 "Trends and
 * Insights": Insights' Your week). Or people down and a challenge's weeks or
 * months across (D-65): `weekdays` and `weekdayNames` are the columns' short
 * words and their names, seven days unless they are given, and `corner` what
 * the short words count ("Week").
 *
 * - `rows`: [{ key, name, head?, color, cells: [{ step, text }] }], a cell
 *   for each column. `step` is 0 (never) to 4 (nearly always), or null for
 *   one still to come; `text` the cell's words ("9 of 12 weeks"), read out from hidden text
 *   and shown as the square's title on hover. `head` is what the row's heading draws (a glyph and the name);
 *   `name` alone when it is left out. `color` is the row's label id or hex:
 *   each row is shaded in its own tracker's colour, one hue, light to dark.
 * - `legend`: the two ends of the scale in words (["Rarely", "Always"]),
 *   drawn under the grid on a neutral ramp. Left out, no legend.
 * - A real table: `label` is its caption (hidden), the weekday letters are
 *   column headers with their names, each row's heading is a row header.
 * - `drawKey`: a new value fades the squares in again.
 */
export default function WeekGrid({ rows = [], weekdays = LETTERS, weekdayNames = NAMES, corner, legend, label, drawKey, className }) {
  return (
    <div className={[s.root, className].filter(Boolean).join(' ')}>
      <table className={s.table}>
        {label && <caption className="sr">{label}</caption>}
        <thead>
          <tr>
            <td className={s.corner}>{corner}</td>
            {weekdays.map((w, i) => (
              <th key={i} scope="col" className={s.weekday}>
                <span aria-hidden="true">{w}</span>
                <span className="sr">{weekdayNames[i]}</span>
              </th>
            ))}
          </tr>
        </thead>
        <tbody key={drawKey}>
          {rows.map((row, r) => (
            <tr key={row.key ?? r} data-label={labelAttr(row.color, 'WeekGrid row')}>
              <th scope="row" className={s.head}>
                {row.head ?? row.name}
              </th>
              {row.cells.map((c, i) => (
                <td key={i} className={s.cell}>
                  <span className={s.block} data-step={c.step || undefined} data-off={c.step == null || undefined} title={c.text} aria-hidden="true" style={{ '--i': r + i }} />
                  <span className="sr">{c.text}</span>
                </td>
              ))}
            </tr>
          ))}
        </tbody>
      </table>
      {legend && (
        <div className={s.legend} aria-hidden="true">
          <span>{legend[0]}</span>
          <span className={s.ramp}>
            {[1, 2, 3, 4].map((n) => (
              <span key={n} className={s.swatch} data-step={n} />
            ))}
          </span>
          <span>{legend[1]}</span>
        </div>
      )}
    </div>
  )
}
