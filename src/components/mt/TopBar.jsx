import { cx } from './cx.js'
import { useDesktop } from './useDesktop.js'

/**
 * TopBar — 44px on a phone, 52px on desktop, with a 1px ink line under it.
 *
 *   <TopBar title="Week 38"
 *           right={<><span className="mt-caps mt-dim">4 of 6 kept so far</span><NewTrack/></>} />
 *   <TopBar left={<BackLink to="/">Tracks</BackLink>} title="Solo · time"
 *           centre={<Toggle2 …/>} />
 *
 * Three slots (docs/multitrack.md §C.1, §C.2). Left is the screen's caps
 * title — a NOUN, "WEEK 38", "NEW TRACK · 2 OF 3" — or a node before it (a
 * BackLink). A screen may declare BOTH, and then the bar reads "‹ Run ·
 * SETTINGS" (Settings.dc.html); `left` alone replaces the title. Centre carries the Timeline | Log toggle or the scope
 * words. Right carries the reading, the "+ Track" word and the offline/syncing
 * `status` words. (`nav` is an optional desktop-only slot; the shell does not
 * use it — the five nav words live in `.mt-desk-foot`, per the artboards.)
 *
 * DESKTOP DETECTION. `nav` is rendered only at ≥1000px. By default TopBar
 * decides that itself with the `useDesktop()` matchMedia hook in this folder,
 * so a screen can mount a TopBar without knowing the viewport. The shell,
 * which already knows, passes `desktop` explicitly and skips the second
 * listener — pass it whenever you have it, because it also avoids the one
 * frame of phone shape a fresh matchMedia subscription costs.
 *
 * The bar is presentational: it holds no store, no router state and no
 * chrome registry. `Layout` renders one, fed from `chromeStore`.
 *
 * @param {import('react').ReactNode} [title]   caps text for the left slot
 * @param {import('react').ReactNode} [left]    a back link before the title
 * @param {import('react').ReactNode} [centre]
 * @param {import('react').ReactNode} [right]
 * @param {import('react').ReactNode} [nav]     desktop-only nav words
 * @param {import('react').ReactNode} [status]  the offline / syncing words
 * @param {boolean} [desktop]                   override the internal breakpoint
 */
export default function TopBar({ title, left, centre, right, nav, status, desktop, className, ...rest }) {
  const auto = useDesktop()
  const wide = desktop === undefined ? auto : desktop

  return (
    <header className={cx('mt-topbar', className)} {...rest}>
      <div className="mt-topbar-l">
        {left}
        {title ? <span className="mt-topbar-title mt-caps--l mt-ink">{title}</span> : null}
      </div>
      <div className="mt-topbar-c">{centre}</div>
      <div className="mt-topbar-r">
        {right}
        {status}
        {wide && nav ? <nav className="mt-desk-nav">{nav}</nav> : null}
      </div>
    </header>
  )
}
