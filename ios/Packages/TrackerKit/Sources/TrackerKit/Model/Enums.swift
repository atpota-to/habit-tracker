// The lexicon's string enums (01 §4.5). The raw values are the wire strings.
//
// Only `Substrate` is here so far: the lens infrastructure needs it
// (`RepoRecord.substrate`, `TrackerCollection.substrate`). The other enums
// of 01 §4.5 are still to be added to this file.

/// The six kinds of tracker, in `SUBSTRATE_ORDER` (`TRACKER_SUBSTRATES`).
/// Each has a collection of its own (`Substrate.collection`).
///
/// A tracker in memory carries it and its record does not: it is the
/// collection the record was read from. An entry names it in `trackerKind`,
/// a challenge in `substrate`, a participant in `trackerKind` (01 §3.2).
public enum Substrate: String, LexEnum {
    case number, time, list, dataset, game, project
}
