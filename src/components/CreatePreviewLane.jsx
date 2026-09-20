import Track from './mt/timeline/Track.jsx'
import Lane from './mt/timeline/Lane.jsx'
import Playhead from './mt/timeline/Playhead.jsx'
import PaceLine from './mt/timeline/PaceLine.jsx'
import { nowX, windowFor } from '../utils/timeline.js'
import { namePlaceholder, previewMarks } from '../utils/createView.js'

/**
 * HOW IT WILL LOOK — the 72px week lane over steps 2 and 3 of the wizard
 * (New-2-Tune.dc.html, New-3-Goal.dc.html).
 *
 * The track being written, drawn by the same Track / Lane / Mark / Playhead
 * the home screen uses, against this week's real window: the name, the tape
 * label and the unit update as they are typed, and the marks are the
 * artboard's sample figures — the caption says so, so no one reads them as
 * data. Step 3 adds the pace line the goal asks for.
 *
 * @param {object} draft            the create draft
 * @param {string} reading          the dim line under the name ("sample · km")
 * @param {string} caption          the right half of the caps head
 * @param {string} [head]           its left half — "Read back" on the spec
 *                                  screen (New-Spec.dc.html)
 * @param {{y,label}|null} [pace]   the pace line, when a goal draws one
 *   (the caps head names it, so the sample note stands down)
 */
const LABEL_COL = 84

export default function CreatePreviewLane({ draft, reading, caption, head = 'How it will look', pace = null }) {
  const now = new Date()
  const win = windowFor('week', now, now)
  const x = nowX(win, now)
  const marks = previewMarks(draft.substrate, draft.inputMethod, pace?.pace || 0)
  // Before a name is typed the lane wears the same word the Name field offers
  // as its placeholder, so the two read as one sentence — and an 84px label
  // column never has to truncate "New track" (New-2-Tune draws a named lane).
  const name = (draft.name || '').trim() || namePlaceholder(draft.substrate, draft.inputMethod)

  return (
    <div className="mt-new-prev">
      <div className="mt-new-prev-head">
        <span>{head}</span>
        <span>{caption}</span>
      </div>
      <div className="mt-tl mt-tl--mini mt-new-prev-tl" style={{ '--mt-labelcol': `${LABEL_COL}px` }}>
        <Track label={name} reading={reading} color={draft.color} labelCol={LABEL_COL}>
          {/* A picture of the track, not a control: `decorative` takes the
              marks out of the tab order, so nothing here needs `inert`. */}
          <div className="mt-new-prev-lane" aria-hidden="true">
            <Lane marks={marks} color={draft.color} cols={win.cols.length} decorative />
            {pace ? <PaceLine y={pace.y} /> : null}
          </div>
        </Track>
        <Playhead x={x} label={null} inset={LABEL_COL} />
      </div>
      {pace ? null : (
        <p className="mt-new-prev-note">Sample figures. Your marks replace them as you log.</p>
      )}
    </div>
  )
}
