// Who someone is, as initials or a picture in a circle (docs/ios/port/
// 10-design-system.md §9.6; the web's `Avatar.jsx`). Initials are never
// coloured: colour names a tracker.

import SwiftUI
import TrackerKit

nonisolated enum AvatarSize: Sendable, CaseIterable {
    case s32, s36, s40, s44, s60, s76

    /// The circle, which doesn't grow with the text.
    var diameter: CGFloat {
        switch self {
        case .s32: 32
        case .s36: 36
        case .s40: Size.avatar
        case .s44: 44
        case .s60: 60
        case .s76: 76
        }
    }

    var role: TypeRole {
        switch self {
        case .s32: .initials32
        case .s36: .initials36
        case .s40: .initials40
        case .s44: .initials44
        case .s60: .initials60
        case .s76: .initials76
        }
    }
}

nonisolated enum AvatarTone: Sendable, CaseIterable {
    case neutral
    /// Your own, in ink: "You" in a challenge's standings.
    case ink
}

struct Avatar: View {
    private let name: String
    private let initials: String?
    private let size: AvatarSize
    private let imageURL: URL?
    private let picture: CGImage?
    private let label: String?
    private let tone: AvatarTone
    /// The address that didn't load, so it isn't asked for again.
    @State private var failedURL: URL?

    /// - Parameters:
    ///   - initials: What to draw in place of the name's own: "You".
    ///   - picture: One already read, for what has no public address: a group's
    ///     (`GroupFace`).
    ///   - label: Its words for VoiceOver, where no words beside it say whose it
    ///     is; `nil` hides it.
    init(
        name: String, initials: String? = nil, size: AvatarSize = .s40, imageURL: URL? = nil, picture: CGImage? = nil,
        label: String? = nil, tone: AvatarTone = .neutral
    ) {
        self.name = name
        self.initials = initials
        self.size = size
        self.imageURL = imageURL
        self.picture = picture
        self.label = label
        self.tone = tone
    }

    var body: some View {
        // The initials stay underneath while a picture loads, and if it fails.
        letters
            .frame(width: size.diameter, height: size.diameter)
            .background(tone == .ink ? Palette.ink : Palette.avatar, in: .circle)
            .overlay {
                if let picture {
                    filling(Image(decorative: picture, scale: 1))
                } else if let imageURL, imageURL != failedURL {
                    loading(imageURL)
                }
            }
            .clipShape(.circle)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: label ?? ""))
            .accessibilityAddTraits(label == nil ? [] : .isImage)
            .accessibilityHidden(label == nil)
    }

    private var letters: some View {
        let text = initials ?? A11yText.initials(of: name)
        // A word ("You") is smaller than two letters, to fit the circle.
        return Text(verbatim: text)
            .type(text.count > 2 ? .nano : size.role, weight: .heavy)
            .dynamicTypeSize(.large)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            .foregroundStyle(tone == .ink ? Palette.onInk : Palette.ink2)
    }

    private func filling(_ image: Image) -> some View { image.resizable().scaledToFill().accessibilityIgnoresInvertColors() }

    private func loading(_ url: URL) -> some View {
        RemoteImage(URLRequest(url: url), side: size.diameter) { phase in
            switch phase {
            case .success(let image): filling(image)
            case .failure: Color.clear.onAppear { failedURL = url }
            default: Color.clear
            }
        }
    }
}

/// A few faces, one over the next: "3 people checked in today". The words
/// beside it carry the count, so VoiceOver skips it.
struct AvatarStack: View {
    private let names: [String]
    private let size: AvatarSize
    private let max: Int

    init(names: [String], size: AvatarSize = .s32, max: Int = 3) {
        self.names = names
        self.size = size
        self.max = max
    }

    var body: some View {
        let shown = Array(names.prefix(max).enumerated())
        HStack(spacing: -Space.s2) {
            ForEach(shown, id: \.offset) { i, name in
                // Earlier faces sit on top, each cut out of the next by a ring.
                Avatar(name: name, size: size)
                    .outerRing(Palette.page, width: 2, in: .circle)
                    .zIndex(Double(shown.count - i))
            }
        }
        .accessibilityHidden(true)
    }
}

#Preview("Avatar") {
    VStack(alignment: .leading, spacing: Space.s4) {
        HStack {
            ForEach(AvatarSize.allCases, id: \.self) { Avatar(name: "Mira Okafor", size: $0) }
        }
        Avatar(name: "Alex Rivera", initials: DesignStrings.you, size: .s32, tone: .ink)
        AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee"])
    }
    .padding()
    .background(Palette.page)
}

#Preview("Avatar, dark") {
    HStack {
        Avatar(name: "Mira Okafor", size: .s44)
        Avatar(name: "Alex Rivera", initials: DesignStrings.you, size: .s32, tone: .ink)
        AvatarStack(names: ["Mira Okafor", "Jonas Berg", "Sam Lee"])
    }
    .padding()
    .background(Palette.page)
    .preferredColorScheme(.dark)
}
