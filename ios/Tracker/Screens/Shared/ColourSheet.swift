// Pick a colour (web D-37; docs/ios/port/12-screens-trackers.md §10.4.2 "Pick a
// colour"; the web's `ColourSheet.jsx`): any colour for a tracker, or one of
// the seven it always had. The sample at the top is the tracker as its
// screens draw it: its solid under a check-in card's words and white tile,
// and its tint under a row's tile. The colour is picked in the system's
// colour picker (C-287), typed as a hex, or pressed among the seven. About
// one colour in four is drawn a little lighter or darker than picked, so the
// words on it read, and the line under the hex says so only then; the record
// keeps the colour as picked. What it holds and says is TrackerKit's
// `ColourPick` and `ColourPickerWords`.

import SwiftUI
import TrackerKit
import UIKit

struct ColourSheet: View {
    /// The tracker's emoji and name, for the sample.
    let emoji: String
    let name: String
    /// A label id or a hex.
    let onPick: (String) -> Void
    private let theme: ThemedColor.Theme
    @State private var pick: ColourPick
    @FocusState private var isTypingHex: Bool
    @Environment(\.dismiss) private var dismiss

    /// - Parameters:
    ///   - value: The colour now held: a label id, a hex, or `""` (grey).
    ///   - theme: The theme on screen, which a named colour's solid is read in.
    init(value: String, emoji: String, name: String, theme: ThemedColor.Theme, onPick: @escaping (String) -> Void) {
        self.emoji = emoji
        self.name = name
        self.theme = theme
        self.onPick = onPick
        _pick = State(initialValue: ColourPick(value: value, theme: theme))
    }

    var body: some View {
        SheetScaffold(title: ColourPickerWords.title, escapeCloses: false, onClose: { dismiss() }) {
            VStack(alignment: .leading, spacing: Space.s4) {
                ColourSample(emoji: emoji, name: ColourPick.sampleName(name))
                    .trackerLabel(pick.label)
                ColorPicker(selection: picked, supportsOpacity: false) {
                    Text(verbatim: ColourPickerWords.spectrum).type(.row, weight: .semibold)
                }
                .frame(minHeight: Size.target)
                ConceptField(
                    label: ColourPickerWords.hex, text: typed, hint: pick.error == nil && !pick.note.isEmpty ? pick.note : nil,
                    error: pick.error, maxLength: 7, focus: $isTypingHex)
                    .textInputAutocapitalization(.characters)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit(use)
                    .onChange(of: isTypingHex) { _, isTyping in if !isTyping { pick.leaveHex() } }
                VStack(alignment: .leading, spacing: Space.s2) {
                    FieldLabel(ColourPickerWords.presets).accessibilityHidden(true)
                    Swatches(
                        selection: pick.preset, onChange: { pick.choose($0, theme: theme) }, label: ColourPickerWords.presets,
                        options: ColourPickerWords.presetColours, surface: .surface)
                }
                // Room under the swatches for the chosen one's ring.
                .padding(.bottom, Space.s2)
            }
        } footer: {
            Button("Cancel") { dismiss() }
                .buttonStyle(.concept(.secondary))
                .keyboardShortcut(.cancelAction)
            Button(ColourPickerWords.use, action: use)
                .buttonStyle(.concept(.primary, full: true))
        }
    }

    private func use() {
        onPick(pick.result)
        dismiss()
    }

    /// The system picker stands at the colour, and moves it.
    private var picked: Binding<Color> {
        Binding { Color(hex: pick.hex) ?? Palette.ink } set: { pick.move(to: $0.hexString) }
    }

    private var typed: Binding<String> {
        Binding { pick.text } set: { pick.type($0) }
    }
}

/// The tracker in the colour being picked: a check-in card's head on its
/// solid, then a row.
private struct ColourSample: View {
    let emoji: String
    let name: String
    @Environment(\.trackerLabel) private var label

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Radius.field)
        VStack(spacing: 0) {
            HStack(spacing: Space.s3) {
                EmojiView(emoji, size: 22, scales: false)
                    .frame(width: 40, height: 40)
                    .background(Palette.white, in: .circle)
                Text(verbatim: name)
                    .type(.section, weight: .bold)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.s4)
            .foregroundStyle(label.palette.onSolid)
            .background(label.palette.solid)
            .solidRing(in: Rectangle())
            HStack(spacing: Space.s3) {
                EmojiView(emoji, size: 20, scales: false)
                    .frame(width: 36, height: 36)
                    .background(label.palette.tint, in: RoundedRectangle(cornerRadius: 11))
                Text(verbatim: name)
                    .type(.row, weight: .semibold)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: ColourPickerWords.log)
                    .type(.caption, weight: .bold)
                    .foregroundStyle(label.palette.ink)
                    .padding(.vertical, 6)
                    .padding(.horizontal, Space.s3)
                    .background(label.palette.tint, in: .capsule)
            }
            .padding(.vertical, Space.s3)
            .padding(.horizontal, Space.s4)
            .background(Palette.page)
        }
        .clipShape(shape)
        .innerRing(Palette.line, in: shape)
        .accessibilityHidden(true)
    }
}

extension Color {
    /// A `#RRGGBB` colour in sRGB; `nil` for anything `normalizeHex` refuses.
    nonisolated init?(hex: String) {
        guard let hex = CustomColor.normalizeHex(hex), let c = RGBA(hex: hex) else { return nil }
        self.init(.sRGB, red: c.r / 255, green: c.g / 255, blue: c.b / 255, opacity: 1)
    }

    /// The colour as `#RRGGBB` in sRGB, each channel rounded to a byte: one
    /// from a wider gamut is brought to the nearest sRGB has. Its opacity is
    /// left out.
    var hexString: String {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return RGBA(0x000000).hexString }
        func byte(_ channel: CGFloat) -> Double { (min(max(Double(channel), 0), 1) * 255).rounded() }
        return RGBA(r: byte(r), g: byte(g), b: byte(b)).hexString
    }
}

#Preview("Pick a colour") {
    @Previewable @State var colour = TrackerLabel.ownSample.rawValue
    @Previewable @State var isOpen = true
    Button("Colour \(colour)") { isOpen = true }
        .buttonStyle(.concept(.secondary))
        .sheet(isPresented: $isOpen) {
            ColourSheet(value: colour, emoji: "🎸", name: "Guitar practice", theme: .light) { colour = $0 }
        }
}
