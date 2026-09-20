import { useEffect, useRef, useState } from 'react'
import { useAuth } from '../../hooks/useAuth.js'
import Row, { Group } from '../mt/Row.jsx'
import Btn from '../mt/Btn.jsx'
import Field, { TextInput } from '../mt/Field.jsx'
import Avatar from '../mt/Avatar.jsx'
import { searchActorsTypeahead } from '../../services/bskyService.js'

/**
 * The sign-in form — one `Field` for the handle with the public AppView's
 * typeahead under it, the ink `Sign in`, the `Create an account` line and
 * the "How your data works" word (docs/multitrack.md §G "Landing").
 *
 * The same form is the desktop inspector's body and the phone sheet's body.
 * A sheet keeps its one primary in its foot, so `submit={false}` leaves the
 * `Sign in` button out here and the sheet renders `<Btn type="submit"
 * form={id}>` in the foot instead — the `id` ties them together.
 *
 * @param {string} [id]           the form's id (the foot button's `form=`)
 * @param {boolean} [submit]      render the ink Sign in inside the form
 * @param {boolean} [autoFocus]   focus the handle on mount (a sheet)
 * @param {Function} onCreate     open the create-an-account sheet
 * @param {Function} onInfo       go to "how your data works"
 * @param {boolean} [info]        render that word here (a sheet carries it in
 *   its foot as the text secondary beside the primary, §C.3)
 * @param {string} [error]        the auth error to print above the field
 */
export default function SignInForm({
  id = 'lp-signin',
  submit = true,
  info = true,
  autoFocus = false,
  onCreate,
  onInfo,
  error,
}) {
  const { login } = useAuth()

  const [handle, setHandle] = useState('')
  const [submitting, setSubmitting] = useState(false)

  // ---- handle typeahead (the public AppView's search, debounced) ----
  const [results, setResults] = useState([])
  const [loading, setLoading] = useState(false)
  const [open, setOpen] = useState(false)
  const timer = useRef(null)
  const fieldRef = useRef(null)
  const inputId = `${id}-handle`

  useEffect(() => {
    const q = handle.trim().replace(/^@/, '')
    if (timer.current) clearTimeout(timer.current)
    if (q.length < 2) {
      setResults([])
      setLoading(false)
      return
    }
    setLoading(true)
    timer.current = setTimeout(async () => {
      const actors = await searchActorsTypeahead(q, 6)
      setResults(actors)
      setLoading(false)
    }, 220)
    return () => timer.current && clearTimeout(timer.current)
  }, [handle])

  // Close the suggestion list on an outside click.
  useEffect(() => {
    const onDoc = (e) => {
      if (fieldRef.current && !fieldRef.current.contains(e.target)) setOpen(false)
    }
    document.addEventListener('mousedown', onDoc)
    return () => document.removeEventListener('mousedown', onDoc)
  }, [])

  const doLogin = (raw) => {
    const h = (raw || '').trim().replace(/^@/, '')
    // An empty press moves you to the one thing sign-in needs; the button
    // itself never renders disabled at first paint.
    if (!h) {
      document.getElementById(inputId)?.focus()
      return
    }
    setSubmitting(true)
    try {
      login(h)
    } catch {
      setSubmitting(false)
    }
  }

  const onSubmit = (e) => {
    e.preventDefault()
    doLogin(handle)
  }

  const pick = (actor) => {
    setHandle(actor.handle)
    setResults([])
    setOpen(false)
    doLogin(actor.handle)
  }

  const showList = open && handle.trim().replace(/^@/, '').length >= 2

  return (
    <form id={id} onSubmit={onSubmit} className="mt-landing-form">
      {error ? (
        <p className="mt-copy mt-neg mt-mb-3" role="alert">
          {String(error)}
        </p>
      ) : null}

      <div ref={fieldRef}>
        <Field k="Your handle" note="A Bluesky handle, or any AT Protocol account.">
          <TextInput
            id={inputId}
            placeholder="you.bsky.social"
            value={handle}
            onChange={(v) => {
              setHandle(v)
              setOpen(true)
            }}
            onFocus={() => setOpen(true)}
            onKeyDown={(e) => e.key === 'Escape' && setOpen(false)}
            autoFocus={autoFocus}
            autoCapitalize="none"
            autoCorrect="off"
            autoComplete="username"
            spellCheck={false}
            enterKeyHint="go"
            role="combobox"
            aria-expanded={showList}
            aria-autocomplete="list"
          />
        </Field>

        {showList ? (
          <div className="mt-mt-2">
            {loading && results.length === 0 ? <p className="mt-copy mt-dim">Searching…</p> : null}
            {!loading && results.length === 0 ? (
              <p className="mt-copy mt-dim">No matches yet. You can sign in with your full handle.</p>
            ) : null}
            {results.length > 0 ? (
              <Group role="listbox" aria-label="Matching accounts">
                {results.map((a) => (
                  <Row
                    key={a.did}
                    large
                    role="option"
                    aria-selected={false}
                    onClick={() => pick(a)}
                    ariaLabel={`Sign in as ${a.handle}`}
                    // Geometry only: the key column becomes the avatar.
                    style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}
                  >
                    <Avatar src={a.avatar} name={a.displayName || a.handle} size={26} />
                    <span className="mt-ellipsis">{a.displayName || a.handle}</span>
                    <span className="mt-row-t mt-ellipsis">@{a.handle}</span>
                  </Row>
                ))}
              </Group>
            ) : null}
          </div>
        ) : null}
      </div>

      {submit ? (
        <div className="mt-mt-3">
          {/* Enabled at first paint — a disabled hero action reads as "the
              app is off". doLogin focuses the field when it is empty. */}
          <Btn type="submit" size="l" block disabled={submitting}>
            {submitting ? 'Redirecting…' : 'Sign in'}
          </Btn>
        </div>
      ) : null}
      <div className={submit ? 'mt-mt-2' : 'mt-mt-3'}>
        <Btn variant="line" size="l" block onClick={onCreate}>
          Create an account
        </Btn>
      </div>
      {info ? (
        <div className="mt-mt-2">
          <Btn variant="text" onClick={onInfo}>
            How your data works
          </Btn>
        </div>
      ) : null}
    </form>
  )
}
