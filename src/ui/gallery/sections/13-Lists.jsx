// Lists and page furniture: ListRow, Section, PageHeader, BackLink, Avatar,
// Chip, Empty and Skeleton, with Alex Rivera's week (D1, D11, D12, D15, D16,
// DD3, DD5).
import { useState } from 'react'
import ListRow, { List, RowIcon } from '../../ListRow.jsx'
import SectionBlock from '../../Section.jsx'
import PageHeader from '../../PageHeader.jsx'
import BackLink from '../../BackLink.jsx'
import Avatar, { AvatarStack } from '../../Avatar.jsx'
import Chip from '../../Chip.jsx'
import Empty from '../../Empty.jsx'
import Skeleton, { Loading, SkeletonRow, SkeletonText } from '../../Skeleton.jsx'
import Button from '../../Button.jsx'
import IconButton from '../../IconButton.jsx'
import { AlertIcon } from '../../Field.jsx'
import { Demo, Demos, Note, Row, Stack } from '../controls-demo.jsx'
import { I, MoreDots } from '../controls-icons.jsx'
import s from './13-Lists.module.css'

export const title = 'Lists and headers'

function Settings() {
  return (
    <SectionBlock title="Settings" level={3}>
      <List>
        <ListRow title="Check-ins" value="3" href="#check-ins" />
        <ListRow title="Pause check-ins" value="Off" href="#pause" />
        <ListRow title="New trackers start as" value="Off your profile" href="#visibility" />
        <ListRow title="Who can like and reply" value="People you follow" href="#engagement" />
        <ListRow title="Show my streak on my profile" value="Off" href="#streak" />
        <ListRow title="Keyboard shortcuts" value="On" href="#shortcuts" />
        <ListRow title="Blocked accounts" value="2" href="#blocked" />
        <ListRow title="Your data" value="Download" href="#data" />
      </List>
    </SectionBlock>
  )
}

function Challenges() {
  return (
    <Stack gap="lg">
      <SectionBlock title="Your challenges" level={3}>
        <List>
          <ListRow
            title="Autumn kilometres"
            subtitle="Most km in October · 13 days left"
            leading={<RowIcon color="brick" icon={<I.trophy />} />}
            value={
              <>
                <strong>3rd</strong> of 6
              </>
            }
            chevron={false}
            href="#autumn"
          />
          <ListRow
            title="Read every day"
            subtitle="20 minutes a day in October"
            leading={<RowIcon color="mustard" icon={<I.book />} />}
            value={
              <>
                <strong>17</strong> of 18 days
              </>
            }
            chevron={false}
            href="#read"
          />
        </List>
      </SectionBlock>
      <SectionBlock title="Private groups" level={3}>
        <List>
          <ListRow
            title="Morning run crew"
            subtitle="4 members · 268 of 400 km together"
            leading={<RowIcon tone="neutral" icon={<I.lock size={18} />} />}
            href="#crew"
          />
          <ListRow
            title="Book club"
            subtitle="5 members · 3 books this month"
            leading={<RowIcon tone="neutral" icon={<I.lock size={18} />} />}
            href="#books"
          />
        </List>
      </SectionBlock>
    </Stack>
  )
}

function SoFar() {
  return (
    <Stack>
      <SectionBlock title="So far today" level={3}>
        <List>
          <ListRow title="Meditate" value="Done · 07:12" leading={<RowIcon size={32} color="moss" icon={<I.meditate size={18} />} />} />
          <ListRow title="Weight" value="71.4 kg · 07:05" leading={<RowIcon size={32} color="grey" icon={<I.weight size={18} />} />} />
          <ListRow title="Reading" value="1h 06m" leading={<RowIcon size={32} color="mustard" icon={<I.book size={18} />} />} />
        </List>
      </SectionBlock>
      <ListRow
        as="div"
        variant="card"
        title="3 people checked in today"
        leading={<AvatarStack names={['Mira Okafor', 'Jonas Berg', 'Sam Lee']} />}
        href="#friends"
      />
      <ListRow
        as="div"
        variant="card"
        title="12 badges"
        leading={
          <span className={s.badges} aria-hidden="true">
            <span data-label="brick">
              <I.run size={17} />
            </span>
            <span data-label="moss">
              <I.check size={17} strokeWidth={2.4} />
            </span>
            <span data-label="plum">
              <I.star size={17} />
            </span>
          </span>
        }
        href="#badges"
      />
    </Stack>
  )
}

function People() {
  const [followed, setFollowed] = useState({})
  const people = [
    ['Priya Nair', 'Tracks climbing, sleep'],
    ['Ben Ortiz', 'Tracks guitar practice'],
  ]
  return (
    <SectionBlock title="You follow them on Bluesky" level={3}>
      <List>
        {people.map(([name, sub]) => (
          <ListRow
            key={name}
            title={name}
            subtitle={sub}
            leading={<Avatar name={name} size={36} />}
            href={`#${name}`}
            chevron={false}
            trailing={
              <Button
                size="sm"
                variant="secondary"
                aria-pressed={!!followed[name]}
                onClick={() => setFollowed({ ...followed, [name]: !followed[name] })}
              >
                {followed[name] ? 'Following' : 'Follow'}
              </Button>
            }
          />
        ))}
      </List>
    </SectionBlock>
  )
}

function Inspector() {
  return (
    <List label="Run">
      <ListRow title="Asked in" value="Evening check-in" href="#asked" />
      <ListRow title="Goal" value="20 km a week" href="#goal" />
      <ListRow title="Who can see it" value="Public" href="#who" current />
      <ListRow title="Thu 15" value="8.0 km" subtitle="Hill repeats. Legs gone." onClick={() => {}} />
    </List>
  )
}

function Headers() {
  return (
    <Stack gap="lg">
      <div className={s.frame}>
        <PageHeader
          level={3}
          title="Friends"
          actions={
            <>
              <IconButton label="Find people" icon={<I.search />} />
              <IconButton label="Invite someone from Bluesky" icon={<I.invite />} />
            </>
          }
        />
      </div>
      <div className={s.frame}>
        <PageHeader
          level={3}
          kicker="Sunday 18 October"
          title="Good evening"
          actions={
            <>
              <Button size="sm" variant="secondary" pill icon={<I.plus size={16} />}>
                Log
              </Button>
              <IconButton label="Notifications, 2 new" badge icon={<I.bell />} />
            </>
          }
        />
      </div>
      <div className={s.frame}>
        <PageHeader
          level={3}
          title="Trackers"
          actions={
            <>
              <IconButton label="Search trackers" icon={<I.search />} />
              <Button size="sm" pill icon={<I.plus size={16} />}>
                New
              </Button>
            </>
          }
        />
      </div>
    </Stack>
  )
}

function SubHeaders() {
  return (
    <Stack gap="lg">
      <div className={s.frame}>
        <PageHeader level={3} back={{ label: 'Friends', href: '#friends' }} title="Groups and challenges" />
      </div>
      <div className={s.frame}>
        <PageHeader
          level={3}
          back={{ label: 'Friends', href: '#friends' }}
          backActions={<IconButton variant="bare" label="More: block or report" icon={<MoreDots />} />}
          title="Mira Okafor"
          description="@miraokafor.bsky.social"
        />
      </div>
      <div className={s.frame}>
        <PageHeader level={3} back={<BackLink onClick={() => {}} plain>Back</BackLink>} title="When should we check in?" />
      </div>
    </Stack>
  )
}

const LOGGED = [
  ['brick', 'Run 8.4 km'],
  ['slate', 'Water 8 of 8'],
  ['moss', 'Meditate'],
  ['plum', 'Reading 40m'],
  ['grey', 'Sleep 6h 50m'],
  ['kraft', 'Strength 2 of 3'],
  ['mustard', 'Garden log'],
]

const QUEUE = [
  ['slate', 'Water'],
  ['moss', 'Stretch'],
  ['plum', 'Mood'],
  ['brick', 'Run'],
  ['kraft', 'Strength'],
  ['mustard', 'Garden log'],
]

function Picks() {
  const [picks, setPicks] = useState(['5 km', '10 km'])
  return (
    <Row wrap>
      {picks.map((p) => (
        <Chip key={p} onRemove={() => setPicks(picks.filter((x) => x !== p))}>
          {p}
        </Chip>
      ))}
      <Button size="sm" variant="outline" icon={<I.plus size={14} />} onClick={() => setPicks([...picks, `${5 * (picks.length + 1)} km`])}>
        Add
      </Button>
    </Row>
  )
}

export function Section() {
  return (
    <Demos>
      <Demo title="Settings rows" note="50px; value in --dim, chevron in --icon-dim (D16, spec 10.8, 10.9).">
        <Settings />
      </Demo>

      <Demo title="Rows with a subtitle" note="64px, a 40px icon, a ranked value (D12).">
        <Challenges />
      </Demo>

      <Demo title="Static rows and card rows" note="So far today, then two card links (D1, D16).">
        <SoFar />
      </Demo>

      <Demo title="A control beside the row" note="Follow sits outside the row's link (DD5).">
        <People />
      </Demo>

      <Demo title="Inspector rows" note="The current row carries aria-current (DD3).">
        <Inspector />
      </Demo>

      <Demo title="Sections" note="A heading with an action, or with quieter words (D11, DD3).">
        <Stack gap="lg">
          <SectionBlock title="Groups and challenges" level={3} action={{ label: 'See all', href: '#groups' }}>
            <Note>The section's content.</Note>
          </SectionBlock>
          <SectionBlock title="Evening check-in" meta="20:30 · 6 to go" level={3}>
            <Note>The section's content.</Note>
          </SectionBlock>
        </Stack>
      </Demo>

      <Demo title="A tab's header" flush note="34px title, up to two 44px buttons (D1, D4, D11).">
        <Headers />
      </Demo>

      <Demo title="A sub-page's header" flush note="‹ Parent above a 28px title (D0b, D12, D15).">
        <SubHeaders />
      </Demo>

      <Demo title="On a tracker's colour" surface="solid" color="brick" note="The back link and buttons take the solid's text colour (D13).">
        <div className={s.solidHead}>
          <BackLink href="#groups">Groups and challenges</BackLink>
          <Row>
            <IconButton variant="bare" label="Share" icon={<I.share />} />
            <IconButton variant="bare" label="More: report or leave" icon={<MoreDots />} />
          </Row>
        </div>
      </Demo>

      <Demo title="Avatars" note="Initials on --avatar; never coloured. 32, 36, 40, 60, 76.">
        <Stack>
          <Row wrap>
            <Avatar name="Sam Lee" size={32} />
            <Avatar name="Jonas Berg" size={36} />
            <Avatar name="Mira Okafor" size={40} />
            <Avatar name="Alex Rivera" size={60} />
            <Avatar name="Mira Okafor" size={76} />
          </Row>
          <Row wrap>
            <Avatar name="You" initials="You" tone="ink" size={32} />
            <Avatar name="Alex Rivera" src="/apple-touch-icon.png" label="Alex Rivera" size={40} />
            <AvatarStack names={['Mira Okafor', 'Jonas Berg', 'Sam Lee']} />
            <Note>You, a photo, a stack</Note>
          </Row>
        </Stack>
      </Demo>

      <Demo title="Logged chips" note="Only what was logged, on each tracker's tint (D11).">
        <ul role="list" className={s.chips}>
          {LOGGED.map(([c, t]) => (
            <Chip key={t} as="li" color={c}>
              {t}
            </Chip>
          ))}
        </ul>
      </Demo>

      <Demo title="Queue chips" surface="dark" note="The order the check-in will ask, a dot each (D1).">
        <ol role="list" aria-label="In the order it will ask" className={s.chips}>
          {QUEUE.map(([c, t]) => (
            <Chip key={t} as="li" tone="dark" color={c}>
              {t}
            </Chip>
          ))}
        </ol>
      </Demo>

      <Demo title="Other chips" note="A level, a badge, a pill on a card, editable picks (D8, D10, D15).">
        <Stack>
          <Row wrap>
            <Chip tone="neutral" size="sm">
              Level 14 · Dedicated
            </Chip>
            <Chip tone="badge">Default</Chip>
          </Row>
          <div className={s.card} data-label="plum">
            <span>Mood</span>
            <Chip tone="on-solid" icon={<I.eyeOff size={14} />}>
              Off your profile
            </Chip>
          </div>
          <Picks />
        </Stack>
      </Demo>

      <Demo title="Empty states" note="What is missing, what to do, one action. Not drawn (spec 10.5).">
        <Stack>
          <Empty title="No trackers yet" level={3} icon={<I.notes size={22} />} action={<Button size="sm">New tracker</Button>}>
            Make one, or start from an idea.
          </Empty>
          <Empty title="Nothing called guitarr" level={3} tone="plain" live>
            Check the spelling, or search ideas instead.
          </Empty>
        </Stack>
      </Demo>

      <Demo title="Error and offline" note="Ink with an icon, never red text.">
        <Stack>
          <Empty
            title="The board didn't load"
            level={3}
            icon={<AlertIcon size={22} />}
            action={
              <Button size="sm" variant="secondary">
                Try again
              </Button>
            }
          >
            Your trackers are safe on this device.
          </Empty>
          <Empty title="You're offline" level={3} icon={<I.offline size={22} />}>
            Friends' check-ins load when you're back online. Logging still works.
          </Empty>
        </Stack>
      </Demo>

      <Demo title="Loading" note="Blocks hold still under reduced motion; one status is announced.">
        <Loading label="Loading trackers">
          <SkeletonRow />
          <SkeletonRow />
          <SkeletonRow subtitle={false} />
          <div className={s.skelTile}>
            <Skeleton width="40%" height={16} />
            <Skeleton width="55%" height={30} radius={8} />
            <SkeletonText lines={2} />
          </div>
        </Loading>
      </Demo>
    </Demos>
  )
}
