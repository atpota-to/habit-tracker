import { Fragment, useEffect, useRef, useState } from 'react'
import { cx, specToText } from '../../utils/grain.js'

/**
 * SpecList — SPEC TEXT: a tracker's entire configuration as a dozen readable
 * lines. Because it is only text it is pasteable, diffable and shareable, which
 * is the point — nothing about a tracker is hidden behind a threshold (rule 5).
 *
 * `items: [{ key, label, value, text }]`. `value` may be a node; `text` is the
 * plain-string form used when copying (falls back to `value` when it is a
 * string or a number).
 *
 *   <SpecList items={[{ key: 'substrate', label: 'substrate', value: 'number' }]} />
 */
export default function SpecList({ items = [], copyable = true, onCopy, className, ...rest }) {
  const [copied, setCopied] = useState(false)
  const timerRef = useRef(null)

  useEffect(() => () => clearTimeout(timerRef.current), [])

  const copy = async () => {
    const text = specToText(items)
    try {
      await navigator.clipboard?.writeText(text)
    } catch {
      /* clipboard blocked — onCopy still gets the text so a caller can fall back */
    }
    if (onCopy) onCopy(text)
    setCopied(true)
    clearTimeout(timerRef.current)
    timerRef.current = setTimeout(() => setCopied(false), 1600)
  }

  return (
    <div className={className} {...rest}>
      <dl className="g-spec">
        {items.map((it, i) => (
          <Fragment key={it?.key ?? i}>
            <dt className="g-spec-k">{it?.label ?? it?.key}</dt>
            <dd className="g-spec-v">{it?.value}</dd>
          </Fragment>
        ))}
      </dl>
      {copyable && items.length > 0 && (
        <button type="button" className="g-btn g-btn--quiet g-btn--sm g-mt-3" onClick={copy}>
          {copied ? 'Copied' : 'Copy spec'}
        </button>
      )}
    </div>
  )
}
