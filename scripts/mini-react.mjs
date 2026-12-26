// A small React for the check scripts' hooks: useState, useEffect, useMemo,
// useCallback, useRef and useSyncExternalStore with real re-renders, effect
// order, cleanups and unmount, so a check can call a hook's callbacks and
// read what it renders next. (react-dom's server renderer renders once and
// never runs an effect.)
export const MINI_REACT = `
let current = null
function slot(init) {
  const inst = current
  if (!inst) throw new Error('a hook outside a render')
  const i = inst.i++
  if (!(i in inst.hooks)) inst.hooks[i] = init()
  return [inst.hooks[i], inst]
}
const changed = (a, b) => !a || !b || a.length !== b.length || a.some((x, i) => !Object.is(x, b[i]))
export function useState(init) {
  const [s, inst] = slot(() => ({ value: typeof init === 'function' ? init() : init }))
  if (!s.set) {
    s.set = (v) => {
      const next = typeof v === 'function' ? v(s.value) : v
      if (Object.is(next, s.value) || inst.dead) return
      s.value = next
      if (inst.busy) inst.dirty = true
      else inst.render()
    }
  }
  return [s.value, s.set]
}
export function useRef(init) {
  const [s] = slot(() => ({ current: init }))
  return s
}
export function useMemo(fn, deps) {
  const [s] = slot(() => ({ deps: null, value: undefined, init: true }))
  if (s.init || changed(s.deps, deps)) {
    s.value = fn()
    s.deps = deps
    s.init = false
  }
  return s.value
}
export function useCallback(fn, deps) {
  return useMemo(() => fn, deps)
}
export function useEffect(effect, deps) {
  const [s, inst] = slot(() => ({ deps: null, cleanup: null, init: true }))
  if (s.init || !deps || changed(s.deps, deps)) {
    s.init = false
    s.deps = deps
    inst.pending.push(s)
    s.effect = effect
  }
}
export const useLayoutEffect = useEffect
export function useSyncExternalStore(subscribe, read) {
  const [, again] = useState(0)
  useEffect(() => subscribe(() => again((n) => n + 1)), [subscribe])
  return read()
}
export function renderHook(fn) {
  const inst = { hooks: [], i: 0, pending: [], busy: false, dirty: false, dead: false, renders: 0 }
  inst.props = undefined
  inst.render = () => {
    inst.busy = true
    try {
      let guard = 0
      do {
        inst.dirty = false
        inst.i = 0
        inst.pending = []
        current = inst
        try {
          inst.result = fn(inst.props)
        } finally {
          current = null
        }
        inst.renders++
        for (const s of inst.pending) {
          if (typeof s.cleanup === 'function') s.cleanup()
          const c = s.effect()
          s.cleanup = typeof c === 'function' ? c : null
        }
        if (++guard > 50) throw new Error('a render loop')
      } while (inst.dirty)
    } finally {
      inst.busy = false
    }
  }
  inst.rerender = (props) => {
    inst.props = props
    inst.render()
  }
  inst.unmount = () => {
    inst.dead = true
    for (const s of inst.hooks) if (s && typeof s.cleanup === 'function') s.cleanup()
  }
  return inst
}
export default { useState, useRef, useMemo, useCallback, useEffect, useLayoutEffect, useSyncExternalStore }
`
