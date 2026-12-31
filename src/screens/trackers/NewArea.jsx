// New area (D-27, P8.4; no artboard: built from ResponsiveSheet, ChoiceGroup,
// ChoiceCard, Field and CheckboxList). Grouped by area, Trackers' New area
// opens it, in two steps:
//
//   Start from   Start empty, or an area template (constants/areaTemplates.js,
//                each its name and its blurb); a choice only chooses, by
//                pointer or by the arrow keys, and Next (or Enter) goes on,
//                as New tracker's What kind does
//   the area     its Name (the template's, to change), and for a template
//                Its trackers, every one ticked: one you already have joins
//                the area instead of a second being made
//                (utils/areas.js#templateDraft). Under them, Who can see it for
//                each new one that has no default: a health tracker, a
//                workout's heart rate (D-35, #templatePicks)
//
// Make the area writes it through the offline-first store (createArea, or
// seedArea: the new trackers one at a time, then the area in the template's
// order), so it works offline, then opens the area's page, which is the
// confirmation (no toast). Its trackers, their order, its name and its
// description are changed there.
import { useEffect, useId, useMemo, useRef, useState } from 'react'
import { Button, Checkbox, CheckboxList, ChoiceCard, ChoiceGroup, Field, ResponsiveSheet, Select } from '../../ui'
import { createArea, seedArea, useDefaultVisibility, useTrackers } from '../../state/trackerStore.js'
import { openArea } from '../../app/nav.js'
import { AREA_TEMPLATES, getAreaTemplate } from '../../constants/areaTemplates.js'
import { AREA_WORDS, areaFolders, templateDraft, templatePicks } from '../../utils/areas.js'
import { pickEachWords } from '../../utils/healthData.js'
import { tooManyWords } from '../../utils/limits.js'
import { clampText } from '../../utils/trackerDraft.js'
import { VISIBILITY_MEANS } from '../../utils/trackerForm.js'
import { isTouchDevice } from '../../utils/device.js'
import s from './Trackers.module.css'

/** An area's name: the folder lexicon's limits (graphemes, bytes), as its settings hold it. */
const NAME_MAX = 100
const NAME_BYTES = 200
const EMPTY = 'empty'
const WHO = [
  { value: 'public', label: 'Public' },
  { value: 'unlisted', label: 'Off your profile' },
]

const cleanName = (name) => clampText(String(name || '').trim(), NAME_MAX, NAME_BYTES).trim()

/**
 * The New area sheet.
 *
 * @param {{ open: boolean, onClose: () => void }} props
 */
export default function NewAreaSheet({ open, onClose }) {
  const { trackers, folders, room } = useTrackers()
  const starts = useDefaultVisibility()
  // The example name only while there is no area yet, as FolderChoice shows it.
  const hasAreas = useMemo(() => areaFolders(folders).length > 0, [folders])
  const [step, setStep] = useState('from') // 'from' | 'area'
  const [from, setFrom] = useState(EMPTY) // EMPTY or a template's id
  const [seeded, setSeeded] = useState(null) // the choice the name and the checklist were made from
  const [name, setName] = useState('')
  const [draft, setDraft] = useState([])
  const [busy, setBusy] = useState(false)
  const [tried, setTried] = useState(false)
  const [touch] = useState(() => isTouchDevice())
  const formId = useId()
  const formRef = useRef(null)
  const nameRef = useRef(null)
  const backRef = useRef(null)
  const choicesRef = useRef(null)
  // Where focus goes once a step is drawn: the step's first control.
  const focusNext = useRef(null)

  // Each opening starts afresh.
  useEffect(() => {
    if (!open) return
    setStep('from')
    setFrom(EMPTY)
    setSeeded(null)
    setName('')
    setDraft([])
    setTried(false)
  }, [open])

  // A step that has just been drawn takes focus: its first control (the
  // choices go with the first step, and Back returns to the one chosen).
  useEffect(() => {
    const want = focusNext.current
    if (!want) return
    focusNext.current = null
    if (want === 'name') nameRef.current?.focus()
    else if (want === 'back') backRef.current?.focus()
    else if (want === 'choice') choicesRef.current?.querySelector('input:checked')?.focus()
  }, [step])

  const template = from === EMPTY ? null : getAreaTemplate(from)
  const clean = cleanName(name)
  const blocker = clean ? '' : 'Give the area a name'
  const picks = template ? templatePicks(draft) : []
  const unpicked = picks.filter((p) => !p.value)
  // More to make than the free limit leaves room for (D-40).
  const toMake = template ? draft.filter((r) => r.checked && !r.existing).length : 0
  const over = room.trackers !== null && toMake > room.trackers ? tooManyWords(toMake, room.trackers) : ''

  // The second step, from a choice: the template's name and checklist, made
  // afresh unless it is the choice they were last made from (Back, then Next).
  const goOn = () => {
    const id = template ? template.id : EMPTY
    setFrom(id)
    if (seeded !== id) {
      setName(template ? template.name : '')
      setDraft(template ? templateDraft(template, { trackers, starts }) : [])
      setSeeded(id)
      setTried(false)
    }
    // Typing a name is what's left for Start empty; a template's name is
    // there already, so on a touch screen the keyboard stays down.
    focusNext.current = template && touch ? 'back' : 'name'
    setStep('area')
  }
  const back = () => {
    if (busy) return
    focusNext.current = 'choice'
    setStep('from')
  }
  const close = () => {
    if (!busy) onClose()
  }
  const tick = (presetId, on) => setDraft((rows) => rows.map((r) => (r.presetId === presetId ? { ...r, checked: on } : r)))

  const pick = (p, value) => setDraft((rows) => rows.map((r) => (r.presetId === p.presetId ? { ...r, [p.key]: value } : r)))

  const make = async (e) => {
    e?.preventDefault?.()
    if (busy) return
    if (step === 'from') {
      goOn()
      return
    }
    if (blocker) {
      setTried(true)
      nameRef.current?.focus()
      return
    }
    if (over) {
      setTried(true)
      formRef.current?.querySelector('input[type="checkbox"]')?.focus()
      return
    }
    if (unpicked.length) {
      setTried(true)
      formRef.current?.querySelector('select[data-unpicked]')?.focus()
      return
    }
    setBusy(true)
    let folder = null
    try {
      // A template with nothing ticked is an empty area with its name.
      folder = template ? (await seedArea({ name: clean, draft }))?.folder : await createArea({ name: clean })
    } finally {
      setBusy(false)
    }
    if (!folder) return
    // The area's page is the confirmation.
    onClose()
    openArea(folder)
  }

  const choices = useMemo(
    () => [
      { id: EMPTY, title: 'Start empty' },
      ...AREA_TEMPLATES.map((t) => ({ id: t.id, title: t.name, description: t.blurb })),
    ],
    [],
  )

  return (
    <ResponsiveSheet
      open={open}
      onClose={close}
      title={AREA_WORDS.newArea}
      footer={
        step === 'from' ? (
          <>
            <Button variant="secondary" onClick={close}>
              Cancel
            </Button>
            <Button type="submit" form={formId} full>
              Next
            </Button>
          </>
        ) : (
          <>
            <Button ref={backRef} variant="secondary" onClick={back} disabled={busy}>
              Back
            </Button>
            {/* Pressed without a name, the name field says why (its error) and takes focus. */}
            <Button type="submit" form={formId} full busy={busy} busyLabel="Making the area">
              Make the area
            </Button>
          </>
        )
      }
    >
      <form id={formId} ref={formRef} className={s.folderForm} onSubmit={make} noValidate>
        {step === 'from' ? (
          <div ref={choicesRef}>
            <ChoiceGroup legend="Start from" value={from} onChange={setFrom}>
              {choices.map((c) => (
                <ChoiceCard key={c.id} value={c.id} title={c.title} description={c.description} align={c.description ? 'start' : 'center'} />
              ))}
            </ChoiceGroup>
          </div>
        ) : (
          <>
            {/* Next's press brings it in to type into, so the mobile
                autofocus guard (utils/mobileAutofocus.js) leaves its focus. */}
            <Field
              ref={nameRef}
              data-tap-focus=""
              label="Name"
              value={name}
              maxLength={NAME_MAX}
              placeholder={hasAreas ? undefined : 'Body'}
              autoComplete="off"
              error={tried && blocker ? blocker : undefined}
              onChange={(e) => setName(e.target.value)}
            />
            {template && draft.length > 0 && (
              <CheckboxList legend="Its trackers">
                {draft.map((r) => (
                  <Checkbox
                    key={r.presetId}
                    row
                    label={r.name}
                    description={r.description || undefined}
                    checked={r.checked}
                    disabled={busy}
                    onChange={(e) => tick(r.presetId, e.target.checked)}
                  />
                ))}
              </CheckboxList>
            )}
            {template && (
              <p role="status" className={s.areaWhoNote}>
                {over}
              </p>
            )}
            {picks.length > 0 && (
              <section aria-labelledby={`${formId}-who`} className={s.areaWho}>
                <h3 id={`${formId}-who`} className={s.areaWhoTitle}>
                  Who can see it
                </h3>
                <ul className={s.areaWhoList}>
                  {picks.map((p) => (
                    <li key={p.id} className={s.areaWhoRow}>
                      <span className={s.areaWhoName}>{p.name}</span>
                      <Select
                        look="sunken"
                        label={`${p.name}: who can see it`}
                        placeholder="Choose"
                        value={p.value}
                        options={WHO}
                        disabled={busy}
                        onChange={(v) => pick(p, v)}
                        data-unpicked={p.value ? undefined : ''}
                        aria-describedby={`${formId}-means${tried && !p.value ? ` ${formId}-missing` : ''}`}
                      />
                    </li>
                  ))}
                </ul>
                <p id={`${formId}-means`} className={s.areaWhoNote}>
                  {VISIBILITY_MEANS}
                </p>
                <p id={`${formId}-missing`} role="status" className={s.areaWhoNote}>
                  {tried ? pickEachWords(unpicked.map((p) => p.name)) : ''}
                </p>
              </section>
            )}
          </>
        )}
      </form>
    </ResponsiveSheet>
  )
}
