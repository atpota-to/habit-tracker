import { useState } from 'react'
import Row, { Group } from './grain/Row.jsx'
import Badge from './grain/Badge.jsx'
import { PDS_HOSTS } from '../config/pdsHosts.js'

// The "create a new account" step on the sign-in page. Picking a host hands its
// base URL to onCreate() (Login's login()), which OAuth-redirects the visitor to
// that host's authorize page — where the AT Protocol account-creation flow
// actually lives. We don't collect a handle or password here; the host does.
//
// In Grain a host is a row: name and region on the left, "Recommended" or
// "Redirecting…" on the right. No cards, no tinted icon tiles.
// `onBack` is still accepted from Login for compatibility; the sheet head's
// close X is the single way back to sign-in.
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
      {/* The sheet head's close X already goes back to sign-in, so a second
          "Back to sign in" row 50px below it was two ways out of one screen. */}
      <p className="g-lede g-mt-5">
        Your account lives on a <b>host</b> you pick. It holds your handle and your data. Every host connects to
        the same Atmosphere, so you can move to another one later and keep everything.
      </p>

      <div className="g-mt-4" role="group" aria-label="Choose a hosting provider">
        <Group>
          {PDS_HOSTS.map((h) => {
            const isRedir = redirecting === h.id
            return (
              <Row
                key={h.id}
                label={h.name}
                sub={h.region}
                value={isRedir ? 'Redirecting…' : h.recommended ? <Badge>Recommended</Badge> : undefined}
                tone={isRedir ? 'quiet' : 'ink'}
                chevron={!isRedir}
                disabled={!!redirecting}
                onPress={() => select(h)}
              />
            )
          })}
        </Group>
      </div>

      {/* "Recommended" is already on the Bluesky row — this says the part the
          badge cannot: what happens after you tap it. */}
      <p className="g-lede g-mt-4">
        You’ll choose a handle and password on the host’s own page, then come back here signed in.
      </p>
    </>
  )
}
