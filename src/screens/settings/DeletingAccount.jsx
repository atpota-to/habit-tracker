// Deleting, and Done (docs/design/account-deletion.md §4, §13.3 to §13.5).
// Not a route: the gate draws it in FocusLayout at every address but the
// legal pages', while an account's deletion is begun and unfinished
// (data-screen="deleting") and, once this device is clear, until its done
// page has been read ("deleted"). One centred column, as the sign-in pages.
//
// What goes on is services/accountDeletionService.js#makeDeletion; what each
// state says, and which buttons it has, utils/accountDeletion.js. This draws
// them. A reload, a new launch and a sign-in all land on the question: nothing
// here ever starts by itself, and Go on deleting is the only thing that does.
//
// The h1 takes focus when this begins, at each question and at Done, and
// after a press that takes its own button away. A change of state is said in
// a status line of its own; the figure, which changes with every batch, is
// said at most every 30 seconds.
import { useCallback, useEffect, useId, useMemo, useRef, useState, useSyncExternalStore } from 'react'
import { useNavigate } from 'react-router-dom'
import { AlertIcon, Button, Icons, ProgressBar, ResponsiveSheet } from '../../ui'
import { Screen } from '../../app/Screen.jsx'
import { HOME_PATH } from '../../app/nav.js'
import { openAccounts } from '../../app/overlays.js'
import { accountPathOf } from '../../config/pdsHosts.js'
import { getOAuthClient, useAuth } from '../../hooks/useAuth.js'
import { useStopQuestion } from '../../hooks/useBeginDeletion.js'
import { useWakeLock } from '../../hooks/useWakeLock.js'
import { deletionOf } from '../../services/accountDeletionService.js'
import { putOffClearing, readFlag, removeNote, useDeletedNote } from '../../state/deletionStore.js'
import { useOnline } from '../auth/useOnline.js'
import Brand from '../auth/Brand.jsx'
import { useRestored } from '../auth/useRestored.js'
import { carryOnWords } from '../../utils/accounts.js'
import { DELETE_WORDS, MANAGE_APPLE_URL, accountPageUrl, deletingView, doneWords, progressWords, sayFigure } from '../../utils/accountDeletion.js'
import auth from '../auth/Auth.module.css'
import page from './DeleteAccount.module.css'
import s from './DeletingAccount.module.css'

const cx = (...a) => a.filter(Boolean).join(' ')
const outside = { target: '_blank', rel: 'noopener noreferrer' }

export default function DeletingAccount({ done = false, did = null }) {
  if (done) return <Done />
  return did ? <Deleting key={did} did={did} /> : null
}

// The column both draw. `at` is what the heading takes focus for.
function Frame({ name, title, handle, at, children }) {
  const titleId = useId()
  const heading = useRef(null)
  useEffect(() => {
    window.scrollTo(0, 0)
    heading.current?.focus({ preventScroll: true })
  }, [at])
  return (
    <div className={auth.frame}>
      <Screen name={name} labelledBy={titleId} className={auth.screen}>
        <div className={auth.column}>
          <Brand className={auth.inset} />
          <div className={cx(auth.head, auth.inset)}>
            <h1 id={titleId} ref={heading} tabIndex={-1} className={auth.title}>
              {title}
            </h1>
            {handle && <p className={auth.lede}>@{handle}</p>}
          </div>
          {children}
        </div>
      </Screen>
    </div>
  )
}

function Deleting({ did }) {
  const client = getOAuthClient()
  const runner = useMemo(() => deletionOf(did, client), [did, client])
  const state = useSyncExternalStore(runner.subscribe, runner.getState, runner.getState)
  const { session, login, accounts } = useAuth()
  const online = useOnline()
  const view = deletingView(state)
  const [asking, setAsking] = useStopQuestion(view.stop)
  const [leaving, setLeaving] = useState(false)
  const [presses, setPresses] = useState(0)
  useRestored(() => setLeaving(false))
  const handle = readFlag(did)?.handle || (session?.did === did ? session.handle : accounts?.find((a) => a.did === did)?.handle) || ''

  useWakeLock(view.awake)
  useEffect(() => {
    runner.open()
    const wake = () => document.visibilityState !== 'hidden' && runner.nudge()
    window.addEventListener('online', wake)
    document.addEventListener('visibilitychange', wake)
    return () => {
      window.removeEventListener('online', wake)
      document.removeEventListener('visibilitychange', wake)
    }
  }, [runner])

  // The figure aloud: at most every 30 seconds, or every tenth.
  const said = useRef({ at: performance.now(), deleted: state.deleted })
  const [figure, setFigure] = useState('')
  useEffect(() => {
    if (state.step !== 'records') return
    const now = performance.now()
    if (!sayFigure({ deleted: state.deleted, total: state.total, saidAt: said.current.at, saidDeleted: said.current.deleted, now })) return
    said.current = { at: now, deleted: state.deleted }
    setFigure(progressWords(state.deleted, state.total))
  }, [state.step, state.deleted, state.total])

  // The account this device couldn't let go of has been signed in to again:
  // putting it off would only bring its flag back, so the way out is Accounts.
  const itself = state.step === 'device' && !!state.problem && session?.did === did
  const press = useCallback(
    (id) => {
      if (id === 'notnow') return putOffClearing()
      if (id === 'signin') {
        setLeaving(true)
        try {
          login(did, { redirectPath: HOME_PATH })
        } catch {
          setLeaving(false)
        }
        return
      }
      setPresses((n) => n + 1) // its button goes: the heading has focus next
      if (id === 'go') runner.start()
      else if (id === 'again') runner.again()
      else if (id === 'leave') runner.leaveRest()
      else if (id === 'without') runner.withoutSpaces()
    },
    [did, login, runner],
  )

  const actions = view.actions.filter((a) => !(itself && a.id === 'notnow'))
  const hostUrl = accountPageUrl(state.host, { did, path: accountPathOf(state.host) })
  // Something went wrong, not only a sign-in to give again.
  const wrong = state.problem && !['signin', 'scope'].includes(state.problem.kind)
  const showAccounts = view.accounts || itself

  return (
    <Frame name="deleting" title={view.title} handle={handle} at={`${view.title}${presses}`}>
      <p role="status" className="sr">
        {view.status}
      </p>
      <p role="status" className="sr">
        {figure}
      </p>

      {wrong ? (
        <div className={auth.alert}>
          <AlertIcon />
          <span className={auth.alertBody}>
            <span>{view.line}</span>
            {view.more && <span>{view.more}</span>}
          </span>
        </div>
      ) : (
        <div className={cx(s.words, auth.inset)}>
          <p className={s.line}>{view.line}</p>
          {view.progress && <ProgressBar tone="ink" value={view.progress.value} max={view.progress.max} />}
          {view.more && <p className={s.line}>{view.more}</p>}
          {view.hold && <p className={s.hold}>{view.hold}</p>}
        </div>
      )}

      {actions.length > 0 && (
        <div className={s.actions}>
          {actions.map((a) =>
            a.id === 'host' ? (
              hostUrl && (
                <Button key={a.id} variant="secondary" href={hostUrl} iconEnd={<Icons.arrowRight className={page.out} />} {...outside}>
                  {a.label}
                </Button>
              )
            ) : (
              <Button
                key={a.id}
                variant={a.primary ? 'primary' : 'secondary'}
                onClick={() => press(a.id)}
                busy={a.id === 'signin' && leaving}
                disabled={(a.id === 'signin' && online === false) || state.stopping}
              >
                {a.label}
              </Button>
            ),
          )}
        </div>
      )}

      {(view.stop || showAccounts) && (
        <div className={s.ways}>
          {view.stop && (
            <Button variant="secondary" full onClick={() => setAsking(true)} busy={state.stopping} busyLabel="Stopping" aria-haspopup="dialog">
              {DELETE_WORDS.stop}
            </Button>
          )}
          {showAccounts && (
            <Button variant="secondary" full onClick={() => openAccounts()} disabled={state.stopping} aria-haspopup="dialog">
              {DELETE_WORDS.accounts}
            </Button>
          )}
        </div>
      )}

      <ResponsiveSheet
        open={asking && !state.stopping}
        onClose={() => setAsking(false)}
        title={DELETE_WORDS.stopTitle}
        description={DELETE_WORDS.stopText}
        footer={
          <>
            <Button variant="secondary" onClick={() => setAsking(false)}>
              {DELETE_WORDS.goOn}
            </Button>
            <Button
              full
              onClick={() => {
                setAsking(false)
                runner.stop()
              }}
            >
              {DELETE_WORDS.stop}
            </Button>
          </>
        }
      />
    </Frame>
  )
}

function Done() {
  const note = useDeletedNote()
  const { accounts } = useAuth()
  const navigate = useNavigate()
  // The page goes as the note does: what it said last holds until then.
  const last = useRef(note)
  if (note) last.current = note
  const words = doneWords(last.current, { carryOn: carryOnWords((accounts || []).find((a) => a.active)) })
  const leave = () => {
    navigate(HOME_PATH, { replace: true })
    removeNote()
  }
  return (
    <Frame name="deleted" title={words.title} at="done">
      <div className={cx(s.words, auth.inset)}>
        <p className={s.line}>{words.lead}</p>
        {words.left.length > 0 && (
          <ul className={page.lines}>
            {words.left.map((text) => (
              <li key={text}>{text}</li>
            ))}
          </ul>
        )}
        {words.notes.map((n) => (
          <p key={n.id} className={s.line}>
            {n.text}
            {n.manage && (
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
      <Button onClick={leave}>{DELETE_WORDS.done}</Button>
    </Frame>
  )
}
