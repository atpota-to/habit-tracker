import { useState } from 'react'
import Row, { Group } from './mt/Row.jsx'
import { PDS_HOSTS } from '../config/pdsHosts.js'

// The "create a new account" step on the sign-in page. Picking a host hands
// its base URL to onCreate() (Login's login()), which OAuth-redirects the
// visitor to that host's authorize page — where the AT Protocol
// account-creation flow actually lives. We collect no handle and no password;
// the host does.
//
// MULTITRACK: a host is a ROW — name, where its servers are, and either the
// word "Recommended" or "Redirecting…" at the end. No cards, no tinted icon
// tiles, no badge pill (there are no pills).
export default function PdsHostChooser({ onCreate }) {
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
    <>
      <p className="mt-copy mt-dim mt-mb-3">
        Your account lives on a <b>host</b> you pick. It holds your handle and your data. Every host connects
        to the same network, so you can move to another one later and keep everything.
      </p>

      <div role="group" aria-label="Choose a hosting provider">
        <Group>
          {PDS_HOSTS.map((h) => {
            const isRedir = redirecting === h.id
            return (
              <Row
                key={h.id}
                k={h.name}
                v={h.region}
                t={isRedir ? 'Redirecting…' : h.recommended ? 'Recommended' : '›'}
                disabled={!!redirecting}
                onClick={() => select(h)}
                ariaLabel={`Create an account on ${h.name}, ${h.region}`}
              />
            )
          })}
        </Group>
      </div>

      <p className="mt-copy mt-dim mt-mt-3">
        You’ll choose a handle and password on the host’s own page, then come back here signed in.
      </p>
    </>
  )
}
