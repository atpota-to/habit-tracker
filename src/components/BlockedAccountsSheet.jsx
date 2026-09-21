import { useState, useEffect, useMemo } from 'react'
import PageFrame from './PageFrame.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Avatar from './mt/Avatar.jsx'
import Empty from './mt/Empty.jsx'
import { useClosePage } from '../hooks/useClosePage.js'
import { useTrackers, unblockUser } from '../state/trackerStore.js'
import { openUserProfile } from '../state/uiStore.js'
import { getProfiles } from '../services/bskyService.js'
import { pushToast } from '../state/toastStore.js'

// The accounts you've blocked — the page at /settings/blocked, opened from
// Settings' moderation rows (Back returns to Settings). Tap the name to see
// the profile, or unblock. The set is your own block records from the
// offline-first store, so this works instantly and offline; the names resolve
// through a batched getProfiles.
export default function BlockedAccountsSheet() {
  const close = useClosePage('/settings')
  const { blocks } = useTrackers()
  const dids = useMemo(() => blocks.map((b) => b.value?.subject).filter(Boolean), [blocks])
  const [profiles, setProfiles] = useState(new Map())

  useEffect(() => {
    if (!dids.length) return
    let alive = true
    getProfiles(dids).then((m) => alive && setProfiles(m))
    return () => {
      alive = false
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [dids.join(',')])

  return (
    <PageFrame title="Blocked accounts" back="Settings" onClose={close}>
      {dids.length === 0 ? (
        <Empty
          title="Nobody blocked"
          copy="An account you block is hidden from your feed, profiles and notifications here — and can’t see yours on this app. Everything you log stays a public record on the network."
        />
      ) : (
        <>
          <Group as="ul">
            {dids.map((did) => {
              const p = profiles.get(did) || {
                did,
                handle: '',
                displayName: '',
                avatar: '',
              }
              const name = p.displayName || p.handle || `${did.slice(0, 18)}…`
              return (
                <li key={did}>
                  <Row style={{ gridTemplateColumns: '34px minmax(0, 1fr) auto' }}>
                    <Avatar src={p.avatar} name={name} size={26} />
                    <button
                      type="button"
                      className="mt-ident"
                      onClick={() => openUserProfile(did, p)}
                      aria-label={`View ${name}`}
                    >
                      <span className="mt-ellipsis">{name}</span>
                      {p.handle ? <span className="mt-meta mt-dim mt-ellipsis">@{p.handle}</span> : null}
                    </button>
                    <Btn
                      variant="line"
                      size="s"
                      ariaLabel={`Unblock ${name}`}
                      onClick={() => {
                        unblockUser(did)
                        pushToast('Unblocked', 'success')
                      }}
                    >
                      Unblock
                    </Btn>
                  </Row>
                </li>
              )
            })}
          </Group>
          <p className="mt-copy mt-dim mt-mt-3">
            Blocking hides you from each other on this app’s surfaces. It is not encryption — every record either of you
            writes stays public on the network.
          </p>
        </>
      )}
    </PageFrame>
  )
}
