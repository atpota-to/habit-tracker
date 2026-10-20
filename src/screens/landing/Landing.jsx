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
// The sample is drawn at the Sunday evening on or before the visit
// (landingModel), so it is a whole week on any day. Its pieces sit under one
// (visually hidden) "A sample week" heading, a level below the page's own
// sections. An OAuth error returns here (the backend sends every failure to
// the bare origin), so useAuth().authError is said at the top in the
// sign-in's words. The tab reads "[App name] · Check in once or twice a day".
// A visitor sent here from a shared link's sign-in ("What is [App name]?",
// location state `from`) keeps it: Sign in and Create an account carry it
// on, so OAuth still returns to the link (screens/auth/SignIn.jsx).
//
// No route of its own: the root's gate draws it at / while nobody is signed
// in (app/AppRoot.jsx). Its main is data-screen="landing", in the signed-out
// shell (data-shell="signin"), so the harness tells it from the sign-in page.
import { useId, useMemo, useRef, useState } from 'react'
import { Link, useLocation } from 'react-router-dom'
import {
  AlertIcon,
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
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { landingModel } from '../../utils/landingModel.js'
import { landingMoment } from '../../utils/landingSample.js'
import { dayKey } from '../../utils/dates.js'
import Brand, { APP_NAME } from '../auth/Brand.jsx'
import { returnPathFor, signInErrorWords } from '../auth/authWords.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import DataLevels from './DataLevels.jsx'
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
 * `from` is the shared link the visitor came from ('/' with none): both
 * pages return there after OAuth.
 */
function WayIn({ size = 'lg', quiet = false, from = '/', className }) {
  return (
    <div className={[s.wayIn, className].filter(Boolean).join(' ')}>
      <Button variant={quiet ? 'text' : 'secondary'} size={size} href={CREATE} linkAs={Link} state={{ from }} className={s.create}>
        Create an account
      </Button>
      <Button variant={quiet ? 'outline' : 'primary'} size={size} href={SIGN_IN} linkAs={Link} state={{ from }} className={s.signIn}>
        Sign in
      </Button>
    </div>
  )
}

/**
 * The Mood card (D2): five answers that work here (the sample note above
 * says nothing is saved), and the undo strip's words after one ("Mood:
 * Good", Undo). Undo puts focus back on the answers, so it is never lost.
 */
function MoodCard({ mood, phone, cardRef }) {
  const [value, setValue] = useState(null)
  const word = value != null ? mood.options.find((o) => o.value === value)?.label : null
  const undo = () => {
    const card = cardRef.current
    const radio = card?.querySelector('[role="radio"][aria-checked="true"]') || card?.querySelector('[role="radio"]')
    radio?.focus()
    setValue(null)
  }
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
        hint={phone ? 'Tap an answer.' : 'Pick an answer.'}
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
          {word ? `Mood: ${word}` : ''}
        </p>
        {word && (
          <Button variant="text" size="sm" onClick={undo}>
            Undo
          </Button>
        )}
      </div>
    </div>
  )
}

export default function Landing() {
  useRouteFocus()
  useDocumentTitle(`${APP_NAME} · Check in once or twice a day`)
  const titleId = useId()
  const phone = useIsMobile()
  const { authError } = useAuth()
  const errorWords = signInErrorWords(authError)
  // The shared link a sign-in sent the visitor here from, if any.
  const from = returnPathFor(useLocation().state?.from)
  const now = useMinute()
  // The sample is drawn at the Sunday evening on or before now, so it only
  // changes when a new week begins.
  const week = dayKey(landingMoment(now))
  const model = useMemo(() => landingModel(now), [week]) // eslint-disable-line react-hooks/exhaustive-deps
  const cardRef = useRef(null)

  const tryCard = () => {
    const card = cardRef.current
    if (!card) return
    const still = typeof window !== 'undefined' && window.matchMedia?.('(prefers-reduced-motion: reduce)').matches
    card.scrollIntoView({ block: 'center', behavior: still ? 'auto' : 'smooth' })
    card.querySelector('[data-question]')?.focus({ preventScroll: true })
  }

  const tiles = phone ? model.tiles.slice(0, 5) : model.tiles
  const h = model.hero

  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name="landing" labelledBy={titleId} className={s.screen}>
        <header className={s.top}>
          <Brand />
          {!phone && <WayIn size="sm" quiet from={from} className={s.topWay} />}
        </header>

        <div className={s.page}>
          {errorWords && (
            <p className={s.alert} role="alert">
              <AlertIcon />
              <span>{errorWords}</span>
            </p>
          )}
          <div className={s.hero}>
            <div className={s.heroText}>
              <h1 id={titleId} className={s.title}>
                Check in once or twice a day. Track anything.
              </h1>
              <p className={s.lede}>Your data lives in your own account.</p>
              {!phone && <WayIn from={from} />}
              <p className={s.small}>Sign in with Bluesky, or any account on the AT Protocol.</p>
            </div>
            <div className={s.heroSample}>
              <h2 className="sr">A sample week</h2>
              <p className={s.sampleNote}>
                <span className={s.sampleTag}>Sample</span> Someone’s week, on a Sunday evening. Nothing here is saved.
              </p>
              <CheckinHero
                name={h.name}
                headingLevel={3}
                remaining={h.remaining}
                line={phone ? h.line : h.lineDesktop}
                streak={h.streak}
                queue={h.queue}
                startLabel="Try a card"
                onStart={tryCard}
                layout={phone ? 'phone' : 'desktop'}
              />
            </div>
          </div>

          {!phone && (
            <Card as="div" title="This week" meta="the sample" headingLevel={3} className={s.week} pad="list">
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

          <section className={s.split}>
            <div className={s.words}>
              <h2 className={s.h2}>How a check-in works</h2>
              <p>
                A check-in gathers the trackers you want to be asked about, morning or evening or whenever, and goes through them one card at a time.
                A rating is five answers, an amount is one number, a workout can repeat last time. About two minutes, then you’re done.
              </p>
              <p>Every card has Back and Later, and a real no, like “No run today”, wherever no means something. You can change any answer at the end.</p>
            </div>
            <MoodCard mood={model.mood} phone={phone} cardRef={cardRef} />
          </section>

          <section className={s.split}>
            <div className={s.words}>
              <h2 className={s.h2}>Trackers without a check-in</h2>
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

          <section className={s.split}>
            <div className={s.words}>
              <h2 className={s.h2}>Friends and challenges</h2>
              <p>Follow friends to see their check-ins: what they logged, never a score. Groups run challenges, and a challenge names ranks, not people.</p>
            </div>
            <Card as="div" title={model.challenge.name} meta={model.challenge.meta} headingLevel={3} className={s.challenge}>
              <Standings rows={model.challenge.rows} color={model.challenge.color} unit={model.challenge.unit} ariaLabel={`${model.challenge.name} standings`} />
              <p className={s.rankLine}>{model.challenge.line}</p>
            </Card>
          </section>

          <section className={s.data}>
            <h2 className={s.h2}>How your data works</h2>
            <p className={s.dataLede}>
              Your account lives on a host you choose: Bluesky runs one, so do others, and you can run your own. Every tracker and every entry is a
              record in that account, readable by any app on the AT Protocol, and it moves with you if you change hosts.
            </p>
            <DataLevels layout="landing" />
          </section>

          {!phone && (
            <section className={s.end}>
              <h2 className={s.h2}>Start with what you already keep track of</h2>
              <p>Pick a few things, say when to check in, and that’s it. You can change any of it later.</p>
              <div className={s.wayIn}>
                <Button variant="outline" href={CREATE} linkAs={Link} state={{ from }}>
                  Create an account
                </Button>
                <Button variant="outline" href={SIGN_IN} linkAs={Link} state={{ from }}>
                  Sign in
                </Button>
              </div>
            </section>
          )}
        </div>

        {phone && (
          <div className={s.foot}>
            <WayIn from={from} />
          </div>
        )}
      </Screen>
    </div>
  )
}
