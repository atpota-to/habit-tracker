import { useState } from 'react'
import PresetEditor, { serializePresets } from './PresetEditor.jsx'
import RatingRangeEditor from './RatingRangeEditor.jsx'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, NumberInput, TextInput } from './mt/Field.jsx'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'

/**
 * The number fragment of step 2, by input method (New-2-Tune.dc.html): Unit,
 * Step, Quick figures for a measure; Unit and what one tap adds for a count;
 * Build / Break for a yes-or-no; the range and its names for a rating.
 *
 * It renders ROWS, no section head of its own, so it drops straight into the
 * wizard's run and into a settings section unchanged. Writes into the draft
 * `config` bag through `patch(partial)`.
 *
 * `locked` freezes the step (the lexicon `scale`) and a rating's bounds once
 * entries exist (R16): the row then prints LOCKED and the reason.
 */
const STEPS = [
  { id: '0', label: '1' },
  { id: '1', label: '0.1' },
  { id: '2', label: '0.01' },
  { id: '3', label: '0.001' },
]
const stepWord = (scale) => String(1 / 10 ** (Math.max(0, Math.min(6, Number(scale) || 0))))

const POLARITY = [
  { id: 'good', label: 'Build it' },
  { id: 'bad', label: 'Break it' },
]

/** "3 · 5 · 8 · 10" — the quick figures as the row reads them. */
function figureLine(presets, scale) {
  const out = serializePresets(presets, scale)
  if (!out) return 'None yet'
  return out
    .map((p) => `${p.op === 'add' ? '+' : ''}${formatNum(fromStored(p.value, scale))}`)
    .join(' · ')
}

export default function NumberInputConfig({ inputMethod, config, patch, locked = false }) {
  const scale = Math.max(0, Math.min(6, Number(config.scale) || 0))
  const [figuresOpen, setFiguresOpen] = useState(false)

  if (inputMethod === 'toggle') {
    return (
      <Field
        k="Kind"
        as="div"
        note="Build suggests a streak; Break suggests a limit of none. To count something several times a day, use Count instead."
      >
        <Words
          ariaLabel="Build or break"
          value={config.polarity || 'good'}
          onChange={(p) => patch({ polarity: p })}
          options={POLARITY}
        />
      </Field>
    )
  }

  if (inputMethod === 'rating') {
    return (
      <div className="mt-ed-block">
        <div className="mt-caps--s mt-mb-1">Rating</div>
        <RatingRangeEditor value={config.rating} onChange={(r) => patch({ rating: r })} locked={locked} />
      </div>
    )
  }

  const counter = inputMethod === 'counter'
  const figureScale = counter ? 0 : scale

  return (
    <>
      <Field k="Unit">
        <TextInput
          value={config.unit || ''}
          onChange={(v) => patch({ unit: v })}
          label="Unit"
          placeholder={counter ? 'cups, reps…' : 'km, kg, $…'}
          maxLength={16}
        />
      </Field>

      {counter ? (
        <Field k="Each tap" k2="adds this much">
          <NumberInput
            value={config.step == null ? '1' : String(config.step)}
            onChange={(v) => patch({ step: Math.max(1, Math.floor(Number(v) || 1)) })}
            label="How much one tap adds"
            placeholder="1"
          />
        </Field>
      ) : locked ? (
        <Group>
          <Row
            k="Step"
            v={stepWord(scale)}
            lock
            note="Entries already carry this many decimals; changing it would re-read every figure logged."
          />
        </Group>
      ) : (
        <Field k="Step" as="div" k2="figures snap to this">
          <Words
            ariaLabel="Step"
            value={String(scale)}
            onChange={(v) => patch({ scale: Math.max(0, Math.min(6, Math.floor(Number(v) || 0))) })}
            options={STEPS}
          />
        </Field>
      )}

      <Row
        k="Quick figures"
        v={figureLine(config.presets, figureScale)}
        t={figuresOpen ? 'Done' : 'Edit'}
        onClick={() => setFiguresOpen((o) => !o)}
        aria-expanded={figuresOpen}
      />
      {figuresOpen ? (
        <div className="mt-ed-x">
          <PresetEditor
            presets={config.presets || []}
            onChange={(p) => patch({ presets: p })}
            unit={(config.unit || '').trim()}
          />
          <div className="mt-ed-add">
            <Btn variant="text" size="s" onClick={() => setFiguresOpen(false)}>
              Done with the figures
            </Btn>
          </div>
        </div>
      ) : null}
    </>
  )
}
