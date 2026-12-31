// The landing (plan P6.1, recut as a board in P7.5): what a stranger sees at
// / while signed out. The app explains itself by showing itself: the page is
// one board, the headline its first tile (on the check-in ink, with the way
// in on desktop), then a sample week's tiles drawn by the real primitives
// over the store's own record shapes (utils/landingModel.js over
// utils/landingSample.js#buildLandingWeek, run through the board's own tile
// model), one of each way of keeping track, and a challenge's standings.
// Under the board, two sections of words: how your data works on the AT
// Protocol (your account's host, Public, Off your profile, a private space
// with SPACE_COPY.notEncrypted), then that an app for iPhone and iPad is
// coming and what it adds (IosSoon.jsx). Sign in and Create an account are the way
// in: a sticky foot on a phone, the header and the headline's tile on
// desktop.
//
// The sample is drawn at the Sunday evening on or before the visit
// (landingModel), so it is a whole week on any day. Its tiles sit under one
// (visually hidden) "A sample week" heading, and a line under the board says
// it is a sample. An OAuth error returns here (the backend sends every
// failure to the bare origin), so useAuth().authError is said at the top in
// the sign-in's words. The tab reads "Ethogram · Track anything in your
// life". A visitor sent here from a shared link's sign-in ("What is
// Ethogram?", location state `from`) keeps it: Sign in and Create an account
// carry it on, so OAuth still returns to the link (screens/auth/SignIn.jsx).
//
// No route of its own: the root's gate draws it at / while nobody is signed
// in (app/AppRoot.jsx). Its main is data-screen="landing", in the signed-out
// shell (data-shell="signin"), so the harness tells it from the sign-in page.
import { useId, useMemo } from 'react'
import { Link, useLocation } from 'react-router-dom'
import { AlertIcon, Button, Card, DayBoxes, HBar, MiniBars, MiniLine, Ring, ScrollFoot, Standings, Tile, TileQuote, TileSession, TrendLine } from '../../ui'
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
import IosSoon from './IosSoon.jsx'
import { CONTACT_PATH, PRIVACY_PATH, TERMS_PATH } from '../../constants/legal.js'
import s from './Landing.module.css'

const SIGN_IN = '/sign-in'
const CREATE = '/create-account'

// On a phone the board stops after six tiles, so the challenge and the data
// section are a short scroll away.
const PHONE_TILES = 6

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

  const tiles = phone ? model.tiles.slice(0, PHONE_TILES) : model.tiles
  // On desktop the challenge takes the board's last two-by-two, beside the last two tiles.
  const before = phone ? tiles : tiles.slice(0, -2)
  const after = phone ? [] : tiles.slice(-2)
  const ch = model.challenge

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

          <div className={s.week}>
            <div className={s.board}>
              <div className={s.hero} data-surface="dark">
                <h1 id={titleId} className={s.title}>
                  Track anything in your life, alone or with friends.
                </h1>
                <div className={s.heroFoot}>
                  {!phone && <WayIn onDark from={from} />}
                  <p className={s.small}>Sign in with Bluesky, or any Atmosphere account.</p>
                </div>
              </div>
              <h2 className="sr">A sample week</h2>
              {before.map(({ tracker, model: tm }) => (
                <SampleTile key={tracker.uri} tracker={tracker} model={tm} phone={phone} />
              ))}
              <Card title={ch.name} meta={ch.meta} headingLevel={3} className={s.challenge}>
                <Standings rows={ch.rows} color={ch.color} unit={ch.unit} ariaLabel={`${ch.name} standings`} />
                <p className={s.rankLine}>{ch.line}</p>
              </Card>
              {after.map(({ tracker, model: tm }) => (
                <SampleTile key={tracker.uri} tracker={tracker} model={tm} phone={phone} />
              ))}
            </div>
            <p className={s.sampleNote}>
              <span className={s.sampleTag}>Sample</span> Someone’s week, on a Sunday evening.
            </p>
          </div>

          <section className={s.data} aria-labelledby={dataId}>
            <h2 id={dataId} className={s.h2}>
              How your data works
            </h2>
            <p className={s.dataLede}>
              Your account lives on a host you choose: Bluesky runs one, so do others, and you can run your own. Every tracker and every entry is a
              record in that account, readable by any app in the Atmosphere, and it moves with you if you change hosts.
            </p>
            <DataLevels layout="landing" />
          </section>

          <section className={s.data} aria-labelledby={iosId}>
            <h2 id={iosId} className={s.h2}>
              Coming soon to iPhone and iPad
            </h2>
            <p className={s.dataLede}>
              An app for iPhone and iPad is on its way to the App Store. It uses the same account and the same trackers, and adds a few things a
              website can’t do.
            </p>
            <IosSoon layout="landing" />
          </section>

          <nav className={s.legal} aria-label="Legal">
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
