// The line glyph a tracker wears (docs/ios/port/05-utils-trackers.md §2.7,
// §3.3; `src/utils/trackerGlyph.js`). Only the names are here yet (05 §4.2
// step 1), ahead of the functions that pick one (step 2), because Books and
// Films (14's `LibraryInfo`) name theirs.

import Foundation

/// `TRACKER_GLYPHS`, in the JS order: the glyphs a tracker can wear, each
/// raw value the web's name for it. The drawings are 10's.
public enum GlyphName: String, Sendable, CaseIterable {
    case run, water, mood, stretch, strength, garden, book, meditate, weight, sleep,
         trophy, yesNo, count, amount, rating, time, notes, form, project, film, plug
}
