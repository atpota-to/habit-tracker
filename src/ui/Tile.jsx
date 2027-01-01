import { Icons } from './icons.jsx'
import { labelAttr } from './labels.js'
import s from './Tile.module.css'
import useJustDone from './useJustDone.js'
import Tick from './Tick.jsx'

const cx = (...a) => a.filter(Boolean).join(' ')

/**
 * Tile: a board tile on the label's tint (spec 5, D5, DD3, D15). It shows
 * what a tracker tracks at a glance: a title, the headline value, an
 * optional note, one chart (children) and at most one action.
 *
 *   <Tile color="brick" title="Run" value="14.1" unit="of 20 km" href="/…">
 *     <MiniBars … />
 *   </Tile>
 *
 * Props
 *   color        the tracker's label id (data-label); paints tint and marks
 *   icon         the tracker's emoji (D-37), on a 40px surface chip at the
 *                head, the title under it. Decorative: the title names it.
 *                Someone else's tracker wears it (Discover, a profile); the
 *                board's own tiles take `mark`.
 *   mark         the tracker's emoji (D-37) leading its name, in the name's
 *                own line: the board's own tiles, which keep their height
 *                and lead with their figure and chart. Decorative. Not with
 *                `icon`, which is the same emoji on its chip.
 *   control      one control in the top right corner (a More menu). Its
 *                44px target reaches into the tile's padding, so its icon,
 *                not its box, sits on the content's edge: level with the
 *                emoji chip, or with the title's first line when there is
 *                no icon. Never put a control in `meta`, which is text.
 *   badge        a 14px icon in an ink disc on the tile's top right corner,
 *                over its edge, so nothing in the tile moves when it comes:
 *                a pencil while the board is being edited, a check on the
 *                one chosen. Decorative and never pressed: the tile's own
 *                name or its input says it.
 *   title        the tracker's name
 *   titleSize    "md" (the default, 15px: a label over the figure) or "lg"
 *                (19px display: the tile's own heading, where a tile is
 *                read by its name, as on Discover)
 *   offProfile   adds the eye-slash after the title, with hidden words
 *                (`offProfileText`, ", off your profile")
 *   meta         short text at the right of the title row ("Average 3.3")
 *   value, unit  the headline figure and what follows it ("of 20 km")
 *   valueSize    "xl" 44px (D5's wide Run tile), "lg" 38px (D5's streak
 *                tile), "md" 34px (DD3), "sm" 28px
 *   note         a line under the value ("5.9 to go tonight")
 *   children     the one chart (MiniBars, Ring, DayBoxes, MiniLine,
 *                TrendLine, HBar, TileSession, TileQuote)
 *   caption      a line under the chart ("Next: splashback"); under the note
 *                in a row
 *   byline       whose it is ("@jonasberg.bsky.social"): one line held at
 *                the foot, above the action, so it sits at the same height
 *                on every tile of a row whatever the words above it run to
 *   action       { label, icon?, text?, onClick, pressed?, disabled?,
 *                busy? }: one round button (44px), e.g. "+" to add a glass
 *                of water. Its `label` is the accessible name. `disabled`
 *                holds it as Button does: aria-disabled, still focusable,
 *                dimmed; a press still calls onClick, so the screen can say
 *                why it holds. `busy` sets aria-busy and draws Button's
 *                spinner over the words; presses are ignored.
 *   href / linkAs / onSelect   make the tile open something. The title
 *                becomes the link (or button) and its hit area covers the
 *                whole tile, so the action stays a separate control.
 *   pressed      with `onSelect` alone, the tile is a toggle: aria-pressed on
 *                its button, which keeps one name (`linkLabel`) and says
 *                whether it is on (the landing's sample tiles)
 *   linkLabel    the link's accessible name ("Run, 14.1 of 20 km this week.
 *                Open in the panel"); defaults to the title
 *   selected     the tile shown in the desktop inspector: a 2px ink ring
 *                with a gap, and aria-current="true" on the link
 *   size         "md" (the default: 150px under 1000px as D5 draws its
 *                half tiles, 140px from 1000px as DD3), "lg" (164px) or
 *                "auto"
 *   span         2 to take two columns of a board grid
 *   layout       "column" (default) or "row" (a wide tile: words left,
 *                chart right, D5 "Run")
 *   as           the root element ("li" in a list, the default "div")
 */
export default function Tile({
  as: Tag = 'div',
  color,
  icon,
  mark,
  control,
  badge,
  title,
  titleSize = 'md',
  offProfile = false,
  offProfileText = ', off your profile',
  meta,
  value,
  unit,
  valueSize = 'md',
  note,
  children,
  caption,
  byline,
  action,
  href,
  linkAs: LinkAs,
  onSelect,
  linkLabel,
  pressed,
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
      <button {...titleProps} type="button" aria-pressed={pressed === undefined ? undefined : !!pressed} onClick={onSelect}>
        {title}
      </button>
    )
  } else {
    titleEl = <span className={s.title}>{title}</span>
  }

  const controlEl = control ? <span className={s.control}>{control}</span> : null
  const head = (
    <>
      {icon && (
        <div className={s.top}>
          <span className={s.icon} aria-hidden="true">
            {icon}
          </span>
          {controlEl}
        </div>
      )}
      <div className={s.head} data-title={titleSize}>
        <span className={s.name}>
          {mark && !icon && (
            <span className={s.mark} aria-hidden="true">
              {mark}
            </span>
          )}
          {titleEl}
          {offProfile && (
            <span className={s.eye}>
              <Icons.eyeOff size={14} />
              <span className="sr">{offProfileText}</span>
            </span>
          )}
        </span>
        {meta && <span className={s.meta}>{meta}</span>}
        {!icon && controlEl}
      </div>
    </>
  )

  const figure =
    value != null && value !== '' ? (
      <div className={s.value} data-size={valueSize}>
        <Tick className={s.num}>{value}</Tick>
        {unit && <span className={s.unit}>{unit}</span>}
      </div>
    ) : null

  const actionBusy = !!action?.busy
  // Turning done marks it once (Tile.module.css, donePop).
  const [justDone, onDoneEnd] = useJustDone(!!action?.pressed)
  const actionEl = action ? (
    <button
      type="button"
      className={s.action}
      data-text={action.text ? '' : undefined}
      data-busy={actionBusy || undefined}
      aria-label={action.label}
      aria-pressed={action.pressed === undefined ? undefined : !!action.pressed}
      data-just-done={justDone ? '' : undefined}
      onAnimationEnd={onDoneEnd}
      aria-disabled={action.disabled || actionBusy ? 'true' : undefined}
      aria-busy={actionBusy || undefined}
      onClick={actionBusy ? (e) => e.preventDefault() : action.onClick}
    >
      <span className={s.actionContent}>
        {action.icon ? (
          <span aria-hidden="true" className={s.actionIcon}>
            {action.icon}
          </span>
        ) : null}
        {action.text ? <span aria-hidden={action.label ? 'true' : undefined}>{action.text}</span> : null}
      </span>
      {actionBusy && (
        <span className={s.actionSpinner} aria-hidden="true">
          <svg width="22" height="22" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.6" strokeLinecap="round">
            <path d="M12 3.5a8.5 8.5 0 1 0 8.5 8.5" />
          </svg>
        </span>
      )}
    </button>
  ) : null

  return (
    <Tag
      className={cx(s.tile, className)}
      data-label={labelAttr(color, 'Tile')}
      data-size={size}
      data-span={span > 1 ? span : undefined}
      data-layout={layout}
      data-selected={selected || undefined}
      data-interactive={interactive || undefined}
      {...rest}
    >
      {badge && (
        <span className={s.badge} aria-hidden="true">
          {badge}
        </span>
      )}
      {layout === 'row' ? (
        <>
          <div className={s.side}>
            {head}
            <div className={s.sideFoot}>
              {figure}
              {note && <span className={s.note}>{note}</span>}
              {caption && <span className={s.caption}>{caption}</span>}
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
          {byline && <span className={s.byline}>{byline}</span>}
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
