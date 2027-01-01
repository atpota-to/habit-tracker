import { useRef } from 'react'
import LinkOrButton from './LinkOrButton.jsx'
import { labelAttr } from './labels.js'
import s from './TrackerRow.module.css'
import useJustDone from './useJustDone.js'
import Tick from './Tick.jsx'

/**
 * TrackerRow: a tracker with its one-tap action on the right (spec 5, D4).
 * The caller decides what the action is and passes its state.
 *
 *   <TrackerRow color="slate" icon={<Icons.water />} name="Water" subtitle="5 of 8 glasses"
 *     action={{ icon: <PlusIcon />, label: 'Add a glass of water', onClick }} />
 *
 * Props
 *   color      the tracker's label id; the icon tile is its solid
 *   icon       the tracker's icon (an svg, drawn at 20px, aria-hidden)
 *   name       the tracker's name; subtitle: one line under it
 *   href / linkAs / onOpen   make the icon, name and subtitle open the
 *              tracker (a link or a button), separate from the action
 *   action     { label?, text?, icon?, onClick?, href?, pressed?, kind?, wide? }
 *              - text: the visible word ("Log", "Rate", "Note", "Start");
 *                label: the accessible name when the visible word is not
 *                enough or there is only an icon ("Add a glass of water")
 *              - kind: "tint" (default: the label's tint, its ink text),
 *                "toggle" (the tint with a check; pressed fills it with the solid),
 *                "solid" (the label's solid, e.g. Stop while a clock runs)
 *              - pressed: for a toggle (aria-pressed). A button whose word
 *                changes instead (Start, Stop) leaves it out.
 *              - wide: a 76px button for a word with an icon ("▸ Start")
 *              - href: render the action as a link (opens the log sheet).
 *                An href that is the row's own (a project's "Open") is a
 *                second way in for a pointer: it leaves the tab order and
 *                the accessibility tree, so the page is one stop, the row.
 *   as         the root element, "li" (default) or "div"
 *   details    { lines: [{ key, label, text, target? }], more? }: small
 *              read-only lines under the row (a tracker's metrics, D-26 B),
 *              each its label, its figure and an optional target ("This
 *              month 47.6 km", "Longest day 12.1 km · at least 10 km"), then
 *              `more` ("and 2 more") when lines are folded. A static list
 *              outside the link and the action: no focus stop and no new
 *              control (the lines are read as a plain list). A pointer's tap on the lines opens
 *              the row as a tap on its name does (the link's own click, so a
 *              router link navigates and onOpen runs), unless it ends a text
 *              selection there. Left out (or no lines), the row is exactly
 *              the one-line row.
 *
 * The name and the subtitle take up to two lines each before an ellipsis,
 * so a narrow phone (320px) still shows the reading.
 */
export default function TrackerRow({
  as: Tag = 'li',
  color,
  icon,
  name,
  subtitle,
  href,
  linkAs: LinkAs,
  onOpen,
  action,
  details,
  className,
  ...rest
}) {
  const openRef = useRef(null)
  const body = (
    <>
      <span className={s.icon} aria-hidden="true">
        {icon}
      </span>
      <span className={s.words}>
        <span className={s.name}>{name}</span>
        {subtitle && <Tick className={s.subtitle}>{subtitle}</Tick>}
      </span>
    </>
  )

  const opens = href !== undefined || !!onOpen
  let main
  if (opens) {
    main = (
      <LinkOrButton ref={openRef} className={s.open} href={href} linkAs={LinkAs} onClick={onOpen}>
        {body}
      </LinkOrButton>
    )
  } else {
    main = <span className={s.main}>{body}</span>
  }

  // A toggle turning done marks it once (TrackerRow.module.css, donePop).
  const [justDone, onDoneEnd] = useJustDone(!!action && action.href === undefined && !!action.pressed)

  let actionEl = null
  if (action) {
    const kind = action.kind || 'tint'
    const again = action.href !== undefined && href !== undefined && action.href === href
    const props = {
      className: s.action,
      'data-kind': kind,
      'data-wide': action.wide || undefined,
      'aria-label': again ? undefined : action.label,
      'aria-hidden': again ? 'true' : undefined,
      tabIndex: again ? -1 : undefined,
      onClick: action.onClick,
    }
    const inner = (
      <>
        {action.icon && (
          <span className={s.actionIcon} aria-hidden="true">
            {action.icon}
          </span>
        )}
        {action.text && <span aria-hidden={action.label ? 'true' : undefined}>{action.text}</span>}
      </>
    )
    if (action.href !== undefined) {
      actionEl = LinkAs ? (
        <LinkAs {...props} to={action.href}>
          {inner}
        </LinkAs>
      ) : (
        <a {...props} href={action.href}>
          {inner}
        </a>
      )
    } else {
      actionEl = (
        <button
          {...props}
          type="button"
          aria-pressed={kind === 'toggle' || action.pressed !== undefined ? !!action.pressed : undefined}
          data-just-done={justDone ? '' : undefined}
          onAnimationEnd={onDoneEnd}
        >
          {inner}
        </button>
      )
    }
  }

  const lines = details?.lines?.length ? details.lines : null

  // The lines are a pointer's way in too, with no stop of their own: a tap
  // there is the open target's click, its modifier keys kept (a Cmd or Ctrl
  // click opens a new tab, as on the name). Not when the tap ends a text
  // selection in the lines, or the row has no open target.
  const openFromLines = (e) => {
    const el = openRef.current
    if (!el || e.defaultPrevented) return
    const sel = window.getSelection?.()
    if (sel && !sel.isCollapsed && e.currentTarget.contains(sel.anchorNode)) return
    const { ctrlKey, metaKey, shiftKey, altKey } = e
    el.dispatchEvent(new MouseEvent('click', { bubbles: true, cancelable: true, view: window, ctrlKey, metaKey, shiftKey, altKey }))
  }

  return (
    <Tag
      className={[s.row, className].filter(Boolean).join(' ')}
      data-label={labelAttr(color, 'TrackerRow')}
      data-details={lines ? '' : undefined}
      {...rest}
    >
      {main}
      {actionEl}
      {lines && (
        <ul role="list" className={s.details} onClick={opens ? openFromLines : undefined}>
          {lines.map((line) => (
            <li key={line.key}>
              <span className={s.lineLabel}>{line.label}</span>{' '}
              <span className={s.lineFigure}>{line.text}</span>
              {line.target && <span className={s.lineTarget}>{` · ${line.target}`}</span>}
            </li>
          ))}
          {details.more && <li className={s.lineMore}>{details.more}</li>}
        </ul>
      )}
    </Tag>
  )
}
