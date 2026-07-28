import GrainSegmented from './grain/Segmented.jsx'

// Segmented — a thin adapter over the GRAIN primitive (`grain/Segmented.jsx`),
// kept at this path with the same prop signature ({ value, onChange, options })
// so its call sites are unchanged. `options: [{ value, label, short }]`; `short`
// is the compact label used when the full words would overflow, with the full
// `label` still riding title/aria.
//
// Grain adds roving arrow-key focus, haptics on pick, and the bordered-rectangle
// look (no pill, no radius). Extra props — `block`, `ariaLabel`, `className` —
// pass straight through.
export default function Segmented(props) {
  return <GrainSegmented {...props} />
}
