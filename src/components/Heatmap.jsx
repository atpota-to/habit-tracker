// Calendar-ish heatmap. `days` = [{ date, state:'hit'|'miss'|'none', today }].
// Column-major 7-row grid (each column = 7 consecutive days).
export default function Heatmap({ days = [], color }) {
  const style = color ? { '--k': color } : undefined
  return (
    <div className="heatmap" style={style}>
      {days.map((d) => {
        const bg = d.state === 'hit' ? 'var(--k)' : d.state === 'miss' ? 'var(--color-negative)' : undefined
        const op = d.state === 'miss' ? 0.55 : undefined
        return (
          <div
            key={d.date}
            className={`hm-cell${d.today ? ' today' : ''}`}
            title={`${d.date}${d.state !== 'none' ? ` · ${d.state}` : ''}`}
            style={{ background: bg, opacity: op }}
          />
        )
      })}
    </div>
  )
}
