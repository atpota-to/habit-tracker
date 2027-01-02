// Private spaces (/settings/spaces; plan P6.10, data-map §6.12, docs/SPACES.md;
// not drawn: built from D16's rows and the settings pages' sections).
//
//   - Whether this account can use spaces. When it can't, which gate failed
//     in plain words (spaceStore's `reason`: 'backend', this app's server
//     hasn't turned them on, so only signing out and back in once it does
//     will help, and there is no Check again; 'pds', the account's server
//     doesn't offer them; null, the check had no answer), and Check again
//     (refreshSpaces with force), which says only what changed (a screen
//     reader hears the rest from the one live region at the root, which
//     stays mounted when the page swaps between Off and Ready). Off offers
//     no space, so it carries no privacy sentence;
//   - Just you: your personal space, made now on demand (ensurePersonalSpace)
//     when it doesn't exist yet, and the trackers kept in it, each opening
//     its page (the first few; the rest are in Trackers). New tracker opens
//     with this space already chosen (`?in=personal`). Under them, the forms
//     outside it whose private columns it keeps (D-26, P8.3: "Ride", "Heart
//     rate") or a workout's routes (D-28, P8.6: "Cycling", "Routes"), each
//     opening its tracker, and the head counts them ("1 tracker and 1
//     column", "Routes of 1 workout"). Last, the check-ins and boards kept in
//     it (D-50), each opening its own page;
//   - Circles (D-84): each one you're in, yours or someone else's, with its
//     members, opening its page; New circle;
//   - that spaces are new, where they work, and the not-encrypted sentence
//     verbatim, once (decision D-8: `SPACE_COPY.notEncrypted`, the one place).
//
// Making the space and re-checking are NET: offline the buttons are off and
// say why. spaceStore toasts its own failures. Opened from You or from
// Settings, its way back names which (hooks/useYouBack).
import { useId } from 'react'
import { Link } from 'react-router-dom'
import { Button, Empty, Icons, List, ListRow, Loading, PrivacyNote, RowIcon, Section, SkeletonRow, SubColumn } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { BOARD_PATH, NEW_GROUP_PATH, NEW_TRACKER_PATH, TRACKERS_PATH, checkinSetupPath, groupPagePath, trackerPath } from '../../app/nav.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useSpaceSettings } from '../../hooks/useSpaceSettings.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { boardName } from '../../utils/dashboard.js'
import { checkinTitle } from '../../utils/homeModel.js'
import { NAMELESS_CIRCLE } from '../../utils/groupKind.js'
import { groupRowWords } from '../../utils/spacesView.js'
import { TrackerGlyph } from '../shared/TrackerGlyph.jsx'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Spaces.module.css'

const SHOWN = 5

/** Check again; offline it is off and says why, unless the words above it already do. */
function CheckAgain({ m, saysOffline = false }) {
  return (
    <>
      <div className={s.actions}>
        <Button variant="secondary" size="sm" onClick={m.recheck} busy={m.checking} busyLabel="Checking" disabled={!m.online}>
          Check again
        </Button>
      </div>
      {!m.online && !saysOffline && <p className={s.line}>You’re offline. Checking needs a connection.</p>}
      <Said m={m} />
    </>
  )
}

/**
 * What a finished check found, where it was asked. Shown, not announced: the
 * root's live region says it (it stays mounted when Off and Ready swap).
 * Quiet words (the page itself changed) aren't shown at all.
 */
function Said({ m }) {
  const text = m.said.quiet ? '' : m.said.text
  return (
    <p className={s.said} aria-hidden="true">
      {text}
    </p>
  )
}

/**
 * The forms outside the space whose private columns it keeps (D-26, P8.3),
 * or a workout's routes (D-28, P8.6): a row each, by name, its columns under
 * it ("Heart rate", "Routes"), opening the tracker. Nothing when there are
 * none.
 */
function FormColumns({ forms = [] }) {
  if (!forms.length) return null
  const shown = forms.slice(0, SHOWN)
  const more = forms.length - shown.length
  return (
    <List label={forms.some((f) => f.routes) ? 'Columns and routes only you can open' : 'Columns only you can open'}>
      {shown.map((f) => (
        <ListRow
          key={f.uri}
          title={f.name}
          subtitle={f.subtitle}
          leading={<RowIcon color={colorIdOf(f.tracker)} icon={<TrackerGlyph tracker={f.tracker} size={20} />} />}
          href={trackerPath(f.uri)}
          linkAs={Link}
        />
      ))}
      {more > 0 && <ListRow title={`${more} more`} subtitle="In Trackers" href={TRACKERS_PATH} linkAs={Link} />}
    </List>
  )
}

/** The check-ins and boards kept in it (D-50), each opening its own page. */
function KeptToo({ checkins = [], boards = [] }) {
  if (!checkins.length && !boards.length) return null
  return (
    <List label="Check-ins and boards only you can open">
      {checkins.map((c) => (
        <ListRow key={c.id} title={checkinTitle(c)} leading={<RowIcon tone="neutral" icon={<Icons.check size={18} />} />} href={checkinSetupPath(c.id)} linkAs={Link} />
      ))}
      {boards.map((d) => (
        <ListRow key={d.uri} title={boardName(d)} subtitle="Board" leading={<RowIcon tone="neutral" icon={<Icons.count size={18} />} />} href={`${BOARD_PATH}?board=${encodeURIComponent(d.rkey)}`} linkAs={Link} />
      ))}
    </List>
  )
}

function JustYou({ m }) {
  const { personal } = m
  const shown = personal.trackers.slice(0, SHOWN)
  const more = personal.trackers.length - shown.length
  let body
  if (!personal.exists) {
    body = (
      <>
        <p className={s.line}>It’s made the first time something is kept in it, or now.</p>
        <div className={s.actions}>
          <Button variant="secondary" size="sm" onClick={m.makePersonal} busy={m.making} busyLabel="Making it" disabled={!m.online}>
            Make it now
          </Button>
        </div>
        {!m.online && <p className={s.line}>You’re offline. Making it needs a connection.</p>}
      </>
    )
  } else if (!shown.length) {
    body = (
      <>
        <div className={s.actions}>
          <Button variant="secondary" size="sm" href={`${NEW_TRACKER_PATH}?in=personal`} linkAs={Link} icon={<Icons.plus size={18} />}>
            New tracker
          </Button>
        </div>
        <FormColumns forms={personal.forms} />
        <KeptToo checkins={personal.checkins} boards={personal.boards} />
      </>
    )
  } else {
    body = (
      <List label="Trackers only you can open">
        {shown.map((t) => (
          <ListRow
            key={t.uri}
            title={t.value?.name || 'Untitled'}
            subtitle={t.value?.archivedAt ? 'Archived' : undefined}
            leading={<RowIcon color={colorIdOf(t)} icon={<TrackerGlyph tracker={t} size={20} />} />}
            href={trackerPath(t.uri)}
            linkAs={Link}
          />
        ))}
        {more > 0 && <ListRow title={`${more} more`} subtitle="In Trackers" href={TRACKERS_PATH} linkAs={Link} />}
      </List>
    )
    body = (
      <>
        {body}
        <FormColumns forms={personal.forms} />
        <KeptToo checkins={personal.checkins} boards={personal.boards} />
      </>
    )
  }
  return (
    <Section title="Just you" meta={personal.words} className={s.panel}>
      {body}
    </Section>
  )
}

function Groups({ m }) {
  return (
    <Section title="Circles" meta={m.groups.length ? `${m.groups.length} ${m.groups.length === 1 ? 'circle' : 'circles'}` : undefined} className={s.panel}>
      {m.groups.length ? (
        <List label="Your circles">
          {m.groups.map((g) => (
            <ListRow
              key={g.uri}
              title={g.name || NAMELESS_CIRCLE}
              subtitle={groupRowWords({ mine: g.mine, members: g.members })}
              leading={<RowIcon tone="neutral" icon={<Icons.lock size={18} />} />}
              href={groupPagePath(g.uri)}
              linkAs={Link}
            />
          ))}
        </List>
      ) : (
        <p className={s.line}>No circles yet.</p>
      )}
      <div className={s.actions}>
        <Button variant="secondary" size="sm" href={NEW_GROUP_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
          New circle
        </Button>
      </div>
    </Section>
  )
}

function Ready({ m }) {
  return (
    <div className={s.sections}>
      <JustYou m={m} />
      <Groups m={m} />
      <Section title="On this account" className={s.panel}>
        <p className={s.line}>Private spaces work here. {SPACE_COPY.beta}</p>
        <CheckAgain m={m} />
      </Section>
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
        Only a space’s members can ask for what’s in it.
      </PrivacyNote>
    </div>
  )
}

function Off({ m }) {
  const g = m.gate
  // 'backend': nothing a check can change until you sign out and back in
  // (the grant comes with the session), so there is no Check again.
  const action = g.reason === 'backend' ? undefined : <CheckAgain m={m} saysOffline={g.reason == null} />
  return (
    <div className={s.sections}>
      <Empty title={g.title} icon={<Icons.lock size={22} />} action={action} className={s.off}>
        {g.after ? `${g.line} ${g.after}` : g.line}
      </Empty>
    </div>
  )
}

export default function Spaces() {
  const back = useYouBack('settings')
  const titleId = useId()
  const m = useSpaceSettings()
  return (
    <Screen name="spaces" labelledBy={titleId}>
      <SubColumn>
        <ScreenHeader title="Private spaces" back={back} titleId={titleId} />
        {/* What a re-check found, read out; mounted for the page's life. */}
        <p className="sr" role="status">
          {m.said.text}
        </p>
        <ScreenBody>
          {m.gate.state === 'checking' ? (
            <Loading label="Checking whether private spaces work on this account">
              <SkeletonRow />
              <SkeletonRow />
            </Loading>
          ) : m.gate.state === 'ready' ? (
            <Ready m={m} />
          ) : (
            <Off m={m} />
          )}
        </ScreenBody>
      </SubColumn>
    </Screen>
  )
}
