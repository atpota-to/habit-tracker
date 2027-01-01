import { useEffect, useState } from 'react'
import { useIsMobile } from '../hooks/useIsMobile.js'
import { useSignedOut } from '../hooks/useSignedOut.js'

// The top padding every page foot starts from (--s-3, spec §4.1's flow foot:
// 12px 16px 30px). What a foot adds past it is room it makes over itself.
const BASE_PAD = 12

/**
 * A page's own bottom bar on a phone (spec §4.1's flow foot, in place of the
 * tab bar: main[data-tabbar="off"]) is as tall as what it holds: a time
 * tracker's category row makes it two rows, Edit profile's offline line one
 * more. Its own height goes on <html> as --foot-h, which the shell reads as
 * --tabbar-h (app/Shell.module.css), so a focused control scrolls clear of
 * it, toasts sit above it, and the running clock's strip sits on it
 * (app/RunningClock.module.css).
 *
 * "Own" leaves out the room the bar makes over itself, its top padding past
 * --s-3: a toast that stays and the clock's strip both lie over that room,
 * and counting it would push them up by their own height.
 *
 *   const foot = usePageFoot(phone)
 *   <ScrollFoot ref={foot} className={s.foot}>…</ScrollFoot>
 *
 * What it returns is a callback ref, so a foot that mounts after the page
 * (a challenge's, once it is read) is measured when it arrives.
 */
/**
 * `data-tabbar` for a page further in than one with its own foot (a
 * tracker's History and Settings, a group's page under Groups): "none" on a
 * phone, so the tab bar that stepped aside on the way in doesn't come back
 * half way down and leave again (app/Shell.module.css; the audit's U4).
 * Nothing on desktop, nor signed out, where the page has the public bar.
 *
 *   <Screen name="tracker-history" data-tabbar={useNoTabBar()}>
 */
export function useNoTabBar() {
  const phone = useIsMobile()
  const signedOut = useSignedOut()
  return phone && !signedOut ? 'none' : undefined
}

export function usePageFoot(on = true) {
  const [el, setEl] = useState(null)
  useEffect(() => {
    if (!on || !el) return undefined
    const root = document.documentElement
    const apply = () => {
      const room = Math.max(0, (parseFloat(getComputedStyle(el).paddingTop) || 0) - BASE_PAD)
      root.style.setProperty('--foot-h', `${Math.ceil(el.getBoundingClientRect().height - room)}px`)
    }
    apply()
    const ro = typeof ResizeObserver !== 'undefined' ? new ResizeObserver(apply) : null
    ro?.observe(el)
    return () => {
      ro?.disconnect()
      root.style.removeProperty('--foot-h')
    }
  }, [el, on])
  return setEl
}
