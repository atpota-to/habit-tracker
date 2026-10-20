// The journal composer in the log sheet (plan P6.7; D4b's anatomy, data-map
// §2.9, §3.14): a list tracker's entry. A "pick a word" list asks for its
// word first (None lets a note stand alone); then an optional title, the
// words (a TextArea with the count near the lexicon's limit; a one-line Note
// beside a pick) and up to four
// photos, each with its alt text. Editing an entry keeps or removes each
// photo it has and can add new ones up to four in all.
//
// Controlled: LogSheet.jsx holds the words and writes through the store
// (offline first); the photos are hooks/useJournalPhotos. New photos need a
// connection, and say so offline; the words never wait for one. A tracker in
// a private space takes no photos yet (utils/journal.js#SPACE_PHOTOS).
import { useId, useRef } from 'react'
import { Button, Field, FieldLabel, IconButton, Icons, PickGroup, Select, TextArea } from '../../ui'
import { usePhotoUrl } from '../../hooks/useJournalPhotos.js'
import { SELECT_AT } from '../../utils/dataset.js'
import { JOURNAL_LIMITS, choiceOptions, photoLabel } from '../../utils/journal.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import s from './Journal.module.css'

// Move focus once React has drawn the change that took the focused control away.
const afterPaint = (fn) => (typeof requestAnimationFrame === 'function' ? requestAnimationFrame(fn) : setTimeout(fn, 0))

/**
 * A photo the entry already has: its picture, its words, and one button that
 * turns between Remove and Keep (the same button, so focus stays on it). Keep
 * waits while four photos are already going on the entry.
 */
function KeptPhoto({ did, img, index, count, removed, canKeep, fullId, onRemove, onKeep }) {
  const { src, fail } = usePhotoUrl(did, img)
  const alt = String(img?.alt || '').trim()
  const which = photoLabel(index, count)
  const blocked = removed && !canKeep
  return (
    <li className={s.photo} data-removed={removed || undefined}>
      <span className={s.thumb}>{src ? <img src={src} alt="" onError={fail} /> : <Icons.noteDoc size={20} />}</span>
      <span className={s.photoWords}>
        <span className={s.photoName}>{removed ? `${which} · removed` : which}</span>
        <span className={s.photoAlt}>{alt || 'No description'}</span>
      </span>
      <Button
        variant="secondary"
        size="sm"
        aria-label={`${removed ? 'Keep' : 'Remove'} ${which.toLowerCase()}`}
        aria-disabled={blocked ? 'true' : undefined}
        aria-describedby={blocked ? fullId : undefined}
        onClick={() => {
          if (!removed) onRemove(index)
          else if (!blocked) onKeep(index)
        }}
      >
        {removed ? 'Keep' : 'Remove'}
      </Button>
    </li>
  )
}

/**
 * Up to four photos: the ones kept, the new ones with their alt text, and the
 * button that adds them. `locked` is why none can go on (a private space).
 */
export function JournalPhotos({ photos, did, locked = '' }) {
  const input = useRef(null)
  const listRef = useRef(null)
  const addRef = useRef(null)
  const headId = useId()
  const lineId = useId()
  const existing = photos.existing || []
  if (!photos.canAttach && !existing.length && !locked) return null
  const max = JOURNAL_LIMITS.photos
  const room = Math.max(0, max - photos.total)
  const offline = !photos.online
  const count = existing.length
  let line
  if (locked) line = locked
  else if (offline) line = 'New photos need a connection. You can save without them.'
  else if (photos.total > max) line = `${photos.total} of ${max}. Remove one to save.`
  else if (photos.total) line = `${photos.total} of ${max}. ${room ? `Room for ${room} more.` : 'That is the most an entry holds.'}`
  else line = `Up to ${max}, each with a few words for anyone who can’t see it.`

  // A removed draft takes its row with it: focus the photo now in its place,
  // the one before, else Add photos, else a kept photo's button.
  const removeDraft = (id, i) => {
    photos.remove(id)
    afterPaint(() => {
      const list = listRef.current
      const drafts = [...(list?.querySelectorAll('li[data-draft]') || [])]
      const row = drafts[i] || drafts[i - 1]
      const add = addRef.current && !addRef.current.disabled ? addRef.current : null
      const kept = [...(list?.querySelectorAll('li:not([data-draft]) button') || [])].pop()
      const target = row?.querySelector('button[aria-label^="Remove"]') || add || kept
      target?.focus()
    })
  }

  return (
    <div className={s.photos} role="group" aria-labelledby={headId} aria-describedby={lineId}>
      <FieldLabel id={headId} as="span" note={locked ? undefined : 'optional'}>
        Photos
      </FieldLabel>
      {(existing.length > 0 || photos.drafts.length > 0) && (
        <ul ref={listRef} className={s.photoList} role="list">
          {existing.map((p) => (
            <KeptPhoto
              key={`kept-${p.index}`}
              did={did}
              img={p.img}
              index={p.index}
              count={count}
              removed={p.removed}
              canKeep={photos.total < max}
              fullId={lineId}
              onRemove={photos.removeExisting}
              onKeep={photos.keepExisting}
            />
          ))}
          {photos.drafts.map((d, i) => {
            const which = `New photo ${i + 1}`
            return (
              <li key={d.id} className={s.photo} data-draft="">
                <span className={s.thumb}>
                  <img src={d.previewUrl} alt="" />
                </span>
                <Field
                  className={s.altField}
                  label={`Describe ${which.toLowerCase()}`}
                  placeholder="What it shows"
                  value={d.alt}
                  maxLength={JOURNAL_LIMITS.alt}
                  onChange={(e) => photos.setAlt(d.id, e.target.value)}
                />
                <IconButton label={`Remove ${which.toLowerCase()}`} icon={<Icons.close size={18} />} onClick={() => removeDraft(d.id, i)} />
              </li>
            )
          })}
        </ul>
      )}
      {photos.canAttach && !locked && (
        <div className={s.addRow}>
          <input ref={input} className={s.fileInput} type="file" accept="image/*" multiple tabIndex={-1} aria-hidden="true" onChange={photos.add} />
          <Button
            ref={addRef}
            variant="secondary"
            size="sm"
            icon={<Icons.plus size={16} />}
            onClick={() => input.current?.click()}
            disabled={photos.full || offline}
          >
            {photos.total ? 'Add another photo' : 'Add photos'}
          </Button>
        </div>
      )}
      <p id={lineId} className={s.line}>
        {line}
      </p>
    </div>
  )
}

/**
 * @param {{ kind: 'note'|'composer'|'choice', tracker, text, setText, title, setTitle,
 *   choice, setChoice, photos, did, describedBy, inputRef, error?: string,
 *   photosLocked?: string }} props
 *   `error` is why it can't be saved yet, shown on the words once Log it was
 *   pressed; `photosLocked` is why no photo can go on (a private space).
 */
export default function JournalBody({ kind, tracker, text, setText, title, setTitle, choice, setChoice, photos, did, describedBy, inputRef, error = '', photosLocked = '' }) {
  const pickId = useId()
  const choices = choiceOptions(tracker.value?.vocabulary || [], choice)
  const isChoice = kind === 'choice'
  // "None" is a choice of its own, so a word picked by mistake (or on an entry
  // being edited) can be let go and the note stand alone.
  const NONE = { value: '', label: 'None' }
  return (
    <div className={s.stack}>
      {isChoice &&
        (choices.length > SELECT_AT ? (
          <Select look="sunken" label="Pick one" lead="Pick one" value={choice} onChange={setChoice} options={[NONE, ...choices.map((c) => ({ value: c, label: c }))]} />
        ) : choices.length ? (
          <div className={s.tight}>
            <FieldLabel id={pickId} as="span">
              Pick one
            </FieldLabel>
            <PickGroup
              labelledBy={pickId}
              color={colorIdOf(tracker)}
              value={choice || ''}
              onChange={setChoice}
              options={[...choices.map((c) => ({ value: c, label: c })), NONE]}
              columns={Math.min(3, choices.length + 1)}
            />
          </div>
        ) : (
          <p className={s.line}>No words to pick from yet. Add them in its settings, or write a note.</p>
        ))}
      <Field label="Title" note="optional" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={JOURNAL_LIMITS.title} autoComplete="off" />
      {isChoice ? (
        // A note beside a pick is a line, as on every other log sheet (D4b's
        // Note), which keeps the sheet short enough for the privacy sentence
        // to show above the foot in a desktop dialog.
        <Field
          ref={inputRef}
          label="Note"
          note="optional"
          placeholder="Anything to add?"
          maxLength={JOURNAL_LIMITS.text}
          value={text}
          onChange={(e) => setText(e.target.value)}
          error={error || undefined}
          aria-describedby={describedBy}
          autoComplete="off"
        />
      ) : (
        <TextArea
          ref={inputRef}
          label="Entry"
          placeholder="What happened?"
          rows={kind === 'composer' ? 6 : 4}
          maxLength={JOURNAL_LIMITS.text}
          value={text}
          onChange={(e) => setText(e.target.value)}
          error={error || undefined}
          aria-describedby={describedBy}
          // The press on "Add a note" that opened the sheet is the deliberate act,
          // so a touch device keeps this focus (utils/mobileAutofocus.js).
          data-tap-focus=""
        />
      )}
      <JournalPhotos photos={photos} did={did} locked={photosLocked} />
    </div>
  )
}
