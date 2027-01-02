// New group where this person can't start one on the app's host yet, or has
// as many there as they may (D-73): which of the two it is, how far along
// they are, and Support the app where that would help. In place of the form,
// under the same choice of kind, so a circle stays a press away. With
// no `view` yet it waits for the server's answer. The words are
// utils/groupRoom.js's.
import { openSupport } from '../../app/overlays.js'
import { Button, Loading, ProgressBar, SkeletonText } from '../../ui'
import { GROUP_COPY } from '../../constants/groups.js'
import c from './NewChallenge.module.css'
import s from './NewGroup.module.css'

export default function NoGroupRoom({ titleId, kindPicker, view }) {
  return (
    <div className={c.form}>
      <div className={c.content}>
        <h1 id={titleId} className={c.title}>
          {GROUP_COPY.kindAsk}
        </h1>
        {kindPicker}
        {view ? (
          <div className={s.room}>
            <p className={s.roomLine}>{view.line}</p>
            {view.progress && (
              <div className={s.roomDays}>
                <ProgressBar tone="ink" value={view.progress.value} max={view.progress.max} />
                <p className={s.roomCount}>{view.progress.words}</p>
              </div>
            )}
            {view.notes.map((note) => (
              <p key={note} className={s.roomNote}>
                {note}
              </p>
            ))}
          </div>
        ) : (
          <Loading label="Checking whether you can start a group">
            <SkeletonText lines={3} />
          </Loading>
        )}
      </div>
      {view?.support && (
        <div className={c.foot}>
          <div className={c.footRow}>
            <Button full onClick={() => openSupport()}>
              Support the app
            </Button>
          </div>
        </div>
      )}
    </div>
  )
}
