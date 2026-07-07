import { useEffect } from 'react'

// Landing-page scroll parallax. Publishes the window scroll offset as a single
// CSS custom property (--lp-y, a unitless px number) on <html> once per frame;
// parallax layers read it in calc() with their own --pspeed, so the whole effect
// is one style write per frame and the compositor does the rest. The fixed sky
// stays put while foreground layers drift over it at different rates, giving the
// content depth against the Observatory backdrop. No-op under reduced motion.
export function useParallax() {
  useEffect(() => {
    if (typeof window === 'undefined') return
    if (window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches) return

    const root = document.documentElement
    let raf = 0
    const apply = () => {
      raf = 0
      root.style.setProperty('--lp-y', String(window.scrollY || window.pageYOffset || 0))
    }
    const onScroll = () => {
      if (!raf) raf = requestAnimationFrame(apply)
    }

    apply()
    window.addEventListener('scroll', onScroll, { passive: true })
    window.addEventListener('resize', onScroll, { passive: true })
    return () => {
      window.removeEventListener('scroll', onScroll)
      window.removeEventListener('resize', onScroll)
      if (raf) cancelAnimationFrame(raf)
      root.style.removeProperty('--lp-y')
    }
  }, [])
}
