// A month of a tracker's days (D6, D-51), on its page, in the board's inspector
// and on someone else's tracker. In a file of its own so that their page, and
// the one someone signed out opens, comes without the rest of TrackerBody,
// which is how the owner logs.
import { useMemo, useState } from 'react'
import { IconButton, Icons, MonthGrid, MonthHeat, Section } from '../../ui'
import { useReader } from '../../hooks/useReader.js'
import { monthModel, shiftMonth } from '../../utils/trackerPage.js'
import { dayKey } from '../../utils/dates.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { WEEKDAY_NAMES, dayInWords, monthShades } from '../../utils/trend.js'
import t from './Trends.module.css'
import s from './Tracker.module.css'

const WEEKDAYS = ['M', 'T', 'W', 'T', 'F', 'S', 'S']

/**
 * A month of the tracker. With `basis` (the page, once its trend is known:
 * Trends.jsx#useTrends) the days are shaded by how much each held
 * (ui/charts/MonthHeat over utils/trend.js#monthShades), the heading's total
 * gives way to the day under the pointer or the keys ("Sun 11 Oct · 7.8
 * km"), and a legend names the ramp's ends; a yes/no, whose days are done or
 * not, the inspector (`compact`) and a trend still waiting for its private
 * parts keep MonthGrid's done days. `viewer`: someone else's page.
 */
export function MonthSection({ tracker, entries, now, compact, headingLevel, withoutTotal = false, ctx, basis = null, viewer = false }) {
  const [anchor, setAnchor] = useState(() => now)
  const [picked, setPicked] = useState(null)
  const reader = useReader()
  // Only the month a tile reads (this one) leaves its total to the tile.
  const thisMonth = dayKey(anchor).slice(0, 7) === dayKey(now).slice(0, 7)
  const m = monthModel(tracker, entries, anchor, now, { withoutTotal: withoutTotal && thisMonth, ctx })
  const current = m.key === dayKey(now).slice(0, 7)
  const title = `${m.name}${m.year !== now.getFullYear() ? ` ${m.year}` : ''}`
  const heat = useMemo(
    () => (basis && !compact ? monthShades(tracker, entries, m.key, { viewer, basis }) : null),
    // `reader`: whose units the days' figures read in.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [basis, compact, tracker, entries, m.key, viewer, reader],
  )
  const dayDate = (d) => new Date(m.year, Number(m.key.slice(5, 7)) - 1, d)
  // A day ahead has nothing to say; one with nothing says so.
  const ahead = (d) => m.today === 0 || (m.today != null && d > m.today)
  const dayText = (d) => heat?.texts[d - 1] || (ahead(d) ? '' : 'Nothing')
  const pickedWords = heat && picked ? [dayInWords(dayDate(picked), now), dayText(picked)].filter(Boolean).join(' · ') : ''
  const meta = pickedWords || m.meta
  const move = (next) => {
    setPicked(null)
    setAnchor(next)
  }
  return (
    <Section
      title={title}
      meta={compact ? m.meta : undefined}
      headingLevel={headingLevel}
      action={
        <span className={s.headEnd}>
          {!compact && meta && <span className={s.sectionMeta}>{meta}</span>}
          {(m.hasPrev || !current) && (
            <span className={s.monthNav}>
              <IconButton
                variant="bare"
                label="Previous month"
                icon={<Icons.chevronLeft size={18} />}
                aria-disabled={!m.hasPrev || undefined}
                onClick={() => m.hasPrev && move(shiftMonth(m.key, -1))}
              />
              <IconButton
                variant="bare"
                label="Next month"
                icon={<Icons.chevronRight size={18} />}
                aria-disabled={!m.hasNext || undefined}
                onClick={() => m.hasNext && move(shiftMonth(m.key, 1))}
              />
            </span>
          )}
        </span>
      }
    >
      <div data-label={colorIdOf(tracker)} className={heat ? t.heat : undefined}>
        {heat ? (
          <>
            <MonthHeat
              days={m.days}
              startWeekday={m.startWeekday}
              shades={heat.shades}
              steps={heat.steps}
              today={m.today}
              weekdays={WEEKDAYS}
              picked={picked}
              onPick={setPicked}
              dayLabel={(d) => `${WEEKDAY_NAMES[(dayDate(d).getDay() + 6) % 7]} ${d} ${m.name}${dayText(d) ? `: ${dayText(d)}` : ''}`}
              label={title}
              drawKey={m.key}
            />
            <p className={t.legend} aria-hidden="true">
              {heat.legend[0]}
              <span className={t.ramp} data-steps={heat.steps}>
                {Array.from({ length: heat.steps }, (_, i) => (
                  <span key={i} />
                ))}
              </span>
              {heat.legend[1]}
            </p>
          </>
        ) : (
          <MonthGrid
            days={m.days}
            startWeekday={m.startWeekday}
            done={m.done}
            today={m.today}
            weekdays={WEEKDAYS}
            size={compact ? 'sm' : 'md'}
            monthName={title}
          />
        )}
      </div>
    </Section>
  )
}
