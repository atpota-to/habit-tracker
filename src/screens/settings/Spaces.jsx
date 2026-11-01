// Private spaces (/settings/spaces; plan P6.10, data-map §6.12, docs/SPACES.md;
// not drawn: built from D16's rows and the settings pages' sections).
//
//   - Whether this account can use spaces. When it can't, which gate failed
//     in plain words (utils/spacesView.js#spaceGate over spaceStore's
//     `reason`: 'env-off', this app's server hasn't turned them on;
//     'not-granted' or 'scope', sign out and back in; 'refused', your
//     account's sign-in server doesn't allow them; none of those has Check
//     again, since no check can change them; 'pds', the account's server
//     doesn't offer them; null, the check had no answer), and Check again
//     (refreshSpaces with force), which says only what changed (a screen
//     reader hears the rest from the one live region at the root, which
//     stays mounted when the page swaps between Off and Ready). Off offers
//     no space, so it carries no privacy sentence;
//   - Just you: your personal space, made now on demand (ensurePersonalSpace)
//     when it doesn't exist yet, and the trackers kept in it, each opening
//     its page (the first few; the rest are in Trackers). New tracker opens
//     with this space already chosen (`?in=personal`);
//   - Groups: both kinds (decision D-24), each opening its page: the groups
//     this app made that you're in, yours first, with their members, and the
//     Open Social groups you're in, by their handle, "Not added yet" or
//     "Didn’t finish adding" before this app is in one; a group closed to
//     you says so. Until your own groups' listing came back whole it waits,
//     or says it didn't load, and with rows from elsewhere (a group host's,
//     the last listing) that some may be missing, with Try again (spacesView
//     #groupsListShort, held through a read again by #listingShown). Look up
//     my groups on opensocial.fyi turns the group host
//     lookup on or off on this device (what it tells which host beside it),
//     and says while it reads, when the read failed (Try again) and when the
//     host listed more than were read; New group;
//   - how many of your trackers this device still shows from spaces it
//     can't read now, as it last had them (the store's `held`), once;
//   - the alpha sentence where spaces work, and, when this sign-in's grant
//     is the wide development form, that it lets this app open and manage
//     every private space you own; then the not-encrypted sentence verbatim,
//     once (decision D-8: `SPACE_COPY.notEncrypted`, the one place).
//
// Making the space and re-checking are NET: offline the buttons are off and
// say why. spaceStore toasts its own failures. Opened from You or from
// Settings, its way back names which (hooks/useYouBack).
import { useId, useMemo, useRef, useState } from 'react'
import { Link } from 'react-router-dom'
import { Button, Checkbox, Empty, Icons, List, ListRow, Loading, PrivacyNote, RowIcon, Section, SkeletonRow } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { NEW_GROUP_PATH, NEW_TRACKER_PATH, TRACKERS_PATH, groupPagePath, trackerPath } from '../../app/nav.js'
import { refreshSpaces } from '../../state/spaceStore.js'
import { SPACE_COPY } from '../../constants/spaces.js'
import { useSpaceSettings } from '../../hooks/useSpaceSettings.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { sortGroupRows } from '../../utils/groups.js'
import { groupsListShort, groupsListState, groupsNoteLead, heldKind, heldSpacesLine, hostedLookUpTitle, hostedReadWords, listingShown, spacesGroupLine, wildcardWords } from '../../utils/spacesView.js'
import { groupKindOf } from '../../utils/spaceUri.js'
import { spaceOf, useTrackers } from '../../state/trackerStore.js'
import ReadFailed from '../friends/ReadFailed.jsx'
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

function JustYou({ m }) {
  const { personal } = m
  const shown = personal.trackers.slice(0, SHOWN)
  const more = personal.trackers.length - shown.length
  let body
  if (!personal.exists) {
    body = (
      <>
        <p className={s.line}>It’s made the first time you keep a tracker in it, or now.</p>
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
  }
  return (
    <Section title="Just you" meta={personal.words} className={s.panel}>
      {body}
    </Section>
  )
}

/**
 * Look up my groups on the group host (on or off, this device), and how the
 * lookup went: waiting while it reads, a read that failed with Try again,
 * more groups than were read.
 */
function Lookup({ m }) {
  if (m.hosted.status === 'off') return null
  // The host the lookup asks: the one this app's server names, else one a group came from.
  const host = m.sp?.capabilities?.groupHosts?.[0] || m.groups.find((g) => g.kind === 'hosted' && g.host)?.host || undefined
  const words = hostedReadWords(host)
  let state = null
  if (m.lookup && m.hosted.status === 'loading') {
    state = (
      <Loading label={words.loading}>
        <SkeletonRow />
      </Loading>
    )
  } else if (m.lookup && m.hosted.status === 'error') {
    state = (
      <ReadFailed onRetry={m.retryHosted} offline={words.offline} className={s.line}>
        {words.failed}
      </ReadFailed>
    )
  } else if (m.lookup && m.hosted.status === 'ready' && m.hosted.truncated) {
    state = <p className={s.line}>{words.truncated}</p>
  }
  return (
    <div className={s.lookup}>
      <Checkbox label={hostedLookUpTitle(host, { setting: true })} description={m.lookUpWords} checked={m.lookup} onChange={(e) => m.setLookup(e.target.checked)} />
      {state}
    </div>
  )
}

function Groups({ m, listing = 'idle' }) {
  // While the group host is read (or didn't answer), no groups isn't "No groups yet".
  const hostWaits = m.lookup && (m.hosted.status === 'loading' || m.hosted.status === 'error' || m.hosted.status === 'idle')
  // Nor before your own groups' listing came back whole this session: it
  // waits, or says it didn't load (spaceStore's `ownListing` as the page
  // draws it, listingShown; architecture rule 9).
  const [retrying, setRetrying] = useState(false)
  const retry = async () => {
    if (retrying) return
    setRetrying(true)
    try {
      await refreshSpaces({ force: true })
    } finally {
      setRetrying(false)
    }
  }
  // In the order Groups and challenges lists them: one closed to you last.
  const groups = useMemo(() => sortGroupRows(m.groups), [m.groups])
  const shows = groupsListState({ count: groups.length, listing, hostWaits })
  // Rows, but your own groups' listing didn't come back: one of yours may be
  // missing (a group host's rows, or what this device listed last).
  const short = shows === 'list' ? groupsListShort({ count: groups.length, listing }) : null
  return (
    // No count beside the title: the rows are the reading (You's row counts only the groups you can use).
    <Section title="Groups" className={s.panel}>
      {shows === 'list' ? (
        <List label="Your groups">
          {groups.map((g) => (
            <ListRow
              key={g.uri}
              title={g.name || (g.kind === 'hosted' ? g.handle || 'A group' : 'A private group')}
              subtitle={spacesGroupLine(g, { hostDown: m.hosted.status === 'error' }) || undefined}
              leading={<RowIcon tone="neutral" icon={g.kind === 'hosted' && g.open ? <Icons.globe size={18} /> : <Icons.lock size={18} />} />}
              href={groupPagePath(g.uri)}
              linkAs={Link}
            />
          ))}
        </List>
      ) : shows === 'failed' ? (
        <ReadFailed onRetry={retry} busy={retrying} offline="Your groups need a connection." className={s.line}>
          Couldn’t load your groups.
        </ReadFailed>
      ) : shows === 'waiting' ? (
        <Loading label="Loading your groups">
          <SkeletonRow />
        </Loading>
      ) : shows === 'host' ? null : (
        <p className={s.line}>No groups yet.</p>
      )}
      {short && (
        <ReadFailed onRetry={retry} busy={retrying} offline={short.offline} className={s.line}>
          {short.online}
        </ReadFailed>
      )}
      <Lookup m={m} />
      <div className={s.actions}>
        <Button variant="secondary" size="sm" href={NEW_GROUP_PATH} linkAs={Link} icon={<Icons.plus size={18} />}>
          New group
        </Button>
      </div>
    </Section>
  )
}

/**
 * The trackers this device still shows from spaces it can't read now (the
 * store's `held`, short of a group closed to you): how many and where, as
 * this device last had them. '' for none.
 */
function useHeldLine() {
  const { trackers } = useTrackers()
  let personal = 0
  let groups = 0
  for (const t of trackers || []) {
    if (heldKind(t?.held) !== 'stale') continue
    if (groupKindOf(spaceOf(t))) groups++
    else personal++
  }
  return heldSpacesLine({ personal, groups })
}

function Ready({ m, listing }) {
  const held = useHeldLine()
  return (
    <div className={s.sections}>
      <JustYou m={m} />
      <Groups m={m} listing={listing} />
      <Section title="On this account" className={s.panel}>
        <p className={s.line}>Private spaces work here. {SPACE_COPY.alpha}</p>
        {held && <p className={s.line}>{held}</p>}
        {m.wildcard && <p className={s.line}>{wildcardWords()}</p>}
        <CheckAgain m={m} />
      </Section>
      {/* The not-encrypted sentence already says a space limits who can ask; the lead adds only what a group's kind changes. */}
      <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.note}>
        {m.groups.length ? groupsNoteLead(m.groups) : undefined}
      </PrivacyNote>
    </div>
  )
}

function Off({ m }) {
  const g = m.gate
  // What this device still shows from your spaces isn't current: said once, here.
  const held = useHeldLine()
  // This app's server, your sign-in or your account's sign-in server: no
  // check can change those (the grant comes with the session), so there is
  // no Check again (spaceGate's `canRecheck`).
  const action = g.canRecheck === false ? undefined : <CheckAgain m={m} saysOffline={g.reason == null} />
  return (
    <div className={s.sections}>
      <Empty title={g.title} icon={<Icons.lock size={22} />} action={action} className={s.off}>
        {[g.after ? `${g.line} ${g.after}` : g.line, held].filter(Boolean).join(' ')}
      </Empty>
    </div>
  )
}

export default function Spaces() {
  const back = useYouBack('settings')
  const titleId = useId()
  const m = useSpaceSettings()
  // Your own groups' listing as the page draws it: read again after it
  // failed (Try again, Check again, back online), the failure stands until
  // the read answers (spacesView#listingShown), as on Groups and challenges.
  const settled = useRef(null)
  const own = m.sp?.ownListing
  if (own === 'ready' || own === 'error') settled.current = own
  else if (own === 'idle') settled.current = null
  const listing = listingShown(own, settled.current)
  return (
    <Screen name="spaces" labelledBy={titleId}>
      <div className={s.column}>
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
            <Ready m={m} listing={listing} />
          ) : (
            <Off m={m} />
          )}
        </ScreenBody>
      </div>
    </Screen>
  )
}
