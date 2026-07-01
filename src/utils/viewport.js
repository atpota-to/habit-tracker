// iOS standalone PWAs briefly mis-report the viewport at launch, so a shell
// sized with 100dvh / inset:0 / bottom:0 renders with a gap under the bottom tab
// bar that only snaps to the bottom once you scroll or drag. Fix: drive the shell
// height from JS — the shell is top-anchored and gets an explicit pixel height
// read from window.innerHeight, re-asserted whenever the viewport can change and
// a couple of times right after launch to catch the settle (so no user gesture is
// needed). Exposed as the --app-height custom property, consumed by .app in CSS.
export function initAppHeight() {
  const doc = document.documentElement
  const apply = () => {
    const h = window.innerHeight
    if (h) doc.style.setProperty('--app-height', h + 'px')
  }
  apply()
  // The launch viewport can be wrong for a frame or two; re-assert until it settles.
  requestAnimationFrame(apply)
  setTimeout(apply, 120)
  setTimeout(apply, 500)
  window.addEventListener('resize', apply)
  window.addEventListener('orientationchange', apply)
  window.addEventListener('pageshow', apply)
  // visualViewport fires when iOS finishes settling the launch viewport; apply()
  // still reads window.innerHeight (which the keyboard doesn't shrink), so this
  // only helps catch the settle — it won't collapse the shell behind the keyboard.
  window.visualViewport?.addEventListener('resize', apply)
}
