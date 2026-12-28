// A tracker's details: its emoji and name, the question a check-in asks, a
// description and its colour (D8, DD4; settings P4.5; the emoji and any
// colour D-36), and a workout's sport in its settings (D-28; New tracker
// asks it in step 1). Each piece edits the shared draft through `form`
// (hooks/useCreateTracker.js or hooks/useTrackerSettings.js): { draft,
// patch, patchConfig, setDraft, locks, mode, surface }.
import { useId, useMemo, useState } from 'react'
import { Emoji, Field, FieldLabel, Icons, LABEL_NAMES, Select, Swatches, TextArea, labelAttr } from '../../../ui'
import { namePlaceholder } from '../../../utils/trackerDraft.js'
import { kindOf, logsItself, questionFor, setSport, shapeOf } from '../../../utils/trackerForm.js'
import { libraryById } from '../../../utils/library.js'
import { SPORTS, getSport } from '../../../utils/workout.js'
import { namePlaceholderFor } from '../../../utils/connectionForm.js'
import { isCustomLabel } from '../../../utils/labels.js'
import { colorIdOf, draftAsTracker, emojiFor, emojiOf } from '../../../utils/trackerGlyph.js'
import EmojiSheet from '../../shared/EmojiSheet.jsx'
import ColourSheet from '../../shared/ColourSheet.jsx'
import { PRESET_COLOURS } from '../../../utils/pickers.js'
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

/**
 * The emoji a draft wears (D-36): its own, else in a tracker's settings the
 * one its kind stands in as (what every screen draws for a tracker with
 * none, never written until one is picked). '' in New tracker until one is
 * picked: a new tracker has to have its own.
 */
export function draftEmoji(draft, mode) {
  return emojiOf(draft?.icon) || (mode === 'create' ? '' : emojiFor(draftAsTracker(draft)))
}

/**
 * The tracker's emoji, beside its name (D-36): a button the size of a
 * field that opens Pick an emoji. New tracker's Next opens it too while
 * there is none (`data-emoji-button`, screens/create/NewTracker.jsx).
 */
function EmojiButton({ form }) {
  const { draft, patch, mode } = form
  const id = useId()
  const [open, setOpen] = useState(false)
  const shown = draftEmoji(draft, mode)
  return (
    <div className={s.emojiField}>
      <FieldLabel id={id}>Emoji</FieldLabel>
      <button
        type="button"
        data-emoji-button=""
        className={s.emojiButton}
        data-label={shown ? labelAttr(colorIdOf(draft.color), 'EmojiButton') : undefined}
        aria-haspopup="dialog"
        aria-label={shown ? `Emoji ${shown}, change it` : 'Pick an emoji'}
        onClick={() => setOpen(true)}
      >
        {shown ? <Emoji size={26}>{shown}</Emoji> : <Icons.plus size={20} />}
      </button>
      <EmojiSheet open={open} onClose={() => setOpen(false)} value={shown} name={draft.name || ''} onPick={(icon) => patch({ icon })} />
    </div>
  )
}

export function NameField({ form, autoFocus = false, inputRef }) {
  const { draft, patch } = form
  return (
    <div className={s.nameRow}>
      <EmojiButton form={form} />
      <Field
        ref={inputRef}
        className={s.nameField}
        label="Name"
        value={draft.name}
        maxLength={NAME_MAX}
        placeholder={nameExample(draft)}
        autoComplete="off"
        autoFocus={autoFocus}
        onChange={(e) => patch({ name: e.target.value })}
      />
    </div>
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

/** The six beside Any colour; grey and every other colour are in its sheet. */
const SIX = PRESET_COLOURS.filter((id) => id !== 'grey')

export function ColourField({ form }) {
  const { draft, patch, mode, surface = 'page' } = form
  const id = useId()
  const [open, setOpen] = useState(false)
  const color = colorIdOf(draft.color)
  const other = !SIX.includes(color)
  const named = isCustomLabel(color) ? color : LABEL_NAMES[color] || color
  return (
    <div className={s.group}>
      {/* A colour of your own is said by its hex, beside the label. */}
      <FieldLabel id={id} note={isCustomLabel(color) ? color : undefined}>
        Colour
      </FieldLabel>
      <Swatches
        labelledBy={id}
        value={other ? null : color}
        onChange={(next) => patch({ color: next })}
        options={SIX}
        surface={surface}
        more={{ color, selected: other, label: other ? `Any colour, ${named} chosen` : 'Any colour', onOpen: () => setOpen(true) }}
      />
      <ColourSheet
        open={open}
        onClose={() => setOpen(false)}
        value={color}
        emoji={draftEmoji(draft, mode) || emojiFor(draftAsTracker(draft))}
        name={draft.name || ''}
        onPick={(next) => patch({ color: next })}
      />
    </div>
  )
}
