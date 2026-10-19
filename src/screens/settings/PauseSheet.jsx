// Pause check-ins (D16's row; decision D-1's pausedUntil): until when, as
// choices (tomorrow, a week, two weeks, a day you pick), each saying the day
// they come back. While paused it says until when, with Resume now. The
// store records the stretch, so paused days never break a streak, and no
// check-in is due meanwhile (state/trackerStore.js#pauseCheckins).
import { useEffect, useRef, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, Field, ResponsiveSheet } from '../../ui'
import { pauseCheckins, resumeCheckins } from '../../state/trackerStore.js'
import { pushToast } from '../../state/toastStore.js'
import { dayAfterKey, longDay, pauseChoices, pauseEnd } from '../../utils/youSettings.js'
import s from './Settings.module.css'

/**
 * @param {{ open: boolean, onClose: () => void, pause: { paused: boolean, until: Date | null }, now: Date }} props
 */
export default function PauseSheet({ open, onClose, pause, now }) {
  const [choice, setChoice] = useState('tomorrow')
  const [picked, setPicked] = useState('')
  const [error, setError] = useState('')
  const [busy, setBusy] = useState(false)
  const dateRef = useRef(null)
  const choices = pauseChoices(now)

  // Each opening starts from Tomorrow, with nothing picked or wrong.
  useEffect(() => {
    if (!open) return
    setChoice('tomorrow')
    setPicked(dayAfterKey(now, 7))
    setError('')
  }, [open]) // eslint-disable-line react-hooks/exhaustive-deps

  const close = () => {
    if (!busy) onClose()
  }

  const go = async () => {
    const end = pauseEnd(choice, picked, now)
    if (end.error) {
      setError(end.error)
      dateRef.current?.focus()
      return
    }
    setBusy(true)
    try {
      const res = await pauseCheckins(end.until)
      if (res?.ok) {
        pushToast(`Check-ins are paused until ${end.words}.`)
        onClose()
      } else {
        pushToast('Couldn’t pause your check-ins. Try again.', 'error')
      }
    } finally {
      setBusy(false)
    }
  }

  const resume = async () => {
    setBusy(true)
    try {
      await resumeCheckins()
      pushToast('Check-ins are back on.')
      onClose()
    } catch {
      pushToast('Couldn’t resume your check-ins. Try again.', 'error')
    } finally {
      setBusy(false)
    }
  }

  if (pause?.paused) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={close}
        title="Check-ins are paused"
        description={`Until ${longDay(pause.until, now)}. They come back that day, and the paused days don’t break a streak.`}
        footer={
          <>
            <Button variant="secondary" onClick={close} disabled={busy}>
              Keep them paused
            </Button>
            <Button full onClick={resume} busy={busy} busyLabel="Resuming">
              Resume now
            </Button>
          </>
        }
      />
    )
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title="Pause check-ins"
      description="None of them asks while they’re paused, and the paused days don’t break a streak. Your check-in setup is public, so the pause and the day it ends are too."
      footer={
        <>
          <Button variant="secondary" onClick={close} disabled={busy}>
            Cancel
          </Button>
          <Button full onClick={go} busy={busy} busyLabel="Pausing">
            Pause check-ins
          </Button>
        </>
      }
    >
      <div className={s.sheetBody}>
        <ChoiceGroup
          legend="Until"
          value={choice}
          onChange={(v) => {
            setChoice(v)
            setError('')
          }}
        >
          {choices.map((c) => (
            <ChoiceCard key={c.value} value={c.value} title={c.title} description={c.description}>
              {c.value === 'pick' && choice === 'pick' ? (
                <Field
                  ref={dateRef}
                  type="date"
                  label="Back on"
                  value={picked}
                  min={dayAfterKey(now, 1)}
                  max={dayAfterKey(now, 366)}
                  error={error || undefined}
                  onChange={(e) => {
                    setPicked(e.target.value)
                    setError('')
                  }}
                />
              ) : null}
            </ChoiceCard>
          ))}
        </ChoiceGroup>
        {error && choice !== 'pick' && (
          <p className={s.sheetNote} role="alert">
            {error}
          </p>
        )}
      </div>
    </ResponsiveSheet>
  )
}
