// The List | Board | Insights switch at the top of Trackers (spec §5 Segmented, the nav
// kind: links with aria-current). Across the width under the title on a phone
// (D4, D5), sized to its words in the header on desktop (DD3).
//
// The switch is a route change, so the screen remounts and the segment that
// had focus is gone. A switch made here hands focus to the new current
// segment once the other view mounts (useRouteFocus then leaves it, since
// focus is already inside <main>), so a keyboard user stays on the control.
// Only a press on the switch arms it, and only for a few seconds.
import { forwardRef, useEffect, useRef } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Segmented } from '../../ui'
import { BOARD_PATH, INSIGHTS_PATH, LIST_PATH } from '../../app/nav.js'

const ARMED_MS = 5000
let armedAt = 0

const plain = (e) => !(e.defaultPrevented || e.button > 0 || e.metaKey || e.ctrlKey || e.shiftKey || e.altKey)

const ViewLink = forwardRef(function ViewLink({ onClick, ...props }, ref) {
  return (
    <Link
      ref={ref}
      {...props}
      onClick={(e) => {
        onClick?.(e)
        if (plain(e)) armedAt = Date.now()
      }}
    />
  )
})

export default function ViewSwitch({ value, stretch = false, search = '', className }) {
  const box = useRef(null)
  const { key } = useLocation()

  useEffect(() => {
    if (!armedAt) return
    const fresh = Date.now() - armedAt < ARMED_MS
    const el = box.current?.querySelector('[aria-current="page"]')
    if (!fresh) {
      armedAt = 0
      return
    }
    if (el && el.getClientRects().length) {
      armedAt = 0
      el.focus({ preventScroll: true })
    }
  }, [key])

  // The grouping travels with the switch, so List and Board show the same groups.
  const q = search ? `?${search}` : ''
  return (
    <div className={className} ref={box}>
      <Segmented
        kind="nav"
        label="View"
        stretch={stretch}
        linkAs={ViewLink}
        value={value}
        items={[
          { value: 'list', label: 'List', href: `${LIST_PATH}${q}` },
          { value: 'board', label: 'Board', href: `${BOARD_PATH}${q}` },
          { value: 'insights', label: 'Insights', href: `${INSIGHTS_PATH}${q}` },
        ]}
      />
    </div>
  )
}
