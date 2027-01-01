// "Add a note" in the check-in (spec §2.2): a sheet (a dialog on desktop)
// with one text area. On a card not answered yet the note waits and is saved
// with the answer; on an answer already logged it is written to that entry.
import { useEffect, useRef, useState } from 'react'
import { NoteInput, PrivacyNote, ResponsiveSheet } from '../../ui'
import { SPACE_COPY } from '../../constants/spaces.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { isSpaceUri } from '../../utils/spaceUri.js'
import s from './Checkin.module.css'

/**
 * Props
 *   open, onClose
 *   tracker     whose answer the note goes with
 *   pending     true when the card isn't answered yet
 *   dropsOnNo   the card has a real no, which keeps no note (D-2: a skip is
 *               never an entry), so the sheet says so
 *   initial     the note so far
 *   onSave(text)
 */
export default function NoteSheet({ open, onClose, tracker, pending = false, dropsOnNo = false, initial = '', onSave }) {
  const [text, setText] = useState(initial)
  const field = useRef(null)
  useEffect(() => {
    if (open) setText(initial || '')
  }, [open, initial])
  const name = String(tracker?.value?.name || '').trim() || 'this answer'
  const isPublic = tracker?.value?.visibility === 'public'
  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={`A note on ${name}`}
      description={pending ? (dropsOnNo ? 'It’s saved with your answer. Saying no drops it.' : 'It’s saved with your answer.') : undefined}
      initialFocus={field}
    >
      {/* The sheet opens on a tap of "Add a note", so the field keeps focus
          on a phone too (utils/mobileAutofocus.js leaves data-tap-focus alone).
          The sheet is portaled outside the card, so the tracker's colour is
          put back here for the note's button (the label solid). */}
      <div data-tap-focus="" data-label={colorIdOf(tracker)}>
        <NoteInput
          ref={field}
          value={text}
          onChange={setText}
          onLog={(v) => onSave?.(v)}
          logLabel={pending ? 'Keep the note' : 'Save the note'}
          allowEmpty={!!initial}
          label="Note"
          hideLabel
          placeholder="How did it go?"
          surface="page"
          rows={4}
          maxLength={3000}
        />
      </div>
      {isSpaceUri(tracker?.uri) ? (
        <PrivacyNote kind="space" notEncrypted={SPACE_COPY.notEncrypted} className={s.notePrivacy}>
          The note is in your private space, like the answer.
        </PrivacyNote>
      ) : (
        <PrivacyNote kind={isPublic ? 'public' : 'off-profile'} className={s.notePrivacy}>
          {isPublic ? 'The note is public, like the answer.' : 'The note is off your profile, like the answer.'}
        </PrivacyNote>
      )}
    </ResponsiveSheet>
  )
}
