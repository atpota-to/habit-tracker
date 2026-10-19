// ComposePreview: what a Bluesky post would say, before the composer exists
// (P6.14 builds the real one: edit the message, remove mentions, the link
// card, post). The store asks for it on a tracker's first auto-share and from
// "preview a share". Post is disabled, so nothing is published from here and
// nothing is marked as shared: the next share asks again.
import { Button, ResponsiveSheet } from '../ui'
import s from './ComposePreview.module.css'

const hostOf = (link) => {
  try {
    return new URL(link).host
  } catch {
    return ''
  }
}

export default function ComposePreview({ open, payload, onClose }) {
  const p = payload || {}
  const card = p.embed?.external
  const link = card?.uri || p.link || ''
  const mentions = (p.mentions || []).map((m) => `@${m.handle || m.did}`).filter(Boolean)
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Post to Bluesky"
      description="This is what would be posted to your Bluesky account, where anyone can see it."
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button full disabled>
            Post
          </Button>
        </>
      }
    >
      <div className={s.post}>
        {mentions.length > 0 && <p className={s.mentions}>{mentions.join(' ')}</p>}
        <p className={s.message}>{p.message || 'Nothing to post yet.'}</p>
        {card && (
          <div className={s.card}>
            <p className={s.cardTitle}>{card.title}</p>
            {card.description && <p className={s.cardText}>{card.description}</p>}
            {link && <p className={s.cardHost}>{hostOf(link)}</p>}
          </div>
        )}
      </div>
      <p className={s.note}>Posting from here isn’t available yet, so nothing has been shared.</p>
    </ResponsiveSheet>
  )
}
