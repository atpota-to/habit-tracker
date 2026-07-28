import { ChevronLeft } from 'lucide-react'
import { useNavigate, useLocation } from 'react-router-dom'
import Btn from './grain/Btn.jsx'

// Shared chrome for the standalone record / profile pages. In Grain this is the
// in-page topbar: a back control on the left, the record's name (over its NSID
// kicker) in the middle, actions on the right, one hairline underneath.
//
// Back pops in-app history when there is any, else falls home — so a shared link
// opened cold still has a way back into the app rather than leaving it.
export default function RecordPage({ title, kicker, icon, actions, children }) {
  const navigate = useNavigate()
  const location = useLocation()
  const canGoBack = location.key !== 'default'
  const back = () => (canGoBack ? navigate(-1) : navigate('/'))
  return (
    <>
      {/* Full-bleed so the hairline reaches the page edges; the gutter is put
          back as padding so the controls stay on the page's column. */}
      <header className="g-topbar g-bleed" style={{ paddingInline: 'var(--gut)' }}>
        <Btn variant="quiet" iconOnly icon={<ChevronLeft size={20} />} ariaLabel="Back" onClick={back} />
        <span className="g-grow g-trunc" style={{ textAlign: 'center' }}>
          {kicker && (
            <span className="g-label g-trunc" style={{ display: 'block' }}>
              {kicker}
            </span>
          )}
          {/* The glyph rides on the title line rather than beside the back
              button, so the title stays optically centred between the two
              mirrored 44px control boxes. */}
          <span
            className="g-h3"
            style={{ display: 'flex', alignItems: 'center', justifyContent: 'center', gap: 'var(--sp-2)', minWidth: 0 }}
          >
            {icon && <span aria-hidden="true">{icon}</span>}
            <span className="g-trunc">{title}</span>
          </span>
        </span>
        {/* Mirrors the back button's box so the title stays optically centred. */}
        <span className="g-inline" style={{ minWidth: 'var(--tap)' }}>
          {actions}
        </span>
      </header>
      {children}
    </>
  )
}
