import { cx } from '../mt/cx.js'

/**
 * The landing page's section words — `Board · Log · Your data · Kinds` — in
 * the dock's word row on a phone and at the right of the desk foot on
 * desktop (docs/multitrack.md §G "Landing").
 *
 * They are LINKS, not a `Words` radiogroup: a word here moves the page to a
 * section, it does not choose a value. The one the page is at reads 600 ink
 * (`aria-current="location"`), and `onGo` scrolls rather than jumping so the
 * sticky bar is accounted for.
 *
 * @param {Array<{id:string,label:string}>} items
 * @param {string} active
 * @param {(id: string) => void} onGo
 * @param {boolean} [desk]   the desk foot's 13px sans words (`.mt-desk-nav`)
 */
export default function SectionWords({ items, active, onGo, desk = false }) {
  return (
    <nav className={desk ? 'mt-desk-nav' : 'mt-words mt-landing-nav'} aria-label="Sections">
      {items.map((it) => {
        const on = it.id === active
        return (
          <a
            key={it.id}
            href={`#${it.id}`}
            className={desk ? undefined : cx('mt-word', on && 'mt-word--on')}
            aria-current={on ? 'location' : undefined}
            onClick={(e) => {
              e.preventDefault()
              onGo(it.id)
            }}
          >
            {it.label}
          </a>
        )
      })}
    </nav>
  )
}
