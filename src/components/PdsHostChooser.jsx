import { useState } from 'react'
import { ArrowLeft, ChevronRight, MapPin, Cloud, Users, Globe, Server, Boxes } from 'lucide-react'
import { PDS_HOSTS } from '../config/pdsHosts.js'

const HOST_ICONS = { Cloud, Users, Globe, Server, Boxes }

// The "create a new account" step on the sign-in page. Picking a host hands its
// base URL to onCreate() (Login's login()), which OAuth-redirects the visitor to
// that host's authorize page — where the AT Protocol account-creation flow
// actually lives. We don't collect a handle or password here; the host does.
export default function PdsHostChooser({ onCreate, onBack }) {
  const [redirecting, setRedirecting] = useState(null)

  const select = (h) => {
    if (redirecting) return
    setRedirecting(h.id)
    try {
      onCreate(h.host)
    } catch {
      // signIn() throws synchronously only when misconfigured (normally it
      // redirects away and this component unmounts). Un-stick the row so the
      // user can retry another host.
      setRedirecting(null)
    }
  }

  return (
    <div className="pds">
      <button type="button" className="pds-back" onClick={onBack} disabled={!!redirecting}>
        <ArrowLeft size={15} /> Back to sign in
      </button>

      <p className="pds-intro">
        Your account lives on a <strong>host</strong> you choose — it holds your handle and
        your data. Every host is part of the same Atmosphere, and you can move to
        another one later without losing anything.
      </p>

      <ul className="pds-list" aria-label="Choose a hosting provider">
        {PDS_HOSTS.map((h) => {
          const Icon = HOST_ICONS[h.icon] || Server
          const isRedir = redirecting === h.id
          return (
            <li key={h.id}>
              <button
                type="button"
                className="pds-host"
                onClick={() => select(h)}
                disabled={!!redirecting}
              >
                <span className="pds-host-icon" aria-hidden="true">
                  <Icon size={19} strokeWidth={2} />
                </span>
                <span className="pds-host-main">
                  <span className="pds-host-name">
                    {h.name}
                    {h.recommended && <span className="pds-host-badge">Recommended</span>}
                  </span>
                  <span className="pds-host-meta">
                    <MapPin size={12} strokeWidth={2} /> {h.region}
                  </span>
                </span>
                <span className="pds-host-go">
                  {isRedir ? <span className="tiny muted">Redirecting…</span> : <ChevronRight size={18} />}
                </span>
              </button>
            </li>
          )
        })}
      </ul>

      <p className="pds-fine">
        New to all this? <strong>Bluesky</strong> is the easiest place to start. You’ll
        pick your handle and password on their secure page, then land back here signed in.
      </p>
    </div>
  )
}
