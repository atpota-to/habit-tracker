// One check-in's setup (/check-ins/:id; `new` makes one; plan P3.9, not
// drawn: D0b's "when", D10's checkbox rows and privacy wording, D16's rows).
// Name · who can see it (D-50: Public or A private space, asked before the
// trackers because it decides which can be picked; only where check-ins can
// be kept in your private space) · the trackers it asks about, their order
// (move up and down, said aloud) and each one's question · when it asks (the
// four kinds of D-11, with its times or window) · reminders (this device, by web push:
// Reminders.jsx, hooks/useReminders.js) · pause and delete. One Save writes the shape to the
// setup record, the times to this device and your private space, never a
// public record (D-1, D-50), and each question edited here to its tracker (hooks/useCheckinSetup.js). Leaving with
// something unsaved asks first (Back, a tab, the N shortcut).
import { useCallback, useEffect, useId, useLayoutEffect, useMemo, useRef, useState } from 'react'
import { Link, useBlocker, useParams } from 'react-router-dom'
import {
  Button,
  Checkbox,
  CheckboxList,
  ChipToggle,
  ChoiceCard,
  ChoiceGroup,
  Empty,
  Field,
  FieldLabel,
  FieldMessages,
  IconButton,
  Icons,
  Loading,
  PrivacyNote,
  ResponsiveSheet,
  RowIcon,
  ScrollFoot,
  Section,
  Segmented,
  SkeletonText,
  Stepper,
  SubColumn,
} from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { CHECKINS_PATH, useBack, useGoBack } from '../../app/nav.js'
import { useCheckinSetup } from '../../hooks/useCheckinSetup.js'
import { usePersonalKeeps } from '../../hooks/usePersonalKeeps.js'
import { useLoadRetry } from '../../hooks/useLoadRetry.js'
import { useCheckinReminder } from '../../hooks/useReminders.js'
import RemindersSection from './Reminders.jsx'
import { PROMPT_MAX } from '../../state/trackerStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useOnline } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { questionFor } from '../../utils/checkinFlow.js'
import { clockTime } from '../../utils/timeOfDay.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import {
  ERROR_ORDER,
  MAX_CHECKINS,
  PRIVACY_LINE,
  MAX_TIMES,
  NAME_MAX,
  SETUP_KINDS,
  WEEKDAYS,
  addTimeSlot,
  checkinName,
  joinWords,
  moveIn,
  movedWords,
  orderRows,
  removeTimeSlot,
  timesNote,
  toggleIn,
  trackerChoices,
  windowCrossesMidnight,
} from '../../utils/checkinSetup.js'
import s from './Checkins.module.css'

const PERIODS = [
  { value: 'day', label: 'Day' },
  { value: 'week', label: 'Week' },
]
const ids = (...xs) => xs.filter(Boolean).join(' ') || undefined

// The question a card asks when the tracker has none of its own.
const defaultQuestion = (t) => questionFor({ ...t, value: { ...(t?.value || {}), prompt: '' } })

// An error line a failed save scrolls to (the group's own messages).
function ErrorLine({ error, errorId }) {
  if (!error) return null
  return (
    <div data-error="">
      <FieldMessages error={error} errorId={errorId} />
    </div>
  )
}

/* ==========================================================================
   Who can see it
   ========================================================================== */

function WhoSection({ st }) {
  const noteId = useId()
  return (
    <Section title="Who can see it" className={s.panel}>
      <div className={s.tight}>
        <ChoiceGroup
          legend="Who can see it"
          hideLegend
          value={st.draft.private ? 'space' : 'public'}
          onChange={(v) => st.update({ private: v === 'space' })}
          aria-describedby={st.moveNote ? noteId : undefined}
        >
          <ChoiceCard value="public" title="Public" description={PRIVACY_LINE} />
          <ChoiceCard value="space" title="A private space" description={`Only you. ${SPACE_COPY.notEncrypted}`} />
        </ChoiceGroup>
        {st.moveNote && (
          <p id={noteId} className={s.note}>
            {st.moveNote}
          </p>
        )}
      </div>
    </Section>
  )
}

/* ==========================================================================
   Trackers: which, in what order, and what each is asked
   ========================================================================== */

function TrackersSection({ st, errorRef }) {
  const d = st.draft
  const baseId = useId()
  const errorId = useId()
  const error = st.errors.trackers
  const [said, setSaid] = useState('')
  const focusAfter = useRef(null)
  const moveRefs = useRef(new Map())

  const choices = useMemo(() => trackerChoices(st.trackers, d.trackers, d.private), [st.trackers, d.trackers, d.private])
  const rows = useMemo(() => orderRows(d.trackers, st.byUri, d.private), [d.trackers, st.byUri, d.private])
  const shown = useMemo(() => new Set(rows.map((r) => r.uri)), [rows])
  // The other check-ins each tracker is in ("Also in Morning").
  const alsoIn = useMemo(() => {
    const m = new Map()
    for (const c of st.list) {
      if (c.id === st.checkin?.id) continue
      for (const u of c.trackers || []) m.set(u, [...(m.get(u) || []), checkinName(c)])
    }
    return m
  }, [st.list, st.checkin])

  // A move keeps focus on the button that made it, and keeps its row in
  // view (the page's scroll-padding keeps it clear of the Save bar).
  useLayoutEffect(() => {
    const f = focusAfter.current
    if (!f) return
    focusAfter.current = null
    const el = moveRefs.current.get(`${f.uri}|${f.dir}`)
    if (!el) return
    if (document.activeElement !== el) el.focus({ preventScroll: true })
    el.closest('li')?.scrollIntoView({ block: 'nearest' })
  })

  const toggle = (uri, on) => st.update((cur) => ({ trackers: toggleIn(cur.trackers, uri, on, st.byUri, cur.private) }))
  const move = (row, dir) => {
    const res = moveIn(d.trackers, row.uri, dir, (u) => shown.has(u))
    if (!res) return
    focusAfter.current = { uri: row.uri, dir }
    st.update({ trackers: res.list })
    setSaid(movedWords(row.name, dir, res.index, res.total))
  }

  const describe = (c) => {
    if (c.why) return c.why
    const others = alsoIn.get(c.uri)
    if (!others?.length) return undefined
    return others.length === 1 ? `Also in the ${others[0]} check-in` : `Also in the ${joinWords(others)} check-ins`
  }

  return (
    <Section title="Trackers" className={s.panel}>
      <div ref={errorRef.trackers} className={s.tight}>
        <ErrorLine error={error} errorId={errorId} />
        <CheckboxList legend="Ask about">
          {choices.map((c, i) => {
            const id = `${baseId}-${i}`
            const description = describe(c)
            return (
              <Checkbox
                key={c.uri}
                id={id}
                row
                label={c.name}
                description={description}
                checked={c.included}
                disabled={!!c.blocked}
                aria-invalid={error ? true : undefined}
                aria-describedby={ids(description && `${id}-d`, error && errorId)}
                onChange={(e) => toggle(c.uri, e.target.checked)}
              />
            )
          })}
        </CheckboxList>
        {!choices.length && <p className={s.note}>You have no trackers yet. Make one from Trackers, then add it here.</p>}
      </div>
      {rows.length > 0 && (
        <>
          <h3 className={s.sub}>In this order</h3>
          <p className={s.note}>A tracker asks the same question in every check-in it is in.</p>
          <ol className={s.order} aria-label="Ask order">
            {rows.map((r, i) => {
              const first = i === 0
              const last = i === rows.length - 1
              return (
                <li key={r.uri} className={s.orderRow}>
                  <div className={s.orderHead}>
                    <span className={s.pos} aria-hidden="true">
                      {i + 1}
                    </span>
                    <RowIcon size={32} color={r.color} icon={<TrackerGlyph tracker={r.tracker} size={18} />} />
                    <span className={s.orderText}>
                      <span className={s.orderName}>{r.name}</span>
                      {!r.asked && <span className={s.orderWhy}>{r.why}</span>}
                    </span>
                    <span className={s.moves}>
                      <IconButton
                        ref={(el) => (el ? moveRefs.current.set(`${r.uri}|-1`, el) : moveRefs.current.delete(`${r.uri}|-1`))}
                        className={s.move}
                        label={`Move ${r.name} up`}
                        icon={<Icons.chevronDown size={20} className={s.up} />}
                        aria-disabled={first || undefined}
                        onClick={() => !first && move(r, -1)}
                      />
                      <IconButton
                        ref={(el) => (el ? moveRefs.current.set(`${r.uri}|1`, el) : moveRefs.current.delete(`${r.uri}|1`))}
                        className={s.move}
                        label={`Move ${r.name} down`}
                        icon={<Icons.chevronDown size={20} />}
                        aria-disabled={last || undefined}
                        onClick={() => !last && move(r, 1)}
                      />
                    </span>
                  </div>
                  {r.asked && (
                    <Field
                      className={s.question}
                      label={
                        <>
                          Question<span className="sr"> for {r.name}</span>
                        </>
                      }
                      value={d.prompts[r.uri] ?? String(r.tracker.value?.prompt || '')}
                      placeholder={defaultQuestion(r.tracker)}
                      maxLength={PROMPT_MAX}
                      autoComplete="off"
                      onChange={(e) => {
                        const v = e.target.value
                        st.update((cur) => ({ prompts: { ...cur.prompts, [r.uri]: v } }))
                      }}
                    />
                  )}
                </li>
              )
            })}
          </ol>
        </>
      )}
      <p className="sr" role="status" aria-live="polite">
        {said}
      </p>
    </Section>
  )
}

/* ==========================================================================
   When it asks
   ========================================================================== */

function Days({ st, errorRef }) {
  const labelId = useId()
  const errorId = useId()
  const error = st.errors.days
  const on = new Set(st.draft.days)
  const toggle = (day, pressed) =>
    st.update((cur) => ({ days: WEEKDAYS.map((w) => w.value).filter((v) => (v === day ? pressed : cur.days.includes(v))) }))
  return (
    <div className={s.group} ref={errorRef.days}>
      <FieldLabel id={labelId}>Days</FieldLabel>
      <div role="group" aria-labelledby={labelId} className={s.days}>
        {WEEKDAYS.map((w) => (
          <ChipToggle key={w.value} className={s.day} pressed={on.has(w.value)} aria-describedby={error ? errorId : undefined} onChange={(p) => toggle(w.value, p)}>
            <span aria-hidden="true">{w.short}</span>
            <span className="sr">{w.long}</span>
          </ChipToggle>
        ))}
      </div>
      <ErrorLine error={error} errorId={errorId} />
    </div>
  )
}

function TimesFields({ st, errorRef }) {
  const d = st.draft
  const labelId = useId()
  const errorId = useId()
  const hintId = useId()
  const error = st.errors.times
  const hint = error ? '' : timesNote(d)
  const synced = usePersonalKeeps('privateSettings')
  const fieldRefs = useRef([])
  const focusIndex = useRef(null)
  useEffect(() => {
    if (focusIndex.current == null) return
    fieldRefs.current[focusIndex.current]?.focus()
    focusIndex.current = null
  })
  const setTime = (i, v) => st.update((cur) => ({ times: cur.times.map((t, j) => (j === i ? v : t)) }))
  const add = () => {
    if (d.times.length >= MAX_TIMES) return
    focusIndex.current = d.times.length
    st.update((cur) => addTimeSlot(cur))
  }
  const remove = (i) => {
    focusIndex.current = Math.max(0, i - 1)
    st.update((cur) => removeTimeSlot(cur, i))
  }
  return (
    <div className={s.kind}>
      <div className={s.group} role="group" aria-labelledby={labelId} ref={errorRef.times}>
        <FieldLabel id={labelId}>{synced ? 'Times' : 'Times on this device'}</FieldLabel>
        <div className={s.times}>
          {d.times.map((t, i) => (
            <div key={i} className={s.timeRow}>
              <Field
                ref={(el) => (fieldRefs.current[i] = el)}
                className={s.timeField}
                type="time"
                label={`Time ${i + 1}`}
                hideLabel
                value={t}
                aria-invalid={error ? true : undefined}
                aria-describedby={ids(error && errorId, hint && hintId)}
                onChange={(e) => setTime(i, e.target.value)}
              />
              {d.times.length > 1 && <IconButton variant="bare" label={`Remove ${clockTime(t) || `time ${i + 1}`}`} icon={<Icons.close size={18} />} onClick={() => remove(i)} />}
            </div>
          ))}
        </div>
        {hint && <FieldMessages hint={hint} hintId={hintId} />}
        <ErrorLine error={error} errorId={errorId} />
        <div className={s.alignStart}>
          <Button variant="secondary" size="sm" icon={<Icons.plus size={18} />} onClick={add} disabled={d.times.length >= MAX_TIMES}>
            Add a time
          </Button>
        </div>
      </div>
      <Days st={st} errorRef={errorRef} />
    </div>
  )
}

function RandomFields({ st, errorRef }) {
  const d = st.draft
  const countId = useId()
  const errorId = useId()
  const error = st.errors.window
  const setWindow = (k, v) => st.update((cur) => ({ window: { ...cur.window, [k]: v } }))
  return (
    <div className={s.kind}>
      <div className={s.group}>
        <FieldLabel id={countId}>Times a day</FieldLabel>
        <div className={s.alignStart}>
          <Stepper
            label="Times a day"
            value={d.draws}
            min={1}
            max={24}
            onChange={(n) => st.update({ draws: n })}
            lessLabel="One time fewer a day"
            moreLabel="One more time a day"
          />
        </div>
      </div>
      <div className={s.group} role="group" aria-label="Window" ref={errorRef.window}>
        <div className={s.pair}>
          <Field
            className={s.pairItem}
            type="time"
            label="Between"
            value={d.window.from}
            aria-invalid={error ? true : undefined}
            aria-describedby={error ? errorId : undefined}
            onChange={(e) => setWindow('from', e.target.value)}
          />
          <Field
            className={s.pairItem}
            type="time"
            label="And"
            value={d.window.to}
            aria-invalid={error ? true : undefined}
            aria-describedby={error ? errorId : undefined}
            onChange={(e) => setWindow('to', e.target.value)}
          />
        </div>
        {!error && windowCrossesMidnight(d.window) && <FieldMessages hint="This window runs past midnight." />}
        <ErrorLine error={error} errorId={errorId} />
      </div>
      <Days st={st} errorRef={errorRef} />
    </div>
  )
}

function CountFields({ st }) {
  const d = st.draft
  const perId = useId()
  const per = d.period === 'week' ? 'week' : 'day'
  return (
    <div className={s.kind}>
      <div className={s.pair}>
        <div className={`${s.group} ${s.fixed}`}>
          <FieldLabel as="span">How many times</FieldLabel>
          <Stepper
            label="How many times"
            value={d.perPeriod}
            min={1}
            max={24}
            onChange={(n) => st.update({ perPeriod: n })}
            lessLabel={`One time fewer a ${per}`}
            moreLabel={`One more time a ${per}`}
          />
        </div>
        <div className={`${s.group} ${s.grow}`}>
          <FieldLabel id={perId}>Per</FieldLabel>
          <Segmented kind="radio" labelledBy={perId} surface="sunken" items={PERIODS} value={d.period} onChange={(period) => st.update({ period })} />
        </div>
      </div>
    </div>
  )
}

function WhenSection({ st, errorRef }) {
  const d = st.draft
  const fields = { times: TimesFields, random: RandomFields, count: CountFields }
  return (
    <Section title="When it asks" className={s.panel}>
      <div className={s.tight}>
        <ChoiceGroup legend="When it asks" hideLegend value={d.kind} onChange={(kind) => st.update({ kind })}>
          {SETUP_KINDS.map((k) => {
            const Body = fields[k.value]
            return (
              <ChoiceCard key={k.value} value={k.value} title={k.title} description={k.description}>
                {d.kind === k.value && Body ? <Body st={st} errorRef={errorRef} /> : null}
              </ChoiceCard>
            )
          })}
        </ChoiceGroup>
        {!st.offerPrivate && <PrivacyNote kind="public">{PRIVACY_LINE}</PrivacyNote>}
      </div>
    </Section>
  )
}

/* ==========================================================================
   The page
   ========================================================================== */

function DeleteCheckin({ st, name, allowLeave, reminder }) {
  const goBack = useGoBack(CHECKINS_PATH)
  const [open, setOpen] = useState(false)
  const remove = () => {
    setOpen(false)
    // Leave first, so the page never shows the check-in as missing.
    allowLeave()
    goBack()
    reminder.forget()
    st.remove().then(() => pushToast(`Deleted the ${name} check-in.`))
  }
  return (
    <>
      <div className={s.actions}>
        <Button variant="secondary" size="sm" onClick={() => setOpen(true)}>
          Delete this check-in
        </Button>
      </div>
      <ResponsiveSheet
        open={open}
        onClose={() => setOpen(false)}
        title={`Delete the ${name} check-in?`}
        description="Its past check-ins stay in your history, and your trackers keep everything they logged. Its times are forgotten."
        footer={
          <>
            <Button variant="secondary" onClick={() => setOpen(false)}>
              Keep it
            </Button>
            <Button full data-final="" onClick={remove}>
              Delete
            </Button>
          </>
        }
      />
    </>
  )
}

function SetupForm({ st, titleId }) {
  const d = st.draft
  const goBack = useGoBack(CHECKINS_PATH)
  const nameRef = useRef(null)
  const errorRef = {
    trackers: useRef(null),
    times: useRef(null),
    days: useRef(null),
    window: useRef(null),
  }
  const name = checkinName(st.checkin)
  const reminder = useCheckinReminder({ checkin: st.checkin, device: st.device, draft: d, isNew: st.isNew, saving: st.saving })

  // Leaving with something unsaved asks first. Our own moves (Cancel, a
  // save, a delete) skip it.
  const bypass = useRef(false)
  const guard = st.dirty
  const blocker = useBlocker(
    useCallback(({ currentLocation, nextLocation }) => guard && !bypass.current && currentLocation.pathname !== nextLocation.pathname, [guard]),
  )
  useEffect(() => {
    if (!guard) return undefined
    const onUnload = (e) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [guard])
  const allowLeave = () => {
    bypass.current = true
  }

  // Move to the first thing that stops it saving, with its words in view
  // (centred, so neither the Save bar nor the tab bar hides them).
  const focusFirstError = (errors) => {
    const first = ERROR_ORDER.find((k) => errors?.[k])
    if (first === 'name') {
      nameRef.current?.focus()
      return
    }
    const group = first && errorRef[first]?.current
    if (!group) return
    ;(group.querySelector('[data-error]') || group).scrollIntoView({ block: 'center' })
    group.querySelector('input:not([disabled]), button:not([aria-disabled="true"]):not([disabled])')?.focus({ preventScroll: true })
  }

  const saved = (res) => pushToast(res.created ? `Created the ${res.name} check-in.` : `Saved the ${res.name} check-in.`)

  const submit = async (e) => {
    e.preventDefault()
    const sent = st.draft
    const res = await st.save()
    if (res.ok) {
      reminder.afterSave(res, sent)
      saved(res)
      allowLeave()
      goBack()
      return
    }
    focusFirstError(res.errors)
  }

  // Discard: put focus somewhere stable before the bar holding it goes.
  const discard = () => {
    const h = titleId && document.getElementById(titleId)
    if (h) {
      h.setAttribute('tabindex', '-1')
      h.focus()
    }
    st.reset()
    reminder.discard()
  }
  const cancel = () => {
    allowLeave()
    goBack()
  }

  const blocked = blocker.state === 'blocked'
  const stay = () => blocked && blocker.reset()
  const saveAndLeave = async () => {
    const sent = st.draft
    const res = await st.save()
    if (res.ok) {
      reminder.afterSave(res, sent)
      saved(res)
      allowLeave()
      if (blocker.state === 'blocked') blocker.proceed()
      return
    }
    stay()
    // After the dialog has closed and given focus back.
    requestAnimationFrame(() => requestAnimationFrame(() => focusFirstError(res.errors)))
  }

  return (
    <form className={s.form} onSubmit={submit} noValidate aria-label={st.isNew ? 'New check-in' : `Settings for the ${name} check-in`}>
      <div className={s.panel}>
        <Field
          ref={nameRef}
          label="Name"
          value={d.name}
          placeholder={st.nameHint || undefined}
          maxLength={NAME_MAX}
          autoComplete="off"
          error={st.errors.name}
          onChange={(e) => st.update({ name: e.target.value })}
        />
      </div>
      {st.offerPrivate && <WhoSection st={st} />}
      <TrackersSection st={st} errorRef={errorRef} />
      <WhenSection st={st} errorRef={errorRef} />
      <RemindersSection reminder={reminder} />
      {!st.isNew && (
        <Section title="Pause or delete" className={s.panel}>
          <div className={s.tight}>
            <Checkbox
              className={s.inset}
              label="Pause this check-in"
              description="It won’t ask, and paused days don’t count against its streak."
              checked={!!d.paused}
              onChange={(e) => st.update({ paused: e.target.checked })}
            />
            <DeleteCheckin st={st} name={name} allowLeave={allowLeave} reminder={reminder} />
          </div>
        </Section>
      )}
      {(st.isNew || st.dirty) && (
        <ScrollFoot className={s.save}>
          {st.formError && (
            <p className={s.saveError} role="alert">
              <Icons.alert size={16} />
              <span>{st.formError}</span>
            </p>
          )}
          <div className={s.saveRow}>
            <Button variant="secondary" onClick={st.isNew ? cancel : discard} disabled={st.saving}>
              {st.isNew ? 'Cancel' : 'Discard'}
            </Button>
            <Button type="submit" full busy={st.saving} busyLabel="Saving">
              {st.isNew ? 'Create check-in' : 'Save changes'}
            </Button>
          </div>
        </ScrollFoot>
      )}
      <ResponsiveSheet
        open={blocked}
        onClose={() => !st.saving && stay()}
        closeLabel="Keep editing"
        title={st.isNew ? 'Create this check-in?' : 'Save your changes?'}
        description={st.isNew ? 'It isn’t made yet. Leaving now throws it away.' : `Your changes to the ${name} check-in aren’t saved yet.`}
        footer={
          <>
            <Button
              variant="secondary"
              data-final=""
              disabled={st.saving}
              onClick={() => {
                allowLeave()
                if (blocker.state === 'blocked') blocker.proceed()
              }}
            >
              Discard
            </Button>
            <Button full busy={st.saving} busyLabel="Saving" onClick={saveAndLeave}>
              {st.isNew ? 'Create' : 'Save'}
            </Button>
          </>
        }
      />
    </form>
  )
}

export default function CheckinSetup() {
  const { id } = useParams()
  const st = useCheckinSetup(id)
  // The record not read: said by its card (the app's toast stands aside
  // while it is up), whose Try again stays, busy, while it loads again.
  const again = useLoadRetry('setup', st.status === 'unloaded')
  const online = useOnline()
  const back = useBack(CHECKINS_PATH, 'Check-ins')
  const titleId = useId()
  const title = st.isNew ? 'New check-in' : st.checkin ? `${checkinName(st.checkin)} check-in` : 'Check-in'
  const toList = (
    <Button variant="secondary" size="sm" href={CHECKINS_PATH} linkAs={Link}>
      Your check-ins
    </Button>
  )

  let body
  if (st.status === 'loading') {
    body = (
      <Loading label="Loading the check-in">
        <SkeletonText lines={6} />
      </Loading>
    )
  } else if (st.status === 'unloaded') {
    body = (
      <Empty
        key={again.attempt}
        title="Your check-ins haven’t loaded yet"
        icon={<Icons.alert size={22} />}
        live
        action={
          online === false ? undefined : (
            <Button ref={again.ref} variant="secondary" size="sm" onClick={again.retry} busy={again.busy} busyLabel="Loading">
              Try again
            </Button>
          )
        }
      >
        {online === false ? 'You’re offline, so this device can’t read them yet.' : 'This device couldn’t read them just now.'}
      </Empty>
    )
  } else if (st.status === 'missing') {
    body = (
      <Empty title="This check-in isn’t here" icon={<Icons.alert size={22} />} action={toList}>
        It may have been deleted, on this device or another.
      </Empty>
    )
  } else if (st.status === 'full') {
    body = (
      <Empty title={`You have ${MAX_CHECKINS} check-ins`} icon={<Icons.alert size={22} />} action={toList}>
        That’s the most there can be. Delete one to make another.
      </Empty>
    )
  } else {
    body = <SetupForm st={st} titleId={titleId} />
  }

  return (
    <Screen name="checkin-setup" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title={title} back={back} titleId={titleId} />
        <ScreenBody>{body}</ScreenBody>
      </SubColumn>
    </Screen>
  )
}
