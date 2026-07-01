// Tiny global store for the onboarding wizard's open/closed state. Kept separate
// from uiStore (sheets) because the wizard is a full-screen surface rendered at
// the Layout level, and it needs to be launchable from anywhere — the empty
// Trackers state, Settings ("Set up your trackers"), etc. First-run auto-open is
// decided in Layout from the synced preferences record; this store only carries
// the *manual* replay flag.
import { useSyncExternalStore } from 'react'

let state = { open: false }
const listeners = new Set()

function emit() {
  state = { ...state }
  listeners.forEach((l) => l())
}
function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

export function openOnboarding() {
  state = { open: true }
  emit()
}
export function closeOnboarding() {
  state = { open: false }
  emit()
}

export function useOnboarding() {
  return useSyncExternalStore(subscribe, () => state)
}
