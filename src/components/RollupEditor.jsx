import { useState } from 'react'
import Row, { Group } from './mt/Row.jsx'
import Btn from './mt/Btn.jsx'
import { Field, TextInput } from './mt/Field.jsx'
import { generateRkey } from '../utils/tid.js'
import { parseRollupExpr } from '../utils/analytics.js'

/**
 * A dataset's computed columns — `#rollup { key, label, expr }`, where `expr`
 * is arithmetic over the track's numeric column keys (`reps * weight`).
 *
 * The expression is validated by the ONE shared parser
 * (`utils/analytics.js#parseRollupExpr`): a whitelisted shunting-yard, never
 * `eval` and never `new Function`, so nothing here runs code from the network.
 *
 * MULTITRACK (Settings-Fields.dc.html): a row per rollup — its name with the
 * expression underneath, and Edit, which opens the editor in place. The column
 * keys are word buttons that append themselves to the expression.
 */
const slug = (s) =>
  (s || '')
    .trim()
    .toLowerCase()
    .replace(/[^a-z0-9]+/g, '_')
    .replace(/^_+|_+$/g, '')
    .slice(0, 64)

// parseRollupExpr may throw or answer falsy on an invalid expression — both
// mean the same thing here.
function isValidExpr(expr, fieldKeys) {
  if (!expr || !expr.trim()) return false
  try {
    return !!parseRollupExpr(expr, fieldKeys)
  } catch {
    return false
  }
}

export default function RollupEditor({ rollups, fieldKeys = [], onChange }) {
  const rows = rollups || []
  const [openId, setOpenId] = useState(null)

  const update = (id, patch) => onChange(rows.map((r) => (r.id === id ? { ...r, ...patch } : r)))
  const remove = (id) => {
    onChange(rows.filter((r) => r.id !== id))
    if (openId === id) setOpenId(null)
  }
  const add = () => {
    const r = { id: generateRkey(), key: '', label: '', expr: '' }
    onChange([...rows, r])
    setOpenId(r.id)
  }
  const append = (id, key) => {
    const r = rows.find((x) => x.id === id)
    if (!r) return
    update(id, { expr: `${r.expr ? `${r.expr} ` : ''}${key}` })
  }

  return (
    <div className="mt-ed">
      {rows.length > 0 ? (
        <div className="mt-group">
          {rows.map((r, i) => {
            const open = openId === r.id
            const name = (r.label || '').trim() || `Rollup ${i + 1}`
            const key = (r.key || '').trim() || slug(r.label)
            const valid = isValidExpr(r.expr, fieldKeys)
            return (
              <div key={r.id}>
                <div className="mt-ed-row mt-ed-row--rollup">
                  <span className="mt-ed-name">
                    <span className="mt-ed-n">{name}</span>
                    <span className="mt-ed-s">{r.expr ? r.expr : 'no expression yet'}</span>
                  </span>
                  <span className="mt-ed-acts">
                    <Btn variant="text" size="s" onClick={() => setOpenId(open ? null : r.id)} aria-expanded={open} ariaLabel={`Edit ${name}`}>
                      {open ? 'Done' : 'Edit'}
                    </Btn>
                  </span>
                </div>

                {open ? (
                  <div className="mt-ed-x">
                    <Field k="Name">
                      <TextInput
                        value={r.label}
                        onChange={(v) => update(r.id, { label: v })}
                        label={`Rollup ${i + 1} name`}
                        placeholder="Volume"
                        maxLength={80}
                      />
                    </Field>
                    <Field k="Works out">
                      <TextInput
                        value={r.expr}
                        onChange={(v) => update(r.id, { expr: v })}
                        label={`Expression for ${name}`}
                        placeholder="reps * weight"
                        autoCapitalize="none"
                        autoCorrect="off"
                        spellCheck={false}
                      />
                    </Field>
                    {fieldKeys.length > 0 ? (
                      <div className="mt-words mt-ed-keys">
                        {fieldKeys.map((k) => (
                          <button key={k} type="button" className="mt-word" onClick={() => append(r.id, k)}>
                            {k}
                          </button>
                        ))}
                      </div>
                    ) : null}
                    <Group>
                      <Row k="Key" v={key || '—'} t="in the record" />
                      <Row
                        k="Reads as"
                        v={!r.expr ? 'Nothing yet' : valid ? 'A number, per row' : 'Unknown column or bad expression'}
                        className={r.expr && !valid ? 'mt-neg' : undefined}
                      />
                    </Group>
                    <div className="mt-ed-add">
                      <Btn variant="text" size="s" onClick={() => remove(r.id)} ariaLabel={`Remove ${name}`}>
                        Remove this rollup
                      </Btn>
                    </div>
                  </div>
                ) : null}
              </div>
            )
          })}
        </div>
      ) : null}
      <div className="mt-ed-add">
        <Btn variant="line" size="s" onClick={add} disabled={fieldKeys.length === 0}>
          Add a rollup
        </Btn>
      </div>
      <p className="mt-note">
        Numeric columns combined with + − × ÷ and brackets. A rollup is chartable and can carry a goal.
        {fieldKeys.length === 0 ? ' Add a numeric column first.' : ''}
      </p>
    </div>
  )
}

/** Editable rows → lexicon `#rollup[]`; a row whose expression does not parse
 *  is dropped rather than written. */
export function serializeRollups(rows, fieldKeys = []) {
  const out = (rows || [])
    .map((r) => {
      const key = (r.key || '').trim() || slug(r.label)
      const expr = (r.expr || '').trim()
      return { key, label: (r.label || '').trim(), expr }
    })
    .filter((r) => r.key && r.expr && isValidExpr(r.expr, fieldKeys))
    .map((r) => {
      const o = { key: r.key, expr: r.expr }
      if (r.label) o.label = r.label
      return o
    })
  return out.length ? out : undefined
}
