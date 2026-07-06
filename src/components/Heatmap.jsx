// Calendar-ish heatmap. `days` = [{ date, state:'hit'|'miss'|'none', today }].
// Column-major 7-row grid (each column = 7 consecutive days).
export default function Heatmap({ days = [], color }) {
  const style = color ? { '--k': color } : undefined
  return (
    <div className="heatmap" style={style}>
      {days.map((d) => {
        // hit = the kind tint; a MISS is a quiet neutral, never red — red is
        // destructive-only (docs/observatory.md), and a missed day isn't an
        // error. Matches .daycell.miss (--color-ring-track).
        const bg = d.state === 'hit' ? 'var(--k)' : d.state === 'miss' ? 'var(--color-ring-track)' : undefined
        const op = d.state === 'miss' ? 0.9 : undefined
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
