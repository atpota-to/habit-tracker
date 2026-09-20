import { useMemo } from 'react'
import { useNavigate, useLocation } from 'react-router-dom'
import BackLink from './mt/BackLink.jsx'
import { useChrome } from '../hooks/useChrome.js'

/**
 * Shared chrome for the standalone record / profile / leaderboard PAGES.
 *
 * In Multitrack a page does not draw its own bar: the shell renders one and a
 * screen DECLARES what goes in it (§C.1). So this is a chrome declaration plus
 * its children — a `BackLink` in the left slot, the page's name in narrow caps
 * in the centre, and whatever `actions` the caller passed at the right.
 *
 * Back pops in-app history when there is any, else falls home, so a shared
 * link opened cold still has a way into the app rather than out of it.
 *
 * REGISTRATION IS KEYED, NOT IDENTITY-BASED. Declaring chrome re-renders the
 * shell, which re-renders the page under it, which would build a fresh
 * `actions` element, which would re-declare the chrome — an infinite loop for
 * any caller that passes an inline node (they all do). So the spec is rebuilt
 * only when the KEY below changes, and the nodes are captured at that moment.
 * A caller whose `actions` must change while the key does not should change
 * the title or pass a different `kicker` with it.
 *
 * @param {string} title   the page's name (rendered in caps)
 * @param {string} [kicker] what the back link is going back to
 * @param {string} [icon]   accepted for the old signature and IGNORED: a
 *   tracker's emoji renders only in the solo head, at 14px, and nowhere else
 *   in the chrome (§J).
 * @param {import('react').ReactNode} [actions]  the top bar's right slot
 */
export default function RecordPage({ title, kicker, icon, actions, children }) {
  const navigate = useNavigate()
  const location = useLocation()
  const canGoBack = location.key !== 'default'
  const key = `${title || ''}|${kicker || ''}|${canGoBack ? 1 : 0}|${actions ? 1 : 0}`

  const chrome = useMemo(
    () => ({
      left: (
        <BackLink onClick={() => (canGoBack ? navigate(-1) : navigate('/'))}>
          {kicker && kicker.length <= 16 ? kicker : 'Back'}
        </BackLink>
      ),
      centre: <span className="mt-caps--l mt-ink mt-ellipsis">{title}</span>,
      right: actions,
    }),
    // Keyed on purpose — see the note above.
    // eslint-disable-next-line react-hooks/exhaustive-deps
    [key],
  )
  useChrome(chrome)

  return <>{children}</>
}
