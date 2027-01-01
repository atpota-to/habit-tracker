// New tracker (P4.4; D7 to D10, DD4): a flow in FocusLayout at /trackers/new.
//
// Four steps, each its own address so the step list can link back to one:
// /trackers/new (What kind), /details, /goal, /who (When and who). Steps
// replace one another in history, so Cancel (or Esc, or the browser's Back)
// leaves the flow in one move. /trackers/new/all is "Set everything on one
// page" (D-15), reachable from step 1 and from the step list. The draft lives
// in this screen only, so a link (or a reload) to a later step with nothing
// chosen yet starts at the first step still to do; once a kind is chosen,
// leaving the flow (Cancel, Back, a reload) asks first.
//
// Phone: the FocusBar's progress ("2 of 4"), the step, and the flow foot
// (Back and the primary). Desktop: Cancel · New tracker · 2 of 4 on top,
// then the steps, the form and the live preview (DD4).
import { useCallback, useEffect, useId, useRef, useState } from 'react'
import { Link, Navigate, useBlocker, useLocation, useNavigate, useParams } from 'react-router-dom'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { LIST_PATH, NEW_TRACKER_PATH, TRACKERS_PATH, isPushed, trackerPath } from '../../app/nav.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useCreateTracker } from '../../hooks/useCreateTracker.js'
import { useTrackerSettingsReveal } from '../../hooks/useTrackerSettingsReveal.js'
import { pushToast } from '../../state/toastStore.js'
import { useRoom } from '../../state/trackerStore.js'
import { Button, ResponsiveSheet, ScrollFoot, StepList } from '../../ui'
import { LIBRARY_IDS } from '../../utils/library.js'
import { EMOJI_BLOCKER, ONE_PAGE, STEPS, autoPreviewTile, heartToPick, kindById, kindOf, madeWords, pathForStep, pickKind, reachableStep, stepBlocker, stepForPath, stepValue } from '../../utils/trackerForm.js'
import { connectionBlocker } from '../../utils/connectionForm.js'
import { PICK_WHO } from '../../utils/healthData.js'
import { roomNote, trackersFullWords } from '../../utils/limits.js'
import LimitNote from '../shared/LimitNote.jsx'
import { DetailsStep, GoalStep, KindStep, WhoStep } from './Steps.jsx'
import OnePage from './OnePage.jsx'
import Preview from './Preview.jsx'
import { madeState } from '../shared/MissingRecord.jsx'
import s from './Create.module.css'

const TITLES = {
  kind: 'What do you want to track?',
  details: 'The details',
  goal: 'Want a goal?',
  who: 'When, and who sees it',
  [ONE_PAGE]: 'Everything on one page',
  full: 'There’s no room for another',
}

const NEXT_WORDS = { kind: 'Next', details: 'Next: goal', goal: 'Next: when and who' }

export default function NewTracker() {
  const params = useParams()
  const navigate = useNavigate()
  const location = useLocation()
  const isMobile = useIsMobile()
  // ?kind=<id>: that kind, already chosen. ?kind=auto is From another app (a
  // tracker's settings point here to count records), books or films Books or
  // Films (D-31), and any of the ten kinds is the one Search and commands'
  // "New tracker: A count" opens (D-49, nav.js#newTrackerKindPath). A kind
  // that names nothing starts the flow as it always does.
  const [initial] = useState(() => {
    const kind = new URLSearchParams(location.search).get('kind')
    return kind === 'auto' || LIBRARY_IDS.includes(kind) || kindById(kind) ? pickKind(null, kind) : undefined
  })
  const c = useCreateTracker(initial)
  const room = useRoom()
  // ?in=personal (Settings → Private spaces, "Just you"): who can see it
  // starts on your own private space, still changeable on the who step.
  const [startIn] = useState(() => new URLSearchParams(location.search).get('in'))
  const { setVisibility, setSpaceUri } = c
  useEffect(() => {
    if (startIn !== 'personal') return
    setVisibility('space')
    setSpaceUri('')
  }, [startIn, setVisibility, setSpaceUri])
  const reveal = useTrackerSettingsReveal()
  const titleId = useId()
  const previewId = useId()
  const nameRef = useRef(null)
  const formRef = useRef(null)
  // Did the app bring us here (so leaving goes back), or was this a cold link?
  const cameFromApp = useRef(isPushed(location))

  const step = stepForPath(params['*'] || '')
  const index = STEPS.findIndex((x) => x.id === step)

  // Once there is something to lose, leaving the flow asks first; moving
  // between its own steps never does, and neither does making the tracker.
  const done = useRef(false)
  const hasDraft = !!c.draft.substrate
  const leaveGuard = useBlocker(
    useCallback(
      ({ nextLocation }) => {
        const to = String(nextLocation.pathname).replace(/\/+$/, '')
        return hasDraft && !done.current && to !== NEW_TRACKER_PATH && !to.startsWith(`${NEW_TRACKER_PATH}/`)
      },
      [hasDraft],
    ),
  )
  useEffect(() => {
    if (!hasDraft) return undefined
    const onUnload = (e) => {
      e.preventDefault()
      e.returnValue = ''
    }
    window.addEventListener('beforeunload', onUnload)
    return () => window.removeEventListener('beforeunload', onUnload)
  }, [hasDraft])
  // Why Next did nothing, shown once it has been pressed (not before).
  const [tried, setTried] = useState(false)
  // From another app: its connection preview's figures, for "How it will look".
  const [autoFacts, setAutoFacts] = useState(null)
  useEffect(() => setTried(false), [step])

  const exit = useCallback(() => {
    if (cameFromApp.current) navigate(-1)
    else navigate(TRACKERS_PATH, { replace: true })
  }, [navigate])
  const go = useCallback((id) => {
    const p = pathForStep(id)
    // Each step is a page (spec §8): the control that moved on (Next, Back,
    // the one-page switch) stays on screen, so it lets go of focus and the
    // route's focus lands on <main>, named by the new step's h1.
    const active = document.activeElement
    if (active && active !== document.body && document.getElementById('main')?.contains(active)) active.blur()
    navigate(p ? `${NEW_TRACKER_PATH}/${p}` : NEW_TRACKER_PATH, { replace: true })
  }, [navigate])

  const create = useCallback(async () => {
    const made = await c.create()
    if (!made) return
    const t = made.tracker
    const toast = pushToast(madeWords(t, made))
    done.current = true
    // If the server refuses it, its page says it wasn't saved, and this toast goes (madeState).
    navigate(trackerPath(t.uri), { replace: true, state: madeState(toast) })
  }, [c, navigate])

  if (step === null) return <Navigate to={NEW_TRACKER_PATH} replace />
  if (step !== ONE_PAGE) {
    const reach = reachableStep(step, c.draft, { privacy: c.form.privacy })
    if (reach !== step) {
      const p = pathForStep(reach)
      return <Navigate to={p ? `${NEW_TRACKER_PATH}/${p}` : NEW_TRACKER_PATH} replace />
    }
  }

  // No room for another (D-43), said before anything is chosen. A draft
  // already under way stays; making it says so instead.
  if (room.trackers === 0 && !hasDraft)
    return (
      <FocusScreen name="create" labelledBy={titleId} title="New tracker" exit={{ label: 'Cancel', ariaLabel: 'Cancel the new tracker', onClick: exit }} bodyClassName={s.body}>
        <div className={s.full}>
          <h1 id={titleId} className={s.title}>
            {TITLES.full}
          </h1>
          <LimitNote
            size="md"
            className={s.fullNote}
            action={
              <Button variant="outline" href={LIST_PATH} linkAs={Link} replace>
                See your trackers
              </Button>
            }
          >
            {trackersFullWords(room)}
          </LimitNote>
        </div>
      </FocusScreen>
    )

  const onePage = step === ONE_PAGE
  const last = step === 'who' || onePage
  const blocker = onePage ? (!c.draft.substrate ? 'Pick what it tracks to continue' : c.blocker) : last ? c.blocker : stepBlocker(step, c.draft, { privacy: c.form.privacy })
  const whyId = `${titleId}-why`
  // While Next or Create is held for want of a kind, the message describes the kinds;
  // for want of a workout's sport (D-28), the sports.
  const kindProps = { 'data-kind-grid': '', 'aria-describedby': tried && blocker && !c.draft.substrate ? whyId : undefined }
  const noSport = kindOf(c.draft) === 'workout' && !String(c.draft.config?.sport || '').trim()
  const sportProps = { 'aria-describedby': tried && blocker && noSport ? whyId : undefined }
  // And while it waits for who can see it (D-35), that choice.
  const whoProps = { 'data-who-can-see': '', 'aria-describedby': tried && blocker === PICK_WHO ? whyId : undefined }
  const name = (c.draft.name || '').trim()
  // A named tracker with no emoji yet (D-37): the button says what is next,
  // and a press opens the picker rather than only saying why not.
  const needsEmoji = blocker === EMOJI_BLOCKER
  const primaryWords = needsEmoji ? 'Pick an emoji' : last ? (name ? `Create ${name}` : 'Create it') : NEXT_WORDS[step]

  // A group that still has to be answered: its first radio, the whole of it in view.
  const focusFirst = (group) =>
    requestAnimationFrame(() => {
      const el = formRef.current?.querySelector(`${group} input[type="radio"]`)
      el?.focus()
      el?.closest('fieldset')?.scrollIntoView({ block: 'nearest' })
    })
  const onSubmit = (e) => {
    e.preventDefault()
    if (blocker) {
      setTried(true)
      if (!c.draft.substrate) {
        // Nothing chosen yet: focus goes to the first kind.
        focusFirst('[data-kind-grid]')
      } else if (noSport && (step === 'kind' || onePage)) {
        // A workout with no sport yet: focus goes to the first sport.
        focusFirst('[data-sport-grid]')
      } else if (step === 'details' || onePage) {
        // From another app asks where it counts from first (createBlocker):
        // focus goes to that group, or to the field it shows an error on.
        if (kindOf(c.draft) === 'auto' && connectionBlocker(c.draft.connection || {})) {
          const missing = !String(c.draft.connection?.collection || '').trim()
          requestAnimationFrame(() => {
            const root = formRef.current?.querySelector('[data-connection-form]')
            const el = missing ? root?.querySelector('input[type="radio"]') : root?.querySelector('[aria-invalid="true"]')
            el?.focus()
          })
        } else if (!name) nameRef.current?.focus()
        else if (needsEmoji) formRef.current?.querySelector('[data-emoji-button]')?.click()
        // Who can see a workout's heart rate (its column's card).
        else if (heartToPick(c.draft, c.form.privacy)) focusFirst('[data-undecided]')
      }
      if (blocker === PICK_WHO) focusFirst('[data-who-can-see]')
      return
    }
    if (last) create()
    else {
      // A yes or no starts on its habit goal (polarity seeds it, D-21's sibling).
      if (STEPS[index + 1].id === 'goal') c.seedGoal()
      go(STEPS[index + 1].id)
    }
  }

  const steps = STEPS.map((st, i) => {
    const state = onePage ? 'todo' : i < index ? 'done' : i === index ? 'current' : 'todo'
    return {
      id: st.id,
      title: st.title,
      state,
      value: state === 'done' ? stepValue(st.id, c.draft, { visibility: c.visibility, space: c.inSpace ? 'space' : null }) || st.hint : state === 'todo' ? st.hint : undefined,
      onSelect: state === 'done' ? () => go(st.id) : undefined,
    }
  })

  const progress = !onePage && isMobile
    ? {
        total: STEPS.length,
        current: index + 1,
        states: STEPS.map((_, i) => (i < index ? 'done' : 'todo')),
        ariaLabel: 'New tracker progress',
        valueText: `Step ${index + 1} of ${STEPS.length}`,
      }
    : undefined

  const back = onePage ? null : index > 0 ? () => go(STEPS[index - 1].id) : null
  const onePageLink = (
    <Button variant="text" size="sm" className={s.onePage} onClick={() => go(onePage ? 'kind' : ONE_PAGE)}>
      {onePage ? 'Go step by step' : 'Set everything on one page'}
    </Button>
  )

  return (
    <FocusScreen
      name="create"
      labelledBy={titleId}
      title="New tracker"
      step={onePage ? undefined : `${index + 1} of ${STEPS.length}`}
      progress={progress}
      exit={{ label: 'Cancel', ariaLabel: 'Cancel the new tracker', onClick: exit }}
      bodyClassName={s.body}
    >
      <div className={s.columns}>
        <div className={s.steps}>
          {!onePage && <StepList steps={steps} label="Steps" />}
          {onePageLink}
        </div>
        <form ref={formRef} className={s.form} onSubmit={onSubmit} onFocus={reveal} noValidate>
          <div className={s.content} data-step>
            <h1 id={titleId} className={s.title}>
              {TITLES[step]}
            </h1>
            {(step === 'kind' || onePage) && roomNote(room.trackers) && <p className={s.lede}>{roomNote(room.trackers)}</p>}
            {step === 'goal' && <p className={s.lede}>Optional. You can change it any time.</p>}
            {step === 'kind' && <KindStep c={c} kindProps={kindProps} sportProps={sportProps} onIdea={(d) => {
              c.setDraft(d)
              go('details')
            }} />}
            {step === 'details' && <DetailsStep c={c} isMobile={isMobile} nameRef={nameRef} tried={tried} onPreview={setAutoFacts} />}
            {step === 'goal' && <GoalStep c={c} />}
            {step === 'who' && <WhoStep c={c} whoProps={whoProps} />}
            {onePage && <OnePage c={c} isMobile={isMobile} tried={tried} onPreview={setAutoFacts} kindProps={kindProps} sportProps={sportProps} whoProps={whoProps} />}
            <div className={s.phoneOnly}>{onePageLink}</div>
          </div>
          {/* It fades over the content running on under it, and on each step,
              while a lot is hidden there, an arrow says so (ui/ScrollFoot). */}
          <ScrollFoot className={s.foot} hint={step}>
            {/* Always there, so a reader hears the words when they arrive. */}
            <p id={whyId} className={s.footNote} role="status">
              {tried && blocker ? blocker : ''}
            </p>
            <div className={s.footRow}>
              {back && (
                <Button variant={isMobile ? 'secondary' : 'outline'} onClick={back}>
                  Back
                </Button>
              )}
              <Button type="submit" full busy={c.creating} busyLabel="Creating" kbd={isMobile ? undefined : 'Enter'} aria-describedby={tried && blocker ? whyId : undefined}>
                <span className={s.primaryWords}>{primaryWords}</span>
              </Button>
            </div>
          </ScrollFoot>
        </form>
        {!isMobile && (
          <Preview
            draft={c.draft}
            offProfile={c.visibility === 'unlisted'}
            checkin={!c.checkinsBlocked}
            headingId={previewId}
            auto={kindOf(c.draft) === 'auto' ? autoPreviewTile(autoFacts, { connection: c.draft.connection, unit: c.draft.config?.unit || '', importPast: !!c.draft.connectionBackfill }) : null}
          />
        )}
      </div>
      <ResponsiveSheet
        open={leaveGuard.state === 'blocked'}
        onClose={() => leaveGuard.state === 'blocked' && leaveGuard.reset()}
        closeLabel="Keep setting it up"
        title={name ? `Leave without making ${name}?` : 'Leave without making it?'}
        description="What you've set up so far isn't kept."
        footer={
          <>
            <Button variant="secondary" onClick={() => leaveGuard.state === 'blocked' && leaveGuard.reset()}>
              Keep going
            </Button>
            <Button
              full
              data-final=""
              onClick={() => {
                done.current = true
                if (leaveGuard.state === 'blocked') leaveGuard.proceed()
              }}
            >
              Leave
            </Button>
          </>
        }
      />
    </FocusScreen>
  )
}
