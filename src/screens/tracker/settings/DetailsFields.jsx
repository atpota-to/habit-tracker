// A tracker's details: its name, the question a check-in asks, a
// description, its emoji and its colour (D8, DD4; settings P4.5). Each piece
// edits the shared draft through `form` (hooks/useCreateTracker.js or
// hooks/useTrackerSettings.js): { draft, patch, patchConfig, setDraft, locks,
// mode, surface }.
import { useId, useMemo } from 'react'
import { Field, FieldLabel, PickGroup, Swatches, TextArea } from '../../../ui'
import { namePlaceholder } from '../../../utils/trackerDraft.js'
import { kindOf, questionFor, shapeOf } from '../../../utils/trackerForm.js'
import { namePlaceholderFor } from '../../../utils/connectionForm.js'
import { suggestEmojis } from '../../../utils/emojiSearch.js'
import s from './Form.module.css'

export const NAME_MAX = 100
export const DESCRIPTION_MAX = 1000
export const PROMPT_MAX = 120

export function NameField({ form, autoFocus = false, inputRef }) {
  const { draft, patch } = form
  return (
    <Field
      ref={inputRef}
      label="Name"
      value={draft.name}
      maxLength={NAME_MAX}
      placeholder={kindOf(draft) === 'auto' ? namePlaceholderFor(draft.connection) : namePlaceholder(draft.substrate, draft.inputMethod)}
      autoComplete="off"
      autoFocus={autoFocus}
      onChange={(e) => patch({ name: e.target.value })}
    />
  )
}

export function PromptField({ form, inSpace = false }) {
  const { draft, patch } = form
  // The stand-in a check-in words from the name, shown as the example.
  const example = useMemo(() => questionFor({ ...shapeOf(draft), name: draft.name || namePlaceholder(draft.substrate, draft.inputMethod) }), [draft])
  // A tracker that logs itself is never asked about (step 4 and its
  // Check-ins say so), so it has no question to word; nor one in a space
  // (`inSpace`: check-ins are public records, so none can ask about it). A
  // stored one keeps what it had: it is asked again once disconnected.
  if (kindOf(draft) === 'auto' || inSpace) return null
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
