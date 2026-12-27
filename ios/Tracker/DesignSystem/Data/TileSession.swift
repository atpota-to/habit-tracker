// The last session of a form, on its tile (docs/ios/port/10-design-system.md
// §9.9; the web's `TileSession` in `Tile.jsx`). Artboard DD3, "Strength".

import SwiftUI
import TrackerKit

/// When it was, then a pale row for each line ("Squat 5×5 · 80 kg").
struct TileSession: View {
    private let when: String?
    private let rows: [String]
    @Environment(\.trackerLabel) private var label

    init(when: String?, rows: [String]) {
        self.when = when
        self.rows = rows
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let when, !when.isEmpty {
                Text(verbatim: when).type(.micro).foregroundStyle(label.palette.ink)
            }
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                Text(verbatim: row).type(.caption, weight: .bold)
                    .foregroundStyle(Palette.ink)
                    .padding(.vertical, 5)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                    .background(label.mix(.surface65OnTint), in: .rounded(Radius.cell))
            }
        }
        .spokenElement(([when].compactMap { $0 } + rows).filter { !$0.isEmpty }.joined(separator: ", "))
    }
}

#Preview("TileSession") {
    TileSession(when: "Thursday", rows: ["Squat 5×5 · 80 kg", "Bench 5×5 · 55 kg"])
        .padding().background(TrackerLabel.kraft.palette.tint, in: .rounded(Radius.card))
        .trackerLabel(.kraft)
        .padding()
}
