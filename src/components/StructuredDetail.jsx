import { useEffect, useMemo, useState } from 'react'
import Empty from './mt/Empty.jsx'
import { Section } from './mt/Row.jsx'
import Timeline from './mt/timeline/Timeline.jsx'
import LogDay from './mt/log/LogDay.jsx'
import Line from './mt/log/Line.jsx'
import { openFormComposer } from '../state/uiStore.js'
import { labelOf } from '../utils/labels.js'
import { fromStored } from '../utils/scale.js'
import { formatNum } from '../utils/format.js'
import { dayKey, dayName, marksFor, parseDayKey, shiftAnchor, windowFor } from '../utils/timeline.js'
import {
  NUMERIC_FIELD_TYPES,
  bestByName,
  bestPerField,
  fieldFigure,
  fieldHead,
  groupByDay,
  hhmm,
  namingField,
  newestFirst,
  rollupAstsFor,
  rowLine,
  rowRollup,
} from '../utils/soloBodyView.js'

/**
 * The dataset solo's body — MULTITRACK §G, Solo-Dataset.dc.html.
 *
 *   the lane at week zoom (row stacks)
 *   → "Volume this week" — the first rollup, else the first numeric field —
 *     as one flat bar per session day, drawn in the track's tape label
 *   → the LAST session's rows as a real TABLE: the field that names a row at
 *     the left, then one right-aligned column per other field with its unit
 *     named once in the head, then the rollup in the quiet voice
 *   → the best each named row has reached, as one quiet line
 *   → every session as a Log line under its day head
 *
 * Tapping a row opens the form composer on it. Writing happens once, in the
 * solo's foot ("+ Row").
 */

const round2 = (n) => Math.round(n * 100) / 100

export default function StructuredDetail({ tracker, entries = [] }) {
  const now = useMemo(() => new Date(), [])
  const [anchor, setAnchor] = useState(now)
  const [selected, setSelected] = useState(null)
  useEffect(() => {
    setSelected(null)
    setAnchor(now)
  }, [tracker.uri, now])

  const v = tracker.value || {}
  const fields = v.fields || []
  const rollups = v.rollups || []
  const label = labelOf(tracker) || 'grey'

  const fieldScales = useMemo(() => {
    const m = {}
    for (const f of fields) m[f.key] = f.scale || 0
    return m
  }, [fields])
  const asts = useMemo(() => rollupAstsFor(rollups, Object.keys(fieldScales)), [rollups, fieldScales])

  /* ---- the lane ---------------------------------------------------------- */

  const win = useMemo(() => windowFor('week', anchor, now), [anchor, now])
  const marks = useMemo(() => marksFor(tracker, entries, { zoom: 'week', window: win, now }), [tracker, entries, win, now])
  const tracks = useMemo(
    () => [{ uri: tracker.uri, name: v.name || 'Track', color: v.color || null }],
    [tracker.uri, v.name, v.color],
  )
  const marksByTrack = useMemo(() => ({ [tracker.uri]: marks }), [tracker.uri, marks])

  /* ---- the volume block --------------------------------------------------- */

  // The headline measure: the first rollup, else the first numeric field. It is
  // whatever the track itself says its rows add up to — never invented here.
  const measure = useMemo(() => {
    const r = asts.find((a) => a.ast)
    if (r) return { kind: 'rollup', key: r.def.key, label: r.def.label || r.def.key, unit: r.def.unit || '', ast: r.ast }
    const f = fields.find((x) => NUMERIC_FIELD_TYPES.includes(x.type))
    if (f) return { kind: 'field', key: f.key, label: f.label || f.key, unit: f.unit || '', scale: f.scale || 0 }
    return null
  }, [asts, fields])

  const valueOfRow = useMemo(() => {
    if (!measure) return null
    if (measure.kind === 'rollup') return (e) => rowRollup(e, measure.ast, fieldScales)
    return (e) => {
      for (const fv of e?.value?.fields || []) {
        if (fv.key === measure.key && fv.value != null) {
          return fromStored(Number(fv.value) || 0, measure.scale || 0)
        }
      }
      return null
    }
  }, [measure, fieldScales])

  const weekKeys = useMemo(() => (win.cols || []).map((c) => c.key), [win])
  const volume = useMemo(() => {
    if (!valueOfRow) return null
    const first = weekKeys[0]
    const last = weekKeys[weekKeys.length - 1]
    const prevFrom = first ? dayKey(new Date(parseDayKey(first).getTime() - 7 * 864e5)) : null
    const byDay = new Map()
    let prev = 0
    for (const e of entries) {
      const d = e?.value?.date
      if (!d) continue
      const n = valueOfRow(e)
      if (n == null) continue
      if (d >= first && d <= last) byDay.set(d, (byDay.get(d) || 0) + n)
      else if (prevFrom && d >= prevFrom && d < first) prev += n
    }
    const rows = [...byDay.entries()].sort((a, b) => a[0].localeCompare(b[0]))
    if (!rows.length) return null
    const max = rows.reduce((m, [, n]) => Math.max(m, n), 0) || 1
    const total = rows.reduce((s, [, n]) => s + n, 0)
    return {
      rows: rows.map(([d, n]) => ({ date: d, label: dayName(parseDayKey(d)), value: n, pct: (n / max) * 100 })),
      total,
      prev,
    }
  }, [entries, weekKeys, valueOfRow])

  /* ---- the last session --------------------------------------------------- */

  const ordered = useMemo(() => newestFirst(entries), [entries])
  const lastDay = ordered[0]?.value?.date || null
  // The session reads in the order it was DONE — a workout is a sequence.
  const lastRows = useMemo(
    () => (lastDay ? ordered.filter((e) => e.value?.date === lastDay).reverse() : []),
    [ordered, lastDay],
  )
  const namer = namingField(fields)
  // The columns the table draws beside the name, in schema order. Past four
  // of them (the rollup included) a 390px line is a smear, so the rows fall
  // back to one joined figure line.
  const cols = useMemo(() => fields.filter((f) => f.key !== namer?.key), [fields, namer])
  const asTable = cols.length > 0 && cols.length + (measure ? 1 : 0) <= 4
  // Geometry, so it rides an inline grid template (§B): the naming column
  // takes what is left and every figure column is at least 52px wide.
  const tpl = asTable
    ? `minmax(0, 1fr) repeat(${cols.length + (measure ? 1 : 0)}, minmax(52px, auto))`
    : 'minmax(0, 1fr) auto'
  const best = useMemo(() => {
    const named = bestByName(fields, entries)
    return named.length ? named : bestPerField(fields, entries)
  }, [fields, entries])

  const days = useMemo(() => groupByDay(ordered, now), [ordered, now])
  const today = dayKey(now)

  const rollupOf = (e) => {
    if (!measure) return ''
    const n = valueOfRow(e)
    return n == null ? '' : `${formatNum(round2(n))}${measure.unit ? ` ${measure.unit}` : ''}`
  }

  // In the table the column head names the unit once, so the cell is bare.
  const rollupFigure = (e) => {
    if (!measure) return ''
    const n = valueOfRow(e)
    return n == null ? '' : formatNum(round2(n))
  }

  const open = (e) => openFormComposer(tracker.uri, e.rkey)

  // §E.3: the playhead carries a reversed NOW tag, and the ruler blanks the
  // labels it lands across. Without it the line strikes through a day's words.
  const nowTag = `Now ${String(now.getHours()).padStart(2, '0')}:${String(now.getMinutes()).padStart(2, '0')}`

  return (
    <>
      <div className="mt-sb-block">
        <Timeline
          className="mt-sb-tl"
          zoom="week"
          window={win}
          now={now}
          tracks={tracks}
          marksByTrack={marksByTrack}
          labelCol={0}
          rulerLabel=""
          selected={selected}
          onSelect={(id, m) => {
            setSelected(id)
            if (m?.entry) open(m.entry)
          }}
          onShift={(d) => setAnchor((a) => shiftAnchor('week', a, d))}
          onToday={() => setAnchor(now)}
          playheadLabel={nowTag}
        />
      </div>

      {volume && measure ? (
        <Section
          label={`${measure.label} this week`}
          note={`${formatNum(round2(volume.total))}${measure.unit ? ` ${measure.unit}` : ''}${
            volume.prev ? ` · last week ${formatNum(round2(volume.prev))}` : ''
          }`}
        >
          <div className="mt-sb-vol" data-label={label}>
            {volume.rows.map((r) => (
              <div key={r.date} className="mt-sb-volrow">
                <span className="mt-dim">{r.date === today ? 'Today' : r.label}</span>
                <span className="mt-sb-volbar">
                  <span className="mt-sb-volfill" style={{ width: `${Math.max(2, r.pct)}%` }} />
                </span>
                <span className="mt-num mt-right">{formatNum(round2(r.value))}</span>
              </div>
            ))}
          </div>
        </Section>
      ) : null}

      {lastRows.length ? (
        <Section
          label={`${lastDay === today ? 'Today' : dayName(parseDayKey(lastDay))} · ${lastRows.length} ${
            lastRows.length === 1 ? 'row' : 'rows'
          }`}
        >
          <div className="mt-sb-rows">
            <div className="mt-sb-rowhead" style={{ gridTemplateColumns: tpl }}>
              <span className="mt-ellipsis">{namer ? fieldHead(namer) : 'Row'}</span>
              {asTable ? (
                cols.map((f) => (
                  <span key={f.key} className="mt-right">
                    {fieldHead(f)}
                  </span>
                ))
              ) : (
                <span className="mt-right">{measure ? measure.label : 'Row'}</span>
              )}
              {asTable && measure ? (
                <span className="mt-right">{measure.label}{measure.unit ? ` (${measure.unit})` : ''}</span>
              ) : null}
            </div>
            {lastRows.map((e, i) => {
              const byKey = {}
              for (const fv of e.value?.fields || []) byKey[fv.key] = fv
              return (
                <button
                  key={e.rkey}
                  type="button"
                  className="mt-sb-row"
                  style={{ gridTemplateColumns: tpl }}
                  onClick={() => open(e)}
                  aria-label={`Edit this row — ${rowLine(fields, e) || 'empty'}`}
                >
                  <span className="mt-ellipsis">{(namer ? rowLine([namer], e) : '') || `Row ${i + 1}`}</span>
                  {asTable ? (
                    cols.map((f) => (
                      <span key={f.key} className="mt-right mt-ellipsis">
                        {fieldFigure(f, byKey[f.key]) || <span className="mt-dim">—</span>}
                      </span>
                    ))
                  ) : (
                    <span className="mt-right mt-ellipsis">{rowLine(fields, e, { skipKey: namer?.key }) || '—'}</span>
                  )}
                  {asTable && measure ? (
                    <span className="mt-right mt-dim mt-ellipsis">{rollupFigure(e) || '—'}</span>
                  ) : null}
                </button>
              )
            })}
          </div>
          {best.length ? <p className="mt-sb-best">Best · {best.join(' · ')}</p> : null}
        </Section>
      ) : null}

      <Section label="Sessions" note={ordered.length ? `${ordered.length} rows in all` : undefined}>
        {ordered.length === 0 ? (
          <Empty
            title="No rows yet"
            copy={
              fields.length
                ? `Add the first one at the foot of this screen — each row records ${fields.length} ${fields.length === 1 ? 'column' : 'columns'}.`
                : 'This track has no columns yet. Add them in Settings and rows can go here.'
            }
          />
        ) : (
          <div className="mt-sb-lines">
            {days.map((d) => (
              <LogDay key={d.date} label={d.label} sub={d.sub} count={`${d.count} ${d.count === 1 ? 'row' : 'rows'}`}>
                {d.items.map((e) => (
                  <Line
                    key={e.rkey}
                    time={hhmm(e.value?.createdAt)}
                    swatch={v.color || null}
                    track={rowLine(fields, e) || 'A row'}
                    entry={rollupOf(e)}
                    onPress={() => open(e)}
                  />
                ))}
              </LogDay>
            ))}
          </div>
        )}
      </Section>
    </>
  )
}
