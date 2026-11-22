import Foundation
import Testing
import TrackerKit

/// The colour half of the design system that lives in TrackerKit (10 §3,
/// §13): the generated tokens against `tokens.css`, the mixed colours of
/// §3.4, and the port of `scripts/design/check-tokens.mjs`'s contrast run
/// (§3.7).
///
/// Two fixtures, neither typed by hand (`ios/Tools/README.md`):
/// `design-tokens.json` is what `export-tokens.mjs` resolved when it wrote
/// the Swift constants, `contrast-checks.json` is what the web's own check
/// printed, line for line.
@Suite struct ContrastTests {
    // MARK: RGBA

    @Test func hexReadsEveryCSSLength() {
        #expect(RGBA(hex: "#17161D") == RGBA(r: 23, g: 22, b: 29))
        #expect(RGBA(hex: "17161d") == RGBA(r: 23, g: 22, b: 29))
        #expect(RGBA(hex: "#fff") == RGBA(r: 255, g: 255, b: 255))
        #expect(RGBA(hex: "#F2B") == RGBA(r: 255, g: 34, b: 187))
        #expect(RGBA(hex: "#000000FF") == RGBA(r: 0, g: 0, b: 0, a: 1))
        #expect(RGBA(hex: "#FFFFFF00") == RGBA(r: 255, g: 255, b: 255, a: 0))
        #expect(RGBA(hex: "#0f08") == RGBA(r: 0, g: 255, b: 0, a: 136.0 / 255))
        for bad in ["", "#", "#12", "#12345", "#1234567", "#123456789", "#ggg", "#17161G", " #fff", "#fff ", "rgb(0,0,0)"] {
            #expect(RGBA(hex: bad) == nil, "\(bad)")
        }
        // A digit of another script is not a hex digit.
        #expect(RGBA(hex: "#\u{0661}\u{0662}\u{0663}") == nil)
    }

    @Test func hexPrintsTheChannelsRoundedAsMathRound() {
        #expect(RGBA(r: 23, g: 22, b: 29).hex == "#17161D")
        #expect(RGBA(r: 255, g: 255, b: 255, a: 0.18).hex == "#FFFFFF")
        #expect(RGBA(r: 238.5, g: 0.49, b: 254.6).hex == "#EF00FF")
        #expect(RGBA.clear.hex == "#000000")
        // A tie goes up, as Math.round sends it, whatever the whole part.
        #expect(RGBA(r: 0.5, g: 1.5, b: 254.5).hex == "#0102FF")
        // The double just under a half is 0 to Math.round. Adding a half to
        // it first makes 1.0, which is not how JS rounds.
        let under = 0.49999999999999994
        #expect(under < 0.5 && under + 0.5 == 1)
        #expect(RGBA(r: under, g: under, b: under).hex == "#000000")
        // A channel outside 0...255 is held to it.
        #expect(RGBA(r: -3, g: 255.4, b: 300).hex == "#00FFFF")
        for label in TrackerLabel.allCases {
            let solid = LabelTokens.colors(for: label).solid.light
            #expect(RGBA(hex: solid.hex) == solid)
        }
    }

    @Test func overIsSourceOver() {
        let ink = RGBA(r: 23, g: 22, b: 29)
        let brick = RGBA(r: 200, g: 67, b: 43)
        // Opaque covers; clear shows what is under it.
        #expect(ink.over(brick) == ink)
        #expect(RGBA.clear.over(brick) == brick)
        #expect(RGBA.clear.over(.clear) == .clear)
        // The wash on a solid: 18% of the ink, 82% of the solid, not rounded.
        let washed = RGBA(r: 23, g: 22, b: 29, a: 0.18).over(brick)
        #expect(abs(washed.a - 1) < 1e-12)
        #expect(abs(washed.r - 168.14) < 1e-9)
        #expect(abs(washed.g - 58.9) < 1e-9)
        #expect(abs(washed.b - 40.48) < 1e-9)
        #expect(RGBA.over(top: RGBA(r: 23, g: 22, b: 29, a: 0.18), bottom: brick) == washed)
        // Two translucent layers: alpha 0.5 + 0.5 × 0.5, and the top weighs twice the bottom.
        let both = RGBA(r: 255, g: 0, b: 0, a: 0.5).over(RGBA(r: 0, g: 0, b: 255, a: 0.5))
        #expect(both.a == 0.75)
        #expect(abs(both.r - 170) < 1e-9)
        #expect(abs(both.b - 85) < 1e-9)
    }

    @Test func mixIsColorMixInSRGB() {
        let tint = RGBA(r: 249, g: 225, b: 219)
        let mark = RGBA(r: 200, g: 67, b: 43)
        #expect(RGBA.mix(tint, mark, fraction: 0) == tint)
        #expect(RGBA.mix(tint, mark, fraction: 1) == mark)
        #expect(tint.mix(mark, fraction: 0.5) == RGBA(r: 224.5, g: 146, b: 131))
        // color-mix(in srgb, tint 92%, mark): 10 §3.4's Tile row, brick, light.
        #expect(tint.mix(mark, fraction: 0.08).onGrid.hex == "#F5D4CD")
        // Mixed with transparent a colour keeps its channels and thins:
        // color-mix(in srgb, white 16%, transparent) is white at 16%.
        let thin = RGBA.mix(RGBA(r: 255, g: 255, b: 255), .clear, fraction: 0.84)
        #expect(abs(thin.a - 0.16) < 1e-12)
        #expect(abs(thin.r - 255) < 1e-9 && abs(thin.g - 255) < 1e-9 && abs(thin.b - 255) < 1e-9)
        // Premultiplied: the more opaque colour weighs more.
        let weighed = RGBA.mix(RGBA(r: 255, g: 0, b: 0, a: 1), RGBA(r: 0, g: 0, b: 255, a: 0.5), fraction: 0.5)
        #expect(weighed.a == 0.75)
        #expect(abs(weighed.r - 170) < 1e-9 && abs(weighed.b - 85) < 1e-9)
        #expect(RGBA.mix(.clear, .clear, fraction: 0.3) == .clear)
        // A share outside 0...1 is held to it.
        #expect(RGBA.mix(tint, mark, fraction: -1) == tint)
        #expect(RGBA.mix(tint, mark, fraction: 2) == mark)
    }

    @Test func onGridRoundsATieHalfUp() {
        // Black at 30% on 45, 85 and 165 is 31.5, 59.5 and 115.5 on paper,
        // and a hair under each in doubles: plain rounding would lose a step.
        let drawn = RGBA(r: 0, g: 0, b: 0, a: 0.3).over(RGBA(r: 45, g: 85, b: 165))
        #expect(drawn.r < 31.5 && drawn.g < 59.5 && drawn.b < 115.5)
        #expect(drawn.hex == "#1F3B73")
        #expect(drawn.onGrid == RGBA(r: 32, g: 60, b: 116, a: drawn.a))
        #expect(drawn.onGrid.hex == "#203C74")
        // A tie that doubles hold exactly, and a value that is only near one.
        #expect(RGBA(r: 238.5, g: 238.4999, b: 238.50001, a: 0.4).onGrid == RGBA(r: 239, g: 238, b: 239, a: 0.4))
        #expect(RGBA(r: 0.4999994, g: 254.5, b: 300, a: 1).onGrid == RGBA(r: 0, g: 255, b: 255))
        #expect(RGBA(r: 23, g: 22, b: 29).onGrid == RGBA(r: 23, g: 22, b: 29))
    }

    // MARK: Luminance and ratio

    @Test func luminanceAndRatioAreWCAGs() {
        let white = RGBA(r: 255, g: 255, b: 255)
        let black = RGBA(r: 0, g: 0, b: 0)
        #expect(Contrast.luminance(white) == 1)
        #expect(Contrast.luminance(black) == 0)
        #expect(abs(Contrast.contrastRatio(white, black) - 21) < 1e-12)
        #expect(Contrast.contrastRatio(black, white) == Contrast.contrastRatio(white, black))
        #expect(Contrast.contrastRatio(white, white) == 1)
        // The linear piece below 0.04045 and the curve above it.
        #expect(abs(Contrast.luminance(RGBA(r: 10, g: 10, b: 10)) - 10.0 / 255 / 12.92) < 1e-15)
        #expect(abs(Contrast.luminance(RGBA(r: 255, g: 0, b: 0)) - 0.2126) < 1e-15)
        #expect(abs(Contrast.luminance(RGBA(r: 0, g: 255, b: 0)) - 0.7152) < 1e-15)
        #expect(abs(Contrast.luminance(RGBA(r: 0, g: 0, b: 255)) - 0.0722) < 1e-15)
        #expect(Contrast.text == 4.5)
        #expect(Contrast.nonText == 3)
    }

    /// 10 §3.7's known values, light and dark.
    @Test(arguments: [
        (NeutralToken.ink, NeutralToken.page, "17.97", "16.58"),
        (.dim, .fill2, "5.70", "6.06"),
        (.faint, .surface, "5.07", "5.87"),
        (.lineField, .surface, "3.39", "3.77"),
        (.checkinTrack, .checkinPage, "3.37", "3.50"),
    ])
    func knownRatios(fg: NeutralToken, bg: NeutralToken, light: String, dark: String) {
        #expect(Self.twoPlaces(Contrast.contrastRatio(fg.color.light, bg.color.light)) == light)
        #expect(Self.twoPlaces(Contrast.contrastRatio(fg.color.dark, bg.color.dark)) == dark)
    }

    // MARK: The generated tokens equal tokens.css

    @Test func neutralTokensEqualTheFixture() throws {
        let fixture = try Self.tokens()
        #expect(fixture.source == "src/ui/tokens.css")
        #expect(fixture.themes == TokenTheme.allCases.map(\.rawValue))
        // 10 §3.2 lists 61, in the order tokens.css declares them.
        #expect(NeutralToken.allCases.count == 61)
        #expect(fixture.neutral.map(\.token) == NeutralToken.allCases.map(\.rawValue))
        for (entry, token) in zip(fixture.neutral, NeutralToken.allCases) {
            #expect(entry.swift == "\(token)", "\(entry.token)")
            #expect(token.color.light == entry.light.rgba, "\(entry.token) light")
            #expect(token.color.dark == entry.dark.rgba, "\(entry.token) dark")
            #expect(token.color[.light] == token.color.light && token.color[.dark] == token.color.dark)
        }
    }

    /// The statics a view's palette is built from are the values the enum
    /// walks: one spot check for each group and every alias of 10 §3.2.
    @Test func staticsAreTheNamedTokens() {
        #expect(NeutralTokens.page == NeutralToken.page.color)
        #expect(NeutralTokens.lineField == NeutralToken.lineField.color)
        #expect(NeutralTokens.ink == ThemedColor(light: RGBA(r: 23, g: 22, b: 29), dark: RGBA(r: 242, g: 241, b: 246)))
        #expect(NeutralTokens.white == ThemedColor(RGBA(r: 255, g: 255, b: 255)))
        #expect(NeutralTokens.onSolidWash == ThemedColor(RGBA(r: 23, g: 22, b: 29, a: 0.18)))
        #expect(NeutralTokens.scrim == ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.45), dark: RGBA(r: 0, g: 0, b: 0, a: 0.6)))
        #expect(NeutralTokens.solidRing == ThemedColor(light: .clear, dark: RGBA(r: 255, g: 255, b: 255, a: 0.18)))
        #expect(NeutralTokens.checkinSidebarGo == ThemedColor(light: .clear, dark: RGBA(r: 255, g: 255, b: 255)))
        // Aliases: the same token under its other name.
        #expect(NeutralTokens.paper == NeutralTokens.page)
        #expect(NeutralTokens.placeholder == NeutralTokens.faint)
        #expect(NeutralTokens.kbdBg == NeutralTokens.fill)
        #expect(NeutralTokens.kbdEdge == NeutralTokens.lineStrong)
        #expect(NeutralTokens.kbdInk == NeutralTokens.ink3)
        #expect(NeutralTokens.focus == NeutralTokens.ink)
        #expect(NeutralTokens.night == NeutralTokens.checkin)
        #expect(NeutralTokens.nightRaised == NeutralTokens.checkinRaised)
        #expect(NeutralTokens.nightChip == NeutralTokens.checkinChip)
        #expect(NeutralTokens.nightStrip == NeutralTokens.checkinStrip)
        #expect(NeutralTokens.nightKey == NeutralTokens.checkinKey)
        #expect(NeutralTokens.nightTrack == NeutralTokens.checkinTrack)
        #expect(NeutralTokens.nightDim == NeutralTokens.checkinDim)
        #expect(NeutralTokens.nightFaint == NeutralTokens.checkinFaint)
        // One name in each theme: sunken in light, lifted in dark.
        #expect(NeutralTokens.chipFill == ThemedColor(light: NeutralTokens.sunken.light, dark: NeutralTokens.fill.dark))
        #expect(NeutralTokens.checkinSidebar == ThemedColor(light: NeutralTokens.checkin.light, dark: NeutralTokens.checkinChip.dark))
    }

    /// 10 §3.5's four shadow colours.
    @Test func shadowColoursEqualTheFixture() throws {
        let fixture = try Self.tokens()
        let shadows = [
            "--shadow-raised": NeutralTokens.raisedShadow, "--shadow-card": NeutralTokens.cardShadow,
            "--shadow-sheet": NeutralTokens.sheetShadow, "--shadow-dialog": NeutralTokens.dialogShadow,
        ]
        #expect(Set(fixture.shadows.map(\.token)) == Set(shadows.keys))
        for entry in fixture.shadows {
            #expect(shadows[entry.token] == ThemedColor(light: entry.light.rgba, dark: entry.dark.rgba), "\(entry.token)")
        }
        #expect(NeutralTokens.raisedShadow == ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.14), dark: RGBA(r: 0, g: 0, b: 0, a: 0.5)))
        #expect(NeutralTokens.sheetShadow == ThemedColor(light: RGBA(r: 0, g: 0, b: 0, a: 0.2), dark: RGBA(r: 0, g: 0, b: 0, a: 0.5)))
        #expect(NeutralTokens.dialogShadow == ThemedColor(light: RGBA(r: 23, g: 22, b: 29, a: 0.24), dark: RGBA(r: 0, g: 0, b: 0, a: 0.6)))
        #expect(NeutralTokens.cardShadow == ThemedColor(RGBA(r: 0, g: 0, b: 0, a: 0.35)))
    }

    @Test func labelTokensEqualTheFixture() throws {
        let fixture = try Self.tokens()
        #expect(fixture.labels == TrackerLabel.allCases.map(\.rawValue))
        #expect(fixture.roles == LabelRole.allCases.map(\.rawValue))
        // Seven labels × fifteen roles, each in two themes (10 §3.3).
        #expect(TrackerLabel.allCases.count == 7)
        #expect(LabelRole.allCases.count == 15)
        #expect(fixture.labelRoles.count == 105)
        var seen = Set<String>()
        for entry in fixture.labelRoles {
            let label = try #require(TrackerLabel(rawValue: entry.label))
            let role = try #require(LabelRole(rawValue: entry.role))
            let color = LabelTokens.colors(for: label)[role]
            #expect(entry.swift == "\(role)")
            #expect(color.light == entry.light.rgba, "--l-\(entry.role) for \(entry.label), light")
            #expect(color.dark == entry.dark.rgba, "--l-\(entry.role) for \(entry.label), dark")
            seen.insert("\(entry.label) \(entry.role)")
        }
        #expect(seen.count == 105)
        #expect(LabelTokens.ringWidth(.light) == fixture.solidRingWidth.light)
        #expect(LabelTokens.ringWidth(.dark) == fixture.solidRingWidth.dark)
        #expect(LabelTokens.ringWidth(.light) == 1.5)
        #expect(LabelTokens.ringWidth(.dark) == 1)
    }

    /// Completeness (10 §3.7): every role is a colour for every label in both
    /// themes, and the palette keeps the shape §3.3 describes.
    @Test func everyRoleResolvesForEveryLabel() {
        var values = 0
        for label in TrackerLabel.allCases {
            let colors = LabelTokens.colors(for: label)
            for role in LabelRole.allCases {
                for theme in TokenTheme.allCases {
                    let c = colors[role][theme]
                    values += 1
                    for channel in [c.r, c.g, c.b] {
                        #expect(channel >= 0 && channel <= 255 && channel == channel.rounded(), "\(label) \(role) \(theme)")
                    }
                    #expect(c.a >= 0 && c.a <= 1, "\(label) \(role) \(theme)")
                    // What text and marks are measured on is opaque.
                    if ![.onSolidLine, .glass, .ring].contains(role) { #expect(c.isOpaque, "\(label) \(role) \(theme)") }
                }
                // Solids, on-solid roles, dots and brights are the same in both themes.
                if [.solid, .onSolid, .onSolidDim, .onSolidLine, .onWhite, .glass, .dot, .bright].contains(role) {
                    #expect(colors[role].light == colors[role].dark, "\(label) \(role)")
                }
            }
            // The ring: mustard's outline in light and nothing else; white at 18% for every label in dark.
            #expect(colors.ring.light == (label == .mustard ? RGBA(r: 138, g: 111, b: 26) : .clear))
            #expect(colors.ring.dark == RGBA(r: 255, g: 255, b: 255, a: 0.18))
            #expect(colors.ring.dark == NeutralTokens.solidRing.dark)
        }
        #expect(values == 210)
        // The subscript reads the same fields.
        #expect(LabelTokens.brick[.solid] == LabelTokens.brick.solid)
        #expect(LabelTokens.colors(for: .grey) == LabelTokens.grey)
        #expect(LabelTokens.mustard.onSolid == ThemedColor(RGBA(r: 23, g: 22, b: 29)))
    }

    /// 10 §3.7, "spec deviations already baked into these values (keep them)".
    @Test func theSpecsDeviationsAreKept() throws {
        // The progress track is #6B6A75 in both themes (DD2's #4A4954 is 2:1).
        #expect(NeutralTokens.checkinTrack == ThemedColor(try #require(RGBA(hex: "#6B6A75"))))
        // Unselected answers use the dark wash, except on plum and mustard (white glass).
        for label in TrackerLabel.allCases {
            let glass = LabelTokens.colors(for: label).glass
            switch label {
            case .plum: #expect(glass == ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.14)))
            case .mustard: #expect(glass == ThemedColor(RGBA(r: 255, g: 255, b: 255, a: 0.3)))
            default: #expect(glass == NeutralTokens.onSolidWash, "\(label)")
            }
        }
        // Hint text on the brick and kraft solids is near-white.
        #expect(LabelTokens.brick.onSolidDim == ThemedColor(try #require(RGBA(hex: "#FFF6F4"))))
        #expect(LabelTokens.kraft.onSolidDim == ThemedColor(try #require(RGBA(hex: "#FFFAF5"))))
        // Mustard marks on the mustard tint use #A87508 in light.
        #expect(LabelTokens.mustard.mark.light == RGBA(hex: "#A87508"))
    }

    /// 10 §3.7: the page colour is what the launch screen paints
    /// (`LaunchBackground`, 00 §1.3 edit 4), so the first frame does not jump.
    @Test func pageIsTheLaunchScreenColour() throws {
        #expect(NeutralTokens.page == ThemedColor(light: RGBA(r: 255, g: 255, b: 255), dark: RGBA(r: 19, g: 18, b: 24)))
        // The asset itself, where the checkout is in reach (not on a device).
        // …/ios/Packages/TrackerKit/Tests/TrackerKitTests/Design/ContrastTests.swift
        var ios = URL(fileURLWithPath: #filePath)
        for _ in 0..<6 { ios.deleteLastPathComponent() }
        let asset = ios.appendingPathComponent("Tracker/Resources/Assets.xcassets/LaunchBackground.colorset/Contents.json")
        guard FileManager.default.fileExists(atPath: asset.path) else { return }
        let root = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: asset)) as? [String: Any])
        let colors = try #require(root["colors"] as? [[String: Any]])
        var found: [TokenTheme: RGBA] = [:]
        for entry in colors {
            let appearances = entry["appearances"] as? [[String: String]] ?? []
            let theme: TokenTheme = appearances.contains { $0["value"] == "dark" } ? .dark : .light
            let color = try #require(entry["color"] as? [String: Any])
            #expect(color["color-space"] as? String == "srgb")
            let parts = try #require(color["components"] as? [String: String])
            func byte(_ key: String) throws -> Double {
                let text = try #require(parts[key])
                #expect(text.hasPrefix("0x"))
                return Double(try #require(Int(text.dropFirst(2), radix: 16)))
            }
            found[theme] = RGBA(r: try byte("red"), g: try byte("green"), b: try byte("blue"), a: try #require(Double(parts["alpha"] ?? "")))
        }
        #expect(found[.light] == NeutralTokens.page.light)
        #expect(found[.dark] == NeutralTokens.page.dark)
    }

    // MARK: Composites (10 §3.4)

    /// Every cell the tool computed in exact arithmetic from the CSS stacks.
    @Test func compositesEqualTheFixture() throws {
        let fixture = try Self.tokens()
        #expect(fixture.composites.map(\.kind) == CompositeKind.allCases.map(\.rawValue))
        var cells = 0
        for entry in fixture.composites {
            let kind = try #require(CompositeKind(rawValue: entry.kind))
            for (theme, row) in [(TokenTheme.light, entry.light), (.dark, entry.dark)] {
                #expect(Set(row.keys) == Set(TrackerLabel.allCases.map(\.rawValue)))
                for label in TrackerLabel.allCases {
                    let got = LabelTokens.composite(kind, label: label, theme: theme)
                    #expect(got.hex == row[label.rawValue], "\(kind) for \(label), \(theme)")
                    #expect(got.isOpaque && got == got.onGrid)
                    cells += 1
                }
            }
        }
        #expect(cells == 168)
    }

    /// The table as 10 §3.4 prints it, cell for cell. The spec lets a test
    /// allow one step a channel for its ties; `onGrid` lands every one.
    @Test func compositesEqualTheSpecsTable() {
        let light: [(CompositeKind, [String])] = [
            (.washOnSolid, ["#A83B28", "#2255AA", "#CB9835", "#1E6847", "#4F3EB5", "#755F42", "#5C5B65"]),
            (.wash2OnSolid, ["#A13928", "#2252A3", "#C29234", "#1D6445", "#4C3CAD", "#715B40", "#595862"]),
            (.glassOnSolid, ["#A83B28", "#2255AA", "#F6CB75", "#1E6847", "#7261DC", "#755F42", "#5C5B65"]),
            (.onSolidLineOnSolid, ["#EFC7BF", "#BED0EF", "#6F5629", "#BCD7CB", "#CEC8F3", "#DCD4C9", "#D3D2D6"]),
            (.onSolid16OnSolid, ["#D1614D", "#487CD2", "#CF9C35", "#438F6C", "#7564DD", "#9D8667", "#83828B"]),
            (.onSolid25OnSolid, ["#D67260", "#5C8AD7", "#BB8D33", "#579B7C", "#8475E0", "#A79377", "#908F98"]),
            (.onSolid12OverWashOnSolid, ["#B35242", "#3D6AB4", "#B58932", "#397A5D", "#6455BE", "#867259", "#6F6F78"]),
            (.missLine, ["#D36652", "#4E81D4", "#BA9034", "#499471", "#7A6ADE", "#A0896A", "#888791"]),
            (.tint85Mark, ["#F2C9C1", "#C4D6F3", "#EFDDB1", "#C1DDCF", "#D4CDF5", "#E0D5C5", "#DADADF"]),
            (.tint92Mark, ["#F5D4CD", "#D1DFF6", "#F5E5BF", "#CEE6D9", "#DED8F8", "#E7DDCF", "#E4E3E8"]),
            (.tint90Ink, ["#F1D0C8", "#CDDAF0", "#EFE0BB", "#CAE1D4", "#D8D3F3", "#E2D8CA", "#DEDEE2"]),
            (.surface65OnTint, ["#FDF5F2", "#F4F8FD", "#FEF9EE", "#F3F9F6", "#F7F6FE", "#F9F7F2", "#F9F9FA"]),
        ]
        let dark: [(CompositeKind, [String])] = [
            (.missLine, ["#BC4C37", "#4D78C3", "#CA9832", "#368D62", "#786CC8", "#977F5F", "#767580"]),
            (.tint85Mark, ["#542B24", "#253759", "#56431C", "#1D4435", "#383265", "#483C2D", "#393842"]),
            (.tint92Mark, ["#482722", "#21304D", "#493A1A", "#1A3C30", "#312B5A", "#3F3527", "#32313B"]),
            (.tint90Ink, ["#4E302C", "#293752", "#4C3E1F", "#234337", "#38325F", "#453B2E", "#393843"]),
            (.surface65OnTint, ["#271E21", "#1C202D", "#27221E", "#1A2325", "#211E31", "#252122", "#212028"]),
        ]
        // brick, slate, mustard, moss, plum, kraft, grey: the table's columns.
        let labels = TrackerLabel.allCases
        #expect(light.map(\.0) == CompositeKind.allCases)
        for (kind, row) in light {
            for (label, hex) in zip(labels, row) {
                #expect(LabelTokens.composite(kind, label: label, theme: .light).hex == hex, "\(kind) for \(label), light")
            }
        }
        for (kind, row) in dark {
            for (label, hex) in zip(labels, row) {
                #expect(LabelTokens.composite(kind, label: label, theme: .dark).hex == hex, "\(kind) for \(label), dark")
            }
        }
        // "The first seven rows are identical to light because solids do not change."
        for kind in CompositeKind.allCases.prefix(7) {
            for label in labels {
                #expect(LabelTokens.composite(kind, label: label, theme: .dark) == LabelTokens.composite(kind, label: label, theme: .light))
            }
        }
        #expect(Array(CompositeKind.allCases.dropFirst(7)) == dark.map(\.0))
    }

    // MARK: The pairs (10 §3.7)

    /// 260 checks a theme, 520 in all: the number `check-tokens.mjs` prints,
    /// so a dropped pair fails. The breakdown is the spec's.
    @Test func thereAre520Checks() {
        let all = ContrastPairs.checks()
        #expect(all.count == 520)
        for theme in TokenTheme.allCases {
            let checks = ContrastPairs.checks(theme: theme)
            #expect(checks.count == 260)
            let text = checks.filter { $0.pair.minimum == Contrast.text }
            let ui = checks.filter { $0.pair.minimum == Contrast.nonText }
            #expect(text.count + ui.count == 260)
            let checkin = text.filter { $0.label == nil && $0.pair.name.hasPrefix("--checkin") }
            #expect(text.filter { $0.label == nil }.count - checkin.count == 51)   // neutral text pairs
            #expect(text.filter { $0.label != nil }.count == 77)                   // 11 a label
            #expect(checkin.count == 27)                                            // the check-in surface
            #expect(ui.filter { $0.label == nil }.count == 21)                     // neutral 3:1 pairs
            #expect(ui.filter { $0.label != nil }.count == 84)                     // 12 a label
            for label in TrackerLabel.allCases {
                #expect(text.filter { $0.label == label }.count == 11)
                #expect(ui.filter { $0.label == label }.count == 12)
            }
        }
        // A pair is a label pair exactly when it names a role.
        for pair in ContrastPairs.all {
            let namesARole = (pair.foreground + pair.background).contains { if case .role = $0 { true } else { false } }
            #expect(pair.eachLabel == (namesARole || pair.isSwatch), "\(pair.name)")
            #expect(pair.minimum == Contrast.text || pair.minimum == Contrast.nonText)
        }
        #expect(ContrastPairs.all.count == 122)
    }

    /// The check itself: AA for every pair, in both themes, for every label.
    @Test func everyPairReachesItsMinimum() {
        for check in ContrastPairs.checks() {
            #expect(
                check.passes,
                "\(check.place): \(check.pair.name) is \(Self.twoPlaces(check.ratio)):1, under \(check.pair.minimum)")
        }
    }

    /// `check-tokens.mjs#colorOf` throws on a stack whose bottom layer is
    /// translucent; here every stack is held to it.
    @Test func everyStackStandsOnAnOpaqueLayer() throws {
        for pair in ContrastPairs.all + ContrastPairs.decorative {
            for theme in TokenTheme.allCases {
                for label in pair.eachLabel ? TrackerLabel.allCases.map(Optional.some) : [nil] {
                    let bottom = try #require(pair.background.last)
                    #expect(bottom.resolved(theme: theme, label: label).isOpaque, "\(pair.name), \(theme)")
                    #expect(pair.backgroundColor(theme: theme, label: label).isOpaque)
                    if pair.foreground.count > 1, let under = pair.foreground.last {
                        #expect(under.resolved(theme: theme, label: label).isOpaque, "\(pair.name), \(theme)")
                    }
                    #expect(pair.foregroundColor(theme: theme, label: label).isOpaque)
                }
            }
        }
    }

    /// The same pairs as the web's check, in its order, each with the ratio
    /// and the two colours it printed (`--verbose`).
    @Test func checksEqualTheWebsOwnRun() throws {
        let web = try Self.webChecks()
        let checks = ContrastPairs.checks()
        #expect(web.count == 520)
        #expect(web.checks.count == checks.count)
        for (line, check) in zip(web.checks, checks) {
            let place = "\(line.theme) \(line.label ?? "")"
            #expect(check.theme.rawValue == line.theme, "\(line.pair)")
            #expect(check.label?.rawValue == line.label, "\(place): \(line.pair)")
            #expect(check.pair.name == line.pair, "\(place)")
            #expect(check.pair.minimum == line.min, "\(place): \(line.pair)")
            #expect(Self.twoPlaces(check.ratio) == line.ratio, "\(place): \(line.pair)")
            let bg = check.pair.backgroundColor(theme: check.theme, label: check.label)
            let fg = check.pair.foregroundColor(theme: check.theme, label: check.label)
            #expect(bg.hex == line.bg, "\(place): \(line.pair)")
            if check.pair.isSwatch {
                let ring = ContrastColor.role(.ring).resolved(theme: check.theme, label: check.label).over(fg)
                #expect("\(fg.hex) ring \(ring.hex)" == line.fg, "\(place): \(line.pair)")
            } else {
                #expect(fg.hex == line.fg, "\(place): \(line.pair)")
            }
        }
        // The pairs it prints and never asserts.
        #expect(web.decorative.count == 14)
        let decorative = TokenTheme.allCases.flatMap { theme in ContrastPairs.decorative.map { (theme, $0) } }
        #expect(web.decorative.count == decorative.count)
        for (line, (theme, pair)) in zip(web.decorative, decorative) {
            #expect(line.theme == theme.rawValue)
            #expect(line.pair == pair.name)
            #expect(Self.twoPlaces(pair.ratio(theme: theme, label: nil)) == line.ratio, "\(line.theme): \(line.pair)")
        }
    }

    @Test func aPairNamesItselfAsTheWebDoes() throws {
        let all = ContrastPairs.all
        #expect(all.first?.name == "--ink on --page")
        #expect(all.contains { $0.name == "--l-on-solid on --on-solid-wash over --l-solid" && $0.note == "chip or pick on a card" })
        #expect(all.contains { $0.name == "--checkin-sidebar-go-ink on --checkin-sidebar-go over --checkin-sidebar" })
        #expect(all.last?.name == "swatch on --canvas")
        #expect(ContrastColor.role(.onSolidDim).cssName == "--l-on-solid-dim")
        #expect(ContrastColor.neutral(.fill2).cssName == "--fill-2")
        // A role with no label is grey's, as an element with no data-label reads it.
        #expect(ContrastColor.role(.solid).resolved(theme: .light, label: nil) == LabelTokens.grey.solid.light)
        // A lone translucent foreground is drawn on its background first:
        // mustard's glass (white at 30%) on the solid.
        let glass = ContrastPair(foreground: [.role(.glass)], background: [.role(.solid)], minimum: Contrast.nonText, eachLabel: true)
        #expect(glass.foregroundColor(theme: .light, label: .mustard).onGrid.hex == "#F6CB75")
        // The swatch takes the better of the solid and its ring: mustard on a
        // white page is 1.83:1 by itself and passes on its outline.
        let swatch = try #require(all.first { $0.isSwatch })
        #expect(swatch.name == "swatch on --page")
        #expect(Self.twoPlaces(Contrast.contrastRatio(LabelTokens.mustard.solid.light, NeutralTokens.page.light)) == "1.83")
        #expect(Self.twoPlaces(swatch.ratio(theme: .light, label: .mustard)) == "4.81")
    }

    // MARK: Helpers

    /// A ratio as `check-tokens.mjs` prints it: `toFixed(2)`.
    private static func twoPlaces(_ ratio: Double) -> String {
        String(format: "%.2f", ratio)
    }

    private static func fixture<T: Decodable>(_ name: String, as type: T.Type) throws -> T {
        let url = try #require(
            Bundle.module.url(forResource: name, withExtension: "json", subdirectory: "Fixtures"),
            "Fixtures/\(name).json is not in the test bundle")
        return try JSONDecoder().decode(type, from: Data(contentsOf: url))
    }

    private static func tokens() throws -> TokenFixture { try fixture("design-tokens", as: TokenFixture.self) }
    private static func webChecks() throws -> WebChecks { try fixture("contrast-checks", as: WebChecks.self) }
}

// Fixtures/design-tokens.json (ios/Tools/export-tokens.mjs#fixtureValue).
private struct TokenFixture: Decodable {
    struct Components: Decodable {
        var r: Double
        var g: Double
        var b: Double
        var a: Double
        var rgba: RGBA { RGBA(r: r, g: g, b: b, a: a) }
    }
    struct Token: Decodable {
        var token: String
        var swift: String
        var light: Components
        var dark: Components
    }
    struct LabelRoleEntry: Decodable {
        var label: String
        var role: String
        var swift: String
        var light: Components
        var dark: Components
    }
    struct RingWidth: Decodable {
        var light: Double
        var dark: Double
    }
    struct Composite: Decodable {
        var kind: String
        var layers: [String]
        var light: [String: String]
        var dark: [String: String]
    }
    var source: String
    var themes: [String]
    var neutral: [Token]
    var shadows: [Token]
    var labels: [String]
    var roles: [String]
    var labelRoles: [LabelRoleEntry]
    var solidRingWidth: RingWidth
    var composites: [Composite]
}

// Fixtures/contrast-checks.json (ios/Tools/trackerkit-data/contrast.mjs).
private struct WebChecks: Decodable {
    struct Line: Decodable {
        var theme: String
        var label: String?
        var pair: String
        var min: Double
        var ratio: String
        var fg: String
        var bg: String
    }
    struct Decorative: Decodable {
        var theme: String
        var pair: String
        var ratio: String
    }
    var count: Int
    var checks: [Line]
    var decorative: [Decorative]
}
