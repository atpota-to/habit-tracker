import Track from './mt/timeline/Track.jsx'
import Lane from './mt/timeline/Lane.jsx'
import Playhead from './mt/timeline/Playhead.jsx'
import PaceLine from './mt/timeline/PaceLine.jsx'
import { nowX, windowFor } from '../utils/timeline.js'
import { previewMarks } from '../utils/createView.js'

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
 * @param {{y,label}|null} [pace]   the pace line, when a goal draws one
 */
const LABEL_COL = 84

export default function CreatePreviewLane({ draft, reading, caption, pace = null }) {
  const now = new Date()
  const win = windowFor('week', now, now)
  const x = nowX(win, now)
  const marks = previewMarks(draft.substrate, draft.inputMethod, pace?.pace || 0)
  const name = (draft.name || '').trim() || 'New track'

  return (
    <div className="mt-new-prev">
      <div className="mt-new-prev-head">
        <span>How it will look</span>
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
      <p className="mt-new-prev-note">
        {pace ? `The line is the pace: ${pace.label}.` : 'Sample figures. Your marks replace them as you log.'}
      </p>
    </div>
  )
}
