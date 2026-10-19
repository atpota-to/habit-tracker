import s from './TrackerRow.module.css'

/**
 * TrackerRow: a tracker with its one-tap action on the right (spec 5, D4).
 * The caller decides what the action is and passes its state.
 *
 *   <TrackerRow label="slate" icon={<DropIcon />} name="Water" subtitle="5 of 8 glasses"
 *     action={{ icon: <PlusIcon />, label: 'Add a glass of water', onClick }} />
 *
 * Props
 *   label      the tracker's label id; the icon tile is its solid
 *   icon       the tracker's icon (an svg, drawn at 20px, aria-hidden)
 *   name       the tracker's name; subtitle: one line under it
 *   href / linkAs / onOpen   make the icon, name and subtitle open the
 *              tracker (a link or a button), separate from the action
 *   action     { label?, text?, icon?, onClick?, href?, pressed?, kind?, wide? }
 *              - text: the visible word ("Log", "Rate", "Note", "Start");
 *                label: the accessible name when the visible word is not
 *                enough or there is only an icon ("Add a glass of water")
 *              - kind: "tint" (default: the label's tint, its ink text),
 *                "toggle" (an outline with a check; pressed paints it done),
 *                "solid" (the label's solid, e.g. Stop while a clock runs)
 *              - pressed: for a toggle (aria-pressed). A button whose word
 *                changes instead (Start, Stop) leaves it out.
 *              - wide: a 76px button for a word with an icon ("▸ Start")
 *              - href: render the action as a link (opens the log sheet)
 *   as         the root element, "li" (default) or "div"
 */
export default function TrackerRow({
  as: Tag = 'li',
  label,
  icon,
  name,
  subtitle,
  href,
  linkAs: LinkAs,
  onOpen,
  action,
  className,
  ...rest
}) {
  const body = (
    <>
      <span className={s.icon} aria-hidden="true">
        {icon}
      </span>
      <span className={s.words}>
        <span className={s.name}>{name}</span>
        {subtitle && <span className={s.subtitle}>{subtitle}</span>}
      </span>
    </>
  )

  let main
  if (href !== undefined) {
    main = LinkAs ? (
      <LinkAs className={s.open} to={href} onClick={onOpen}>
        {body}
      </LinkAs>
    ) : (
      <a className={s.open} href={href} onClick={onOpen}>
        {body}
      </a>
    )
  } else if (onOpen) {
    main = (
      <button type="button" className={s.open} onClick={onOpen}>
        {body}
      </button>
    )
  } else {
    main = <span className={s.main}>{body}</span>
  }

  let actionEl = null
  if (action) {
    const kind = action.kind || 'tint'
    const props = {
      className: s.action,
      'data-kind': kind,
      'data-wide': action.wide || undefined,
      'aria-label': action.label,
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
        >
          {inner}
        </button>
      )
    }
  }

  return (
    <Tag className={[s.row, className].filter(Boolean).join(' ')} data-label={label} {...rest}>
      {main}
      {actionEl}
    </Tag>
  )
}
