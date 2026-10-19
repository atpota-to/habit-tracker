// Placeholder: a screen that is routed and titled but not built yet. It keeps
// the DOM contract (app/Screen.jsx: one <main id="main" data-screen>, one
// h1) and says which plan item builds it (docs/design/plan.md), so every
// route resolves and can be shot while the real screens land one by one.
import { Empty, Icons } from '../ui'
import { Page } from '../app/Screen.jsx'
import s from './Screens.module.css'

export function BuiltIn({ plan, what, headingLevel = 2 }) {
  return (
    <Empty icon={<Icons.edit size={22} />} title="Not built yet" headingLevel={headingLevel} className={s.note}>
      {`Plan item ${plan} builds ${what}.`}
    </Empty>
  )
}

export default function Placeholder({ name, title, kicker, back, actions, backActions, plan, what, children }) {
  return (
    <Page name={name} title={title} kicker={kicker} back={back} actions={actions} backActions={backActions}>
      <div className={s.stack}>
        {children}
        <BuiltIn plan={plan} what={what || 'this screen'} />
      </div>
    </Page>
  )
}
