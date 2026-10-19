// The List | Board switch at the top of Trackers (spec §5 Segmented, the nav
// kind: links with aria-current).
//
// The switch is a route change, so the screen remounts and the segment that
// had focus is gone. A switch made here hands focus to the new current
// segment once the other view mounts (useRouteFocus then leaves it, since
// focus is already inside <main>), so a keyboard user stays on the control.
// Only a press on the switch arms it, and only for a few seconds.
import { forwardRef, useEffect, useRef } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { Segmented } from '../../ui'
import { BOARD_PATH, TRACKERS_PATH } from '../../app/nav.js'
import s from '../Screens.module.css'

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

export default function ViewSwitch({ value }) {
  const box = useRef(null)
  const { key } = useLocation()

  useEffect(() => {
    if (!armedAt) return
    const fresh = Date.now() - armedAt < ARMED_MS
    armedAt = 0
    if (fresh) box.current?.querySelector('[aria-current="page"]')?.focus({ preventScroll: true })
  }, [key])

  return (
    <div className={s.row} ref={box}>
      <Segmented
        kind="nav"
        label="View"
        stretch={false}
        linkAs={ViewLink}
        value={value}
        items={[
          { value: 'list', label: 'List', href: TRACKERS_PATH },
          { value: 'board', label: 'Board', href: BOARD_PATH },
        ]}
      />
    </div>
  )
}
