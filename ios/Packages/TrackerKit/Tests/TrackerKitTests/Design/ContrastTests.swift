// Contrast and the raw tokens (docs/ios/port/10-design-system.md §3.2–3.4,
// §3.7, §13; `scripts/design/check-tokens.mjs`, `src/ui/tokens.css`). The
// spec rows (§3.2, §3.3, §3.4 and §3.7's known values) are the spec's own
// tables; `TokenOracle` is what `ios/Tools/export-tokens.mjs` wrote from
// check-tokens.mjs's own code at web ddecb23; the rows marked Node were
// computed with check-tokens' maths by Node 22.

import Foundation
import Testing
@testable import TrackerKit

@Suite struct ContrastTests {
    /// A spec cell: `#RRGGBB`, `#RRGGBB @ 18%` or `clear`.
    static func specColor(_ text: String) -> RGBA? {
        if text == "clear" { return .clear }
        let parts = text.components(separatedBy: " @ ")
        guard let base = RGBA(hex: parts[0]) else { return nil }
        guard parts.count == 2 else { return base }
        guard let percent = Double(parts[1].dropLast()) else { return nil }
        return RGBA(r: base.r, g: base.g, b: base.b, a: percent / 100)
    }

    /// `jsToFixed(ratio, 2)`, as check-tokens prints a ratio.
    static func printed(_ ratio: Double) -> String { jsToFixed(ratio, 2) }

    static func label(_ id: String?) -> TrackerLabel? { id.flatMap(TrackerLabel.init(rawValue:)) }

    // MARK: RGBA and ThemedColor

    @Test func rgbaFromHex() throws {
        #expect(RGBA(0x17161D) == RGBA(r: 23, g: 22, b: 29))
        #expect(RGBA(0x17161D, a: 0.18).a == 0.18)
        // check-tokens' parseColor (Node).
        #expect(RGBA(hex: "#abc") == RGBA(r: 170, g: 187, b: 204))
        #expect(RGBA(hex: "#17161D2E") == RGBA(r: 23, g: 22, b: 29, a: 0.1803921568627451))
        #expect(RGBA(hex: " #FFF ") == RGBA(r: 255, g: 255, b: 255))
        #expect(RGBA(hex: "#abcd") == RGBA(r: 170, g: 187, b: 204, a: 0.8666666666666667))
        #expect(RGBA(hex: "#C8432B") == RGBA(0xC8432B))
        for bad in ["17161D", "#12", "#12345", "#1234567", "#12345678a", "#ggg", "", "#"] {
            #expect(RGBA(hex: bad) == nil, "\(bad)")
        }
    }

    @Test func rgbaPrinted() {
        // check-tokens' hex() (Node).
        let rows: [(Double, String)] = [
            (0.18, "#17161D@0.18"), (0.7, "#17161D@0.7"), (0, "#17161D@0"), (0.125, "#17161D@0.13"),
            (0.005, "#17161D@0.01"), (0.999, "#17161D@1"), (0.995, "#17161D@0.99"), (0.3333, "#17161D@0.33"), (1, "#17161D"),
        ]
        for (a, want) in rows { #expect(RGBA(0x17161D, a: a).hexString == want, "\(a)") }
        #expect(RGBA(r: 254.5, g: 0.49999999999999994, b: 15.5).hexString == "#FF0010")
        #expect(RGBA.clear.hexString == "#000000@0")
        #expect(RGBA(r: 254.5, g: 0.5, b: 15.49).rounded() == RGBA(r: 255, g: 1, b: 15))
    }

    @Test func compositing() {
        // check-tokens' over() (Node).
        #expect(RGBA.over(top: .clear, bottom: .clear) == .clear)
        #expect(RGBA(0xFFFFFF, a: 0.5).over(RGBA(0x000000, a: 0.5)) == RGBA(r: 170, g: 170, b: 170, a: 0.75))
        #expect(RGBA(0xC8432B).over(RGBA(0xFFFFFF)) == RGBA(0xC8432B))
        #expect(RGBA.clear.over(RGBA(0xC8432B)) == RGBA(0xC8432B))
        // color-mix(in srgb, x p, transparent) is x at p alpha; two opaque colours mix linearly.
        let washed = RGBA.mix(RGBA(0xFFFFFF), .clear, fraction: 0.16)
        #expect(washed.a == 0.16)
        #expect(washed.rounded() == RGBA(r: 255, g: 255, b: 255, a: 0.16))
        #expect(RGBA.mix(RGBA(0xFFFFFF), RGBA(0x000000), fraction: 0.5) == RGBA(r: 127.5, g: 127.5, b: 127.5))
        #expect(RGBA.mix(.clear, .clear, fraction: 0.3) == .clear)
    }

    @Test func themedColor() {
        let t = ThemedColor(light: RGBA(0xFFFFFF), dark: RGBA(0x131218))
        #expect(t[.light] == RGBA(0xFFFFFF) && t[.dark] == RGBA(0x131218))
        #expect(ThemedColor(RGBA(0x6B6A75)) == ThemedColor(light: RGBA(0x6B6A75), dark: RGBA(0x6B6A75)))
        #expect(ThemedColor.Theme.allCases.map(\.rawValue) == ["light", "dark"])
    }

    @Test func luminanceAndRatio() {
        // check-tokens' luminance() and ratio() (Node).
        #expect(Contrast.luminance(RGBA(0xFFFFFF)) == 1)
        #expect(Contrast.luminance(RGBA(0x000000)) == 0)
        #expect(Contrast.ratio(RGBA(0xFFFFFF), RGBA(0x000000)) == 21)
        #expect(Contrast.ratio(RGBA(0x000000), RGBA(0xFFFFFF)) == 21)
        #expect(Contrast.luminance(RGBA(r: 10, g: 10, b: 10)) == 0.003035269835488375)
        #expect(abs(Contrast.luminance(RGBA(r: 11, g: 11, b: 11)) - 0.0033465357638991604) < 1e-15)
        #expect(abs(Contrast.luminance(RGBA(r: 128, g: 64, b: 200)) - 0.12426116675235148) < 1e-15)
    }

    // MARK: The tokens (10 §3.2, §3.3)

    @Test func neutralTokensAreTheSpecTable() throws {
        let rows: [(String, ThemedColor, String, String)] = [
            ("--page", NeutralTokens.page, "#FFFFFF", "#131218"),
            ("--paper", NeutralTokens.paper, "#FFFFFF", "#131218"),
            ("--canvas", NeutralTokens.canvas, "#F7F6FA", "#0E0D12"),
            ("--surface", NeutralTokens.surface, "#FFFFFF", "#1C1B22"),
            ("--sunken", NeutralTokens.sunken, "#F4F3F8", "#18171E"),
            ("--sunken-edge", NeutralTokens.sunkenEdge, "clear", "#3A3944"),
            ("--fill", NeutralTokens.fill, "#F1F0F5", "#26252E"),
            ("--fill-2", NeutralTokens.fill2, "#ECEBF1", "#2A2933"),
            ("--fill-3", NeutralTokens.fill3, "#E6E5EC", "#2E2D36"),
            ("--fill-on", NeutralTokens.fillOn, "#E9E8EF", "#34333D"),
            ("--chip-fill", NeutralTokens.chipFill, "#F4F3F8", "#26252E"),
            ("--raised", NeutralTokens.raised, "#FFFFFF", "#383741"),
            ("--avatar", NeutralTokens.avatar, "#EDECF2", "#2E2D36"),
            ("--white", NeutralTokens.white, "#FFFFFF", "#FFFFFF"),
            ("--rule", NeutralTokens.rule, "#EDECF2", "#2A2933"),
            ("--line", NeutralTokens.line, "#E2E0E8", "#3A3944"),
            ("--line-strong", NeutralTokens.lineStrong, "#DAD8E2", "#45444F"),
            ("--line-field", NeutralTokens.lineField, "#8C8A96", "#77757F"),
            ("--line-dash", NeutralTokens.lineDash, "#B9B7C3", "#5A5964"),
            ("--grabber", NeutralTokens.grabber, "#CFCDD8", "#4A4954"),
            ("--ink", NeutralTokens.ink, "#17161D", "#F2F1F6"),
            ("--on-ink", NeutralTokens.onInk, "#FFFFFF", "#17161D"),
            ("--ink-2", NeutralTokens.ink2, "#3E3C47", "#D9D7E0"),
            ("--ink-3", NeutralTokens.ink3, "#4A4954", "#C4C2CF"),
            ("--dim", NeutralTokens.dim, "#5C5A66", "#A9A7B3"),
            ("--faint", NeutralTokens.faint, "#6F6D79", "#9896A2"),
            ("--placeholder", NeutralTokens.placeholder, "#6F6D79", "#9896A2"),
            ("--icon-dim", NeutralTokens.iconDim, "#8C8A96", "#77757F"),
            ("--kbd-bg", NeutralTokens.kbdBg, "#F1F0F5", "#26252E"),
            ("--kbd-edge", NeutralTokens.kbdEdge, "#DAD8E2", "#45444F"),
            ("--kbd-ink", NeutralTokens.kbdInk, "#4A4954", "#C4C2CF"),
            ("--checkin", NeutralTokens.checkin, "#17161D", "#26252E"),
            ("--checkin-page", NeutralTokens.checkinPage, "#17161D", "#131218"),
            ("--checkin-raised", NeutralTokens.checkinRaised, "#22212A", "#1C1B22"),
            ("--checkin-chip", NeutralTokens.checkinChip, "#2A2933", "#33323C"),
            ("--checkin-strip", NeutralTokens.checkinStrip, "#26252E", "#2A2933"),
            ("--checkin-key", NeutralTokens.checkinKey, "#2E2D36", "#3A3944"),
            ("--checkin-track", NeutralTokens.checkinTrack, "#6B6A75", "#6B6A75"),
            ("--checkin-ink", NeutralTokens.checkinInk, "#FFFFFF", "#FFFFFF"),
            ("--checkin-ink-2", NeutralTokens.checkinInk2, "#D6D4DE", "#D6D4DE"),
            ("--checkin-dim", NeutralTokens.checkinDim, "#C4C2CF", "#C4C2CF"),
            ("--checkin-faint", NeutralTokens.checkinFaint, "#B4B2BE", "#B4B2BE"),
            ("--checkin-kbd-ink", NeutralTokens.checkinKbdInk, "#E2E0EA", "#E2E0EA"),
            ("--checkin-on", NeutralTokens.checkinOn, "#FFFFFF", "#FFFFFF"),
            ("--checkin-on-ink", NeutralTokens.checkinOnInk, "#17161D", "#17161D"),
            ("--checkin-focus", NeutralTokens.checkinFocus, "#FFFFFF", "#FFFFFF"),
            ("--checkin-sidebar", NeutralTokens.checkinSidebar, "#17161D", "#33323C"),
            ("--checkin-sidebar-go", NeutralTokens.checkinSidebarGo, "clear", "#FFFFFF"),
            ("--checkin-sidebar-go-ink", NeutralTokens.checkinSidebarGoInk, "#FFFFFF", "#17161D"),
            ("--night", NeutralTokens.night, "#17161D", "#26252E"),
            ("--night-raised", NeutralTokens.nightRaised, "#22212A", "#1C1B22"),
            ("--night-chip", NeutralTokens.nightChip, "#2A2933", "#33323C"),
            ("--night-strip", NeutralTokens.nightStrip, "#26252E", "#2A2933"),
            ("--night-key", NeutralTokens.nightKey, "#2E2D36", "#3A3944"),
            ("--night-track", NeutralTokens.nightTrack, "#6B6A75", "#6B6A75"),
            ("--night-dim", NeutralTokens.nightDim, "#C4C2CF", "#C4C2CF"),
            ("--night-faint", NeutralTokens.nightFaint, "#B4B2BE", "#B4B2BE"),
            ("--brand-sheet", NeutralTokens.brandSheet, "#FFFFFF", "#FFFFFF"),
            ("--brand-paper", NeutralTokens.brandPaper, "#D5D3DC", "#D5D3DC"),
            ("--brand-paper-far", NeutralTokens.brandPaperFar, "#A9A7B3", "#A9A7B3"),
            ("--brand-cell", NeutralTokens.brandCell, "#E8E8E8", "#E8E8E8"),
            ("--brand-brick", NeutralTokens.brandBrick, "#C8432B", "#C8432B"),
            ("--brand-mustard", NeutralTokens.brandMustard, "#F2B53A", "#F2B53A"),
            ("--brand-moss", NeutralTokens.brandMoss, "#1F7A50", "#1F7A50"),
            ("--brand-slate", NeutralTokens.brandSlate, "#2563C9", "#2563C9"),
            ("--brand-plum", NeutralTokens.brandPlum, "#5B47D6", "#5B47D6"),
            ("--brand-shadow", NeutralTokens.brandShadow, "#000000", "#000000"),
            ("--on-solid-wash", NeutralTokens.onSolidWash, "#17161D @ 18%", "#17161D @ 18%"),
            ("--on-solid-wash-2", NeutralTokens.onSolidWash2, "#17161D @ 22%", "#17161D @ 22%"),
            ("--focus", NeutralTokens.focus, "#17161D", "#F2F1F6"),
            ("--scrim", NeutralTokens.scrim, "#17161D @ 45%", "#000000 @ 60%"),
            ("--solid-ring", NeutralTokens.solidRing, "clear", "#FFFFFF @ 18%"),
        ]
        #expect(rows.count == 72)
        #expect(Set(NeutralTokens.byCSSName.keys) == Set(rows.map(\.0)))
        for (css, token, light, dark) in rows {
            #expect(token.light == Self.specColor(light), "\(css) light")
            #expect(token.dark == Self.specColor(dark), "\(css) dark")
            #expect(NeutralTokens.byCSSName[css] == token, "\(css)")
        }
        // The shadow colours (10 §3.5).
        let shadows: [(ThemedColor, String, String)] = [
            (NeutralTokens.raisedShadow, "#17161D @ 14%", "#000000 @ 50%"),
            (NeutralTokens.sheetShadow, "#000000 @ 20%", "#000000 @ 50%"),
            (NeutralTokens.dialogShadow, "#17161D @ 24%", "#000000 @ 60%"),
            (NeutralTokens.cardShadow, "#000000 @ 35%", "#000000 @ 35%"),
        ]
        for (token, light, dark) in shadows {
            #expect(token.light == Self.specColor(light) && token.dark == Self.specColor(dark), "\(light)")
        }
        // Aliases follow what they name.
        #expect(NeutralTokens.paper == NeutralTokens.page && NeutralTokens.focus == NeutralTokens.ink)
        #expect(NeutralTokens.kbdInk == NeutralTokens.ink3 && NeutralTokens.night == NeutralTokens.checkin)
    }

    @Test func labelTokensAreTheSpecTables() throws {
        let rows: [(LabelRole, TrackerLabel, String, String)] = [
            (.solid, .brick, "#C8432B", "#C8432B"),
            (.solid, .slate, "#2563C9", "#2563C9"),
            (.solid, .mustard, "#F2B53A", "#F2B53A"),
            (.solid, .moss, "#1F7A50", "#1F7A50"),
            (.solid, .plum, "#5B47D6", "#5B47D6"),
            (.solid, .kraft, "#8A6F4A", "#8A6F4A"),
            (.solid, .grey, "#6B6A75", "#6B6A75"),
            (.onSolid, .brick, "#FFFFFF", "#FFFFFF"),
            (.onSolid, .slate, "#FFFFFF", "#FFFFFF"),
            (.onSolid, .mustard, "#17161D", "#17161D"),
            (.onSolid, .moss, "#FFFFFF", "#FFFFFF"),
            (.onSolid, .plum, "#FFFFFF", "#FFFFFF"),
            (.onSolid, .kraft, "#FFFFFF", "#FFFFFF"),
            (.onSolid, .grey, "#FFFFFF", "#FFFFFF"),
            (.onSolidDim, .brick, "#FFF6F4", "#FFF6F4"),
            (.onSolidDim, .slate, "#E8EFFB", "#E8EFFB"),
            (.onSolidDim, .mustard, "#3D2E0A", "#3D2E0A"),
            (.onSolidDim, .moss, "#E7F4EC", "#E7F4EC"),
            (.onSolidDim, .plum, "#E2DEF8", "#E2DEF8"),
            (.onSolidDim, .kraft, "#FFFAF5", "#FFFAF5"),
            (.onSolidDim, .grey, "#F0F0F3", "#F0F0F3"),
            (.onSolidLine, .brick, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onSolidLine, .slate, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onSolidLine, .mustard, "#17161D @ 60%", "#17161D @ 60%"),
            (.onSolidLine, .moss, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onSolidLine, .plum, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onSolidLine, .kraft, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onSolidLine, .grey, "#FFFFFF @ 70%", "#FFFFFF @ 70%"),
            (.onWhite, .brick, "#A8361F", "#A8361F"),
            (.onWhite, .slate, "#1F4C99", "#1F4C99"),
            (.onWhite, .mustard, "#5A3E03", "#5A3E03"),
            (.onWhite, .moss, "#1C5E3D", "#1C5E3D"),
            (.onWhite, .plum, "#3B2BA8", "#3B2BA8"),
            (.onWhite, .kraft, "#5E4A2E", "#5E4A2E"),
            (.onWhite, .grey, "#4A4954", "#4A4954"),
            (.glass, .brick, "#17161D @ 18%", "#17161D @ 18%"),
            (.glass, .slate, "#17161D @ 18%", "#17161D @ 18%"),
            (.glass, .mustard, "#FFFFFF @ 30%", "#FFFFFF @ 30%"),
            (.glass, .moss, "#17161D @ 18%", "#17161D @ 18%"),
            (.glass, .plum, "#FFFFFF @ 14%", "#FFFFFF @ 14%"),
            (.glass, .kraft, "#17161D @ 18%", "#17161D @ 18%"),
            (.glass, .grey, "#17161D @ 18%", "#17161D @ 18%"),
            (.tint, .brick, "#F9E1DB", "#3B2320"),
            (.tint, .slate, "#E0EAFA", "#1C2840"),
            (.tint, .mustard, "#FCEFCF", "#3A2F17"),
            (.tint, .moss, "#DDEFE5", "#17332A"),
            (.tint, .plum, "#E9E5FB", "#29244E"),
            (.tint, .kraft, "#EFE7DB", "#352C21"),
            (.tint, .grey, "#EEEEF2", "#2A2933"),
            (.ink, .brick, "#A8361F", "#F4A797"),
            (.ink, .slate, "#1F4C99", "#9DBDF5"),
            (.ink, .mustard, "#7A5404", "#F2C86A"),
            (.ink, .moss, "#1C5E3D", "#8FD3AE"),
            (.ink, .plum, "#4232A8", "#BDB2F7"),
            (.ink, .kraft, "#6A5233", "#D9C29E"),
            (.ink, .grey, "#4A4954", "#C4C2CF"),
            (.inkDeep, .brick, "#7A3A2B", "#F9C9BE"),
            (.inkDeep, .slate, "#173A75", "#C4D8FA"),
            (.inkDeep, .mustard, "#5A3E03", "#F8DDA0"),
            (.inkDeep, .moss, "#154630", "#BCE6CF"),
            (.inkDeep, .plum, "#33268A", "#D8D1FB"),
            (.inkDeep, .kraft, "#523F26", "#EADCC4"),
            (.inkDeep, .grey, "#3E3C47", "#DCDAE3"),
            (.mark, .brick, "#C8432B", "#E0573D"),
            (.mark, .slate, "#2563C9", "#5B8FE8"),
            (.mark, .mustard, "#A87508", "#F2B53A"),
            (.mark, .moss, "#1F7A50", "#3FA672"),
            (.mark, .plum, "#5B47D6", "#8E80EA"),
            (.mark, .kraft, "#8A6F4A", "#B39770"),
            (.mark, .grey, "#6B6A75", "#8C8A96"),
            (.soft, .brick, "#EDC4BA", "#5E342D"),
            (.soft, .slate, "#C3D5F3", "#2B4068"),
            (.soft, .mustard, "#F3D998", "#5C4A22"),
            (.soft, .moss, "#A9D3BB", "#24503F"),
            (.soft, .plum, "#D3CCF4", "#3D3670"),
            (.soft, .kraft, "#DCCDB6", "#52443A"),
            (.soft, .grey, "#D6D5DD", "#3E3D48"),
            (.mid, .brick, "#E9A99A", "#8C4A3D"),
            (.mid, .slate, "#9FBCEC", "#3F5F9A"),
            (.mid, .mustard, "#EDC66E", "#8C6D2A"),
            (.mid, .moss, "#8CC4A6", "#2F7457"),
            (.mid, .plum, "#B9AFF2", "#5546A8"),
            (.mid, .kraft, "#C9B395", "#7A6447"),
            (.mid, .grey, "#BDBCC6", "#5C5B66"),
            (.dot, .brick, "#E0573D", "#E0573D"),
            (.dot, .slate, "#5B8FE8", "#5B8FE8"),
            (.dot, .mustard, "#F2B53A", "#F2B53A"),
            (.dot, .moss, "#3FA672", "#3FA672"),
            (.dot, .plum, "#8E80EA", "#8E80EA"),
            (.dot, .kraft, "#B39770", "#B39770"),
            (.dot, .grey, "#8C8A96", "#8C8A96"),
            (.bright, .brick, "#EE9A87", "#EE9A87"),
            (.bright, .slate, "#93B6F0", "#93B6F0"),
            (.bright, .mustard, "#F6CB70", "#F6CB70"),
            (.bright, .moss, "#7FCBA2", "#7FCBA2"),
            (.bright, .plum, "#A99DF0", "#A99DF0"),
            (.bright, .kraft, "#C8B08C", "#C8B08C"),
            (.bright, .grey, "#B4B2BE", "#B4B2BE"),
            (.ring, .brick, "clear", "#FFFFFF @ 18%"),
            (.ring, .slate, "clear", "#FFFFFF @ 18%"),
            (.ring, .mustard, "#8A6F1A", "#FFFFFF @ 18%"),
            (.ring, .moss, "clear", "#FFFFFF @ 18%"),
            (.ring, .plum, "clear", "#FFFFFF @ 18%"),
            (.ring, .kraft, "clear", "#FFFFFF @ 18%"),
            (.ring, .grey, "clear", "#FFFFFF @ 18%"),
        ]
        #expect(rows.count == LabelRole.allCases.count * TrackerLabel.allCases.count)
        for (role, label, light, dark) in rows {
            let color = LabelTokens.color(role, label)
            #expect(color.light == Self.specColor(light), "\(label) \(role) light")
            #expect(color.dark == Self.specColor(dark), "\(label) \(role) dark")
        }
        #expect(LabelTokens.ringWidth(.light) == 1.5 && LabelTokens.ringWidth(.dark) == 1)
    }

    @Test func completeness() {
        // Every role resolves for every label in both themes, as check-tokens asserts.
        #expect(LabelRole.allCases.map(\.rawValue) == TokenOracle.roles)
        #expect(TrackerLabel.allCases.map(\.rawValue) == TokenOracle.labels)
        for theme in ThemedColor.Theme.allCases {
            for label in TrackerLabel.allCases {
                for role in LabelRole.allCases {
                    let viaName = Contrast.color("--l-\(role.rawValue)", theme: theme, label: label)
                    #expect(viaName == LabelTokens.colors(label)[role][theme], "\(label) \(role) \(theme)")
                }
            }
            // `:root` holds grey's roles: no label reads grey.
            #expect(Contrast.color("--l-tint", theme: theme) == LabelTokens.grey.tint[theme])
        }
        #expect(Contrast.color("--l-ring-shadow", theme: .light) == nil)
        #expect(Contrast.color("--nope", theme: .light) == nil)
    }

    @Test func pageIsThePrePaintColour() {
        // src/app/theme.js PAGE_COLORS (the launch screen's colour too, 10 §3.6).
        #expect(NeutralTokens.page.light.hexString == TokenOracle.pageColors["light"])
        #expect(NeutralTokens.page.dark.hexString == TokenOracle.pageColors["dark"])
    }

    // MARK: The pairs (10 §3.7)

    @Test func thePairList() {
        let pairs = ContrastPairs.all
        #expect(pairs.count == 122)
        // 260 a theme: 51 neutral text, 11 × 7 label text, 27 check-in, 21 neutral 3:1, 12 × 7 label 3:1.
        let labelText = pairs.filter { $0.labels && $0.min == Contrast.text }.count
        let labelUI = pairs.filter { $0.labels && $0.min == Contrast.ui }.count
        let checkinText = pairs.filter { !$0.labels && $0.min == Contrast.text && $0.fg[0].hasPrefix("--checkin") }.count
        let neutralText = pairs.filter { !$0.labels && $0.min == Contrast.text }.count - checkinText
        let neutralUI = pairs.filter { !$0.labels && $0.min == Contrast.ui }.count
        let counts: [Int] = [neutralText, labelText, checkinText, neutralUI, labelUI]
        #expect(counts == [51, 11, 27, 21, 12])
        #expect(neutralText + labelText * 7 + checkinText + neutralUI + labelUI * 7 == 260)
    }

    @Test func everyCheckIsCheckTokens() {
        let checks = ContrastPairs.checks()
        #expect(checks.count == 520)
        #expect(checks.count == TokenOracle.checks.count)
        var bitExact = 0
        for (check, want) in zip(checks, TokenOracle.checks) {
            let name = "\(want.theme) \(want.label ?? "") \(want.fg) on \(want.bg)"
            #expect(check.pair.fg == want.fg && check.pair.bg == want.bg && check.pair.min == want.min, "\(name)")
            #expect(check.pair.note == want.note && check.pair.swatch == (want.fg == ["swatch"]), "\(name)")
            #expect(check.theme.rawValue == want.theme && check.label?.rawValue == want.label, "\(name)")
            // The same maths in the same order; only `pow` may differ by an ulp between libms.
            #expect(abs(check.ratio - want.ratio) <= want.ratio * 1e-12, "\(name): \(check.ratio) vs \(want.ratio)")
            if check.ratio == want.ratio { bitExact += 1 }
            let fgHex = check.ring.map { "\(check.fg.hexString) ring \($0.hexString)" } ?? check.fg.hexString
            #expect(fgHex == want.fgHex && check.bg.hexString == want.bgHex, "\(name)")
            #expect(Self.printed(check.ratio) == Self.printed(want.ratio), "\(name)")
        }
        #expect(bitExact > 0)
    }

    @Test func everyCheckPasses() {
        for check in ContrastPairs.checks() {
            #expect(check.passes, "\(check.theme) \(check.label?.rawValue ?? "") \(check.pair.fg) on \(check.pair.bg): \(check.ratio)")
        }
    }

    @Test func knownValues() {
        // 10 §3.7's sanity values.
        let rows: [(String, String, String, String)] = [
            ("--ink", "--page", "17.97", "16.58"), ("--dim", "--fill-2", "5.70", "6.06"),
            ("--faint", "--surface", "5.07", "5.87"), ("--line-field", "--surface", "3.39", "3.77"),
            ("--checkin-track", "--checkin-page", "3.37", "3.50"),
        ]
        let checks = ContrastPairs.checks()
        for (fg, bg, light, dark) in rows {
            for (theme, want) in [(ThemedColor.Theme.light, light), (.dark, dark)] {
                let found = checks.first { $0.theme == theme && $0.pair.fg == [fg] && $0.pair.bg == [bg] }
                #expect(found.map { Self.printed($0.ratio) } == want, "\(fg) on \(bg) \(theme)")
            }
        }
    }

    @Test func decorativePairs() {
        // Printed, never asserted: the values check-tokens prints.
        var rows: [(String, String, ThemedColor.Theme, Double)] = []
        for theme in ThemedColor.Theme.allCases {
            for (fg, bg) in ContrastPairs.decorative {
                guard let f = Contrast.color(fg, theme: theme), let b = Contrast.color(bg, theme: theme) else { continue }
                rows.append((fg, bg, theme, Contrast.ratio(f, b)))
            }
        }
        #expect(rows.count == TokenOracle.decorative.count)
        for (row, want) in zip(rows, TokenOracle.decorative) {
            #expect(row.0 == want.fg && row.1 == want.bg && row.2.rawValue == want.theme)
            #expect(abs(row.3 - want.ratio) <= want.ratio * 1e-12)
        }
    }

    @Test func markOnSunkenIOSOnly() {
        // 10 §3.7 (C-191): outside the 520.
        let checks = ContrastPairs.checks(ContrastPairs.iosOnly)
        #expect(checks.count == 14 && checks.count == TokenOracle.markOnSunken.count)
        let spec = ["4.43", "5.13", "3.65", "4.81", "5.73", "4.27", "4.82", "4.75", "5.54", "9.70", "5.85", "5.45", "6.42", "5.25"]
        for ((check, want), printed) in zip(zip(checks, TokenOracle.markOnSunken), spec) {
            #expect(check.passes)
            #expect(check.label?.rawValue == want.label && check.theme.rawValue == want.theme)
            #expect(check.pair.fg == want.fg && check.pair.bg == want.bg && check.pair.note == want.note)
            #expect(abs(check.ratio - want.ratio) <= want.ratio * 1e-12)
            #expect(Self.printed(check.ratio) == printed, "\(check.theme) \(check.label?.rawValue ?? "")")
        }
    }

    // MARK: The composites (10 §3.4)

    @Test func compositesAreTheGeneratedTable() throws {
        #expect(TokenOracle.composites.count == LabelComposite.allCases.count * 7 * 2)
        for want in TokenOracle.composites {
            let kind = try #require(LabelComposite(rawValue: want.kind))
            let label = try #require(TrackerLabel(rawValue: want.label))
            let theme = try #require(ThemedColor.Theme(rawValue: want.theme))
            let got = Contrast.composite(kind, label: label, theme: theme)
            let name = "\(want.kind) \(want.label) \(want.theme)"
            #expect(abs(got.r - want.r) < 1e-9 && abs(got.g - want.g) < 1e-9 && abs(got.b - want.b) < 1e-9, "\(name)")
            #expect(got.a == want.a, "\(name)")
            #expect(got.rounded().hexString == want.hex, "\(name)")
        }
    }

    @Test func compositesAreTheSpecTable() {
        // 10 §3.4; the first seven rows are the same in dark (solids do not change).
        let rows: [(LabelComposite, ThemedColor.Theme, [String])] = [
            (.washOnSolid, .light, ["#A83B28", "#2255AA", "#CB9835", "#1E6847", "#4F3EB5", "#755F42", "#5C5B65"]),
            (.wash2OnSolid, .light, ["#A13928", "#2252A3", "#C29234", "#1D6445", "#4C3CAD", "#715B40", "#595862"]),
            (.glassOnSolid, .light, ["#A83B28", "#2255AA", "#F6CB75", "#1E6847", "#7261DC", "#755F42", "#5C5B65"]),
            (.onSolidLineOnSolid, .light, ["#EFC7BF", "#BED0EF", "#6F5629", "#BCD7CB", "#CEC8F3", "#DCD4C9", "#D3D2D6"]),
            (.onSolid16OnSolid, .light, ["#D1614D", "#487CD2", "#CF9C35", "#438F6C", "#7564DD", "#9D8667", "#83828B"]),
            (.onSolid25OnSolid, .light, ["#D67260", "#5C8AD7", "#BB8D33", "#579B7C", "#8475E0", "#A79377", "#908F98"]),
            (.onSolid12OverWashOnSolid, .light, ["#B35242", "#3D6AB4", "#B58932", "#397A5D", "#6455BE", "#867259", "#6F6F78"]),
            (.missLine, .light, ["#D36652", "#4E81D4", "#BA9034", "#499471", "#7A6ADE", "#A0896A", "#888791"]),
            (.tint85Mark, .light, ["#F2C9C1", "#C4D6F3", "#EFDDB1", "#C1DDCF", "#D4CDF5", "#E0D5C5", "#DADADF"]),
            (.tint92Mark, .light, ["#F5D4CD", "#D1DFF6", "#F5E5BF", "#CEE6D9", "#DED8F8", "#E7DDCF", "#E4E3E8"]),
            (.tint90Ink, .light, ["#F1D0C8", "#CDDAF0", "#EFE0BB", "#CAE1D4", "#D8D3F3", "#E2D8CA", "#DEDEE2"]),
            (.surface65OnTint, .light, ["#FDF5F2", "#F4F8FD", "#FEF9EE", "#F3F9F6", "#F7F6FE", "#F9F7F2", "#F9F9FA"]),
            (.missLine, .dark, ["#BC4C37", "#4D78C3", "#CA9832", "#368D62", "#786CC8", "#977F5F", "#767580"]),
            (.tint85Mark, .dark, ["#542B24", "#253759", "#56431C", "#1D4435", "#383265", "#483C2D", "#393842"]),
            (.tint92Mark, .dark, ["#482722", "#21304D", "#493A1A", "#1A3C30", "#312B5A", "#3F3527", "#32313B"]),
            (.tint90Ink, .dark, ["#4E302C", "#293752", "#4C3E1F", "#234337", "#38325F", "#453B2E", "#393843"]),
            (.surface65OnTint, .dark, ["#271E21", "#1C202D", "#27221E", "#1A2325", "#211E31", "#252122", "#212028"]),
        ]
        var table = rows
        for row in rows.prefix(7) { table.append((row.0, .dark, row.2)) }
        #expect(table.count == LabelComposite.allCases.count * 2)
        for (kind, theme, cells) in table {
            for (label, cell) in zip(TrackerLabel.allCases, cells) {
                #expect(Contrast.composite(kind, label: label, theme: theme).rounded().hexString == cell, "\(kind) \(label) \(theme)")
            }
        }
    }
}
