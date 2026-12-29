// A tracker's emoji and a colour of its owner's own in the app (web D-37;
// docs/ios/port/10-design-system.md §3.3.1, §7.1): the mark a primitive draws,
// the palette of a hex, and the colour sheet's hex and colour, there and
// back. What the pickers hold and say is tested in TrackerKit
// (`TrackerPickersTests`).

import SwiftUI
import Testing
import TrackerKit
import UIKit

@testable import Tracker

@Suite struct TrackerMarkTests {
    @Test func aPrimitiveDrawsTheEmojiWhenThereIsOne() {
        #expect(LeadMark(emoji: "🎸", icon: .run) == .emoji("🎸"))
        #expect(LeadMark(emoji: "🎸", icon: nil) == .emoji("🎸"))
        #expect(LeadMark(emoji: nil, icon: .lock) == .icon(.lock))
        #expect(LeadMark(emoji: "", icon: .lock) == .icon(.lock))
        #expect(LeadMark(emoji: nil, icon: nil) == nil && LeadMark(emoji: "", icon: nil) == nil)
        #expect(LeadMark.emoji("🎸").isEmoji && !LeadMark.icon(.lock).isEmoji)
    }

    /// `TrackerGlyph.jsx`: an emoji is drawn at 1.1 times the icon's size,
    /// rounded, in a square 1.2 times its own.
    @Test func anEmojiIsDrawnATouchLarger() {
        #expect(LeadMarkView.emojiSize(20) == 22)
        #expect(LeadMarkView.emojiSize(18) == 20)
        #expect(LeadMarkView.emojiSize(13) == 14)
        #expect(EmojiView.box(20) == 24)
    }

    /// A hex's fifteen roles are the ones TrackerKit works out, in light and
    /// dark, and its mixes the composites of the same colour.
    @Test(arguments: ["#C2267A", "#FF0000", "#F5F5F5", "#101010", "#3E6CA0"])
    func aColourOfItsOwnHasItsRoles(_ hex: String) throws {
        let label = try #require(TrackerLabel.custom(hex))
        let roles = try #require(CustomColor.roles(hex))
        for role in LabelRole.allCases {
            let ui = UIColor(label.palette[role]), token = roles.colors[role]
            #expect(isNear(channels(ui, .light), token.light), "\(hex) \(role) in light")
            #expect(isNear(channels(ui, .dark), token.dark), "\(hex) \(role) in dark")
        }
        for kind in LabelComposite.allCases {
            let ui = UIColor(label.mix(kind))
            #expect(isNear(channels(ui, .light), Contrast.composite(kind, label: label, theme: .light)), "\(hex) \(kind) in light")
            #expect(isNear(channels(ui, .dark), Contrast.composite(kind, label: label, theme: .dark)), "\(hex) \(kind) in dark")
        }
    }

    /// More colours than the store keeps, and the first is still right.
    @Test func aColourMadeAgainIsTheSame() throws {
        let first = try #require(TrackerLabel.custom("#C2267A"))
        let before = UIColor(first.palette.solid)
        for step in 0 ..< 200 {
            let hex = "#" + String(step * 83_521 % 0xFFFFFF, radix: 16, uppercase: true).leftPadded(to: 6)
            _ = TrackerLabel.custom(hex)?.palette.tint
        }
        #expect(isNear(channels(UIColor(first.palette.solid), .light), channels(before, .light)))
        #expect(isNear(channels(UIColor(first.palette.solid), .dark), channels(before, .dark)))
    }

    /// White is under the emoji on the small card New tracker and settings
    /// draw, as on the check-in's card it previews (`Create.module.css`,
    /// `.cardIcon`).
    @MainActor @Test(arguments: ["grey", "#C2267A", "#F7E36B", "#101010"]) func thePreviewsEmojiIsOnWhite(_ color: String) throws {
        var draft = TrackerDraft.empty
        draft.name = "Glasses"
        draft.icon = "\u{1F95B}"
        draft.color = color
        let model = TrackerForm.previewModel(draft, viewer: UnitsViewer(system: .metric, did: nil), locale: Locale(identifier: "en_GB"))
        let card = PreviewCheckinCard(model: model, glyph: TrackerGlyph.draftAsTracker(draft))
        let painted = try Painted.inWindow(card, size: CGSize(width: 340, height: 160))
        // Inside the disc's edge, past the emoji's own square.
        let under = painted.colour(22.5, 33)
        #expect(under.r > 250 && under.g > 250 && under.b > 250, "\(color): \(under)")
    }

    @Test(arguments: ["#C2267A", "#000000", "#FFFFFF", "#3E6CA0", "#F2B53A", "#010203", "#FEFDFC"])
    func aHexIsAColourAndBack(_ hex: String) {
        #expect(Color(hex: hex)?.hexString == hex)
    }

    @Test func whatIsNoHexIsNoColour() {
        #expect(Color(hex: "c2267a")?.hexString == "#C2267A")
        #expect(Color(hex: "#abc")?.hexString == "#AABBCC")
        #expect(Color(hex: "zz") == nil && Color(hex: "") == nil && Color(hex: "#12345") == nil)
        // A colour wider than sRGB comes back as the nearest sRGB has.
        #expect(Color(.displayP3, red: 1, green: 0, blue: 0).hexString == "#FF0000")
    }

    /// The ring of Any colour is the web's `--spectrum`, stop for stop.
    @Test func theSpectrumIsTheTokens() {
        #expect(Palette.spectrum.count == NeutralTokens.spectrum.count && Palette.spectrum.count == 8)
        for (colour, token) in zip(Palette.spectrum, NeutralTokens.spectrum) {
            #expect(isNear(channels(UIColor(colour), .light), token))
            #expect(isNear(channels(UIColor(colour), .dark), token))
        }
        #expect(NeutralTokens.spectrum.first == NeutralTokens.spectrum.last, "a ring closes on the colour it starts from")
    }
}

private extension String {
    func leftPadded(to count: Int) -> String {
        String(repeating: "0", count: max(0, count - self.count)) + self
    }
}
