// Friends and You: the feed card with its inline thread (and read only, as a
// visitor who isn't signed in sees it: P6.19), standings and the level card.
// D11, DD5, D13, DD1 rail, D16.
import { useState } from 'react'
import FeedCard, { FeedReplies } from '../../FeedCard.jsx'
import Standings from '../../Standings.jsx'
import LevelCard from '../../LevelCard.jsx'
import Card from '../../Card.jsx'
import Menu from '../../Menu.jsx'
import RouteLine from '../../charts/RouteLine.jsx'
import { Icons } from '../../icons.jsx'
import { Icon } from '../alexWeek.jsx'
import { decodePolyline, encodePolyline, projectRoute } from '../../../utils/route.js'
import s from './23-Social.module.css'

export const title = 'Friends and You'

const noop = (e) => e?.preventDefault?.()

const MIRA = {
  name: 'Mira Okafor',
  meta: 'Evening check-in · 20:12',
  items: [
    { id: 'run', text: 'Run 8.4 km', color: 'brick' },
    { id: 'water', text: 'Water 8 of 8', color: 'slate' },
    { id: 'meditate', text: 'Meditate', color: 'moss' },
    { id: 'reading', text: 'Reading 40m', color: 'plum' },
  ],
  notes: [{ id: 'n1', tracker: 'Run', color: 'brick', text: 'Canal loop, finally dry.' }],
}

// What was logged, each opening a sheet (the app's screens/friends/LoggedSheet).
const MIRA_OPENS = {
  ...MIRA,
  items: MIRA.items.map((i) => ({ ...i, onClick: noop })),
  notes: MIRA.notes.map((n) => ({ ...n, opens: 'run' })),
}

const JONAS = {
  name: 'Jonas Berg',
  meta: 'Morning check-in · 07:40',
  items: [
    { id: 'run', text: 'Run 12.0 km', color: 'brick' },
    { id: 'sleep', text: 'Sleep 6h 50m', color: 'grey' },
    { id: 'stretch', text: 'Stretch', color: 'moss' },
  ],
}

const SAM = {
  name: 'Sam Lee',
  meta: 'Evening check-in · 19:15',
  items: [
    { id: 'reading', text: 'Reading 1h 10m', color: 'mustard' },
    { id: 'water', text: 'Water 6 of 8', color: 'slate' },
  ],
}

// A friend's public route (made up from a formula, no real place), as a
// card's media: decoded and projected as screens/shared/RouteFigure does.
const OUT_AND_BACK = encodePolyline(
  Array.from({ length: 140 }, (_, i) => {
    const a = 2 * Math.PI * (0.08 + (i / 139) * 0.84)
    return { lat: 0.006 * Math.sin(2 * a) + 0.002 * Math.sin(5 * a), lon: 0.022 * Math.cos(a) }
  }),
)
const CARD_ROUTE = projectRoute(decodePolyline(OUT_AND_BACK), { width: 160, height: 100, pad: 7 })
const jonasRoute = <RouteLine {...CARD_ROUTE} size="md" tone="surface" color="brick" label="Route of the run today, 12 km" />

const STANDINGS = [
  { id: 'jb', rank: 1, name: 'Jonas Berg', value: '58.3', fraction: 1 },
  { id: 'mo', rank: 2, name: 'Mira Okafor', value: '52.0', fraction: 0.892, href: '#mira' },
  { id: 'me', rank: 3, name: 'You', value: '47.6', fraction: 0.816, you: true },
  { id: 'ar', rank: 4, name: 'Ana Ruiz', value: '31.0', fraction: 0.532 },
  { id: 'sl', rank: 5, name: 'Sam Lee', value: '22.4', fraction: 0.384 },
  { id: 'tk', rank: 6, name: 'Tomas Kral', value: '9.8', fraction: 0.168 },
]

function Group({ title, note, children }) {
  return (
    <div className={s.group}>
      <h3 className={s.groupTitle}>{title}</h3>
      {note && <p className={s.note}>{note}</p>}
      {children}
    </div>
  )
}

function Feed() {
  const [liked, setLiked] = useState(true)
  const [jonasLiked, setJonasLiked] = useState(false)
  const [open, setOpen] = useState(true)
  const [reply, setReply] = useState('')
  const [thread, setThread] = useState([{ id: 'r1', name: 'Sam Lee', text: 'Dry at last. Same loop tomorrow?' }])
  return (
    <div className={s.columns}>
      <div className={s.phone}>
        <span className={s.caption}>Phone (D11)</span>
        <FeedCard
          {...MIRA}
          headingLevel={4}
          nameHref="#mira"
          onName={noop}
          likes={{ count: liked ? 3 : 2, pressed: liked, onToggle: () => setLiked((v) => !v) }}
          replies={{ count: thread.length, onClick: noop }}
        />
        <FeedCard {...JONAS} headingLevel={4} nameHref="#jonas" onName={noop} likes={{ count: jonasLiked ? 1 : 0, pressed: jonasLiked, onToggle: () => setJonasLiked((v) => !v) }} replies={{ count: 0, onClick: noop }} />
        <FeedCard {...SAM} headingLevel={4} />
        <span className={s.caption}>Each chip opens a sheet, and a press on the note is a press on its chip</span>
        <FeedCard {...MIRA_OPENS} headingLevel={4} nameHref="#mira" onName={noop} likes={{ count: 3, pressed: true, onToggle: noop }} replies={{ count: 1, onClick: noop }} />
        <span className={s.caption}>A public route as media, after the notes</span>
        <FeedCard {...JONAS} headingLevel={4} nameHref="#jonas" onName={noop} media={jonasRoute} likes={{ count: 2, pressed: false, onToggle: noop }} replies={{ count: 0, onClick: noop }} />
        <span className={s.caption}>Signed out: the likes are a figure, Replies still opens</span>
        <FeedCard {...MIRA} headingLevel={4} nameHref="#mira" onName={noop} likes={{ count: 4, readOnly: true }} replies={{ count: 2, onClick: noop }} />
      </div>
      <div className={s.deskCol}>
        <span className={s.caption}>Desktop (DD5), the thread open inline</span>
        <FeedCard
          {...MIRA}
          layout="desktop"
          headingLevel={4}
          nameHref="#mira"
          onName={noop}
          more={
            <Menu
              label="More: mute or report"
              items={[
                { label: 'Mute Mira', icon: <Icons.offline size={18} />, onSelect: noop },
                { label: 'Report', icon: <Icons.flag size={18} />, onSelect: noop },
              ]}
            />
          }
          likes={{ count: liked ? 3 : 2, pressed: liked, onToggle: () => setLiked((v) => !v) }}
          replies={{ count: thread.length, expanded: open, controls: 'g-mira-thread', onClick: () => setOpen((v) => !v) }}
        >
          {open && (
            <FeedReplies
              id="g-mira-thread"
              replies={thread}
              replyTo="Mira"
              value={reply}
              onChange={setReply}
              onSend={(text) => {
                setThread((t) => [...t, { id: `r${t.length + 1}`, name: 'Alex Rivera', text }])
                setReply('')
              }}
            />
          )}
        </FeedCard>
        <FeedCard {...SAM} layout="desktop" headingLevel={4} nameHref="#sam" onName={noop} />
        <FeedCard {...JONAS} layout="desktop" headingLevel={4} nameHref="#jonas" onName={noop} media={jonasRoute} />
        <span className={s.caption}>Signed out, its thread open: both figures, the replies read only</span>
        <FeedCard {...MIRA} layout="desktop" headingLevel={4} nameHref="#mira" onName={noop} likes={{ count: 4, readOnly: true }} replies={{ count: 1, readOnly: true }}>
          <FeedReplies readOnly replies={[{ id: 'r1', name: 'Sam Lee', text: 'Dry at last. Same loop tomorrow?' }]} />
        </FeedCard>
      </div>
    </div>
  )
}

export function Section() {
  return (
    <>
      <Group title="FeedCard" note="What a friend logged, on each tracker's tint; notes attached to their tracker; likes and replies (read only, as figures, signed out). Never a score.">
        <Feed />
      </Group>

      <Group title="Standings" note="D13 on the challenge page; compact in the desktop Home rail. Your row is on the tint with aria-current.">
        <div className={s.columns}>
          <div className={s.phone}>
            <div className={s.sheet} data-label="brick">
              <h4 className={s.sheetTitle}>Standings</h4>
              <Standings color="brick" rows={STANDINGS} unit="km" ariaLabel="Standings, total km" />
              <p className={s.sheetNote}>Totals in km, from each person’s tracker for this challenge.</p>
            </div>
          </div>
          <div className={s.rail} data-label="brick">
            <Card as="section" aria-labelledby="g-ak">
              <div className={s.railHead}>
                <span className={s.trophy} aria-hidden="true">
                  <Icon.trophy />
                </span>
                <span>
                  <h4 id="g-ak" className={s.railTitle}>
                    Autumn kilometres
                  </h4>
                  <span className={s.railMeta}>Public challenge · 13 days left</span>
                </span>
              </div>
              <Standings color="brick" compact rows={STANDINGS.slice(0, 3)} unit="km" ariaLabel="Top three" />
              <p className={s.railNote}>4.4 km to 2nd. Tonight’s run counts.</p>
            </Card>
          </div>
          <div className={s.rail}>
            <Card title="Read every day" headingLevel={4} pad="list">
              <Standings
                color="mustard"
                rows={[
                  { id: 'sl', rank: 1, name: 'Sam Lee', value: '18', fraction: 1 },
                  { id: 'me', rank: 2, name: 'You', value: '17', fraction: 0.94, you: true },
                  { id: 'mo', rank: 3, name: 'Mira Okafor', value: '12', fraction: 0.67 },
                ]}
                unit="days"
                ariaLabel="Standings, days read"
              />
            </Card>
          </div>
        </div>
      </Group>

      <Group title="LevelCard" note="D16. The bar is the only ink. With href it is a link to achievements; with only onOpen, a button.">
        <div className={s.levels}>
          <div className={s.pageBg}>
            <LevelCard level={9} title="Committed" xpToNext={340} nextLevel={10} progress={0.62} note="23 days checked in" />
          </div>
          <div className={s.pageBg}>
            <LevelCard level={14} title="Dedicated" xpToNext={1240} nextLevel={15} progress={0.18} note="12 badges" href="#achievements" onOpen={noop} />
          </div>
          <div className={s.pageBg}>
            <LevelCard level={1} title="Sprout" xpToNext={100} nextLevel={2} progress={0} note="Log anything to start" />
          </div>
          <div className={s.pageBg}>
            <LevelCard level={4} title="Seedling" xpToNext={260} nextLevel={5} progress={0.4} note="Opens achievements (a button)" onOpen={noop} />
          </div>
        </div>
      </Group>
    </>
  )
}
