// Who can see a health tracker you are about to copy (D-33; no artboard: the
// app's own Who can see it, in a sheet). Track this too and Duplicate make
// the copy in one press; for a health tracker, or a workout whose heart rate
// would be Public with it, this asks first and nothing is chosen until you
// choose it. Asked through app/overlays.js#askWhoCanSee, which `answer`
// answers: copyTracker's `{ visibility, heart }`, or null when it is closed,
// and then nothing is copied.
//
// `asks` is utils/healthData.js#healthAsks: `tracker`, who can see it;
// `heart`, who can see its heart rate, asked only while the copy is Public,
// since a column is never more visible than its tracker.
import { useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, ResponsiveSheet } from '../../ui'
import { COLUMN_VISIBILITY } from '../../utils/trackerForm.js'
import { VisibilityChoice } from '../tracker/settings/WhoFields.jsx'
import s from './WhoCanSeeSheet.module.css'

export default function WhoCanSeeSheet({ open, name, asks, starts, action, answer, onClose }) {
  const [who, setWho] = useState(null)
  const [heart, setHeart] = useState(null)
  const visibility = asks.tracker ? who : starts
  const asksHeart = asks.heart && visibility === 'public'
  const ready = !!visibility && (!asksHeart || !!heart)
  const say = (said) => {
    onClose()
    answer(said)
  }
  const called = name || 'this tracker'
  return (
    <ResponsiveSheet
      open={open}
      onClose={() => say(null)}
      title={asks.tracker ? `Who can see ${called}?` : `Who can see ${called}’s heart rate?`}
      showClose={false}
      footer={
        <>
          <Button variant="secondary" onClick={() => say(null)}>
            Cancel
          </Button>
          <Button full disabled={!ready} onClick={() => ready && say(asksHeart ? { visibility, heart } : { visibility })}>
            {action}
          </Button>
        </>
      }
    >
      <div className={s.body}>
        {asks.tracker && <VisibilityChoice hideLegend value={who} onChange={setWho} fallback={null} />}
        {asksHeart && (
          <ChoiceGroup legend="Who can see its heart rate" hideLegend={!asks.tracker} value={heart} onChange={setHeart}>
            {['public', 'unlisted'].map((v) => (
              <ChoiceCard key={v} value={v} title={COLUMN_VISIBILITY[v].title} description={COLUMN_VISIBILITY[v].description} />
            ))}
          </ChoiceGroup>
        )}
      </div>
    </ResponsiveSheet>
  )
}
