// Segmented control (iOS-style). Options: [{ value, label, short? }].
// `short` is a compact label (e.g. "D" for "Daily") used when the full words
// would overflow a narrow column; the full `label` rides title/aria for clarity.
export default function Segmented({ value, onChange, options }) {
  return (
    <div className="segmented">
      {options.map((o) => (
        <button
          key={o.value}
          type="button"
          className={value === o.value ? 'selected' : ''}
          onClick={() => onChange(o.value)}
          title={o.short ? o.label : undefined}
          aria-label={o.short ? o.label : undefined}
        >
          {o.short || o.label}
        </button>
      ))}
    </div>
  )
}
