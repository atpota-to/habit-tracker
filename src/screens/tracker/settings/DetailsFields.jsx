// A tracker's details: its name, the question a check-in asks, a
// description, its emoji and its colour (D8, DD4; settings P4.5), and a
// workout's sport in its settings (D-28; New tracker asks it in step 1).
// Each piece edits the shared draft through `form` (hooks/useCreateTracker.js
// or hooks/useTrackerSettings.js): { draft, patch, patchConfig, setDraft,
// locks, mode, surface }.
import { useId, useMemo } from 'react'
import { Field, FieldLabel, PickGroup, Select, Swatches, TextArea } from '../../../ui'
import { namePlaceholder } from '../../../utils/trackerDraft.js'
import { kindOf, logsItself, questionFor, setSport, shapeOf } from '../../../utils/trackerForm.js'
import { libraryById } from '../../../utils/library.js'
import { SPORTS, getSport } from '../../../utils/workout.js'
import { namePlaceholderFor } from '../../../utils/connectionForm.js'
import { suggestEmojis } from '../../../utils/emojiSearch.js'
import s from './Form.module.css'

export const NAME_MAX = 100
export const DESCRIPTION_MAX = 1000
export const PROMPT_MAX = 120

// The example a Name offers: what it counts from, a workout's template name
// ("Running", "Swimming"), else the kind's.
function nameExample(draft) {
  const k = kindOf(draft)
  if (k === 'auto') return namePlaceholderFor(draft.connection)
  if (libraryById(k)) return libraryById(k).name
  if (k === 'workout') return (getSport(draft.config?.sport) || SPORTS[0]).name
  return namePlaceholder(draft.substrate, draft.inputMethod)
}

export function NameField({ form, autoFocus = false, inputRef }) {
  const { draft, patch } = form
  return (
    <Field
      ref={inputRef}
      label="Name"
      value={draft.name}
      maxLength={NAME_MAX}
      placeholder={nameExample(draft)}
      autoComplete="off"
      autoFocus={autoFocus}
      onChange={(e) => patch({ name: e.target.value })}
    />
  )
}

const capFirst = (x) => (x ? x[0].toUpperCase() + x.slice(1) : x)

/**
 * A workout's sport (D-28, settings): it changes the words, the figure a row
 * reads (a pace or a speed), what a cadence counts and the metrics' default
 * words, never a stored figure (trackerForm.setSport). A sport another app
 * wrote that this one doesn't know stays offered as it is.
 */
export function SportField({ form }) {
  const { draft, setDraft, locks } = form
  const stored = String(draft.config?.sport || '').trim()
  const known = SPORTS.some((x) => x.id === stored)
  const options = [
    ...(!stored ? [{ value: '', label: 'Choose one', disabled: true }] : []),
    ...(stored && !known ? [{ value: stored, label: capFirst(stored) }] : []),
    ...SPORTS.map((x) => ({ value: x.id, label: x.label })),
  ]
  return <Select label="Sport" lead="Sport" look="outline" value={stored} options={options} onChange={(sport) => setDraft((d) => setSport(d, sport, { locks }))} />
}

export function PromptField({ form }) {
  const { draft, patch } = form
  // The stand-in a check-in words from the name, shown as the example.
  const example = useMemo(() => questionFor({ ...shapeOf(draft), name: draft.name || namePlaceholder(draft.substrate, draft.inputMethod) }), [draft])
  // A tracker that logs itself is never asked about (step 4 and its
  // Check-ins say so), so it has no question to word. A stored one keeps
  // what it had: it is asked again once disconnected.
  if (logsItself(kindOf(draft))) return null
  return (
    <Field
      label="What the check-in asks"
      value={draft.prompt || ''}
      maxLength={PROMPT_MAX}
      placeholder={example}
      autoComplete="off"
      onChange={(e) => patch({ prompt: e.target.value })}
    />
  )
}

export function DescriptionField({ form }) {
  const { draft, patch } = form
  return (
    <TextArea
      label="Description"
      note="optional"
      rows={2}
      maxLength={DESCRIPTION_MAX}
      value={draft.description || ''}
      onChange={(e) => patch({ description: e.target.value })}
    />
  )
}

export function ColourField({ form }) {
  const { draft, patch, surface = 'page' } = form
  const id = useId()
  return (
    <div className={s.group}>
      <FieldLabel id={id}>Colour</FieldLabel>
      <Swatches labelledBy={id} value={draft.color || 'grey'} onChange={(color) => patch({ color })} surface={surface} />
    </div>
  )
}

/** An emoji for the tracker, from words in its name (optional; none by default). */
export function EmojiField({ form }) {
  const { draft, patch } = form
  const id = useId()
  const options = useMemo(() => {
    const found = suggestEmojis(draft.name || '', 7).map((e) => (typeof e === 'string' ? e : e?.emoji)).filter(Boolean)
    const list = draft.icon && !found.includes(draft.icon) ? [draft.icon, ...found.slice(0, 6)] : found.slice(0, 7)
    return [{ value: '', label: 'None' }, ...list.map((e) => ({ value: e, label: e }))]
  }, [draft.name, draft.icon])
  if (options.length < 2) return null
  return (
    <div className={s.group}>
      <FieldLabel id={id} note="optional">
        Emoji
      </FieldLabel>
      <PickGroup labelledBy={id} options={options} columns={4} value={draft.icon || ''} onChange={(icon) => patch({ icon })} color={draft.color || 'grey'} />
    </div>
  )
}
