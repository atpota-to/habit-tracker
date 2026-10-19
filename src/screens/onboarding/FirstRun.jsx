// First run (placeholder; P6.2 builds it: ideas, recommended trackers, the
// profile step, the Morning and Evening check-ins). The root shows it, in
// FocusLayout, while utils/onboarding.js#needsOnboarding holds or a replay is
// open (state/onboardingStore.js); it is not a route. Skip and Done both
// finish it: completeOnboarding() sets preferences.onboardedAt (synced, so a
// second device never shows it), then the replay latch closes.
//
// It latches itself open on mount (openOnboarding), as P6.2's will, so the
// gate cannot swap it out from under the person while it seeds trackers.
import { useEffect, useId, useState } from 'react'
import { completeOnboarding } from '../../state/trackerStore.js'
import { closeOnboarding, openOnboarding } from '../../state/onboardingStore.js'
import { Button } from '../../ui'
import { FocusScreen } from '../../app/FocusLayout.jsx'
import { BuiltIn } from '../Placeholder.jsx'
import s from '../Screens.module.css'

export default function FirstRun() {
  const titleId = useId()
  const [busy, setBusy] = useState(null)
  useEffect(() => {
    openOnboarding()
  }, [])

  const finish = async (which) => {
    if (busy) return
    setBusy(which)
    try {
      await completeOnboarding()
    } finally {
      closeOnboarding()
    }
  }

  return (
    <FocusScreen
      name="first-run"
      labelledBy={titleId}
      title="Welcome"
      exit={{ label: 'Skip', ariaLabel: 'Skip the welcome', onClick: () => finish('skip') }}
    >
      <h1 id={titleId} className={s.flowTitle}>
        Welcome
      </h1>
      <BuiltIn plan="P6.2" what="first run: ideas for what to track, your first trackers and your first check-in" />
      <div className={s.foot}>
        <Button variant="secondary" busy={busy === 'skip'} busyLabel="Skipping" onClick={() => finish('skip')}>
          Skip
        </Button>
        <Button full busy={busy === 'done'} busyLabel="Finishing" onClick={() => finish('done')}>
          Done
        </Button>
      </div>
    </FocusScreen>
  )
}
