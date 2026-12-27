// The type scale (docs/ios/port/10-design-system.md §4; `tokens.css`' `--fs-*`,
// `--lh-*`, `--ls-*`): Gabarito for headings, buttons and big numbers, Rethink
// Sans for everything else. One modifier sets a role whole:
//
//     Text("So far today").type(.section)
//     Text(row.name).type(.row)
//     Text("14.1").type(.solidHeroValue)
//
// A role carries its face, weight, size, line height, tracking and the text
// style it grows with, and every digit is tabular. Colour stays the view's.

import SwiftUI
import TrackerKit
import UIKit

nonisolated enum ConceptFace: Sendable {
    /// Gabarito, bundled at 700 and 800.
    case display
    /// Rethink Sans, bundled at 400 to 800.
    case text

    /// The font's ascent and descent, as shares of its size. A browser centres
    /// the two in a line's height, which is where the web's words sit.
    var ascent: CGFloat { self == .display ? 0.94 : 0.992 }
    var descent: CGFloat { self == .display ? 0.26 : 0.31 }
}

/// CSS's font weights. A bundled font changes weight only by changing file, so
/// `Font.Weight` never reaches one.
nonisolated enum ConceptWeight: Int, Sendable, CaseIterable, Comparable {
    case regular = 400, medium = 500, semibold = 600, bold = 700, heavy = 800

    static func < (a: ConceptWeight, b: ConceptWeight) -> Bool { a.rawValue < b.rawValue }

    /// One step up, which is how the system's Bold Text setting is honoured.
    var bolder: ConceptWeight { ConceptWeight(rawValue: rawValue + 100) ?? .heavy }
}

/// The PostScript name of a face at a weight (`FontCheck` stops a development
/// build that is missing one). Gabarito has no weight under 700.
nonisolated func conceptFontName(_ face: ConceptFace, _ weight: ConceptWeight) -> String {
    switch face {
    case .display:
        weight == .heavy ? "Gabarito-ExtraBold" : "Gabarito-Bold"
    case .text:
        switch weight {
        case .regular: "RethinkSans-Regular"
        case .medium: "RethinkSans-Medium"
        case .semibold: "RethinkSans-SemiBold"
        case .bold: "RethinkSans-Bold"
        case .heavy: "RethinkSans-ExtraBold"
        }
    }
}

/// One size of the scale. Sizes are points at the default text size.
nonisolated enum TypeRole: Sendable, CaseIterable {
    // The scale's tokens (§4.2).

    /// SolidHero's figure on iPad: "14.1", "3rd".
    case heroXL
    /// The iPad card's question; a phone hero's words. Its number is `heroNumber`.
    case hero
    /// The phone card's question; a long hero headline steps down to it.
    case question
    /// A page's title on iPad.
    case titleXL
    /// A page's title on iPhone; a page further in on iPad.
    case title
    /// A page further in on iPhone, SolidHero's title.
    case subtitle
    /// A sheet's title, the inspector's, "Level 9".
    case sheet
    /// A section's heading, an empty state's title.
    case section
    /// The primary button, Start, Log.
    case button
    /// A smaller or two-line button, units, a flow's title. A secondary
    /// button's words are at `.bold`.
    case buttonSm
    /// A row's title, a field's value (`.semibold`), a segment (the display
    /// face at `.bold`).
    case row
    /// Small buttons, chips, queue rows, a tile's title (`.heavy`).
    case rowSm
    /// Notes, bios, hints.
    case body
    /// A legend (`.heavy`), a kicker, a section's meta, a rating's word.
    case secondary
    /// A field's label (`.bold`), subtitles, meta, hints.
    case caption
    /// A key hint, day heads, captions under charts.
    case micro
    /// Day letters, a small month, a badge's count.
    case nano

    // Sizes the web writes where it uses them (§4.3).

    /// AmountInput's and CountInput's number on a card, and on a page.
    case amountCard, amountPage
    /// The clock's elapsed time on a card, and on a page.
    case clockCard, clockPage
    /// SolidHero's figure on iPhone.
    case solidHeroValue
    /// CheckinHero's number on iPhone, and on iPad.
    case heroNumber, heroNumberPad
    /// A tile's figure, by its size.
    case tileXL, tileLG, tileMD
    /// Stepper's figure.
    case stepper
    /// A rating answer's number on iPhone, and on iPad.
    case ratingNumber, ratingNumberPad
    /// The number in a Ring, and the "/8" beside it.
    case ringValue, ringTarget
    /// LevelCard's title, "Committed".
    case levelTitle
    /// CheckinCard's tracker name on iPad, and the strong words beside a
    /// SolidHero (`.heavy`).
    case cardName
    /// RepeatForm's "Log the same again".
    case repeatAction
    /// A sheet's title when an icon leads it.
    case sheetTitleWithIcon
    /// A flow's step ("Make a private group") on iPhone, and on iPad.
    case flowTitle, flowTitlePad
    /// An avatar's initials, by the circle's size. These never grow: the
    /// circle is fixed.
    case initials32, initials36, initials40, initials44, initials60, initials76
}

/// What a role is made of.
nonisolated struct TypeSpec: Sendable, Equatable {
    var size: Double
    var line: Double
    var face: ConceptFace
    var weight: ConceptWeight
    /// Letter spacing, in ems.
    var tracking: Double = 0
    /// The text style it scales with; `nil` never scales.
    var style: Font.TextStyle?
    /// A big number: it stops growing at the largest ordinary text size, stays
    /// on one line and shrinks to half rather than clip (§4.4). The words
    /// round it go on growing.
    var isFigure = false
}

extension TypeRole {
    nonisolated var spec: TypeSpec {
        let tight = -0.02
        let tighter = -0.03
        return switch self {
        case .heroXL: .init(size: 62, line: 62, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .hero: .init(size: 48, line: 50, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .question: .init(size: 40, line: 44, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .titleXL: .init(size: 42, line: 48, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .title: .init(size: 34, line: 40, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .subtitle: .init(size: 28, line: 32, face: .display, weight: .heavy, tracking: tight, style: .title)
        case .sheet: .init(size: 26, line: 30, face: .display, weight: .heavy, tracking: -0.01, style: .title2)
        case .section: .init(size: 19, line: 24, face: .display, weight: .heavy, style: .title3)
        case .button: .init(size: 20, line: 24, face: .display, weight: .heavy, style: .title3)
        case .buttonSm: .init(size: 18, line: 22, face: .display, weight: .heavy, style: .headline)
        case .row: .init(size: 16, line: 22, face: .text, weight: .bold, style: .callout)
        case .rowSm: .init(size: 15, line: 20, face: .text, weight: .bold, style: .subheadline)
        case .body: .init(size: 15, line: 21, face: .text, weight: .regular, style: .subheadline)
        case .secondary: .init(size: 14, line: 20, face: .text, weight: .semibold, style: .subheadline)
        case .caption: .init(size: 13, line: 18, face: .text, weight: .medium, style: .footnote)
        case .micro: .init(size: 12, line: 16, face: .text, weight: .bold, style: .caption)
        case .nano: .init(size: 11, line: 14, face: .text, weight: .bold, style: .caption2)

        case .amountCard: .init(size: 96, line: 100, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .amountPage: .init(size: 76, line: 80, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .clockCard: .init(size: 84, line: 90, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .clockPage: .init(size: 68, line: 72, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .solidHeroValue: .init(size: 56, line: 60, face: .display, weight: .heavy, tracking: tighter, style: .largeTitle, isFigure: true)
        case .heroNumber: .init(size: 48, line: 50, face: .display, weight: .heavy, tracking: tight, style: .largeTitle, isFigure: true)
        case .heroNumberPad: .init(size: 60, line: 62, face: .display, weight: .heavy, tracking: tight, style: .largeTitle, isFigure: true)
        case .tileXL: .init(size: 44, line: 44, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .tileLG: .init(size: 38, line: 40, face: .display, weight: .heavy, style: .largeTitle)
        case .tileMD: .init(size: 34, line: 36, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .stepper: .init(size: 44, line: 46, face: .display, weight: .heavy, style: .largeTitle)
        case .ratingNumber: .init(size: 32, line: 34, face: .display, weight: .heavy, style: .title)
        case .ratingNumberPad: .init(size: 36, line: 38, face: .display, weight: .heavy, style: .title)
        case .ringValue: .init(size: 22, line: 22, face: .display, weight: .heavy, style: .title2)
        case .ringTarget: .init(size: 14, line: 14, face: .display, weight: .heavy, style: .title2)
        case .levelTitle: .init(size: 17, line: 22, face: .display, weight: .heavy, style: .headline)
        case .cardName: .init(size: 17, line: 22, face: .text, weight: .bold, style: .headline)
        case .repeatAction: .init(size: 19, line: 24, face: .display, weight: .heavy, style: .title3)
        case .sheetTitleWithIcon: .init(size: 24, line: 28, face: .display, weight: .heavy, tracking: -0.01, style: .title2)
        case .flowTitle: .init(size: 32, line: 36, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .flowTitlePad: .init(size: 36, line: 42, face: .display, weight: .heavy, tracking: tight, style: .largeTitle)
        case .initials32: .init(size: 12, line: 12, face: .text, weight: .heavy)
        case .initials36: .init(size: 13, line: 13, face: .text, weight: .heavy)
        case .initials40: .init(size: 14, line: 14, face: .text, weight: .heavy)
        case .initials44: .init(size: 15, line: 15, face: .text, weight: .heavy)
        case .initials60: .init(size: 21, line: 21, face: .display, weight: .heavy)
        case .initials76: .init(size: 26, line: 26, face: .display, weight: .heavy)
        }
    }

    /// The font alone, for a place that takes a `Font` and no modifier (an
    /// attributed run, a chart's axis). A view uses `.type(_:)`.
    nonisolated func font(weight: ConceptWeight? = nil, face: ConceptFace? = nil) -> Font {
        let spec = spec
        return .concept(spec, name: conceptFontName(face ?? spec.face, weight ?? spec.weight))
    }

    /// This role's size at a text size, its cap included: the size a figure
    /// that fits its slot starts from (`AmountFit.size(base:slot:text:)`).
    func size(at textSize: DynamicTypeSize) -> CGFloat {
        let spec = spec
        guard let style = spec.style else { return spec.size }
        let capped = spec.isFigure ? min(textSize, .largestForFigures) : textSize
        return UIFontMetrics(forTextStyle: UIFont.TextStyle(style)).scaledValue(
            for: spec.size,
            compatibleWith: UITraitCollection(preferredContentSizeCategory: UIContentSizeCategory(capped)))
    }
}

extension DynamicTypeSize {
    /// Where big numbers stop growing (§4.4).
    nonisolated static let largestForFigures = DynamicTypeSize.xxxLarge
}

extension Font {
    /// A bundled font at a role's size, digits tabular (`tnum`), growing with
    /// the role's text style.
    fileprivate nonisolated static func concept(_ spec: TypeSpec, name: String) -> Font {
        guard let style = spec.style else { return .custom(name, fixedSize: spec.size).monospacedDigit() }
        return .custom(name, size: spec.size, relativeTo: style).monospacedDigit()
    }
}

extension UIFont.TextStyle {
    /// The UIKit name of a SwiftUI text style, for `UIFontMetrics`.
    nonisolated init(_ style: Font.TextStyle) {
        self = switch style {
        case .largeTitle: .largeTitle
        case .title: .title1
        case .title2: .title2
        case .title3: .title3
        case .headline: .headline
        case .subheadline: .subheadline
        case .callout: .callout
        case .footnote: .footnote
        case .caption: .caption1
        case .caption2: .caption2
        default: .body
        }
    }
}

extension View {
    /// Sets a role: font, line height, tracking and tabular digits, growing
    /// with the text size and one weight heavier under Bold Text. Put it on the
    /// words, or a field of them, not on a row that also holds an icon: it
    /// moves what it is on by a point or so to centre the words in their line.
    ///
    /// - Parameters:
    ///   - weight: Another weight of the same face, where §4.2's "Where"
    ///     column names one.
    ///   - face: The other face: a quick pick and a segment are `.row` in
    ///     `.display`.
    ///   - fitted: The points to draw at instead, already scaled, for a figure
    ///     that steps down to fit its slot. The line height stays the role's, so
    ///     nothing round it moves.
    ///   - line: Another line height, in points at the default text size, where
    ///     the web sets one of its own (a quick pick's words are 16 on 20).
    func type(
        _ role: TypeRole, weight: ConceptWeight? = nil, face: ConceptFace? = nil, fitted: CGFloat? = nil,
        line: Double? = nil
    ) -> some View {
        var spec = role.spec
        if let line { spec.line = line }
        return modifier(TypeModifier(spec: spec, weight: weight ?? spec.weight, face: face ?? spec.face, fitted: fitted))
            .dynamicTypeSize(...(spec.isFigure ? .largestForFigures : .accessibility5))
    }

    /// For words that each set their own type inside a control that sets one
    /// for plain words, as a button's two lines do: the control's `.type(_:)`
    /// then leaves them where they stand.
    func setsOwnType() -> some View {
        alignmentGuide(.middleOfWords) { $0.height / 2 }
    }
}

/// `dynamicTypeSize` is applied outside this, so the metrics here read the
/// capped size.
private struct TypeModifier: ViewModifier {
    let spec: TypeSpec
    let weight: ConceptWeight
    let face: ConceptFace
    let fitted: CGFloat?

    @Environment(\.legibilityWeight) private var legibilityWeight
    @ScaledMetric private var scaledLine: CGFloat
    @ScaledMetric private var scaledSize: CGFloat

    init(spec: TypeSpec, weight: ConceptWeight, face: ConceptFace, fitted: CGFloat?) {
        self.spec = spec
        self.weight = weight
        self.face = face
        self.fitted = fitted
        _scaledLine = ScaledMetric(wrappedValue: spec.line, relativeTo: spec.style ?? .body)
        _scaledSize = ScaledMetric(wrappedValue: spec.size, relativeTo: spec.style ?? .body)
    }

    func body(content: Content) -> some View {
        let name = conceptFontName(face, legibilityWeight == .bold ? weight.bolder : weight)
        let size = fitted ?? (spec.style == nil ? spec.size : scaledSize)
        let line = spec.style == nil ? spec.line : scaledLine
        content
            .font(fitted.map { .custom(name, fixedSize: $0).monospacedDigit() } ?? .concept(spec, name: name))
            .tracking(size * spec.tracking)
            .lineHeight(.exact(points: line))
            .modifier(OneLine(isFigure: spec.isFigure))
            .modifier(CentredInLine(size: size, line: line, face: face))
    }
}

/// Keeps a figure whole on one line, shrinking it to half before it is cut. A
/// role of words leaves the caller's own line limit alone.
private struct OneLine: ViewModifier {
    let isFigure: Bool

    func body(content: Content) -> some View {
        if isFigure {
            // Shrunk by the width alone. The big figures' lines are shorter than
            // the font's own, and one given its line's height would halve.
            content.lineLimit(1).minimumScaleFactor(0.5).fixedSize(horizontal: false, vertical: true)
        } else {
            content
        }
    }
}

/// Sets words in the middle of their line, as CSS does. An exact line height
/// alone puts the baseline the font's size below the line's top, which drops a
/// button's words by 1 point and a 96-point number by 13. The words move by
/// alignment, so their baselines go with them and `.firstTextBaseline` still
/// lines them up.
private struct CentredInLine: ViewModifier {
    let size: CGFloat
    let line: CGFloat
    let face: ConceptFace

    func body(content: Content) -> some View {
        let (size, line, face) = (size, line, face)
        content
            .alignmentGuide(.middleOfWords) { words in
                if let set = words[explicit: .middleOfWords] { return set }
                // Words shrunk to fit (`minimumScaleFactor`) keep the line and
                // say by their baseline what size they are drawn at.
                let baseline = words[.firstTextBaseline]
                let drawn = baseline < size && baseline > size * 0.4 ? baseline : size
                return words.height / 2 + drawn - (line + drawn * (face.ascent - face.descent)) / 2
            }
            .frame(width: nil, height: nil, alignment: Alignment(horizontal: .leading, vertical: .middleOfWords))
    }
}

extension VerticalAlignment {
    private nonisolated enum MiddleOfWords: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height / 2 }
    }

    fileprivate nonisolated static let middleOfWords = VerticalAlignment(MiddleOfWords.self)
}
