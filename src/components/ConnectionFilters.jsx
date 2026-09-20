import { useState } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import Words from './mt/Words.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import { FILTER_OPS } from '../utils/connection.js'
import { fetchSampleFields } from '../state/trackerStore.js'

/**
 * The conditions a record must pass to be counted.
 *
 * Every condition is AND-ed: a path into the record, a test, and (for the
 * tests that need one) a value. "Suggest fields" reads a sample page of the
 * collection and lists the dot-paths it actually finds, so a condition is
 * built from a real field rather than guessed.
 *
 * MULTITRACK: the test is a row of WORDS with its consequence printed under
 * it (§C.5) — no select, no inline popup list.
 */
const needsValue = (op) => FILTER_OPS.find((o) => o.op === op)?.needsValue ?? true

const OP_HELP = {
  eq: 'The value at that path matches exactly.',
  neq: 'Anything except that value counts.',
  contains: 'The value contains this text anywhere.',
  exists: 'The field is present and not empty.',
  absent: 'The field is missing or empty.',
}

export default function ConnectionFilters({ collection, filters = [], onChange }) {
  const [fields, setFields] = useState(null) // null = not read yet
  const [loading, setLoading] = useState(false)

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
    <div className="mt-conn-filters">
      {filters.map((f, i) => {
        const op = f.op || 'eq'
        return (
          <div key={i}>
            <div className="mt-group mt-tset-group mt-mt-2">
              <Field k={`Field ${i + 1}`}>
                <TextInput
                  value={f.path || ''}
                  onChange={(val) => setRow(i, { path: val.trim() })}
                  label={`Condition ${i + 1} field path`}
                  placeholder="embed.$type"
                  autoCapitalize="none"
                  autoCorrect="off"
                  spellCheck={false}
                />
              </Field>
              <Field k="Test" as="div" top note={OP_HELP[op]}>
                <Words
                  ariaLabel={`Test for condition ${i + 1}`}
                  value={op}
                  onChange={(next) => setRow(i, { op: next })}
                  options={FILTER_OPS.map((o) => ({ id: o.op, label: o.label }))}
                />
              </Field>
              {needsValue(op) ? (
                <Field k="Value">
                  <TextInput
                    value={f.equals || ''}
                    onChange={(val) => setRow(i, { equals: val })}
                    label={`Condition ${i + 1} value`}
                    placeholder="app.bsky.embed.external"
                  />
                </Field>
              ) : null}
            </div>
            {/* Removing a condition is not a setting, so it is a word under the
                run rather than a row with an empty key. */}
            <div className="mt-mt-2">
              <Btn variant="text" onClick={() => removeRow(i)} ariaLabel={`Remove condition ${i + 1}`}>
                Remove this condition
              </Btn>
            </div>
          </div>
        )
      })}

      <div className="mt-flex mt-gap-2 mt-mt-2">
        <Btn variant="line" size="s" onClick={() => addRow()}>
          Add a condition
        </Btn>
        {collection ? (
          <Btn variant="line" size="s" onClick={loadFields} disabled={loading}>
            {loading ? 'Reading…' : fields ? 'Read the fields again' : 'Suggest fields'}
          </Btn>
        ) : null}
      </div>

      {fields && fields.length > 0 ? (
        <>
          <div className="mt-caps--s mt-mt-3 mt-mb-1">Fields in a sample record</div>
          <Group>
            {fields.map((f) => (
              <Row
                key={f.path}
                k={f.path}
                v={f.preview !== '' && f.preview != null ? `e.g. ${f.preview}` : ''}
                t="Use"
                onClick={() => addRow(f.path)}
                ariaLabel={`Add a condition on ${f.path}`}
              />
            ))}
          </Group>
        </>
      ) : null}
      {fields && fields.length === 0 && !loading ? (
        <p className="mt-copy mt-dim mt-mt-2">
          No fields found. The collection may be empty, or reads are not available right now.
        </p>
      ) : null}
    </div>
  )
}
