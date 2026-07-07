import { useEffect, useRef } from 'react'
import { SUBSTRATE_META } from '../../constants/kinds.js'
import SubstrateIcon from '../SubstrateIcon.jsx'

// The "Telemetry timeline" section: a day of logs hanging off a vertical spine,
// one entry per tracker type, so a visitor sees the whole toolset used in
// sequence. Entries resolve into focus (blur -> sharp) as they scroll in, matching
// the Observatory motion rule. Static content; no auth/store.

const ENTRIES = [
  { t: '07:12', substrate: 'number', label: 'Number', text: 'Ran 5.2 km before work' },
  { t: '09:40', substrate: 'time', label: 'Time', text: 'Deep work session, 2h 15m' },
  { t: '12:15', substrate: 'dataset', label: 'Multi-field', text: 'Added “Klara and the Sun”, rated 4' },
  { t: '15:00', substrate: 'list', label: 'List', text: 'Garden log: repotted the basil' },
  { t: '18:30', substrate: 'game', label: 'Games', text: 'Darts vs Sam, 217 to 191' },
  { t: '21:00', substrate: 'project', label: 'Project', text: 'Finish the novel: first edit done' },
  { t: '21:30', substrate: 'number', label: 'Habit', text: 'Meditated, 8-day streak' },
]

export default function LandingTimeline() {
  const ref = useRef(null)

  useEffect(() => {
    const root = ref.current
    if (!root) return
    const items = Array.from(root.querySelectorAll('.lp-tl-item'))
    const revealAll = () => items.forEach((el) => el.classList.add('in'))

    const reduced = window.matchMedia && window.matchMedia('(prefers-reduced-motion: reduce)').matches
    if (reduced || typeof IntersectionObserver === 'undefined') {
      revealAll()
      return
    }

    // Reveal anything already within the viewport on mount (so the section is
    // never blank when it loads above the fold), then observe the rest as they
    // scroll in.
    const vh = window.innerHeight || document.documentElement.clientHeight
    items.forEach((el) => {
      if (el.getBoundingClientRect().top < vh * 0.92) el.classList.add('in')
    })

    const io = new IntersectionObserver(
      (entries) => {
        entries.forEach((e) => {
          if (e.isIntersecting) {
            e.target.classList.add('in')
            io.unobserve(e.target)
          }
        })
      },
      { threshold: 0.3, rootMargin: '0px 0px -6% 0px' },
    )
    items.forEach((el) => { if (!el.classList.contains('in')) io.observe(el) })
    return () => io.disconnect()
  }, [])

  return (
    <ol className="lp-timeline" ref={ref}>
      {ENTRIES.map((e, i) => (
        <li
          key={i}
          className="lp-tl-item"
          style={{ '--k': SUBSTRATE_META[e.substrate].color, transitionDelay: `${(i % 3) * 60}ms` }}
        >
          <span className="lp-tl-dot" />
          <span className="lp-tl-time tnum">{e.t}</span>
          <span className="lp-tl-text">{e.text}</span>
          <span className="lp-tl-chip">
            <SubstrateIcon substrate={e.substrate} size={12} strokeWidth={2.5} />
            {e.label}
          </span>
        </li>
      ))}
    </ol>
  )
}
