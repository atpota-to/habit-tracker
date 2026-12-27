// What a friend logged, as one card (docs/ios/port/10-design-system.md §9.10;
// the web's `FeedCard.jsx`; D11, and DD5 with its thread open inside it): who and
// when, each answer on its tracker's tint, what they wrote, a public route, and
// likes and replies. Never a score.
//
//     FeedCard(
//         name: "Mira Okafor", nameTarget: .navigate(profile), meta: "Evening check-in · 20:12", items: items,
//         likes: FeedLikes(count: 3, pressed: true) { … }, replies: FeedReplies(count: 1) { … })

import SwiftUI
import TrackerKit

/// One answer: "Run 8.4 km".
struct FeedCardItem: Identifiable, Hashable, Sendable {
    var id: String
    var text: String
    var color: TrackerLabel?
}

/// Words written beside an answer: "On Run, Canal loop, finally dry."
struct FeedCardNote: Identifiable, Hashable, Sendable {
    var id: String
    var tracker: String
    var color: TrackerLabel?
    var text: String
}

/// The likes: a toggle, or a figure for someone who can only read.
struct FeedLikes {
    /// `nil` while it isn't known: the heart alone.
    var count: Int?
    var pressed: Bool
    var onToggle: (() -> Void)?

    init(count: Int?, pressed: Bool, onToggle: @escaping () -> Void) {
        self.count = count
        self.pressed = pressed
        self.onToggle = onToggle
    }

    private init(figure count: Int?) {
        self.count = count
        pressed = false
    }

    static func figure(count: Int?) -> FeedLikes { FeedLikes(figure: count) }
}

/// The replies: a button that opens the thread, or a figure.
struct FeedReplies {
    var count: Int?
    /// Whether the thread under the card is open; `nil` where it opens elsewhere.
    var expanded: Bool?
    var target: ActionTarget?

    init(count: Int?, expanded: Bool? = nil, onTap: @escaping () -> Void) {
        self.count = count
        self.expanded = expanded
        target = .perform(onTap)
    }

    /// Opens the thread's own page.
    init(count: Int?, target: ActionTarget) {
        self.count = count
        self.target = target
    }

    private init(figure count: Int?) { self.count = count }

    static func figure(count: Int?) -> FeedReplies { FeedReplies(figure: count) }
}

struct FeedCard<Badge: View, Thread: View, Media: View>: View {
    private let name: String
    private let initials: String?
    private let avatarURL: URL?
    private let nameTarget: ActionTarget?
    private let meta: String?
    private let items: [FeedCardItem]
    private let notes: [FeedCardNote]
    private let notePrefix: String
    private let likes: FeedLikes?
    private let replies: FeedReplies?
    private let more: MoreMenu?
    private let layout: LayoutMode?
    private let headingLevel: Int
    private let metaInHeading: Bool
    private let badgeName: String?
    private let badge: Badge
    private let thread: Thread
    private let media: Media
    @Environment(\.layoutMode) private var screenLayout

    /// - Parameters:
    ///   - initials: What to draw in place of the name's own.
    ///   - nameTarget: Opens their profile, from the avatar or the words.
    ///   - meta: "Evening check-in · 20:12".
    ///   - items: Only what was logged, and only what is public.
    ///   - notePrefix: "On" in "On Run".
    ///   - more: "More: mute or report", whose items the card's long press
    ///     offers too.
    ///   - metaInHeading: Its heading says `meta` too, where every card is the
    ///     same person's: "Mira Okafor · Evening check-in · 20:12".
    ///   - badgeName: What `badge` says, read after the name.
    ///   - badge: After the name, outside its link. The heading reads for it.
    ///   - thread: Under a rule at the foot: a `FeedRepliesView`. One that
    ///     draws nothing draws no rule.
    ///   - media: One drawing after the notes: a public route.
    init(
        name: String, initials: String? = nil, avatarURL: URL? = nil, nameTarget: ActionTarget? = nil, meta: String? = nil,
        items: [FeedCardItem] = [], notes: [FeedCardNote] = [], notePrefix: String = DesignStrings.feedOn,
        likes: FeedLikes? = nil, replies: FeedReplies? = nil, more: MoreMenu? = nil, layout: LayoutMode? = nil,
        headingLevel: Int = 3, metaInHeading: Bool = false, badgeName: String? = nil, @ViewBuilder badge: () -> Badge = { EmptyView() },
        @ViewBuilder thread: () -> Thread = { EmptyView() }, @ViewBuilder media: () -> Media = { EmptyView() }
    ) {
        self.name = name
        self.initials = initials
        self.avatarURL = avatarURL
        self.nameTarget = nameTarget
        self.meta = meta
        self.items = items
        self.notes = notes
        self.notePrefix = notePrefix
        self.likes = likes
        self.replies = replies
        self.more = more
        self.layout = layout
        self.headingLevel = headingLevel
        self.metaInHeading = metaInHeading && meta != nil
        self.badgeName = badgeName
        self.badge = badge()
        self.thread = thread()
        self.media = media()
    }

    private var isPad: Bool { (layout ?? screenLayout) == .desktop }
    private var heading: String { [name, badgeName, metaInHeading ? meta : nil].compactMap(\.self).joined(separator: " · ") }

    /// A figure with no count draws nothing, and a row of nothing takes no room.
    private var hasActions: Bool {
        likes.map { $0.onToggle != nil || $0.count != nil } ?? false
            || replies.map { $0.target != nil || $0.count != nil } ?? false
    }

    var body: some View {
        let shape: RoundedRectangle = .rounded(isPad ? Radius.cardLarge : Radius.card)
        VStack(alignment: .leading, spacing: isPad ? Space.s3 : 10) {
            head
            if !items.isEmpty { answers }
            ForEach(notes) { FeedNoteWords(note: $0, prefix: notePrefix) }
            if Media.self != EmptyView.self { media.environment(\.routeHole, .surface) }
            if hasActions { actions }
            Group(subviews: thread) { thread in
                if !thread.isEmpty {
                    VStack(alignment: .leading, spacing: 0) { thread }
                        .padding(EdgeInsets(top: Space.s3, leading: Space.s2, bottom: Space.s1, trailing: Space.s2))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .hairline(.top)
                        .padding(.horizontal, -Space.s2)
                }
            }
        }
        .padding(isPad ? EdgeInsets(top: 18, leading: 20, bottom: 0, trailing: 20) : EdgeInsets(top: 14, leading: 14, bottom: 0, trailing: 14))
        .padding(.bottom, isPad ? (hasActions ? Space.s3 : Space.s4) : (hasActions ? Space.s1 : 14))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Palette.surface, in: shape)
        .innerRing(isPad ? Palette.fill2 : Palette.line, width: isPad ? 1 : 1.5, in: shape)
        .foregroundStyle(Palette.ink)
        .contentShape(.contextMenuPreview, shape)
        .contextMenu { FeedCardMenu(likes: likes, replies: replies, more: more) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: heading))
    }

    private var head: some View {
        let gap: CGFloat = isPad ? Space.s3 : 10
        return HStack(spacing: gap) {
            HStack(spacing: gap) {
                Avatar(name: name, initials: initials, size: isPad ? .s44 : .s40, imageURL: avatarURL)
                VStack(alignment: .leading, spacing: 0) {
                    FlowLayout(spacing: 6, lineSpacing: 0) {
                        // The overlay reads it.
                        Text(verbatim: HandleBreaks.text(name)).type(.row, weight: .heavy)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityHidden(true)
                        badge
                    }
                    if let meta {
                        Text(verbatim: meta).type(.caption).foregroundStyle(Palette.dim).accessibilityHidden(metaInHeading)
                    }
                }
            }
            .frame(maxWidth: .infinity, minHeight: Size.target, alignment: .leading)
            .overlay {
                // Over the avatar and the words, link or not, so the badge in
                // them stays an element of its own.
                Group {
                    if let nameTarget {
                        ActionLink(target: nameTarget) { Color.clear }.buttonStyle(FeedCardPersonStyle())
                    } else {
                        Color.clear.allowsHitTesting(false).accessibilityElement().accessibilityAddTraits(.isStaticText)
                    }
                }
                .accessibilityLabel(Text(verbatim: heading))
                .heading(headingLevel)
                .accessibilitySortPriority(1)
            }
            .accessibilityElement(children: .contain)
            more
        }
    }

    private var answers: some View {
        FlowLayout(spacing: 6) {
            ForEach(items) { Chip($0.text, tone: .tint, color: $0.color) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(verbatim: DesignStrings.feedItems))
    }

    private var actions: some View {
        HStack(spacing: Space.s1) {
            // First, though a figure only read is shorter than a button.
            if let likes { FeedLikeButton(likes: likes).accessibilitySortPriority(1) }
            if let replies { FeedRepliesButton(replies: replies) }
        }
        .accessibilityElement(children: .contain)
        .padding(.leading, -Space.s2)
    }
}

// MARK: - The parts

private struct FeedCardPersonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        let shape: RoundedRectangle = .rounded(Radius.segment)
        configuration.label.contentShape(shape).pressState(configuration.isPressed, in: shape)
    }
}

/// "On Run Canal loop, finally dry."
private struct FeedNoteWords: View {
    let note: FeedCardNote
    let prefix: String

    var body: some View {
        let role = TypeRole.caption.font(weight: .heavy)
        let on = Text(verbatim: "\(prefix) \(note.tracker)").font(role)
            .foregroundStyle((note.color ?? .grey).palette.ink)
        // The space is a real one, a little wider, so the words never run into
        // the tracker's name.
        let gap = Text(verbatim: " ").font(role).kerning(3)
        Text("\(on)\(gap)\(Text(verbatim: note.text))")
            .type(.body)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Its feel is the store's, which knows a like from one taken back.
private struct FeedLikeButton: View {
    let likes: FeedLikes

    var body: some View {
        if let onToggle = likes.onToggle {
            Button(action: onToggle) { figure }
                .buttonStyle(FeedActionStyle())
                .accessibilityLabel(Text(verbatim: A11yText.likeLabel(count: likes.count)))
                .accessibilityAddTraits(likes.pressed ? [.isToggle, .isSelected] : .isToggle)
        } else if let words = A11yText.feedFigureText(count: likes.count, one: "like", many: "likes") {
            FeedFigure(words: words) { figure }
        }
    }

    private var figure: some View {
        HStack(spacing: 6) {
            // A like is brick, whatever the trackers' colours.
            ConceptIconView(likes.pressed ? .heartFilled : .heart, size: 18, relativeTo: .subheadline)
                .foregroundStyle(likes.pressed ? TrackerLabel.brick.palette.mark : Palette.ink3)
            if let count = likes.count { Text(verbatim: String(count)).type(.secondary, weight: .bold) }
        }
        .foregroundStyle(Palette.ink)
    }
}

private struct FeedRepliesButton: View {
    let replies: FeedReplies

    var body: some View {
        if let target = replies.target {
            ActionLink(target: target) { figure }
                .buttonStyle(FeedActionStyle())
                .accessibilityLabel(Text(verbatim: A11yText.repliesLabel(count: replies.count)))
                .accessibilityValue(replies.expanded.map { Text(ExpandedWords.of($0)) } ?? Text(verbatim: ""))
        } else if let words = A11yText.feedFigureText(count: replies.count, one: "reply", many: "replies") {
            FeedFigure(words: words) { figure }
        }
    }

    private var figure: some View {
        HStack(spacing: 6) {
            ConceptIconView(.bubble, size: 18, relativeTo: .subheadline)
            if let count = replies.count { Text(verbatim: String(count)).type(.secondary, weight: .bold) }
        }
        .foregroundStyle(Palette.ink3)
    }
}

/// A count only read: the button's look at rest, in the button's room, so a
/// signed-out card keeps its shape.
private struct FeedFigure<Drawing: View>: View {
    let words: String
    @ViewBuilder let drawing: Drawing

    var body: some View {
        drawing
            .padding(.horizontal, 10)
            .frame(minHeight: Size.target)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: words))
            .accessibilityAddTraits(.isStaticText)
    }
}

private struct FeedActionStyle: ButtonStyle {
    @State private var isHovered = false

    func makeBody(configuration: Configuration) -> some View {
        let isLit = configuration.isPressed || isHovered
        configuration.label
            .padding(.horizontal, 10)
            .frame(minWidth: Size.target, minHeight: Size.target)
            .background(isLit ? Palette.fill : .clear, in: .capsule)
            .contentShape(.capsule)
            .onHover { isHovered = $0 }
            .animation(Motion.quick, value: isLit)
    }
}

/// The card's long press: what its buttons do, and More's.
private struct FeedCardMenu: View {
    let likes: FeedLikes?
    let replies: FeedReplies?
    let more: MoreMenu?

    var body: some View {
        if let likes, let onToggle = likes.onToggle {
            Toggle(isOn: Binding(get: { likes.pressed }, set: { _ in onToggle() })) {
                Label { Text(verbatim: DesignStrings.like) } icon: { ConceptIcon.heart.image }
            }
        }
        if let target = replies?.target {
            ActionLink(target: target) {
                Label { Text(verbatim: DesignStrings.replies) } icon: { ConceptIcon.bubble.image }
            }
        }
        if let more { MenuItems(more.items) }
    }
}

#Preview("FeedCard") {
    @Previewable @State var liked = true
    FeedCard(
        name: "Mira Okafor", nameTarget: .perform {}, meta: "Evening check-in · 20:12",
        items: [
            FeedCardItem(id: "r", text: "Run 8.4 km", color: .brick), FeedCardItem(id: "w", text: "Water 8 of 8", color: .slate),
            FeedCardItem(id: "m", text: "Meditate", color: .moss),
        ],
        notes: [FeedCardNote(id: "n", tracker: "Run", color: .brick, text: "Canal loop, finally dry.")],
        likes: FeedLikes(count: liked ? 3 : 2, pressed: liked) { liked.toggle() }, replies: FeedReplies(count: 1) {},
        more: MoreMenu(label: "More: mute or report", items: [MenuItem(title: "Report", icon: .flag) {}])
    )
    .padding()
    .background(Palette.page)
}

#Preview("FeedCard, dark, large text") {
    ScrollView {
        FeedCard(
            name: "Jonas Berg", nameTarget: .perform {}, meta: "Morning check-in · 07:40",
            items: [FeedCardItem(id: "r", text: "Run 12.0 km", color: .brick)], likes: .figure(count: 4),
            replies: .figure(count: 1)
        )
        .padding()
    }
    .background(Palette.page)
    .preferredColorScheme(.dark)
    .dynamicTypeSize(.accessibility3)
}
