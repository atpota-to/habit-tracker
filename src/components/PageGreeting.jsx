import PageHead from './grain/PageHead.jsx'

// RETIRED SHAPE, GRAIN BODY. The sky-header greeting (mono kicker + one big
// humanist sentence) is replaced by `PageHead`: a page title, an optional count
// or actions, and ONE dim sentence underneath. Screens should import
// `grain/PageHead.jsx` directly; this adapter keeps the old call sites
// (`<PageGreeting>{sentence}</PageGreeting>`) compiling and rendering correctly
// until they migrate.
//
// With only a sentence to work with, the sentence IS the title line. Pass
// `title` (and optionally `note`/`count`/`actions`) to get the real Grain head,
// in which case children fall through to the dim note.
export default function PageGreeting({ title, note, count, actions, className, children }) {
  if (title != null) {
    return <PageHead title={title} note={note ?? children} count={count} actions={actions} className={className} />
  }
  return <PageHead title={children} note={note} count={count} actions={actions} className={className} />
}
