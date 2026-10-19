import { useCallback } from 'react'

/**
 * useTrackerSettingsReveal() → an `onFocus` for a form (a tracker's settings,
 * New tracker) that keeps a focused choice card clear of the tab bar and the
 * sticky foot (WCAG 2.4.11).
 *
 * The browser scrolls the focused control into view, and for a ChoiceCard or
 * a Checkbox that control is the small radio or box at the top of a taller
 * card: it can sit inside the viewport while the card's lower half, and the
 * focus ring round it, are under the bar. So once keyboard focus lands on a
 * radio or a checkbox, the whole card (the box that draws the ring) is
 * scrolled into the page's scroll-padding when it fits there, else its label.
 * It waits a frame, so a card that opens as an arrow key chooses it is
 * measured open. Pointer focus (a tap, a click) never scrolls.
 */
export function useTrackerSettingsReveal() {
  return useCallback((e) => {
    const t = e.target
    if (!isChoiceInput(t)) return
    requestAnimationFrame(() => {
      if (document.activeElement === t) revealChoice(t)
    })
  }, [])
}

function isChoiceInput(el) {
  return el instanceof HTMLInputElement && (el.type === 'radio' || el.type === 'checkbox')
}

function focusVisible(el) {
  try {
    return el.matches(':focus-visible')
  } catch {
    return false
  }
}

/** Scroll a focused radio's or checkbox's card (else its label) clear of the page's bars. */
export function revealChoice(input) {
  if (!isChoiceInput(input) || !focusVisible(input)) return
  const label = input.closest('label')
  if (!label) return
  // The card is the box that draws the focus ring (ChoiceCard rings its
  // card, not the input).
  const parent = label.parentElement
  const ring = parent && getComputedStyle(parent).outlineStyle !== 'none' ? parent : null
  const root = document.scrollingElement || document.documentElement
  const cs = getComputedStyle(root)
  const room = window.innerHeight - (parseFloat(cs.scrollPaddingTop) || 0) - (parseFloat(cs.scrollPaddingBottom) || 0)
  const box = ring && ring.getBoundingClientRect().height <= room ? ring : label
  // 'nearest' does nothing when the box is already in view, and respects
  // the scroll-padding the screens set for their bars.
  box.scrollIntoView({ block: 'nearest', inline: 'nearest' })
}

export default useTrackerSettingsReveal
