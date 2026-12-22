// The gallery's "Tiles, ledger and rows" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/21-Tiles.jsx`: examples of the primitives in
// `DesignSystem/Data/`. DEBUG only.

#if DEBUG
import SwiftUI

struct GalleryTiles: View {
    var body: some View {
        GalleryUnfilled(
            section: .tiles, web: "21-Tiles.jsx",
            primitives: [
                "Tile", "TileSession", "TileQuote", "Board", "Inspector", "Ledger", "Card", "TrackerRow",
                "Disclosure", "SelectMenu",
            ])
    }
}
#endif
