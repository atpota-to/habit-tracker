// The colour tokens as ios/Tools/export-tokens.mjs resolved them from
// src/ui/tokens.css (10 §3.2 to §3.4), for ContrastTests to hold the
// generated Swift against. export-tokens runs this exporter itself, so one
// run of that tool writes the Swift files and this fixture together.
export default function register({ fixture, load }) {
  fixture('design-tokens', async () => (await load('ios/Tools/export-tokens.mjs')).fixtureValue(), { depth: 2 })
}
