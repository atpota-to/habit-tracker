// Home's check-in block (spec §5 CheckinHero, §6; D1, D1b, DD1): last night's
// leftovers, the hero for the check-in due soonest, the rest as rows under it,
// and, with nothing due, the next one as the smaller upcoming hero (today) or
// a quiet card (a later day).
import { useLayoutEffect, useRef } from 'react'
import { Link } from 'react-router-dom'
import { Button, Card, CheckinCatchUp, CheckinHero, List, ListRow } from '../../ui'
import { pushToast } from '../../state/toastStore.js'
import { CHECKINS_PATH, checkinDonePath, checkinPath, checkinSetupPath, go } from '../../app/nav.js'
import { FromHomeLink } from '../../hooks/useYouBack.js'
import { listWords } from '../../utils/homeModel.js'
import s from './Home.module.css'

/**
 * Start a check-in. Last night's leftovers name the occurrence to resume
 * (`state.rkey`, which the check-in screen reads); otherwise the check-in
 * works out which occurrence is due itself (utils/checkinFlow.js).
 */
export function startCheckin(d) {
  if (!d) return false
  if ((d.catchUp || d.reason) && d.rkey) return go(checkinPath(d.id), { state: { rkey: d.rkey } })
  return go(checkinPath(d.id))
}

// What letting a leftover go says, and what Undo brings back.
function letGoWords(cu) {
  const names = cu.names || []
  if (names.length && names.length <= 3) return `Let ${listWords(names)} go`
  // A word joiner after each hyphen keeps "check-in" on one line in the toast.
  const name = String(cu.name || 'check-in').toLowerCase().replace(/-/g, '-⁠')
  return `Let last night’s ${name} go`
}

function Hero({ d, layout, startKey }) {
  const wide = layout === 'desktop'
  const plain = !d.catchUp
  // The streak opens the summary of the last finished occurrence, which
  // prints the streak and its rule (D1 links it to D3).
  const streakHref = d.streak ? checkinDonePath(d.id) : undefined
  const onStreak =
    d.streak && d.streakRkey
      ? (e) => {
          e.preventDefault()
          go(checkinDonePath(d.id), { state: { rkey: d.streakRkey } })
        }
      : undefined
  return (
    <CheckinHero
      className={s.hero}
      name={d.name}
      state={d.state}
      remaining={d.remaining}
      done={d.done}
      total={d.total}
      headline={d.headline}
      line={wide ? d.lineDesktop : d.line}
      streak={d.streak || undefined}
      streakHref={streakHref}
      onStreak={onStreak}
      queue={d.queue}
      startLabel={d.startLabel}
      startHref={plain ? checkinPath(d.id) : undefined}
      onStart={plain ? undefined : () => startCheckin(d)}
      startKey={startKey}
      linkAs={Link}
      layout={layout}
    />
  )
}

function OtherRows({ others }) {
  return (
    <List label="Other check-ins">
      {others.map((o) => (
        <ListRow
          key={o.id}
          title={o.name}
          subtitle={o.subtitle}
          trailing={
            o.startable ? (
              <Button
                variant="secondary"
                size="sm"
                pill
                href={checkinPath(o.id)}
                linkAs={Link}
                onClick={o.catchUp ? (e) => (e.preventDefault(), startCheckin(o)) : undefined}
                aria-label={`${o.startLabel || 'Start'} ${o.name}`}
              >
                {o.startLabel || 'Start'}
              </Button>
            ) : undefined
          }
        />
      ))}
    </List>
  )
}

// The first control a catch-up card or the hero offers (its Answer it now,
// its Start: the last link or button in the hero), for focus after Let it go.
function firstAction(el, last = false) {
  if (!el) return null
  const all = [...el.querySelectorAll('a[href], button:not([disabled])')]
  return (last ? all[all.length - 1] : all[0]) || null
}

// Focus is nowhere useful: on the page's body, or still on the toast that is
// going (its Undo was pressed).
function focusWasLost() {
  const a = document.activeElement
  return !a || a === document.body || !!a.closest?.('[data-toast-region]')
}

export default function HomeCheckins({ checkins, layout, startKey, onLetGo }) {
  const { hero, upcoming, others, catchUps, allPaused } = checkins
  const lead = hero || (upcoming && upcoming.today && upcoming.startable ? upcoming : null)
  const desktop = layout === 'desktop'

  // After Let it go the card (and the button that had focus) is gone: move
  // focus to the next leftover's Answer it now, else the hero's Start, else
  // the screen, so a keyboard or reader never lands on the page's body.
  // After the toast's Undo the toast goes (with the Undo that had focus) and
  // the card comes back: focus its Answer it now.
  const refocus = useRef(null) // 'next' | { key } (Undo) | null
  useLayoutEffect(() => {
    const want = refocus.current
    if (!want) return
    const main = document.getElementById('main')
    if (want === 'next') {
      refocus.current = null
      if (!main) return
      const next = firstAction(main.querySelector(`.${s.catchUp}`))
      const start = firstAction(main.querySelector(`.${s.hero}`), true)
      ;(next || start || main).focus()
      return
    }
    // Undo: wait for the card to be back (the store's write re-renders here).
    const i = catchUps.findIndex((c) => c.key === want.key)
    if (i < 0) return
    refocus.current = null
    if (!main || !focusWasLost()) return
    const card = main.querySelectorAll(`.${s.catchUp}`)[i]
    ;(firstAction(card) || main).focus()
  })

  const letGo = (cu) => {
    const undo = onLetGo?.(cu)
    refocus.current = 'next'
    const action =
      typeof undo === 'function'
        ? {
            label: 'Undo',
            onAction: () => {
              refocus.current = { key: cu.key }
              undo()
            },
          }
        : null
    pushToast(letGoWords(cu), 'info', 6000, action)
  }

  return (
    <>
      {catchUps.map((cu) => (
        <CheckinCatchUp
          key={cu.key}
          className={s.catchUp}
          color={cu.color}
          title={cu.title}
          text={cu.text}
          onAnswer={() => startCheckin(cu)}
          onLetGo={() => letGo(cu)}
        />
      ))}
      {lead && <Hero d={lead} layout={layout} startKey={startKey} />}
      {!lead && upcoming && (
        <ListRow
          as="div"
          variant="card"
          className={s.quietCard}
          title={upcoming.name}
          subtitle={`${upcoming.headline} · ${upcoming.toGo === 1 ? '1 tracker' : `${upcoming.toGo} trackers`}`}
          href={checkinSetupPath(upcoming.id)}
          linkAs={Link}
        />
      )}
      {!lead && !upcoming && allPaused && (
        <ListRow
          as="div"
          variant="card"
          className={s.quietCard}
          title="Check-ins are paused"
          subtitle="Resume them in your check-ins"
          href={CHECKINS_PATH}
          linkAs={FromHomeLink}
        />
      )}
      {others.length > 0 &&
        (desktop ? (
          // On the desktop canvas the rows sit on a surface, as every other
          // block does (DD1); on a phone they sit on the page itself.
          <Card pad="list" className={s.others}>
            <OtherRows others={others} />
          </Card>
        ) : (
          <div className={s.others}>
            <OtherRows others={others} />
          </div>
        ))}
    </>
  )
}
