// Import from a file (D-28 decision 4, P8.6): a workout's GPX and FIT files
// read in memory and written as its rows. Opened from Import in a workout's
// head (app/overlays.js#openImportSheet) and drawn by app/OverlayHost.jsx (a
// sheet on a phone, a centred dialog from 1000px), as the log sheet is.
//
// Choose files (several at once; Choose more files after) reads them off the
// page (hooks/useWorkoutImport.js over services/routeFiles.js: a Web Worker,
// so a 50 MB file never freezes the page; the body is aria-busy and a polite
// status says "Reading 2 files" meanwhile). Then one checkbox per workout
// found: its day, its row's figure ("10.2 km · 52:10 · 5:07 /km") and the one
// note it needs ("This is a ride.", "Already here.", "Already in Cycling.",
// which starts it unchecked; one already in another tracker can't be picked),
// and a small drawing of its route when the tracker keeps routes. A file that
// can't be read says so in a line naming it, and the status says it too ("4
// runs found. Couldn’t read broken.gpx: …"). At most one privacy sentence:
// what Public means for a route, that routes go to your private space with
// the not-encrypted sentence, or that none is saved here; routes off say
// nothing. Cancel · "Import 2 runs" writes the picked ones through the store
// (trackerStore#importWorkouts, offline first) and closes with a toast.
//
// Nothing read from a file is kept once the sheet closes. The log sheet and
// a manual log never carry a route.
import { memo, useId, useRef } from 'react'
import { Button, Checkbox, CheckboxList, Icons, PrivacyNote, ResponsiveSheet, RowIcon } from '../../../ui'
import { useWorkoutImport } from '../../../hooks/useWorkoutImport.js'
import { IMPORT_ACCEPT } from '../../../utils/route.js'
import { colorIdOf } from '../../../utils/trackerGlyph.js'
import { isWorkout } from '../../../utils/workout.js'
import {
  IMPORT_DESCRIPTION,
  chooseWords,
  commitWords,
  foundWords,
  importPrivacyNote,
  importTitle,
  readingWords,
} from '../../../utils/workoutImport.js'
import { TrackerGlyph } from '../../shared/TrackerGlyph.jsx'
import RouteFigure from '../../shared/RouteFigure.jsx'
import { isReadOnly, readOnlyWords } from '../../../utils/limits.js'
import s from './ImportSheet.module.css'

// One workout found. An archive is hundreds of them, each with its route, so a
// box pressed draws its own row alone.
const Found = memo(function Found({ found: c, tracker, checked, importing, route, toggle }) {
  return (
    <Checkbox
      row
      label={c.label}
      description={
        c.note ? (
          <>
            <span className={s.figure}>{c.figure}</span>
            <span className={s.note}>{c.note}</span>
          </>
        ) : (
          c.figure || undefined
        )
      }
      checked={checked}
      disabled={c.disabled || importing}
      onChange={(e) => toggle(c.id, e.target.checked)}
      trailing={route && c.route ? <RouteFigure size="sm" tracker={tracker} polyline={c.route.polyline} label={c.route.label} /> : undefined}
      className={s.row}
    />
  )
})

export default function ImportSheet({ open, onClose, trackerUri = null }) {
  const imp = useWorkoutImport(trackerUri, { open, onClose })
  const { tracker } = imp
  const input = useRef(null)
  const privacyId = useId()
  const color = tracker ? colorIdOf(tracker) : 'grey'

  // Gone (deleted on another device), read only since it opened, or not a workout.
  if (!tracker || !isWorkout(tracker) || isReadOnly(tracker)) {
    return (
      <ResponsiveSheet
        open={open}
        onClose={onClose}
        title="Import"
        footer={
          <Button variant="secondary" onClick={onClose}>
            Close
          </Button>
        }
      >
        <p className={s.line}>{!tracker ? 'This tracker is gone.' : tracker.value?.archivedAt ? 'This tracker is archived.' : tracker.overLimit ? readOnlyWords(tracker.overLimit) : 'Only a workout takes files.'}</p>
      </ResponsiveSheet>
    )
  }

  const privacy = importPrivacyNote(imp.writeState)
  // Once read, the status says what came of it: what was found, then every
  // file that couldn't be read ("Couldn’t read broken.gpx: …"), so a read
  // where nothing was found is said too.
  const foundLine = imp.found.length ? foundWords(imp.found, tracker) : ''
  const status = imp.reading
    ? readingWords(imp.readingCount)
    : imp.problems.length
      ? [foundLine && `${foundLine}.`, ...imp.problems].filter(Boolean).join(' ')
      : foundLine
  const canImport = imp.checkedCount > 0 && !imp.reading && imp.writeState !== 'loading'

  const footer = (
    <>
      <Button variant="secondary" onClick={onClose}>
        Cancel
      </Button>
      <Button variant="label" color={color} full busy={imp.importing} busyLabel="Importing" disabled={!canImport} onClick={imp.commit}>
        {commitWords(imp.checkedCount, tracker)}
      </Button>
    </>
  )

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title={importTitle(tracker)}
      description={IMPORT_DESCRIPTION}
      leading={<RowIcon color={color} icon={<TrackerGlyph tracker={tracker} size={22} />} />}
      footer={footer}
    >
      <div className={s.stack} aria-busy={imp.reading ? 'true' : undefined} data-import-body="">
        <div className={s.choose}>
          <input
            ref={input}
            className={s.fileInput}
            type="file"
            data-import=""
            accept={IMPORT_ACCEPT}
            multiple
            tabIndex={-1}
            aria-hidden="true"
            onChange={(e) => {
              imp.choose(e.target.files)
              // The same file can be chosen again (Choose more files).
              e.target.value = ''
            }}
          />
          <Button variant="secondary" size="sm" icon={<Icons.plus size={16} />} onClick={() => input.current?.click()} disabled={imp.importing} aria-describedby={privacy ? privacyId : undefined}>
            {chooseWords(imp.hasFiles)}
          </Button>
          {/* What changes out of sight is said (spec §8): reading, then what was found and what couldn't be read. */}
          <span role="status" className={imp.reading ? s.line : 'sr'}>
            {status}
          </span>
        </div>
        {imp.found.length > 0 && (
          <CheckboxList legend={foundLine} className={s.list}>
            {imp.found.map((c) => (
              <Found key={c.id} found={c} tracker={tracker} checked={imp.isChecked(c)} importing={imp.importing} route={imp.routesShown} toggle={imp.toggle} />
            ))}
          </CheckboxList>
        )}
        {imp.problems.length > 0 && (
          <ul className={s.problems}>
            {imp.problems.map((line, i) => (
              <li key={`${i}:${line}`} className={s.problem}>
                <Icons.alert size={16} />
                <span>{line}</span>
              </li>
            ))}
          </ul>
        )}
        {privacy &&
          (privacy.kind === 'note' ? (
            <p id={privacyId} className={s.line}>
              {privacy.text}
            </p>
          ) : (
            <PrivacyNote id={privacyId} kind={privacy.kind} notEncrypted={privacy.notEncrypted} size="md" className={s.privacy}>
              {privacy.text}
            </PrivacyNote>
          ))}
        {imp.error && (
          <p className={s.error} role="alert">
            <Icons.alert size={16} />
            {imp.error}
          </p>
        )}
      </div>
    </ResponsiveSheet>
  )
}
