import { useEffect, useId, useState } from 'react'
import { getResolvedTheme, getThemeChoice, onThemeChange, setTheme } from '../../app/theme.js'
import { SECTIONS, findSection } from './sections.js'
import s from './Gallery.module.css'

const CHOICES = [
  ['system', 'System'],
  ['light', 'Light'],
  ['dark', 'Dark'],
]

function hrefFor(name) {
  const p = new URLSearchParams(window.location.search)
  if (name) p.set('section', name)
  else p.delete('section')
  const q = p.toString()
  return q ? `?${q}` : window.location.pathname
}

// Native radios inside labels: arrow keys, focus and the radiogroup role come
// from the platform. Not the Segmented primitive (P2.4); just the gallery's.
function ThemeSwitch({ choice, onChange }) {
  const name = useId()
  return (
    <fieldset className={s.switch}>
      <legend className="sr">Theme</legend>
      {CHOICES.map(([value, label]) => (
        <label key={value} className={s.option}>
          <input
            className="sr"
            type="radio"
            name={name}
            value={value}
            checked={choice === value}
            onChange={() => onChange(value)}
          />
          <span>{label}</span>
        </label>
      ))}
    </fieldset>
  )
}

export default function Gallery({ only }) {
  const [theme, setThemeState] = useState(() => ({ choice: getThemeChoice(), resolved: getResolvedTheme() }))
  const pinned = new URLSearchParams(window.location.search).has('theme')

  useEffect(() => onThemeChange(setThemeState), [])

  const current = only ? findSection(only) : null
  const shown = only ? (current ? [current] : []) : SECTIONS

  useEffect(() => {
    if (only && !current) console.error(`No gallery section called "${only}"`)
  }, [only, current])

  // The shoot script waits for this before it takes a picture.
  useEffect(() => {
    let cancelled = false
    document.fonts.ready.then(() =>
      requestAnimationFrame(() => {
        if (!cancelled) document.documentElement.dataset.galleryReady = '1'
      }),
    )
    return () => {
      cancelled = true
    }
  }, [])

  return (
    <div className={s.page}>
      <header className={s.head}>
        <div className={s.titles}>
          <span className={s.kicker}>Concept D</span>
          <h1 className={s.title}>UI gallery</h1>
        </div>
        <ThemeSwitch choice={theme.choice} onChange={(c) => setTheme(c, { persist: !pinned })} />
      </header>

      <nav aria-label="Sections" className={s.nav}>
        <ul role="list" className={s.navList}>
          <li>
            <a className={s.navLink} href={hrefFor(null)} aria-current={!only ? 'page' : undefined}>
              All sections
            </a>
          </li>
          {SECTIONS.map((sec) => (
            <li key={sec.name}>
              <a
                className={s.navLink}
                href={hrefFor(sec.name)}
                aria-current={current?.name === sec.name ? 'page' : undefined}
              >
                {sec.title}
              </a>
            </li>
          ))}
        </ul>
      </nav>

      <main className={s.main}>
        {shown.length === 0 && <p className={s.empty}>There is no section called {only}.</p>}
        {shown.map(({ name, title, Section }) => (
          <section key={name} aria-labelledby={`sec-${name}`} className={s.section} data-section={name}>
            <h2 id={`sec-${name}`} className={s.sectionTitle}>
              {title}
            </h2>
            <Section theme={theme.resolved} />
          </section>
        ))}
      </main>
    </div>
  )
}
