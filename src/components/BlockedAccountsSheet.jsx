import { useState, useEffect, useMemo } from 'react'
import Sheet from './Sheet.jsx'
import Row, { List } from './grain/Row.jsx'
import { Ident } from './grain/Avatar.jsx'
import Btn from './grain/Btn.jsx'
import EmptyState from './grain/EmptyState.jsx'
import { useTrackers, unblockUser } from '../state/trackerStore.js'
import { openUserProfile } from '../state/uiStore.js'
import { getProfiles } from '../services/bskyService.js'
import { pushToast } from '../state/toastStore.js'

// Manage the accounts you've blocked: tap a row to view the profile, or Unblock.
// The blocked set is the viewer's own block records from the offline-first store,
// so this works instantly and offline. Profiles resolve via a batched getProfiles.
export default function BlockedAccountsSheet({ open, onClose }) {
  const { blocks } = useTrackers()
  const dids = useMemo(() => blocks.map((b) => b.value?.subject).filter(Boolean), [blocks])
  const [profiles, setProfiles] = useState(new Map())

  useEffect(() => {
    if (!open || !dids.length) return
    let alive = true
    getProfiles(dids).then((m) => alive && setProfiles(m))
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open, dids.join(',')])

  return (
    <Sheet open={open} onClose={onClose} title="Blocked accounts">
      {dids.length === 0 ? (
        // `bare`: the sheet head is already called "Blocked accounts".
        <EmptyState bare>
          You haven’t blocked anyone. Accounts you block are hidden from your feed, profiles and notifications here —
          and they can’t see yours on this app. Everything you log stays a public record on the network.
        </EmptyState>
      ) : (
        <>
          <List>
            {dids.map((did) => {
              const p = profiles.get(did) || { did, handle: '', displayName: '', avatar: '' }
              const name = p.displayName || p.handle || `${did.slice(0, 18)}…`
              return (
                <Row key={did} units={2} rowClassName="g-row--pe">
                  <Ident
                    className="g-grow"
                    src={p.avatar}
                    name={name}
                    handle={p.handle ? `@${p.handle}` : undefined}
                    onPress={() => openUserProfile(did, p)}
                    aria-label={`View ${name}`}
                  />
                  <Btn
                    size="sm"
                    onClick={() => {
                      unblockUser(did)
                      pushToast('Unblocked', 'success')
                    }}
                  >
                    Unblock
                  </Btn>
                </Row>
              )
            })}
          </List>
          <p className="g-lede g-mt-4">
            Blocking hides you from each other on this app’s surfaces. It is not encryption — every record either of you
            writes stays public on the network.
          </p>
        </>
      )}
    </Sheet>
  )
}
