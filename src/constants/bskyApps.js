// The Bluesky apps the app offers (D-72): what someone may open a Bluesky
// profile or a post in, or take a post to, in the order they are listed.
// This list is ours to curate, and the one place to change it: `id` is the
// app's in Aturi's catalogue (@aturi.to/waypoints), which knows its addresses
// (utils/bskyLinks.js) and its mark (screens/bluesky/marks.js, where a new
// one is added too). The names are kept here so that a row, a menu or a
// button can say one without loading the catalogue;
// scripts/check-bsky-apps.mjs holds them to it.
//
// Each is one that opens a profile and a post and starts a post with your
// words in it. The catalogue has more that only do some of that (Impro drops
// the words; Red Dwarf and Lea can't start a post), so they aren't here.
export const BSKY_APPS = Object.freeze(
  [
    { id: 'bluesky', name: 'Bluesky' },
    { id: 'anisota', name: 'Anisota' },
    { id: 'blacksky', name: 'Blacksky' },
    { id: 'deer', name: 'Deer' },
    { id: 'mu', name: 'Mu' },
    { id: 'northsky', name: 'Northsky' },
    { id: 'witchsky', name: 'Witchsky' },
  ].map(Object.freeze),
)
