import s from './Tile.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')

function EyeOff() {
  return (
    <svg width="14" height="14" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.2" strokeLinecap="round" aria-hidden="true" focusable="false">
      <path d="M3.5 12s3-6 8.5-6 8.5 6 8.5 6-3 6-8.5 6-8.5-6-8.5-6z" />
      <path d="M4 20L20 4" />
    </svg>
  )
}

/**
 * Tile: a board tile on the label's tint (spec 5, D5, DD3, D15). It shows
 * what a tracker tracks at a glance: a title, the headline value, an
 * optional note, one chart (children) and at most one action.
 *
 *   <Tile label="brick" title="Run" value="14.1" unit="of 20 km" href="/…">
 *     <MiniBars … />
 *   </Tile>
 *
 * Props
 *   label        the tracker's label id (data-label); paints tint and marks
 *   title        the tracker's name
 *   offProfile   adds the eye-slash after the title, with hidden words
 *                (`offProfileText`, ", off your profile")
 *   meta         short text at the right of the title row ("Average 3.3")
 *   value, unit  the headline figure and what follows it ("of 20 km")
 *   valueSize    "lg" 44px (a wide phone tile), "md" 34px, "sm" 28px
 *   note         a line under the value ("5.9 to go tonight")
 *   children     the one chart (MiniBars, Ring, DayBoxes, MiniLine,
 *                TrendLine, HBar, TileSession, TileQuote)
 *   caption      a line under the chart ("Next: splashback")
 *   action       { label, icon?, text?, onClick, pressed? }: one round
 *                button (44px), e.g. "+" to add a glass of water. Its
 *                `label` is the accessible name.
 *   href / linkAs / onSelect   make the tile open something. The title
 *                becomes the link (or button) and its hit area covers the
 *                whole tile, so the action stays a separate control.
 *   linkLabel    the link's accessible name ("Run, 14.1 of 20 km this week.
 *                Open in the panel"); defaults to the title
 *   selected     the tile shown in the desktop inspector: a 2px ink ring
 *                with a gap, and aria-current="true" on the link
 *   size         "md" (140px, the default), "lg" (164px) or "auto"
 *   span         2 to take two columns of a board grid
 *   layout       "column" (default) or "row" (a wide tile: words left,
 *                chart right, D5 "Run")
 *   as           the root element ("li" in a list, the default "div")
 */
export default function Tile({
  as: Tag = 'div',
  label,
  title,
  offProfile = false,
  offProfileText = ', off your profile',
  meta,
  value,
  unit,
  valueSize = 'md',
  note,
  children,
  caption,
  action,
  href,
  linkAs: LinkAs,
  onSelect,
  linkLabel,
  selected = false,
  size = 'md',
  span = 1,
  layout = 'column',
  className,
  ...rest
}) {
  const interactive = href !== undefined || typeof onSelect === 'function'
  const titleProps = {
    className: s.titleLink,
    'aria-label': linkLabel,
    'aria-current': selected ? 'true' : undefined,
  }
  let titleEl
  if (href !== undefined) {
    titleEl = LinkAs ? (
      <LinkAs {...titleProps} to={href} onClick={onSelect}>
        {title}
      </LinkAs>
    ) : (
      <a {...titleProps} href={href} onClick={onSelect}>
        {title}
      </a>
    )
  } else if (onSelect) {
    titleEl = (
      <button {...titleProps} type="button" onClick={onSelect}>
        {title}
      </button>
    )
  } else {
    titleEl = <span className={s.title}>{title}</span>
  }

  const head = (
    <div className={s.head}>
      <span className={s.name}>
        {titleEl}
        {offProfile && (
          <span className={s.eye}>
            <EyeOff />
            <span className="sr">{offProfileText}</span>
          </span>
        )}
      </span>
      {meta && <span className={s.meta}>{meta}</span>}
    </div>
  )

  const figure =
    value != null && value !== '' ? (
      <div className={s.value} data-size={valueSize}>
        <span className={s.num}>{value}</span>
        {unit && <span className={s.unit}>{unit}</span>}
      </div>
    ) : null

  const actionEl = action ? (
    <button
      type="button"
      className={s.action}
      data-text={action.text ? '' : undefined}
      aria-label={action.label}
      aria-pressed={action.pressed === undefined ? undefined : !!action.pressed}
      onClick={action.onClick}
    >
      {action.icon ? (
        <span aria-hidden="true" className={s.actionIcon}>
          {action.icon}
        </span>
      ) : null}
      {action.text ? <span aria-hidden={action.label ? 'true' : undefined}>{action.text}</span> : null}
    </button>
  ) : null

  return (
    <Tag
      className={cx(s.tile, className)}
      data-label={label}
      data-size={size}
      data-span={span > 1 ? span : undefined}
      data-layout={layout}
      data-selected={selected || undefined}
      data-interactive={interactive || undefined}
      {...rest}
    >
      {layout === 'row' ? (
        <>
          <div className={s.side}>
            {head}
            <div className={s.sideFoot}>
              {figure}
              {note && <span className={s.note}>{note}</span>}
            </div>
          </div>
          <div className={s.chartSide}>
            {children}
            {actionEl}
          </div>
        </>
      ) : (
        <>
          {head}
          {figure}
          {note && <span className={s.note}>{note}</span>}
          {(children || actionEl) && (
            <div className={s.foot} data-action={actionEl ? '' : undefined}>
              {children && <div className={s.chart}>{children}</div>}
              {actionEl}
            </div>
          )}
          {caption && <span className={s.caption}>{caption}</span>}
        </>
      )}
    </Tag>
  )
}

/**
 * TileSession: the last workout on a tile (DD3 "Strength"): when, then one
 * pale row per line ("Squat 5×5 · 80 kg").
 */
export function TileSession({ when, rows = [] }) {
  return (
    <div className={s.session}>
      {when && <span className={s.sessionWhen}>{when}</span>}
      <ul role="list" className={s.sessionRows}>
        {rows.map((r, i) => (
          <li key={i} className={s.sessionRow}>
            {r}
          </li>
        ))}
      </ul>
    </div>
  )
}

/**
 * TileQuote: the last note on a list tile (DD3 "Garden log", D15): the note
 * in quotes and when it was written.
 */
export function TileQuote({ text, when }) {
  return (
    <figure className={s.quote}>
      <blockquote className={s.quoteText}>
        <p>“{text}”</p>
      </blockquote>
      {when && <figcaption className={s.quoteWhen}>{when}</figcaption>}
    </figure>
  )
}
