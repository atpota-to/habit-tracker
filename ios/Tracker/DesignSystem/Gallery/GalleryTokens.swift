// The gallery's "Tokens" page (docs/ios/port/10-design-system.md §11), after
// the web's `src/ui/gallery/sections/00-Tokens.jsx`: every token in the theme
// the device is in, text on surfaces with its contrast, each label's roles, the
// check-in's surface, the type scale, the icons, and motion to play. DEBUG only.
//
// The lists here are also what the token tests walk, so a token TrackerKit
// gains and `Palette` doesn't is a failure.

#if DEBUG
import SwiftUI
import TrackerKit

struct GalleryTokens: View {
    var body: some View {
        ForEach(PaletteGroup.all) { ColourGroup(group: $0) }
        GalleryShadows()
        GalleryMeasures()
        GalleryTextMatrix()
        GalleryLabels()
        GalleryCheckinSurface()
        GalleryType()
        GalleryIcons()
        GalleryPress()
        GalleryMotion()
        GalleryHaptics()
    }
}

// MARK: - Colours

/// `Palette`'s colours beside the tokens they are made from.
struct PaletteGroup: Identifiable {
    struct Entry: Identifiable {
        var name: String
        var colour: Color
        var token: ThemedColor
        var id: String { name }

        init(_ name: String, _ colour: Color, _ token: ThemedColor) {
            self.name = name
            self.colour = colour
            self.token = token
        }
    }

    var title: String
    var entries: [Entry]
    var id: String { title }

    static let all: [PaletteGroup] = [
        .init(title: "Surfaces", entries: [
            .init("page", Palette.page, NeutralTokens.page),
            .init("paper", Palette.paper, NeutralTokens.paper),
            .init("canvas", Palette.canvas, NeutralTokens.canvas),
            .init("surface", Palette.surface, NeutralTokens.surface),
            .init("sunken", Palette.sunken, NeutralTokens.sunken),
            .init("fill", Palette.fill, NeutralTokens.fill),
            .init("fill2", Palette.fill2, NeutralTokens.fill2),
            .init("fill3", Palette.fill3, NeutralTokens.fill3),
            .init("fillOn", Palette.fillOn, NeutralTokens.fillOn),
            .init("chipFill", Palette.chipFill, NeutralTokens.chipFill),
            .init("raised", Palette.raised, NeutralTokens.raised),
            .init("avatar", Palette.avatar, NeutralTokens.avatar),
            .init("white", Palette.white, NeutralTokens.white),
        ]),
        .init(title: "Lines", entries: [
            .init("rule", Palette.rule, NeutralTokens.rule),
            .init("line", Palette.line, NeutralTokens.line),
            .init("lineStrong", Palette.lineStrong, NeutralTokens.lineStrong),
            .init("lineField", Palette.lineField, NeutralTokens.lineField),
            .init("lineDash", Palette.lineDash, NeutralTokens.lineDash),
            .init("grabber", Palette.grabber, NeutralTokens.grabber),
        ]),
        .init(title: "Text and icons", entries: [
            .init("ink", Palette.ink, NeutralTokens.ink),
            .init("onInk", Palette.onInk, NeutralTokens.onInk),
            .init("ink2", Palette.ink2, NeutralTokens.ink2),
            .init("ink3", Palette.ink3, NeutralTokens.ink3),
            .init("dim", Palette.dim, NeutralTokens.dim),
            .init("faint", Palette.faint, NeutralTokens.faint),
            .init("placeholder", Palette.placeholder, NeutralTokens.placeholder),
            .init("iconDim", Palette.iconDim, NeutralTokens.iconDim),
            .init("kbdBg", Palette.kbdBg, NeutralTokens.kbdBg),
            .init("kbdEdge", Palette.kbdEdge, NeutralTokens.kbdEdge),
            .init("kbdInk", Palette.kbdInk, NeutralTokens.kbdInk),
        ]),
        .init(title: "Check-in", entries: [
            .init("checkin", Palette.checkin, NeutralTokens.checkin),
            .init("checkinPage", Palette.checkinPage, NeutralTokens.checkinPage),
            .init("checkinRaised", Palette.checkinRaised, NeutralTokens.checkinRaised),
            .init("checkinChip", Palette.checkinChip, NeutralTokens.checkinChip),
            .init("checkinStrip", Palette.checkinStrip, NeutralTokens.checkinStrip),
            .init("checkinKey", Palette.checkinKey, NeutralTokens.checkinKey),
            .init("checkinTrack", Palette.checkinTrack, NeutralTokens.checkinTrack),
            .init("checkinInk", Palette.checkinInk, NeutralTokens.checkinInk),
            .init("checkinInk2", Palette.checkinInk2, NeutralTokens.checkinInk2),
            .init("checkinDim", Palette.checkinDim, NeutralTokens.checkinDim),
            .init("checkinFaint", Palette.checkinFaint, NeutralTokens.checkinFaint),
            .init("checkinKbdInk", Palette.checkinKbdInk, NeutralTokens.checkinKbdInk),
            .init("checkinOn", Palette.checkinOn, NeutralTokens.checkinOn),
            .init("checkinOnInk", Palette.checkinOnInk, NeutralTokens.checkinOnInk),
            .init("checkinFocus", Palette.checkinFocus, NeutralTokens.checkinFocus),
            .init("checkinSidebar", Palette.checkinSidebar, NeutralTokens.checkinSidebar),
            .init("checkinSidebarGo", Palette.checkinSidebarGo, NeutralTokens.checkinSidebarGo),
            .init("checkinSidebarGoInk", Palette.checkinSidebarGoInk, NeutralTokens.checkinSidebarGoInk),
            .init("night", Palette.night, NeutralTokens.night),
            .init("nightRaised", Palette.nightRaised, NeutralTokens.nightRaised),
            .init("nightChip", Palette.nightChip, NeutralTokens.nightChip),
            .init("nightStrip", Palette.nightStrip, NeutralTokens.nightStrip),
            .init("nightKey", Palette.nightKey, NeutralTokens.nightKey),
            .init("nightTrack", Palette.nightTrack, NeutralTokens.nightTrack),
            .init("nightDim", Palette.nightDim, NeutralTokens.nightDim),
            .init("nightFaint", Palette.nightFaint, NeutralTokens.nightFaint),
        ]),
        .init(title: "The app's mark", entries: [
            .init("brandSheet", Palette.brandSheet, NeutralTokens.brandSheet),
            .init("brandPaper", Palette.brandPaper, NeutralTokens.brandPaper),
            .init("brandPaperFar", Palette.brandPaperFar, NeutralTokens.brandPaperFar),
            .init("brandCell", Palette.brandCell, NeutralTokens.brandCell),
            .init("brandBrick", Palette.brandBrick, NeutralTokens.brandBrick),
            .init("brandMustard", Palette.brandMustard, NeutralTokens.brandMustard),
            .init("brandMoss", Palette.brandMoss, NeutralTokens.brandMoss),
            .init("brandSlate", Palette.brandSlate, NeutralTokens.brandSlate),
            .init("brandPlum", Palette.brandPlum, NeutralTokens.brandPlum),
            .init("brandShadow", Palette.brandShadow, NeutralTokens.brandShadow),
        ]),
        .init(title: "On a solid, focus and depth", entries: [
            .init("onSolidWash", Palette.onSolidWash, NeutralTokens.onSolidWash),
            .init("onSolidWash2", Palette.onSolidWash2, NeutralTokens.onSolidWash2),
            .init("focus", Palette.focus, NeutralTokens.focus),
            .init("scrim", Palette.scrim, NeutralTokens.scrim),
            .init("solidRing", Palette.solidRing, NeutralTokens.solidRing),
            .init("raisedShadow", Palette.raisedShadow, NeutralTokens.raisedShadow),
            .init("sheetShadow", Palette.sheetShadow, NeutralTokens.sheetShadow),
            .init("dialogShadow", Palette.dialogShadow, NeutralTokens.dialogShadow),
            .init("cardShadow", Palette.cardShadow, NeutralTokens.cardShadow),
        ]),
    ]
}

private struct ColourGroup: View {
    let group: PaletteGroup

    var body: some View {
        GalleryGroup(group.title) {
            GalleryGrid(minimum: 158, rowSpacing: Space.s2) {
                ForEach(group.entries) { TokenSwatch(name: $0.name, colour: $0.colour, token: $0.token) }
            }
        }
    }
}

/// A colour over a check pattern, so a translucent one reads, with its name and
/// what it is in this theme.
private struct TokenSwatch: View {
    let name: String
    let colour: Color
    let token: ThemedColor
    /// Only to print the value: nothing else in the app asks (§3.1).
    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        HStack(spacing: Space.s2) {
            ZStack {
                CheckPattern()
                colour
            }
            .frame(width: 36, height: 36)
            .clipShape(.rounded(Radius.segment))
            .innerRing(Palette.line, in: .rounded(Radius.segment))
            .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: name).type(.caption, weight: .bold)
                Text(verbatim: token[colorScheme == .dark ? .dark : .light].hexString)
                    .type(.micro, weight: .semibold)
                    .foregroundStyle(Palette.dim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

private struct CheckPattern: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Palette.page))
            for row in 0...Int(size.height / 6) {
                for column in 0...Int(size.width / 6) where (row + column).isMultiple(of: 2) {
                    let cell = CGRect(x: CGFloat(column) * 6, y: CGFloat(row) * 6, width: 6, height: 6)
                    context.fill(Path(cell), with: .color(Palette.line))
                }
            }
        }
    }
}

// MARK: - Shadows, corners, space

private struct GalleryShadows: View {
    var body: some View {
        GalleryGroup("Shadows", on: .canvas, padding: Space.s10) {
            GalleryGrid(minimum: 100, spacing: Space.s10, rowSpacing: Space.s12) {
                sample("raised", .raised)
                sample("card", .card)
                sample("sheet", .sheet)
                sample("dialog", .dialog)
            }
        }
    }

    @ViewBuilder private func sample(_ name: String, _ depth: Depth) -> some View {
        let shape = RoundedRectangle.rounded(Radius.field)
        let words = Text(verbatim: name).type(.rowSm).frame(maxWidth: .infinity, minHeight: Space.s16)
        if depth == .raised {
            words.raised(in: shape)
        } else {
            words.background { shape.fill(Palette.surface).depth(depth) }
        }
    }
}

private struct GalleryMeasures: View {
    private struct NamedLength: Identifiable {
        var name: String
        var value: CGFloat
        var id: String { name }

        init(_ name: String, _ value: CGFloat) {
            self.name = name
            self.value = value
        }
    }

    private let radii: [NamedLength] = [
        .init("checkinCard", Radius.checkinCard), .init("sheet", Radius.sheet), .init("hero", Radius.hero),
        .init("heroDesk", Radius.heroDesk), .init("cardLarge", Radius.cardLarge), .init("card", Radius.card),
        .init("choice", Radius.choice), .init("button", Radius.button), .init("pick", Radius.pick),
        .init("field", Radius.field), .init("nav", Radius.nav), .init("chip", Radius.chip),
        .init("segment", Radius.segment), .init("cell", Radius.cell), .init("kbd", Radius.kbd),
    ]

    private let spaces: [NamedLength] = [
        .init("s1", Space.s1), .init("s2", Space.s2), .init("s3", Space.s3), .init("s4", Space.s4),
        .init("s5", Space.s5), .init("s6", Space.s6), .init("s7", Space.s7), .init("s8", Space.s8),
        .init("s10", Space.s10), .init("s12", Space.s12), .init("s14", Space.s14), .init("s16", Space.s16),
        .init("gutter", Space.gutter), .init("gutterTitle", Space.gutterTitle),
    ]

    private let sizes: [NamedLength] = [
        .init("target", Size.target), .init("buttonH", Size.buttonH), .init("buttonHPanel", Size.buttonHPanel),
        .init("buttonHSmall", Size.buttonHSmall), .init("fieldH", Size.fieldH), .init("rowHMin", Size.rowHMin),
        .init("rowH", Size.rowH), .init("chipH", Size.chipH), .init("cell", Size.cell), .init("swatch", Size.swatch),
        .init("checkbox", Size.checkbox), .init("avatar", Size.avatar), .init("icon", Size.icon),
        .init("fadeEdge", Size.fadeEdge), .init("fadeFoot", Size.fadeFoot),
    ]

    var body: some View {
        GalleryGroup("Corners") {
            GalleryGrid(minimum: 100, rowSpacing: Space.s4) {
                ForEach(radii) { radius in
                    VStack(alignment: .leading, spacing: Space.s1) {
                        Color.clear.frame(height: 72)
                            .background(Palette.fillOn, in: .rounded(radius.value))
                            .innerRing(Palette.line, in: .rounded(radius.value))
                            .accessibilityHidden(true)
                        caption(radius)
                    }
                }
            }
        }
        GalleryGroup("Space") { bars(spaces) }
        GalleryGroup("Sizes", note: "Heights and boxes, drawn to scale.") { bars(sizes) }
    }

    private func bars(_ measures: [NamedLength]) -> some View {
        GalleryGrid(minimum: 158) {
            ForEach(measures) { measure in
                VStack(alignment: .leading, spacing: Space.s1) {
                    Capsule().fill(Palette.ink).frame(width: measure.value, height: 8).accessibilityHidden(true)
                    caption(measure)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func caption(_ measure: NamedLength) -> some View {
        Text(verbatim: "\(measure.name) \(Int(measure.value))").type(.caption, weight: .bold)
    }
}

// MARK: - Text on surfaces

private struct GalleryTextMatrix: View {
    private typealias Entry = PaletteGroup.Entry

    private let texts: [Entry] = [
        .init("ink", Palette.ink, NeutralTokens.ink), .init("ink2", Palette.ink2, NeutralTokens.ink2),
        .init("ink3", Palette.ink3, NeutralTokens.ink3), .init("dim", Palette.dim, NeutralTokens.dim),
        .init("faint", Palette.faint, NeutralTokens.faint),
    ]

    private let surfaces: [Entry] = [
        .init("page", Palette.page, NeutralTokens.page), .init("canvas", Palette.canvas, NeutralTokens.canvas),
        .init("surface", Palette.surface, NeutralTokens.surface), .init("sunken", Palette.sunken, NeutralTokens.sunken),
        .init("fill", Palette.fill, NeutralTokens.fill), .init("fill2", Palette.fill2, NeutralTokens.fill2),
        .init("fill3", Palette.fill3, NeutralTokens.fill3), .init("fillOn", Palette.fillOn, NeutralTokens.fillOn),
        .init("raised", Palette.raised, NeutralTokens.raised),
    ]

    private let quiet: Set = ["page", "canvas", "surface", "sunken"]

    @Environment(\.colorScheme) private var colorScheme

    var body: some View {
        GalleryGroup(
            "Text on surfaces",
            note: "Contrast in this theme. Faint is for the page, canvas, surface and sunken only."
        ) {
            ScrollView(.horizontal) {
                Grid(alignment: .leading, horizontalSpacing: Space.s2, verticalSpacing: Space.s2) {
                    GridRow {
                        Color.clear.frame(width: 1, height: 1).accessibilityHidden(true)
                        ForEach(surfaces) { Text(verbatim: $0.name).type(.caption, weight: .bold) }
                    }
                    ForEach(texts) { text in
                        GridRow {
                            Text(verbatim: text.name).type(.caption, weight: .bold)
                            ForEach(surfaces) { cell(text, on: $0) }
                        }
                    }
                }
                .padding(Space.s2)
            }
            .innerRing(Palette.line, in: .rounded(Radius.card))
        }
    }

    private func cell(_ text: Entry, on surface: Entry) -> some View {
        let theme: ThemedColor.Theme = colorScheme == .dark ? .dark : .light
        let used = text.name != "faint" || quiet.contains(surface.name)
        let ratio = Contrast.ratio(text.token[theme], surface.token[theme])
        return VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: "Aa").type(.rowSm)
            Text(verbatim: used ? ratio.formatted(.number.precision(.fractionLength(1))) + ":1" : "Not used")
                .type(.micro, weight: .heavy)
        }
        .foregroundStyle(used ? text.colour : Palette.ink)
        .fixedSize()
        .frame(minWidth: 72, maxWidth: .infinity, alignment: .leading)
        .padding(Space.s2)
        .background(surface.colour, in: .rounded(Radius.cell))
        .innerRing(Palette.rule, in: .rounded(Radius.cell))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(text.name) on \(surface.name)"))
        .accessibilityValue(Text(verbatim: used ? "\(ratio.formatted(.number.precision(.fractionLength(1)))) to 1" : "Not used"))
    }
}

// MARK: - Labels

private struct GalleryLabels: View {
    var body: some View {
        GalleryGroup(
            "Labels",
            note: "Put .trackerLabel(_:) on a view and read label.palette inside it. No label is grey."
        ) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Space.s4, alignment: .top)], spacing: Space.s4) {
                ForEach(TrackerLabel.allCases, id: \.self) { LabelCard().trackerLabel($0) }
            }
        }
    }
}

private struct LabelCard: View {
    @Environment(\.trackerLabel) private var label

    /// The sample week on a tile: kilometres, a day each.
    private let week: [Double] = [3.2, 0, 0, 5, 0, 5.9, 0]

    var body: some View {
        let l = label.palette
        VStack(alignment: .leading, spacing: Space.s3) {
            Text(verbatim: label.displayName).type(.row)
            GalleryGrid(minimum: 136, spacing: Space.s2) {
                ForEach(LabelRole.allCases, id: \.self) { role in
                    TokenSwatch(name: role.rawValue, colour: l[role], token: LabelTokens.color(role, label))
                }
            }
            solid(l).surfaceTone(.solid)
            tile(l)
            checkin(l).surfaceTone(.checkin)
            HStack(spacing: Space.s3) {
                Circle().fill(l.solid).solidRing(in: .circle).frame(width: Size.swatch, height: Size.swatch)
                Circle().fill(l.solid).solidRing(in: .circle).frame(width: Size.swatch, height: Size.swatch)
                    .outerRing(Palette.ink, width: 3, gap: 3, in: .circle)
            }
            .padding(Space.s2)
            .accessibilityHidden(true)
        }
        .padding(Space.s4)
        .background(Palette.surface, in: .rounded(Radius.card))
        .innerRing(Palette.line, in: .rounded(Radius.card))
    }

    private func solid(_ l: LabelPalette) -> some View {
        VStack(alignment: .leading, spacing: Space.s2) {
            Text(verbatim: "Mood").type(.row)
            Text(verbatim: "How was your mood?").type(.sheet)
            Text(verbatim: "Tap an answer to log it and move on.").type(.secondary).foregroundStyle(l.onSolidDim)
            HStack(spacing: Space.s2) {
                pick("Okay", l.glass)
                pick("5 km", Palette.onSolidWash)
                pick("5.9 km", Palette.white).foregroundStyle(l.onWhite)
            }
            Text(verbatim: "Change it first").type(.rowSm)
                .frame(maxWidth: .infinity, minHeight: Size.target)
                .innerRing(l.onSolidLine, width: 1.5, in: .rounded(Radius.segment))
        }
        .padding(.leading, Space.s5)
        .padding([.vertical, .trailing], Space.s4)
        .foregroundStyle(l.onSolid)
        .background(l.solid, in: .rounded(Radius.card))
        .solidRing(in: .rounded(Radius.card))
    }

    private func pick(_ words: String, _ fill: Color) -> some View {
        Text(verbatim: words).type(.row, weight: .heavy, face: .display)
            .frame(maxWidth: .infinity, minHeight: Size.target)
            .background(fill, in: .rounded(Radius.segment))
    }

    private func tile(_ l: LabelPalette) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "Run").type(.rowSm, weight: .heavy)
            HStack(alignment: .firstTextBaseline, spacing: Space.s1) {
                Text(verbatim: "14.1").type(.tileMD)
                Text(verbatim: "/ 20 km").type(.secondary, weight: .bold).foregroundStyle(l.inkDeep)
            }
            Text(verbatim: "5.9 to go tonight").type(.caption, weight: .semibold).foregroundStyle(l.ink)
            HStack(alignment: .bottom, spacing: 5) {
                ForEach(week.indices, id: \.self) { day in
                    VStack(spacing: Space.s1) {
                        let logged = week[day] > 0
                        RoundedRectangle.rounded(logged ? Radius.miniBar : Radius.miniBarStub)
                            .fill(logged ? l.mark : l.soft)
                            .frame(height: logged ? 56 * week[day] / 6 : 4)
                            .frame(height: 56, alignment: .bottom)
                        Text(verbatim: GalleryWeek.letters[day]).type(.nano).foregroundStyle(l.inkDeep)
                    }
                }
            }
            .padding(.top, Space.s2)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "This week: logged on 3 of 7 days"))
            Capsule().fill(Palette.sunken).frame(height: 6)
                .overlay(alignment: .leading) { Capsule().fill(l.mid).frame(width: 160) }
                .padding(.top, Space.s2)
                .accessibilityHidden(true)
        }
        .padding(.leading, Space.s5)
        .padding([.vertical, .trailing], Space.s4)
        .background(l.tint, in: .rounded(Radius.card))
    }

    private func checkin(_ l: LabelPalette) -> some View {
        HStack(spacing: Space.s3) {
            SampleChip(words: "Run", dot: l.dot)
            HStack(spacing: Space.s1) {
                ForEach(0..<5, id: \.self) { step in
                    Capsule().fill(step < 2 ? Palette.white : step == 2 ? l.bright : Palette.checkinTrack)
                        .frame(height: Size.progressSegmentH)
                }
            }
            .accessibilityHidden(true)
        }
        .padding(Space.s4)
        .background(Palette.checkinPage, in: .rounded(Radius.card))
        .foregroundStyle(Palette.checkinInk)
    }
}

/// A chip as the hero draws it, for the token samples only.
private struct SampleChip: View {
    let words: String
    let dot: Color

    var body: some View {
        HStack(spacing: Space.s2) {
            Circle().fill(dot).frame(width: Size.queueDot, height: Size.queueDot)
            Text(verbatim: words).type(.secondary, weight: .bold)
        }
        .padding(.leading, 10)
        .padding(.trailing, Space.s3)
        .frame(minHeight: Size.chipH)
        .background(Palette.checkinChip, in: .capsule)
    }
}

// MARK: - The check-in's surface

private struct GalleryCheckinSurface: View {
    var body: some View {
        GalleryGroup("Check-in surface") {
            VStack(alignment: .leading, spacing: Space.s2) {
                HStack {
                    Text(verbatim: "Evening check-in").type(.secondary).foregroundStyle(Palette.checkinDim)
                    Spacer()
                    Text(verbatim: "23-day streak").type(.secondary, weight: .bold).foregroundStyle(Palette.checkinFaint)
                }
                Text(verbatim: "6 to go").type(.heroNumber)
                Text(verbatim: "About 2 minutes").type(.secondary).foregroundStyle(Palette.checkinDim)
                GalleryGrid(minimum: 96, spacing: Space.s2) {
                    ForEach(TrackerLabel.allCases, id: \.self) { SampleChip(words: $0.displayName, dot: $0.palette.dot) }
                }
                .padding(.top, Space.s2)
                HStack {
                    Text(verbatim: "Mood: Good").type(.secondary, weight: .bold)
                    Spacer()
                    Text(verbatim: "Add a note").type(.secondary).foregroundStyle(Palette.checkinDim)
                }
                .padding(.horizontal, 14)
                .frame(minHeight: Size.undoStripH)
                .background(Palette.checkinStrip, in: .rounded(Radius.field))
                .padding(.top, Space.s2)
                Text(verbatim: "Start").type(.button)
                    .frame(maxWidth: .infinity, minHeight: Size.buttonH)
                    .foregroundStyle(Palette.checkinOnInk)
                    .background(Palette.checkinOn, in: .rounded(Radius.button))
                    .padding(.top, Space.s3)
            }
            .padding(Space.s5)
            .foregroundStyle(Palette.checkinInk)
            .background(Palette.checkin, in: .rounded(Radius.hero))
            .surfaceTone(.checkin)
            .frame(maxWidth: 420)
        }
    }
}

// MARK: - Type

private struct GalleryType: View {
    private struct Sample: Identifiable {
        var use: String
        var role: TypeRole
        var words: String
        var id: String { use }

        init(_ use: String, _ role: TypeRole, _ words: String) {
            self.use = use
            self.role = role
            self.words = words
        }
    }

    private let scale: [Sample] = [
        .init("SolidHero’s figure (iPad)", .heroXL, "14.1"),
        .init("Card question (iPad)", .hero, "How was your mood?"),
        .init("Card question (iPhone)", .question, "How was your mood?"),
        .init("Page title (iPad)", .titleXL, "Trackers"),
        .init("Page title (iPhone)", .title, "Friends"),
        .init("Sub-page title", .subtitle, "Groups and challenges"),
        .init("Sheet title", .sheet, "Join the challenge"),
        .init("Section heading", .section, "This week"),
        .init("Primary button", .button, "Log 5.9 km"),
        .init("Smaller button", .buttonSm, "Start"),
        .init("Row title", .row, "Evening check-in"),
        .init("Small row title", .rowSm, "Garden log"),
        .init("Body", .body, "Picked chard. Last of the tomatoes are on the sill."),
        .init("Secondary", .secondary, "About 2 minutes"),
        .init("Caption, meta", .caption, "Evening check-in · 20:12"),
        .init("Key hint, day heads", .micro, "Mon 12"),
        .init("Day letters", .nano, "M T W T F S S"),
    ]

    private let figures: [Sample] = [
        .init("Amount on a card", .amountCard, "5.9"),
        .init("Clock on a card", .clockCard, "1:06:12"),
        .init("Amount on a page", .amountPage, "157.4"),
        .init("Clock on a page", .clockPage, "42:10"),
        .init("The hero’s number (iPad)", .heroNumberPad, "6 to go"),
        .init("SolidHero’s figure (iPhone)", .solidHeroValue, "27.5"),
        .init("The hero’s number (iPhone)", .heroNumber, "6 to go"),
        .init("Tile, extra large", .tileXL, "13"),
        .init("Stepper", .stepper, "20"),
        .init("Tile, large", .tileLG, "4h 10m"),
        .init("Rating (iPad)", .ratingNumberPad, "4"),
        .init("Tile, medium", .tileMD, "71.4"),
        .init("Rating (iPhone)", .ratingNumber, "4"),
        .init("A flow’s step (iPad)", .flowTitlePad, "How will you log it?"),
        .init("A flow’s step (iPhone)", .flowTitle, "How will you log it?"),
        .init("A sheet’s title with an icon", .sheetTitleWithIcon, "Log Run"),
        .init("Ring", .ringValue, "5"),
        .init("Log it again", .repeatAction, "Log the same again"),
        .init("Level title", .levelTitle, "Committed"),
        .init("A card’s tracker (iPad)", .cardName, "Strength"),
    ]

    private let weights: [(ConceptFace, ConceptWeight)] = [
        (.display, .bold), (.display, .heavy),
        (.text, .regular), (.text, .medium), (.text, .semibold), (.text, .bold), (.text, .heavy),
    ]

    var body: some View {
        GalleryGroup("Type") { rows(scale) }
        GalleryGroup("Figures", note: "The biggest stop at the largest ordinary text size and stay on one line.") {
            rows(figures)
        }
        GalleryGroup("Weights") {
            VStack(alignment: .leading, spacing: Space.s1) {
                ForEach(weights.indices, id: \.self) { index in
                    let (face, weight) = weights[index]
                    Text(verbatim: "\(face == .display ? "Gabarito" : "Rethink Sans") \(weight.rawValue) · 0123456789")
                        .type(.row, weight: weight, face: face)
                }
            }
        }
    }

    private func rows(_ samples: [Sample]) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(samples) { sample in
                let spec = sample.role.spec
                VStack(alignment: .leading, spacing: Space.s1) {
                    Text(verbatim: sample.words).type(sample.role)
                        .accessibilityLabel(Text(verbatim: "\(sample.use), \(sample.words)"))
                    GalleryNote("\(sample.use) · \(Int(spec.size))/\(Int(spec.line)) · \(spec.weight.rawValue) · \(sample.role)")
                }
                .padding(.vertical, Space.s3)
                .frame(maxWidth: .infinity, alignment: .leading)
                .hairline()
            }
        }
    }
}

// MARK: - Icons

private struct GalleryIcons: View {
    var body: some View {
        GalleryGroup("Tracker glyphs", note: "The web’s own drawings, in the tracker’s colour.") {
            grid(GlyphName.allCases.map(ConceptIcon.init), tile: true)
        }
        GalleryGroup("Icons") {
            grid(ConceptIcon.allCases.filter { $0.symbolName != nil }, tile: false)
        }
    }

    private func grid(_ icons: [ConceptIcon], tile: Bool) -> some View {
        GalleryGrid(minimum: 100, spacing: Space.s2, rowSpacing: Space.s4, alignment: .center) {
            ForEach(icons, id: \.self) { icon in
                VStack(spacing: Space.s1) {
                    if tile {
                        let label = TrackerLabel.allCases[(icons.firstIndex(of: icon) ?? 0) % TrackerLabel.allCases.count]
                        ConceptIconView(icon, size: 22, scales: false)
                            .foregroundStyle(label.palette.onSolid)
                            .frame(width: Size.avatar, height: Size.avatar)
                            .background(label.palette.solid, in: .rounded(Radius.trackerRowIcon))
                            .solidRing(in: .rounded(Radius.trackerRowIcon))
                            .trackerLabel(label)
                    } else {
                        ConceptIconView(icon, size: 24).frame(minHeight: Size.avatar)
                    }
                    Text(verbatim: icon.rawValue).type(.micro, weight: .semibold).foregroundStyle(Palette.dim)
                }
            }
        }
    }
}

// MARK: - Press states

private struct GalleryPress: View {
    @State private var presses = 0

    var body: some View {
        GalleryGroup("Press states", note: "Pressed: 14% of its own colour over it, at 98%. Under a pointer: 8%.") {
            VStack(alignment: .leading, spacing: Space.s3) {
                GalleryGrid(minimum: 150) {
                    SampleButton(words: "Primary", fill: Palette.ink, ink: Palette.onInk) { presses += 1 }
                    SampleButton(words: "Secondary", fill: Palette.fill, ink: Palette.ink) { presses += 1 }
                    SampleButton(words: "Label", fill: TrackerLabel.brick.palette.solid, ink: TrackerLabel.brick.palette.onSolid) { presses += 1 }
                    SampleButton(words: "Disabled", fill: Palette.fill, ink: Palette.ink) { presses += 1 }.disabled(true)
                    ForEach([(false, "At rest"), (true, "Held down")], id: \.1) { pressed, words in
                        Text(verbatim: words).type(.buttonSm)
                            .frame(maxWidth: .infinity, minHeight: Size.buttonH)
                            .background(TrackerLabel.slate.palette.solid, in: .rounded(Radius.button))
                            .pressState(pressed, in: .rounded(Radius.button))
                            .foregroundStyle(TrackerLabel.slate.palette.onSolid)
                    }
                }
                Text(verbatim: "\(presses) pressed").type(.section).rollsNumber(Double(presses))
                    .animation(Motion.quick, value: presses)
            }
            .frame(maxWidth: 420)
        }
    }
}

/// A plain button in the press layer, for this page only.
private struct SampleButton: View {
    let words: String
    let fill: Color
    let ink: Color
    let action: () -> Void

    private struct Style: ButtonStyle {
        let fill: Color
        let ink: Color

        func makeBody(configuration: Configuration) -> some View {
            configuration.label
                .frame(maxWidth: .infinity, minHeight: Size.buttonH)
                .background(fill, in: .rounded(Radius.button))
                .pressState(configuration.isPressed, in: .rounded(Radius.button))
                .foregroundStyle(ink)
        }
    }

    var body: some View {
        Button(action: action) { Text(verbatim: words).type(.buttonSm) }
            .buttonStyle(Style(fill: fill, ink: ink))
    }
}

// MARK: - Motion

private struct GalleryMotion: View {
    @State private var card = 0
    @State private var step = 0
    @State private var forward = true
    @State private var filled = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GalleryGroup("Motion", note: reduceMotion ? "Reduce Motion is on: the card fades, the rest changes at once." : nil) {
            VStack(alignment: .leading, spacing: Space.s4) {
                GalleryGrid(minimum: 150) {
                    SampleButton(words: "Next card", fill: Palette.fill, ink: Palette.ink) {
                        withAnimation(Motion.card.reduced(reduceMotion)) { card += 1 }
                    }
                    SampleButton(words: "Fill the bar", fill: Palette.fill, ink: Palette.ink) { filled.toggle() }
                }
                ZStack {
                    plate("Card \(card + 1)", TrackerLabel.allCases[card % TrackerLabel.allCases.count])
                        .id(card)
                        .transition(reduceMotion ? .opacity : .cardSlide(.trailing))
                }
                GalleryGrid(minimum: 150) {
                    SampleButton(words: "Back", fill: Palette.fill, ink: Palette.ink) { move(false) }
                    SampleButton(words: "Next step", fill: Palette.fill, ink: Palette.ink) { move(true) }
                }
                ZStack {
                    plate("Step \(step + 1)", .grey)
                        .id(step)
                        .transition(reduceMotion ? .identity : .stepSlide(forward ? .trailing : .leading))
                }
                Capsule().fill(Palette.sunken).frame(height: 10)
                    .overlay(alignment: .leading) {
                        GeometryReader { proxy in
                            Capsule().fill(TrackerLabel.moss.palette.mark)
                                .frame(width: proxy.size.width * (filled ? 0.8 : 0.3))
                        }
                    }
                    .animation(Motion.step.unless(reduceMotion), value: filled)
                    .accessibilityHidden(true)
            }
            .frame(maxWidth: 420)
        }
    }

    private func move(_ ahead: Bool) {
        guard ahead || step > 0 else { return }
        forward = ahead
        withAnimation(Motion.step.unless(reduceMotion)) { step += ahead ? 1 : -1 }
    }

    private func plate(_ words: String, _ label: TrackerLabel) -> some View {
        Text(verbatim: words).type(.subtitle)
            .frame(maxWidth: .infinity, minHeight: 96)
            .foregroundStyle(label.palette.onSolid)
            .background(label.palette.solid, in: .rounded(Radius.card))
            .solidRing(in: .rounded(Radius.card))
            .trackerLabel(label)
    }
}

// MARK: - Haptics

private struct GalleryHaptics: View {
    @State private var intent = HapticIntent.select
    @State private var taps = 0

    var body: some View {
        GalleryGroup("Haptics", note: "Felt on an iPhone, when the account vibrates on a tap and motion isn’t reduced.") {
            GalleryGrid(minimum: 110) {
                ForEach(HapticIntent.allCases, id: \.self) { intent in
                    SampleButton(words: intent.rawValue, fill: Palette.fill, ink: Palette.ink) {
                        self.intent = intent
                        taps += 1
                    }
                }
            }
            .haptic(trigger: taps) { _, _ in intent }
        }
    }
}
#endif
