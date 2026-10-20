// A tracker's page while it loads (Tracker.jsx's Waiting, RemoteTracker's
// read): the page's own shape, SolidHero's band in the skeleton's neutrals
// with the back row, the glyph's circle, the name and the figure as blocks,
// over the panel with a few rows. When the tracker lands only the colour and
// the words change, nothing moves. Someone else's (`remote`) has no figure,
// and an eyebrow line over its name. The h1 says "Tracker" to a screen
// reader until the name is known.
import { useId } from 'react'
import { Loading, Skeleton, SkeletonRow, SolidHero, SolidPanel } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import s from './Tracker.module.css'

export default function TrackerSkeleton({ name = 'tracker', back, remote = false, label = 'Loading the tracker' }) {
  const titleId = useId()
  return (
    <Screen name={name} labelledBy={titleId}>
      <div className={s.page}>
        <SolidHero
          className={s.heroSkeleton}
          color="grey"
          back={back}
          icon={<span />}
          title={
            <>
              <span className="sr">Tracker</span>
              <Skeleton width="50%" height={24} />
            </>
          }
          titleId={titleId}
          eyebrow={remote ? <Skeleton width={150} height={12} className={s.skeletonLine} /> : undefined}
          figureLabel={remote ? undefined : <Skeleton width={72} height={12} className={s.skeletonLine} />}
          value={remote ? undefined : <Skeleton width={120} height={48} radius={12} className={s.skeletonFigure} />}
        />
        <SolidPanel className={s.panel}>
          <Loading label={label}>
            <SkeletonRow />
            <SkeletonRow />
            <SkeletonRow />
          </Loading>
        </SolidPanel>
      </div>
    </Screen>
  )
}
