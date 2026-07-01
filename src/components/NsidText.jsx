// Two-tone NSID: the namespace authority (everything up to the last dot) reads
// muted, the final segment (the record type) is emphasized — easier to scan a
// list of `app.bsky.feed.post` / `fm.teal.alpha.feed.play` style ids.
export default function NsidText({ nsid }) {
  const s = String(nsid || '')
  const i = s.lastIndexOf('.')
  if (i < 0) return <span className="nsid-name">{s}</span>
  return (
    <>
      <span className="nsid-auth">{s.slice(0, i + 1)}</span>
      <span className="nsid-name">{s.slice(i + 1)}</span>
    </>
  )
}
