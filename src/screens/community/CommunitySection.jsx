// Community on Groups and challenges (D-81): the newest community challenges
// you could still join, two at most, as cards, and See all for the page. With
// none left to join it is one row, the way to the page, and with none there has
// ever been it isn't there. The ones you are in are rows of Your challenges.
//
// It is an offer, so it waits for the store's word on what you are in, and a
// read that failed is said on the page, not here (rule 9: nothing here says
// that there are none).
import { Link } from 'react-router-dom'
import { Icons, ListRow, RowIcon, Section } from '../../ui'
import { COMMUNITY_PATH } from '../../constants/community.js'
import { useCommunity } from '../../hooks/useCommunity.js'
import { useOwnRecords } from '../../hooks/useOwnRecords.js'
import { useTrackers } from '../../state/trackerStore.js'
import { COMMUNITY_COPY, SECTION_SHOWN } from '../../utils/communityView.js'
import { joinableCommunity } from '../../utils/friendsGroups.js'
import CommunityCard from './CommunityCard.jsx'
import s from './Community.module.css'

export default function CommunitySection({ now, className }) {
  const { challenges } = useCommunity()
  const own = useOwnRecords()
  const { participations } = useTrackers()
  if (own !== 'known' || !challenges.length) return null
  const offered = joinableCommunity(challenges, (participations || []).map((p) => p.value?.challenge), now).slice(0, SECTION_SHOWN)
  if (!offered.length) {
    return (
      <div className={className}>
        <ListRow
          as="div"
          variant="card"
          title={COMMUNITY_COPY.title}
          subtitle={COMMUNITY_COPY.about}
          leading={<RowIcon tone="neutral" icon={<Icons.people size={20} />} />}
          href={COMMUNITY_PATH}
          linkAs={Link}
        />
      </div>
    )
  }
  return (
    <Section title={COMMUNITY_COPY.short} action={{ label: 'See all', href: COMMUNITY_PATH, linkAs: Link }} className={className}>
      <ul role="list" className={s.pair}>
        {offered.map((c) => (
          <CommunityCard key={c.uri} challenge={c} now={now} own={own} />
        ))}
      </ul>
    </Section>
  )
}
