// Pick a colour (D-36; no artboard: built from ResponsiveSheet, ColorField,
// Field, Swatches, Emoji and Button). Any colour for a tracker, or one of
// the seven it always had:
//
//   <ColourSheet open={open} onClose={close} value={colorIdOf(t)} emoji="🎸" name="Guitar"
//     onPick={(color) => patch({ color })} />
//
// The sample at the top is the tracker as its screens draw it: its solid
// under a check-in card's words and white emoji tile, and its tint under a
// row's tile. A colour is whatever the field, the hue or the hex make; the
// app draws about one in four a little lighter or darker than picked, so
// the words on it read (utils/customColor.js), and the one line under the
// hex says so only then. The record keeps the colour as picked.
//
// Props
//   open, onClose
//   value     the colour now held: a label id, a hex, or '' (grey)
//   emoji     the tracker's emoji, for the sample
//   name      its name, for the sample ("Your tracker" without one)
//   onPick    (color) => void, a label id or a hex
import { useEffect, useId, useRef, useState } from 'react'
import { Button, ColorField, Emoji, Field, FieldLabel, ResponsiveSheet, Swatches } from '../../ui'
import { LABEL_IDS } from '../../utils/labels.js'
import { colorIdOf } from '../../utils/trackerGlyph.js'
import { customRoles, hexToHsv, hsvToHex, normalizeHex } from '../../utils/customColor.js'
import { PREVIEW_LABEL, setPreviewLabelStyle } from '../../utils/labelStyles.js'
import s from './ColourSheet.module.css'

/** The seven the app always had, grey last. */
export const PRESET_COLOURS = [...LABEL_IDS.filter((id) => id !== 'grey'), 'grey']

/** Where the field starts when there is no colour to start from. */
const START = { h: 328, s: 0.8, v: 0.76 }

/** What a colour drawn lighter or darker than picked says ('' when it is drawn as picked). */
export function adjustedNote(color) {
  const roles = customRoles(color)
  if (!roles?.nudged) return ''
  return `Drawn a little ${roles.onDark ? 'darker' : 'lighter'}, so the words on it stay readable.`
}

/** What a hex field holding something that isn't one says. */
export const HEX_ERROR = 'Use six letters or digits: 0 to 9 and A to F.'

export default function ColourSheet({ open, onClose, value = '', emoji = '', name = '', onPick }) {
  const formId = useId()
  const presetsId = useId()
  const sample = useRef(null)
  // `preset` is a label id while one of the seven is chosen; else the colour is `hsv`.
  const [preset, setPreset] = useState('grey')
  const [hsv, setHsv] = useState(START)
  const [text, setText] = useState('')
  const [touched, setTouched] = useState(false)

  const hex = hsvToHex(hsv)
  const custom = !preset
  const typed = normalizeHex(text)

  // A preset's own colour, read from its tokens, so the field starts from it.
  const solidOf = (id) => {
    const host = sample.current
    if (!host || typeof getComputedStyle === 'undefined') return null
    const probe = document.createElement('span')
    probe.setAttribute('data-label', id)
    host.appendChild(probe)
    const solid = normalizeHex(getComputedStyle(probe).getPropertyValue('--l-solid').trim())
    probe.remove()
    return solid
  }
  const startFrom = (color) => {
    const next = hexToHsv(color)
    if (next) setHsv(next)
    setText(next ? normalizeHex(color) : '')
  }

  // Each opening starts from the colour the tracker holds now.
  useEffect(() => {
    if (!open) return
    const held = colorIdOf(value)
    setTouched(false)
    if (PRESET_COLOURS.includes(held)) {
      setPreset(held)
      startFrom(solidOf(held))
    } else {
      setPreset('')
      startFrom(held)
    }
    // `value` is read as the sheet opens, not followed while it is up.
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, [open])

  // The sample wears the colour being picked through one rule of its own.
  useEffect(() => {
    if (open && custom) setPreviewLabelStyle(hex)
    else setPreviewLabelStyle(null)
  }, [open, custom, hex])
  useEffect(() => () => setPreviewLabelStyle(null), [])

  const move = (next) => {
    setPreset('')
    setHsv(next)
    setText(hsvToHex(next))
    setTouched(false)
  }
  const type = (e) => {
    const raw = e.target.value
    setText(raw)
    const next = hexToHsv(raw)
    if (!next) return
    setPreset('')
    setHsv(next)
  }
  const choose = (id) => {
    setPreset(id)
    setTouched(false)
    startFrom(solidOf(id))
  }

  const error = touched && custom && text.trim() && !typed ? HEX_ERROR : undefined
  const note = custom ? adjustedNote(hex) : ''
  const shown = (name || '').trim() || 'Your tracker'

  const use = () => {
    onPick?.(custom ? hex : preset)
    onClose?.()
  }

  return (
    <ResponsiveSheet
      open={open}
      onClose={onClose}
      title="Pick a colour"
      footer={
        <>
          <Button variant="secondary" onClick={onClose}>
            Cancel
          </Button>
          <Button type="submit" form={formId} full>
            Use this colour
          </Button>
        </>
      }
    >
      <form
        id={formId}
        className={s.form}
        onSubmit={(e) => {
          e.preventDefault()
          use()
        }}
      >
        <div ref={sample} className={s.sample} data-label={custom ? PREVIEW_LABEL : preset} aria-hidden="true">
          <div className={s.card}>
            <span className={s.cardTile}>{emoji && <Emoji size={22}>{emoji}</Emoji>}</span>
            <span className={s.cardName}>{shown}</span>
          </div>
          <div className={s.row}>
            <span className={s.rowTile}>{emoji && <Emoji size={20}>{emoji}</Emoji>}</span>
            <span className={s.rowName}>{shown}</span>
            <span className={s.rowLog}>Log</span>
          </div>
        </div>

        <ColorField hue={hsv.h} saturation={hsv.s} brightness={hsv.v} color={hex} onChange={move} />

        <Field
          label="Hex"
          value={text}
          onChange={type}
          onBlur={() => setTouched(true)}
          error={error}
          hint={!error && note ? note : undefined}
          maxLength={7}
          autoComplete="off"
          autoCapitalize="characters"
          spellCheck={false}
        />

        <div className={s.group}>
          <FieldLabel id={presetsId}>Or one of these</FieldLabel>
          <Swatches labelledBy={presetsId} value={preset || null} onChange={choose} options={PRESET_COLOURS} surface="surface" />
        </div>
      </form>
    </ResponsiveSheet>
  )
}
