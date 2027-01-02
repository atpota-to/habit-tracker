// The Bluesky apps to choose from (D-72; no artboard, spec §6 "Which Bluesky
// app"), an app overlay with two uses:
//
//   with a target   "Open in" (@mira.test, or the post you just made) or
//                   "Write it in": a row an app, each a real link that opens it there,
//                   so a long press or a new tab works as on any link. Beside
//                   each, for a profile or a post, a button that copies its
//                   address in that app. Under them, for someone signed in,
//                   Always use the one I pick: ticked, the press that opens
//                   an app saves it as the setting too.
//   with none       the setting itself, from Settings: Ask each time, or one
//                   of them, applied at once.
//
// Every word is utils/bskyApps.js's; the addresses are utils/bskyLinks.js's.
import { useId, useState } from 'react'
import { Button, Checkbox, ChoiceCard, ChoiceGroup, IconButton, Icons, List, ListRow, ResponsiveSheet, RowIcon } from '../../ui'
import { useSignedOut } from '../../hooks/useSignedOut.js'
import { setBskyApp, useTrackers } from '../../state/trackerStore.js'
import { ALWAYS_WORDS, ASK_EACH_TIME, BSKY_APP_ROW, BSKY_APP_SHEET_WORDS, bskyAppChoices, bskyAppOf, copiedWord, copyWords, listWords } from '../../utils/bskyApps.js'
import { bskyAppsFor } from '../../utils/bskyLinks.js'
import { copyLink } from '../friends/share.js'
import { MARKS } from './marks.js'
import s from './AppSheet.module.css'

/** An app's own mark, in the ink around it. The markup is the package's, never anyone's data. */
const Mark = ({ id }) => <span className={s.mark} aria-hidden="true" dangerouslySetInnerHTML={{ __html: MARKS[id] || '' }} />

export default function AppSheet({ open, target = null, onOpened, onClose }) {
  return target ? <OpenIn open={open} target={target} onOpened={onOpened} onClose={onClose} /> : <PickApp open={open} onClose={onClose} />
}

function OpenIn({ open, target, onOpened, onClose }) {
  const signedOut = useSignedOut()
  const [always, setAlways] = useState(false)
  const words = listWords(target)
  const apps = bskyAppsFor(target)
  const draft = target.kind === 'compose'
  const opened = (id) => {
    if (always && !signedOut) setBskyApp(id)
    onClose()
    onOpened?.()
  }
  return (
    <ResponsiveSheet open={open} onClose={onClose} title={words.title} description={words.description}>
      <div className={s.body}>
        <List label="Bluesky apps">
          {apps.map((a) => (
            <ListRow
              key={a.id}
              title={a.name}
              leading={<RowIcon tone="neutral" icon={<Mark id={a.id} />} />}
              href={a.url}
              target="_blank"
              rel="noopener noreferrer"
              onClick={() => opened(a.id)}
              size="lg"
              data-app={a.id}
              trailing={draft ? undefined : <IconButton label={copyWords(a.name)} icon={<Icons.copy size={20} />} variant="bare" onClick={() => copyLink(a.url, copiedWord(a.name))} />}
            />
          ))}
        </List>
        {!signedOut && <Checkbox className={s.always} label={ALWAYS_WORDS.label} description={ALWAYS_WORDS.description} checked={always} onChange={(e) => setAlways(e.target.checked)} />}
      </div>
    </ResponsiveSheet>
  )
}

function PickApp({ open, onClose }) {
  const { settings } = useTrackers()
  const value = bskyAppOf(settings?.value) || ASK_EACH_TIME
  const name = useId()
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={BSKY_APP_ROW}
      description={BSKY_APP_SHEET_WORDS}
      footer={
        <Button full onClick={onClose}>
          Done
        </Button>
      }
    >
      <ChoiceGroup legend={BSKY_APP_ROW} hideLegend name={name} value={value} onChange={setBskyApp}>
        {bskyAppChoices().map((o) => (
          <ChoiceCard key={o.value} value={o.value} title={o.title} icon={MARKS[o.value] ? <Mark id={o.value} /> : undefined} />
        ))}
      </ChoiceGroup>
    </ResponsiveSheet>
  )
}
