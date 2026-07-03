import { useState, useEffect, useMemo } from 'react'
import { UserX } from 'lucide-react'
import Sheet from './Sheet.jsx'
import { Avatar } from './FeedActivityCard.jsx'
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
        <div className="empty">
          <div className="empty-icon">
            <UserX size={24} />
          </div>
          <h3>No blocked accounts</h3>
          <p className="muted" style={{ marginTop: 6 }}>
            Accounts you block are hidden from your feed, profiles, and notifications here — and they can’t see yours on
            this app. Everything you log stays a public record on the network.
          </p>
        </div>
      ) : (
        <div className="people-list">
          {dids.map((did) => {
            const p = profiles.get(did) || { did, handle: '', displayName: '', avatar: '' }
            return (
              <div key={did} className="people-row">
                <div
                  className="row grow"
                  style={{ gap: 10, minWidth: 0, cursor: 'pointer' }}
                  onClick={() => openUserProfile(did, p)}
                  onKeyDown={(e) => (e.key === 'Enter' || e.key === ' ') && (e.preventDefault(), openUserProfile(did, p))}
                  role="button"
                  tabIndex={0}
                >
                  <Avatar src={p.avatar} name={p.displayName || p.handle || did} size={32} />
                  <div className="grow" style={{ minWidth: 0 }}>
                    <div className="people-name truncate">{p.displayName || p.handle || `${did.slice(0, 18)}…`}</div>
                    {p.handle && <div className="people-handle truncate">@{p.handle}</div>}
                  </div>
                </div>
                <button
                  className="follow-btn following"
                  onClick={() => {
                    unblockUser(did)
                    pushToast('Unblocked', 'success')
                  }}
                >
                  Unblock
                </button>
              </div>
            )
          })}
        </div>
      )}
    </Sheet>
  )
}
