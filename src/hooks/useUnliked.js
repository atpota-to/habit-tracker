// The likes you took back this session (subject URIs). Until the store has
// read your likes (hooks/useOwnRecords: a failed first load holds none), the
// AppView's `likedByMe` stands for yours (utils/engagement.js
// #likeCountWithLocal), and an unlike can't take it out of a list it was
// never in: this set says you did, so the heart lets go at once and the next
// press likes again. Once the store has read your likes it is the word on
// them and this set reads as nothing.
//
//   unlike(uri)        unlikeSubject(uri), remembered here first
//   useUnliked()       the set, for likeCountWithLocal's `unliked`
import { useSyncExternalStore } from 'react'
import { unlikeSubject } from '../state/trackerStore.js'

let unliked = new Set()
const listeners = new Set()

export function unlike(uri) {
  if (uri && !unliked.has(uri)) {
    unliked = new Set(unliked).add(uri)
    listeners.forEach((l) => l())
  }
  return unlikeSubject(uri)
}

function subscribe(l) {
  listeners.add(l)
  return () => listeners.delete(l)
}

const snapshot = () => unliked

export function useUnliked() {
  return useSyncExternalStore(subscribe, snapshot, snapshot)
}

export default useUnliked
