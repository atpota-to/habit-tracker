// Link a project's step to another tracker (P6.5; data-map §2.12): a step
// linked to a tracker with a goal ticks itself when that goal is met, and
// can't be ticked by hand. The choices are your trackers with a goal, kept
// where the project is kept (utils/projectSteps.js#linkCandidates); "Not
// linked" turns a linked step back into one you tick.
//
// Used by a project's page (store writes at once) and by the steps editor in
// settings and New tracker (a draft until Save): `onLink(uri | '')`.
import { useEffect, useState } from 'react'
import { Button, ChoiceCard, ChoiceGroup, Empty, ResponsiveSheet } from '../../../ui'
import { TrackerGlyph, colorOf } from '../TrackerIcon.jsx'
import p from './Project.module.css'

/**
 * @param {{ open: boolean, onClose: Function, stepTitle?: string, current?: string|null,
 *   candidates: Array, onLink: (uri: string) => void, adding?: boolean }} props
 *   `adding`: a new linked step (no "Not linked" choice)
 */
export default function LinkStepSheet({ open, onClose, stepTitle, current = null, candidates = [], onLink, adding = false }) {
  const [pick, setPick] = useState(current || '')
  useEffect(() => {
    if (open) setPick(current || '')
  }, [open, current])
  const changed = pick !== (current || '') && (pick || !adding)
  const title = adding ? 'Add a linked step' : `Link ${stepTitle ? `“${stepTitle}”` : 'this step'} to a tracker`
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={title}
      description="It ticks itself when that tracker's goal is met."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          {candidates.length > 0 && (
            <Button full disabled={!changed} onClick={() => onLink(pick)}>
              {adding ? 'Add the step' : pick ? 'Link it' : 'Unlink it'}
            </Button>
          )}
        </>
      }
    >
      {candidates.length ? (
        <ChoiceGroup legend="Trackers with a goal" hideLegend value={pick} onChange={setPick} className={p.choices}>
          {candidates.map((c) => (
            <ChoiceCard key={c.uri} value={c.uri} title={c.name} description={c.goal} color={colorOf(c.tracker)} icon={<TrackerGlyph tracker={c.tracker} size={20} />} />
          ))}
          {!adding && current && <ChoiceCard value="" title="Not linked" description="A step you tick yourself" />}
        </ChoiceGroup>
      ) : (
        <Empty title="No tracker has a goal yet" headingLevel={3}>
          Give a tracker a goal, like 20 km a week, then link a step to it.
        </Empty>
      )}
    </ResponsiveSheet>
  )
}
