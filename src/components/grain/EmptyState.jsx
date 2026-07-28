import { cx } from '../../utils/grain.js'

/**
 * EmptyState — a sentence, and at most one thing to do about it. Left-aligned,
 * no icon tile, no illustration, no centred graphic: an empty screen is a fact,
 * not an event.
 *
 * It sits directly under the head it belongs to at a deliberate offset (1u on a
 * page, less inside a sheet body — the sheet head's hairline is already the
 * separation), so twelve screens do not each invent their own spacing.
 *
 * TWO RULES THIS COMPONENT ENFORCES, because every screen got them wrong:
 *
 * 1. THE LABEL IS OPTIONAL AND MUST NOT RESTATE THE HEAD. A sheet titled
 *    "Notifications" over a label reading "NO NOTIFICATIONS YET" says one thing
 *    twice, 113px apart; the Challenges page managed "Nothing running yet." AND
 *    "NO CHALLENGES YET" on the same screen. Pass `bare` (or simply no `label`)
 *    wherever the surface already names itself — which is every sheet, and any
 *    section with a `.g-sec-head` above it.
 * 2. ONE CALL TO ACTION. `action` is a single node. If the head already carries
 *    a "+ New", do not pass one here — the empty state is not a second chance
 *    to ask.
 *
 *   <EmptyState bare action={<Btn onClick={create}>New tracker</Btn>}>
 *     Everything you track lives on your own PDS.
 *   </EmptyState>
 */
export default function EmptyState({ label, children, action, bare = false, className, ...rest }) {
  const showLabel = !bare && label != null
  return (
    <div className={cx('g-empty', className)} {...rest}>
      {showLabel && <div className="g-label">{label}</div>}
      {children != null && <p className={cx('g-lede', showLabel && 'g-mt-2')}>{children}</p>}
      {action != null && <div className="g-mt-4">{action}</div>}
    </div>
  )
}
