import { ChevronLeft } from 'lucide-react'
import { useNavigate, useLocation } from 'react-router-dom'

// Shared chrome for the standalone record/profile pages: a back control, a title
// row, and optional action buttons (e.g. Edit). Back pops in-app history when
// there is any, else falls home — so a shared link opened cold still has a way
// back into the app rather than leaving it.
export default function RecordPage({ title, kicker, actions, children }) {
  const navigate = useNavigate()
  const location = useLocation()
  const canGoBack = location.key !== 'default'
  const back = () => (canGoBack ? navigate(-1) : navigate('/'))
  return (
    <>
      <div className="record-page-head">
        <button className="btn btn-icon btn-ghost record-back" onClick={back} aria-label="Back">
          <ChevronLeft size={20} />
        </button>
        <div className="grow" style={{ minWidth: 0 }}>
          {kicker && <div className="tiny muted truncate">{kicker}</div>}
          <h1 className="record-page-title truncate">{title}</h1>
        </div>
        {actions && <div className="row" style={{ gap: 6 }}>{actions}</div>}
      </div>
      {children}
    </>
  )
}
