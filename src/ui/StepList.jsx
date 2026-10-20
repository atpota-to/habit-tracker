import LinkOrButton from './LinkOrButton.jsx'
import { Icons } from './icons.jsx'
import s from './StepList.module.css'

/**
 * StepList: the steps of a desktop flow down the left of the form (DD4:
 * What kind · Details · Goal · When and who). Done steps show a check on
 * --fill-on with the chosen value under the name and are links back to that
 * step; the current one is a surface card with a 2px ink ring, a filled ink
 * number and aria-current="step"; steps to come show an outlined number.
 * Spec 4.2 hides it under 1000px (the FocusBar's "2 of 4" carries it).
 *
 *   <StepList label="Steps" steps={[
 *     { id: 'kind', title: 'What kind', value: 'An amount', state: 'done', href: '#kind' },
 *     { id: 'details', title: 'Details', state: 'current' },
 *     { id: 'goal', title: 'Goal', value: 'Optional' },
 *     { id: 'when', title: 'When and who', value: 'Check-in and sharing' },
 *   ]} />
 *
 * Props
 *   steps     [{ id, title, value?, state: 'done' | 'current' | 'todo'
 *             (default), href?, onSelect? }]. A done step with href or
 *             onSelect is a link or button back to it, named "What kind: An
 *             amount. Change it" (changeLabel). Its number is read as
 *             "Step 1, done".
 *   label     the nav's name ("Steps")
 *   linkAs    a router link for hrefs
 *   changeLabel   ("Change it")
 */
export default function StepList({ steps = [], label = 'Steps', linkAs, changeLabel = 'Change it', className }) {
  return (
    <nav className={[s.root, className].filter(Boolean).join(' ')} aria-label={label}>
      <ol className={s.list} role="list">
        {steps.map((st, i) => {
          const state = st.state || 'todo'
          const n = i + 1
          const inner = (
            <>
              <span className={s.disc} aria-hidden="true">
                {state === 'done' ? <Icons.check size={14} strokeWidth={3.2} /> : n}
              </span>
              <span className={s.words}>
                <span className={s.name}>
                  <span className="sr">
                    Step {n}
                    {state === 'done' ? ', done' : ''}:{' '}
                  </span>
                  {st.title}
                </span>
                {/* A real space (the column draws none): "What kind Yes or no". */}
                {st.value && ' '}
                {st.value && <span className={s.value}>{st.value}</span>}
              </span>
            </>
          )
          const back = state === 'done' && (st.href !== undefined || st.onSelect)
          return (
            <li key={st.id ?? st.title} aria-current={state === 'current' ? 'step' : undefined}>
              {back ? (
                <LinkOrButton
                  className={s.step}
                  data-state={state}
                  href={st.href}
                  linkAs={linkAs}
                  onClick={st.onSelect}
                  aria-label={`${st.title}${st.value ? `: ${st.value}` : ''}. ${changeLabel}`}
                >
                  {inner}
                </LinkOrButton>
              ) : (
                <span className={s.step} data-state={state}>
                  {inner}
                </span>
              )}
            </li>
          )
        })}
      </ol>
    </nav>
  )
}
