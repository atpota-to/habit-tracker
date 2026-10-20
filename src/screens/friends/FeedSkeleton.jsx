// A feed card's place while check-ins read (spec 10.5): two cards' shapes, an
// avatar and a name, then a row of chips, so the cards land where they wait.
// Friends' feed and a profile's Check-ins tab draw the same cards.
import { Loading, Skeleton } from '../../ui'
import s from './Friends.module.css'

export default function FeedSkeleton({ label = 'Loading check-ins' }) {
  return (
    <Loading label={label} className={s.skeletons}>
      {[0, 1].map((i) => (
        <div key={i} className={s.skeletonCard}>
          <span className={s.skeletonHead}>
            <Skeleton circle size={40} />
            <span className={s.skeletonWords}>
              <Skeleton width="45%" height={14} />
              <Skeleton width="30%" height={12} />
            </span>
          </span>
          <span className={s.skeletonChips}>
            <Skeleton width={96} height={32} radius={12} />
            <Skeleton width={80} height={32} radius={12} />
            <Skeleton width={72} height={32} radius={12} />
          </span>
        </div>
      ))}
    </Loading>
  )
}
