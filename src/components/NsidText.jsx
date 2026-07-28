// Two-tone NSID: the namespace authority (everything up to the last dot) reads
// dim, the final segment (the record type) reads as ink — easier to scan a list of
// `app.bsky.feed.post` / `fm.teal.alpha.feed.play` style ids.
//
// GRAIN: two inks, no monospace. The id is told apart by weight and colour, the
// same way every other pair of values in the app is.
export default function NsidText({ nsid }) {
  const s = String(nsid || '')
  const i = s.lastIndexOf('.')
  if (i < 0) return <span className="g-ink">{s}</span>
  return (
    <>
      <span className="g-dim">{s.slice(0, i + 1)}</span>
      <span className="g-ink">{s.slice(i + 1)}</span>
    </>
  )
}
