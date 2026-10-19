// The landing (plan P6.1): what a stranger sees at / while signed out. The
// app explains itself by showing itself: one plain sentence, then a sample
// week drawn by the real primitives over the store's own record shapes
// (utils/landingModel.js over utils/landingSample.js#buildLandingWeek, run
// through Home's and the board's own models): tonight's check-in hero
// ("6 to go"), a Mood card whose answers work here without saving anything,
// the board's tiles (phone) or the week's ledger (desktop), a challenge's
// standings. Then short, honest sections: how a check-in works, trackers
// without a check-in (D-15), friends and challenges, and how your data works
// on the AT Protocol (your account's host, Public, Off your profile, a private
// space with SPACE_COPY.notEncrypted). Sign in and Create an account are the
// way in: a sticky foot on a phone, the header and the hero on desktop.
//
// No route of its own: the root's gate draws it at / while nobody is signed
// in (app/AppRoot.jsx), so the main keeps the signed-out entry's screen key,
// "sign-in" (the preview harness's contract), with data-view="landing".
import { useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import {
  Board,
  Button,
  Card,
  CheckinCard,
  CheckinHero,
  DayBoxes,
  HBar,
  Icons,
  Ledger,
  MiniBars,
  MiniLine,
  RatingInput,
  Ring,
  Standings,
  Tile,
  TileQuote,
  TileSession,
  TrendLine,
} from '../../ui'
import SkipLink from '../../app/SkipLink.jsx'
import { Screen } from '../../app/Screen.jsx'
import { useRouteFocus } from '../../app/useRouteFocus.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { landingModel } from '../../utils/landingModel.js'
import { dayKey } from '../../utils/dates.js'
import Brand from '../auth/Brand.jsx'
import s from './Landing.module.css'

const SIGN_IN = '/sign-in'
const CREATE = '/create-account'

function Chart({ model, phone, wide }) {
  const c = model.chart
  if (!c) return null
  const labels = phone ? c.labels : undefined
  switch (model.kind) {
    case 'bars':
      return <MiniBars {...c} labels={labels} height={wide ? 72 : 52} />
    case 'ring':
      return <Ring value={c.value} max={c.max} size={phone ? 80 : 84} label={c.label} />
    case 'boxes':
      return <DayBoxes days={c.days} size={phone ? 'sm' : 'md'} />
    case 'steps':
      return <DayBoxes days={c.days} columns={c.columns} size="sm" noun="steps" />
    case 'line':
      return <MiniLine {...c} labels={labels} height={phone ? 56 : 70} />
    case 'trend':
      return <TrendLine values={c.values} format={c.format} label={c.label} />
    case 'split':
      return <HBar segments={c.segments} label={c.label} />
    case 'session':
      return <TileSession when={c.when} rows={c.rows} />
    case 'quote':
      return <TileQuote text={c.text} when={c.when} />
    default:
      return null
  }
}

/** One sample tile, drawn as the board draws it (screens/trackers/BoardTile), with nothing to open. */
function SampleTile({ tracker, model, phone }) {
  const wide = phone && (model.kind === 'bars' || model.kind === 'line')
  const row = phone && model.kind === 'bars'
  const half = phone && !wide
  const compact = half && model.compact
  const meta = half ? '' : phone ? model.meta : model.metaShort || model.meta
  return (
    <Tile
      as="li"
      color={tracker.value.color || 'grey'}
      title={tracker.value.name}
      offProfile={tracker.value.visibility !== 'public'}
      meta={meta || undefined}
      value={(compact ? compact.value : model.value) || undefined}
      unit={(compact ? compact.unit : model.unit) || undefined}
      valueSize={row ? 'xl' : model.kind === 'boxes' ? 'lg' : model.value && model.value.length > 6 ? 'sm' : 'md'}
      note={(phone ? model.note : (model.deskNote ?? model.note)) || undefined}
      caption={(compact ? compact.caption : model.caption) || undefined}
      size={phone ? (wide && !row ? 'auto' : 'md') : 'lg'}
      span={wide ? 2 : 1}
      layout={row ? 'row' : 'column'}
    >
      {!compact && <Chart model={model} phone={phone} wide={row} />}
    </Tile>
  )
}

/**
 * The way in: Sign in and Create an account. `quiet` is the desktop header's
 * pair (outline and text), so the hero's Sign in stays the one ink button.
 */
function WayIn({ size = 'lg', quiet = false, className }) {
  return (
    <div className={[s.wayIn, className].filter(Boolean).join(' ')}>
      <Button variant={quiet ? 'text' : 'secondary'} size={size} href={CREATE} linkAs={Link} state={{ from: '/' }}>
        Create an account
      </Button>
      <Button variant={quiet ? 'outline' : 'primary'} size={size} href={SIGN_IN} linkAs={Link} className={s.signIn}>
        Sign in
      </Button>
    </div>
  )
}

/** The Mood card (D2): five answers that work here and save nothing. */
function MoodCard({ mood, phone, cardRef }) {
  const [value, setValue] = useState(null)
  const word = value != null ? mood.options.find((o) => o.value === value)?.label : null
  return (
    <div className={s.cardStage}>
      <CheckinCard
        ref={cardRef}
        headingLevel={3}
        color={mood.color}
        icon={<Icons.mood />}
        name={mood.name}
        offProfile={mood.offProfile}
        question={mood.question}
        hint="Tap an answer. Here it saves nothing."
        layout="phone"
        context={
          <MiniLine
            values={mood.values}
            pending={value == null}
            tone="solid"
            labels={mood.labels}
            longLabels={mood.longLabels}
            label={mood.chartLabel}
          />
        }
      >
        {({ questionId, hintId }) => (
          <RatingInput
            options={mood.options}
            value={value}
            onChange={setValue}
            labelledBy={questionId}
            describedBy={hintId}
            layout={phone ? 'phone' : 'desktop'}
          />
        )}
      </CheckinCard>
      <div className={s.cardAfter}>
        <p role="status" className={s.cardStatus}>
          {word ? `Mood: ${word}. In the app it’s saved to your account, and the next card slides in.` : ''}
        </p>
        {word && (
          <Button variant="text" size="sm" onClick={() => setValue(null)}>
            Undo
          </Button>
        )}
      </div>
    </div>
  )
}

const DATA_WORDS = [
  {
    id: 'public',
    icon: <Icons.globe size={20} />,
    word: 'Public',
    text: 'On your profile and in friends’ feeds, like a Bluesky post.',
  },
  {
    id: 'off',
    icon: <Icons.eyeOff size={20} />,
    word: 'Off your profile',
    text: 'Kept off feeds and your profile here. The record can still be looked up, like an unlisted link. New trackers start here.',
  },
  {
    id: 'space',
    icon: <Icons.lock size={20} />,
    word: 'A private space',
    text: 'Only the people in it can ask for it.',
    more: SPACE_COPY.notEncrypted,
  },
]

export default function Landing() {
  useRouteFocus()
  const titleId = useId()
  const phone = useIsMobile()
  const now = useMinute()
  const minute = `${dayKey(now)} ${now.getHours()}:${now.getMinutes()}`
  // One model a minute: the sample's today fills in as the clock passes.
  const model = useMemo(() => landingModel(now), [minute])
  const cardRef = useRef(null)

  const tryCard = () => {
    const card = cardRef.current
    if (!card) return
    card.scrollIntoView({ block: 'center', behavior: 'smooth' })
    card.querySelector('[data-question]')?.focus({ preventScroll: true })
  }

  const tiles = phone ? model.tiles.slice(0, 5) : model.tiles
  const h = model.hero

  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name="sign-in" labelledBy={titleId} className={s.screen} data-view="landing">
        <header className={s.top}>
          <Brand />
          {!phone && <WayIn size="sm" quiet className={s.topWay} />}
        </header>

        <div className={s.page}>
          <section className={s.hero} aria-labelledby={titleId}>
            <div className={s.heroText}>
              <h1 id={titleId} className={s.title}>
                Check in once or twice a day. Track anything.
              </h1>
              <p className={s.lede}>Your data lives in your own account.</p>
              {!phone && <WayIn />}
              <p className={s.small}>Sign in with Bluesky, or any account on the AT Protocol.</p>
            </div>
            <div className={s.heroSample}>
              <p className={s.sampleNote}>
                <span className={s.sampleTag}>Sample</span> A week of someone’s trackers. Nothing here is saved.
              </p>
              <CheckinHero
                name={h.name}
                headingLevel={2}
                remaining={h.remaining}
                line={phone ? h.line : h.lineDesktop}
                streak={h.streak}
                queue={h.queue}
                startLabel="Try a card"
                onStart={tryCard}
                layout={phone ? 'phone' : 'desktop'}
              />
            </div>
          </section>

          {!phone && (
            <Card title="This week" meta="the sample" className={s.week} pad="list">
              <Ledger
                caption={model.ledger.caption}
                days={model.ledger.days}
                groups={model.ledger.groups}
                footnote={model.ledger.footnote}
                footnoteKind={model.ledger.footnoteKind}
                words={model.ledger.words}
                scrollLabel="This week, scrolls sideways"
              />
            </Card>
          )}

          <section className={s.split} aria-labelledby={`${titleId}-how`}>
            <div className={s.words}>
              <h2 id={`${titleId}-how`} className={s.h2}>
                How a check-in works
              </h2>
              <p>
                A check-in gathers the trackers you want to be asked about, morning or evening or whenever, and goes through them one card at a time.
                A rating is five answers, an amount is one number, a workout can repeat last time. About two minutes, then you’re done.
              </p>
              <p>Every card has Back and Later, and a real no, like “No run today”, wherever no means something. You can change any answer at the end.</p>
            </div>
            <MoodCard mood={model.mood} phone={phone} cardRef={cardRef} />
          </section>

          <section className={s.split} aria-labelledby={`${titleId}-trackers`}>
            <div className={s.words}>
              <h2 id={`${titleId}-trackers`} className={s.h2}>
                Trackers without a check-in
              </h2>
              <p>
                The check-in is optional. Every tracker also logs in one tap from Trackers, and its own page logs any day with an exact value, edits
                its history and changes every setting.
              </p>
            </div>
            <Board label="A sample board" className={s.board} min={phone ? 150 : 200}>
              {tiles.map(({ tracker, model: tm }) => (
                <SampleTile key={tracker.uri} tracker={tracker} model={tm} phone={phone} />
              ))}
            </Board>
          </section>

          <section className={s.split} aria-labelledby={`${titleId}-friends`}>
            <div className={s.words}>
              <h2 id={`${titleId}-friends`} className={s.h2}>
                Friends and challenges
              </h2>
              <p>Follow friends to see their check-ins: what they logged, never a score. Groups run challenges, and a challenge names ranks, not people.</p>
            </div>
            <Card title={model.challenge.name} meta={model.challenge.meta} headingLevel={3} className={s.challenge}>
              <Standings rows={model.challenge.rows} color={model.challenge.color} unit={model.challenge.unit} ariaLabel={`${model.challenge.name} standings`} />
              <p className={s.rankLine}>{model.challenge.line}</p>
            </Card>
          </section>

          <section className={s.data} aria-labelledby={`${titleId}-data`}>
            <h2 id={`${titleId}-data`} className={s.h2}>
              How your data works
            </h2>
            <p className={s.dataLede}>
              Your account lives on a host you choose, called a PDS: Bluesky runs one, so do others, and you can run your own. Every tracker and every
              entry is a record in that account, readable by any app on the AT Protocol, and it moves with you if you change hosts.
            </p>
            <dl className={s.levels}>
              {DATA_WORDS.map((d) => (
                <div key={d.id} className={s.level}>
                  <dt>
                    <span className={s.levelIcon} aria-hidden="true">
                      {d.icon}
                    </span>
                    {d.word}
                  </dt>
                  <dd>
                    {d.text}
                    {d.more && <span className={s.more}>{d.more}</span>}
                  </dd>
                </div>
              ))}
            </dl>
          </section>

          {!phone && (
            <section className={s.end} aria-labelledby={`${titleId}-start`}>
              <h2 id={`${titleId}-start`} className={s.h2}>
                Start with what you already keep track of
              </h2>
              <p>Pick a few things, say when to check in, and that’s it. You can change any of it later.</p>
              <div className={s.wayIn}>
                <Button variant="outline" href={CREATE} linkAs={Link} state={{ from: '/' }}>
                  Create an account
                </Button>
                <Button variant="outline" href={SIGN_IN} linkAs={Link}>
                  Sign in
                </Button>
              </div>
            </section>
          )}
        </div>

        {phone && (
          <div className={s.foot}>
            <WayIn />
          </div>
        )}
      </Screen>
    </div>
  )
}
