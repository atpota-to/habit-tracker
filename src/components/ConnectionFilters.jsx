import { useState } from 'react'
import { Plus, X, Wand2 } from 'lucide-react'
import Btn from './grain/Btn.jsx'
import Chip, { ChipStrip } from './grain/Chip.jsx'
import Row, { Group } from './grain/Row.jsx'
import OptionList from './grain/OptionList.jsx'
import Label from './grain/Label.jsx'
import { FILTER_OPS } from '../utils/connection.js'
import { fetchSampleFields } from '../state/trackerStore.js'

const needsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true
const opLabel = (op) => FILTER_OPS.find((o) => o.op === op)?.label || 'is'

// What each operator actually does to a record, in words.
const OP_HELP = {
  eq: 'The value at that path matches exactly.',
  neq: 'Anything except that value counts.',
  contains: 'The value contains this text anywhere.',
  exists: 'The field is present and not empty.',
  absent: 'The field is missing or empty.',
}

// Visual condition builder for a connection's `filters`. Each row is one AND-ed
// condition (path · operator · value). "Suggest fields" reads a sample of the
// collection's records and lists the dot-paths found, so the user can tap a real
// field (e.g. embed.$type, langs) instead of guessing — then only records that
// satisfy every condition count toward the tracker.
//
// GRAIN: a condition is a small run of rows; the operator row opens its option
// list inline, each option saying what it does.
export default function ConnectionFilters({ collection, filters = [], onChange }) {
  const [fields, setFields] = useState(null) // null = not loaded yet
  const [loading, setLoading] = useState(false)
  const [opOpen, setOpOpen] = useState(null) // index of the condition whose op list is open

  const setRow = (i, p) => onChange(filters.map((r, j) => (j === i ? { ...r, ...p } : r)))
  const addRow = (path = '') => onChange([...(filters || []), { path, op: 'eq', equals: '' }])
  const removeRow = (i) => onChange(filters.filter((_, j) => j !== i))

  const loadFields = async () => {
    if (!collection) return
    setLoading(true)
    try {
      const res = await fetchSampleFields(collection)
      setFields(res.fields || [])
    } finally {
      setLoading(false)
    }
  }

  return (
    <div className="g-stack">
      {filters.map((f, i) => {
        const op = f.op || 'eq'
        const open = opOpen === i
        return (
          <div className="g-stack" key={i}>
            <div className="g-inline">
              <input
                className="g-input g-grow"
                value={f.path || ''}
                onChange={(e) => setRow(i, { path: e.target.value.trim() })}
                placeholder="field path (e.g. embed.$type)"
                autoCapitalize="none"
                autoCorrect="off"
                spellCheck={false}
                aria-label={`Condition ${i + 1} field path`}
              />
              <Btn iconOnly variant="quiet" icon={<X size={15} />} ariaLabel={`Remove condition ${i + 1}`} onClick={() => removeRow(i)} />
            </div>
            {/* Flush groups: the operator list expands directly under its row. */}
            <div>
              <Group>
                <Row
                  units={2}
                  label="Test"
                  sub={OP_HELP[op]}
                  value={opLabel(op)}
                  onPress={() => setOpOpen(open ? null : i)}
                  aria-expanded={open}
                />
              </Group>
              {open && (
                <OptionList
                  ariaLabel={`Test for condition ${i + 1}`}
                  value={op}
                  onChange={(next) => {
                    setRow(i, { op: next })
                    setOpOpen(null)
                  }}
                  options={FILTER_OPS.map((o) => ({ value: o.op, label: o.label, sub: OP_HELP[o.op] }))}
                />
              )}
            </div>
            {needsValue(op) && (
              <input
                className="g-input"
                value={f.equals || ''}
                onChange={(e) => setRow(i, { equals: e.target.value })}
                placeholder="value"
                aria-label={`Condition ${i + 1} value`}
              />
            )}
          </div>
        )
      })}

      <ChipStrip>
        <Chip ghost icon={<Plus size={13} />} onClick={() => addRow()}>
          Add condition
        </Chip>
        {collection && (
          <Chip ghost icon={<Wand2 size={13} />} onClick={loadFields} disabled={loading}>
            {loading ? 'Reading…' : fields ? 'Refresh fields' : 'Suggest fields'}
          </Chip>
        )}
      </ChipStrip>

      {fields && fields.length > 0 && (
        <>
          <Label>Fields in a sample record</Label>
          <Group>
            {fields.map((f) => (
              <Row
                key={f.path}
                units={2}
                label={f.path}
                sub={f.preview !== '' && f.preview != null ? `e.g. ${f.preview}` : undefined}
                value="Use"
                tone="quiet"
                onPress={() => addRow(f.path)}
              />
            ))}
          </Group>
        </>
      )}
      {fields && fields.length === 0 && !loading && (
        <p className="g-lede">No fields found. The collection may be empty, or reads aren’t available right now.</p>
      )}
    </div>
  )
}
