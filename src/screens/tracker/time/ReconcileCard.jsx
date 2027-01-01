// A double stop to resolve (P6.4; data-map §2.8): the same running clock was
// stopped on two devices, so two sessions share its start. The card says so,
// offers each stop as a choice ("Stopped at 8:30 PM · 1h 06m"), and "Keep this
// stop" deletes the others (resolveTimerConflict). The watcher's toast
// ("A timer was stopped on two devices", Resolve) opens this page, where the
// card is the first thing under the head (on desktop, above the foot).
//
// `conflict` is read from the sessions as they are now (TimeParts), so a
// session deleted from Today is never offered; and the store refuses to keep
// a session that is gone by the time Keep is pressed, so the last surviving
// stop is never the one dropped.
import { useState } from 'react'
import { Button, Card, ChoiceCard, ChoiceGroup } from '../../../ui'
import { entriesFor, resolveTimerConflict } from '../../../state/trackerStore.js'
import { pushToast } from '../../../state/toastStore.js'
import { conflictChoice } from '../../../utils/timeTracking.js'
import t from './Time.module.css'

export default function ReconcileCard({ tracker, conflict, headingLevel = 2, compact = false, containerRef }) {
  const c = conflictChoice(conflict)
  const [keep, setKeep] = useState(null)
  const [busy, setBusy] = useState(false)
  // A pick whose session has gone since is no pick.
  const chosen = c.options.find((o) => o.value === keep) || null

  const resolve = async () => {
    if (!chosen || busy) return
    if (!entriesFor(tracker.uri).some((e) => e.rkey === chosen.value)) {
      setKeep(null)
      return
    }
    setBusy(true)
    try {
      const res = await resolveTimerConflict(tracker.uri, c.dropFor(chosen.value), { keep: chosen.value })
      if (!res?.ok) {
        setKeep(null)
        return
      }
      pushToast(`Kept the stop at ${chosen.title.replace(/^Stopped at /, '') || 'that time'}`, 'success', 3000)
      // The card goes with the conflict: hand focus to what is left of the page.
      requestAnimationFrame(() => {
        const next = containerRef?.current?.querySelector('h2, h3')
        if (next) {
          next.setAttribute('tabindex', '-1')
          next.focus()
        } else document.getElementById('main')?.focus()
      })
    } finally {
      setBusy(false)
    }
  }

  return (
    <Card title="Stopped on two devices" headingLevel={headingLevel} pad={compact ? 'md' : 'lg'} data-reconcile="">
      <div className={t.reconcileBody}>
        <p className={t.reconcileText}>{c.text}</p>
        <ChoiceGroup legend={`Which stop is right for the ${c.startText} session?`} hideLegend value={chosen ? keep : null} onChange={setKeep}>
          {c.options.map((o) => (
            <ChoiceCard key={o.value} value={o.value} title={o.title} description={o.description} />
          ))}
        </ChoiceGroup>
        <div>
          <Button variant="secondary" size={compact ? 'sm' : 'md'} disabled={!chosen} busy={busy} busyLabel="Keeping it" onClick={resolve}>
            Keep this stop
          </Button>
        </div>
      </div>
    </Card>
  )
}
