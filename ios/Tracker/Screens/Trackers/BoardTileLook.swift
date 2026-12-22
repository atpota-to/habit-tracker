// How a tile's model is laid out where it is drawn (docs/ios/port/
// 12-screens-trackers.md §4.4; `src/screens/trackers/BoardTile.jsx`): a phone
// gives a weekly amount and a rating the whole width, and a half tile there has
// room for a figure or a chart, not a long line beside its name.

import TrackerKit

struct BoardTileLook: Equatable {
    let meta: String?
    let value: String?
    let unit: String?
    let valueSize: TileValueSize
    let note: String?
    let caption: String?
    let size: TileSize
    let span: Int
    let layout: TileLayout
    /// nil where the figure stands in for it.
    let chart: TileChart?
    let barsHeight: Double

    init(_ model: TileModel, phone: Bool) {
        let isWide = phone && (model.kind == .bars || model.kind == .line)
        let isRow = phone && model.kind == .bars
        let isHalf = phone && !isWide
        let compact = isHalf ? model.compact : nil

        meta = isHalf ? nil : Self.said(phone || model.metaShort.isEmpty ? model.meta : model.metaShort)
        value = Self.said(compact?.value ?? model.value)
        unit = Self.said(compact?.unit ?? model.unit)
        valueSize = isRow ? .xl : model.kind == .boxes ? .lg : model.value.utf16.count > 6 ? .sm : .md
        // A desk note of "" leaves the note out: its figure and bars say it.
        note = Self.said(phone ? model.note : model.deskNote ?? model.note)
        caption = Self.said(compact?.caption ?? model.caption)
        size = !phone ? .lg : isWide && !isRow ? .auto : .md
        span = isWide ? 2 : 1
        layout = isRow ? .row : .column
        chart = compact == nil ? model.chart : nil
        barsHeight = isRow ? 72 : 52
    }

    private static func said(_ words: String) -> String? { words.isEmpty ? nil : words }
}
