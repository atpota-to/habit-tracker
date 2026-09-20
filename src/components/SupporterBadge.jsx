// The supporter mark beside a supporter's name on lines, threads and
// profiles. Status comes from the public `trackerapp_supporters` table
// (sql/016) — a badge, not a secret.
//
// MULTITRACK: a word, not a heart. Icons appear only where a word cannot
// (§J), and "supporter" is a word. Narrow caps in the dim ink, so it sits
// beside a name without competing with it.
//
// `size` is kept in the signature because feed cards and the activity thread
// still pass it; the word has one size.
export default function SupporterBadge({ show = true }) {
  if (!show) return null
  return (
    <span className="mt-caps--s mt-nowrap" title="Supports the app">
      supporter
    </span>
  )
}
