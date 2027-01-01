// Block someone, with Undo (data-map §2.15): the one block action every
// moderation surface uses (the block confirm in profile/Moderation.jsx, and
// the Block offer on the report sheet once a report is sent).
//
// Blocking writes through the offline-first store (`blockUser`), which also
// drops your follow of them; Undo unblocks and, when there was a follow,
// puts it back. They are never told, but a block is a public record (the
// words beside every Block say so: `blockLine`).
//
// Focus: the button that blocked usually leaves the page with their content
// (a feed card, a reply, the report sheet over it). So once the block lands,
// focus moves to the toast's Undo when it would otherwise be on <body>, the
// toast stays while it holds focus or the pointer (WCAG 2.2.1) and goes
// TTL ms after that, and when it goes (Undo, its close, the timeout) with
// focus in it, focus moves to the screen (main#main) rather than <body>.
import { blockUser, followUser, isFollowing, unblockUser } from '../../state/trackerStore.js'
import { dismissToast, pushToast } from '../../state/toastStore.js'
import { blocks } from '../../services/feedService.js'
import { blockWords, personWords } from '../../utils/moderation.js'

const TTL = 8000 // the toast's time once nothing holds it
const CATCH = 2000 // how long after a block lost focus is handed to Undo
const TICK = 200

/** The words beside a Block for this person: what it does, said honestly. */
export function blockLine(did) {
  return blockWords({ following: !!did && isFollowing(did) })
}

// Focus is nowhere useful: on <body>, gone from the page, or inside a sheet
// on its way out (ui/Sheet.jsx marks it data-overlay="closing").
function focusLost() {
  const a = document.activeElement
  return !a || a === document.body || !a.isConnected || !!a.closest?.('[data-overlay="closing"]')
}

// The toast that says `message`, newest first (ui/Toast: the region's
// children, each with its message in a <p>).
function findToast(message) {
  const region = document.querySelector('[data-toast-region]')
  if (!region) return null
  return [...region.children].reverse().find((el) => el.querySelector('p')?.textContent === message) || null
}

const undoOf = (el) => [...(el?.querySelectorAll('button') || [])].find((b) => b.textContent.trim() === 'Undo') || null
const focusScreen = () => document.getElementById('main')?.focus({ preventScroll: true })

/** Block someone, and offer Undo that also restores a follow the block dropped. */
export function blockWithUndo(person) {
  const did = person?.did
  if (!did) return
  const wasFollowing = isFollowing(did)
  const done = blockUser(did)
  const message = `Blocked ${personWords(person)}`
  const id = pushToast(message, 'info', 0, {
    label: 'Undo',
    onAction: async () => {
      // The block writes, then drops the follow: let it finish first, so
      // the follow put back here is the last word.
      await done?.catch?.(() => {})
      blocks.unblocked(did)
      await unblockUser(did)
      if (wasFollowing) await followUser(did)
    },
  })
  if (typeof document === 'undefined' || typeof window === 'undefined') return

  // Time is counted in ticks, not the clock, so a pinned clock can't stop it.
  let ticks = 0
  let idle = 0 // ticks since something last held the toast
  let toast = null
  let held = false // focus was in the toast at the last look
  const timer = window.setInterval(() => {
    ticks += 1
    if (!toast) toast = findToast(message)
    if (toast && !toast.isConnected) {
      // Gone (Undo, its close button): don't leave focus on <body>.
      window.clearInterval(timer)
      if (held && focusLost()) focusScreen()
      return
    }
    if (!toast) {
      if (ticks * TICK > TTL) {
        window.clearInterval(timer)
        dismissToast(id)
      }
      return
    }
    if (ticks * TICK < CATCH && focusLost()) undoOf(toast)?.focus()
    held = toast.contains(document.activeElement)
    if (held || toast.matches(':hover')) idle = 0
    else if (++idle * TICK >= TTL) {
      window.clearInterval(timer)
      dismissToast(id)
    }
  }, TICK)
}
