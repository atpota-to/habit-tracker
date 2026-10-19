// The journal composer in the log sheet (plan P6.7; D4b's anatomy, data-map
// §2.9, §3.14): a list tracker's entry. A "pick a word" list asks for its
// word first; then an optional title, the words (TextArea, with the count
// near the lexicon's limit) and up to four photos, each with its alt text.
// Editing an entry keeps or removes each photo it has and can add new ones
// up to four in all.
//
// Controlled: LogSheet.jsx holds the words and writes through the store
// (offline first); the photos are hooks/useJournalPhotos. New photos need a
// connection, and say so offline; the words never wait for one.
import { useId, useRef } from 'react'
import { Button, Field, FieldLabel, IconButton, Icons, PickGroup, Select, TextArea } from '../../ui'
import { usePhotoUrl } from '../../hooks/useJournalPhotos.js'
import { SELECT_AT } from '../../utils/dataset.js'
import { JOURNAL_LIMITS, choiceOptions, photoLabel } from '../../utils/journal.js'
import s from './Journal.module.css'

/** A photo the entry already has: its picture, its words, and Remove (or Keep, once removed). */
function KeptPhoto({ did, img, index, count, removed, onRemove, onKeep }) {
  const { src, fail } = usePhotoUrl(did, img)
  const alt = String(img?.alt || '').trim()
  const which = photoLabel(index, count)
  return (
    <li className={s.photo} data-removed={removed || undefined}>
      <span className={s.thumb}>{src ? <img src={src} alt="" onError={fail} /> : <Icons.noteDoc size={20} />}</span>
      <span className={s.photoWords}>
        <span className={s.photoName}>{removed ? `${which} · removed` : which}</span>
        <span className={s.photoAlt}>{alt || 'No description'}</span>
      </span>
      {removed ? (
        <Button variant="secondary" size="sm" onClick={() => onKeep(index)} aria-label={`Keep ${which.toLowerCase()}`}>
          Keep
        </Button>
      ) : (
        <IconButton label={`Remove ${which.toLowerCase()}`} icon={<Icons.close size={18} />} onClick={() => onRemove(index)} />
      )}
    </li>
  )
}

/** Up to four photos: the ones kept, the new ones with their alt text, and the button that adds them. */
export function JournalPhotos({ photos, did }) {
  const input = useRef(null)
  const headId = useId()
  const lineId = useId()
  const existing = photos.existing || []
  if (!photos.canAttach && !existing.length) return null
  const room = Math.max(0, 4 - photos.total)
  const offline = !photos.online
  const count = existing.length
  const line = offline
    ? 'New photos need a connection. You can save without them.'
    : photos.total
      ? `${photos.total} of 4. ${room ? `Room for ${room} more.` : 'That is the most an entry holds.'}`
      : 'Up to 4, each with a few words for anyone who can’t see it.'
  return (
    <div className={s.photos} role="group" aria-labelledby={headId} aria-describedby={lineId}>
      <FieldLabel id={headId} as="span" note="optional">
        Photos
      </FieldLabel>
      {(existing.length > 0 || photos.drafts.length > 0) && (
        <ul className={s.photoList} role="list">
          {existing.map((p) => (
            <KeptPhoto
              key={`kept-${p.index}`}
              did={did}
              img={p.img}
              index={p.index}
              count={count}
              removed={p.removed}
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
                <IconButton label={`Remove ${which.toLowerCase()}`} icon={<Icons.close size={18} />} onClick={() => photos.remove(d.id)} />
              </li>
            )
          })}
        </ul>
      )}
      {photos.canAttach && (
        <div className={s.addRow}>
          <input ref={input} className={s.fileInput} type="file" accept="image/*" multiple tabIndex={-1} aria-hidden="true" onChange={photos.add} />
          <Button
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
 *   choice, setChoice, photos, did, describedBy, inputRef, edit? }} props
 */
export default function JournalBody({ kind, tracker, text, setText, title, setTitle, choice, setChoice, photos, did, describedBy, inputRef }) {
  const pickId = useId()
  const choices = choiceOptions(tracker.value?.vocabulary || [], choice)
  const isChoice = kind === 'choice'
  return (
    <div className={s.stack}>
      {isChoice &&
        (choices.length > SELECT_AT ? (
          <Select look="sunken" label="Pick one" lead="Pick one" value={choice} onChange={setChoice} options={[{ value: '', label: 'Not picked' }, ...choices.map((c) => ({ value: c, label: c }))]} />
        ) : choices.length ? (
          <div className={s.tight}>
            <FieldLabel id={pickId} as="span">
              Pick one
            </FieldLabel>
            <PickGroup
              labelledBy={pickId}
              value={choice || undefined}
              // A second press on the chosen word lets it go, so a note can stand alone.
              onChange={(c) => setChoice(c === choice ? '' : c)}
              options={choices.map((c) => ({ value: c, label: c }))}
              columns={Math.min(3, choices.length)}
            />
          </div>
        ) : (
          <p className={s.line}>No words to pick from yet. Add them in its settings, or write a note.</p>
        ))}
      <Field label="Title" note="optional" value={title} onChange={(e) => setTitle(e.target.value)} maxLength={JOURNAL_LIMITS.title} autoComplete="off" />
      <TextArea
        ref={inputRef}
        label={isChoice ? 'Note' : 'Entry'}
        note={isChoice ? 'optional' : undefined}
        placeholder={isChoice ? 'Anything to add?' : 'What happened?'}
        rows={kind === 'composer' ? 6 : 4}
        maxLength={JOURNAL_LIMITS.text}
        value={text}
        onChange={(e) => setText(e.target.value)}
        aria-describedby={describedBy}
        // The press on "Add a note" that opened the sheet is the deliberate act,
        // so a touch device keeps this focus (utils/mobileAutofocus.js).
        data-tap-focus=""
      />
      <JournalPhotos photos={photos} did={did} />
    </div>
  )
}
