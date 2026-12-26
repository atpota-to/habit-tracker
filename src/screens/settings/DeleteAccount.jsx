// Delete account (/settings/delete-account; docs/design/account-deletion.md
// §13.1, §13.2, §12), reached from Settings' Your account. Two ways, each its
// own section: Delete my [App name] data, which goes on in
// DeletingAccount.jsx once it is confirmed, and Delete my whole account,
// which is done on the account host's own page and only linked here.
//
// Every word is utils/accountDeletion.js's. The page says what goes and what
// stays from what this device has loaded: counts only from a whole load, a
// group's people only once they were read ("we couldn't see who's in it"
// otherwise), and first of all what goes on billing whichever way is taken.
//
// Nothing begins but by "Delete it all" in the confirmation: it asks our
// server first whether it can do its part, and stores the flag; until both
// have worked, nothing has been deleted and the sheet says so.
import { useEffect, useId, useMemo, useState } from 'react'
import { Link } from 'react-router-dom'
import { AlertIcon, Button, Icons, ResponsiveSheet, Section } from '../../ui'
import { Screen, ScreenBody, ScreenHeader } from '../../app/Screen.jsx'
import { PRIVACY_PATH } from '../../constants/legal.js'
import { closeAllOverlays } from '../../app/overlays.js'
import { accountPathOf } from '../../config/pdsHosts.js'
import { useAuth } from '../../hooks/useAuth.js'
import { useSignInHost } from '../../hooks/useSignInHost.js'
import { useSupportInfo } from '../../hooks/useSupportInfo.js'
import { useYouBack } from '../../hooks/useYouBack.js'
import { beginDeletion } from '../../services/accountDeletionService.js'
import { loadMembers, loadSpaceLabel, useSpaces } from '../../state/spaceStore.js'
import { useSync } from '../../state/syncStore.js'
import { pushToast } from '../../state/toastStore.js'
import { usePartsState, useTrackers } from '../../state/trackerStore.js'
import {
  DELETE_WORDS,
  MANAGE_APPLE_URL,
  accountCounts,
  accountPageUrl,
  billingLines,
  confirmWords,
  goesLines,
  longLine,
  openHostWords,
  spacesNamedBy,
  staysLines,
  wholeAccountWords,
} from '../../utils/accountDeletion.js'
import { accountExportNote, accountPartsHold, exportAllJson } from '../../utils/exportData.js'
import { libraryOf } from '../../utils/library.js'
import s from './DeleteAccount.module.css'
import settings from './Settings.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const outside = { target: '_blank', rel: 'noopener noreferrer' }

/** The spaces of the account as the words need them; a group's people are read here. */
function useSpacesFor(did, store) {
  const { personal, groups, membersBySpace, membersRead, labelsBySpace } = useSpaces()
  const mine = groups.filter((g) => g.mine)
  const print = mine.map((g) => g.uri).join(' ')
  useEffect(() => {
    for (const uri of print ? print.split(' ') : []) {
      loadMembers(uri).catch(() => {})
      loadSpaceLabel(uri).catch(() => {})
    }
  }, [print])
  return {
    any: !!personal || groups.length > 0 || spacesNamedBy(store).length > 0,
    theirs: groups.some((g) => !g.mine),
    mine: mine.map((g) => ({
      name: labelsBySpace[g.uri] || '',
      read: membersRead[g.uri] !== undefined,
      people: membersRead[g.uri] ? new Set([did, ...(membersBySpace[g.uri] || []).map((m) => m.did)]).size : null,
    })),
  }
}

function Lines({ items, id }) {
  return (
    <ul className={s.lines} aria-labelledby={id}>
      {items.map((text) => (
        <li key={text}>{text}</li>
      ))}
    </ul>
  )
}

export default function DeleteAccount() {
  const back = useYouBack('settings')
  const titleId = useId()
  const goesId = useId()
  const { session, oauthClient } = useAuth()
  const did = session?.did || null
  const store = useTrackers()
  const { online } = useSync()
  const offline = online === false
  const support = useSupportInfo()
  const billing = support.billing
  const spaces = useSpacesFor(did, store)
  const host = useSignInHost()
  const counts = useMemo(() => accountCounts(store), [store])
  const partsState = usePartsState()
  const held = useMemo(() => accountPartsHold(store, partsState), [store.trackers, store.entriesByTracker, partsState]) // eslint-disable-line react-hooks/exhaustive-deps
  const [asking, setAsking] = useState(false)
  const [busy, setBusy] = useState(false)
  const [problem, setProblem] = useState(null) // 'offline' | 'server' | 'storage'

  const library = (store.trackers || []).some((t) => libraryOf(t))
  const paid = billing === null || !!billing?.length || !!support.supporter
  const stripe = !!billing?.some((b) => b.provider === 'stripe')
  // A group whose people are still being read isn't said to be unreadable yet.
  const goes = goesLines({ counts, spaces: { ...spaces, mine: spaces.mine.filter((g) => g.read) }, madeChallenge: (store.challenges || []).length > 0, billing })
  const long = longLine(counts.total)
  const words = confirmWords({ counts, spaces })
  const hostUrl = accountPageUrl(host.host, { did, path: accountPathOf(host.host) })

  const canDownload = store.status === 'ready' && held?.hold !== 'loading'
  const download = () => {
    try {
      exportAllJson(store)
      pushToast('Saved tracker-data.json to this device.')
    } catch {
      pushToast('Couldn’t make the file. Try again.', 'error')
    }
  }

  const close = () => {
    if (busy) return
    setAsking(false)
    setProblem(null)
  }
  const confirm = async () => {
    if (offline) return setProblem('offline')
    setBusy(true)
    setProblem(null)
    // Once it is 'begun' the gate draws the deleting page over this one.
    const said = await beginDeletion({ did, client: oauthClient, billing: billing ?? null }).catch(() => 'server')
    if (said === 'begun') return closeAllOverlays()
    setBusy(false)
    setProblem(said)
  }
  const problemWords = { offline: DELETE_WORDS.offline, server: DELETE_WORDS.notYet, storage: DELETE_WORDS.cantKeep }[problem]

  return (
    <Screen name="delete-account" labelledBy={titleId}>
      <div className={settings.column}>
        <ScreenHeader title={DELETE_WORDS.title} back={back} titleId={titleId} />
        <ScreenBody>
          <div className={settings.sections}>
            {billing !== undefined && billingLines(billing).length > 0 && (
              <div className={s.billing}>
                {billingLines(billing).map((b) => (
                  <p key={b.id} className={s.note}>
                    {b.text}
                    {b.manage && (
                      <>
                        {' '}
                        <a href={MANAGE_APPLE_URL} {...outside}>
                          {DELETE_WORDS.manage}
                        </a>
                      </>
                    )}
                  </p>
                ))}
              </div>
            )}

            <Section title={DELETE_WORDS.dataTitle} className={settings.panel}>
              <div className={s.prose}>
                <p id={goesId}>{DELETE_WORDS.dataLead}</p>
                <Lines items={goes} id={goesId} />
                <p>{DELETE_WORDS.dataEnd}</p>
                {long && <p>{long}</p>}
              </div>
              <Stays library={library} paid={paid} />
              <div className={s.actions}>
                <div className={s.action}>
                  <Button variant="secondary" onClick={download} disabled={!canDownload}>
                    {DELETE_WORDS.download}
                  </Button>
                  <p className={s.small}>
                    {held && store.status === 'ready' ? `${accountExportNote(held)} ` : ''}
                    {DELETE_WORDS.downloadNote}
                  </p>
                </div>
                <div className={s.action}>
                  <Button variant="secondary" onClick={() => setAsking(true)} disabled={offline} aria-haspopup="dialog">
                    {DELETE_WORDS.button}
                  </Button>
                  {offline && <p className={s.small}>{DELETE_WORDS.offline}</p>}
                </div>
              </div>
            </Section>

            <Section title={DELETE_WORDS.accountTitle} className={settings.panel}>
              <div className={s.prose}>
                <p>{wholeAccountWords(host.host, session?.handle)}</p>
                {stripe && <p>{DELETE_WORDS.accountStripe}</p>}
              </div>
              <div className={s.actions}>
                <div className={s.action}>
                  <Button variant="secondary" href={hostUrl || ''} disabled={!hostUrl} busy={host.busy} iconEnd={<Icons.arrowRight className={s.out} />} {...outside}>
                    {openHostWords(host.host)}
                  </Button>
                  {host.failed ? (
                    <p className={s.small} role="status">
                      {DELETE_WORDS.noHost}{' '}
                      <Button variant="text" size="sm" className={s.inline} onClick={host.again}>
                        {DELETE_WORDS.tryAgain}
                      </Button>
                    </p>
                  ) : (
                    <p className={s.small}>{DELETE_WORDS.noPage}</p>
                  )}
                </div>
              </div>
            </Section>
          </div>
        </ScreenBody>
      </div>

      <ResponsiveSheet
        open={asking}
        onClose={close}
        closeDisabled={busy}
        title={words.title}
        description={words.text}
        footer={
          <>
            <Button variant="secondary" onClick={close} disabled={busy}>
              {DELETE_WORDS.keep}
            </Button>
            <Button full onClick={confirm} busy={busy} busyLabel={DELETE_WORDS.checking}>
              {problem && problem !== 'storage' ? DELETE_WORDS.tryAgain : DELETE_WORDS.confirm}
            </Button>
          </>
        }
      >
        {(words.groups || problemWords) && (
          <div className={settings.sheetExtra}>
            {words.groups && <p className={settings.sheetNote}>{words.groups}</p>}
            {problemWords && (
              <p className={settings.sheetAlert} role="alert">
                <AlertIcon />
                <span>{problemWords}</span>
              </p>
            )}
          </div>
        )}
      </ResponsiveSheet>
    </Screen>
  )
}

/** "This stays": what a deletion leaves, and where the rest is written down. */
function Stays({ library, paid }) {
  const id = useId()
  return (
    <div className={cx(s.prose, s.stays)}>
      <h3 id={id} className={s.h3}>
        {DELETE_WORDS.staysTitle}
      </h3>
      <Lines items={staysLines({ library, paid })} id={id} />
      <p>
        <Link to={PRIVACY_PATH}>{DELETE_WORDS.policy}</Link>
      </p>
    </div>
  )
}
