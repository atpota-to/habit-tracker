// The landing (plan P6.1, recut as a board in P7.5): what a stranger sees at
// / while signed out. The app explains itself by showing itself: the page is
// one board, the headline its first tile (on the check-in ink, with the way
// in on desktop), then a sample week's tiles drawn by the real primitives
// over the store's own record shapes (utils/landingModel.js over
// utils/landingSample.js#buildLandingWeek, run through the board's own tile
// model), one of each way of keeping track, and a challenge's standings.
// The headline's tile says in a second line whose the data is
// (landingFeatures.js#HERO_SUB_LINES, two sentences that break only
// between them). Under the board, three sections: "What else
// it does" (Features.jsx: trackers that log themselves, challenges and
// groups as cards with a sample each, then four shorter items), how your
// data works on the AT Protocol (your account's host, Public, Off your
// profile, a private space with SPACE_COPY.notEncrypted), then that an app
// for iPhone and iPad is coming and what it adds (IosSoon.jsx). The last two
// are a heading and its lede beside a list of rows (WordRows.jsx). Sign in
// and Create an account are the way in: a sticky foot on a phone, the header
// and the headline's tile on desktop.
//
// The sample is drawn at the Sunday evening on or before the visit
// (landingModel), so it is a whole week on any day. Its tiles sit under one
// (visually hidden) "A sample week" heading, and a line under the board says
// it is a sample.
//
// Six of the tiles take a press (hooks/useLandingPlay.js over
// utils/landingPlay.js): tonight's check-in is still to come in the sample,
// so a press answers it. Run logs the run its dashed bar leaves room for
// (and the challenge's standings count it), Water adds a glass, Stretch
// fills today's box, Mood rates today, Kitchen reno ticks its next step, and
// Reading's clock, running when the page opens, stops and starts. Each press
// is an entry in the sample run through the board's own tile model, so what
// moves is what the app would draw; nothing is saved, and the line under the
// board says so. A pressed tile is one button (the Tile's title, its hit area
// the whole tile), so Water's plus is a drawing, not a second control; what a
// press changed is said in a polite status. Nothing on the page opens a
// tracker. An OAuth error returns here (the backend sends every
// failure to the bare origin), so useAuth().authError is said at the top in
// the sign-in's words. The tab reads "Ethogram · Track anything in your
// life". A visitor sent here from a shared link's sign-in ("What is
// Ethogram?", location state `from`) keeps it: Sign in and Create an account
// carry it on, so OAuth still returns to the link (screens/auth/SignIn.jsx).
//
// No route of its own: the root's gate draws it at / while nobody is signed
// in (app/AppRoot.jsx). Its main is data-screen="landing", in the signed-out
// shell (data-shell="signin"), so the harness tells it from the sign-in page.
import { Fragment, useId, useMemo } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { AlertIcon, Button, Card, DayBoxes, HBar, Icons, MiniBars, MiniLine, Ring, ScrollFoot, Standings, Tick, Tile, TileQuote, TileSession, TrendLine } from '../../ui'
import SkipLink from '../../app/SkipLink.jsx'
import { Screen } from '../../app/Screen.jsx'
import { useRouteFocus } from '../../app/useRouteFocus.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useIsMobile } from '../../hooks/useIsMobile.js'
import { useMinute } from '../../hooks/useMinute.js'
import { useLandingPlay } from '../../hooks/useLandingPlay.js'
import { landingModel } from '../../utils/landingModel.js'
import { landingMoment } from '../../utils/landingSample.js'
import { dayKey } from '../../utils/dates.js'
import Brand, { APP_NAME } from '../auth/Brand.jsx'
import { returnPathFor, signInErrorWords } from '../auth/authWords.js'
import { useDocumentTitle } from '../../hooks/useDocumentTitle.js'
import { FEATURES_TITLE, HERO_SUB_LINES } from '../../utils/landingFeatures.js'
import DataLevels from './DataLevels.jsx'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import Features from './Features.jsx'
import IosSoon from './IosSoon.jsx'
import InvitedBy from '../invite/InvitedBy.jsx'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../../constants/legalFacts.js'
import { NEWS_PATH } from '../../constants/news.js'
import s from './Landing.module.css'

const SIGN_IN = '/sign-in'
const CREATE = '/create-account'

// On a phone the board stops after six tiles, so the challenge and the data
// section are a short scroll away.
const PHONE_TILES = 6

function Chart({ model, phone, wide, plus }) {
  const c = model.chart
  if (!c) return null
  const labels = phone ? c.labels : undefined
  switch (model.kind) {
    case 'bars':
      return <MiniBars {...c} labels={labels} height={wide ? 72 : 52} />
    case 'ring': {
      const ring = <Ring value={c.value} max={c.max} size={phone ? 80 : 84} label={c.label} />
      // A counter's plus, where the board draws it. Here the whole tile is
      // the button, so this one is a drawing of it.
      return plus ? (
        <span className={s.counter}>
          {ring}
          <span className={s.plus} aria-hidden="true">
            <Icons.plus size={20} />
          </span>
        </span>
      ) : (
        ring
      )
    }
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

/** The reading tile's line: the clock while it runs (a timer, not read out each second), else today's time. */
function ClockLine({ clock }) {
  if (!clock.running) return clock.text
  return (
    <span role="timer" className={s.clock}>
      <span aria-hidden="true">{clock.text}</span>
      <span className="sr">{clock.spoken}</span>
    </span>
  )
}

/**
 * One sample tile, drawn as the board draws it (screens/trackers/BoardTile),
 * with nothing to open. With `press` (utils/landingPlay.js) the tile is one
 * button, named by it; `clock` is the reading tile's line.
 */
function SampleTile({ tracker, model, press, clock, onPress, phone }) {
  const wide = phone && (model.kind === 'bars' || model.kind === 'line')
  const row = phone && model.kind === 'bars'
  const half = phone && !wide
  const compact = half && model.compact
  const meta = half ? '' : phone ? model.meta : model.metaShort || model.meta
  const note = clock ? <ClockLine clock={clock} /> : (phone ? model.note : (model.deskNote ?? model.note)) || undefined
  return (
    <Tile
      color={tracker.value.color || 'grey'}
      mark={<TrackerGlyph tracker={tracker} size={14} />}
      title={tracker.value.name}
      offProfile={tracker.value.visibility !== 'public'}
      meta={meta || undefined}
      value={(compact ? compact.value : model.value) || undefined}
      unit={(compact ? compact.unit : model.unit) || undefined}
      valueSize={row ? 'xl' : model.kind === 'boxes' ? 'lg' : model.value && model.value.length > 6 ? 'sm' : 'md'}
      note={note}
      caption={(compact ? compact.caption : model.caption) || undefined}
      size={phone ? (wide && !row ? 'auto' : 'md') : 'lg'}
      span={wide ? 2 : 1}
      layout={row ? 'row' : 'column'}
      onSelect={press ? () => onPress(press.key) : undefined}
      linkLabel={press?.label}
      pressed={press?.pressed}
      className={press ? s.play : undefined}
      data-play={press?.key}
    >
      {!compact && <Chart model={model} phone={phone} wide={row} plus={!!press} />}
    </Tile>
  )
}

/**
 * The way in: Sign in and Create an account. `quiet` is the desktop header's
 * pair (outline and text), so the headline's Sign in stays the one solid
 * button; `onDark` is the pair on the headline's tile (the check-in ink).
 * `from` is the shared link the visitor came from ('/' with none): both
 * pages return there after OAuth.
 */
function WayIn({ size = 'lg', quiet = false, onDark = false, from = '/', className }) {
  return (
    <div className={[s.wayIn, className].filter(Boolean).join(' ')}>
      <Button variant={quiet ? 'text' : 'secondary'} size={size} href={CREATE} linkAs={Link} state={{ from }} className={s.create}>
        Create an account
      </Button>
      <Button variant={quiet ? 'outline' : onDark ? 'on-dark' : 'primary'} size={size} href={SIGN_IN} linkAs={Link} state={{ from }} className={s.signIn}>
        Sign in
      </Button>
    </div>
  )
}

export default function Landing() {
  useRouteFocus()
  useDocumentTitle(`${APP_NAME} · Track anything in your life`)
  const titleId = useId()
  const featuresId = useId()
  const dataId = useId()
  const iosId = useId()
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
  // The sample as the visitor has pressed it: nothing is saved anywhere.
  const played = useLandingPlay(model)

  const tiles = phone ? played.tiles.slice(0, PHONE_TILES) : played.tiles
  // On desktop the challenge takes the board's last two-by-two, beside the last two tiles.
  const before = phone ? tiles : tiles.slice(0, -2)
  const after = phone ? [] : tiles.slice(-2)
  const ch = played.challenge

  return (
    <div className={s.frame} data-shell="signin">
      <SkipLink />
      <Screen name="landing" labelledBy={titleId} className={s.screen}>
        <header className={s.top}>
          <Brand hidden={false} />
          {!phone && <WayIn size="sm" quiet from={from} className={s.topWay} />}
        </header>

        <div className={s.page}>
          {errorWords && (
            <p className={s.alert} role="alert">
              <AlertIcon />
              <span>{errorWords}</span>
            </p>
          )}

          <div className={s.week}>
            <div className={s.board}>
              <div className={s.hero} data-surface="dark">
                <div className={s.heroHead}>
                  <InvitedBy />
                  <h1 id={titleId} className={s.title}>
                    Track anything in your life, alone or with friends.
                  </h1>
                  <p className={s.sub}>
                    {HERO_SUB_LINES.map((line, i) => (
                      <Fragment key={line}>
                        {i > 0 && ' '}
                        <span className={s.subLine}>{line}</span>
                      </Fragment>
                    ))}
                  </p>
                </div>
                <div className={s.heroFoot}>
                  {!phone && <WayIn onDark from={from} />}
                  <p className={s.small}>Sign in with Bluesky, or any Atmosphere account.</p>
                </div>
              </div>
              <h2 className="sr">A sample week</h2>
              {before.map(({ tracker, model: tm, press, clock }) => (
                <SampleTile key={tracker.uri} tracker={tracker} model={tm} press={press} clock={clock} onPress={played.press} phone={phone} />
              ))}
              <Card title={ch.name} meta={ch.meta} headingLevel={3} className={s.challenge}>
                <Standings rows={ch.rows} color={ch.color} unit={ch.unit} ariaLabel={`${ch.name} standings`} />
                <Tick as="p" className={s.rankLine}>
                  {ch.line}
                </Tick>
              </Card>
              {after.map(({ tracker, model: tm, press, clock }) => (
                <SampleTile key={tracker.uri} tracker={tracker} model={tm} press={press} clock={clock} onPress={played.press} phone={phone} />
              ))}
            </div>
            <p className={s.sampleNote}>
              <span className={s.sampleTag}>Sample</span> Someone’s week, on a Sunday evening. Press a tile to try it: nothing is saved.
            </p>
            {/* What a press changed, for a reader who can't see the tile move (WCAG 4.1.3). */}
            <p className="sr" role="status">
              {played.said.words && <span key={played.said.n}>{played.said.words}</span>}
            </p>
          </div>

          <section className={s.section} aria-labelledby={featuresId}>
            <h2 id={featuresId} className={s.h2}>
              {FEATURES_TITLE}
            </h2>
            <Features titleId={featuresId} />
          </section>

          <section className={s.split} aria-labelledby={dataId}>
            <div className={s.splitHead}>
              <h2 id={dataId} className={s.h2}>
                How your data works
              </h2>
              <p className={s.lede}>
                Your account lives on a host you choose: Bluesky runs one, so do others, and you can run your own. Every tracker and every entry is a
                record in that account, readable by any app in the Atmosphere, and it moves with you if you change hosts.
              </p>
            </div>
            <DataLevels className={s.panel} />
          </section>

          <section className={s.split} aria-labelledby={iosId}>
            <div className={s.splitHead}>
              <h2 id={iosId} className={s.h2}>
                Coming soon to iPhone and iPad
              </h2>
              <p className={s.lede}>
                An app for iPhone and iPad is on its way to the App Store. It uses the same account and the same trackers, and adds a few things a
                website can’t do.
              </p>
            </div>
            <IosSoon className={s.panel} />
          </section>

          <nav className={s.legal} aria-label="More">
            <Link to={NEWS_PATH}>Updates</Link>
            <span aria-hidden="true">·</span>
            <Link to={PRIVACY_PATH}>Privacy policy</Link>
            <span aria-hidden="true">·</span>
            <Link to={TERMS_PATH}>Terms of use</Link>
            <span aria-hidden="true">·</span>
            <Link to={CONTACT_PATH}>Contact</Link>
          </nav>
        </div>

        {phone && (
          <ScrollFoot className={s.foot}>
            <WayIn from={from} />
          </ScrollFoot>
        )}
      </Screen>
    </div>
  )
}
